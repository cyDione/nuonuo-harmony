import { LazyColumnLayout, LazyColumnLayoutAttribute, LengthMetrics } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { ApprovalItem, MochiStatus } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore, ObservableMessage } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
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
  private readonly sideScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.conversationId.length > 0) {
      this.chat.loadConversation(this.conversationId, true).catch(() => {});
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

  private scrollToBottom(): void {
    setTimeout(() => {
      this.sideScroller.scrollEdge(Edge.Bottom);
    }, 60);
  }

  @Monitor('winUtil.isKeyboardOpen')
  onKeyboardToggle(): void {
    if (this.winUtil.isKeyboardOpen) {
      this.scrollToBottom();
    }
  }

  @Monitor('chat.sideMessages.length')
  onSideMessagesChange(): void {
    if (this.chat.sideMessages.length > 0) {
      this.scrollToBottom();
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

  build() {
    HdsNavDestination() {
      Column() {
        Scroll(this.sideScroller) {
          LazyColumnLayout() {
            if (this.approvals.approvals.length > 0) {
              ForEach(this.approvals.approvals, (item: ApprovalItem) => {
                PaymentTicketCard({
                  approval: item,
                  isAdmin: this.session.isAdmin(),
                  submitting: this.approvals.submittingId === item.id,
                  onDecision: (approve: boolean, scope?: string) => {
                    this.handleApprovalDecision(item, approve, scope);
                  }
                })
              }, (item: ApprovalItem) => item.id)
            }

            if (this.chat.sideMessages.length === 0 && !this.chat.loadingMessages) {
              Column({ space: 8 }) {
                MochiMascot({
                  status: MochiStatus.IDLE,
                  orbSize: 56,
                  enableGlow: false,
                  reduceMotion: this.session.reduceMotion
                })
                Text('这是一个独立侧聊')
                  .fontFamily(NuonuoFont.SERIF)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                  .fontColor(this.theme.textPrimary)
                Text('讨论专项话题，不会打扰主聊上下文。')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textSecondary)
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

            if (this.chat.isAssistantTyping && this.chat.typingConversationId === this.conversationId) {
              Row() {
                Row({ space: 8 }) {
                  MochiMascot({
                    status: MochiStatus.THINKING,
                    orbSize: 22,
                    enableGlow: false,
                    reduceMotion: this.session.reduceMotion
                  })
                  Text(`${this.session.getAssistantName()}正在回复…`)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontColor(this.theme.textSecondary)
                }
                .padding({ left: 12, right: 14, top: 8, bottom: 8 })
                .backgroundColor(this.theme.card)
                .borderRadius(NuonuoRadius.PILL)
                .border({ width: 0.65, color: this.theme.hairline })
              }
              .width('100%')
              .justifyContent(FlexAlign.Start)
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
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)

        Column() {
          ChatComposerBar({
            conversationId: this.conversationId,
            placeholder: '在侧聊中继续…',
            onSent: () => {
              this.scrollToBottom();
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
