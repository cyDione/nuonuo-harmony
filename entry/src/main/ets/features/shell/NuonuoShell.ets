import { common } from '@kit.AbilityKit';
import { LengthMetrics, curves } from '@kit.ArkUI';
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
import { ActivityTimeline } from '../../core/api/ActivityTimeline';
import {
  AttachmentItem,
  CompanionSheetTab,
  ConversationItem,
  NavRouteParam,
  RootTab,
  SecondaryRoutes,
  TicketItem
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon, resolveLucideResource } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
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

const COMPANION_GEOMETRY_ID: string = 'nuonuo_companion_morph';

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
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private router: AppRouter = AppRouter.get();
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private currentTabIndex: number = RootTab.CHAT as number;
  @Local private threadSheetOpen: boolean = false;
  @Local private materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  @Local private miniBarExpandedVisual: boolean = true;
  @Local private miniBarUserExpanded: boolean = false;
  @Local private chatTabExpandedByUser: boolean = false;
  @Local private dockUploading: boolean = false;
  @Local private creatingSideChat: boolean = false;

  private readonly tabsController: HdsTabsController = new HdsTabsController();
  private readonly chatScroller: Scroller = new Scroller();
  private readonly feedScroller: Scroller = new Scroller();
  private readonly planScroller: Scroller = new Scroller();
  private snackBar: HdsSnackBar | null = null;
  private dockVoiceTouchStartY: number = 0;

  private static readonly DOCK_WAVE_FACTORS: Array<number> = [0.42, 0.78, 1.0, 0.65, 0.94, 0.52, 0.85, 0.48, 0.72];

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
    this.syncMiniBarExpansion();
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

  @Monitor('winUtil.isUnfolded')
  onFoldStateChanged(): void {
    if (this.winUtil.isUnfolded) {
      this.chatTabExpandedByUser = false;
    }
    this.syncMiniBarExpansion();
    if (!this.winUtil.isKeyboardOpen || this.isChatTabActive()) {
      try {
        this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
      } catch (err) {
        // ignore
      }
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
    // Fill the right split-screen chat pane symmetrically (14vp from 256vp rail divider, 14vp from right edge)
    const rightPaneAvailable: number = Math.round(this.winUtil.windowWidthVp - 256 - 28);
    return Math.max(328, rightPaneAvailable);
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
    try {
      const hostCtx = this.getUIContext().getHostContext();
      await AttachmentPickerHelper.pickAndUpload(hostCtx, this.getActiveConversationId());
    } finally {
      this.dockUploading = false;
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

  private formatDockVoiceTimer(): string {
    const totalSec: number = Math.max(0, Math.floor(this.session.voiceElapsedMs / 1000));
    const mm: string = Math.floor(totalSec / 60).toString().padStart(2, '0');
    const ss: string = (totalSec % 60).toString().padStart(2, '0');
    return `${mm}:${ss}`;
  }

  private computeDockWaveHeight(factor: number): number {
    const level: number = Math.min(1, Math.max(0.22, this.session.voiceLevel));
    return Math.round(5 + level * factor * 13);
  }

  private resolveDockPlaceholder(): string {
    if (this.session.voiceTranscribing) {
      return '正在转写语音…';
    }
    const running: TicketItem | null = this.companion.getPrimaryRunningTicket();
    if (running !== null) {
      const title: string = (running.title || running.name || '正在执行任务').trim();
      if (title.length > 0) {
        return `${title}…`;
      }
    }
    return `和${this.session.getAssistantName()}说说…`;
  }

  private syncMiniBarExpansion(): void {
    const forceExpand: boolean = this.session.miniBarMode !== MiniBarMode.IDLE || this.session.voiceRecording;
    const defaultChatExpand: boolean = this.isFoldedChatMode() && !this.chatTabExpandedByUser;
    const shouldExpand: boolean = forceExpand || defaultChatExpand || this.miniBarUserExpanded || this.winUtil.isUnfolded;
    try {
      this.tabsController.applyMiniBarStyle(shouldExpand ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE);
      this.miniBarExpandedVisual = shouldExpand;
    } catch (err) {
      // ignore if controller not yet attached
    }
  }

  private expandMiniBarFromOrb(): void {
    this.chatTabExpandedByUser = false;
    this.miniBarUserExpanded = true;
    this.miniBarExpandedVisual = true;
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

  @Builder
  private renderTitleBarStack() {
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

          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({ name: 'plus', iconSize: 16, tintColor: this.theme.textPrimary })
          }
          .width(32)
          .height(32)
          .borderRadius(16)
          .backgroundColor(this.theme.card)
          .border({ width: 0.85, color: this.theme.hairline })
          .enabled(!this.creatingSideChat)
          .accessibilityText('新建侧聊')
          .onClick(() => {
            this.createAndOpenSideChatFromBar();
          })
        }
        .width(256)
        .height(56)
        .padding({ left: 20, right: 16 })
        .backgroundColor(this.theme.canvas)
        .border({ width: { right: 0.65 }, color: this.theme.hairline })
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
    } else if (this.currentTabIndex === (RootTab.CHAT as number)) {
      // Folded Figma 02_Chat / 03_Chat_OLED: crisp porcelain ThreadCapsule [● 糯糯 · 主聊 ∨]
      Row() {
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
        .height(36)
        .padding({ left: 12, right: 10 })
        .backgroundColor(this.theme.topBarButtonBg)
        .borderRadius(18)
        .border({ width: 0.85, color: this.theme.hairline })
        .shadow(this.theme.cardShadow())
        .alignItems(VerticalAlign.Center)
        .accessibilityText('切换会话')
        .onClick(() => {
          this.threadSheetOpen = true;
        })
      }
      .width('100%')
      .height(56)
      .padding({ left: 18, right: 68 })
      .alignItems(VerticalAlign.Center)
    } else if (this.currentTabIndex === (RootTab.FEED as number)) {
      // Clean Serif page title only — zero redundant explainer subtitle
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
    } else {
      // Clean Serif page title only — zero redundant explainer subtitle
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
    }
  }

  private resolveIdleExpandedHeadline(): string {
    const stanceName: string = this.companion.mood !== null && this.companion.mood.stance.name.length > 0
      ? this.companion.mood.stance.name
      : '';
    if (stanceName.length > 0) {
      return stanceName;
    }
    return this.session.getAssistantName();
  }

  private resolveIdleExpandedSubline(): string {
    const latest: TicketItem | null = this.companion.getLatestCompletedTicket();
    if (latest !== null) {
      const title: string = (latest.title || latest.name || '').trim();
      if (title.length > 0) {
        return `${title} · ${ActivityTimeline.resolveStatusLabel(latest)}`;
      }
    }
    return '';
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
    Column({ space: 3 }) {
      LucideIcon({
        name: iconName,
        iconSize: 21,
        tintColor: this.currentTabIndex === index ? this.theme.dockActive : this.theme.textTertiary
      })
      Text(label)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(10.5)
        .fontWeight(this.currentTabIndex === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentTabIndex === index ? this.theme.dockActive : this.theme.textTertiary)
    }
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .height(52)
    .width('100%')
  }

  @Builder
  private mochiMiniBarBuilder() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.session.voiceRecording) {
        // Live API 26 noise-reduced voice recording state triggered by long-pressing input zone
        Row({ space: 8 }) {
          LucideIcon({
            name: 'mic',
            iconSize: 16,
            tintColor: this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand
          })

          Text(`正在收音 ${this.formatDockVoiceTimer()}`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textPrimary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)

          Blank()

          Row({ space: 2.5 }) {
            ForEach(NuonuoShell.DOCK_WAVE_FACTORS, (factor: number, idx: number) => {
              Column()
                .width(2.5)
                .height(this.computeDockWaveHeight(factor))
                .borderRadius(1.25)
                .backgroundColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand)
                .opacity(idx % 2 === 0 ? 0.95 : 0.55)
            }, (_f: number, idx: number) => `dock_wave_${idx}`)
          }
          .height(22)
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 14, right: 14 })
        .alignItems(VerticalAlign.Center)
      } else if (this.session.miniBarMode === MiniBarMode.TTS) {
        Row({ space: 10 }) {
          MochiMascot({
            status: this.session.mochiStatus,
            orbSize: 34,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })
          Text('糯糯正在朗读…')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .layoutWeight(1)
          Button('停止')
            .type(ButtonType.Capsule)
            .height(30)
            .fontSize(12)
            .fontColor(this.theme.brand)
            .backgroundColor(this.theme.brandSoft)
            .onClick(() => {
              StoreHub.get().stopTts().catch(() => {});
            })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 10 })
        .alignItems(VerticalAlign.Center)
      } else if (this.session.miniBarMode === MiniBarMode.APPROVAL) {
        Row({ space: 10 }) {
          MochiMascot({
            status: this.session.mochiStatus,
            orbSize: 34,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })
          Column({ space: 1 }) {
            Text(`${this.approvals.pendingCount} 项待确认`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.danger)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .maxLines(1)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.theme.danger })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      } else if (this.miniBarExpandedVisual && this.isChatTabActive()) {
        // Unified Option A native HDS glass chat+Mochi capsule (both folded and unfolded!)
        // [+] [Live TextInput (long-press when empty -> voice)] [Send ↑ OR Live Mochi -> Companion]
        Row({ space: 4 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({
              name: 'plus',
              iconSize: 19,
              tintColor: this.dockUploading || this.chat.pendingAttachments.length > 0
                ? this.theme.brand
                : this.theme.textSecondary
            })
            if (this.chat.pendingAttachments.length > 0) {
              Circle()
                .width(6.5)
                .height(6.5)
                .fill(this.theme.brand)
                .position({ x: 24, y: 7 })
            }
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .accessibilityText('添加附件')
          .onClick(() => {
            this.pickAttachmentFromDock();
          })

          // Live inline TextInput directly inside native HDS glass miniBar (zero composer swap!)
          Row({ space: 4 }) {
            if (this.companion.getPrimaryRunningTicket() !== null && this.chat.draftText.trim().length === 0) {
              Circle()
                .width(6)
                .height(6)
                .fill(this.theme.brand)
            }
            TextInput({
              text: this.chat.draftText,
              placeholder: this.resolveDockPlaceholder()
            })
              .layoutWeight(1)
              .height(40)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(14.5))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.session.voiceTranscribing ? this.theme.brand : this.theme.textTertiary)
              .caretColor(this.theme.brand)
              .backgroundColor(Color.Transparent)
              .padding({ left: 2, right: 4, top: 0, bottom: 0 })
              .enterKeyType(EnterKeyType.Send)
              .onChange((val: string) => {
                this.chat.draftText = val;
              })
              .onSubmit(() => {
                this.sendFromDock();
              })
              .parallelGesture(
                LongPressGesture({ repeat: false, duration: 340 })
                  .onAction(() => {
                    this.startDockVoiceRecording();
                  })
              )
          }
          .layoutWeight(1)
          .height('100%')
          .alignItems(VerticalAlign.Center)

          // Single clean right slot: coral Send ↑ when text/attachments ready, else live Mochi -> Companion
          if (this.canSendFromDock()) {
            Stack({ alignContent: Alignment.Center }) {
              LucideIcon({ name: 'arrow_up', iconSize: 17, tintColor: this.theme.onBrand })
            }
            .width(38)
            .height(38)
            .borderRadius(19)
            .backgroundColor(this.theme.brand)
            .accessibilityText('发送消息')
            .onClick(() => {
              this.sendFromDock();
            })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              Stack({ alignContent: Alignment.BottomEnd }) {
                MochiMascot({
                  status: this.session.mochiStatus,
                  orbSize: 28,
                  enableGlow: true,
                  reduceMotion: this.session.reduceMotion
                })
                if (this.session.authenticated) {
                  Circle()
                    .width(7)
                    .height(7)
                    .fill(this.session.online ? this.theme.onlineDot : this.theme.warning)
                    .stroke(this.theme.isDark ? '#1D1E22' : '#F4F6FA')
                    .strokeWidth(1.5)
                    .margin({ right: 0, bottom: 1 })
                }
              }
              .width(30)
              .height(28)
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .backgroundColor(this.theme.isDark ? '#12FFFFFF' : '#0A14151A')
            .accessibilityText('糯糯伴随页')
            .onClick(() => {
              this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
            })
            .gesture(
              PanGesture({ direction: PanDirection.Up, distance: 10 })
                .onActionEnd((event: GestureEvent) => {
                  if (event.offsetY <= -20 || event.velocityY <= -400) {
                    this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
                  }
                })
            )
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 8, right: 8 })
        .alignItems(VerticalAlign.Center)
      } else if (this.miniBarExpandedVisual && this.companion.getPrimaryRunningTicket() !== null) {
        // Expanded HDS miniBar (unfolded or non-chat tabs) showing live background task progress
        Row({ space: 10 }) {
          MochiMascot({
            status: this.session.mochiStatus,
            orbSize: 34,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })

          Column({ space: 2 }) {
            Row({ space: 5 }) {
              LucideIcon({
                name: ActivityTimeline.resolveTicketIcon(this.companion.getPrimaryRunningTicket() as TicketItem),
                iconSize: 13,
                tintColor: this.theme.brand
              })
              Text((this.companion.getPrimaryRunningTicket() as TicketItem).title ||
                (this.companion.getPrimaryRunningTicket() as TicketItem).name || '正在执行任务')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(ActivityTimeline.resolveRunningProgressLine(this.companion.getPrimaryRunningTicket() as TicketItem))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(11)
              .fontColor(this.theme.textSecondary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.theme.textTertiary })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .accessibilityText('正在执行后台任务，再点或上滑展开糯糯伴随页')
        .onClick(() => {
          this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      } else if (this.miniBarExpandedVisual) {
        // Expanded HDS miniBar (unfolded or non-chat tabs idle): mood + latest activity + chevron_up
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 32,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
            if (this.session.authenticated) {
              Circle()
                .width(7)
                .height(7)
                .fill(this.session.online ? this.theme.onlineDot : this.theme.warning)
                .stroke(this.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .margin({ right: 1, bottom: 2 })
            }
          }
          .width(36)
          .height(36)

          Column({ space: 2 }) {
            Text(this.resolveIdleExpandedHeadline())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.resolveIdleExpandedSubline().length > 0) {
              Text(this.resolveIdleExpandedSubline())
                .fontFamily(NuonuoFont.SANS)
                .fontSize(11)
                .fontColor(this.theme.textTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.theme.textTertiary })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .accessibilityText('再点或上滑展开糯糯伴随页')
        .onClick(() => {
          this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      } else {
        // Collapsed HDS miniBar orb (< 600vp): inherits native HDS glass circle seamlessly
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 34,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
            if (this.session.authenticated) {
              Circle()
                .width(7.5)
                .height(7.5)
                .fill(this.session.online ? this.theme.onlineDot : this.theme.warning)
                .stroke(this.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .margin({ right: 0, bottom: 2 })
            }
          }
          .width(36)
          .height(34)
        }
        .width('100%')
        .height('100%')
        .accessibilityText('糯糯伴随球，轻点展开，上滑进入糯糯伴随页')
        .onClick(() => {
          this.expandMiniBarFromOrb();
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 12 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -24 || event.velocityY <= -420) {
                this.openCompanionWithMorph(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      }
    }
    .id('nuonuo_mochi_pill')
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .onTouch((event: TouchEvent) => {
      this.handleDockVoiceTouch(event);
    })
    .geometryTransition(COMPANION_GEOMETRY_ID, { follow: true })
    .transition(TransitionEffect.OPACITY)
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
          controller: this.tabsController,
          index: this.currentTabIndex
        }) {
          // Tab 0: 聊天
          TabContent() {
            ChatPage({
              scroller: this.chatScroller,
              topContentPadding: 64 + this.winUtil.topSafeAreaVp,
              bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp)
            })
          }
          .tabBar(this.renderTabItem(RootTab.CHAT as number, '聊天', 'message_circle'))

          // Tab 1: 动态（动态流 + LazyVWaterFlowLayout 成果归档）
          TabContent() {
            FeedPage({
              scroller: this.feedScroller,
              topContentPadding: 64 + this.winUtil.topSafeAreaVp,
              bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp),
              onSwitchToChat: () => {
                this.currentTabIndex = RootTab.CHAT as number;
                this.session.activeTab = RootTab.CHAT;
                this.chatTabExpandedByUser = false;
                this.miniBarUserExpanded = false;
                this.tabsController.changeIndex(RootTab.CHAT as number);
                this.syncMiniBarExpansion();
              }
            })
          }
          .tabBar(this.renderTabItem(RootTab.FEED as number, '动态', 'book_open'))

          // Tab 2: 计划（长期目标 + 点子）
          TabContent() {
            ProgressPage({
              scroller: this.planScroller,
              topContentPadding: 64 + this.winUtil.topSafeAreaVp,
              bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp)
            })
          }
          .tabBar(this.renderTabItem(RootTab.PROGRESS as number, '计划', 'circle_check'))
        }
        .vertical(false)
        .barPosition(BarPosition.End)
        .barOverlap(true)
        .scrollable(false)
        .barFloatingStyle({
          barWidth: {
            smallWidth: 284,
            mediumWidth: 296,
            largeWidth: 232
          },
          barSideMargin: 14,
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
            miniBarBuilder: () => {
              this.mochiMiniBarBuilder();
            },
            miniBarWidth: {
              smallWidth: 284,
              mediumWidth: 296,
              largeWidth: this.isChatTabActive() ? this.resolveUnfoldedChatMiniBarWidth() : 288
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
              this.miniBarExpandedVisual = expanded;
              if (expanded) {
                this.chatTabExpandedByUser = false;
              } else {
                this.miniBarUserExpanded = false;
                if (this.isFoldedChatMode()) {
                  this.chatTabExpandedByUser = true;
                }
              }
            },
            enableMiniBarBackground: true,
            enableMiniBarClip: true,
            barLayoutMode: HdsBarLayoutMode.HORIZONTAL
          }
        })
        .onChange((index: number) => {
          this.currentTabIndex = index;
          this.session.activeTab = index as RootTab;
          this.chatTabExpandedByUser = false;
          this.miniBarUserExpanded = false;
          this.syncMiniBarExpansion();
        })
        .onTabBarClick((index: number) => {
          if (index === (RootTab.CHAT as number) &&
            this.currentTabIndex === (RootTab.CHAT as number) &&
            this.chatTabExpandedByUser) {
            this.chatTabExpandedByUser = false;
            this.syncMiniBarExpansion();
          }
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
