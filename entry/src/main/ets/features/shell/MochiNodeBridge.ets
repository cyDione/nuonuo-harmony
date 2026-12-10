import {
  BuilderNode,
  FrameNode,
  LayoutConstraint,
  NodeController,
  Position,
  Size,
  UIContext,
  typeNode
} from '@kit.ArkUI';
import { MochiStatus } from '../../core/api/Models';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { MochiMascot } from '../../shared/components/MochiMascot';
import {
  CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP,
  DOCK_BANNER_MOCHI_SLOT_SIZE_VP,
  DOCK_IDLE_MOCHI_SLOT_SIZE_VP,
  DOCK_ORB_MOCHI_SLOT_SIZE_VP,
  MochiSlotKey,
  isChatTitleMochiSlot,
  resolveExpectedMochiSlot
} from '../../shared/layout/ChatChromePolicy';
import {
  MOCHI_CANONICAL_HEIGHT_VP,
  MOCHI_CANONICAL_WIDTH_VP,
  MeasuredRectVp,
  SizeVp,
  computeMochiUniformScaleForSlot,
  deriveOriginCardRectFromMochi,
  rectFromTransformedCorners,
  resolveDefaultMochiSlotSize,
  unscaleRectAroundPivot
} from '../../shared/layout/MochiFlightGeometry';
import { NuonuoPalette, NuonuoTheme } from '../../shared/theme/NuonuoTheme';

export { MochiSlotKey, MeasuredRectVp, SizeVp };

@ObservedV2
export class MochiNodeState {
  @Trace public theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Trace public status: string = MochiStatus.IDLE;
  @Trace public reduceMotion: boolean = false;
  @Trace public voiceLevel: number = 0;
  @Trace public attachSeq: number = 0;
}

/**
 * ArkUI V2 host inside the migrating BuilderNode.
 * Always renders at the fixed canonical 67.6x49.4vp intrinsic size so migrating between
 * Chat header (67.6x49.4), flight (67.6x49.4), Companion (36x36), and non-chat
 * miniBar (38x38 / 34x34 / 32x32) NEVER triggers a Canvas resize or a 1-frame stale-size jump.
 */
@ComponentV2
struct SharedMochiNodeHost {
  @Param @Require state: MochiNodeState;
  @Local private session: SessionStore = StoreHub.get().session;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      MochiMascot({
        status: this.session.mochiStatus,
        orbSize: MOCHI_CANONICAL_WIDTH_VP,
        fillContainer: true,
        enableGlow: true,
        reduceMotion: this.session.reduceMotion,
        voiceLevel: this.session.voiceLevel,
        themeOverride: this.session.palette,
        attachSeq: this.state.attachSeq
      })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.None)
  }
}

@Builder
function buildSharedMochiNode(state: MochiNodeState) {
  Stack({ alignContent: Alignment.Center }) {
    SharedMochiNodeHost({ state: state })
  }
  .id('nuonuo_shared_mochi_core')
  .width(MOCHI_CANONICAL_WIDTH_VP)
  .height(MOCHI_CANONICAL_HEIGHT_VP)
  .hitTestBehavior(HitTestMode.None)
}

/**
 * Custom FrameNode carrier mounted permanently inside each slot's NodeContainer.
 * Forces its child scale wrapper (which hosts the single shared 67.6x49.4vp BuilderNode)
 * to ALWAYS measure at the exact canonical 67.6x49.4vp size, mathematically centered in
 * the slot and uniformly scaled to match the slot's 36:26 graphic dimensions.
 *
 * Because the carrier & scaleNode are already laid out and centered BEFORE migration,
 * frame 0 after appendChild(sharedFrameNode) has the exact same center and rendered
 * graphic scale as frame 1+ — eliminating the 1-frame top-left stale-size jump.
 */
class CenteredMochiCarrierNode extends FrameNode {
  private readonly ctx: UIContext;
  private readonly scaleNode: typeNode.Stack;
  private readonly fallbackWidthVp: number;
  private readonly fallbackHeightVp: number;
  private appliedScale: number = 1;
  private detachedOrDisposed: boolean = false;

