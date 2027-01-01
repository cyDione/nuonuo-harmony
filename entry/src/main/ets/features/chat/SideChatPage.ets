import { ColorMetrics, LazyColumnLayout, LazyColumnLayoutAttribute, LengthMetrics } from '@kit.ArkUI';
import {
  ActionBarButton,
  ActionBarStyle,
  BlurStrategy,
  HdsActionBar,
  HdsNavDestination,
  HdsNavigationMenuContentOptions,
  HdsNavigationMenuItemOptions
} from '@kit.UIDesignKit';
import { ApprovalItem, CompanionSheetTab, CredentialRequestView, TicketItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore, ObservableMessage } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { CredentialStore } from '../../core/store/CredentialStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { BrowserHandoffCard } from '../../shared/components/BrowserHandoffCard';
import { CredentialRequestCard } from '../../shared/components/CredentialRequestCard';
import { resolveLucideResource } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { TypingPulseBubble } from '../../shared/components/TypingPulseBubble';
import { ChatStreamLayoutMetrics, computeStreamRowWidth } from '../../shared/layout/MarkdownBubbleLayout';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  buildHdsTitleBarStyle,
  resolveHdsActionBarBgColor,
  resolveHdsActionBarBlurStyle
} from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { ChatBubbleRow } from './ChatBubbleRow';
import { ChatComposerBar } from './ChatComposerBar';

/**
 * Secondary pushed HdsNavDestination for side chats & external channel threads.
 * Automatically hides root HdsTabs dock while active.
 */
