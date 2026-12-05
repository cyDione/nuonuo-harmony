import { BuilderNode, componentUtils, FrameNode, NodeController, UIContext } from '@kit.ArkUI';
import { MochiStatus } from '../../core/api/Models';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { NuonuoPalette, NuonuoTheme } from '../../shared/theme/NuonuoTheme';

export type MochiSlotKey =
  'dock_chat'
  | 'dock_orb'
  | 'dock_task'
  | 'dock_idle'
  | 'dock_approval'
  | 'dock_tts'
  | 'flight'
  | 'companion';

export interface MeasuredRectVp {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
}

@ObservedV2
export class MochiNodeState {
  @Trace public theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Trace public status: string = MochiStatus.IDLE;
  @Trace public reduceMotion: boolean = false;
  @Trace public voiceLevel: number = 0;
}

@Builder
function buildSharedMochiNode(state: MochiNodeState) {
  Stack({ alignContent: Alignment.Center }) {
    MochiMascot({
      status: state.status,
      orbSize: 34,
      fillContainer: true,
      enableGlow: true,
      reduceMotion: state.reduceMotion,
      voiceLevel: state.voiceLevel,
      themeOverride: state.theme
    })
  }
  .width('100%')
  .height('100%')
}

/**
 * Dedicated 1:1 NodeController bound to a single NodeContainer slot.
 * HarmonyOS enforces one NodeController per NodeContainer; each dock mode,
 * the interactive flight layer, and CompanionSheet's top-left slot own their
 * own controller while migrating the exact same single Mochi BuilderNode.
 */
export class MochiSlotController extends NodeController {
  public readonly key: MochiSlotKey;
  private readonly bridge: MochiNodeBridge;
  private owned: boolean = false;

  constructor(bridge: MochiNodeBridge, key: MochiSlotKey) {
    super();
    this.bridge = bridge;
    this.key = key;
  }

  public isOwned(): boolean {
    return this.owned;
  }

  public setOwned(flag: boolean): void {
    if (this.owned === flag) {
      return;
    }
    this.owned = flag;
    this.rebuild();
  }

  makeNode(uiContext: UIContext): FrameNode | null {
    if (!this.owned || !uiContext) {
      return null;
    }
    return this.bridge.ensureSharedFrameNode(uiContext);
  }

  onAttach(): void {
    this.bridge.notifySlotAttached(this.key);
  }
}

/**
 * Official HarmonyOS NodeController cross-container migration bridge for the single
 * Mochi mascot entity. Guarantees only ONE Mochi FrameNode exists on screen at any
 * instant across HdsTabs.miniBar, the 1:1 interactive flight layer, and CompanionSheet.
 */
export class MochiNodeBridge {
  public readonly state: MochiNodeState = new MochiNodeState();

  public readonly dockChat: MochiSlotController;
  public readonly dockOrb: MochiSlotController;
  public readonly dockTask: MochiSlotController;
  public readonly dockIdle: MochiSlotController;
  public readonly dockApproval: MochiSlotController;
  public readonly dockTts: MochiSlotController;
  public readonly flight: MochiSlotController;
  public readonly companion: MochiSlotController;

  private sharedNode: BuilderNode<[MochiNodeState]> | null = null;
  private activeHost: MochiSlotKey = 'dock_chat';
  private activeDockSlot: MochiSlotKey = 'dock_chat';

  constructor() {
    this.dockChat = new MochiSlotController(this, 'dock_chat');
    this.dockOrb = new MochiSlotController(this, 'dock_orb');
    this.dockTask = new MochiSlotController(this, 'dock_task');
    this.dockIdle = new MochiSlotController(this, 'dock_idle');
    this.dockApproval = new MochiSlotController(this, 'dock_approval');
    this.dockTts = new MochiSlotController(this, 'dock_tts');
    this.flight = new MochiSlotController(this, 'flight');
    this.companion = new MochiSlotController(this, 'companion');
    this.dockChat.setOwned(true);
  }

  public syncState(
    theme: NuonuoPalette,
    status: string,
    reduceMotion: boolean,
    voiceLevel: number = 0
  ): void {
    this.state.theme = theme;
    this.state.status = status;
    this.state.reduceMotion = reduceMotion;
    this.state.voiceLevel = voiceLevel;
  }

  public ensureSharedFrameNode(uiContext: UIContext): FrameNode | null {
    if (this.sharedNode === null) {
      this.sharedNode = new BuilderNode<[MochiNodeState]>(uiContext);
      this.sharedNode.build(wrapBuilder<[MochiNodeState]>(buildSharedMochiNode), this.state);
    }
    return this.sharedNode.getFrameNode();
  }