  constructor(uiContext: UIContext, fallbackWidthVp: number, fallbackHeightVp: number) {
    super(uiContext);
    this.ctx = uiContext;
    this.fallbackWidthVp = fallbackWidthVp > 0 ? fallbackWidthVp : MOCHI_CANONICAL_WIDTH_VP;
    this.fallbackHeightVp = fallbackHeightVp > 0 ? fallbackHeightVp : MOCHI_CANONICAL_HEIGHT_VP;
    this.appliedScale = computeMochiUniformScaleForSlot(this.fallbackWidthVp, this.fallbackHeightVp);

    this.commonAttribute.clip(false).hitTestBehavior(HitTestMode.None);

    this.scaleNode = typeNode.createNode(uiContext, 'Stack');
    this.scaleNode.initialize({ alignContent: Alignment.Center });
    this.scaleNode.attribute
      .width(MOCHI_CANONICAL_WIDTH_VP)
      .height(MOCHI_CANONICAL_HEIGHT_VP)
      .clip(false)
      .hitTestBehavior(HitTestMode.None)
      .scale({ x: this.appliedScale, y: this.appliedScale });

    this.appendChild(this.scaleNode);
  }

  public canHost(): boolean {
    if (this.detachedOrDisposed) {
      return false;
    }
    try {
      return !this.isDisposed() && !this.scaleNode.isDisposed();
    } catch (err) {
      return false;
    }
  }

  public applySlotSizeVp(widthVp: number, heightVp: number): void {
    if (!this.canHost()) {
      return;
    }
    if (!Number.isFinite(widthVp) || !Number.isFinite(heightVp) || widthVp <= 4 || heightVp <= 4) {
      return;
    }
    const nextScale: number = computeMochiUniformScaleForSlot(widthVp, heightVp);
    if (Math.abs(nextScale - this.appliedScale) > 0.0005) {
      this.appliedScale = nextScale;
      try {
        if (!this.canHost()) {
          return;
        }
        this.scaleNode.attribute.scale({ x: nextScale, y: nextScale });
        this.scaleNode.invalidateAttributes();
      } catch (err) {
        // Ignore if node is mid-teardown
      }
    }
  }

  public onMeasure(constraint: LayoutConstraint): void {
    if (!this.canHost()) {
      return;
    }
    try {
      const rawW: number = constraint.maxSize.width;
      const rawH: number = constraint.maxSize.height;
      const slotWpx: number = (Number.isFinite(rawW) && rawW > 0 && rawW < 100000)
        ? rawW
        : Math.max(1, Math.round(this.ctx.vp2px(this.fallbackWidthVp)));
      const slotHpx: number = (Number.isFinite(rawH) && rawH > 0 && rawH < 100000)
        ? rawH
        : Math.max(1, Math.round(this.ctx.vp2px(this.fallbackHeightVp)));

      this.setMeasuredSize({ width: slotWpx, height: slotHpx });

      const slotWvp: number = this.ctx.px2vp(slotWpx);
      const slotHvp: number = this.ctx.px2vp(slotHpx);
      this.applySlotSizeVp(slotWvp, slotHvp);

      if (!this.canHost()) {
        return;
      }
      const childWpx: number = Math.max(1, Math.round(this.ctx.vp2px(MOCHI_CANONICAL_WIDTH_VP)));
      const childHpx: number = Math.max(1, Math.round(this.ctx.vp2px(MOCHI_CANONICAL_HEIGHT_VP)));
      const childConstraint: LayoutConstraint = {
        minSize: { width: childWpx, height: childHpx },
        maxSize: { width: childWpx, height: childHpx },
        percentReference: { width: childWpx, height: childHpx }
      };
      this.scaleNode.measure(childConstraint);
    } catch (err) {
      // ArkUI may still dispatch a queued measure pass after unbind/teardown; safely ignore
    }
  }

  public onLayout(position: Position): void {
    if (!this.canHost()) {
      return;
    }
    try {
      this.setLayoutPosition(position);
      if (!this.canHost()) {
        return;
      }
      const selfSize: Size = this.getMeasuredSize();
      const childSize: Size = this.scaleNode.getMeasuredSize();
      const ox: number = Math.round((selfSize.width - childSize.width) * 0.5);
      const oy: number = Math.round((selfSize.height - childSize.height) * 0.5);
      this.scaleNode.layout({ x: ox, y: oy });
    } catch (err) {
      // ArkUI may still dispatch a queued layout pass after unbind/teardown; safely ignore
    }
  }

