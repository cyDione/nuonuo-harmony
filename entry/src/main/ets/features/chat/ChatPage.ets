import { ContainerReader, LazyColumnLayout, LazyColumnLayoutAttribute, LengthMetrics, Size } from '@kit.ArkUI';
import { HdsSideBar } from '@kit.UIDesignKit';
import { ApprovalItem, AttachmentItem, ConversationItem, MochiStatus } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore, ObservableMessage } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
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
import { ChatBubbleRow } from './ChatBubbleRow';
import { ThreadQuickList } from './ThreadQuickSheet';

/**
 * Tab 0 Main Chat view (both folded and unfolded share the single-row native HdsTabs miniBar composer).
 * - Unfolded (>=600vp): native HdsSideBar (Embed) with ThreadQuickList on the left.
 * - Message stream: API 26 Scroll + LazyColumnLayout + @ReusableV2 ChatBubbleRow inside ContainerReader.
 * - Pending high-risk approvals render via physically isolated hardcoded PaymentTicketCard.
 * - ZERO tool-call noise inside chat (only clean typing pulse; tool steps live in Companion Activity).
 */
@ComponentV2
export struct ChatPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param scroller: Scroller;
  @Param topContentPadding: number = 96;
  @Param bottomDockClearance: number = 96;

  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private showSideBar: boolean = true;
  @Local private containerSize: Size = { width: 390, height: 0 };
  @Local private widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private shouldMergeHeader(index: number): boolean {
    if (index <= 0 || index >= this.chat.activeMessages.length) {
      return false;
    }
    const prev: ObservableMessage = this.chat.activeMessages[index - 1];
    const cur: ObservableMessage = this.chat.activeMessages[index];
    if (prev.role !== cur.role) {
      return false;
    }
    return Math.abs(cur.createdAt - prev.createdAt) < 180000;
  }

  private shouldShowTimeDivider(index: number): boolean {
    if (index < 0 || index >= this.chat.activeMessages.length) {
      return false;
    }
    const cur: ObservableMessage = this.chat.activeMessages[index];
    if (cur.createdAt <= 0) {
      return false;
    }
    if (index === 0) {
      return true;
    }
    const prev: ObservableMessage = this.chat.activeMessages[index - 1];
    return Math.abs(cur.createdAt - prev.createdAt) >= 15 * 60 * 1000;
  }

  private scrollToBottom(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 60);
  }

  @Monitor('winUtil.isKeyboardOpen')
  onKeyboardToggle(): void {
    if (this.winUtil.isKeyboardOpen) {
      this.scrollToBottom();
    }
  }

  @Monitor('chat.activeMessages.length')
  onMessagesCountChange(): void {
    if (this.chat.activeMessages.length > 0) {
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

  private resolveStreamBottomPadding(): number {
    return this.bottomDockClearance;
  }

  private dismissKeyboardIfOpen(): void {
    if (this.winUtil.isKeyboardOpen) {
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (err) {
        // ignore
      }
    }
  }

  @Builder
  private renderEmptyState() {
    Column({ space: NuonuoSpace.MD }) {
      MochiMascot({
        status: MochiStatus.IDLE,
        orbSize: 72,
        enableGlow: false,
        reduceMotion: this.session.reduceMotion
      })

      Text(this.session.authenticated
        ? `和${this.session.getAssistantName()}聊聊`
        : '本地预览模式')
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)

      if (!this.session.authenticated) {
        Text('前往设置连接服务端')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
      }
    }
    .width('100%')
    .padding({ top: 72, bottom: 48, left: NuonuoSpace.XL, right: NuonuoSpace.XL })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private renderChatCanvas() {
    ContainerReader({
      size: this.containerSize!!,
      widthBreakpoint: this.widthBp!!
    }) {
      Column() {
        // Scrollable conversation stream (API 26 Scroll -> direct LazyColumnLayout + @ReusableV2;
        // NEVER wrap LazyColumnLayout inside a Column — ArkUI API 26 aborts if parent is Column)
        Scroll(this.scroller) {
          LazyColumnLayout() {
            // Physically isolated pending high-risk approval tickets (never via SurfaceCard)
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

            if (this.chat.activeMessages.length === 0 && !this.chat.loadingMessages) {
              this.renderEmptyState();
            } else {
              ForEach(this.chat.activeMessages, (msg: ObservableMessage, index: number) => {
                ChatBubbleRow({
                  message: msg,
                  mergeHeader: this.shouldMergeHeader(index),
                  showTimeDivider: this.shouldShowTimeDivider(index),
                  assistantName: this.session.getAssistantName(),
                  onRetryFailed: (localId: string) => {
                    this.chat.retryFailedMessage(this.chat.activeConversationId, localId).catch(() => {});
                  },
                  onRegenerate: (msgId: string) => {
                    this.chat.regenerateMessage(this.chat.activeConversationId, msgId).catch(() => {});
                  },
                  onRecall: (msgId: string) => {
                    this.chat.recallMessage(this.chat.activeConversationId, msgId).catch(() => {});
                  }
                })
              }, (msg: ObservableMessage) => msg.id)
            }

            // Minimal 58x30 3-dot typing indicator — ZERO text or tool noise
            if (this.chat.isAssistantTyping) {
              Row() {
                Row({ space: 5 }) {
                  Circle().width(6).height(6).fill(this.theme.textTertiary).opacity(0.4)
                  Circle().width(6).height(6).fill(this.theme.textTertiary).opacity(0.85)
                  Circle().width(6).height(6).fill(this.theme.textTertiary).opacity(0.4)
                }
                .width(58)
                .height(30)
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .backgroundColor(this.theme.card)
                .borderRadius({ topLeft: 15, topRight: 15, bottomRight: 15, bottomLeft: 5 })
                .border({ width: 0.85, color: this.theme.hairline })
                .shadow(this.theme.cardShadow())
              }
              .width('100%')
              .justifyContent(FlexAlign.Start)
              .padding({ top: 4 })
            }
          }
          .space(LengthMetrics.vp(8))
          .width('100%')
          .constraintSize({ maxWidth: 640 })
          .padding({
            left: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
            right: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
            top: this.topContentPadding,
            bottom: this.chat.pendingAttachments.length > 0 ? 12 : this.resolveStreamBottomPadding()
          })
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
        .onClick(() => {
          this.dismissKeyboardIfOpen();
        })

        // Pending attachment chip strip floating right above the native HdsTabs miniBar input capsule
        if (this.chat.pendingAttachments.length > 0) {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(this.chat.pendingAttachments, (att: AttachmentItem) => {
                Row({ space: 6 }) {
                  LucideIcon({ name: 'file_text', iconSize: 14, tintColor: this.theme.brand })
                  Text(att.name)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontColor(this.theme.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: 150 })
                  LucideIcon({ name: 'x', iconSize: 13, tintColor: this.theme.textTertiary })
                }
                .padding({ left: 10, right: 8, top: 6, bottom: 6 })
                .backgroundColor(this.theme.card)
                .borderRadius(NuonuoRadius.PILL)
                .border({ width: 0.65, color: this.theme.hairline })
                .onClick(() => {
                  this.chat.removePendingAttachment(att.id, true);
                })
              }, (att: AttachmentItem) => att.id)
            }
            .padding({
              left: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
              right: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE
            })
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .constraintSize({ maxWidth: 640 })
          .padding({ top: 4, bottom: this.resolveStreamBottomPadding() })
        }
      }
      .width('100%')
      .height('100%')
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private renderEmbeddedSidebar() {
    Column() {
      ThreadQuickList({
        embeddedSidebar: true,
        showHeader: false,
        onSelectMain: (convId: string) => {
          this.chat.loadConversation(convId, false).catch(() => {});
        },
        onSelectSide: (conv: ConversationItem) => {
          // Unfolded split-view switches inline inside the right chat canvas instead of pushing full-screen
          this.chat.loadConversation(conv.id, false).catch(() => {});
        }
      })
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topContentPadding - 6, bottom: this.resolveStreamBottomPadding() })
    .backgroundColor(this.theme.canvas)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      this.winUtil.setChatSideBarWidth(Number(newVal.width));
    })
  }

  build() {
    if (this.winUtil.isUnfolded) {
      HdsSideBar({
        sideBarPanelBuilder: () => {
          this.renderEmbeddedSidebar();
        },
        contentPanelBuilder: () => {
          this.renderChatCanvas();
        },
        sideBarContainerType: SideBarContainerType.Embed,
        sideBarWidth: 256,
        minSideBarWidth: 252,
        maxSideBarWidth: 340,
        minContentWidth: 360,
        autoHide: false,
        isSideBarBlur: false,
        contentAreaMask: false,
        isShowSideBar: this.showSideBar,
        $isShowSideBar: (val: boolean) => {
          this.showSideBar = val;
        }
      })
    } else {
      this.renderChatCanvas();
    }
  }
}