  public getActiveHost(): MochiSlotKey {
    return this.activeHost;
  }

  public getActiveDockSlot(): MochiSlotKey {
    return this.activeDockSlot;
  }

  public getActiveDockAnchorId(): string {
    if (this.activeDockSlot === 'dock_orb') {
      return 'nuonuo_mochi_slot_orb';
    }
    if (this.activeDockSlot === 'dock_task') {
      return 'nuonuo_mochi_slot_task';
    }
    if (this.activeDockSlot === 'dock_idle') {
      return 'nuonuo_mochi_slot_idle';
    }
    if (this.activeDockSlot === 'dock_approval') {
      return 'nuonuo_mochi_slot_approval';
    }
    if (this.activeDockSlot === 'dock_tts') {
      return 'nuonuo_mochi_slot_tts';
    }
    return 'nuonuo_mochi_slot_chat';
  }

  public getActiveDockCardId(): string {
    if (this.activeDockSlot === 'dock_chat') {
      return 'nuonuo_mochi_card_chat';
    }
    return 'nuonuo_mochi_pill';
  }

  public getActiveDockCardRadius(): number {
    if (this.activeDockSlot === 'dock_chat') {
      return 20;
    }
    return 28;
  }

  public getActiveDockMochiSize(): number {
    if (this.activeDockSlot === 'dock_chat') {
      return 28;
    }
    if (this.activeDockSlot === 'dock_idle') {
      return 32;
    }
    return 34;
  }

  public migrateTo(target: MochiSlotKey): void {
    const prevKey: MochiSlotKey = this.activeHost;
    if (prevKey === target) {
      const curr: MochiSlotController = this.getController(target);
      if (!curr.isOwned()) {
        curr.setOwned(true);
      }
      return;
    }
    // Strictly detach from previous NodeContainer first so FrameNode never has two parents.
    this.getController(prevKey).setOwned(false);
    this.activeHost = target;
    this.getController(target).setOwned(true);
  }

  public migrateBackToDock(): void {
    this.migrateTo(this.activeDockSlot);
  }

  public notifySlotAttached(key: MochiSlotKey): void {
    if (key !== 'flight' && key !== 'companion') {
      this.activeDockSlot = key;
      if (this.activeHost !== 'flight' && this.activeHost !== 'companion') {
        this.migrateTo(key);
      }
      return;
    }
    if (key === this.activeHost) {
      this.getController(key).rebuild();
    }
  }

  public dispose(): void {
    this.getController(this.activeHost).setOwned(false);
    if (this.sharedNode !== null) {
      try {
        this.sharedNode.dispose();
      } catch (err) {
        // ignore dispose error on teardown
      }
      this.sharedNode = null;
    }
  }

  private getController(key: MochiSlotKey): MochiSlotController {
    if (key === 'dock_orb') {
      return this.dockOrb;
    }
    if (key === 'dock_task') {
      return this.dockTask;
    }
    if (key === 'dock_idle') {
      return this.dockIdle;
    }
    if (key === 'dock_approval') {
      return this.dockApproval;
    }
    if (key === 'dock_tts') {
      return this.dockTts;
    }
    if (key === 'flight') {
      return this.flight;
    }
    if (key === 'companion') {
      return this.companion;
    }
    return this.dockChat;
  }

  /**
   * Measures the currently mounted shared Mochi FrameNode's exact position relative to rootId
   * using HarmonyOS native FrameNode.getPositionToWindow() (immune to ComponentContent / BuilderNode offsets).
   */
  public measureLiveSharedMochiRelativeToRoot(uiContext: UIContext, rootId: string): MeasuredRectVp | null {
    if (this.sharedNode === null) {
      return null;
    }
    try {
      const mochiFrame: FrameNode | null = this.sharedNode.getFrameNode();
      if (mochiFrame === null) {
        return null;
      }
      const mochiPos = mochiFrame.getPositionToWindowWithTransform();
      const mochiSizePx = mochiFrame.getMeasuredSize();
      const wVp: number = uiContext.px2vp(mochiSizePx.width);
      const hVp: number = uiContext.px2vp(mochiSizePx.height);
      if (wVp < 8 || hVp < 8) {
        return null;
      }
      let rootWinX: number = 0;
      let rootWinY: number = 0;
      const rootFrame: FrameNode | null = uiContext.getAttachedFrameNodeById(rootId);
      if (rootFrame !== null) {
        const rootPos = rootFrame.getPositionToWindowWithTransform();
        rootWinX = Number(rootPos.x);
        rootWinY = Number(rootPos.y);
      } else {
        const rootInfo: componentUtils.ComponentInfo = uiContext.getComponentUtils().getRectangleById(rootId);
        if (rootInfo) {
          rootWinX = uiContext.px2vp(rootInfo.windowOffset.x);
          rootWinY = uiContext.px2vp(rootInfo.windowOffset.y);
        }
      }
      const xVp: number = Number(mochiPos.x) - rootWinX;
      const yVp: number = Number(mochiPos.y) - rootWinY;
      if (!Number.isFinite(xVp) || !Number.isFinite(yVp)) {
        return null;
      }
      return {
        x: xVp,
        y: yVp,
        width: wVp,
        height: hVp,
        radius: Math.min(wVp, hVp) / 2
      };
    } catch (err) {
      return null;
    }
  }

