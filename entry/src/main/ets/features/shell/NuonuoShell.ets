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
import { LucideIcon, resolveLucideResource } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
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
import {
  COMPANION_GEOMETRY_ID,
  MochiDockState,
  NuonuoTabItem,
  buildMochiMiniBarHost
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
  @Local private pressedActionKey: string = '';
  @Local private threadSheetOpen: boolean = false;
  @Local private materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  @Local private miniBarExpandedVisual: boolean = true;
  @Local private miniBarUserExpanded: boolean = false;
  @Local private chatTabExpandedByUser: boolean = false;
  @Local private dockUploading: boolean = false;
  @Local private creatingSideChat: boolean = false;
  @Local private unfoldedLargeMiniBarWidth: number = 640;
  @Local private unfoldedBarSideMargin: number = 14;

  private readonly tabsController: HdsTabsController = new HdsTabsController();
  private readonly chatScroller: Scroller = new Scroller();
  private readonly feedScroller: Scroller = new Scroller();
  private readonly planScroller: Scroller = new Scroller();
  private readonly dockState: MochiDockState = new MochiDockState();
  private miniBarContent: ComponentContent<Object> | null = null;
  private snackBar: HdsSnackBar | null = null;
  private dockAnimator: AnimatorResult | null = null;
  private dockVoiceTouchStartY: number = 0;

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
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncMiniBarExpansion();
  }

  aboutToDisappear(): void {
    this.stopDockAnimator();
    if (this.miniBarContent !== null) {
      try {
        this.miniBarContent.dispose();
      } catch (err) {
        // ignore
      }
      this.miniBarContent = null;
    }
  }

  private initDockBridge(): void {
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
    this.dockState.onExpandFromOrb = () => {
      this.expandMiniBarFromOrb();
    };
    this.dockState.onStopTts = () => {
      StoreHub.get().stopTts().catch(() => {});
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
    this.syncMiniBarExpansion();
  }

  @Monitor('session.voiceRecording')
  onVoiceRecordingChanged(): void {
    this.syncMiniBarExpansion();
  }

  @Monitor('session.pendingPairUri')
  onIncomingPairUri(): void {
    if (this.session.pendingPairUri.trim().length > 0 && this.router.currentRoute !== SecondaryRoutes.CONNECT) {
      this.session.closeCompanion();
      this.threadSheetOpen = false;
      this.router.openConnectServer('扫码配对');
    }
  }

  @Monitor('winUtil.isKeyboardOpen')
  onDockVisibilityChanged(): void {
    // On Tab 0 (Chat), do NOT mutate HdsTabs or its barFloatingStyle when the keyboard toggles:
    // the live TextInput lives directly inside HdsTabs.miniBar, and KeyboardAvoidMode.RESIZE
    // lifts the dock natively above the keyboard without tearing down TextInput focus.
    if (this.isChatTabActive()) {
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
    }
    this.syncDockGeometry(this.currentTabIndex, false);
    this.syncMiniBarExpansion();
    if (!this.winUtil.isKeyboardOpen || this.isChatTabActive()) {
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

  private resolveUnfoldedChatMiniBarWidth(): number {
    // Fill the right split-screen chat pane symmetrically (14vp from actual sidebar divider, 14vp from right edge)
    const sideWidth: number = Math.max(240, this.winUtil.chatSideBarWidthVp);
    const rightPaneAvailable: number = Math.round(this.winUtil.windowWidthVp - sideWidth - 28);
    return Math.max(328, rightPaneAvailable);
  }

  private computeTargetUnfoldedMiniBarWidth(tabIdx: number): number {
    if (tabIdx === (RootTab.CHAT as number)) {
      return this.resolveUnfoldedChatMiniBarWidth();
    }
    return 288;
  }

  private computeTargetBarSideMargin(tabIdx: number): number {
    if (!this.winUtil.isUnfolded || tabIdx === (RootTab.CHAT as number)) {
      return 14;
    }
    // Center the [232vp 3-Tab Pill] + 16vp gap + [288vp Mochi Pill] pair cleanly on wide unfolded screens
    const centeredPairWidth: number = 232 + 16 + 288;
    return Math.max(14, Math.round((this.winUtil.windowWidthVp - centeredPairWidth) / 2));
  }

  private syncDockGeometry(tabIdx: number, animated: boolean): void {
    const targetWidth: number = this.computeTargetUnfoldedMiniBarWidth(tabIdx);
    const targetMargin: number = this.computeTargetBarSideMargin(tabIdx);
    this.stopDockAnimator();
    if (!animated || !this.winUtil.isUnfolded || this.session.reduceMotion ||
      (this.unfoldedLargeMiniBarWidth === targetWidth && this.unfoldedBarSideMargin === targetMargin)) {
      this.unfoldedLargeMiniBarWidth = targetWidth;
      this.unfoldedBarSideMargin = targetMargin;
      return;
    }
    const fromWidth: number = this.unfoldedLargeMiniBarWidth;
    const fromMargin: number = this.unfoldedBarSideMargin;
    try {
      const options: AnimatorOptions = {
        duration: 280,
        easing: 'cubic-bezier(0.22, 1.0, 0.36, 1.0)',
        delay: 0,
        fill: 'forwards',
        direction: 'normal',
        iterations: 1,
        begin: 0,
        end: 1
      };
      const anim: AnimatorResult = this.getUIContext().createAnimator(options);
      anim.onFrame = (progress: number) => {
        const nextW: number = Math.round(fromWidth + (targetWidth - fromWidth) * progress);
        const nextM: number = Math.round(fromMargin + (targetMargin - fromMargin) * progress);
        if (this.unfoldedLargeMiniBarWidth !== nextW) {
          this.unfoldedLargeMiniBarWidth = nextW;
        }
        if (this.unfoldedBarSideMargin !== nextM) {
          this.unfoldedBarSideMargin = nextM;
        }
      };
      anim.onFinish = () => {
        this.unfoldedLargeMiniBarWidth = targetWidth;
        this.unfoldedBarSideMargin = targetMargin;
        if (this.dockAnimator === anim) {
          this.dockAnimator = null;
        }
      };
      anim.onCancel = () => {
        if (this.dockAnimator === anim) {
          this.dockAnimator = null;
        }
      };
      this.dockAnimator = anim;
      anim.play();
    } catch (err) {
      this.unfoldedLargeMiniBarWidth = targetWidth;
      this.unfoldedBarSideMargin = targetMargin;
    }
  }

  private beginTabSwitch(targetIndex: number): void {
    if (targetIndex < 0 || targetIndex > 2) {
      return;
    }
    if (this.currentTabIndex === targetIndex) {
      if (targetIndex === (RootTab.CHAT as number) && this.chatTabExpandedByUser) {
        this.chatTabExpandedByUser = false;
        this.syncMiniBarExpansion();
      }
      return;
    }
    if (targetIndex !== (RootTab.CHAT as number) && this.winUtil.isKeyboardOpen) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
    }
    this.tabTransitionDir = targetIndex >= this.currentTabIndex ? 1 : -1;
    const applyState = (): void => {
      this.currentTabIndex = targetIndex;
      this.dockState.currentTabIndex = targetIndex;
      this.session.activeTab = targetIndex as RootTab;
      this.chatTabExpandedByUser = false;
      this.miniBarUserExpanded = false;
    };
    try {
      this.getUIContext().animateTo(
        this.session.reduceMotion
          ? { duration: 140, curve: Curve.EaseOut }
          : { duration: 240, curve: Curve.FastOutSlowIn },
        applyState
      );
    } catch (err) {
      applyState();
    }
    this.syncDockGeometry(targetIndex, true);
    this.syncMiniBarExpansion();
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
    if (this.chat.draftText.trim().length > 0) {
      return;
    }
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (err) {
      // ignore
    }
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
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
      const slideUpPx: number = this.dockVoiceTouchStartY - curY;
      StoreHub.get().setVoiceCancelArmed(slideUpPx > 56);
      return;
    }
    if (event.type === TouchType.Up) {
      StoreHub.get().finishVoiceRecordingAndSend(this.getActiveConversationId()).then((sentText: string) => {
        if (sentText.length > 0) {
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

  private syncMiniBarExpansion(): void {
    const forceExpand: boolean = this.session.miniBarMode !== MiniBarMode.IDLE || this.session.voiceRecording;
    const defaultChatExpand: boolean = this.isFoldedChatMode() && !this.chatTabExpandedByUser;
    const shouldExpand: boolean = forceExpand || defaultChatExpand || this.miniBarUserExpanded || this.winUtil.isUnfolded;
    try {
      this.tabsController.applyMiniBarStyle(shouldExpand ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE);
      this.miniBarExpandedVisual = shouldExpand;
      this.dockState.miniBarExpandedVisual = shouldExpand;
    } catch (err) {
      // ignore if controller not yet attached
    }
  }

  private expandMiniBarFromOrb(): void {
    this.chatTabExpandedByUser = false;
    this.miniBarUserExpanded = true;
    this.miniBarExpandedVisual = true;
    this.dockState.miniBarExpandedVisual = true;
    try {
      this.tabsController.applyMiniBarStyle(HdsBarStyle.EXPAND);
    } catch (err) {
      // ignore
    }
  }

  private openCompanionWithMorph(tab: CompanionSheetTab = CompanionSheetTab.ACTIVITY): void {
    if (this.session.companionSheetOpen) {
      return;
    }
    try {
      this.getUIContext().animateTo(
        this.session.reduceMotion
          ? { duration: 180, curve: Curve.EaseOut }
          : { curve: curves.interpolatingSpring(0, 1, 260, 30) },
        () => {
          this.session.openCompanion(tab);
        }
      );
    } catch (err) {
      this.session.openCompanion(tab);
    }
  }

  private closeCompanionWithMorph(): void {
    if (!this.session.companionSheetOpen) {
      return;
    }
    try {
      this.getUIContext().animateTo(
        this.session.reduceMotion
          ? { duration: 160, curve: Curve.EaseInOut }
          : { curve: curves.interpolatingSpring(0, 1, 280, 32) },
        () => {
          this.session.closeCompanion();
        }
      );
    } catch (err) {
      this.session.closeCompanion();
    }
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

  private getActiveChatTitle(): string {
    if (!this.session.authenticated) {
      return `${this.session.getAssistantName()} · 预览`;
    }
    if (this.chat.activeConversationId.length > 0 &&
      this.chat.activeConversationId !== this.session.getMainConversationId()) {
      for (let i: number = 0; i < this.chat.conversations.length; i++) {
        const c: ConversationItem = this.chat.conversations[i];
        if (c.id === this.chat.activeConversationId && c.title && c.title.trim().length > 0) {
          return c.title.trim();
        }
      }
    }
    return `${this.session.getAssistantName()} · 主聊`;
  }

  private async createAndOpenSideChatFromBar(): Promise<void> {
    if (this.creatingSideChat) {
      return;
    }
    this.creatingSideChat = true;
    try {
      const created: ConversationItem = await this.chat.createSideChat();
      await this.chat.loadConversation(created.id, false);
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '新建侧聊失败';
      this.session.showSnack(msg, 'danger');
    } finally {
      this.creatingSideChat = false;
    }
  }

  private buildTitleTransition(): TransitionEffect {
    if (this.session.reduceMotion) {
      return TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut });
    }
    const dir: number = this.tabTransitionDir;
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: dir * 16 }))
        .animation({ duration: 210, delay: 45, curve: Curve.FastOutSlowIn }),
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: -dir * 10 }))
        .animation({ duration: 95, curve: Curve.EaseIn })
    );
  }

  private setActionPressed(key: string, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedActionKey = key;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.pressedActionKey === key) {
        this.pressedActionKey = '';
      }
    }
  }

  @Builder
  private renderTitleBarStack() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.currentTabIndex === (RootTab.CHAT as number) && this.winUtil.isUnfolded) {
        // Unfolded Figma 08_Unfolded: seamless 256vp left rail ("会话" Serif + circular "+") | right active chat title
        Row() {
          Row({ space: 8 }) {
            Text('会话')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(20))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            Blank()

            Button({ type: ButtonType.Circle, stateEffect: true }) {
              LucideIcon({ name: 'plus', iconSize: 16, tintColor: this.theme.textPrimary })
            }
            .width(32)
            .height(32)
            .backgroundColor(this.theme.card)
            .border({ width: 0.85, color: this.theme.hairline })
            .scale(this.pressedActionKey === 'rail_plus' ? { x: 0.88, y: 0.88 } : { x: 1, y: 1 })
            .animation({ curve: curves.springMotion(0.28, 0.80) })
            .enabled(!this.creatingSideChat)
            .accessibilityText('新建侧聊')
            .onTouch((event: TouchEvent) => {
              this.setActionPressed('rail_plus', event);
            })
            .onClick(() => {
              this.createAndOpenSideChatFromBar();
            })
          }
          .width(this.winUtil.chatSideBarWidthVp)
          .height(56)
          .padding({ left: 20, right: 16 })
          .backgroundColor(Color.Transparent)
          .alignItems(VerticalAlign.Center)

          Row() {
            Text(this.getActiveChatTitle())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(16))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .height(56)
          .padding({ left: 24, right: 64 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height(56)
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      } else if (this.currentTabIndex === (RootTab.CHAT as number)) {
        // Folded Figma 02_Chat / 03_Chat_OLED: crisp porcelain ThreadCapsule [● 糯糯 · 主聊 ∨]
        Row() {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 7 }) {
              Circle()
                .width(6)
                .height(6)
                .fill(this.session.authenticated && !this.session.online ? this.theme.warning : this.theme.brand)

              Text(this.getActiveChatTitle())
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 168 })

              LucideIcon({ name: 'chevron_down', iconSize: 14, tintColor: this.theme.textTertiary })
            }
            .padding({ left: 12, right: 10 })
            .alignItems(VerticalAlign.Center)
          }
          .height(36)
          .backgroundColor(this.theme.topBarButtonBg)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .scale(this.pressedActionKey === 'thread_capsule' ? { x: 0.94, y: 0.94 } : { x: 1, y: 1 })
          .animation({ curve: curves.springMotion(0.28, 0.80) })
          .accessibilityText('切换会话')
          .onTouch((event: TouchEvent) => {
            this.setActionPressed('thread_capsule', event);
          })
          .onClick(() => {
            this.threadSheetOpen = true;
          })
        }
        .width('100%')
        .height(56)
        .padding({ left: 18, right: 68 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      } else if (this.currentTabIndex === (RootTab.FEED as number)) {
        // Clean Serif page title only — synchronized directional crossfade
        Row() {
          Text('动态')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(24))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .maxLines(1)
        }
        .width('100%')
        .height(56)
        .padding({ left: 18, right: 68 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      } else {
        // Clean Serif page title only — synchronized directional crossfade
        Row() {
          Text('计划')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(24))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .maxLines(1)
        }
        .width('100%')
        .height(56)
        .padding({ left: 18, right: 68 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      }
    }
    .width('100%')
    .height(56)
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
      selectedIndex: this.currentTabIndex,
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
        HdsTabs({
          controller: this.tabsController
        }) {
          // Tab 0: 聊天
          TabContent() {
            Column() {
              ChatPage({
                scroller: this.chatScroller,
                topContentPadding: 64 + this.winUtil.topSafeAreaVp,
                bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp)
              })
            }
            .width('100%')
            .height('100%')
            .opacity(this.currentTabIndex === (RootTab.CHAT as number) ? 1 : 0)
            .translate({ x: this.resolveTabPageOffsetX(RootTab.CHAT as number) })
            .animation({ duration: 240, curve: Curve.FastOutSlowIn })
          }
          .tabBar(this.renderTabItem(RootTab.CHAT as number, '聊天', 'message_circle'))

          // Tab 1: 动态（动态流 + LazyVWaterFlowLayout 成果归档）
          TabContent() {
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
            .animation({ duration: 240, curve: Curve.FastOutSlowIn })
          }
          .tabBar(this.renderTabItem(RootTab.FEED as number, '动态', 'book_open'))

          // Tab 2: 计划（长期目标 + 点子）
          TabContent() {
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
            .animation({ duration: 240, curve: Curve.FastOutSlowIn })
          }
          .tabBar(this.renderTabItem(RootTab.PROGRESS as number, '计划', 'circle_check'))
        }
        .vertical(false)
        .barPosition(BarPosition.End)
        .barOverlap(true)
        .scrollable(false)
        .cachedMaxCount(3, TabsCacheMode.CACHE_BOTH_SIDE)
        .animationDuration(260)
        .barFloatingStyle({
          barWidth: {
            smallWidth: 284,
            mediumWidth: 296,
            largeWidth: 232
          },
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
              smallWidth: 284,
              mediumWidth: 296,
              largeWidth: this.unfoldedLargeMiniBarWidth
            },
            miniBarStyle: (this.winUtil.isUnfolded || this.currentTabIndex === (RootTab.CHAT as number))
              ? HdsBarStyle.EXPAND
              : HdsBarStyle.COLLAPSE,
            onBarStyleChange: (
              miniBarStyle: HdsBarStyle,
              _tabBarStyle: HdsBarStyle,
              _miniBarWidth: number,
              _tabBarWidth: number,
              _mode: HdsTabsBarChangeMode
            ) => {
              const expanded: boolean = miniBarStyle === HdsBarStyle.EXPAND;
              const nextChatTabExpanded: boolean = expanded
                ? false
                : (this.isFoldedChatMode() ? true : this.chatTabExpandedByUser);
              const nextMiniBarUserExpanded: boolean = expanded ? this.miniBarUserExpanded : false;
              if (this.miniBarExpandedVisual === expanded &&
                this.chatTabExpandedByUser === nextChatTabExpanded &&
                this.miniBarUserExpanded === nextMiniBarUserExpanded) {
                return;
              }
              setTimeout(() => {
                this.miniBarExpandedVisual = expanded;
                this.dockState.miniBarExpandedVisual = expanded;
                this.chatTabExpandedByUser = nextChatTabExpanded;
                this.miniBarUserExpanded = nextMiniBarUserExpanded;
              }, 0);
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
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(true)
      .hideToolBar(true)
      .bindToScrollable([this.getActiveScroller()])
      .onNavBarStateChange((isVisible: boolean) => {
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
          stackBuilder: () => {
            this.renderTitleBarStack();
          },
          menu: this.buildTitleBarMenus(),
          divider: { showType: DividerShowType.OFF }
        },
        style: buildHdsTitleBarStyle(this.theme, this.materialLevel)
      })
      .navDestination(this.routeDestinationBuilder)
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)
      .bindSheet(this.threadSheetOpen, this.threadSheetBuilder(), {
        showClose: false,
        detents: [SheetSize.MEDIUM, SheetSize.LARGE],
        preferType: SheetType.CENTER,
        dragBar: true,
        backgroundColor: this.theme.canvas,
        onDisappear: () => {
          this.threadSheetOpen = false;
        }
      })

      // Floating slide-up cancel hint pill when long-pressing the HDS chat miniBar to record voice
      if (this.session.voiceRecording && this.isChatTabActive()) {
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
          }
          .width(this.winUtil.isUnfolded ? this.resolveUnfoldedChatMiniBarWidth() : '100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .padding(this.winUtil.isUnfolded ? { right: 14 } : {})
        .justifyContent(this.winUtil.isUnfolded ? FlexAlign.End : FlexAlign.Center)
        .hitTestBehavior(HitTestMode.None)
        .position({
          x: 0,
          y: Math.max(80, this.winUtil.windowHeightVp - (94 + Math.max(14, this.winUtil.bottomSafeAreaVp)))
        })
      }

      // Same-tree native HarmonyOS geometryTransition shared-element morph:
      // ArkUI C++ engine interpolates exact pill frame & 28vp->0vp borderRadius natively
      if (this.session.companionSheetOpen) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.theme.isDark ? '#66000000' : '#26000000')
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .transition(TransitionEffect.OPACITY)

        CompanionSheet({
          geometryId: COMPANION_GEOMETRY_ID,
          onClose: () => {
            this.closeCompanionWithMorph();
          }
        })
      }
    }
    .id('nuonuo_shell_root')
    .width('100%')
    .height('100%')
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.theme.canvasGradientColors()
    })
  }
}
