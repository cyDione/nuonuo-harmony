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
  SnackBarOperationType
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
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { resolveLucideResource } from '../../shared/components/LucideIcon';
import {
  CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP,
  CHAT_TOP_CONTENT_BASE_PADDING_VP,
  COMPANION_MOCHI_SLOT_SIZE_VP,
  isChatTitleMochiSlot,
  MochiSlotKey
} from '../../shared/layout/ChatChromePolicy';
import {
  FlightMochiTransform,
  MOCHI_CANONICAL_HEIGHT_VP,
  MOCHI_CANONICAL_WIDTH_VP,
  MorphCardFrame,
  SizeVp,
  areRectsNearlyEqual,
  buildCompanionTargetFallbackRect,
  buildTitleChatFallbackMochiRect,
  computeFlightMochiTransform,
  computeMorphCardFrame,
  deriveOriginCardRectFromMochi,
  isFlightLayerAlignedWithSlot,
  isValidCompanionTargetRect,
  resolveNavBackdropScale,
  restoreCenteredLayoutSize,
  unscaleRectAroundPivot
} from '../../shared/layout/MochiFlightGeometry';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  buildHdsSheetMaterial,
  buildHdsTitleBarStyle,
  isNativeImmersiveMaterialSupported,
  resolveHdsMaterialLevel,
  resolveHdsMaterialType,
  resolveHdsOverlayBlurStyle,
  resolveHdsOverlayTint
} from '../../shared/theme/HdsThemeHelper';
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
import { BrowserTakeoverPage } from '../companion/BrowserTakeoverPage';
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
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private router: AppRouter = AppRouter.get();
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private currentTabIndex: number = RootTab.CHAT as number;
  @Local private tabTransitionDir: number = 1;
  @Local private threadSheetOpen: boolean = false;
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
  @Local private originMochiRect: MeasuredRectVp = buildTitleChatFallbackMochiRect(390, 0, false, 256);
  @Local private originCardRect: MeasuredRectVp = deriveOriginCardRectFromMochi(
    'title_chat_folded',
    buildTitleChatFallbackMochiRect(390, 0, false, 256),
    CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP
  );
  @Local private targetMochiRect: MeasuredRectVp = buildCompanionTargetFallbackRect(0, 0, 390);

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
  private hasMeasuredTargetMochi: boolean = false;
  private morphAnimToken: number = 0;
  private pendingOpenLaunchToken: number = -1;
  private pendingOpenPollTimerId: number = -1;
  private pendingOpenSafetyTimerId: number = -1;
  private pendingCloseLaunchToken: number = -1;
  private pendingCloseTimerId: number = -1;
  private idleFlightSyncTimerId: number = -1;
  private morphAnimationRunning: boolean = false;

  @Computed
  get currentMorphCardFrame(): MorphCardFrame {
    return computeMorphCardFrame(
      this.originCardRect,
      this.getShellWidthVp(),
      this.getFullScreenHeightVp(),
      this.getPageTopInWindowVp(),
      this.companionMorphProgress,
      this.session.reduceMotion
    );
  }

  @Computed
  get currentFlightTransform(): FlightMochiTransform {
    return computeFlightMochiTransform(
      this.originMochiRect,
      this.targetMochiRect,
      this.companionMorphProgress
    );
  }

  aboutToAppear(): void {
    try {
      this.snackBar = new HdsSnackBar(this.getUIContext());
    } catch (err) {
      this.snackBar = null;
    }
    this.mochiBridge.setCompanionSlotReadyListener((_size: SizeVp) => {
      this.handleCompanionSlotLayoutReady();
    });
    this.mochiBridge.setDockSlotReadyListener((_key: MochiSlotKey) => {
      this.scheduleIdleFlightSync(16);
    });
    this.initDockBridge();
    this.initTitleBarBridge();
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncFoldedMiniBarGeometry(false);
    this.syncMiniBarExpansion(false, true);
    this.scheduleIdleFlightSync(32);
  }

  aboutToDisappear(): void {
    this.clearPendingMorphLaunches();
    this.clearIdleFlightSyncTimer();
    this.mochiBridge.setCompanionSlotReadyListener(null);
    this.mochiBridge.setDockSlotReadyListener(null);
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
    this.titleBarState.mochiBridge = this.mochiBridge;
    this.titleBarState.theme = this.theme;
    this.titleBarState.currentTabIndex = this.currentTabIndex;
    this.titleBarState.tabTransitionDir = this.tabTransitionDir;
    this.titleBarState.creatingSideChat = this.creatingSideChat;
    this.titleBarState.mochiMorphProgress = this.companionMorphProgress;
    this.titleBarState.onCreateSideChat = () => {
      this.createAndOpenSideChatFromBar();
    };
    this.titleBarState.onOpenThreadSheet = () => {
      this.openThreadSheet();
    };
    this.titleBarState.onOpenCompanion = (tab: CompanionSheetTab) => {
      this.openCompanionWithMorph(tab);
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
    this.dockState.onPickMedia = () => {
      this.pickMediaFromDock();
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

  @Monitor('session.miniBarMode', 'session.voiceRecording', 'companion.activeTicketCount')
  onMiniBarLiveStateChanged(): void {
    this.syncDockGeometry(this.currentTabIndex, false);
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
    } else {
      this.unfoldedBarSideMargin = 14;
    }
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncFoldedMiniBarGeometry(false);
    this.syncMiniBarExpansion(false, true);
    this.handleViewportGeometryChanged();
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
      this.handleViewportGeometryChanged();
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
          backgroundBlurStyle: BlurStyle.COMPONENT_REGULAR,
          keyboardUpAvoidHeight: LengthMetrics.vp(80),
          keyboardDownAvoidHeight: LengthMetrics.vp(88 + Math.max(0, Math.round(this.winUtil.bottomSafeAreaVp))),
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

  private resolveUnfoldedMiniBarWidth(tabIdx: number): number {
    if (tabIdx === (RootTab.CHAT as number)) {
      return this.resolveUnfoldedChatMiniBarWidth();
    }
    const isLiveBanner: boolean = this.session.miniBarMode !== MiniBarMode.IDLE ||
      this.session.voiceRecording ||
      this.companion.getPrimaryRunningTicket() !== null;
    return isLiveBanner ? 248 : 56;
  }

  private syncDockGeometry(tabIdx: number, _animated: boolean): void {
    this.stopDockAnimator();
    if (!this.winUtil.isUnfolded) {
      return;
    }
    const targetWidth: number = this.resolveUnfoldedMiniBarWidth(tabIdx);
    const shellW: number = this.winUtil.windowWidthVp > 100
      ? this.winUtil.windowWidthVp
      : this.getShellWidthVp();
    const targetMargin: number = tabIdx === (RootTab.CHAT as number)
      ? 14
      : Math.max(14, Math.round((shellW - (232 + 12 + targetWidth)) / 2));
    if (this.unfoldedLargeMiniBarWidth !== targetWidth) {
      this.unfoldedLargeMiniBarWidth = targetWidth;
    }
    if (this.unfoldedBarSideMargin !== targetMargin) {
      this.unfoldedBarSideMargin = targetMargin;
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
    this.hasMeasuredMochiAnchor = false;
    this.mochiBridge.syncDockSlotForTab(
      targetIndex,
      this.shouldExpandMiniBar(),
      this.session.miniBarMode,
      this.session.voiceRecording,
      this.winUtil.isUnfolded,
      this.companion.getPrimaryRunningTicket() !== null
    );
    this.syncDockGeometry(targetIndex, false);
    this.syncMiniBarExpansion(true);
    if (this.foldedFocusProgress > 0.01) {
      this.syncFoldedMiniBarGeometry(false);
    }
    this.scheduleIdleFlightSync(24);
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

  private async pickMediaFromDock(): Promise<void> {
    if (this.dockUploading) {
      return;
    }
    this.dockUploading = true;
    this.dockState.dockUploading = true;
    try {
      const hostCtx = this.getUIContext().getHostContext();
      await AttachmentPickerHelper.pickAndUploadMedia(hostCtx, this.getActiveConversationId());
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
    const point: TouchObject | null = event.touches.length > 0
      ? event.touches[0]
      : (event.changedTouches.length > 0 ? event.changedTouches[0] : null);
    if (event.type === TouchType.Down) {
      this.dockVoiceTouchStartY = point !== null ? point.windowY : 0;
      return;
    }
    if (!this.session.voiceRecording) {
      return;
    }
    if (event.type === TouchType.Move) {
      const curY: number = point !== null ? point.windowY : this.dockVoiceTouchStartY;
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
    this.mochiBridge.syncDockSlotForTab(
      this.currentTabIndex,
      shouldExpand,
      this.session.miniBarMode,
      this.session.voiceRecording,
      this.winUtil.isUnfolded,
      this.companion.getPrimaryRunningTicket() !== null
    );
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
    this.scheduleIdleFlightSync(32);
  }

  private expandMiniBarFromOrb(): void {
    this.chatTabExpandedByUser = false;
    this.miniBarUserExpanded = !this.isFoldedChatMode();
    this.miniBarExpandedVisual = true;
    this.dockState.miniBarExpandedVisual = true;
    this.appliedMiniBarStyle = HdsBarStyle.EXPAND;
    this.mochiBridge.syncDockSlotForTab(
      this.currentTabIndex,
      true,
      this.session.miniBarMode,
      this.session.voiceRecording,
      this.winUtil.isUnfolded,
      this.companion.getPrimaryRunningTicket() !== null
    );
    this.syncFoldedCollapseShift(true);
    try {
      this.tabsController.applyMiniBarStyle(HdsBarStyle.EXPAND);
    } catch (err) {
      // ignore
    }
    this.scheduleIdleFlightSync(32);
  }

  private clearIdleFlightSyncTimer(): void {
    if (this.idleFlightSyncTimerId >= 0) {
      clearTimeout(this.idleFlightSyncTimerId);
      this.idleFlightSyncTimerId = -1;
    }
  }

  private clearPendingMorphLaunches(): void {
    this.pendingOpenLaunchToken = -1;
    if (this.pendingOpenPollTimerId >= 0) {
      clearTimeout(this.pendingOpenPollTimerId);
      this.pendingOpenPollTimerId = -1;
    }
    if (this.pendingOpenSafetyTimerId >= 0) {
      clearTimeout(this.pendingOpenSafetyTimerId);
      this.pendingOpenSafetyTimerId = -1;
    }
    this.pendingCloseLaunchToken = -1;
    if (this.pendingCloseTimerId >= 0) {
      clearTimeout(this.pendingCloseTimerId);
      this.pendingCloseTimerId = -1;
    }
  }

  private applyOriginRects(nextMochi: MeasuredRectVp, nextCard: MeasuredRectVp, flushSync: boolean): void {
    const mochiChanged: boolean = !areRectsNearlyEqual(this.originMochiRect, nextMochi, 0.25);
    const cardChanged: boolean = !areRectsNearlyEqual(this.originCardRect, nextCard, 0.25);
    if (!mochiChanged && !cardChanged) {
      return;
    }
    const commit = (): void => {
      if (mochiChanged) {
        this.originMochiRect = nextMochi;
      }
      if (cardChanged) {
        this.originCardRect = nextCard;
      }
    };
    if (flushSync) {
      NuonuoMotion.applySyncSafe(commit);
    } else {
      commit();
    }
  }

  private applyTargetMochiRect(nextTarget: MeasuredRectVp, flushSync: boolean): void {
    if (areRectsNearlyEqual(this.targetMochiRect, nextTarget, 0.25)) {
      return;
    }
    if (flushSync) {
      NuonuoMotion.applySyncSafe(() => {
        this.targetMochiRect = nextTarget;
      });
    } else {
      this.targetMochiRect = nextTarget;
    }
  }

  private syncIdleFlightOrigin(): void {
    const host: MochiSlotKey = this.mochiBridge.getActiveHost();
    if (this.companionMounted || host === 'flight' || host === 'companion') {
      return;
    }
    this.captureDockStartRects(false);
    if (!this.hasMeasuredTargetMochi) {
      const fallbackTarget: MeasuredRectVp = buildCompanionTargetFallbackRect(
        this.winUtil.topSafeAreaVp,
        this.getPageTopInWindowVp(),
        this.getShellWidthVp()
      );
      this.applyTargetMochiRect(fallbackTarget, false);
    }
  }

  private scheduleIdleFlightSync(delayMs: number = 16): void {
    if (this.companionMounted) {
      return;
    }
    this.clearIdleFlightSyncTimer();
    this.idleFlightSyncTimerId = setTimeout(() => {
      this.idleFlightSyncTimerId = -1;
      this.syncIdleFlightOrigin();
    }, delayMs);
  }

  private measureFlightLayerRectInRoot(): MeasuredRectVp | null {
    return MochiNodeBridge.measureNodeRectInContainer(
      this.getUIContext(),
      'nuonuo_mochi_flight_layer',
      'nuonuo_shell_root',
      'nuonuo_shell_root',
      MOCHI_CANONICAL_HEIGHT_VP * 0.5
    );
  }

  private isFlightLayerAlignedWith(expectedSlotRect: MeasuredRectVp): boolean {
    const flightMeasured: MeasuredRectVp | null = this.measureFlightLayerRectInRoot();
    return isFlightLayerAlignedWithSlot(flightMeasured, expectedSlotRect, 1.0);
  }

  private handleViewportGeometryChanged(): void {
    this.hasMeasuredTargetMochi = false;
    this.hasMeasuredMochiAnchor = false;
    const fallbackTarget: MeasuredRectVp = buildCompanionTargetFallbackRect(
      this.winUtil.topSafeAreaVp,
      this.getPageTopInWindowVp(),
      this.getShellWidthVp()
    );
    this.applyTargetMochiRect(fallbackTarget, false);
    if (this.companionMounted) {
      this.captureDockStartRects(true);
      this.captureCompanionTargetMochiRect(true);
    } else {
      this.syncIdleFlightOrigin();
      this.scheduleIdleFlightSync(24);
    }
  }

  @Monitor('session.companionSheetOpen')
  onExternalCompanionToggle(): void {
    if (this.session.companionSheetOpen && !this.companionMounted) {
      this.openCompanionWithMorph(this.session.companionSheetTab);
      return;
    }
    if (!this.session.companionSheetOpen && this.companionMounted) {
      this.clearPendingMorphLaunches();
      this.morphAnimToken += 1;
      this.morphAnimationRunning = false;
      this.mochiBridge.migrateBackToDock();
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = false;
        this.companionMounted = false;
        this.companionMorphProgress = 0;
        this.dockState.mochiMorphProgress = 0;
        this.titleBarState.mochiMorphProgress = 0;
      });
      this.scheduleIdleFlightSync(16);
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

  private resolveActiveInputPillWidthVp(): number {
    if (this.winUtil.isUnfolded) {
      return this.resolveUnfoldedChatMiniBarWidth();
    }
    if (this.foldedSmallMiniBarWidth >= 80) {
      return this.foldedSmallMiniBarWidth;
    }
    return Math.max(252, Math.round(this.getShellWidthVp() - 94));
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
    if (this.isChatTabActive() && this.miniBarExpandedVisual) {
      const pillW: number = this.resolveActiveInputPillWidthVp();
      return {
        x: Math.max(14, shellW - 14 - pillW),
        y: Math.max(80, shellH - bottomMargin - 56),
        width: pillW,
        height: 56,
        radius: 28,
        fromWindow: false
      };
    }
    const rightEdgeMargin: number = this.winUtil.isUnfolded ? this.unfoldedBarSideMargin : 14;
    return {
      x: Math.max(14, shellW - rightEdgeMargin - 56),
      y: Math.max(80, shellH - bottomMargin - 56),
      width: 56,
      height: 56,
      radius: 28,
      fromWindow: false
    };
  }

  private captureDockStartRects(flushSync: boolean = true): boolean {
    const uiCtx = this.getUIContext();
    const dockSlot: MochiSlotKey = this.mochiBridge.getActiveDockSlot();
    const isTitleHeroSlot: boolean = isChatTitleMochiSlot(dockSlot);
    const shellW: number = this.getShellWidthVp();
    const shellH: number = this.getShellHeightVp();
    const slotId: string = this.mochiBridge.getActiveDockAnchorId();
    const cardId: string = this.mochiBridge.getActiveDockCardId();
    const cardRadius: number = this.mochiBridge.getActiveDockCardRadius();
    const fallbackSlotRadius: number = isTitleHeroSlot
      ? MOCHI_CANONICAL_HEIGHT_VP * 0.5
      : this.mochiBridge.getActiveDockMochiSize() * 0.5;
    const navBackdropScale: number = resolveNavBackdropScale(
      this.companionMorphProgress,
      this.session.reduceMotion
    );

    let measuredSlot: MeasuredRectVp | null = MochiNodeBridge.measureNodeRectInContainer(
      uiCtx,
      slotId,
      'nuonuo_shell_nav_host',
      'nuonuo_shell_root',
      fallbackSlotRadius,
      navBackdropScale,
      shellW,
      shellH
    );
    let measuredCard: MeasuredRectVp | null = MochiNodeBridge.measureNodeRectInContainer(
      uiCtx,
      cardId,
      'nuonuo_shell_nav_host',
      'nuonuo_shell_root',
      cardRadius,
      navBackdropScale,
      shellW,
      shellH
    );

    // Strip any transient touch-press recoil scale on the slot or enclosing card so
    // resting endpoints match 1:1 on both takeoff and landing (zero press-scale drift).
    const slotLayout: SizeVp | null = MochiNodeBridge.measureNodeLayoutSizeVp(uiCtx, slotId);
    const cardLayout: SizeVp | null = MochiNodeBridge.measureNodeLayoutSizeVp(uiCtx, cardId);
    if (measuredSlot !== null && slotLayout !== null) {
      const sx: number = measuredSlot.width / slotLayout.width;
      const sy: number = measuredSlot.height / slotLayout.height;
      if (Math.abs(sx - 1.0) > 0.01 || Math.abs(sy - 1.0) > 0.01) {
        if (isTitleHeroSlot || dockSlot === 'dock_orb' || measuredCard === null) {
          measuredSlot = restoreCenteredLayoutSize(measuredSlot, slotLayout.width, slotLayout.height);
        } else {
          measuredSlot = unscaleRectAroundPivot(
            measuredSlot,
            sx,
            sy,
            measuredCard.x + measuredCard.width * 0.5,
            measuredCard.y + measuredCard.height * 0.5
          );
        }
      }
    }
    if (measuredCard !== null && cardLayout !== null) {
      if (Math.abs(measuredCard.width - cardLayout.width) > 0.5 ||
        Math.abs(measuredCard.height - cardLayout.height) > 0.5) {
        measuredCard = restoreCenteredLayoutSize(measuredCard, cardLayout.width, cardLayout.height);
      }
    }

    if (measuredSlot !== null) {
      const validY: boolean = isTitleHeroSlot
        ? (measuredSlot.y >= -8 && measuredSlot.y < shellH * 0.45)
        : (measuredSlot.y > 100 && measuredSlot.y < shellH);
      const validX: boolean = measuredSlot.x >= -24 && measuredSlot.x <= shellW + 24;
      if (validX && validY && measuredSlot.width >= 16 && measuredSlot.height >= 16) {
        let nextCard: MeasuredRectVp;
        if (measuredCard !== null && measuredCard.width >= 36 && measuredCard.height >= 36) {
          nextCard = {
            x: measuredCard.x,
            y: measuredCard.y,
            width: measuredCard.width,
            height: measuredCard.height,
            radius: Math.min(cardRadius, Math.min(measuredCard.width, measuredCard.height) * 0.5)
          };
        } else {
          const fallbackCard: MochiAnchorRect = this.resolveMochiOriginRect();
          const pillW: number = isTitleHeroSlot ? CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP : fallbackCard.width;
          nextCard = this.mochiBridge.deriveDockCardRectFromMochi(measuredSlot, pillW, false);
        }
        this.applyOriginRects(measuredSlot, nextCard, flushSync);
        return true;
      }
    }

    if (isTitleHeroSlot) {
      const fallbackMochi: MeasuredRectVp = buildTitleChatFallbackMochiRect(
        shellW,
        this.winUtil.topSafeAreaVp,
        this.winUtil.isUnfolded,
        this.winUtil.chatSideBarWidthVp
      );
      const fallbackCardRect: MeasuredRectVp = this.mochiBridge.deriveDockCardRectFromMochi(
        fallbackMochi,
        CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP,
        false
      );
      this.applyOriginRects(fallbackMochi, fallbackCardRect, flushSync);
      return false;
    }

    // Fallback for non-chat miniBar when node is not yet attached
    const fallbackCard: MochiAnchorRect = this.resolveMochiOriginRect();
    const mochiSz: number = this.mochiBridge.getActiveDockMochiSize();
    const nextCardRect: MeasuredRectVp = {
      x: fallbackCard.x,
      y: fallbackCard.y,
      width: fallbackCard.width,
      height: fallbackCard.height,
      radius: fallbackCard.radius
    };
    const nextMochiRect: MeasuredRectVp = dockSlot === 'dock_orb'
      ? {
          x: nextCardRect.x + (nextCardRect.width - mochiSz) * 0.5,
          y: nextCardRect.y + (nextCardRect.height - mochiSz) * 0.5,
          width: mochiSz,
          height: mochiSz,
          radius: mochiSz * 0.5
        }
      : {
          x: nextCardRect.x + 10,
          y: nextCardRect.y + (nextCardRect.height - mochiSz) * 0.5,
          width: mochiSz,
          height: mochiSz,
          radius: mochiSz * 0.5
        };
    this.applyOriginRects(nextMochiRect, nextCardRect, flushSync);
    return false;
  }

  private captureCompanionTargetMochiRect(flushSync: boolean = true): boolean {
    const uiCtx = this.getUIContext();
    const layoutSize: SizeVp | null = MochiNodeBridge.measureNodeLayoutSizeVp(uiCtx, 'nuonuo_companion_mochi_slot');
    const measured: MeasuredRectVp | null = MochiNodeBridge.measureNodeRectInContainer(
      uiCtx,
      'nuonuo_companion_mochi_slot',
      'nuonuo_companion_content_host',
      'nuonuo_shell_root',
      layoutSize !== null
        ? Math.min(layoutSize.width, layoutSize.height) * 0.5
        : COMPANION_MOCHI_SLOT_SIZE_VP * 0.5,
      1,
      this.getShellWidthVp(),
      this.getShellHeightVp(),
      0,
      -this.getPageTopInWindowVp()
    );
    if (isValidCompanionTargetRect(measured) && measured !== null) {
      if (layoutSize === null ||
        (Math.abs(measured.width - layoutSize.width) <= 2.0 &&
          Math.abs(measured.height - layoutSize.height) <= 2.0)) {
        this.hasMeasuredTargetMochi = true;
        this.applyTargetMochiRect(measured, flushSync);
        return true;
      }
    }
    return false;
  }

  private commitOpenFlightAndAnimate(launchToken: number): void {
    if (this.pendingOpenLaunchToken !== launchToken ||
      launchToken !== this.morphAnimToken ||
      !this.companionMounted) {
      return;
    }
    this.clearPendingMorphLaunches();
    if (!this.hasMeasuredTargetMochi) {
      this.captureCompanionTargetMochiRect(true);
    }
    NuonuoMotion.applySyncSafe(() => {
      this.mochiFlightVisible = true;
    });
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      this.mochiBridge.migrateTo('flight');
    }
    this.animateCompanionMorphTo(1, 0);
  }

  private tryLaunchPendingOpenFlight(launchToken: number, forceIfAlignedNotReady: boolean): void {
    if (this.pendingOpenLaunchToken !== launchToken ||
      launchToken !== this.morphAnimToken ||
      !this.companionMounted) {
      return;
    }
    this.captureDockStartRects(true);
    const targetReady: boolean = this.captureCompanionTargetMochiRect(true) || this.hasMeasuredTargetMochi;
    const flightAligned: boolean = this.isFlightLayerAlignedWith(this.originMochiRect);
    if ((targetReady && flightAligned) || forceIfAlignedNotReady) {
      this.commitOpenFlightAndAnimate(launchToken);
      return;
    }
    // Keep original dock orb visibly displayed while waiting 1 frame for flight layer transform to flush.
    if (this.pendingOpenPollTimerId < 0) {
      this.pendingOpenPollTimerId = setTimeout(() => {
        this.pendingOpenPollTimerId = -1;
        this.tryLaunchPendingOpenFlight(launchToken, false);
      }, 16);
    }
  }

  private handleCompanionSlotLayoutReady(): void {
    if (!this.companionMounted) {
      return;
    }
    this.captureCompanionTargetMochiRect(true);
    if (this.pendingOpenLaunchToken >= 0 && this.pendingOpenLaunchToken === this.morphAnimToken) {
      this.tryLaunchPendingOpenFlight(this.pendingOpenLaunchToken, false);
    }
  }

  private commitMorphProgressSync(p: number): void {
    NuonuoMotion.applySyncSafe(() => {
      this.companionMorphProgress = p;
      this.dockState.mochiMorphProgress = p;
      this.titleBarState.mochiMorphProgress = p;
    });
  }

  private interruptRunningMorphAnimation(p: number): void {
    this.clearPendingMorphLaunches();
    this.morphAnimToken += 1;
    if (this.morphAnimationRunning) {
      this.morphAnimationRunning = false;
      NuonuoMotion.animateV2(this.getUIContext(), { duration: 0 }, () => {
        this.companionMorphProgress = p;
        this.dockState.mochiMorphProgress = p;
        this.titleBarState.mochiMorphProgress = p;
      });
      return;
    }
    this.commitMorphProgressSync(p);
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
    this.clearPendingMorphLaunches();
    this.clearIdleFlightSyncTimer();
    this.morphAnimToken += 1;
    this.morphAnimationRunning = false;
    this.dismissKeyboardForCompanion();
    this.captureDockStartRects(true);
    const useFlight: boolean = !this.session.reduceMotion;
    const flightReady: boolean = useFlight && this.isFlightLayerAlignedWith(this.originMochiRect);
    NuonuoMotion.applySyncSafe(() => {
      this.companionMounted = true;
      this.companionMorphProgress = 0;
      this.dockState.mochiMorphProgress = 0;
      this.titleBarState.mochiMorphProgress = 0;
      this.mochiFlightVisible = flightReady;
    });
    if (!this.session.companionSheetOpen) {
      this.session.openCompanion(tab);
    }
    if (!useFlight) {
      this.mochiBridge.migrateTo('companion');
    } else if (flightReady) {
      this.mochiBridge.migrateTo('flight');
    }
  }

  private updateCompanionDrag(dyUpVp: number): void {
    if (!this.companionMounted) {
      this.startCompanionDrag(CompanionSheetTab.ACTIVITY);
    }
    const span: number = this.getCompanionDragSpanVp();
    const p: number = Math.max(0, Math.min(1, dyUpVp / span));
    if (!this.session.reduceMotion && this.mochiBridge.getActiveHost() !== 'flight') {
      this.captureDockStartRects(true);
      if (this.isFlightLayerAlignedWith(this.originMochiRect) || p > 0.02) {
        NuonuoMotion.applySyncSafe(() => {
          this.mochiFlightVisible = true;
        });
        this.mochiBridge.migrateTo('flight');
      }
    }
    this.interruptRunningMorphAnimation(p);
  }

  private finishCompanionDrag(_dyUpVp: number, velocityUpVpSec: number): void {
    if (!this.companionMounted) {
      return;
    }
    const p: number = this.companionMorphProgress;
    const commitOpen: boolean = p >= 0.24 || velocityUpVpSec >= 380;
    const targetP: number = commitOpen ? 1 : 0;
    if (!this.session.reduceMotion && this.mochiBridge.getActiveHost() !== 'flight') {
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = true;
      });
      this.mochiBridge.migrateTo('flight');
    }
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
    const span: number = this.getCompanionDragSpanVp();
    const p: number = Math.max(0, Math.min(1, 1 - dyDownVp / span));
    if (this.session.reduceMotion) {
      this.interruptRunningMorphAnimation(p);
      return;
    }
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      // Refresh both live endpoints before handoff so rotation/fold/resize never leaves stale rects.
      this.captureCompanionTargetMochiRect(true);
      this.captureDockStartRects(true);
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = true;
      });
      this.mochiBridge.migrateTo('flight');
    }
    this.interruptRunningMorphAnimation(p);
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
    this.clearPendingMorphLaunches();
    const token: number = ++this.morphAnimToken;
    this.morphAnimationRunning = true;
    // Critically damped springs (zeta > 1.0) eliminate endpoint overshoot before host migration.
    const stiffness: number = targetP >= 0.5 ? 250 : 280;
    const damping: number = targetP >= 0.5 ? 32 : 34;
    const onDone = (): void => {
      if (token !== this.morphAnimToken) {
        return;
      }
      this.morphAnimationRunning = false;
      if (targetP <= 0) {
        this.mochiBridge.migrateBackToDock();
        NuonuoMotion.applySyncSafe(() => {
          this.mochiFlightVisible = false;
          this.companionMounted = false;
          this.companionMorphProgress = 0;
          this.dockState.mochiMorphProgress = 0;
          this.titleBarState.mochiMorphProgress = 0;
        });
        if (this.session.companionSheetOpen) {
          this.session.closeCompanion();
        }
        this.scheduleIdleFlightSync(16);
      } else {
        this.captureCompanionTargetMochiRect(true);
        this.mochiBridge.migrateTo('companion');
        NuonuoMotion.applySyncSafe(() => {
          this.companionMorphProgress = 1;
          this.dockState.mochiMorphProgress = 1;
          this.titleBarState.mochiMorphProgress = 1;
          this.mochiFlightVisible = false;
        });
      }
    };
    const commitTarget = (): void => {
      this.companionMorphProgress = targetP;
      this.dockState.mochiMorphProgress = targetP;
      this.titleBarState.mochiMorphProgress = targetP;
    };
    try {
      this.getUIContext().animateTo(
        this.session.reduceMotion
          ? { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut, onFinish: onDone }
          : { curve: curves.interpolatingSpring(normVelocity, 1, stiffness, damping), onFinish: onDone },
        () => {
          NuonuoMotion.applySyncSafe(commitTarget);
        }
      );
    } catch (err) {
      NuonuoMotion.applySyncSafe(commitTarget);
      onDone();
    }
  }

  private openCompanionWithMorph(tab: CompanionSheetTab = CompanionSheetTab.ACTIVITY): void {
    if (this.companionMounted && this.companionMorphProgress >= 0.95) {
      return;
    }
    this.clearPendingMorphLaunches();
    this.clearIdleFlightSyncTimer();
    const launchToken: number = ++this.morphAnimToken;
    const wasAlreadyMounted: boolean = this.companionMounted;
    this.dismissKeyboardForCompanion();
    this.captureDockStartRects(true);

    if (this.session.reduceMotion) {
      const startP: number = wasAlreadyMounted ? this.companionMorphProgress : 0;
      NuonuoMotion.applySyncSafe(() => {
        this.companionMounted = true;
        this.companionMorphProgress = startP;
        this.dockState.mochiMorphProgress = startP;
        this.titleBarState.mochiMorphProgress = startP;
        this.mochiFlightVisible = false;
      });
      this.session.openCompanion(tab);
      this.mochiBridge.migrateTo('companion');
      this.animateCompanionMorphTo(1, 0);
      return;
    }

    if (wasAlreadyMounted && (this.companionMorphProgress > 0.01 || this.mochiBridge.getActiveHost() === 'flight')) {
      // Interrupted close: reverse smoothly from current progress without snapping back to 0.
      this.captureCompanionTargetMochiRect(true);
      this.session.openCompanion(tab);
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = true;
      });
      if (this.mochiBridge.getActiveHost() !== 'flight') {
        this.mochiBridge.migrateTo('flight');
      }
      this.animateCompanionMorphTo(1, 0);
      return;
    }

    // Mount Companion at p=0 while keeping the original dock orb visible in place until
    // both #nuonuo_companion_mochi_slot is measured and #nuonuo_mochi_flight_layer's committed
    // transform matches the live dock slot (eliminates frame-0 placeholder / stale cross-tab jumps).
    NuonuoMotion.applySyncSafe(() => {
      this.companionMounted = true;
      this.companionMorphProgress = 0;
      this.dockState.mochiMorphProgress = 0;
      this.titleBarState.mochiMorphProgress = 0;
      this.mochiFlightVisible = false;
    });
    this.session.openCompanion(tab);
    this.pendingOpenLaunchToken = launchToken;
    this.pendingOpenSafetyTimerId = setTimeout(() => {
      this.pendingOpenSafetyTimerId = -1;
      this.tryLaunchPendingOpenFlight(launchToken, true);
    }, 48);
  }

  private commitCloseFlightAndAnimate(closeToken: number): void {
    if (this.pendingCloseLaunchToken !== closeToken || closeToken !== this.morphAnimToken) {
      return;
    }
    this.clearPendingMorphLaunches();
    NuonuoMotion.applySyncSafe(() => {
      this.mochiFlightVisible = true;
    });
    if (this.mochiBridge.getActiveHost() !== 'flight') {
      this.mochiBridge.migrateTo('flight');
    }
    this.animateCompanionMorphTo(0, 0);
  }

  private closeCompanionWithMorph(): void {
    if (!this.companionMounted && !this.session.companionSheetOpen) {
      return;
    }
    this.clearPendingMorphLaunches();
    if (this.session.reduceMotion) {
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = false;
      });
      this.animateCompanionMorphTo(0, 0);
      return;
    }
    // Re-measure both live resting slots right before takeoff so close always lands at 0.0vp delta.
    this.captureCompanionTargetMochiRect(true);
    this.captureDockStartRects(true);
    if (this.mochiBridge.getActiveHost() === 'flight' || this.isFlightLayerAlignedWith(this.targetMochiRect)) {
      NuonuoMotion.applySyncSafe(() => {
        this.mochiFlightVisible = true;
      });
      if (this.mochiBridge.getActiveHost() !== 'flight') {
        this.mochiBridge.migrateTo('flight');
      }
      this.animateCompanionMorphTo(0, 0);
      return;
    }
    // Wait 1 frame while keeping Mochi visibly in Companion until flight layer flushes updated target rect.
    const closeToken: number = ++this.morphAnimToken;
    this.pendingCloseLaunchToken = closeToken;
    this.pendingCloseTimerId = setTimeout(() => {
      this.pendingCloseTimerId = -1;
      this.commitCloseFlightAndAnimate(closeToken);
    }, 16);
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
          componentId: 'nuonuo_title_settings_btn',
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
    return tabIdx > this.currentTabIndex ? 10 : -10;
  }

  private buildThreadSheetOptions(): SheetOptions {
    if (isNativeImmersiveMaterialSupported()) {
      return {
        showClose: false,
        detents: [SheetSize.MEDIUM, SheetSize.LARGE],
        preferType: SheetType.CENTER,
        dragBar: true,
        systemMaterial: buildHdsSheetMaterial(this.session.hdsMaterialTier, this.theme.isDark),
        onDisappear: () => {
          this.threadSheetOpen = false;
        }
      };
    }
    return {
      showClose: false,
      detents: [SheetSize.MEDIUM, SheetSize.LARGE],
      preferType: SheetType.CENTER,
      dragBar: true,
      blurStyle: BlurStyle.COMPONENT_THIN,
      backgroundColor: this.theme.isDark ? '#8C121317' : '#A6F7F8FC',
      onDisappear: () => {
        this.threadSheetOpen = false;
      }
    };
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
        title: (param as NavRouteParam)?.title ?? '成果预览',
        fileSize: (param as NavRouteParam)?.fileSize ?? 0,
        mime: (param as NavRouteParam)?.mime ?? ''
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
    } else if (name === SecondaryRoutes.BROWSER_TAKEOVER) {
      BrowserTakeoverPage({
        targetKey: (param as NavRouteParam)?.browserKey ?? '',
        reason: (param as NavRouteParam)?.browserReason ?? '',
        initialUrl: (param as NavRouteParam)?.browserInitialUrl ?? '',
        initialHasDesktop: (param as NavRouteParam)?.browserHasDesktop === true,
        initialComputerId: (param as NavRouteParam)?.browserComputerId ?? '',
        ticketId: (param as NavRouteParam)?.ticketId ?? ''
      })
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
                    topContentPadding: CHAT_TOP_CONTENT_BASE_PADDING_VP + this.winUtil.topSafeAreaVp,
                    bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp),
                    foldedInputFocused: !this.winUtil.isUnfolded && this.foldedInputFocused
                  })
                }
                .width('100%')
                .height('100%')
                .opacity(this.currentTabIndex === (RootTab.CHAT as number) ? 1 : 0.92)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.CHAT as number) })
                .animation({
                  duration: this.session.reduceMotion ? 80 : 140,
                  curve: Curve.FastOutSlowIn
                })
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
                .opacity(this.currentTabIndex === (RootTab.FEED as number) ? 1 : 0.92)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.FEED as number) })
                .animation({
                  duration: this.session.reduceMotion ? 80 : 140,
                  curve: Curve.FastOutSlowIn
                })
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
                .opacity(this.currentTabIndex === (RootTab.PROGRESS as number) ? 1 : 0.92)
                .translate({ x: this.resolveTabPageOffsetX(RootTab.PROGRESS as number) })
                .animation({
                  duration: this.session.reduceMotion ? 80 : 140,
                  curve: Curve.FastOutSlowIn
                })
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
          barOpacity: this.winUtil.isUnfolded ? (this.winUtil.isKeyboardOpen ? 0 : 1) : this.foldedBarOpacity,
          barSideMargin: this.winUtil.isUnfolded ? this.unfoldedBarSideMargin : 14,
          barBottomMargin: Math.max(14, Math.round(this.winUtil.bottomSafeAreaVp)),
          gradientMask: {
            maskColor: this.theme.isDark
              ? '#CC000000'
              : (this.isChatTabActive() ? '#CCF0F0F0' : '#CCF4F6FA'),
            maskHeight: 88
          },
          systemMaterialEffect: {
            materialType: resolveHdsMaterialType(),
            materialLevel: resolveHdsMaterialLevel(this.session.hdsMaterialTier)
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
                this.mochiBridge.syncDockSlotForTab(
                  this.currentTabIndex,
                  targetExpanded,
                  this.session.miniBarMode,
                  this.session.voiceRecording,
                  this.winUtil.isUnfolded,
                  this.companion.getPrimaryRunningTicket() !== null
                );
                this.syncFoldedCollapseShift(true);
                this.scheduleIdleFlightSync(32);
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
                this.scheduleIdleFlightSync(32);
                return;
              }
              this.miniBarExpandedVisual = expanded;
              this.dockState.miniBarExpandedVisual = expanded;
              this.chatTabExpandedByUser = nextChatTabExpanded;
              this.miniBarUserExpanded = nextMiniBarUserExpanded;
              this.mochiBridge.syncDockSlotForTab(
                this.currentTabIndex,
                expanded,
                this.session.miniBarMode,
                this.session.voiceRecording,
                this.winUtil.isUnfolded,
                this.companion.getPrimaryRunningTicket() !== null
              );
              this.syncFoldedCollapseShift(true);
              this.scheduleIdleFlightSync(32);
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
      .id('nuonuo_shell_nav_host')
      .mode(NavigationMode.Stack)
      .titleMode(this.isChatTabActive() ? HdsNavigationTitleMode.FULL : HdsNavigationTitleMode.MINI)
      .enableModeChangeAnimation(false)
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
        style: buildHdsTitleBarStyle(
          this.theme,
          resolveHdsMaterialLevel(this.session.hdsMaterialTier),
          this.isChatTabActive() ? '#E6F0F0F0' : undefined
        )
      })
      .navDestination(this.routeDestinationBuilder)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .scale({
        x: resolveNavBackdropScale(this.companionMorphProgress, this.session.reduceMotion),
        y: resolveNavBackdropScale(this.companionMorphProgress, this.session.reduceMotion)
      })
      .bindSheet(this.threadSheetOpen!!, this.threadSheetBuilder(), this.buildThreadSheetOptions())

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
          .width(this.winUtil.isUnfolded ? this.unfoldedLargeMiniBarWidth : '100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .padding(this.winUtil.isUnfolded ? { right: this.unfoldedBarSideMargin } : {})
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
          .backgroundColor(this.theme.isDark ? '#66000000' : '#2E000000')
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
          .id('nuonuo_companion_content_host')
          .width(this.getShellWidthVp())
          .height(this.getFullScreenHeightVp())
          .scale({
            x: this.currentMorphCardFrame.contentScale,
            y: this.currentMorphCardFrame.contentScale,
            centerX: 0,
            centerY: 0
          })
          .opacity(this.currentMorphCardFrame.contentOpacity)
          .renderGroup(this.companionMorphProgress > 0.01 && this.companionMorphProgress < 0.99)
          .onAreaChange(() => {
            this.handleCompanionSlotLayoutReady();
          })
        }
        .id('nuonuo_companion_morph_card')
        .position({
          x: this.currentMorphCardFrame.x,
          y: this.currentMorphCardFrame.y
        })
        .width(this.currentMorphCardFrame.width)
        .height(this.currentMorphCardFrame.height)
        .borderRadius(this.currentMorphCardFrame.radius)
        .clip(true)
        .backgroundColor(resolveHdsOverlayTint(this.theme, this.session.hdsMaterialTier))
        .backgroundBlurStyle(resolveHdsOverlayBlurStyle(this.session.hdsMaterialTier))
        .opacity(this.currentMorphCardFrame.opacity)
        .border({
          width: !this.session.reduceMotion && this.companionMorphProgress < 0.99 ? 0.85 : 0,
          color: this.theme.activeNeutralBorder
        })
        .shadow(!this.session.reduceMotion && this.companionMorphProgress > 0.08 && this.companionMorphProgress < 0.98
          ? this.theme.floatingShadow()
          : { radius: 0, color: '#00000000' })
      }

      // Persistent GPU flight layer (always mounted, pre-laid-out at canonical 67.6x49.4vp, and
      // pre-positioned to the active dock slot while idle so takeoff & close handoffs start at 0.0vp delta)
      Stack({ alignContent: Alignment.Center }) {
        NodeContainer(this.mochiBridge.flight)
          .id('nuonuo_mochi_flight_slot')
          .width(MOCHI_CANONICAL_WIDTH_VP)
          .height(MOCHI_CANONICAL_HEIGHT_VP)
          .hitTestBehavior(HitTestMode.None)
      }
      .id('nuonuo_mochi_flight_layer')
      .width(MOCHI_CANONICAL_WIDTH_VP)
      .height(MOCHI_CANONICAL_HEIGHT_VP)
      .clip(false)
      .translate({
        x: this.currentFlightTransform.translateX,
        y: this.currentFlightTransform.translateY
      })
      .scale({
        x: this.currentFlightTransform.scale,
        y: this.currentFlightTransform.scale
      })
      .visibility(this.mochiFlightVisible ? Visibility.Visible : Visibility.Hidden)
      .hitTestBehavior(HitTestMode.None)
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
      let geometryChanged: boolean = false;
      if (Number.isFinite(gx)) {
        if (Math.abs(this.rootGlobalX - gx) >= 1) {
          geometryChanged = true;
        }
        this.rootGlobalX = gx;
      }
      if (Number.isFinite(gy)) {
        if (Math.abs(this.rootGlobalY - gy) >= 1) {
          geometryChanged = true;
        }
        this.rootGlobalY = gy;
      }
      if (Number.isFinite(w) && w > 100) {
        const prevW: number = this.rootWidthVp;
        this.rootWidthVp = w;
        if (Math.abs(prevW - w) >= 1) {
          geometryChanged = true;
          if (this.winUtil.isUnfolded) {
            this.syncDockGeometry(this.currentTabIndex, false);
          } else {
            this.syncFoldedMiniBarGeometry(false);
          }
        }
      }
      if (Number.isFinite(h) && h > 100) {
        if (Math.abs(this.rootHeightVp - h) >= 1) {
          geometryChanged = true;
        }
        this.rootHeightVp = h;
      }
      if (geometryChanged) {
        this.handleViewportGeometryChanged();
      } else if (!this.companionMounted) {
        this.scheduleIdleFlightSync(16);
      }
    })
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.theme.canvasGradientColors()
    })
  }
}
