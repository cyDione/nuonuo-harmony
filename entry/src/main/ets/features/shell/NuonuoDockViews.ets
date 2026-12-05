import { ActivityTimeline } from '../../core/api/ActivityTimeline';
import { CompanionSheetTab, ConversationItem, MochiStatus, RootTab, TicketItem } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import { NuonuoFont, NuonuoPalette, NuonuoTheme } from '../../shared/theme/NuonuoTheme';
import { MochiNodeBridge, MochiSlotController } from './MochiNodeBridge';

export interface MochiAnchorRect {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
  fromWindow: boolean;
}

/**
 * Reactive bridge owned by NuonuoShell and shared with the persistent ComponentContent title bar.
 * Hosting the title bar in a single ComponentContent prevents HdsNavigation from tearing down
 * or flickering the ThreadCapsule / "+" buttons when NuonuoShell state (sheet, dock) updates.
 */
@ObservedV2
export class TitleBarState {
  @Trace public theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Trace public currentTabIndex: number = RootTab.CHAT as number;
  @Trace public tabTransitionDir: number = 1;
  @Trace public creatingSideChat: boolean = false;

  public onCreateSideChat: () => void = () => {};
  public onOpenThreadSheet: () => void = () => {};
}

@Builder
export function buildNuonuoTitleBarHost(param: Object) {
  NuonuoTitleBarHost({ state: param as TitleBarState })
}

/**
 * Persistent title bar rendered inside HdsNavigation.titleBar.content.stackBuilderComponent.
 */
@ComponentV2
export struct NuonuoTitleBarHost {
  @Param @Require state: TitleBarState;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private winUtil: WindowUtil = WindowUtil.get();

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

  private buildTitleTransition(): TransitionEffect {
    if (this.session.reduceMotion) {
      return TransitionEffect.OPACITY.animation({ duration: 100, curve: Curve.EaseOut });
    }
    const dir: number = this.state.tabTransitionDir >= 0 ? 1 : -1;
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: 150, delay: 55, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ x: dir * 6 })),
      TransitionEffect.OPACITY
        .animation({ duration: 75, curve: Curve.EaseOut })
    );
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.state.currentTabIndex === (RootTab.CHAT as number) && this.winUtil.isUnfolded) {
        // Unfolded split header: left rail ("会话" Serif + circular "+") synced 1:1 to HdsSideBar width | right chat title
        Row() {
          Row({ space: 8 }) {
            Text('会话')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.state.theme.fs(20))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.state.theme.textPrimary)

            Blank()

            Button({ type: ButtonType.Circle, stateEffect: true }) {
              LucideIcon({ name: 'plus', iconSize: 16, tintColor: this.state.theme.textPrimary })
            }
            .width(32)
            .height(32)
            .backgroundColor(this.state.theme.card)
            .border({ width: 0.85, color: this.state.theme.hairline })
            .stateStyles({
              normal: {
                .scale({ x: 1.0, y: 1.0 })
              },
              pressed: {
                .scale({ x: 0.88, y: 0.88 })
              }
            })
            .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
            .enabled(!this.state.creatingSideChat)
            .accessibilityText('新建侧聊')
            .onClick(() => {
              this.state.onCreateSideChat();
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
              .fontSize(this.state.theme.fs(16))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.state.theme.textPrimary)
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
      } else if (this.state.currentTabIndex === (RootTab.CHAT as number)) {
        // Folded crisp porcelain ThreadCapsule [● 糯糯 · 主聊 ∨] — native C++ press scale, zero titleBar rebuild
        Row() {
          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Row({ space: 7 }) {
              Circle()
                .width(6)
                .height(6)
                .fill(this.session.authenticated && !this.session.online
                  ? this.state.theme.warning
                  : this.state.theme.brand)

              Text(this.getActiveChatTitle())
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.state.theme.fs(13.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.state.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 168 })

              LucideIcon({ name: 'chevron_down', iconSize: 14, tintColor: this.state.theme.textTertiary })
            }
            .padding({ left: 12, right: 10 })
            .alignItems(VerticalAlign.Center)
          }
          .id('nuonuo_thread_capsule_btn')
          .height(36)
          .backgroundColor(this.state.theme.topBarButtonBg)
          .border({ width: 0.85, color: this.state.theme.hairline })
          .shadow(this.state.theme.cardShadow())
          .stateStyles({
            normal: {
              .scale({ x: 1.0, y: 1.0 })
            },
            pressed: {
              .scale({ x: 0.94, y: 0.94 })
            }
          })
          .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
          .accessibilityText('切换会话')
          .onClick(() => {
            this.state.onOpenThreadSheet();
          })
        }
        .width('100%')
        .height(56)
        .padding({ left: 18, right: 68 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      } else if (this.state.currentTabIndex === (RootTab.FEED as number)) {
        Row() {
          Text('动态')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.state.theme.fs(24))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.state.theme.textPrimary)
            .maxLines(1)
        }
        .width('100%')
        .height(56)
        .padding({ left: 18, right: 68 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildTitleTransition())
      } else {
        Row() {
          Text('计划')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.state.theme.fs(24))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.state.theme.textPrimary)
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
}

