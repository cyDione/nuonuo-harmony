import { common } from '@kit.AbilityKit';
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import {
  HdsAnimationMode,
  HdsBarLayoutMode,
  HdsBarStyle,
  HdsNavDestination,
  HdsNavigation,
  HdsNavigationMenuContentOptions,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleMode,
  HdsSnackBar,
  HdsTabs,
  HdsTabsController,
  ScrollEffectType,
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
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon, resolveLucideResource } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { ChatPage } from '../chat/ChatPage';
import { SideChatPage } from '../chat/SideChatPage';
import { ThreadQuickList } from '../chat/ThreadQuickSheet';
import { CompanionSheet } from '../companion/CompanionSheet';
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
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private router: AppRouter = AppRouter.get();
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private currentTabIndex: number = RootTab.CHAT as number;
  @Local private threadSheetOpen: boolean = false;
  @Local private materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;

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
          titleColor: ColorMetrics.resourceColor(this.theme.textPrimary)
        },
        {
          operationType: SnackBarOperationType.CLOSE_BUTTON_ONLY,
          onCloseButtonClick: () => {
            this.snackBar?.dismiss();
          }
        },
        {
          duration: 3000,
          backgroundColor: ColorMetrics.resourceColor(this.theme.card),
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
      // Native expanded miniBar: live noise-reduced voice waveform + accessible cancel button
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
    } else {
      // Default collapsed 56x56 Mochi orb: single tap -> CompanionSheet, long press -> noise-reduced voice send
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
  private renderTabPlaceholder(scroller: Scroller, iconName: string, title: string, desc: string) {
    Scroll(scroller) {
      Column({ space: NuonuoSpace.MD }) {
        Stack({ alignContent: Alignment.Center }) {
          LucideIcon({ name: iconName, iconSize: 28, tintColor: this.theme.brand })
        }
        .width(56)
        .height(56)
        .borderRadius(28)
        .backgroundColor(this.theme.brandSoft)

        Text(title)
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)

        Text(desc)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 300 })
          .lineHeight(this.theme.fs(22))
      }
      .width('100%')
      .padding({ top: 140, bottom: 120, left: NuonuoSpace.XL, right: NuonuoSpace.XL })
      .alignItems(HorizontalAlign.Center)
    }
    .scrollBar(BarState.Off)
    .width('100%')
    .height('100%')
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
  private renderTask4PlaceholderDestination(title: string, desc: string) {
    HdsNavDestination() {
      Column({ space: NuonuoSpace.MD }) {
        LucideIcon({ name: 'sliders', iconSize: 26, tintColor: this.theme.brand })
        Text(title)
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
        Text(desc)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 300 })

        if (!this.session.authenticated) {
          Button('连接服务端')
            .type(ButtonType.Capsule)
            .height(46)
            .padding({ left: 24, right: 24 })
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.theme.brand)
            .onClick(() => {
              this.router.openConnectServer();
            })
        }
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding(NuonuoSpace.XL)
      .backgroundColor(this.theme.canvas)
    }
    .titleBar({
      content: { title: { mainTitle: title } },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: this.materialLevel
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      this.router.syncState();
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
    } else if (name === SecondaryRoutes.SETTINGS) {
      this.renderTask4PlaceholderDestination('设置', '两层分级设置（手机高频 + 服务端高级配置）将在子任务 4 完整接入。');
    } else if (name === SecondaryRoutes.MOOD_DETAIL) {
      this.renderTask4PlaceholderDestination('个性与心境', '糯糯人设、心境调节与日记详情将在子任务 4 完整接入。');
    } else if (name === SecondaryRoutes.MEMORIES) {
      this.renderTask4PlaceholderDestination('长期记忆编年史', '4 大分类编年史与记忆搜索管理将在子任务 4 完整接入。');
    } else {
      this.renderTask4PlaceholderDestination((param as NavRouteParam)?.title ?? '详情', '该模块将在子任务 4 接入完整视图。');
    }
  }

  build() {
    HdsNavigation(this.router.pathStack) {
      HdsTabs({
        controller: this.tabsController,
        index: this.currentTabIndex
      }) {
        // Tab 0: 聊天 (Primary Main Chat)
        TabContent() {
          ChatPage({
            scroller: this.chatScroller,
            topContentPadding: 64 + this.winUtil.topSafeAreaVp,
            bottomDockClearance: 86 + Math.max(12, this.winUtil.bottomSafeAreaVp)
          })
        }
        .tabBar(this.renderTabItem(RootTab.CHAT as number, '聊天', 'message_circle'))

        // Tab 1: 动态 (Feed + Artifacts Archive — completed in Child Task 4)
        TabContent() {
          this.renderTabPlaceholder(
            this.feedScroller,
            'book_open',
            '动态与成果归档',
            this.companion.feedItems.length > 0
              ? `已同步 ${this.companion.feedItems.length} 条动态，完整动态流与瀑布流成果归档将在子任务 4 接入。`
              : '每日简报、主动提醒与瀑布流成果归档将在子任务 4 接入。'
          );
        }
        .tabBar(this.renderTabItem(RootTab.FEED as number, '动态', 'book_open'))

        // Tab 2: 计划 (Goals + Ideas — completed in Child Task 4)
        TabContent() {
          this.renderTabPlaceholder(
            this.planScroller,
            'circle_check',
            '目标与点子',
            '长期目标进度与每日灵感点子将在子任务 4 接入；个性与心境已归位至右下角糯糯球「它是谁」。'
          );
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
            smallWidth: 268,
            mediumWidth: 288,
            largeWidth: 288
          },
          miniBarStyle: HdsBarStyle.COLLAPSE,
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
      content: {
        title: {
          mainTitle: this.getHeaderTitle(),
          subTitle: this.getHeaderSubtitle()
        },
        menu: this.buildTitleBarMenus()
      },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(24)
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: this.materialLevel
        }
      }
    })
    .navDestination(this.routeDestinationBuilder)
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
    .bindSheet(this.threadSheetOpen, this.threadSheetBuilder(), {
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
