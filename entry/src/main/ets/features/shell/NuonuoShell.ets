import { common } from '@kit.AbilityKit';
import {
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
  CompanionSheetTab,
  ConversationItem,
  NavRouteParam,
  RootTab,
  SecondaryRoutes
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore } from '../../core/store/ChatStore';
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
import { FormatUtil } from '../../shared/utils/FormatUtil';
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

/**
 * Root HDS-First application shell for HarmonyOS API 26.
 * - Outer HdsNavigation (Stack) with native GRADIENT_BLUR titleBar, top-right Settings Lucide menu,
 *   and dynamic per-tab bindToScrollable([activeTabScroller]) per official faqs-arkui-1095.
 * - Floating 3-tab HdsTabs (聊天 · 动态 · 计划) with native miniBar hosting 56x56 Mochi mascot:
 *   - Single tap -> native bindSheet 3-tab CompanionSheet (活动 / 浏览器 / 它是谁).
 *   - Long press -> API 26 noise-reduced VoiceRecorder + applyMiniBarStyle(EXPAND) live waveform ->
 *     release POST /v1/transcribe instant send to Main Chat (or active Side Chat) + HdsSnackBar toast.
 *   - Keyboard open or secondary route push -> native applyHideAnimation / applyShowAnimation.
 */
@ComponentV2
export struct NuonuoShell {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private router: AppRouter = AppRouter.get();
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private currentTabIndex: number = RootTab.CHAT as number;
  @Local private threadSheetOpen: boolean = false;
  @Local private materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  @Local private miniBarExpandedVisual: boolean = WindowUtil.get().isUnfolded;

  private readonly tabsController: HdsTabsController = new HdsTabsController();
  private readonly chatScroller: Scroller = new Scroller();
  private readonly feedScroller: Scroller = new Scroller();
  private readonly planScroller: Scroller = new Scroller();
  private snackBar: HdsSnackBar | null = null;
  private orbTouchStartY: number = 0;
  private orbLongPressActive: boolean = false;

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

  @Monitor('session.pendingPairUri')
  onIncomingPairUri(): void {
    if (this.session.pendingPairUri.trim().length > 0 && this.router.currentRoute !== SecondaryRoutes.CONNECT) {
      this.session.closeCompanion();
      this.threadSheetOpen = false;
      this.router.openConnectServer('扫码配对');
    }
  }