/**
 * Reactive bridge owned by NuonuoShell and shared with the persistent ComponentContent miniBar.
 * Keeping MochiMiniBarHost mounted in a single ComponentContent prevents HdsTabs from rebuilding
 * TextInput or resetting inner transitions when unfolded barSideMargin / miniBarWidth animate at 60fps.
 */
@ObservedV2
export class MochiDockState {
  @Trace public theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Trace public currentTabIndex: number = RootTab.CHAT as number;
  @Trace public miniBarExpandedVisual: boolean = true;
  @Trace public dockUploading: boolean = false;
  @Trace public mochiMorphProgress: number = 0;

  public mochiBridge: MochiNodeBridge | null = null;
  public onPickAttachment: () => void = () => {};
  public onSend: () => void = () => {};
  public onStartVoice: () => void = () => {};
  public onVoiceTouch: (event: TouchEvent) => void = () => {};
  public onOpenCompanion: (tab: CompanionSheetTab) => void = () => {};
  public onUpdateMochiAnchor: (rect: MochiAnchorRect) => void = () => {};
  public onCompanionDragStart: (tab: CompanionSheetTab) => void = () => {};
  public onCompanionDragMove: (dyUpVp: number) => void = () => {};
  public onCompanionDragEnd: (dyUpVp: number, velocityUpVpSec: number) => void = () => {};
  public onExpandFromOrb: () => void = () => {};
  public onStopTts: () => void = () => {};
  public onStop: () => void = () => {};
  public onInputFocusChange: (focused: boolean) => void = () => {};
}

@Builder
export function buildMochiMiniBarHost(param: Object) {
  MochiMiniBarHost({ dock: param as MochiDockState })
}

/**
 * Isolated tab item component using native C++ stateStyles press feedback (zero JS re-render on touch).
 */
@ComponentV2
export struct NuonuoTabItem {
  @Param @Require index: number;
  @Param @Require label: string;
  @Param @Require iconName: string;
  @Param @Require theme: NuonuoPalette;
  @Local private session: SessionStore = StoreHub.get().session;

  private isSelected(): boolean {
    return (this.session.activeTab as number) === this.index;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column({ space: 3 }) {
        LucideIcon({
          name: this.iconName,
          iconSize: 21,
          tintColor: this.isSelected() ? this.theme.dockActive : this.theme.textTertiary,
          animateTint: true
        })
        Text(this.label)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isSelected() ? this.theme.dockActive : this.theme.textTertiary)
          .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .opacity(this.isSelected() ? 1 : 0.56)
      .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
    }
    .height(52)
    .width('100%')
  }
}

/**
 * Persistent content rendered inside HdsTabs native immersive glass miniBar.
 */
@ComponentV2
export struct MochiMiniBarHost {
  @Param @Require dock: MochiDockState;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private pressedKey: string = '';

