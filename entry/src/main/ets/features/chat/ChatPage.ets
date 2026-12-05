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
import { TypingPulseBubble } from '../../shared/components/TypingPulseBubble';
import { WindowUtil } from '../../shared/layout/WindowUtil';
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
  @Param foldedInputFocused: boolean = false;

  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private showSideBar: boolean = true;
  @Local private containerSize: Size = { width: 390, height: 0 };
  @Local private widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  @Local private chatStreamOpacity: number = 1;
  @Local private showScrollToBottom: boolean = false;

  private userScrolledUp: boolean = false;
  private scrollingToBottomAuto: boolean = false;
  private pendingInstantBottom: boolean = true;
  private scrollViewportHeight: number = 0;
  private streamContentHeight: number = 0;
  private revealTimerId: number = -1;
  private safetyRevealTimerId: number = -1;
  private autoScrollResetTimerId: number = -1;
  private liveBubbleCutoffTs: number = Date.now();

  aboutToAppear(): void {
    this.liveBubbleCutoffTs = Date.now();
    if (this.chat.activeMessages.length > 0) {
      this.pendingInstantBottom = true;
      this.scheduleInstantBottomAndReveal(24);
    }
  }

  aboutToDisappear(): void {
    this.clearRevealTimers();
    this.clearAutoScrollGuard();
  }

  private clearAutoScrollGuard(): void {
    this.scrollingToBottomAuto = false;
    if (this.autoScrollResetTimerId >= 0) {
      clearTimeout(this.autoScrollResetTimerId);
      this.autoScrollResetTimerId = -1;
    }
  }

  private clearRevealTimers(): void {
    if (this.revealTimerId >= 0) {
      clearTimeout(this.revealTimerId);
      this.revealTimerId = -1;
    }
    if (this.safetyRevealTimerId >= 0) {
      clearTimeout(this.safetyRevealTimerId);
      this.safetyRevealTimerId = -1;
    }
  }

  private resolveContentHeightVp(): number {
    try {
      const sz = this.scroller.contentSize();
      if (sz && sz.height > 0) {
        return sz.height;
      }
    } catch (err) {
      // fall back to measured height
    }
    return this.streamContentHeight;
  }

  private jumpToBottomInstant(): void {
    try {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 999999, animation: false });
    } catch (err) {
      // ignore if scroller not yet attached
    }
  }

  private revealChatStream(): void {
    this.pendingInstantBottom = false;
    this.liveBubbleCutoffTs = Date.now();
    this.userScrolledUp = false;
    this.showScrollToBottom = false;
    if (this.chatStreamOpacity >= 1) {
      return;
    }
    try {
      this.getUIContext().animateTo(
        { duration: this.session.reduceMotion ? 60 : 120, curve: Curve.EaseOut },
        () => {
          this.chatStreamOpacity = 1;
        }
      );
    } catch (err) {
      this.chatStreamOpacity = 1;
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
        this.revealChatStream();
      }, 24);
    }, delayMs);
  }

  private scrollToBottomSmooth(delayMs: number = 40): void {
    this.clearAutoScrollGuard();
    this.scrollingToBottomAuto = true;
    const runScroll = (): void => {
      const contentH: number = this.resolveContentHeightVp();
      const maxY: number = contentH > 0
        ? Math.max(0, contentH - this.scrollViewportHeight)
        : 999999;
      try {
        if (this.session.reduceMotion) {
          this.scroller.scrollTo({ xOffset: 0, yOffset: maxY, animation: false });
        } else {
          this.scroller.scrollTo({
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
    // If the user physically drags the list while an auto-scroll is running, yield control immediately.
    if (scrollState === ScrollState.Scroll && this.scrollingToBottomAuto) {
      this.clearAutoScrollGuard();
    }
    if (this.scrollingToBottomAuto) {
      return;
    }
    let offsetY: number = 0;
    let atEnd: boolean = false;
    try {
      offsetY = this.scroller.currentOffset().yOffset;
      atEnd = this.scroller.isAtEnd();
    } catch (err) {
      return;
    }
    const contentH: number = this.resolveContentHeightVp();
    const maxScroll: number = Math.max(0, contentH - this.scrollViewportHeight);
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

  private resolveScrollToBottomMargin(): number {
    if (this.foldedInputFocused && this.winUtil.isKeyboardOpen) {
      const attachExtraVp: number = this.chat.pendingAttachments.length > 0 ? 46 : 0;
      return 10 + 56 + 12 + attachExtraVp;
    }
    const dockTopVp: number = Math.max(14, Math.round(this.winUtil.bottomSafeAreaVp)) + 56;
    const attachExtraVp: number = this.chat.pendingAttachments.length > 0 ? 46 : 0;
    return dockTopVp + 12 + attachExtraVp;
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

  @Monitor('chat.activeConversationId')
  onActiveConversationChanged(): void {
    this.clearRevealTimers();
    this.clearAutoScrollGuard();
    this.pendingInstantBottom = true;
    this.liveBubbleCutoffTs = Date.now();
    this.userScrolledUp = false;
    this.showScrollToBottom = false;
    this.chatStreamOpacity = 0;
    if (this.chat.activeMessages.length > 0) {
      this.scheduleInstantBottomAndReveal(16);
    }
    this.safetyRevealTimerId = setTimeout(() => {
      this.safetyRevealTimerId = -1;
      if (this.chat.loadingMessages && this.chat.activeMessages.length === 0) {
        // Still waiting on slow network for uncached thread: keep pendingInstantBottom armed
        // so messages still jump instantaneously to bottom when they arrive.
        this.chatStreamOpacity = 1;
        return;
      }
      if (this.pendingInstantBottom) {
        this.jumpToBottomInstant();
        this.revealChatStream();
      }
    }, 340);
  }

  @Monitor('chat.loadingMessages')
  onLoadingMessagesChanged(): void {
    if (!this.chat.loadingMessages && this.pendingInstantBottom) {
      this.scheduleInstantBottomAndReveal(16);
    }
  }

  @Monitor('winUtil.isKeyboardOpen')
  onKeyboardToggle(): void {
    if (this.winUtil.isKeyboardOpen && !this.userScrolledUp) {
      this.scrollToBottomSmooth();
    }
  }

  @Monitor('chat.activeMessages.length')
  onMessagesCountChange(): void {
    if (this.pendingInstantBottom) {
      if (this.chat.activeMessages.length > 0) {
        this.scheduleInstantBottomAndReveal(20);
      }
      return;
    }
    if (this.chat.activeMessages.length > 0 && !this.userScrolledUp) {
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

  private isMainTypingHere(): boolean {
    return this.chat.isAssistantTyping && !this.chat.isAssistantStreaming &&
      (this.chat.typingConversationId.length === 0 ||
        this.chat.typingConversationId === this.chat.activeConversationId);
  }

  private isTailAssistantHeader(index: number): boolean {
    const msgs: Array<ObservableMessage> = this.chat.activeMessages;
    if (index < 0 || index >= msgs.length || this.isMainTypingHere()) {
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
    const msgs: Array<ObservableMessage> = this.chat.activeMessages;
    if (msgs.length === 0) {
      return true;
    }
    const last: ObservableMessage = msgs[msgs.length - 1];
    if (last.role !== 'assistant') {
      return true;
    }
    return Math.abs(Date.now() - last.createdAt) >= 180000;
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

  private resolveStreamBottomPadding(): number {
    return this.bottomDockClearance;
  }

  private dismissKeyboardIfOpen(): void {
    if (this.winUtil.isKeyboardOpen || this.foldedInputFocused) {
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
        status: this.session.mochiStatus,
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
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          // Scrollable conversation stream (API 26 Scroll -> direct LazyColumnLayout + @ReusableV2;
          // NEVER wrap LazyColumnLayout inside a Column — ArkUI API 26 aborts if parent is Column)
          Scroll(this.scroller) {
            LazyColumnLayout() {
            // Physically isolated pending high-risk approval tickets (never via SurfaceCard)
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

            if (this.chat.activeMessages.length === 0 && !this.chat.loadingMessages) {
              this.renderEmptyState();
            } else {
              ForEach(this.chat.activeMessages, (msg: ObservableMessage, index: number) => {
                ChatBubbleRow({
                  message: msg,
                  mergeHeader: this.shouldMergeHeader(index),
                  showTimeDivider: this.shouldShowTimeDivider(index),
                  assistantName: this.session.getAssistantName(),
                  animateEntrance: this.shouldAnimateLiveMessage(msg),
                  isTailAssistantHeader: this.isTailAssistantHeader(index),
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

            // Minimal 58x30 3-dot wave typing pulse + live thinking/working Mochi header — ZERO text or tool noise
            if (this.isMainTypingHere()) {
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
            .constraintSize({ maxWidth: 640 })
            .padding({
              left: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
              right: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
              top: this.topContentPadding,
              bottom: this.chat.pendingAttachments.length > 0 ? 12 : this.resolveStreamBottomPadding()
            })
            .onAreaChange((_oldVal: Area, newVal: Area) => {
              const nextH: number = Number(newVal.height);
              if (Number.isFinite(nextH) && nextH >= 0) {
                this.streamContentHeight = nextH;
              }
              if (this.pendingInstantBottom && (this.chat.activeMessages.length > 0 || !this.chat.loadingMessages)) {
                this.jumpToBottomInstant();
                this.scheduleInstantBottomAndReveal(16);
              }
            })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
          .opacity(this.chatStreamOpacity)
          .onAreaChange((_oldVal: Area, newVal: Area) => {
            const nextH: number = Number(newVal.height);
            if (Number.isFinite(nextH) && nextH > 0) {
              this.scrollViewportHeight = nextH;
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

        // Floating "back to bottom" button centered right above the input capsule when scrolling up history
        if (this.showScrollToBottom && !this.session.voiceRecording) {
          Column() {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              LucideIcon({ name: 'arrow_down', iconSize: 18, tintColor: this.theme.textPrimary })
            }
            .id('nuonuo_scroll_to_bottom_btn')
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
          .margin({ bottom: this.resolveScrollToBottomMargin() })
          .transition(NuonuoMotion.floatingButtonTransition(this.session.reduceMotion, 8))
        }
      }
      .width('100%')
      .height('100%')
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