  @Monitor('winUtil.isKeyboardOpen', 'router.stackDepth')
  onDockVisibilityChanged(): void {
    const shouldHide: boolean = this.winUtil.isKeyboardOpen || this.router.stackDepth > 0;
    try {
      if (shouldHide) {
        this.tabsController.applyHideAnimation(HdsAnimationMode.CLICK_ANIMATION);
      } else {
        this.tabsController.applyShowAnimation(HdsAnimationMode.CLICK_ANIMATION);
      }
    } catch (err) {
      // ignore if controller not yet attached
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

  private syncMiniBarExpansion(): void {
    const expand: boolean = this.session.miniBarMode !== MiniBarMode.IDLE;
    try {
      this.tabsController.applyMiniBarStyle(expand ? HdsBarStyle.EXPAND : HdsBarStyle.COLLAPSE);
    } catch (err) {
      // ignore if controller not yet attached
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

  private getHeaderTitle(): string {
    if (this.currentTabIndex === (RootTab.FEED as number)) {
      return '动态';
    }
    if (this.currentTabIndex === (RootTab.PROGRESS as number)) {
      return '计划';
    }
    return this.session.getAssistantName();
  }

  private getHeaderSubtitle(): string | undefined {
    if (this.currentTabIndex !== (RootTab.CHAT as number)) {
      return undefined;
    }
    if (!this.session.authenticated) {
      return '本地视觉预览';
    }
    return this.session.online ? '在线陪伴' : '正在重连…';
  }

  private buildTitleBarMenus(): HdsNavigationMenuContentOptions {
    const items: Array<HdsNavigationMenuItemOptions> = [];
    if (this.currentTabIndex === (RootTab.CHAT as number) && !this.winUtil.isUnfolded) {
      items.push({
        content: {
          label: '会话',
          icon: resolveLucideResource('message_circle'),
          action: () => {
            this.threadSheetOpen = true;
          }
        }
      });
    }
    items.push({
      content: {
        label: '设置',
        icon: resolveLucideResource('settings'),
        action: () => {
          this.router.openSettings();
        }
      }
    });
    return { value: items };
  }

  private resolveVoiceTargetConversationId(): string {
    if (this.router.currentRoute === SecondaryRoutes.SIDE_CHAT && this.chat.sideConversationId.length > 0) {
      return this.chat.sideConversationId;
    }
    return this.chat.activeConversationId.length > 0
      ? this.chat.activeConversationId
      : this.session.getMainConversationId();
  }

  private startOrbVoice(): void {
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.orbLongPressActive = true;
    StoreHub.get().startVoiceRecording(abilityCtx).catch(() => {
      this.orbLongPressActive = false;
    });
  }

  private handleOrbTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.orbTouchStartY = event.touches.length > 0 ? event.touches[0].windowY : 0;
      return;
    }
    if (event.type === TouchType.Move && this.orbLongPressActive && this.session.voiceRecording) {
      const curY: number = event.touches.length > 0 ? event.touches[0].windowY : this.orbTouchStartY;
      StoreHub.get().setVoiceCancelArmed(this.orbTouchStartY - curY > 56);
      return;
    }
    if (event.type === TouchType.Up && this.orbLongPressActive) {
      this.orbLongPressActive = false;
      const targetId: string = this.resolveVoiceTargetConversationId();
      StoreHub.get().finishVoiceRecordingAndSend(targetId).catch(() => {});
      return;
    }
    if (event.type === TouchType.Cancel && this.orbLongPressActive) {
      this.orbLongPressActive = false;
      StoreHub.get().cancelVoiceRecording().catch(() => {});
    }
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
  private renderVoiceWaveBar(weight: number) {
    Column()
      .width(3)
      .height(Math.max(6, Math.round(6 + this.session.voiceLevel * 18 * weight)))
      .borderRadius(2)
      .backgroundColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand)
      .animation({ duration: 90, curve: Curve.EaseOut })
  }

  @Builder
  private mochiMiniBarBuilder() {
    if (this.session.miniBarMode === MiniBarMode.RECORDING) {
      Row({ space: 10 }) {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: 34,
          enableGlow: true,
          reduceMotion: this.session.reduceMotion
        })

        Row({ space: 3 }) {
          this.renderVoiceWaveBar(0.6);
          this.renderVoiceWaveBar(1.0);
          this.renderVoiceWaveBar(0.75);
          this.renderVoiceWaveBar(0.95);
          this.renderVoiceWaveBar(0.55);
        }
        .alignItems(VerticalAlign.Center)
        .height(24)

        Column({ space: 1 }) {
          Text(this.session.voiceCancelArmed ? '松手取消' : '正在聆听')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textPrimary)
          Text(FormatUtil.formatElapsedMmSs(Date.now() - this.session.voiceElapsedMs))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(11)
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('取消')
          .type(ButtonType.Capsule)
          .height(30)
          .fontSize(12)
          .fontColor(this.theme.danger)
          .backgroundColor(this.theme.dangerSoft)
          .onClick(() => {
            this.orbLongPressActive = false;
            StoreHub.get().cancelVoiceRecording().catch(() => {});
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 10, right: 10 })
      .alignItems(VerticalAlign.Center)
    } else if (this.session.miniBarMode === MiniBarMode.TRANSCRIBING) {
      Row({ space: 10 }) {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: 34,
          enableGlow: true,
          reduceMotion: this.session.reduceMotion
        })
        Text('正在转写并直发…')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .layoutWeight(1)
      }
      .width('100%')
      .height(56)
      .padding({ left: 12, right: 12 })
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
      .height(56)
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
        Text(`${this.approvals.pendingCount} 项高危待你点头`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.danger)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
          .layoutWeight(1)
        LucideIcon({ name: 'chevron_right', iconSize: 16, tintColor: this.theme.danger })
      }
      .width('100%')
      .height(56)
      .padding({ left: 10, right: 12 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.session.openCompanion(CompanionSheetTab.ACTIVITY);
      })
    } else if (this.miniBarExpandedVisual) {
      Row({ space: 10 }) {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: 38,
          enableGlow: true,
          reduceMotion: this.session.reduceMotion
        })

        Column({ space: 2 }) {
          Row({ space: 5 }) {
            Text(this.session.getAssistantName())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
            Circle()
              .width(6)
              .height(6)
              .fill(this.session.online ? this.theme.success : this.theme.brand)
          }
          .alignItems(VerticalAlign.Center)

          Text('轻点伴随 · 长按说话')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(11)
            .fontColor(this.theme.textTertiary)
            .maxLines(1)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        LucideIcon({ name: 'mic', iconSize: 16, tintColor: this.theme.textSecondary })
      }
      .width('100%')
      .height(56)
      .padding({ left: 10, right: 14 })
      .alignItems(VerticalAlign.Center)
      .accessibilityText('糯糯伴随胶囊，轻点打开伴随面板，长按开始降噪语音输入')
      .onClick(() => {
        if (!this.orbLongPressActive) {
          this.session.openCompanion(CompanionSheetTab.ACTIVITY);
        }
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 280 })
          .onAction(() => {
            this.startOrbVoice();
          })
      )
      .onTouch((event: TouchEvent) => {
        this.handleOrbTouch(event);
      })
    } else {
      Stack({ alignContent: Alignment.Center }) {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: 40,
          enableGlow: true,
          reduceMotion: this.session.reduceMotion
        })
      }
      .width(56)
      .height(56)
      .accessibilityText('糯糯伴随球，轻点打开伴随面板，长按开始降噪语音输入')
      .onClick(() => {
        if (!this.orbLongPressActive) {
          this.session.openCompanion(CompanionSheetTab.ACTIVITY);
        }
      })
      .gesture(
        LongPressGesture({ repeat: false, duration: 280 })
          .onAction(() => {
            this.startOrbVoice();
          })
      )
      .onTouch((event: TouchEvent) => {
        this.handleOrbTouch(event);
      })
    }
  }

  @Builder
  private companionSheetBuilder() {
    CompanionSheet({
      onClose: () => {
        this.session.closeCompanion();
      }
    })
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
              this.tabsController.changeIndex(RootTab.CHAT as number);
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
        barBottomMargin: Math.max(14, this.winUtil.bottomSafeAreaVp),
        gradientMask: {
          maskColor: this.theme.isDark ? '#CC000000' : '#CCF6F7FA',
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
            smallWidth: 264,
            mediumWidth: 224,
            largeWidth: 236
          },
          miniBarStyle: HdsBarStyle.COLLAPSE,
          onBarStyleChange: (
            miniBarStyle: HdsBarStyle,
            _tabBarStyle: HdsBarStyle,
            _miniBarWidth: number,
            _tabBarWidth: number,
            _mode: HdsTabsBarChangeMode
          ) => {
            this.miniBarExpandedVisual = miniBarStyle === HdsBarStyle.EXPAND;
          },
          enableMiniBarBackground: true,
          enableMiniBarClip: false,
          barLayoutMode: HdsBarLayoutMode.HORIZONTAL
        }
      })
      .onChange((index: number) => {
        this.currentTabIndex = index;
        this.session.activeTab = index as RootTab;
      })
      .width('100%')
      .height('100%')
      .bindSheet(this.session.companionSheetOpen, this.companionSheetBuilder(), {
        title: { title: `${this.session.getAssistantName()}伴随` },
        detents: [SheetSize.MEDIUM, SheetSize.LARGE],
        preferType: SheetType.CENTER,
        dragBar: true,
        backgroundColor: this.theme.canvas,
        onDisappear: () => {
          this.session.closeCompanion();
        }
      })
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .hideToolBar(true)
    .bindToScrollable([this.getActiveScroller()])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.getHeaderTitle(),
          subTitle: this.getHeaderSubtitle()
        },
        menu: this.buildTitleBarMenus()
      },
      style: buildHdsTitleBarStyle(this.theme, this.materialLevel)
    })
    .navDestination(this.routeDestinationBuilder)
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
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
  }
}