  private mochiDragActive: boolean = false;
  private mochiDragCommitted: boolean = false;
  private mochiDragStartX: number = 0;
  private mochiDragStartY: number = 0;
  private mochiDragLastY: number = 0;
  private mochiDragLastTs: number = 0;
  private mochiDragVelocityUp: number = 0;
  private lastMochiSwipeOpenMs: number = 0;
  private lastMochiVoiceMs: number = 0;
  private mochiHoldTimerId: number = -1;

  aboutToDisappear(): void {
    this.clearMochiHoldTimer();
  }

  private clearMochiHoldTimer(): void {
    if (this.mochiHoldTimerId >= 0) {
      clearTimeout(this.mochiHoldTimerId);
      this.mochiHoldTimerId = -1;
    }
  }

  private static readonly DOCK_WAVE_FACTORS: Array<number> = [0.42, 0.78, 1.0, 0.65, 0.94, 0.52, 0.85, 0.48, 0.72];

  private isChatTabActive(): boolean {
    return this.dock.currentTabIndex === (RootTab.CHAT as number);
  }

  private isChatInputExpanded(): boolean {
    return this.dock.miniBarExpandedVisual && this.isChatTabActive();
  }

  private canSendFromDock(): boolean {
    return (this.chat.draftText.trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.dock.dockUploading && !this.chat.sendingMessage;
  }

  private getActiveConversationId(): string {
    return this.chat.activeConversationId.length > 0
      ? this.chat.activeConversationId
      : this.session.getMainConversationId();
  }

  private canShowStopInDock(): boolean {
    if (this.canSendFromDock() || this.session.voiceRecording) {
      return false;
    }
    const activeId: string = this.getActiveConversationId();
    return this.chat.isConversationTyping(activeId) ||
      this.companion.hasRunningTicketForConversation(activeId, this.session.getMainConversationId());
  }

  private resolveSourceMochiOpacity(): number {
    return Math.max(0, Math.min(1, 1 - this.dock.mochiMorphProgress * 4.5));
  }

  private reportAnchorFromArea(area: Area, fallbackRadius: number): void {
    const x: number = Number(area.globalPosition.x);
    const y: number = Number(area.globalPosition.y);
    const w: number = Number(area.width);
    const h: number = Number(area.height);
    if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(w) || !Number.isFinite(h)) {
      return;
    }
    // Inside BuilderNode/ComponentContent, globalPosition may transiently report near (0, 0) before attach.
    // Bottom dock anchors always live below y = 120vp in window coordinates; ignore unattached (0, 0) frames.
    if (w < 16 || h < 16 || y < 120) {
      return;
    }
    this.dock.onUpdateMochiAnchor({
      x: x,
      y: y,
      width: w,
      height: h,
      radius: Math.min(fallbackRadius, h / 2),
      fromWindow: false
    });
  }

  private reportAnchorFromTouch(key: string, event: TouchEvent, point: TouchObject): void {
    const areaW: number = Number(event.target.area.width);
    const areaH: number = Number(event.target.area.height);
    const winX: number = point.windowX - point.x;
    const winY: number = point.windowY - point.y;
    if (!Number.isFinite(winX) || !Number.isFinite(winY) || !Number.isFinite(areaW) || !Number.isFinite(areaH)) {
      return;
    }
    if (areaW < 16 || areaH < 16 || winY < 80) {
      return;
    }
    if (key === 'dock_mochi') {
      const orbW: number = this.isChatInputExpanded() ? 40 : 56;
      const orbH: number = this.isChatInputExpanded() ? 40 : 56;
      this.dock.onUpdateMochiAnchor({
        x: winX + (areaW - orbW) / 2,
        y: winY + (areaH - orbH) / 2,
        width: orbW,
        height: orbH,
        radius: orbH / 2,
        fromWindow: true
      });
      return;
    }
    this.dock.onUpdateMochiAnchor({
      x: winX,
      y: winY,
      width: areaW,
      height: areaH,
      radius: Math.min(28, areaH / 2),
      fromWindow: true
    });
  }

