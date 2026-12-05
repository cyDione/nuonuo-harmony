import { common } from '@kit.AbilityKit';
import { AnimatorOptions, AnimatorResult, ComponentContent, LengthMetrics, curves } from '@kit.ArkUI';
import {
  DividerShowType,
  HdsAnimationMode,
  HdsBarLayoutMode,
  HdsBarStyle,
  HdsNavigation,
  HdsNavigationMenuContentOptions,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleMode,
  HdsSnackBar,
  HdsTabs,
  HdsTabsBarChangeMode,
  HdsTabsController,
  SnackBarOperationType,
  hdsMaterial
} from '@kit.UIDesignKit';
import {
  AttachmentItem,
  CompanionSheetTab,
  ConversationItem,
  NavRouteParam,
  RootTab,
  SecondaryRoutes
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ChatStore } from '../../core/store/ChatStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { resolveLucideResource } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoTheme,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { AttachmentPickerHelper } from '../chat/AttachmentPickerHelper';
import { ChatPage } from '../chat/ChatPage';
import { SideChatPage } from '../chat/SideChatPage';
import { ThreadQuickList } from '../chat/ThreadQuickSheet';
import { CompanionSheet } from '../companion/CompanionSheet';
import { MemoriesPage } from '../companion/MemoriesPage';
import { MoodDetailPage } from '../companion/MoodDetailPage';
import { ArtifactPreviewPage } from '../feed/ArtifactPreviewPage';
import { FeedPage } from '../feed/FeedPage';
import { ProgressPage } from '../progress/ProgressPage';
import {
  AppearanceSettingsPage,
  DevicesSessionsPage,
  ModelRoutingPage,
  NotificationsSettingsPage,
  PermissionsSettingsPage,
  ProactiveSettingsPage,
  ProvidersUsagePage,
  SkillsSettingsPage,
  SourcesRoutinesPage
} from '../settings/SettingsDetailPages';
import { SettingsHubPage } from '../settings/SettingsHubPage';
import { ConnectServerDestination } from '../welcome/ConnectServerView';
import { MeasuredRectVp, MochiNodeBridge } from './MochiNodeBridge';
import {
  MochiAnchorRect,
  MochiDockState,
  NuonuoTabItem,
  TitleBarState,
  buildMochiMiniBarHost,
  buildNuonuoTitleBarHost
} from './NuonuoDockViews';

/**
 * Root HDS-First application shell for HarmonyOS API 26.
 * - Outer HdsNavigation (Stack) with native GRADIENT_BLUR titleBar, top-right Settings Lucide menu,
 *   and dynamic per-tab bindToScrollable([activeTabScroller]) per official faqs-arkui-1095.
 * - Floating 3-tab HdsTabs (聊天 · 动态 · 计划) with symmetric barWidth/miniBarWidth and native
 *   miniBar hosting Mochi orb:
 *   - Folded tap -> expands Mochi pill & shrinks TabBar into a circular orb with matching gap.
 *   - Expanded tap or swipe-up -> official native HarmonyOS geometryTransition + bindContentCover
 *     (ModalTransition.NONE) shared-element morph into full-screen Companion and exact return.
 *   - Keyboard open or secondary route push -> native applyHideAnimation / applyShowAnimation.
 */
@ComponentV2
export struct NuonuoShell {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private router: AppRouter = AppRouter.get();
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private currentTabIndex: number = RootTab.CHAT as number;
  @Local private tabTransitionDir: number = 1;
  @Local private threadSheetOpen: boolean = false;
  @Local private materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  @Local private dockUploading: boolean = false;
  @Local private creatingSideChat: boolean = false;
  @Local private foldedInputFocused: boolean = false;
  @Local private navBarVisible: boolean = true;
  @Local private foldedSmallMiniBarWidth: number = 310;
  @Local private foldedMediumMiniBarWidth: number = 366;
  @Local private foldedDockShiftXVp: number = 0;
  @Local private foldedBarOpacity: number = 1;
  @Local private unfoldedLargeMiniBarWidth: number = 640;
  @Local private unfoldedBarSideMargin: number = 14;
  @Local private companionMounted: boolean = false;
  @Local private companionMorphProgress: number = 0;
  @Local private mochiFlightVisible: boolean = false;
  @Local private rootWidthVp: number = 390;
  @Local private rootHeightVp: number = 844;
  @Local private rootGlobalY: number = 0;

  private readonly tabsController: HdsTabsController = new HdsTabsController();
  private readonly chatScroller: Scroller = new Scroller();
  private readonly feedScroller: Scroller = new Scroller();
  private readonly planScroller: Scroller = new Scroller();
  private readonly dockState: MochiDockState = new MochiDockState();
  private readonly titleBarState: TitleBarState = new TitleBarState();
  private readonly mochiBridge: MochiNodeBridge = new MochiNodeBridge();
  private miniBarExpandedVisual: boolean = true;
  private miniBarUserExpanded: boolean = false;
  private chatTabExpandedByUser: boolean = false;
  private appliedMiniBarStyle: HdsBarStyle = HdsBarStyle.EXPAND;
  private miniBarContent: ComponentContent<Object> | null = null;
  private titleBarContent: ComponentContent<Object> | null = null;
  private snackBar: HdsSnackBar | null = null;
  private dockAnimator: AnimatorResult | null = null;
  private dockVoiceTouchStartY: number = 0;
  private foldedInputFocusedAtMs: number = 0;
  private foldedFocusProgress: number = 0;
  private lastTabBarExpandMs: number = 0;
  private foldedFocusAnimator: AnimatorResult | null = null;
  private rootGlobalX: number = 0;
  private mochiAnchor: MochiAnchorRect = { x: 320, y: 760, width: 40, height: 40, radius: 20, fromWindow: false };
  private hasMeasuredMochiAnchor: boolean = false;
  private originMochiRect: MeasuredRectVp = { x: 326, y: 562, width: 28, height: 28, radius: 14 };
  private originCardRect: MeasuredRectVp = { x: 320, y: 556, width: 40, height: 40, radius: 20 };
  private targetMochiRect: MeasuredRectVp = { x: 18, y: 11, width: 34, height: 34, radius: 17 };
  private hasMeasuredTargetMochi: boolean = false;
  private morphAnimToken: number = 0;

  aboutToAppear(): void {
    try {
      const types: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
      if (types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0) {
        this.materialLevel = hdsMaterial.MaterialLevel.EXQUISITE;
      } else {
        this.materialLevel = hdsMaterial.MaterialLevel.SMOOTH;
      }
    } catch (err) {
      this.materialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
    }
    try {
      this.snackBar = new HdsSnackBar(this.getUIContext());
    } catch (err) {
      this.snackBar = null;
    }
    this.initDockBridge();
    this.initTitleBarBridge();
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncFoldedMiniBarGeometry(false);
    this.syncMiniBarExpansion(false, true);
  }

  aboutToDisappear(): void {
    this.stopDockAnimator();
    this.stopFoldedFocusAnimator();
    this.mochiBridge.dispose();
    if (this.miniBarContent !== null) {
      try {
        this.miniBarContent.dispose();
      } catch (err) {
        // ignore
      }
      this.miniBarContent = null;
    }
    if (this.titleBarContent !== null) {
      try {
        this.titleBarContent.dispose();
      } catch (err) {
        // ignore
      }
      this.titleBarContent = null;
    }
  }

  private initTitleBarBridge(): void {
    this.titleBarState.theme = this.theme;
    this.titleBarState.currentTabIndex = this.currentTabIndex;
    this.titleBarState.tabTransitionDir = this.tabTransitionDir;
    this.titleBarState.creatingSideChat = this.creatingSideChat;
    this.titleBarState.onCreateSideChat = () => {
      this.createAndOpenSideChatFromBar();
    };
    this.titleBarState.onOpenThreadSheet = () => {
      this.openThreadSheet();
    };
    try {
      this.titleBarContent = new ComponentContent<Object>(
        this.getUIContext(),
        wrapBuilder<[Object]>(buildNuonuoTitleBarHost),
        this.titleBarState
      );
    } catch (err) {
      this.titleBarContent = null;
    }
  }