  public attachSharedNode(shared: FrameNode): void {
    if (!this.canHost()) {
      return;
    }
    try {
      if (shared.isDisposed()) {
        return;
      }
      const currentParent: FrameNode | null = shared.getParent();
      if (currentParent === this.scaleNode) {
        return;
      }
      if (currentParent !== null) {
        try {
          if (!currentParent.isDisposed()) {
            currentParent.removeChild(shared);
          }
        } catch (err) {
          // Ignore if prior parent was already detached
        }
      }
      if (!this.canHost() || shared.isDisposed()) {
        return;
      }
      this.scaleNode.appendChild(shared);
      this.scaleNode.invalidateAttributes();
    } catch (err) {
      // Ignore transient tree errors during page teardown
    }
  }

  public detachSharedNode(shared: FrameNode | null): void {
    if (shared === null) {
      return;
    }
    try {
      if (this.isDisposed() || this.scaleNode.isDisposed() || shared.isDisposed()) {
        return;
      }
      if (shared.getParent() === this.scaleNode) {
        this.scaleNode.removeChild(shared);
      }
    } catch (err) {
      // Ignore teardown errors
    }
  }

  public markDetached(shared: FrameNode | null): void {
    this.detachedOrDisposed = true;
    this.detachSharedNode(shared);
  }

  public disposeCarrier(shared: FrameNode | null): void {
    this.detachedOrDisposed = true;
    this.detachSharedNode(shared);
    try {
      if (!this.isDisposed()) {
        this.clearChildren();
      }
    } catch (err) {
      // ignore
    }
    try {
      if (!this.scaleNode.isDisposed()) {
        this.scaleNode.dispose();
      }
    } catch (err) {
      // ignore
    }
    try {
      if (!this.isDisposed()) {
        this.dispose();
      }
    } catch (err) {
      // ignore
    }
  }
}

/**
 * Dedicated 1:1 NodeController bound to a single NodeContainer slot.
 * Keeps its CenteredMochiCarrierNode mounted and laid out so migrating the single
 * shared 67.6x49.4vp Mochi BuilderNode into this slot is a synchronous removeChild/appendChild
 * with zero layout-lag frame and zero stale size.
 */
export class MochiSlotController extends NodeController {
  public readonly key: MochiSlotKey;
  private readonly bridge: MochiNodeBridge;
  private owned: boolean = false;
  private carrier: CenteredMochiCarrierNode | null = null;
  private lastSizeVp: SizeVp;

  constructor(bridge: MochiNodeBridge, key: MochiSlotKey) {
    super();
    this.bridge = bridge;
    this.key = key;
    this.lastSizeVp = resolveDefaultMochiSlotSize(key);
  }

  public isOwned(): boolean {
    return this.owned;
  }

  public getLastSizeVp(): SizeVp {
    return this.lastSizeVp;
  }

  public setOwned(flag: boolean): void {
    if (this.owned === flag) {
      if (flag && this.carrier !== null && this.carrier.canHost()) {
        const shared: FrameNode | null = this.bridge.ensureSharedFrameNodeWithCachedContext();
        if (shared !== null) {
          this.carrier.attachSharedNode(shared);
        }
      }
      return;
    }
    this.owned = flag;
    if (!flag) {
      if (this.carrier !== null) {
        this.carrier.detachSharedNode(this.bridge.getExistingSharedFrameNode());
      }
      return;
    }
    if (this.carrier !== null && this.carrier.canHost()) {
      const shared: FrameNode | null = this.bridge.ensureSharedFrameNodeWithCachedContext();
      if (shared !== null) {
        this.carrier.attachSharedNode(shared);
        return;
      }
    }
    try {
      this.rebuild();
    } catch (err) {
      // NodeContainer may not be bound yet; makeNode will attach once mounted
    }
  }

  public forceSyncAttachment(): void {
    if (!this.owned) {
      return;
    }
    if (this.carrier !== null && this.carrier.canHost()) {
      const shared: FrameNode | null = this.bridge.ensureSharedFrameNodeWithCachedContext();
      if (shared !== null) {
        this.carrier.attachSharedNode(shared);
      }
    } else {
      try {
        this.rebuild();
      } catch (err) {
        // ignore if unbound
      }
    }
  }

  public disposeSlot(): void {
    this.owned = false;
    if (this.carrier !== null) {
      const oldCarrier: CenteredMochiCarrierNode = this.carrier;
      this.carrier = null;
      oldCarrier.disposeCarrier(this.bridge.getExistingSharedFrameNode());
    }
  }

