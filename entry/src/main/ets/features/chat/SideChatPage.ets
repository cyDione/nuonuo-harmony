import { LazyColumnLayout, LazyColumnLayoutAttribute, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { ApprovalItem, MochiStatus } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore, ObservableMessage } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { TypingPulseBubble } from '../../shared/components/TypingPulseBubble';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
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
  private revealTimerId: number = -1;
  private safetyTimerId: number = -1;
  private autoScrollResetTimerId: number = -1;
  private liveBubbleCutoffTs: number = Date.now();

  aboutToAppear(): void {
    this.pendingInstantBottom = true;
    this.liveBubbleCutoffTs = Date.now();
    this.streamOpacity = 0;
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

  private isTailAssistantHeader(index: number): boolean {
    const msgs: Array<ObservableMessage> = this.chat.sideMessages;
    if (index < 0 || index >= msgs.length || this.isSideTypingHere()) {
      return false;
    }
    let tail: number = msgs.length - 1;
    while (tail >= 0 && (msgs[tail].role === 'system' || msgs[tail].role === 'event')) {
      tail -= 1;
    }
    if (tail < 0 || msgs[tail].role !== 'assistant') {
      return false;
    }
    while (tail > 0 && msgs[tail].role === 'assistant' && this.shouldMergeHeader(tail)) {
      tail -= 1;
    }
    return index === tail;
  }

  private shouldShowTypingHeader(): boolean {
    const msgs: Array<ObservableMessage> = this.chat.sideMessages;
    if (msgs.length === 0) {
      return true;
    }
    const last: ObservableMessage = msgs[msgs.length - 1];
    if (last.role !== 'assistant') {
      return true;
    }
    return Math.abs(Date.now() - last.createdAt) >= 180000;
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
                  assistantName: this.session.getAssistantName(),
                  animateEntrance: this.shouldAnimateLiveMessage(msg),
                  isTailAssistantHeader: this.isTailAssistantHeader(index),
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
              Column({ space: 6 }) {
                if (this.shouldShowTypingHeader()) {
                  Row({ space: 6 }) {
                    MochiMascot({
                      status: this.session.mochiStatus === MochiStatus.WORKING
                        ? MochiStatus.WORKING
                        : MochiStatus.THINKING,
                      orbSize: 18,
                      enableGlow: false,
                      reduceMotion: this.session.reduceMotion
                    })
                    Text(this.session.getAssistantName())
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(11.5))
                      .fontColor(this.theme.textTertiary)
                  }
                  .padding({ left: 2 })
                  .alignItems(VerticalAlign.Center)
                }

                TypingPulseBubble({ reduceMotion: this.session.reduceMotion })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding({ top: this.shouldShowTypingHeader() ? 8 : 2, bottom: 2 })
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
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({ name: 'arrow_down', iconSize: 18, tintColor: this.theme.textPrimary })
              }
              .width(38)
              .height(38)
              .backgroundColor(this.theme.topBarButtonBg)
              .border({ width: 0.85, color: this.theme.hairline })
              .shadow(this.theme.floatingShadow())
              .stateStyles({
                normal: {
                  .scale({ x: 1.0, y: 1.0 })
                },
                pressed: {
                  .scale(this.session.reduceMotion ? { x: 1.0, y: 1.0 } : { x: 0.90, y: 0.90 })
                }
              })
              .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
              .accessibilityText('回到底部')
              .onClick(() => {
                this.userScrolledUp = false;
                this.showScrollToBottom = false;
                this.scrollToBottomSmooth(0);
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
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.sideScroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.title
        }
      },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}