  private openThreadSheet(): void {
    if (this.winUtil.isKeyboardOpen || this.foldedInputFocused) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
    }
    this.handleDockInputFocusChange(false);
    if (this.threadSheetOpen) {
      // Recover if a prior dismiss transition left the flag stale
      this.threadSheetOpen = false;
      setTimeout(() => {
        this.threadSheetOpen = true;
      }, 32);
      return;
    }
    this.threadSheetOpen = true;
  }

  private initDockBridge(): void {
    this.mochiBridge.syncState(
      this.theme,
      this.session.mochiStatus,
      this.session.reduceMotion,
      this.session.voiceLevel
    );
    this.dockState.mochiBridge = this.mochiBridge;
    this.dockState.theme = this.theme;
    this.dockState.currentTabIndex = this.currentTabIndex;
    this.dockState.miniBarExpandedVisual = this.miniBarExpandedVisual;
    this.dockState.dockUploading = this.dockUploading;
    this.dockState.onPickAttachment = () => {
      this.pickAttachmentFromDock();
    };
    this.dockState.onSend = () => {
      this.sendFromDock();
    };
    this.dockState.onStartVoice = () => {
      this.startDockVoiceRecording();
    };
    this.dockState.onVoiceTouch = (event: TouchEvent) => {
      this.handleDockVoiceTouch(event);
    };
    this.dockState.onOpenCompanion = (tab: CompanionSheetTab) => {
      this.openCompanionWithMorph(tab);
    };
    this.dockState.onUpdateMochiAnchor = (rect: MochiAnchorRect) => {
      this.mochiAnchor = rect;
      this.hasMeasuredMochiAnchor = true;
    };
    this.dockState.onCompanionDragStart = (tab: CompanionSheetTab) => {
      this.startCompanionDrag(tab);
    };
    this.dockState.onCompanionDragMove = (dyUpVp: number) => {
      this.updateCompanionDrag(dyUpVp);
    };
    this.dockState.onCompanionDragEnd = (dyUpVp: number, velocityUpVpSec: number) => {
      this.finishCompanionDrag(dyUpVp, velocityUpVpSec);
    };
    this.dockState.onExpandFromOrb = () => {
      this.expandMiniBarFromOrb();
    };
    this.dockState.onStopTts = () => {
      StoreHub.get().stopTts().catch(() => {});
    };
    this.dockState.onStop = () => {
      StoreHub.get().stopConversation(this.getActiveConversationId()).catch(() => {});
    };
    this.dockState.onInputFocusChange = (focused: boolean) => {
      this.handleDockInputFocusChange(focused);
    };
    try {
      this.miniBarContent = new ComponentContent<Object>(
        this.getUIContext(),
        wrapBuilder<[Object]>(buildMochiMiniBarHost),
        this.dockState
      );
    } catch (err) {
      this.miniBarContent = null;
    }
  }

  @Monitor('theme')
  onThemeChanged(): void {
    this.dockState.theme = this.theme;
    this.titleBarState.theme = this.theme;
    this.mochiBridge.syncState(
      this.theme,
      this.session.mochiStatus,
      this.session.reduceMotion,
      this.session.voiceLevel
    );
  }

  @Monitor('session.mochiStatus', 'session.reduceMotion', 'session.voiceLevel')
  onMochiVisualStateChanged(): void {
    this.mochiBridge.syncState(
      this.theme,
      this.session.mochiStatus,
      this.session.reduceMotion,
      this.session.voiceLevel
    );
  }

  private stopDockAnimator(): void {
    if (this.dockAnimator !== null) {
      const active: AnimatorResult = this.dockAnimator;
      this.dockAnimator = null;
      // Clear onFrame before cancel so interrupting mid-flight never snaps to the old endpoint
      active.onFrame = () => {};
      active.onFinish = () => {};
      active.onCancel = () => {};
      try {
        active.cancel();
      } catch (err) {
        // ignore
      }
    }
  }

  @Monitor('session.miniBarMode')
  onMiniBarModeChanged(): void {
    this.syncMiniBarExpansion(true);
  }

  @Monitor('session.voiceRecording')
  onVoiceRecordingChanged(): void {
    this.syncMiniBarExpansion(true);
  }

  @Monitor('session.pendingPairUri')
  onIncomingPairUri(): void {
    if (this.session.pendingPairUri.trim().length > 0 && this.router.currentRoute !== SecondaryRoutes.CONNECT) {
      this.session.closeCompanion();
      this.threadSheetOpen = false;
      this.router.openConnectServer('扫码配对');
    }
  }

  private stopFoldedFocusAnimator(): void {
    if (this.foldedFocusAnimator !== null) {
      const active: AnimatorResult = this.foldedFocusAnimator;
      this.foldedFocusAnimator = null;
      active.onFrame = () => {};
      active.onFinish = () => {};
      active.onCancel = () => {};
      try {
        active.cancel();
      } catch (err) {
        // ignore
      }
    }
  }

  private handleDockInputFocusChange(focused: boolean): void {
    if (!this.isFoldedChatMode()) {
      return;
    }
    if (focused) {
      if (this.foldedInputFocused) {
        return;
      }
      this.foldedInputFocusedAtMs = Date.now();
      this.foldedInputFocused = true;
      if (!this.miniBarExpandedVisual) {
        this.miniBarExpandedVisual = true;
        this.dockState.miniBarExpandedVisual = true;
        this.chatTabExpandedByUser = false;
      }
      this.syncFoldedMiniBarGeometry(true);
      return;
    }
    if (!this.foldedInputFocused) {
      return;
    }
    this.foldedInputFocused = false;
    this.syncFoldedMiniBarGeometry(true);
  }

  @Monitor('winUtil.isKeyboardOpen')
  onDockVisibilityChanged(): void {
    if (this.isChatTabActive()) {
      if (this.isFoldedChatMode() && this.foldedInputFocused && !this.winUtil.isKeyboardOpen &&
        (Date.now() - this.foldedInputFocusedAtMs) > 450) {
        try {
          this.getUIContext().getFocusController().clearFocus();
        } catch (err) {
          // ignore
        }
        this.handleDockInputFocusChange(false);
      }
      return;
    }
    try {
      if (this.winUtil.isKeyboardOpen) {
        this.tabsController.applyHideAnimation(HdsAnimationMode.CLICK_ANIMATION);
      } else {
        this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
      }
    } catch (err) {
      // ignore if controller not yet attached
    }
  }

  @Monitor('winUtil.isUnfolded', 'winUtil.windowWidthVp')
  onFoldStateChanged(): void {
    if (this.winUtil.isUnfolded) {
      this.chatTabExpandedByUser = false;
      this.foldedInputFocused = false;
      this.foldedFocusProgress = 0;
      this.foldedDockShiftXVp = 0;
      this.foldedBarOpacity = 1;
    }
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncFoldedMiniBarGeometry(false);
    this.syncMiniBarExpansion(false, true);
    if (this.navBarVisible && (!this.winUtil.isKeyboardOpen || this.isChatTabActive())) {
      try {
        this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
      } catch (err) {
        // ignore
      }
    }
  }

  @Monitor('winUtil.chatSideBarWidthVp')
  onChatSideBarWidthChanged(): void {
    if (this.winUtil.isUnfolded && this.isChatTabActive() && !this.winUtil.isKeyboardOpen) {
      this.syncDockGeometry(this.currentTabIndex, false);
    }
  }

  @Monitor('session.snackSeq')
  onSnackTriggered(): void {
    if (this.session.snackMessage.length === 0 || this.snackBar === null) {
      return;
    }
    const iconName: string = this.session.snackTone === 'danger'
      ? 'shield_alert'
      : (this.session.snackTone === 'success' ? 'check' : 'sparkles');
    try {
      this.snackBar.show(
        {
          icon: resolveLucideResource(iconName)
        },
        {
          title: this.session.snackMessage,
          titleColor: safeColorMetrics(this.theme.textPrimary)
        },
        {
          operationType: SnackBarOperationType.CLOSE_BUTTON_ONLY,
          onCloseButtonClick: () => {
            this.snackBar?.dismiss();
          }
        },
        {
          duration: 3000,
          backgroundColor: safeColorMetrics(this.theme.card),
          isHeightAdaptive: true
        }
      );
    } catch (err) {
      // ignore snack presentation error
    }
  }

  private isChatTabActive(): boolean {
    return this.currentTabIndex === (RootTab.CHAT as number);
  }

  private isFoldedChatMode(): boolean {
    return !this.winUtil.isUnfolded && this.isChatTabActive();
  }

  private resolveFoldedTabBarSmallWidth(): number {
    const available: number = Math.round(this.getShellWidthVp() - 28 - 56 - 10);
    return Math.max(252, Math.min(328, available));
  }

  private resolveFoldedTabBarMediumWidth(): number {
    const available: number = Math.round(this.getShellWidthVp() - 94);
    return Math.max(252, Math.min(368, available));
  }

  private shouldExpandMiniBar(): boolean {
    const forceExpand: boolean = this.session.miniBarMode !== MiniBarMode.IDLE || this.session.voiceRecording;
    const defaultChatExpand: boolean = this.isFoldedChatMode() && !this.chatTabExpandedByUser;
    return forceExpand || defaultChatExpand || this.miniBarUserExpanded || this.winUtil.isUnfolded;
  }

  private computeFoldedExtraRightVp(): number {
    const shellW: number = this.getShellWidthVp();
    if (this.winUtil.isUnfolded || shellW < 360 || shellW >= 598) {
      return 0;
    }
    return Math.min(66, Math.max(0, Math.round((598 - shellW) * 10) / 10));
  }

  private computeConstantFoldedTabsWidthVp(): number {
    return Math.round((this.getShellWidthVp() + this.computeFoldedExtraRightVp()) * 10) / 10;
  }

  private computeTargetDockShiftXVp(focusP: number): number {
    if (this.winUtil.isUnfolded) {
      return 0;
    }
    const extraR: number = this.computeFoldedExtraRightVp();
    if (!this.miniBarExpandedVisual) {
      return extraR;
    }
    const activeP: number = this.isFoldedChatMode() ? Math.max(0, Math.min(1, focusP)) : 0;
    return Math.round((extraR * 0.5 * activeP) * 10) / 10;
  }

  private applyFoldedFocusState(focusP: number): void {
    const shellW: number = this.getShellWidthVp();
    if (this.winUtil.isUnfolded) {
      this.foldedDockShiftXVp = 0;
      this.foldedBarOpacity = 1;
      return;
    }
    const p: number = this.isFoldedChatMode() ? Math.max(0, Math.min(1, focusP)) : 0;
    const miniW: number = Math.max(252, Math.round(((shellW - 94) + 66 * p) * 10) / 10);
    this.foldedSmallMiniBarWidth = miniW;
    this.foldedMediumMiniBarWidth = miniW;
    this.foldedBarOpacity = Math.round((1 - p) * 100) / 100;
    this.foldedDockShiftXVp = this.computeTargetDockShiftXVp(p);
  }

  private syncFoldedMiniBarGeometry(animated: boolean): void {
    const targetP: number = (this.isFoldedChatMode() && this.foldedInputFocused) ? 1 : 0;
    this.stopFoldedFocusAnimator();
    if (!animated || this.winUtil.isUnfolded || this.session.reduceMotion ||
      Math.abs(this.foldedFocusProgress - targetP) < 0.01) {
      this.foldedFocusProgress = targetP;
      this.applyFoldedFocusState(targetP);
      return;
    }
    const fromP: number = this.foldedFocusProgress;
    try {
      const options: AnimatorOptions = {
        duration: 240,
        easing: 'cubic-bezier(0.2, 0.0, 0.2, 1.0)',
        delay: 0,
        fill: 'forwards',
        direction: 'normal',
        iterations: 1,
        begin: 0,
        end: 1
      };
      const anim: AnimatorResult = this.getUIContext().createAnimator(options);
      anim.onFrame = (t: number) => {
        const curP: number = fromP + (targetP - fromP) * t;
        this.foldedFocusProgress = curP;
        this.applyFoldedFocusState(curP);
      };
      anim.onFinish = () => {
        this.foldedFocusProgress = targetP;
        this.applyFoldedFocusState(targetP);
        if (this.foldedFocusAnimator === anim) {
          this.foldedFocusAnimator = null;
        }
      };
      anim.onCancel = () => {
        if (this.foldedFocusAnimator === anim) {
          this.foldedFocusAnimator = null;
        }
      };
      this.foldedFocusAnimator = anim;
      anim.play();
    } catch (err) {
      this.foldedFocusProgress = targetP;
      this.applyFoldedFocusState(targetP);
    }
  }

  private syncFoldedCollapseShift(animated: boolean): void {
    const targetShift: number = this.computeTargetDockShiftXVp(this.foldedFocusProgress);
    if (Math.abs(this.foldedDockShiftXVp - targetShift) < 0.05) {
      this.foldedDockShiftXVp = targetShift;
      return;
    }
    if (!animated || this.winUtil.isUnfolded || this.session.reduceMotion) {
      this.foldedDockShiftXVp = targetShift;
      return;
    }
    try {
      this.getUIContext().animateTo(
        { curve: curves.springMotion(0.28, 0.92) },
        () => {
          this.foldedDockShiftXVp = targetShift;
        }
      );
    } catch (err) {
      this.foldedDockShiftXVp = targetShift;
    }
  }

  private resolveUnfoldedChatMiniBarWidth(): number {
    // Fill the right split-screen pane symmetrically (14vp from sidebar divider, 14vp from right edge)
    const sideWidth: number = Math.max(240, this.winUtil.chatSideBarWidthVp);
    const rightPaneAvailable: number = Math.round(this.winUtil.windowWidthVp - sideWidth - 28);
    return Math.max(328, rightPaneAvailable);
  }

  private syncDockGeometry(_tabIdx: number, _animated: boolean): void {
    this.stopDockAnimator();
    if (!this.winUtil.isUnfolded) {
      return;
    }
    // Keep unfolded barSideMargin & miniBarWidth constant across all 3 root tabs so HdsTabs's
    // centered [232vp TabBar + gap + miniBar] pair never shifts horizontally on tab clicks,
    // and never mutates @Local barFloatingStyle props during folded tab switches.
    const targetWidth: number = this.resolveUnfoldedChatMiniBarWidth();
    if (this.unfoldedLargeMiniBarWidth !== targetWidth) {
      this.unfoldedLargeMiniBarWidth = targetWidth;
    }
    if (this.unfoldedBarSideMargin !== 14) {
      this.unfoldedBarSideMargin = 14;
    }
  }

  private beginTabSwitch(targetIndex: number): void {
    if (targetIndex < 0 || targetIndex > 2) {
      return;
    }
    if (this.currentTabIndex === targetIndex) {
      if (targetIndex === (RootTab.CHAT as number) &&
        this.chatTabExpandedByUser &&
        (Date.now() - this.lastTabBarExpandMs) > 360) {
        this.chatTabExpandedByUser = false;
        this.syncMiniBarExpansion(true);
      }
      return;
    }
    if (targetIndex !== (RootTab.CHAT as number) && (this.winUtil.isKeyboardOpen || this.foldedInputFocused)) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
      this.handleDockInputFocusChange(false);
    }
    const dir: number = targetIndex >= this.currentTabIndex ? 1 : -1;
    this.tabTransitionDir = dir;
    this.titleBarState.tabTransitionDir = dir;
    this.currentTabIndex = targetIndex;
    this.dockState.currentTabIndex = targetIndex;
    this.titleBarState.currentTabIndex = targetIndex;
    this.session.activeTab = targetIndex as RootTab;
    this.chatTabExpandedByUser = false;
    this.miniBarUserExpanded = false;
    this.syncDockGeometry(targetIndex, false);
    this.syncMiniBarExpansion(true);
    if (this.foldedFocusProgress > 0.01) {
      this.syncFoldedMiniBarGeometry(false);
    }
  }

  private getActiveConversationId(): string {
    return this.chat.activeConversationId.length > 0
      ? this.chat.activeConversationId
      : this.session.getMainConversationId();
  }

  private canSendFromDock(): boolean {
    return (this.chat.draftText.trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.dockUploading && !this.chat.sendingMessage;
  }

  private async sendFromDock(): Promise<void> {
    if (!this.canSendFromDock()) {
      return;
    }
    const textToSend: string = this.chat.draftText.trim();
    const attachCopy: Array<AttachmentItem> = this.chat.pendingAttachments.slice();
    this.chat.draftText = '';
    this.chat.clearPendingAttachments();
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    try {
      await this.chat.sendMessage(this.getActiveConversationId(), textToSend, attachCopy);
      setTimeout(() => {
        this.chatScroller.scrollEdge(Edge.Bottom);
      }, 60);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '发送失败';
      this.session.showSnack(msg, 'danger');
    }
  }

  private async pickAttachmentFromDock(): Promise<void> {
    if (this.dockUploading) {
      return;
    }
    this.dockUploading = true;
    this.dockState.dockUploading = true;
    try {
      const hostCtx = this.getUIContext().getHostContext();
      await AttachmentPickerHelper.pickAndUpload(hostCtx, this.getActiveConversationId());
    } finally {
      this.dockUploading = false;
      this.dockState.dockUploading = false;
    }
  }

  private startDockVoiceRecording(): void {
    if (this.session.voiceRecording || this.session.voiceTranscribing) {
      return;
    }
    if (this.winUtil.isKeyboardOpen || this.foldedInputFocused) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
      this.handleDockInputFocusChange(false);
    }
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    StoreHub.get().startVoiceRecording(abilityCtx).catch(() => {});
  }

  private handleDockVoiceTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.dockVoiceTouchStartY = event.touches.length > 0 ? event.touches[0].windowY : 0;
      return;
    }
    if (!this.session.voiceRecording) {
      return;
    }
    if (event.type === TouchType.Move) {
      const curY: number = event.touches.length > 0 ? event.touches[0].windowY : this.dockVoiceTouchStartY;
      const slideUpVp: number = this.dockVoiceTouchStartY - curY;
      const wasArmed: boolean = this.session.voiceCancelArmed;
      const nextArmed: boolean = slideUpVp > 52;
      if (!wasArmed && nextArmed) {
        NuonuoMotion.haptic('warning', this.session.reduceMotion);
      }
      StoreHub.get().setVoiceCancelArmed(nextArmed);
      return;
    }
    if (event.type === TouchType.Up) {
      StoreHub.get().finishVoiceRecordingAndSend(this.getActiveConversationId()).then((sentText: string) => {
        if (sentText.length > 0) {
          if (!this.isChatTabActive()) {
            this.beginTabSwitch(RootTab.CHAT as number);
            this.tabsController.changeIndex(RootTab.CHAT as number);
          }
          setTimeout(() => {
            this.chatScroller.scrollEdge(Edge.Bottom);
          }, 60);
        }
      }).catch(() => {});
      return;
    }
    if (event.type === TouchType.Cancel) {
      StoreHub.get().cancelVoiceRecording().catch(() => {});
    }
  }

  private syncMiniBarExpansion(animated: boolean = false, forceControllerSync: boolean = false): void {
    const shouldExpand: boolean = this.shouldExpandMiniBar();
    const desiredStyle: HdsBarStyle = shouldExpand ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE;
    const visualChanged: boolean = this.miniBarExpandedVisual !== shouldExpand;
    this.miniBarExpandedVisual = shouldExpand;
    this.dockState.miniBarExpandedVisual = shouldExpand;
    if (visualChanged || !animated) {
      this.syncFoldedCollapseShift(animated);
    }
    if (forceControllerSync || this.appliedMiniBarStyle !== desiredStyle) {
      this.appliedMiniBarStyle = desiredStyle;
      try {
        this.tabsController.applyMiniBarStyle(desiredStyle);
      } catch (err) {
        // ignore if controller not yet attached
      }
    }
  }

  private expandMiniBarFromOrb(): void {
    this.chatTabExpandedByUser = false;
    this.miniBarUserExpanded = !this.isFoldedChatMode();
    this.miniBarExpandedVisual = true;
    this.dockState.miniBarExpandedVisual = true;
    this.appliedMiniBarStyle = HdsBarStyle.EXPAND;
    this.syncFoldedCollapseShift(true);
    try {
      this.tabsController.applyMiniBarStyle(HdsBarStyle.EXPAND);
    } catch (err) {
      // ignore
    }
  }

  @Monitor('session.companionSheetOpen')
  onExternalCompanionToggle(): void {
    if (!this.session.companionSheetOpen && this.companionMounted && this.companionMorphProgress >= 0.99) {
      this.mochiBridge.migrateBackToDock();
      this.companionMounted = false;
      this.companionMorphProgress = 0;
      this.dockState.mochiMorphProgress = 0;
    }
  }

  private getShellWidthVp(): number {
    return this.rootWidthVp > 100 ? this.rootWidthVp : Math.max(320, this.winUtil.windowWidthVp);
  }

  private getShellHeightVp(): number {
    return this.rootHeightVp > 100 ? this.rootHeightVp : Math.max(480, this.winUtil.windowHeightVp);
  }

  private getPageTopInWindowVp(): number {
    if (this.rootGlobalY > 1) {
      return this.rootGlobalY;
    }
    const diff: number = this.winUtil.windowHeightVp - this.getShellHeightVp();
    return diff > 1 && diff < 120 ? diff : 0;
  }

  private getFullScreenHeightVp(): number {
    return this.getShellHeightVp() + this.getPageTopInWindowVp();
  }

  private getCompanionDragSpanVp(): number {
    return Math.max(250, Math.min(420, this.getFullScreenHeightVp() * 0.46));
  }

  private resolveMochiOriginRect(): MochiAnchorRect {
    const shellW: number = this.getShellWidthVp();
    const shellH: number = this.getShellHeightVp();
    if (this.hasMeasuredMochiAnchor && this.mochiAnchor.width >= 16 && this.mochiAnchor.height >= 16) {
      const originOffsetY: number = this.mochiAnchor.fromWindow ? this.getPageTopInWindowVp() : this.rootGlobalY;
      const localX: number = Math.max(0, Math.min(shellW - this.mochiAnchor.width, this.mochiAnchor.x - this.rootGlobalX));
      const localY: number = Math.max(0, Math.min(shellH - this.mochiAnchor.height, this.mochiAnchor.y - originOffsetY));
      return {
        x: localX,
        y: localY,
        width: this.mochiAnchor.width,
        height: this.mochiAnchor.height,
        radius: this.mochiAnchor.radius,
        fromWindow: false
      };
    }
    const bottomMargin: number = Math.max(14, Math.round(this.winUtil.bottomSafeAreaVp));
    return {
      x: Math.max(14, shellW - 64),
      y: Math.max(80, shellH - bottomMargin - 48),
      width: 40,
      height: 40,
      radius: 20,
      fromWindow: false
    };
  }

  private captureDockStartRects(): void {
    const uiCtx = this.getUIContext();
    const host: string = this.mochiBridge.getActiveHost();
    const isInDock: boolean = host !== 'flight' && host !== 'companion';

    if (isInDock) {
      const liveMochi: MeasuredRectVp | null = this.mochiBridge.measureLiveSharedMochiRelativeToRoot(
        uiCtx,
        'nuonuo_shell_root'
      );
      if (liveMochi !== null && liveMochi.y > 100) {
        this.originMochiRect = liveMochi;
        const fallbackCard: MochiAnchorRect = this.resolveMochiOriginRect();
        this.originCardRect = this.mochiBridge.deriveDockCardRectFromMochi(liveMochi, fallbackCard.width);
        return;
      }
    }

    // When already in Companion/flight (e.g. closing), or if dock node wasn't measured yet,
    // use TouchEvent/Area-backed resolveMochiOriginRect() (which is in true window/page coords).
    const fallbackCard: MochiAnchorRect = this.resolveMochiOriginRect();
    const dockSlot: string = this.mochiBridge.getActiveDockSlot();
    const mochiSz: number = (dockSlot === 'dock_chat' && !this.miniBarExpandedVisual)
      ? 33
      : this.mochiBridge.getActiveDockMochiSize();
    this.originCardRect = {
      x: fallbackCard.x,
      y: fallbackCard.y,
      width: fallbackCard.width,
      height: fallbackCard.height,
      radius: fallbackCard.radius
    };
    if (dockSlot === 'dock_chat' || dockSlot === 'dock_orb') {
      this.originMochiRect = {
        x: this.originCardRect.x + (this.originCardRect.width - mochiSz) / 2,
        y: this.originCardRect.y + (this.originCardRect.height - mochiSz) / 2,
        width: mochiSz,
        height: mochiSz,
        radius: mochiSz / 2
      };
    } else {
      this.originMochiRect = {
        x: this.originCardRect.x + 10,
        y: this.originCardRect.y + (this.originCardRect.height - mochiSz) / 2,
        width: mochiSz,
        height: mochiSz,
        radius: mochiSz / 2
      };
    }
  }

  private resolveTargetMochiRect(): MeasuredRectVp {
    if (this.hasMeasuredTargetMochi && this.targetMochiRect.width >= 20) {
      return this.targetMochiRect;
    }
    const topBleed: number = this.getPageTopInWindowVp();
    const topPad: number = Math.max(12, Math.max(this.winUtil.topSafeAreaVp, topBleed) + 8);
    // CompanionSheet top bar: left padding 16vp + 2vp centering inside 38x38 Stack; top aligned vertically in 40vp Row
    const localTop: number = -topBleed + topPad + 3;
    return {
      x: 18,
      y: Math.max(6, localTop),
      width: 34,
      height: 34,
      radius: 17
    };
  }

  private captureCompanionTargetMochiRect(): void {
    const uiCtx = this.getUIContext();
    if (this.mochiBridge.getActiveHost() === 'companion') {
      const liveTarget: MeasuredRectVp | null = this.mochiBridge.measureLiveSharedMochiRelativeToRoot(
        uiCtx,
        'nuonuo_shell_root'
      );
      if (liveTarget !== null && liveTarget.width >= 28 && liveTarget.width <= 42) {
        this.targetMochiRect = liveTarget;
        this.hasMeasuredTargetMochi = true;
        return;
      }
    }
    const measured: MeasuredRectVp | null = MochiNodeBridge.measureRectRelativeToRoot(
      uiCtx,
      'nuonuo_companion_mochi_slot',
      'nuonuo_shell_root',
      17
    );
    if (measured !== null && measured.width >= 28 && measured.width <= 42) {
      this.targetMochiRect = measured;
      this.hasMeasuredTargetMochi = true;
    }
  }

  private dismissKeyboardForCompanion(): void {
    if (this.winUtil.isKeyboardOpen || this.foldedInputFocused) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
      this.handleDockInputFocusChange(false);
    }
  }

  private startCompanionDrag(tab: CompanionSheetTab = CompanionSheetTab.ACTIVITY): void {
    this.morphAnimToken += 1;
    this.dismissKeyboardForCompanion();
    this.captureDockStartRects();
    if (!this.session.companionSheetOpen) {
      this.session.openCompanion(tab);
    }
    this.companionMounted = true;
    this.companionMorphProgress = 0;
    this.dockState.mochiMorphProgress = 0;
    this.mochiFlightVisible = true;
    this.mochiBridge.migrateTo('flight');
  }

  private updateCompanionDrag(dyUpVp: number): void {
    if (!this.companionMounted) {
      this.startCompanionDrag(CompanionSheetTab.ACTIVITY);
    }
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      this.mochiFlightVisible = true;
      this.mochiBridge.migrateTo('flight');
    }
    const span: number = this.getCompanionDragSpanVp();
    const p: number = Math.max(0, Math.min(1, dyUpVp / span));
    this.companionMorphProgress = p;
    this.dockState.mochiMorphProgress = p;
  }

  private finishCompanionDrag(_dyUpVp: number, velocityUpVpSec: number): void {
    if (!this.companionMounted) {
      return;
    }
    const p: number = this.companionMorphProgress;
    const commitOpen: boolean = p >= 0.24 || velocityUpVpSec >= 380;
    const targetP: number = commitOpen ? 1 : 0;
    const span: number = this.getCompanionDragSpanVp();
    const dpPerSec: number = velocityUpVpSec / span;
    const delta: number = targetP - p;
    const normVel: number = Math.abs(delta) > 0.05
      ? Math.max(-10, Math.min(10, dpPerSec / delta))
      : 0;
    this.animateCompanionMorphTo(targetP, normVel);
  }

  private handleCompanionPullDownMove(dyDownVp: number): void {
    if (!this.companionMounted) {
      return;
    }
    this.morphAnimToken += 1;
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      this.captureCompanionTargetMochiRect();
      this.mochiFlightVisible = true;
      this.mochiBridge.migrateTo('flight');
    }
    const span: number = this.getCompanionDragSpanVp();
    const p: number = Math.max(0, Math.min(1, 1 - dyDownVp / span));
    this.companionMorphProgress = p;
    this.dockState.mochiMorphProgress = p;
  }

  private handleCompanionPullDownEnd(_dyDownVp: number, velocityDownVpSec: number): void {
    if (!this.companionMounted) {
      return;
    }
    const p: number = this.companionMorphProgress;
    const shouldClose: boolean = p <= 0.78 || velocityDownVpSec >= 380;
    const targetP: number = shouldClose ? 0 : 1;
    const span: number = this.getCompanionDragSpanVp();
    const dpPerSec: number = -velocityDownVpSec / span;
    const delta: number = targetP - p;
    const normVel: number = Math.abs(delta) > 0.05
      ? Math.max(-10, Math.min(10, dpPerSec / delta))
      : 0;
    this.animateCompanionMorphTo(targetP, normVel);
  }

  private animateCompanionMorphTo(targetP: number, normVelocity: number): void {
    const token: number = ++this.morphAnimToken;
    const stiffness: number = targetP >= 0.5 ? 250 : 270;
    const damping: number = targetP >= 0.5 ? 28 : 30;
    const onDone = (): void => {
      if (token !== this.morphAnimToken) {
        return;
      }
      if (targetP <= 0) {
        this.mochiBridge.migrateBackToDock();
        this.mochiFlightVisible = false;
        this.companionMounted = false;
        this.companionMorphProgress = 0;
        this.dockState.mochiMorphProgress = 0;
        if (this.session.companionSheetOpen) {
          this.session.closeCompanion();
        }
      } else {
        this.companionMorphProgress = 1;
        this.dockState.mochiMorphProgress = 1;
        this.captureCompanionTargetMochiRect();
        this.mochiBridge.migrateTo('companion');
        this.mochiFlightVisible = false;
      }
    };
    try {
      this.getUIContext().animateTo(
        this.session.reduceMotion
          ? { duration: 160, curve: Curve.EaseOut, onFinish: onDone }
          : { curve: curves.interpolatingSpring(normVelocity, 1, stiffness, damping), onFinish: onDone },
        () => {
          this.companionMorphProgress = targetP;
          this.dockState.mochiMorphProgress = targetP;
        }
      );
    } catch (err) {
      this.companionMorphProgress = targetP;
      this.dockState.mochiMorphProgress = targetP;
      onDone();
    }
  }

  private openCompanionWithMorph(tab: CompanionSheetTab = CompanionSheetTab.ACTIVITY): void {
    if (this.companionMounted && this.companionMorphProgress >= 0.95) {
      return;
    }
    this.morphAnimToken += 1;
    this.dismissKeyboardForCompanion();
    this.captureDockStartRects();
    this.session.openCompanion(tab);
    this.companionMounted = true;
    this.companionMorphProgress = 0;
    this.dockState.mochiMorphProgress = 0;
    this.mochiFlightVisible = true;
    this.mochiBridge.migrateTo('flight');
    const launchToken: number = this.morphAnimToken;
    setTimeout(() => {
      if (launchToken !== this.morphAnimToken || !this.companionMounted) {
        return;
      }
      this.animateCompanionMorphTo(1, 0);
    }, 16);
  }

  private closeCompanionWithMorph(): void {
    if (!this.companionMounted && !this.session.companionSheetOpen) {
      return;
    }
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      this.captureCompanionTargetMochiRect();
      this.mochiFlightVisible = true;
      this.mochiBridge.migrateTo('flight');
    }
    this.animateCompanionMorphTo(0, 0);
  }

  private computeMorphCardX(): number {
    return this.originCardRect.x * (1 - this.companionMorphProgress);
  }

  private computeMorphCardY(): number {
    const targetY: number = -this.getPageTopInWindowVp();
    return this.originCardRect.y + (targetY - this.originCardRect.y) * this.companionMorphProgress;
  }

  private computeMorphCardWidth(): number {
    const w: number = this.getShellWidthVp();
    return this.originCardRect.width + (w - this.originCardRect.width) * this.companionMorphProgress;
  }

  private computeMorphCardHeight(): number {
    const h: number = this.getFullScreenHeightVp();
    return this.originCardRect.height + (h - this.originCardRect.height) * this.companionMorphProgress;
  }

  private computeMorphCardRadius(): number {
    const p: number = this.companionMorphProgress;
    const peakRadius: number = Math.max(this.originCardRect.radius, 30);
    if (p <= 0.18) {
      const t: number = p / 0.18;
      return this.originCardRect.radius + (peakRadius - this.originCardRect.radius) * t;
    }
    const tClose: number = (p - 0.18) / 0.82;
    return Math.max(0, peakRadius * (1 - tClose * tClose));
  }

  private computeMorphCardOpacity(): number {
    return Math.max(0, Math.min(1, this.companionMorphProgress / 0.14));
  }

  private computeMorphContentScale(): number {
    const w: number = this.getShellWidthVp();
    const cardW: number = this.computeMorphCardWidth();
    return Math.max(0.22, Math.min(1, cardW / Math.max(1, w)));
  }

  private computeMorphContentOpacity(): number {
    return Math.max(0, Math.min(1, (this.companionMorphProgress - 0.06) / 0.32));
  }

  private computeFlightMochiTranslateX(): number {
    const o: MeasuredRectVp = this.originMochiRect;
    const t: MeasuredRectVp = this.resolveTargetMochiRect();
    const startCx: number = o.x + o.width / 2;
    const endCx: number = t.x + t.width / 2;
    const cx: number = startCx + (endCx - startCx) * this.companionMorphProgress;
    return cx - 17;
  }

  private computeFlightMochiTranslateY(): number {
    const o: MeasuredRectVp = this.originMochiRect;
    const t: MeasuredRectVp = this.resolveTargetMochiRect();
    const startCy: number = o.y + o.height / 2;
    const endCy: number = t.y + t.height / 2;
    const cy: number = startCy + (endCy - startCy) * this.companionMorphProgress;
    return cy - 17;
  }

  private computeFlightMochiScale(): number {
    const o: MeasuredRectVp = this.originMochiRect;
    const t: MeasuredRectVp = this.resolveTargetMochiRect();
    const sz: number = o.width + (t.width - o.width) * this.companionMorphProgress;
    return Math.max(0.5, Math.min(1.5, sz / 34));
  }

  private getActiveScroller(): Scroller {
    if (this.currentTabIndex === (RootTab.FEED as number)) {
      return this.feedScroller;
    }
    if (this.currentTabIndex === (RootTab.PROGRESS as number)) {
      return this.planScroller;
    }
    return this.chatScroller;
  }

  private async createAndOpenSideChatFromBar(): Promise<void> {
    if (this.creatingSideChat) {
      return;
    }
    this.creatingSideChat = true;
    this.titleBarState.creatingSideChat = true;
    try {
      const created: ConversationItem = await this.chat.createSideChat();
      await this.chat.loadConversation(created.id, false);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '新建侧聊失败';
      this.session.showSnack(msg, 'danger');
    } finally {
      this.creatingSideChat = false;
      this.titleBarState.creatingSideChat = false;
    }
  }

  private buildTitleBarMenus(): HdsNavigationMenuContentOptions {
    const items: Array<HdsNavigationMenuItemOptions> = [
      {
        content: {
          label: '设置',
          icon: resolveLucideResource('settings'),
          action: () => {
            this.router.openSettings();
          }
        }
      }
    ];
    return { value: items };
  }

  @Builder
  private renderTabItem(index: number, label: string, iconName: string) {
    NuonuoTabItem({
      index: index,
      label: label,
      iconName: iconName,
      theme: this.theme
    })
  }

  private resolveTabPageOffsetX(tabIdx: number): number {
    if (this.session.reduceMotion || this.currentTabIndex === tabIdx) {
      return 0;
    }
    return tabIdx > this.currentTabIndex ? 18 : -18;
  }

  @Builder
  private threadSheetBuilder() {
    ThreadQuickList({
      embeddedSidebar: false,
      onSelectMain: (convId: string) => {
        this.threadSheetOpen = false;
        this.chat.loadConversation(convId, false).catch(() => {});
      },
      onSelectSide: (conv: ConversationItem) => {
        this.threadSheetOpen = false;
        this.router.openSideChat(conv.id, conv.title);
      }
    })
  }

  @Builder
  private routeDestinationBuilder(name: string, param: Object) {
    if (name === SecondaryRoutes.SIDE_CHAT) {
      SideChatPage({
        conversationId: (param as NavRouteParam)?.conversationId ?? '',
        title: (param as NavRouteParam)?.title ?? '侧聊'
      })
    } else if (name === SecondaryRoutes.CONNECT) {
      ConnectServerDestination({
        title: (param as NavRouteParam)?.title ?? '连接服务端',
        onFinish: () => {
          this.router.pop();
        }
      })
    } else if (name === SecondaryRoutes.ARTIFACT_PREVIEW) {
      ArtifactPreviewPage({
        artifactId: (param as NavRouteParam)?.artifactId ?? '',
        title: (param as NavRouteParam)?.title ?? '成果预览'
      })
    } else if (name === SecondaryRoutes.MOOD_DETAIL) {
      MoodDetailPage()
    } else if (name === SecondaryRoutes.MEMORIES) {
      MemoriesPage()
    } else if (name === SecondaryRoutes.SETTINGS) {
      SettingsHubPage()
    } else if (name === SecondaryRoutes.APPEARANCE) {
      AppearanceSettingsPage()
    } else if (name === SecondaryRoutes.NOTIFICATIONS) {
      NotificationsSettingsPage()
    } else if (name === SecondaryRoutes.PERMISSIONS) {
      PermissionsSettingsPage()
    } else if (name === SecondaryRoutes.DEVICES_SESSIONS) {
      DevicesSessionsPage()
    } else if (name === SecondaryRoutes.MODEL_ROUTING) {
      ModelRoutingPage()
    } else if (name === SecondaryRoutes.PROVIDERS || name === SecondaryRoutes.USAGE) {
      ProvidersUsagePage()
    } else if (name === SecondaryRoutes.SOURCES_ROUTINES || name === SecondaryRoutes.ROUTINES) {
      SourcesRoutinesPage()
    } else if (name === SecondaryRoutes.SKILLS) {
      SkillsSettingsPage()
    } else if (name === SecondaryRoutes.PROACTIVE) {
      ProactiveSettingsPage()
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      HdsNavigation(this.router.pathStack) {
        Stack({ alignContent: Alignment.TopStart }) {
        Stack({ alignContent: Alignment.TopStart }) {
        HdsTabs({
          controller: this.tabsController
        }) {
          // Tab 0: 聊天
          TabContent() {
            Row() {
              Column() {
                Column() {
                  ChatPage({
                    scroller: this.chatScroller,
                    topContentPadding: 64 + this.winUtil.topSafeAreaVp,
                    bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp),
                    foldedInputFocused: !this.winUtil.isUnfolded && this.foldedInputFocused
                  })
                }
                .width('100%')
                .height('100%')
                .opacity(this.currentTabIndex === (RootTab.CHAT as number) ? 1 : 0)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.CHAT as number) })
                .animation(NuonuoMotion.tabPageAnimation(this.session.reduceMotion))
              }
              .width(this.winUtil.isUnfolded ? '100%' : this.getShellWidthVp())
              .height('100%')
            }
            .width('100%')
            .height('100%')
            .translate({ x: !this.winUtil.isUnfolded ? this.foldedDockShiftXVp : 0 })
            .justifyContent(FlexAlign.Start)
          }
          .tabBar(this.renderTabItem(RootTab.CHAT as number, '聊天', 'message_circle'))

          // Tab 1: 动态（动态流 + LazyVWaterFlowLayout 成果归档）
          TabContent() {
            Row() {
              Column() {
                Column() {
                  FeedPage({
                    scroller: this.feedScroller,
                    topContentPadding: 64 + this.winUtil.topSafeAreaVp,
                    bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp),
                    onSwitchToChat: () => {
                      this.beginTabSwitch(RootTab.CHAT as number);
                      this.tabsController.changeIndex(RootTab.CHAT as number);
                    }
                  })
                }
                .width('100%')
                .height('100%')
                .opacity(this.currentTabIndex === (RootTab.FEED as number) ? 1 : 0)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.FEED as number) })
                .animation(NuonuoMotion.tabPageAnimation(this.session.reduceMotion))
              }
              .width(this.winUtil.isUnfolded ? '100%' : this.getShellWidthVp())
              .height('100%')
            }
            .width('100%')
            .height('100%')
            .translate({ x: !this.winUtil.isUnfolded ? this.foldedDockShiftXVp : 0 })
            .justifyContent(FlexAlign.Start)
          }
          .tabBar(this.renderTabItem(RootTab.FEED as number, '动态', 'book_open'))

          // Tab 2: 计划（长期目标 + 点子）
          TabContent() {
            Row() {
              Column() {
                Column() {
                  ProgressPage({
                    scroller: this.planScroller,
                    topContentPadding: 64 + this.winUtil.topSafeAreaVp,
                    bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp)
                  })
                }
                .width('100%')
                .height('100%')
                .opacity(this.currentTabIndex === (RootTab.PROGRESS as number) ? 1 : 0)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.PROGRESS as number) })
                .animation(NuonuoMotion.tabPageAnimation(this.session.reduceMotion))
              }
              .width(this.winUtil.isUnfolded ? '100%' : this.getShellWidthVp())
              .height('100%')
            }
            .width('100%')
            .height('100%')
            .translate({ x: !this.winUtil.isUnfolded ? this.foldedDockShiftXVp : 0 })
            .justifyContent(FlexAlign.Start)
          }
          .tabBar(this.renderTabItem(RootTab.PROGRESS as number, '计划', 'circle_check'))
        }
        .vertical(false)
        .barPosition(BarPosition.End)
        .barOverlap(true)
        .scrollable(false)
        .cachedMaxCount(3, TabsCacheMode.CACHE_BOTH_SIDE)
        .animationDuration(0)
        .barFloatingStyle({
          barWidth: {
            smallWidth: this.resolveFoldedTabBarSmallWidth(),
            mediumWidth: this.winUtil.isUnfolded ? 232 : this.resolveFoldedTabBarMediumWidth(),
            largeWidth: 232
          },
          barOpacity: this.winUtil.isUnfolded ? 1 : this.foldedBarOpacity,
          barSideMargin: this.unfoldedBarSideMargin,
          barBottomMargin: Math.max(14, Math.round(this.winUtil.bottomSafeAreaVp)),
          gradientMask: {
            maskColor: this.theme.isDark ? '#CC000000' : '#CCF4F6FA',
            maskHeight: 88
          },
          systemMaterialEffect: {
            materialType: hdsMaterial.MaterialType.ADAPTIVE,
            materialLevel: this.materialLevel
          },
          miniBar: {
            miniBarBuilder: this.miniBarContent ?? (() => {}),
            miniBarWidth: {
              smallWidth: this.foldedSmallMiniBarWidth,
              mediumWidth: this.winUtil.isUnfolded ? this.unfoldedLargeMiniBarWidth : this.foldedMediumMiniBarWidth,
              largeWidth: this.unfoldedLargeMiniBarWidth
            },
            miniBarStyle: this.appliedMiniBarStyle,
            onMiniBarAnimationStart: (_startStyle: HdsBarStyle, endWidth: number) => {
              if (this.winUtil.isUnfolded || this.foldedInputFocused) {
                return;
              }
              const targetExpanded: boolean = endWidth > 100;
              this.appliedMiniBarStyle = targetExpanded ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE;
              if (!targetExpanded) {
                this.lastTabBarExpandMs = Date.now();
              }
              const nextChatTabExpanded: boolean = targetExpanded
                ? false
                : (this.isFoldedChatMode() ? true : this.chatTabExpandedByUser);
              const nextMiniBarUserExpanded: boolean = targetExpanded
                ? (!this.isFoldedChatMode() ? true : this.miniBarUserExpanded)
                : false;
              if (this.miniBarExpandedVisual !== targetExpanded ||
                this.chatTabExpandedByUser !== nextChatTabExpanded ||
                this.miniBarUserExpanded !== nextMiniBarUserExpanded) {
                this.miniBarExpandedVisual = targetExpanded;
                this.dockState.miniBarExpandedVisual = targetExpanded;
                this.chatTabExpandedByUser = nextChatTabExpanded;
                this.miniBarUserExpanded = nextMiniBarUserExpanded;
                this.syncFoldedCollapseShift(true);
              }
            },
            onBarStyleChange: (
              miniBarStyle: HdsBarStyle,
              _tabBarStyle: HdsBarStyle,
              _miniBarWidth: number,
              _tabBarWidth: number,
              mode: HdsTabsBarChangeMode
            ) => {
              const expanded: boolean = miniBarStyle === HdsBarStyle.EXPAND;
              if (expanded && mode === HdsTabsBarChangeMode.NORMAL && !this.shouldExpandMiniBar()) {
                this.appliedMiniBarStyle = HdsBarStyle.COLLAPSE;
                try {
                  this.tabsController.applyMiniBarStyle(HdsBarStyle.COLLAPSE);
                } catch (err) {
                  // ignore
                }
                return;
              }
              this.appliedMiniBarStyle = miniBarStyle;
              if (!expanded) {
                this.lastTabBarExpandMs = Date.now();
              }
              const nextChatTabExpanded: boolean = expanded
                ? false
                : (this.isFoldedChatMode() ? true : this.chatTabExpandedByUser);
              const nextMiniBarUserExpanded: boolean = expanded ? this.miniBarUserExpanded : false;
              if (this.miniBarExpandedVisual === expanded &&
                this.chatTabExpandedByUser === nextChatTabExpanded &&
                this.miniBarUserExpanded === nextMiniBarUserExpanded) {
                return;
              }
              this.miniBarExpandedVisual = expanded;
              this.dockState.miniBarExpandedVisual = expanded;
              this.chatTabExpandedByUser = nextChatTabExpanded;
              this.miniBarUserExpanded = nextMiniBarUserExpanded;
              this.syncFoldedCollapseShift(true);
            },
            enableMiniBarBackground: true,
            enableMiniBarClip: true,
            barLayoutMode: HdsBarLayoutMode.HORIZONTAL
          }
        })
        .onTabBarClick((index: number) => {
          this.beginTabSwitch(index);
        })
        .onSelected((index: number) => {
          this.beginTabSwitch(index);
        })
        .onAnimationStart((_index: number, targetIndex: number) => {
          this.beginTabSwitch(targetIndex);
        })
        .onChange((index: number) => {
          this.beginTabSwitch(index);
        })
        .width('100%')
        .height('100%')
        }
        .width(!this.winUtil.isUnfolded ? this.computeConstantFoldedTabsWidthVp() : '100%')
        .height('100%')
        .translate({ x: !this.winUtil.isUnfolded ? -this.foldedDockShiftXVp : 0 })
        }
        .width('100%')
        .height('100%')
      }
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(true)
      .hideToolBar(true)
      .bindToScrollable([this.getActiveScroller()])
      .onNavBarStateChange((isVisible: boolean) => {
        this.navBarVisible = isVisible;
        if (!isVisible && this.foldedInputFocused) {
          this.foldedInputFocused = false;
          this.foldedBarOpacity = 1;
          this.syncFoldedMiniBarGeometry(false);
        }
        if (isVisible && (!this.winUtil.isKeyboardOpen || this.isChatTabActive())) {
          try {
            this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
          } catch (err) {
            // ignore
          }
        }
      })
      .titleBar({
        avoidLayoutSafeArea: true,
        padding: {
          start: LengthMetrics.vp(0),
          end: LengthMetrics.vp(16)
        },
        content: {
          title: {
            mainTitle: ''
          },
          stackBuilderComponent: this.titleBarContent ?? undefined,
          menu: this.buildTitleBarMenus(),
          divider: { showType: DividerShowType.OFF }
        },
        style: buildHdsTitleBarStyle(this.theme, this.materialLevel)
      })
      .navDestination(this.routeDestinationBuilder)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .scale({
        x: 1 - 0.035 * this.companionMorphProgress,
        y: 1 - 0.035 * this.companionMorphProgress
      })
      .bindSheet(this.threadSheetOpen!!, this.threadSheetBuilder(), {
        showClose: false,
        detents: [SheetSize.MEDIUM, SheetSize.LARGE],
        preferType: SheetType.CENTER,
        dragBar: true,
        backgroundColor: this.theme.canvas,
        onDisappear: () => {
          this.threadSheetOpen = false;
        }
      })

      // Floating slide-up cancel hint pill when long-pressing Mochi in the HDS miniBar to record voice
      if (this.session.voiceRecording && this.navBarVisible) {
        Row() {
          Row() {
            Text(this.session.voiceCancelArmed ? '松手取消' : '上滑取消')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textSecondary)
              .padding({ left: 14, right: 14, top: 6, bottom: 6 })
              .backgroundColor(this.session.voiceCancelArmed ? this.theme.dangerSoft : this.theme.card)
              .borderRadius(14)
              .border({
                width: 0.85,
                color: this.session.voiceCancelArmed ? this.theme.danger : this.theme.hairline
              })
              .shadow(this.theme.cardShadow())
              .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
          }
          .width(this.winUtil.isUnfolded ? this.resolveUnfoldedChatMiniBarWidth() : '100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .padding(this.winUtil.isUnfolded ? { right: 14 } : {})
        .justifyContent(this.winUtil.isUnfolded ? FlexAlign.End : FlexAlign.Center)
        .hitTestBehavior(HitTestMode.None)
        .transition(NuonuoMotion.floatingButtonTransition(this.session.reduceMotion, 8))
        .position({
          x: 0,
          y: Math.max(80, this.winUtil.windowHeightVp - (94 + Math.max(14, this.winUtil.bottomSafeAreaVp)))
        })
      }

      // Native NodeController single-Mochi migration + 1:1 finger-tracked one-shot transition ("跟手一镜到底")
      if (this.companionMounted) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.theme.isDark ? '#88000000' : '#38000000')
          .opacity(this.companionMorphProgress)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .hitTestBehavior(this.companionMorphProgress > 0.15 ? HitTestMode.Block : HitTestMode.None)

        Stack({ alignContent: Alignment.TopStart }) {
          // Fixed full-screen CompanionSheet GPU-scaled inside clipped morph frame -> zero layout thrash
          Column() {
            CompanionSheet({
              topSafeInsetVp: Math.max(this.winUtil.topSafeAreaVp, this.getPageTopInWindowVp()),
              mochiBridge: this.mochiBridge,
              onClose: () => {
                this.closeCompanionWithMorph();
              },
              onPullDownMove: (dyDownVp: number) => {
                this.handleCompanionPullDownMove(dyDownVp);
              },
              onPullDownEnd: (dyDownVp: number, velocityDownVpSec: number) => {
                this.handleCompanionPullDownEnd(dyDownVp, velocityDownVpSec);
              }
            })
          }
          .width(this.getShellWidthVp())
          .height(this.getFullScreenHeightVp())
          .scale({
            x: this.computeMorphContentScale(),
            y: this.computeMorphContentScale(),
            centerX: 0,
            centerY: 0
          })
          .opacity(this.computeMorphContentOpacity())
          .renderGroup(this.companionMorphProgress > 0.01 && this.companionMorphProgress < 0.99)
        }
        .id('nuonuo_companion_morph_card')
        .position({
          x: this.computeMorphCardX(),
          y: this.computeMorphCardY()
        })
        .width(this.computeMorphCardWidth())
        .height(this.computeMorphCardHeight())
        .borderRadius(this.computeMorphCardRadius())
        .clip(true)
        .backgroundColor(this.theme.canvas)
        .opacity(this.computeMorphCardOpacity())
        .border({
          width: this.companionMorphProgress > 0.08 && this.companionMorphProgress < 0.98 ? 0.85 : 0,
          color: this.theme.hairline
        })
        .shadow(this.companionMorphProgress > 0.08 && this.companionMorphProgress < 0.98
          ? this.theme.floatingShadow()
          : { radius: 0, color: '#00000000' })

        // Single physically migrated Mochi NodeContainer flying 1:1 on GPU translate+scale (dock <-> Companion top-left)
        Stack({ alignContent: Alignment.Center }) {
          NodeContainer(this.mochiBridge.flight)
            .width(34)
            .height(34)
            .hitTestBehavior(HitTestMode.None)
        }
        .id('nuonuo_mochi_flight_layer')
        .width(34)
        .height(34)
        .translate({
          x: this.computeFlightMochiTranslateX(),
          y: this.computeFlightMochiTranslateY()
        })
        .scale({
          x: this.computeFlightMochiScale(),
          y: this.computeFlightMochiScale()
        })
        .visibility(this.mochiFlightVisible ? Visibility.Visible : Visibility.None)
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .id('nuonuo_shell_root')
    .width('100%')
    .height('100%')
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.session.noteUserActivity();
      }
    })
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const gx: number = Number(newVal.globalPosition.x);
      const gy: number = Number(newVal.globalPosition.y);
      const w: number = Number(newVal.width);
      const h: number = Number(newVal.height);
      if (Number.isFinite(gx)) {
        this.rootGlobalX = gx;
      }
      if (Number.isFinite(gy)) {
        this.rootGlobalY = gy;
      }
      if (Number.isFinite(w) && w > 100) {
        const prevW: number = this.rootWidthVp;
        this.rootWidthVp = w;
        if (Math.abs(prevW - w) >= 1 && !this.winUtil.isUnfolded) {
          this.syncFoldedMiniBarGeometry(false);
        }
      }
      if (Number.isFinite(h) && h > 100) {
        this.rootHeightVp = h;
      }
    })
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.theme.canvasGradientColors()
    })
  }
}