  makeNode(uiContext: UIContext): FrameNode | null {
    if (!uiContext) {
      return null;
    }
    this.bridge.captureUiContext(uiContext);
    if (this.carrier === null || !this.carrier.canHost()) {
      this.carrier = new CenteredMochiCarrierNode(
        uiContext,
        this.lastSizeVp.width,
        this.lastSizeVp.height
      );
    }
    if (this.owned) {
      const shared: FrameNode | null = this.bridge.ensureSharedFrameNode(uiContext);
      if (shared !== null) {
        this.carrier.attachSharedNode(shared);
      }
    } else {
      this.carrier.detachSharedNode(this.bridge.getExistingSharedFrameNode());
    }
    return this.carrier;
  }

  aboutToResize(size: Size): void {
    if (Number.isFinite(size.width) && Number.isFinite(size.height) && size.width > 4 && size.height > 4) {
      this.lastSizeVp = { width: size.width, height: size.height };
      if (this.carrier !== null && this.carrier.canHost()) {
        this.carrier.applySlotSizeVp(size.width, size.height);
      }
      this.bridge.notifySlotResized(this.key, size.width, size.height);
    }
  }

  onAttach(): void {
    this.bridge.notifySlotAttached(this.key);
  }

  onUnbind(): void {
    if (this.carrier !== null) {
      const oldCarrier: CenteredMochiCarrierNode = this.carrier;
      this.carrier = null;
      // Detach the single shared Mochi BuilderNode immediately so it stays alive for the next host,
      // mark the carrier inactive so any queued ArkUI onMeasure/onLayout callback exits cleanly,
      // and defer native FrameNode.dispose() until after the current layout frame finishes.
      oldCarrier.markDetached(this.bridge.getExistingSharedFrameNode());
      this.bridge.scheduleDeferredCarrierDispose(oldCarrier);
    }
  }
}

/**
 * Official HarmonyOS NodeController + custom CenteredMochiCarrierNode migration bridge
 * for the single Mochi mascot entity. Guarantees only ONE Mochi FrameNode (fixed 67.6x49.4vp)
 * exists on screen at any instant across Chat top circular button, non-chat HdsTabs.miniBar,
 * the persistent GPU flight layer, and CompanionSheet.
 */
export class MochiNodeBridge {
  public readonly state: MochiNodeState = new MochiNodeState();

  public readonly titleChatFolded: MochiSlotController;
  public readonly titleChatUnfolded: MochiSlotController;
  public readonly dockOrb: MochiSlotController;
  public readonly dockTask: MochiSlotController;
  public readonly dockIdle: MochiSlotController;
  public readonly dockApproval: MochiSlotController;
  public readonly dockTts: MochiSlotController;
  public readonly flight: MochiSlotController;
  public readonly companion: MochiSlotController;

  private sharedNode: BuilderNode<[MochiNodeState]> | null = null;
  private cachedUiContext: UIContext | null = null;
  private activeHost: MochiSlotKey = 'title_chat_folded';
  private activeDockSlot: MochiSlotKey = 'title_chat_folded';
  private companionSlotReadyListener: ((size: SizeVp) => void) | null = null;
  private dockSlotReadyListener: ((key: MochiSlotKey) => void) | null = null;
  private pendingDisposeCarriers: Array<CenteredMochiCarrierNode> = [];
  private pendingDisposeTimerId: number = -1;

  constructor() {
    this.titleChatFolded = new MochiSlotController(this, 'title_chat_folded');
    this.titleChatUnfolded = new MochiSlotController(this, 'title_chat_unfolded');
    this.dockOrb = new MochiSlotController(this, 'dock_orb');
    this.dockTask = new MochiSlotController(this, 'dock_task');
    this.dockIdle = new MochiSlotController(this, 'dock_idle');
    this.dockApproval = new MochiSlotController(this, 'dock_approval');
    this.dockTts = new MochiSlotController(this, 'dock_tts');
    this.flight = new MochiSlotController(this, 'flight');
    this.companion = new MochiSlotController(this, 'companion');
    this.titleChatFolded.setOwned(true);
  }

  public setCompanionSlotReadyListener(listener: ((size: SizeVp) => void) | null): void {
    this.companionSlotReadyListener = listener;
  }

  public setDockSlotReadyListener(listener: ((key: MochiSlotKey) => void) | null): void {
    this.dockSlotReadyListener = listener;
  }