  private setPressed(key: string, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedKey = key;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.pressedKey === key) {
        this.pressedKey = '';
      }
    }
  }

  /**
   * Unified gesture arbitrator for Mochi mascot slots:
   * - Hold still (360ms): starts API 26 noise-reduced voice recording (keep holding, slide up to cancel, release to send).
   * - Swipe up (>= 6vp): 1:1 finger-tracked interactive morph into CompanionSheet.
   * - Quick tap: opens CompanionSheet (or expands collapsed orb).
   */
  private handleMochiInteractiveTouch(key: string, event: TouchEvent): void {
    const point: TouchObject | null = event.changedTouches.length > 0
      ? event.changedTouches[0]
      : (event.touches.length > 0 ? event.touches[0] : null);
    if (point === null) {
      return;
    }
    const now: number = Date.now();
    if (event.type === TouchType.Down) {
      this.clearMochiHoldTimer();
      if (this.session.voiceRecording || this.session.voiceTranscribing) {
        this.mochiDragActive = false;
        this.mochiDragCommitted = false;
        return;
      }
      this.setPressed(key, event);
      this.reportAnchorFromTouch(key, event, point);
      this.mochiDragStartX = point.windowX;
      this.mochiDragStartY = point.windowY;
      this.mochiDragLastY = point.windowY;
      this.mochiDragLastTs = now;
      this.mochiDragVelocityUp = 0;
      this.mochiDragActive = true;
      this.mochiDragCommitted = false;
      if (key !== 'dock_approval') {
        this.mochiHoldTimerId = setTimeout(() => {
          this.mochiHoldTimerId = -1;
          if (!this.mochiDragActive || this.mochiDragCommitted || this.session.voiceRecording) {
            return;
          }
          this.lastMochiVoiceMs = Date.now();
          this.mochiDragActive = false;
          this.mochiDragCommitted = false;
          this.pressedKey = '';
          this.dock.onStartVoice();
        }, 360);
      }
      return;
    }
    if (this.session.voiceRecording) {
      this.clearMochiHoldTimer();
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.lastMochiVoiceMs = now;
        this.setPressed(key, event);
      }
      this.mochiDragActive = false;
      this.mochiDragCommitted = false;
      return;
    }
    if (!this.mochiDragActive) {
      this.clearMochiHoldTimer();
      this.setPressed(key, event);
      return;
    }
    const dyUp: number = this.mochiDragStartY - point.windowY;
    const dxAbs: number = Math.abs(point.windowX - this.mochiDragStartX);
    const moveDist: number = Math.hypot(point.windowX - this.mochiDragStartX, point.windowY - this.mochiDragStartY);
    const dtMs: number = Math.max(4, now - this.mochiDragLastTs);
    if (event.type === TouchType.Move) {
      if (moveDist >= 9) {
        this.clearMochiHoldTimer();
      }
      const instVel: number = ((this.mochiDragLastY - point.windowY) / dtMs) * 1000;
      this.mochiDragVelocityUp = this.mochiDragVelocityUp * 0.4 + instVel * 0.6;
      this.mochiDragLastY = point.windowY;
      this.mochiDragLastTs = now;

      if (!this.mochiDragCommitted && dyUp >= 6 && dyUp >= dxAbs * 1.05) {
        this.clearMochiHoldTimer();
        this.mochiDragCommitted = true;
        this.pressedKey = '';
        this.dock.onCompanionDragStart(CompanionSheetTab.ACTIVITY);
      }
      if (this.mochiDragCommitted) {
        this.dock.onCompanionDragMove(Math.max(0, dyUp - 6));
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.clearMochiHoldTimer();
      this.setPressed(key, event);
      if (this.mochiDragCommitted) {
        this.lastMochiSwipeOpenMs = now;
        this.dock.onCompanionDragEnd(Math.max(0, dyUp - 6), this.mochiDragVelocityUp);
      }
      this.mochiDragActive = false;
      this.mochiDragCommitted = false;
    }
  }

  private shouldIgnoreClickAfterSwipe(): boolean {
    const now: number = Date.now();
    return (now - this.lastMochiSwipeOpenMs) < 380 ||
      (now - this.lastMochiVoiceMs) < 600 ||
      this.session.voiceRecording ||
      this.session.voiceTranscribing;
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
    const activeId: string = this.getActiveConversationId();
    const runningForConv: Array<TicketItem> = this.companion.getRunningTicketsForConversation(
      activeId,
      this.session.getMainConversationId()
    );
    if (runningForConv.length > 0) {
      const title: string = (runningForConv[0].title || runningForConv[0].name || '正在执行任务').trim();
      if (title.length > 0) {
        return `${title}…`;
      }
    }
    if (this.chat.isConversationTyping(activeId)) {
      return '正在回复…';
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

  private buildRowCrossfade(): TransitionEffect {
    return NuonuoMotion.rowCrossfadeTransition(this.session.reduceMotion);
  }

  @Builder
  private renderMigratingMochi(slot: MochiSlotController | null, slotId: string, orbSize: number) {
    if (slot !== null) {
      Stack({ alignContent: Alignment.Center }) {
        NodeContainer(slot)
          .width(orbSize)
          .height(orbSize)
      }
      .id(slotId)
      .width(orbSize)
      .height(orbSize)
    } else {
      Stack({ alignContent: Alignment.Center }) {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: orbSize,
          enableGlow: true,
          reduceMotion: this.session.reduceMotion
        })
      }
      .id(slotId)
      .width(orbSize)
      .height(orbSize)
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Base dock content stays mounted during voice hold so Mochi never loses pointer capture mid-gesture
      Stack({ alignContent: Alignment.Center }) {
      if (this.session.miniBarMode === MiniBarMode.TTS) {
        Row({ space: 10 }) {
          this.renderMigratingMochi(
            this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockTts : null,
            'nuonuo_mochi_slot_tts',
            34
          );
          Text(`${this.session.getAssistantName()}正在朗读…`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.dock.theme.textPrimary)
            .layoutWeight(1)
          Button('停止')
            .type(ButtonType.Capsule)
            .height(30)
            .fontSize(12)
            .fontColor(this.dock.theme.brand)
            .backgroundColor(this.dock.theme.brandSoft)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.dock.onStopTts();
            })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 10 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildRowCrossfade())
      } else if (this.session.miniBarMode === MiniBarMode.APPROVAL) {
        Row({ space: 10 }) {
          this.renderMigratingMochi(
            this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockApproval : null,
            'nuonuo_mochi_slot_approval',
            34
          );
          Column({ space: 1 }) {
            Text(`${this.approvals.pendingCount} 项待确认`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.dock.theme.danger)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .maxLines(1)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.dock.theme.danger })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .scale(this.pressedKey === 'dock_approval' ? { x: 0.96, y: 0.96 } : { x: 1, y: 1 })
        .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
        .opacity(this.resolveSourceMochiOpacity())
        .transition(this.buildRowCrossfade())
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          this.reportAnchorFromArea(newVal, 28);
        })
        .onTouch((event: TouchEvent) => {
          this.handleMochiInteractiveTouch('dock_approval', event);
        })
        .onClick(() => {
          if (this.shouldIgnoreClickAfterSwipe()) {
            return;
          }
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
      } else if (this.dock.miniBarExpandedVisual && !this.isChatTabActive() &&
        this.companion.getPrimaryRunningTicket() !== null) {
        // Expanded HDS miniBar showing live background task progress (non-chat tabs)
        Row({ space: 10 }) {
          this.renderMigratingMochi(
            this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockTask : null,
            'nuonuo_mochi_slot_task',
            34
          );

          Column({ space: 2 }) {
            Row({ space: 5 }) {
              LucideIcon({
                name: ActivityTimeline.resolveTicketIcon(this.companion.getPrimaryRunningTicket() as TicketItem),
                iconSize: 13,
                tintColor: this.dock.theme.brand
              })
              Text((this.companion.getPrimaryRunningTicket() as TicketItem).title ||
                (this.companion.getPrimaryRunningTicket() as TicketItem).name || '正在执行任务')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(12.5)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.dock.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Text(ActivityTimeline.resolveRunningProgressLine(this.companion.getPrimaryRunningTicket() as TicketItem))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(11)
              .fontColor(this.dock.theme.textSecondary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.dock.theme.textTertiary })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .scale(this.pressedKey === 'dock_task' ? { x: 0.96, y: 0.96 } : { x: 1, y: 1 })
        .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
        .opacity(this.resolveSourceMochiOpacity())
        .transition(this.buildRowCrossfade())
        .accessibilityText(`正在执行后台任务，再点或上滑展开${this.session.getAssistantName()}伴随页`)
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          this.reportAnchorFromArea(newVal, 28);
        })
        .onTouch((event: TouchEvent) => {
          this.handleMochiInteractiveTouch('dock_task', event);
        })
        .onClick(() => {
          if (this.shouldIgnoreClickAfterSwipe()) {
            return;
          }
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
      } else if (this.dock.miniBarExpandedVisual && !this.isChatTabActive()) {
        // Expanded HDS miniBar (non-chat tabs idle): mood + latest activity + chevron_up
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            this.renderMigratingMochi(
              this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockIdle : null,
              'nuonuo_mochi_slot_idle',
              32
            );
            if (this.session.authenticated) {
              Circle()
                .width(7)
                .height(7)
                .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .position({ x: 26, y: 25 })
                .opacity(this.resolveSourceMochiOpacity())
            }
          }
          .width(36)
          .height(36)

          Column({ space: 2 }) {
            Text(this.resolveIdleExpandedHeadline())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(12.5)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.dock.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.resolveIdleExpandedSubline().length > 0) {
              Text(this.resolveIdleExpandedSubline())
                .fontFamily(NuonuoFont.SANS)
                .fontSize(11)
                .fontColor(this.dock.theme.textTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          LucideIcon({ name: 'chevron_up', iconSize: 16, tintColor: this.dock.theme.textTertiary })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 10, right: 14 })
        .alignItems(VerticalAlign.Center)
        .scale(this.pressedKey === 'dock_idle' ? { x: 0.96, y: 0.96 } : { x: 1, y: 1 })
        .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
        .opacity(this.resolveSourceMochiOpacity())
        .transition(this.buildRowCrossfade())
        .accessibilityText(`再点或上滑展开${this.session.getAssistantName()}伴随页`)
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          this.reportAnchorFromArea(newVal, 28);
        })
        .onTouch((event: TouchEvent) => {
          this.handleMochiInteractiveTouch('dock_idle', event);
        })
        .onClick(() => {
          if (this.shouldIgnoreClickAfterSwipe()) {
            return;
          }
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
      } else {
        // Unified persistent native HDS glass chat+Mochi capsule <-> collapsed 56vp Mochi orb across ALL 3 tabs:
        // Switching between 聊天 / 动态 / 计划 never unmounts or migrates Mochi (zero 1-frame blink or jump).
        Stack({ alignContent: Alignment.End }) {
          Row({ space: 4 }) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({
                  name: 'plus',
                  iconSize: 19,
                  tintColor: this.dock.dockUploading || this.chat.pendingAttachments.length > 0
                    ? this.dock.theme.brand
                    : this.dock.theme.textSecondary
                })
                if (this.chat.pendingAttachments.length > 0) {
                  Circle()
                    .width(6.5)
                    .height(6.5)
                    .fill(this.dock.theme.brand)
                    .position({ x: 24, y: 7 })
                }
              }
              .width(36)
              .height(36)
            }
            .width(36)
            .height(36)
            .backgroundColor(Color.Transparent)
            .focusOnTouch(false)
            .enabled(this.isChatInputExpanded())
            .scale(this.pressedKey === 'dock_plus' ? { x: 0.86, y: 0.86 } : { x: 1, y: 1 })
            .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
            .accessibilityText('添加附件')
            .onTouch((event: TouchEvent) => {
              this.setPressed('dock_plus', event);
            })
            .onClick(() => {
              this.dock.onPickAttachment();
            })

            // Single persistent live TextInput (unbroken focus across folded stretch & unfolded split pane)
            Row({ space: 4 }) {
              if (this.companion.getPrimaryRunningTicket() !== null && this.chat.draftText.trim().length === 0) {
                Circle()
                  .width(6)
                  .height(6)
                  .fill(this.dock.theme.brand)
              }
              TextInput({
                text: this.chat.draftText,
                placeholder: this.resolveDockPlaceholder()
              })
                .id('nuonuo_dock_text_input')
                .layoutWeight(1)
                .height(40)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.dock.theme.fs(14.5))
                .fontColor(this.dock.theme.textPrimary)
                .placeholderColor(this.session.voiceTranscribing ? this.dock.theme.brand : this.dock.theme.textTertiary)
                .caretColor(this.dock.theme.brand)
                .backgroundColor(Color.Transparent)
                .padding({ left: 2, right: 4, top: 0, bottom: 0 })
                .enterKeyType(EnterKeyType.Send)
                .enabled(this.isChatInputExpanded())
                .focusable(this.isChatInputExpanded())
                .onFocus(() => {
                  this.dock.onInputFocusChange(true);
                })
                .onBlur(() => {
                  this.dock.onInputFocusChange(false);
                })
                .onChange((val: string) => {
                  this.chat.draftText = val;
                })
                .onSubmit(() => {
                  this.dock.onSend();
                })
            }
            .layoutWeight(1)
            .height('100%')
            .alignItems(VerticalAlign.Center)

            // Smooth calm Stop slot (■) matched 1:1 to Mochi's 40x40 concentric circle
            Row() {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({
                  name: 'square',
                  iconSize: 15,
                  tintColor: this.dock.theme.danger
                })
              }
              .id('nuonuo_dock_stop_btn')
              .width(40)
              .height(40)
              .backgroundColor(this.dock.theme.dangerSoft)
              .border({
                width: 0.75,
                color: this.dock.theme.isDark ? '#40F06A77' : '#2AD94657'
              })
              .focusOnTouch(false)
              .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
              .accessibilityText('停止当前回复或任务')
              .enabled(this.isChatInputExpanded() && this.canShowStopInDock())
              .onClick(() => {
                NuonuoMotion.haptic('soft', this.session.reduceMotion);
                this.dock.onStop();
              })
            }
            .width(this.canShowStopInDock() ? 42 : 0)
            .height(40)
            .justifyContent(FlexAlign.End)
            .alignItems(VerticalAlign.Center)
            .opacity(this.canShowStopInDock() ? 1 : 0)
            .clip(true)
            .hitTestBehavior(this.isChatInputExpanded() && this.canShowStopInDock()
              ? HitTestMode.Default
              : HitTestMode.None)
            .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))
          }
          .width('100%')
          .height('100%')
          .padding({ left: 8, right: 54 })
          .alignItems(VerticalAlign.Center)
          .opacity(this.isChatInputExpanded() ? 1 : 0)
          .hitTestBehavior(this.isChatInputExpanded() ? HitTestMode.Default : HitTestMode.None)
          .animation({
            duration: this.session.reduceMotion ? 80 : (this.isChatInputExpanded() ? 190 : 120),
            delay: this.isChatInputExpanded() && !this.session.reduceMotion ? 50 : 0,
            curve: Curve.FastOutSlowIn
          })

          // Right 56vp concentric slot: 40x40 Send ↑ or persistent Mochi (shared across Chat & collapsed orb)
          Stack({ alignContent: Alignment.Center }) {
            if (this.isChatInputExpanded() && this.canSendFromDock()) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({ name: 'arrow_up', iconSize: 18, tintColor: this.dock.theme.onBrand })
              }
              .id('nuonuo_dock_send_btn')
              .width(40)
              .height(40)
              .backgroundColor(this.dock.theme.brand)
              .focusOnTouch(false)
              .scale(this.pressedKey === 'dock_send' ? { x: 0.88, y: 0.88 } : { x: 1, y: 1 })
              .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
              .accessibilityText('发送消息')
              .onTouch((event: TouchEvent) => {
                this.setPressed('dock_send', event);
              })
              .onClick(() => {
                this.dock.onSend();
              })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            } else {
              Stack({ alignContent: Alignment.Center }) {
                Stack({ alignContent: Alignment.Center }) {
                  Stack({ alignContent: Alignment.Center }) {
                    this.renderMigratingMochi(
                      this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockChat : null,
                      'nuonuo_mochi_slot_chat',
                      28
                    );
                    if (this.session.authenticated) {
                      Circle()
                        .width(7)
                        .height(7)
                        .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                        .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                        .strokeWidth(1.5)
                        .position({ x: 22, y: 20 })
                        .opacity(this.resolveSourceMochiOpacity())
                    }
                  }
                  .width(30)
                  .height(28)
                  .scale(this.isChatInputExpanded() ? { x: 1.0, y: 1.0 } : { x: 1.18, y: 1.18 })
                  .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))
                }
                .id('nuonuo_mochi_card_chat')
                .width(this.isChatInputExpanded() ? 40 : 56)
                .height(this.isChatInputExpanded() ? 40 : 56)
                .borderRadius(this.isChatInputExpanded() ? 20 : 28)
                .backgroundColor(this.isChatInputExpanded()
                  ? (this.dock.theme.isDark ? '#12FFFFFF' : '#0A14151A')
                  : Color.Transparent)
                .scale(this.pressedKey === 'dock_mochi' ? { x: 0.92, y: 0.92 } : { x: 1, y: 1 })
                .animation(NuonuoMotion.snappySpring(this.session.reduceMotion))
                .onAreaChange((_oldVal: Area, newVal: Area) => {
                  this.reportAnchorFromArea(newVal, this.isChatInputExpanded() ? 20 : 28);
                })
              }
              .width('100%')
              .height('100%')
              .accessibilityText(this.isChatInputExpanded()
                ? `${this.session.getAssistantName()}，点按或上滑打开伴随页，长按语音输入`
                : `${this.session.getAssistantName()}伴随球，轻点展开，上滑进入伴随页，长按语音输入`)
              .onTouch((event: TouchEvent) => {
                this.handleMochiInteractiveTouch('dock_mochi', event);
              })
              .onClick(() => {
                if (this.shouldIgnoreClickAfterSwipe()) {
                  return;
                }
                if (this.isChatInputExpanded()) {
                  this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
                } else {
                  this.dock.onExpandFromOrb();
                }
              })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }
          }
          .width(56)
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .clip(true)
        .transition(this.buildRowCrossfade())
      }
      }
      .width('100%')
      .height('100%')
      .opacity(this.session.voiceRecording ? 0 : 1)
      .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))

      // Non-unmounting voice waveform overlay (HitTestMode.None preserves Mochi touch capture through release)
      if (this.session.voiceRecording) {
        Row({ space: 8 }) {
          MochiMascot({
            status: MochiStatus.LISTENING,
            orbSize: 28,
            enableGlow: false,
            reduceMotion: this.session.reduceMotion,
            voiceLevel: this.session.voiceLevel,
            themeOverride: this.dock.theme
          })

          Text(`正在收音 ${this.formatDockVoiceTimer()}`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.session.voiceCancelArmed ? this.dock.theme.danger : this.dock.theme.textPrimary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)

          Blank()

          Row({ space: 2.5 }) {
            ForEach(MochiMiniBarHost.DOCK_WAVE_FACTORS, (factor: number, idx: number) => {
              Column()
                .width(2.5)
                .height(this.computeDockWaveHeight(factor))
                .borderRadius(1.25)
                .backgroundColor(this.session.voiceCancelArmed ? this.dock.theme.danger : this.dock.theme.brand)
                .opacity(idx % 2 === 0 ? 0.95 : 0.55)
            }, (_f: number, idx: number) => `dock_wave_${idx}`)
          }
          .height(22)
          .alignItems(VerticalAlign.Center)
        }
        .id('nuonuo_dock_voice_overlay')
        .width('100%')
        .height('100%')
        .padding({ left: 14, right: 14 })
        .alignItems(VerticalAlign.Center)
        .hitTestBehavior(HitTestMode.None)
        .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
      }
    }
    .id('nuonuo_mochi_pill')
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .onTouch((event: TouchEvent) => {
      this.dock.onVoiceTouch(event);
    })
  }
}
