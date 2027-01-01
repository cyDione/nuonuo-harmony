import { ColorMetrics, ContainerReader, LazyColumnLayout, LazyColumnLayoutAttribute, LengthMetrics, Size } from '@kit.ArkUI';
import { ActionBarButton, ActionBarStyle, BlurStrategy, HdsActionBar, HdsSideBar } from '@kit.UIDesignKit';
import { ApprovalItem, ConversationItem, CredentialRequestView, TicketItem } from '../../core/api/Models';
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
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { TypingPulseBubble } from '../../shared/components/TypingPulseBubble';
import {
  CHAT_PENDING_ATTACH_EXTRA_MARGIN_VP,
  CHAT_PENDING_SHADOW_PAD_BOTTOM_VP
} from '../../shared/layout/ChatAttachmentStyle';
import { ChatStreamLayoutMetrics, computeStreamRowWidth } from '../../shared/layout/MarkdownBubbleLayout';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  resolveHdsActionBarBgColor,
  resolveHdsActionBarBlurStyle
} from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  ChatSidebarColorStyle,
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  resolveChatSidebarColors,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { ChatBubbleRow } from './ChatBubbleRow';
import { ChatPendingAttachmentBar } from './ChatPendingAttachmentBar';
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
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private credentials: CredentialStore = StoreHub.get().credentials;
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
  private measuredStreamLayoutWidthVp: number = 0;
  private readonly streamLayout: ChatStreamLayoutMetrics = new ChatStreamLayoutMetrics();
  private revealTimerId: number = -1;
  private safetyRevealTimerId: number = -1;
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
    const hPad: number = this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE;
    const panelWidth: number = this.containerSize.height > 0 && this.containerSize.width > 0
      ? Math.min(this.containerSize.width, this.winUtil.windowWidthVp)
      : (this.winUtil.isUnfolded && this.showSideBar
          ? Math.max(240, this.winUtil.windowWidthVp - this.winUtil.chatSideBarWidthVp)
          : this.winUtil.windowWidthVp);
    const layoutWidth: number = this.measuredStreamLayoutWidthVp > 0
      ? Math.min(this.measuredStreamLayoutWidthVp, 640)
      : Math.min(panelWidth, 640);
    this.streamLayout.updateRowWidth(computeStreamRowWidth(layoutWidth, hPad));
  }

  @Monitor('containerSize', 'winUtil.windowWidthVp', 'winUtil.isUnfolded', 'winUtil.chatSideBarWidthVp', 'showSideBar')
  onStreamLayoutBoundsChanged(): void {
    this.measuredStreamLayoutWidthVp = 0;
    this.syncStreamRowWidth();
  }

  aboutToAppear(): void {
    this.liveBubbleCutoffTs = Date.now();
    this.syncScrollActionBarAppearance();
    this.syncStreamRowWidth();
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
      const attachExtraVp: number = this.chat.pendingAttachments.length > 0 ? CHAT_PENDING_ATTACH_EXTRA_MARGIN_VP : 0;
      return 10 + 56 + 12 + attachExtraVp;
    }
    const dockTopVp: number = Math.max(14, Math.round(this.winUtil.bottomSafeAreaVp)) + 56;
    const attachExtraVp: number = this.chat.pendingAttachments.length > 0 ? CHAT_PENDING_ATTACH_EXTRA_MARGIN_VP : 0;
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

  private visiblePendingCredentialRequests(): Array<CredentialRequestView> {
    if (!this.session.hasCredentialsV1()) {
      return [];
    }
    const hidden: Set<string> = new Set<string>();
    for (let i: number = 0; i < this.chat.activeMessages.length; i++) {
      const cr: CredentialRequestView | null = this.chat.activeMessages[i].credentialRequest;
      if (cr !== null) {
        hidden.add(cr.id);
      }
    }
    return this.credentials.getPendingForConversation(
      this.chat.activeConversationId,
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
    Column({ space: NuonuoSpace.SM }) {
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
          .fontColor(this.theme.isDark ? this.theme.textTertiary : this.theme.textSecondary)
      }
    }
    .width('100%')
    .padding({ top: 96, bottom: 48, left: NuonuoSpace.XL, right: NuonuoSpace.XL })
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
              }, (request: CredentialRequestView) => `chat_cred_${request.id}`)
            }

            // Task-initiated Browser Handoff cards for this conversation
            if (this.companion.getHandoffTickets(this.chat.activeConversationId, this.session.getMainConversationId()).length > 0) {
              ForEach(
                this.companion.getHandoffTickets(this.chat.activeConversationId, this.session.getMainConversationId()),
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
                (handoffTicket: TicketItem) => `chat_handoff_${handoffTicket.id}`
              )
            }

            if (this.chat.activeMessages.length === 0 && !this.chat.loadingMessages) {
              this.renderEmptyState();
            } else {
              ForEach(this.chat.activeMessages, (msg: ObservableMessage, index: number) => {
                ChatBubbleRow({
                  message: msg,
                  mergeHeader: this.shouldMergeHeader(index),
                  showTimeDivider: this.shouldShowTimeDivider(index),
                  animateEntrance: this.shouldAnimateLiveMessage(msg),
                  streamLayout: this.streamLayout,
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

            // Minimal 58x30 3-dot wave typing pulse — clean 1:1 IM stream without repeated avatar/name header
            if (this.isMainTypingHere()) {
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
            .constraintSize({ maxWidth: 640 })
            .padding({
              left: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
              right: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
              top: this.topContentPadding,
              bottom: this.chat.pendingAttachments.length > 0 ? 12 : this.resolveStreamBottomPadding()
            })
            .onAreaChange((_oldVal: Area, newVal: Area) => {
              const nextW: number = Number(newVal.width);
              if (Number.isFinite(nextW) && nextW > 0 && Math.abs(this.measuredStreamLayoutWidthVp - nextW) >= 0.5) {
                this.measuredStreamLayoutWidthVp = nextW;
                this.syncStreamRowWidth();
              }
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
            Column() {
              ChatPendingAttachmentBar({
                items: this.chat.pendingAttachments,
                stripId: 'nuonuo_main_pending_att_strip',
                horizontalEdgePadding: this.winUtil.isUnfolded ? NuonuoSpace.XL : NuonuoSpace.BASE,
                onRemove: (attachmentId: string) => {
                  this.chat.removePendingAttachment(attachmentId, true);
                }
              })
            }
            .width('100%')
            .constraintSize({ maxWidth: 640 })
            .padding({
              bottom: Math.max(0, this.resolveStreamBottomPadding() - CHAT_PENDING_SHADOW_PAD_BOTTOM_VP)
            })
          }
        }
        .width('100%')
        .height('100%')
        .alignItems(HorizontalAlign.Center)

        // Floating native HdsActionBar "back to bottom" button centered right above the input capsule
        if (this.showScrollToBottom && !this.session.voiceRecording) {
          Column() {
            HdsActionBar({
              primaryButton: this.scrollToBottomBtn,
              actionBarStyle: this.scrollToBottomBarStyle,
              blurStrategy: BlurStrategy.ADAPTIVE
            })
          }
          .id('nuonuo_scroll_to_bottom_btn')
          .margin({ bottom: this.resolveScrollToBottomMargin() })
          .transition(NuonuoMotion.floatingButtonTransition(this.session.reduceMotion, 8))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme.chatCanvas)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.chatCanvas)
  }

  private resolveSidebarColors(): ChatSidebarColorStyle {
    return resolveChatSidebarColors(this.theme);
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
    .backgroundColor(this.resolveSidebarColors().panelBg)
    .border({
      width: { right: 0.75 },
      color: this.resolveSidebarColors().dividerColor
    })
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
        sideBarColor: this.resolveSidebarColors().panelBg,
        contentColor: this.resolveSidebarColors().contentBg,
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
        .width('100%')
        .height('100%')
        .backgroundColor(this.resolveSidebarColors().panelBg)
    } else {
      this.renderChatCanvas();
    }
  }
}