  public captureUiContext(uiContext: UIContext): void {
    if (uiContext) {
      this.cachedUiContext = uiContext;
    }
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
    if (this.sharedNode !== null) {
      try {
        this.sharedNode.update(this.state);
      } catch (err) {
        // Ignore if node is mid-dispose
      }
    }
  }

  public getExistingSharedFrameNode(): FrameNode | null {
    if (this.sharedNode === null) {
      return null;
    }
    try {
      const fn: FrameNode | null = this.sharedNode.getFrameNode();
      if (fn !== null && !fn.isDisposed()) {
        return fn;
      }
    } catch (err) {
      // ignore
    }
    return null;
  }

  public ensureSharedFrameNodeWithCachedContext(): FrameNode | null {
    const existing: FrameNode | null = this.getExistingSharedFrameNode();
    if (existing !== null) {
      return existing;
    }
    if (this.cachedUiContext !== null) {
      return this.ensureSharedFrameNode(this.cachedUiContext);
    }
    return null;
  }

  public ensureSharedFrameNode(uiContext: UIContext): FrameNode | null {
    this.captureUiContext(uiContext);
    if (this.sharedNode === null) {
      this.sharedNode = new BuilderNode<[MochiNodeState]>(uiContext);
      this.sharedNode.build(wrapBuilder<[MochiNodeState]>(buildSharedMochiNode), this.state);
    }
    return this.getExistingSharedFrameNode();
  }

  public getActiveHost(): MochiSlotKey {
    return this.activeHost;
  }

  public getActiveDockSlot(): MochiSlotKey {
    return this.activeDockSlot;
  }