@ComponentV2
export struct SideChatPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param conversationId: string;
  @Param title: string = '侧聊';

  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private credentials: CredentialStore = StoreHub.get().credentials;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private showScrollToBottom: boolean = false;
  @Local private streamOpacity: number = 0;

  private readonly sideScroller: Scroller = new Scroller();
  private userScrolledUp: boolean = false;
  private scrollingToBottomAuto: boolean = false;
  private pendingInstantBottom: boolean = true;
  private viewportHeight: number = 0;
  private contentHeight: number = 0;
  private measuredStreamLayoutWidthVp: number = 0;
  private readonly streamLayout: ChatStreamLayoutMetrics = new ChatStreamLayoutMetrics();
  private revealTimerId: number = -1;
  private safetyTimerId: number = -1;
  private autoScrollResetTimerId: number = -1;
  private liveBubbleCutoffTs: number = Date.now();
  private readonly scrollToBottomBtn: ActionBarButton = new ActionBarButton({
    baseIcon: resolveLucideResource('arrow_down'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    shadowStyle: ShadowStyle.OUTER_DEFAULT_SM,
    accessibilityText: '回到底部',
    onClick: () => {
      NuonuoMotion.haptic('soft', this.session.reduceMotion);
      this.userScrolledUp = false;
      this.showScrollToBottom = false;
      this.scrollToBottomSmooth(0);
    }
  });
  private readonly scrollToBottomBarStyle: ActionBarStyle = new ActionBarStyle({
    height: LengthMetrics.vp(40),
    margin: LengthMetrics.vp(0),
    backgroundBlurStyle: resolveHdsActionBarBlurStyle(this.session.hdsMaterialTier),
    backgroundColor: resolveHdsActionBarBgColor(this.theme, this.session.hdsMaterialTier)
  });

  private syncScrollActionBarAppearance(): void {
    const tier: string = this.session.hdsMaterialTier;
    const bgColor: ColorMetrics = resolveHdsActionBarBgColor(this.theme, tier);
    this.scrollToBottomBtn.iconFillColor = safeColorMetrics(this.theme.textPrimary);
    this.scrollToBottomBtn.backgroundColor = bgColor;
    this.scrollToBottomBarStyle.backgroundBlurStyle = resolveHdsActionBarBlurStyle(tier);
    this.scrollToBottomBarStyle.backgroundColor = bgColor;
  }

  @Monitor('session.hdsMaterialTier', 'theme')
  onScrollActionBarThemeChanged(): void {
    this.syncScrollActionBarAppearance();
  }

  private syncStreamRowWidth(): void {
    const layoutWidth: number = this.measuredStreamLayoutWidthVp > 0
      ? Math.min(this.measuredStreamLayoutWidthVp, 720)
      : Math.min(this.winUtil.windowWidthVp, 720);
    this.streamLayout.updateRowWidth(computeStreamRowWidth(layoutWidth, NuonuoSpace.BASE));
  }

  @Monitor('winUtil.windowWidthVp')
  onStreamWindowWidthChanged(): void {
    this.measuredStreamLayoutWidthVp = 0;
    this.syncStreamRowWidth();
  }

  aboutToAppear(): void {
    this.pendingInstantBottom = true;
    this.liveBubbleCutoffTs = Date.now();
    this.streamOpacity = 0;
    this.syncScrollActionBarAppearance();
    this.syncStreamRowWidth();
    if (this.conversationId.length > 0) {
      this.chat.loadConversation(this.conversationId, true).catch(() => {});
    }
    this.safetyTimerId = setTimeout(() => {
      this.safetyTimerId = -1;
      if (this.chat.loadingMessages && this.chat.sideMessages.length === 0) {
        this.streamOpacity = 1;
        return;
      }
      if (this.pendingInstantBottom) {
        this.jumpToBottomInstant();
        this.revealStream();
      }
    }, 340);
  }

  aboutToDisappear(): void {
    if (this.revealTimerId >= 0) {
      clearTimeout(this.revealTimerId);
      this.revealTimerId = -1;
    }
    if (this.safetyTimerId >= 0) {
      clearTimeout(this.safetyTimerId);
      this.safetyTimerId = -1;
    }
    this.clearAutoScrollGuard();
  }

  private clearAutoScrollGuard(): void {
    this.scrollingToBottomAuto = false;
    if (this.autoScrollResetTimerId >= 0) {
      clearTimeout(this.autoScrollResetTimerId);
      this.autoScrollResetTimerId = -1;
    }
  }

  private shouldMergeHeader(index: number): boolean {
    if (index <= 0 || index >= this.chat.sideMessages.length) {
      return false;
    }
    const prev: ObservableMessage = this.chat.sideMessages[index - 1];
    const cur: ObservableMessage = this.chat.sideMessages[index];
    return prev.role === cur.role && Math.abs(cur.createdAt - prev.createdAt) < 180000;
  }

  private isSideTypingHere(): boolean {
    return this.chat.isAssistantTyping && !this.chat.isAssistantStreaming &&
      this.chat.typingConversationId === this.conversationId;
  }

  private resolveContentHeightVp(): number {
    try {
      const sz = this.sideScroller.contentSize();
      if (sz && sz.height > 0) {
        return sz.height;
      }
    } catch (err) {
      // ignore
    }
    return this.contentHeight;
  }

  private jumpToBottomInstant(): void {
    try {
      this.sideScroller.scrollTo({ xOffset: 0, yOffset: 999999, animation: false });
    } catch (err) {
      // ignore
    }
  }

  private revealStream(): void {
    this.pendingInstantBottom = false;
    this.liveBubbleCutoffTs = Date.now();
    this.userScrolledUp = false;
    this.showScrollToBottom = false;
    if (this.streamOpacity >= 1) {
      return;
    }
    try {
      this.getUIContext().animateTo(
        { duration: this.session.reduceMotion ? 60 : 120, curve: Curve.EaseOut },
        () => {
          this.streamOpacity = 1;
        }
      );
    } catch (err) {
      this.streamOpacity = 1;
    }
  }

  private scheduleInstantBottomAndReveal(delayMs: number): void {
    if (this.revealTimerId >= 0) {
      clearTimeout(this.revealTimerId);
    }
    this.revealTimerId = setTimeout(() => {
      this.revealTimerId = -1;
      if (!this.pendingInstantBottom) {
        return;
      }
      this.jumpToBottomInstant();
      setTimeout(() => {
        this.jumpToBottomInstant();
        this.revealStream();
      }, 24);
    }, delayMs);
  }

  private scrollToBottomSmooth(delayMs: number = 40): void {
    this.clearAutoScrollGuard();
    this.scrollingToBottomAuto = true;
    const runScroll = (): void => {
      const contentH: number = this.resolveContentHeightVp();
      const maxY: number = contentH > 0
        ? Math.max(0, contentH - this.viewportHeight)
        : 999999;
      try {
        if (this.session.reduceMotion) {
          this.sideScroller.scrollTo({ xOffset: 0, yOffset: maxY, animation: false });
        } else {
          this.sideScroller.scrollTo({
            xOffset: 0,
            yOffset: maxY,
            animation: { duration: 260, curve: Curve.FastOutSlowIn }
          });
        }
      } catch (err) {
        // ignore
      }
      this.autoScrollResetTimerId = setTimeout(() => {
        this.autoScrollResetTimerId = -1;
        this.scrollingToBottomAuto = false;
      }, this.session.reduceMotion ? 60 : 340);
    };
    if (delayMs <= 0) {
      runScroll();
    } else {
      setTimeout(runScroll, delayMs);
    }
  }

  private updateScrollBottomState(scrollState?: ScrollState): void {
    if (this.pendingInstantBottom) {
      return;
    }
    if (scrollState === ScrollState.Scroll && this.scrollingToBottomAuto) {
      this.clearAutoScrollGuard();
    }
    if (this.scrollingToBottomAuto) {
      return;
    }
    let offsetY: number = 0;
    let atEnd: boolean = false;
    try {
      offsetY = this.sideScroller.currentOffset().yOffset;
      atEnd = this.sideScroller.isAtEnd();
    } catch (err) {
      return;
    }
    const contentH: number = this.resolveContentHeightVp();
    const maxScroll: number = Math.max(0, contentH - this.viewportHeight);
    const distFromBottom: number = Math.max(0, maxScroll - offsetY);
    if (atEnd || maxScroll <= 80 || distFromBottom <= 44) {
      this.userScrolledUp = false;
      if (this.showScrollToBottom) {
        this.showScrollToBottom = false;
      }
    } else if (distFromBottom > 120) {
      this.userScrolledUp = true;
      if (!this.showScrollToBottom) {
        this.showScrollToBottom = true;
      }
    }
  }

  @Monitor('chat.loadingMessages')
  onLoadingMessagesChanged(): void {
    if (!this.chat.loadingMessages && this.pendingInstantBottom) {
      this.scheduleInstantBottomAndReveal(20);
    }
  }

  @Monitor('winUtil.isKeyboardOpen')
  onKeyboardToggle(): void {
    if (this.winUtil.isKeyboardOpen && !this.userScrolledUp) {
      this.scrollToBottomSmooth();
    }
  }

  @Monitor('chat.sideMessages.length')
  onSideMessagesChange(): void {
    if (this.pendingInstantBottom) {
      if (this.chat.sideMessages.length > 0) {
        this.scheduleInstantBottomAndReveal(20);
      }
      return;
    }
    if (this.chat.sideMessages.length > 0 && !this.userScrolledUp) {
      this.scrollToBottomSmooth();
    }
  }

  private visiblePendingCredentialRequests(): Array<CredentialRequestView> {
    if (!this.session.hasCredentialsV1()) {
      return [];
    }
    const hidden: Set<string> = new Set<string>();
    for (let i: number = 0; i < this.chat.sideMessages.length; i++) {
      const cr: CredentialRequestView | null = this.chat.sideMessages[i].credentialRequest;
      if (cr !== null) {
        hidden.add(cr.id);
      }
    }
    return this.credentials.getPendingForConversation(
      this.conversationId,
      this.session.getMainConversationId(),
      hidden
    );
  }

  private handleApprovalDecision(item: ApprovalItem, approve: boolean, scope?: string): void {
    this.approvals.submitDecision(item.id, approve, scope, this.session.isAdmin()).then(() => {
      this.session.showSnack(approve ? '已确认执行' : '已拒绝该操作', approve ? 'success' : 'neutral');
    }).catch((err: Object) => {
      const msg: string = err instanceof Error ? err.message : '提交审批失败';
      this.session.showSnack(msg, 'danger');
    });
  }

  private shouldAnimateLiveMessage(msg: ObservableMessage): boolean {
    if (this.pendingInstantBottom) {
      return false;
    }
    return msg.id.startsWith('local_') ||
      msg.id.startsWith('stream_') ||
      msg.streaming ||
      msg.createdAt > this.liveBubbleCutoffTs;
  }

  private buildSideTitleBarMenus(): HdsNavigationMenuContentOptions {
    const items: Array<HdsNavigationMenuItemOptions> = [
      {
        content: {
          label: '伴随面板',
          icon: resolveLucideResource('sparkles'),
          action: () => {
            try {
              this.getUIContext().getFocusController().clearFocus();
            } catch (err) {
              // ignore
            }
            this.session.openCompanion(CompanionSheetTab.ACTIVITY);
          }
        }
      }
    ];
    return { value: items };
  }

  build() {
    HdsNavDestination() {
      Column() {
        Stack({ alignContent: Alignment.Bottom }) {
          Scroll(this.sideScroller) {
            LazyColumnLayout() {
            if (this.approvals.approvals.length > 0) {
              ForEach(this.approvals.approvals, (item: ApprovalItem) => {
                Column() {
                  PaymentTicketCard({
                    approval: item,
                    isAdmin: this.session.isAdmin(),
                    submitting: this.approvals.submittingId === item.id,
                    reduceMotion: this.session.reduceMotion,
                    onDecision: (approve: boolean, scope?: string) => {
                      this.handleApprovalDecision(item, approve, scope);
                    }
                  })
                }
                .width('100%')
                .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
              }, (item: ApprovalItem) => item.id)
            }

            // Pending secure credential input cards from `/v1/state` (hardcoded card, never SurfaceCard)
            if (this.visiblePendingCredentialRequests().length > 0) {
              ForEach(this.visiblePendingCredentialRequests(), (request: CredentialRequestView) => {
                Column() {
                  CredentialRequestCard({
                    request: request,
                    reduceMotion: this.session.reduceMotion
                  })
                }
                .width('100%')
                .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
              }, (request: CredentialRequestView) => `side_cred_${request.id}`)
            }

            if (this.companion.getHandoffTickets(this.conversationId, this.session.getMainConversationId()).length > 0) {
              ForEach(
                this.companion.getHandoffTickets(this.conversationId, this.session.getMainConversationId()),
                (handoffTicket: TicketItem) => {
                  Column() {
                    BrowserHandoffCard({
                      ticket: handoffTicket,
                      onOpenBrowser: (t: TicketItem) => {
                        const q: string = t.attention !== undefined && t.attention !== null ? t.attention.question : '';
                        AppRouter.get().openBrowserTakeover('', q, '', false, '', t.id);
                      }
                    })
                  }
                  .width('100%')
                  .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
                },
                (handoffTicket: TicketItem) => `side_handoff_${handoffTicket.id}`
              )
            }

            if (this.chat.sideMessages.length === 0 && !this.chat.loadingMessages) {
              Column({ space: 8 }) {
                MochiMascot({
                  status: this.session.mochiStatus,
                  orbSize: 56,
                  enableGlow: false,
                  reduceMotion: this.session.reduceMotion
                })
                Text('新侧聊')
                  .fontFamily(NuonuoFont.SERIF)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                  .fontColor(this.theme.textPrimary)
              }
              .width('100%')
              .padding({ top: 72, bottom: 32 })
              .alignItems(HorizontalAlign.Center)
            } else {
              ForEach(this.chat.sideMessages, (msg: ObservableMessage, index: number) => {
                ChatBubbleRow({
                  message: msg,
                  mergeHeader: this.shouldMergeHeader(index),
                  animateEntrance: this.shouldAnimateLiveMessage(msg),
                  streamLayout: this.streamLayout,
                  onRetryFailed: (localId: string) => {
                    this.chat.retryFailedMessage(this.conversationId, localId).catch(() => {});
                  },
                  onRegenerate: (msgId: string) => {
                    this.chat.regenerateMessage(this.conversationId, msgId).catch(() => {});
                  },
                  onRecall: (msgId: string) => {
                    this.chat.recallMessage(this.conversationId, msgId).catch(() => {});
                  }
                })
              }, (msg: ObservableMessage) => msg.id)
            }

            if (this.isSideTypingHere()) {
              Column() {
                TypingPulseBubble({ reduceMotion: this.session.reduceMotion })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ top: 6, bottom: 2 })
              .transition(NuonuoMotion.typingSlotTransition(this.session.reduceMotion))
            }
          }
            .space(LengthMetrics.vp(8))
            .width('100%')
            .constraintSize({ maxWidth: 720 })
            .padding({
              left: NuonuoSpace.BASE,
              right: NuonuoSpace.BASE,
              top: 64 + this.winUtil.topSafeAreaVp,
              bottom: 16
            })
            .onAreaChange((_oldVal: Area, newVal: Area) => {
              const nextW: number = Number(newVal.width);
              if (Number.isFinite(nextW) && nextW > 0 && Math.abs(this.measuredStreamLayoutWidthVp - nextW) >= 0.5) {
                this.measuredStreamLayoutWidthVp = nextW;
                this.syncStreamRowWidth();
              }
              const nextH: number = Number(newVal.height);
              if (Number.isFinite(nextH) && nextH >= 0) {
                this.contentHeight = nextH;
              }
              if (this.pendingInstantBottom && (this.chat.sideMessages.length > 0 || !this.chat.loadingMessages)) {
                this.jumpToBottomInstant();
                this.scheduleInstantBottomAndReveal(16);
              }
            })
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
          .opacity(this.streamOpacity)
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const nextH: number = Number(newVal.height);
            if (Number.isFinite(nextH) && nextH > 0) {
              this.viewportHeight = nextH;
            }
          })
          .onDidScroll((_xOffset: number, _yOffset: number, scrollState: ScrollState) => {
            this.updateScrollBottomState(scrollState);
          })
          .onScrollStop(() => {
            this.clearAutoScrollGuard();
            this.updateScrollBottomState();
          })
          .onReachEnd(() => {
            this.clearAutoScrollGuard();
            this.userScrolledUp = false;
            this.showScrollToBottom = false;
          })

          if (this.showScrollToBottom) {
            Column() {
              HdsActionBar({
                primaryButton: this.scrollToBottomBtn,
                actionBarStyle: this.scrollToBottomBarStyle,
                blurStrategy: BlurStrategy.ADAPTIVE
              })
            }
            .margin({ bottom: 10 })
            .transition(NuonuoMotion.floatingButtonTransition(this.session.reduceMotion, 8))
          }
        }
        .layoutWeight(1)
        .width('100%')

        Column() {
          ChatComposerBar({
            conversationId: this.conversationId,
            placeholder: '在侧聊中继续…',
            useSharedDraft: false,
            onSent: () => {
              this.userScrolledUp = false;
              this.showScrollToBottom = false;
              this.scrollToBottomSmooth();
            }
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: 720 })
        .padding({
          left: NuonuoSpace.BASE,
          right: NuonuoSpace.BASE,
          top: 6,
          bottom: this.winUtil.isKeyboardOpen
            ? 8
            : Math.max(16, this.winUtil.bottomSafeAreaVp + 10)
        })
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.theme.chatCanvas)
    }
    .bindToScrollable([this.sideScroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.title
        },
        menu: this.buildSideTitleBarMenus()
      },
      style: buildHdsTitleBarStyle(this.theme, undefined, '#E6F0F0F0')
    })
    .backgroundColor(this.theme.chatCanvas)
  }
}