  /**
   * Derives the enclosing dock card rect directly from the live-measured Mochi FrameNode rect
   * so card & Mochi share the exact same window coordinate frame with 0px horizontal offset.
   */
  public deriveDockCardRectFromMochi(mochiRect: MeasuredRectVp, fallbackPillWidth: number): MeasuredRectVp {
    if (this.activeDockSlot === 'dock_chat') {
      return {
        x: mochiRect.x - (40 - mochiRect.width) / 2,
        y: mochiRect.y - (40 - mochiRect.height) / 2,
        width: 40,
        height: 40,
        radius: 20
      };
    }
    if (this.activeDockSlot === 'dock_orb') {
      return {
        x: mochiRect.x - (56 - mochiRect.width) / 2,
        y: mochiRect.y - (56 - mochiRect.height) / 2,
        width: 56,
        height: 56,
        radius: 28
      };
    }
    const pillW: number = fallbackPillWidth >= 80 ? fallbackPillWidth : 284;
    return {
      x: mochiRect.x - 10,
      y: mochiRect.y - (56 - mochiRect.height) / 2,
      width: pillW,
      height: 56,
      radius: 28
    };
  }

  /**
   * Measures a component's rect relative to a shared root container using HarmonyOS's
   * official ComponentUtils.getRectangleById() formula (cancelling window & safe-area offsets).
   */
  public static measureRectRelativeToRoot(
    uiContext: UIContext,
    targetId: string,
    rootId: string,
    fallbackRadius: number
  ): MeasuredRectVp | null {
    try {
      const utils = uiContext.getComponentUtils();
      const targetInfo: componentUtils.ComponentInfo = utils.getRectangleById(targetId);
      const rootInfo: componentUtils.ComponentInfo = utils.getRectangleById(rootId);
      if (!targetInfo || !rootInfo) {
        return null;
      }
      const rawW: number = targetInfo.size.width;
      const rawH: number = targetInfo.size.height;
      if (rawW <= 2 || rawH <= 2) {
        return null;
      }
      const sx: number = targetInfo.scale.x > 0 ? targetInfo.scale.x : 1;
      const sy: number = targetInfo.scale.y > 0 ? targetInfo.scale.y : 1;
      const wGap: number = rawW * (1 - sx) / 2;
      const hGap: number = rawH * (1 - sy) / 2;
      const tLeftPx: number = targetInfo.translate.x + targetInfo.windowOffset.x + wGap;
      const tTopPx: number = targetInfo.translate.y + targetInfo.windowOffset.y + hGap;
      const tWidthPx: number = rawW * sx;
      const tHeightPx: number = rawH * sy;

      const rLeftPx: number = rootInfo.translate.x + rootInfo.windowOffset.x;
      const rTopPx: number = rootInfo.translate.y + rootInfo.windowOffset.y;

      const xVp: number = uiContext.px2vp(tLeftPx - rLeftPx);
      const yVp: number = uiContext.px2vp(tTopPx - rTopPx);
      const wVp: number = uiContext.px2vp(tWidthPx);
      const hVp: number = uiContext.px2vp(tHeightPx);
      if (!Number.isFinite(xVp) || !Number.isFinite(yVp) || wVp < 8 || hVp < 8) {
        return null;
      }
      return {
        x: xVp,
        y: yVp,
        width: wVp,
        height: hVp,
        radius: Math.min(fallbackRadius, hVp / 2)
      };
    } catch (err) {
      return null;
    }
  }
}