  public getActiveDockAnchorId(): string {
    if (this.activeDockSlot === 'title_chat_folded') {
      return 'nuonuo_mochi_slot_title_chat';
    }
    if (this.activeDockSlot === 'title_chat_unfolded') {
      return 'nuonuo_mochi_slot_title_chat_unfolded';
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
    return 'nuonuo_mochi_slot_orb';
  }

  public getActiveDockCardId(): string {
    if (this.activeDockSlot === 'title_chat_folded') {
      return 'nuonuo_chat_header_mochi_circle';
    }
    if (this.activeDockSlot === 'title_chat_unfolded') {
      return 'nuonuo_chat_header_mochi_circle_unfolded';
    }
    if (this.activeDockSlot === 'dock_orb') {
      return 'nuonuo_mochi_card_orb';
    }
    return 'nuonuo_mochi_pill';
  }

  public getActiveDockCardRadius(): number {
    return isChatTitleMochiSlot(this.activeDockSlot)
      ? CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP * 0.5
      : 28;
  }

  public getActiveDockMochiSize(): number {
    if (isChatTitleMochiSlot(this.activeDockSlot)) {
      return MOCHI_CANONICAL_WIDTH_VP;
    }
    if (this.activeDockSlot === 'dock_orb') {
      return DOCK_ORB_MOCHI_SLOT_SIZE_VP;
    }
    if (this.activeDockSlot === 'dock_idle') {
      return DOCK_IDLE_MOCHI_SLOT_SIZE_VP;
    }
    return DOCK_BANNER_MOCHI_SLOT_SIZE_VP;
  }

  public migrateTo(target: MochiSlotKey): void {
    const prevKey: MochiSlotKey = this.activeHost;
    if (prevKey === target) {
      const curr: MochiSlotController = this.getController(target);
      curr.setOwned(true);
      return;
    }
    // Strictly detach from previous carrier first so the shared BuilderNode never has two parents.
    this.getController(prevKey).setOwned(false);
    this.activeHost = target;
    this.getController(target).setOwned(true);
    this.state.attachSeq += 1;
  }

  public migrateBackToDock(): void {
    this.migrateTo(this.activeDockSlot);
  }

  public syncDockSlotForTab(
    targetTabIndex: number,
    miniBarExpanded: boolean,
    miniBarMode: string,
    voiceRecording: boolean,
    isUnfolded: boolean = false,
    hasRunningTicket: boolean = false
  ): void {
    const expected: MochiSlotKey = resolveExpectedMochiSlot(
      targetTabIndex,
      miniBarExpanded,
      miniBarMode,
      voiceRecording,
      isUnfolded,
      hasRunningTicket
    );
    this.activeDockSlot = expected;
    if (this.activeHost !== 'flight' && this.activeHost !== 'companion') {
      this.migrateTo(expected);
    }
  }

  public notifySlotResized(key: MochiSlotKey, widthVp: number, heightVp: number): void {
    if (key === 'companion' && this.companionSlotReadyListener !== null) {
      this.companionSlotReadyListener({ width: widthVp, height: heightVp });
      return;
    }
    if (key !== 'flight' && key !== 'companion' && key === this.activeDockSlot && this.dockSlotReadyListener !== null) {
      this.dockSlotReadyListener(key);
    }
  }

  public notifySlotAttached(key: MochiSlotKey): void {
    if (key !== 'flight' && key !== 'companion') {
      // Prevent stale exiting slots from a different tab domain (Chat header vs non-chat dock)
      // from stealing ownership during cross-tab transition overlap.
      if (isChatTitleMochiSlot(key) !== isChatTitleMochiSlot(this.activeDockSlot)) {
        return;
      }
      if (isChatTitleMochiSlot(key) && key !== this.activeDockSlot) {
        return;
      }
      this.activeDockSlot = key;
      if (this.activeHost !== 'flight' && this.activeHost !== 'companion') {
        this.migrateTo(key);
        this.getController(key).forceSyncAttachment();
      }
      this.state.attachSeq += 1;
      if (this.dockSlotReadyListener !== null) {
        this.dockSlotReadyListener(key);
      }
      return;
    }
    if (key === this.activeHost) {
      this.getController(key).forceSyncAttachment();
      this.state.attachSeq += 1;
    }
  }

  public scheduleDeferredCarrierDispose(carrier: CenteredMochiCarrierNode): void {
    this.pendingDisposeCarriers.push(carrier);
    if (this.pendingDisposeTimerId >= 0) {
      return;
    }
    this.pendingDisposeTimerId = setTimeout(() => {
      this.pendingDisposeTimerId = -1;
      this.flushDeferredCarrierDisposes();
    }, 150);
  }

  private flushDeferredCarrierDisposes(): void {
    if (this.pendingDisposeCarriers.length === 0) {
      return;
    }
    const batch: Array<CenteredMochiCarrierNode> = this.pendingDisposeCarriers.slice();
    this.pendingDisposeCarriers = [];
    const shared: FrameNode | null = this.getExistingSharedFrameNode();
    for (let i: number = 0; i < batch.length; i++) {
      batch[i].disposeCarrier(shared);
    }
  }

  public dispose(): void {
    this.companionSlotReadyListener = null;
    this.dockSlotReadyListener = null;
    if (this.pendingDisposeTimerId >= 0) {
      clearTimeout(this.pendingDisposeTimerId);
      this.pendingDisposeTimerId = -1;
    }
    this.flushDeferredCarrierDisposes();
    this.titleChatFolded.disposeSlot();
    this.titleChatUnfolded.disposeSlot();
    this.dockOrb.disposeSlot();
    this.dockTask.disposeSlot();
    this.dockIdle.disposeSlot();
    this.dockApproval.disposeSlot();
    this.dockTts.disposeSlot();
    this.flight.disposeSlot();
    this.companion.disposeSlot();
    if (this.sharedNode !== null) {
      try {
        this.sharedNode.dispose();
      } catch (err) {
        // ignore dispose error on teardown
      }
      this.sharedNode = null;
    }
    this.cachedUiContext = null;
  }

  private getController(key: MochiSlotKey): MochiSlotController {
    if (key === 'title_chat_folded') {
      return this.titleChatFolded;
    }
    if (key === 'title_chat_unfolded') {
      return this.titleChatUnfolded;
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
    return this.dockOrb;
  }

  /**
   * Measures a component's unscaled layout size in vp directly from its attached FrameNode.
   * FrameNode.getMeasuredSize() is strictly in px; this helper converts to vp via UIContext.px2vp().
   */
  public static measureNodeLayoutSizeVp(uiContext: UIContext, targetId: string): SizeVp | null {
    try {
      const node: FrameNode | null = uiContext.getAttachedFrameNodeById(targetId);
      if (node === null || node.isDisposed()) {
        return null;
      }
      const sizePx: Size = node.getMeasuredSize();
      const wVp: number = uiContext.px2vp(sizePx.width);
      const hVp: number = uiContext.px2vp(sizePx.height);
      if (!Number.isFinite(wVp) || !Number.isFinite(hVp) || wVp < 4 || hVp < 4) {
        return null;
      }
      return { width: wVp, height: hVp };
    } catch (err) {
      return null;
    }
  }

  /**
   * Measures a target node's transformed bounding box directly in an ancestor container's
   * local coordinate space using FrameNode.convertPosition() on both (0, 0) and (layoutW, layoutH).
   *
   * Key guarantees:
   * - Measuring against 'nuonuo_shell_nav_host' bypasses HdsNavigation's backdrop scale(1 - 0.035*p)
   *   AND includes HdsTabs.miniBar's C++ horizontal translate AND cancels global narrow-screen root X offset!
   * - Measuring against 'nuonuo_companion_content_host' bypasses morph_card's position & contentScale
   *   so 'nuonuo_companion_mochi_slot' resolves to its exact resting (p = 1) rect even at p = 0!
   * - Falls back cleanly to convertPositionToWindow() / getPositionToWindowWithTransform() relative
   *   to 'nuonuo_shell_root', with observed-scale validation before any backdrop unscaling.
   */
  public static measureNodeRectInContainer(
    uiContext: UIContext,
    targetId: string,
    containerId: string,
    rootId: string,
    fallbackRadius: number,
    backdropScaleIfRootFallback: number = 1,
    rootWidthVp: number = 0,
    rootHeightVp: number = 0,
    containerOffsetX: number = 0,
    containerOffsetY: number = 0
  ): MeasuredRectVp | null {
    try {
      const targetNode: FrameNode | null = uiContext.getAttachedFrameNodeById(targetId);
      if (targetNode === null || targetNode.isDisposed()) {
        return null;
      }
      const sizePx: Size = targetNode.getMeasuredSize();
      const layoutW: number = uiContext.px2vp(sizePx.width);
      const layoutH: number = uiContext.px2vp(sizePx.height);
      if (!Number.isFinite(layoutW) || !Number.isFinite(layoutH) || layoutW < 4 || layoutH < 4) {
        return null;
      }

      // Layer 1: Direct conversion into target container's local coordinate system (immune to container's own scale/position)
      const containerNode: FrameNode | null = containerId.length > 0
        ? uiContext.getAttachedFrameNodeById(containerId)
        : null;
      if (containerNode !== null && !containerNode.isDisposed()) {
        try {
          const p0: Position = targetNode.convertPosition({ x: 0, y: 0 }, containerNode);
          const p1: Position = targetNode.convertPosition({ x: layoutW, y: layoutH }, containerNode);
          const localRect: MeasuredRectVp | null = rectFromTransformedCorners(
            Number(p0.x) + containerOffsetX,
            Number(p0.y) + containerOffsetY,
            Number(p1.x) + containerOffsetX,
            Number(p1.y) + containerOffsetY,
            fallbackRadius
          );
          if (localRect !== null) {
            return localRect;
          }
        } catch (err) {
          // Fall through if target & container do not share a direct ancestor in HDS internal subtree
        }
      }

      // Layer 2: Window-space two-corner conversion minus root window origin (cancels global narrow-screen X/Y offset)
      const rootNode: FrameNode | null = uiContext.getAttachedFrameNodeById(rootId);
      let rootWinX: number = 0;
      let rootWinY: number = 0;
      if (rootNode !== null && !rootNode.isDisposed()) {
        try {
          const rWin: Position = rootNode.convertPositionToWindow({ x: 0, y: 0 });
          rootWinX = Number(rWin.x);
          rootWinY = Number(rWin.y);
        } catch (err) {
          const rPos: Position = rootNode.getPositionToWindowWithTransform();
          rootWinX = Number(rPos.x);
          rootWinY = Number(rPos.y);
        }
      }

      try {
        const w0: Position = targetNode.convertPositionToWindow({ x: 0, y: 0 });
        const w1: Position = targetNode.convertPositionToWindow({ x: layoutW, y: layoutH });
        const winRect: MeasuredRectVp | null = rectFromTransformedCorners(
          Number(w0.x) - rootWinX,
          Number(w0.y) - rootWinY,
          Number(w1.x) - rootWinX,
          Number(w1.y) - rootWinY,
          fallbackRadius
        );
        if (winRect !== null) {
          if (backdropScaleIfRootFallback > 0.05 &&
            Math.abs(backdropScaleIfRootFallback - 1.0) > 0.002 &&
            rootWidthVp > 100 &&
            rootHeightVp > 100) {
            const observedScaleX: number = winRect.width / layoutW;
            const matchesBackdrop: boolean = Math.abs(observedScaleX - backdropScaleIfRootFallback) <
              Math.abs(observedScaleX - 1.0);
            if (matchesBackdrop) {
              return unscaleRectAroundPivot(
                winRect,
                backdropScaleIfRootFallback,
                backdropScaleIfRootFallback,
                rootWidthVp * 0.5,
                rootHeightVp * 0.5
              );
            }
          }
          return winRect;
        }
      } catch (err) {
        // Fall through to Layer 3
      }

      // Layer 3: getPositionToWindowWithTransform (vp) + getMeasuredSize (px -> vp)
      const posWin: Position = targetNode.getPositionToWindowWithTransform();
      const xVp: number = Number(posWin.x) - rootWinX;
      const yVp: number = Number(posWin.y) - rootWinY;
      if (!Number.isFinite(xVp) || !Number.isFinite(yVp)) {
        return null;
      }
      return {
        x: xVp,
        y: yVp,
        width: layoutW,
        height: layoutH,
        radius: Math.min(fallbackRadius, Math.min(layoutW, layoutH) * 0.5)
      };
    } catch (err) {
      return null;
    }
  }

  /**
   * Measures the currently mounted shared Mochi FrameNode's visual rect relative to rootId
   * using two-corner convertPosition so carrier scaling and HdsTabs C++ transforms are included.
   */
  public measureLiveSharedMochiRelativeToRoot(uiContext: UIContext, rootId: string): MeasuredRectVp | null {
    const mochiFrame: FrameNode | null = this.getExistingSharedFrameNode();
    if (mochiFrame === null) {
      return null;
    }
    try {
      const sizePx: Size = mochiFrame.getMeasuredSize();
      const layoutW: number = uiContext.px2vp(sizePx.width);
      const layoutH: number = uiContext.px2vp(sizePx.height);
      if (!Number.isFinite(layoutW) || !Number.isFinite(layoutH) || layoutW < 8 || layoutH < 8) {
        return null;
      }
      const rootFrame: FrameNode | null = uiContext.getAttachedFrameNodeById(rootId);
      if (rootFrame !== null && !rootFrame.isDisposed()) {
        try {
          const p0: Position = mochiFrame.convertPosition({ x: 0, y: 0 }, rootFrame);
          const p1: Position = mochiFrame.convertPosition({ x: layoutW, y: layoutH }, rootFrame);
          const converted: MeasuredRectVp | null = rectFromTransformedCorners(
            Number(p0.x),
            Number(p0.y),
            Number(p1.x),
            Number(p1.y),
            Math.min(layoutW, layoutH) * 0.5
          );
          if (converted !== null) {
            return converted;
          }
        } catch (err) {
          // Fall through to window-space fallback
        }
      }
      const w0: Position = mochiFrame.convertPositionToWindow({ x: 0, y: 0 });
      const w1: Position = mochiFrame.convertPositionToWindow({ x: layoutW, y: layoutH });
      let rootWinX: number = 0;
      let rootWinY: number = 0;
      if (rootFrame !== null && !rootFrame.isDisposed()) {
        const rWin: Position = rootFrame.convertPositionToWindow({ x: 0, y: 0 });
        rootWinX = Number(rWin.x);
        rootWinY = Number(rWin.y);
      }
      return rectFromTransformedCorners(
        Number(w0.x) - rootWinX,
        Number(w0.y) - rootWinY,
        Number(w1.x) - rootWinX,
        Number(w1.y) - rootWinY,
        Math.min(layoutW, layoutH) * 0.5
      );
    } catch (err) {
      return null;
    }
  }

  /**
   * Derives the enclosing origin card rect from a measured Mochi slot rect.
   */
  public deriveDockCardRectFromMochi(
    mochiRect: MeasuredRectVp,
    fallbackPillWidth: number,
    _isChatInputExpanded: boolean = true
  ): MeasuredRectVp {
    return deriveOriginCardRectFromMochi(this.activeDockSlot, mochiRect, fallbackPillWidth);
  }

  /**
   * Measures a component's rect relative to rootId strictly in vp using FrameNode APIs
   * (avoiding ComponentUtils's vp-vs-px translate/windowOffset mismatch and missing ancestor transforms).
   */
  public static measureRectRelativeToRoot(
    uiContext: UIContext,
    targetId: string,
    rootId: string,
    fallbackRadius: number
  ): MeasuredRectVp | null {
    return MochiNodeBridge.measureNodeRectInContainer(
      uiContext,
      targetId,
      rootId,
      rootId,
      fallbackRadius
    );
  }
}
