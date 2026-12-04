import { curves } from '@kit.ArkUI';
import { ActivityTimeline } from '../../core/api/ActivityTimeline';
import { CompanionSheetTab, ConversationItem, RootTab, TicketItem } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { WindowUtil } from '../../shared/layout/WindowUtil';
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
      return TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut });
    }
    const dir: number = this.state.tabTransitionDir;
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: dir * 16 }))
        .animation({ duration: 210, delay: 45, curve: Curve.FastOutSlowIn }),
      TransitionEffect.OPACITY
        .combine(TransitionEffect.translate({ x: -dir * 10 }))
        .animation({ duration: 95, curve: Curve.EaseIn })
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
            .animation({ curve: curves.springMotion(0.28, 0.80) })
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
          .animation({ curve: curves.springMotion(0.28, 0.80) })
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
  @Param @Require selectedIndex: number;
  @Param @Require label: string;
  @Param @Require iconName: string;
  @Param @Require theme: NuonuoPalette;

  private isSelected(): boolean {
    return this.selectedIndex === this.index;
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
          .fontWeight(this.isSelected() ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.isSelected() ? this.theme.dockActive : this.theme.textTertiary)
          .animation({ duration: 200, curve: Curve.FastOutSlowIn })
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .opacity(this.isSelected() ? 1 : 0.56)
      .scale(this.isSelected() ? { x: 1.04, y: 1.04 } : { x: 1.0, y: 1.0 })
      .animation({ curve: curves.springMotion(0.28, 0.78) })
    }
    .height(52)
    .width('100%')
    .stateStyles({
      normal: {
        .scale({ x: 1.0, y: 1.0 })
      },
      pressed: {
        .scale({ x: 0.90, y: 0.90 })
      }
    })
    .animation({ curve: curves.springMotion(0.26, 0.78) })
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

  private static readonly DOCK_WAVE_FACTORS: Array<number> = [0.42, 0.78, 1.0, 0.65, 0.94, 0.52, 0.85, 0.48, 0.72];

  private isChatTabActive(): boolean {
    return this.dock.currentTabIndex === (RootTab.CHAT as number);
  }

  private canSendFromDock(): boolean {
    return (this.chat.draftText.trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.dock.dockUploading && !this.chat.sendingMessage;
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
      const orbW: number = 40;
      const orbH: number = 40;
      this.dock.onUpdateMochiAnchor({
        x: winX + (areaW - orbW) / 2,
        y: winY + (areaH - orbH) / 2,
        width: orbW,
        height: orbH,
        radius: 20,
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
   * True 1:1 finger-tracking interactive morph drag handler for Mochi orb / status pill.
   * - TRACK phase (pointer down): maps finger upward displacement 1:1 to Companion morph progress.
   * - RELEASE phase (pointer up/cancel): hands off to velocity-seeded HarmonyOS spring physics.
   */
  private handleMochiInteractiveTouch(key: string, event: TouchEvent): void {
    if (this.session.voiceRecording) {
      this.mochiDragActive = false;
      this.mochiDragCommitted = false;
      return;
    }
    const point: TouchObject | null = event.changedTouches.length > 0
      ? event.changedTouches[0]
      : (event.touches.length > 0 ? event.touches[0] : null);
    if (point === null) {
      return;
    }
    const now: number = Date.now();
    if (event.type === TouchType.Down) {
      this.setPressed(key, event);
      this.reportAnchorFromTouch(key, event, point);
      this.mochiDragStartX = point.windowX;
      this.mochiDragStartY = point.windowY;
      this.mochiDragLastY = point.windowY;
      this.mochiDragLastTs = now;
      this.mochiDragVelocityUp = 0;
      this.mochiDragActive = true;
      this.mochiDragCommitted = false;
      return;
    }
    if (!this.mochiDragActive) {
      this.setPressed(key, event);
      return;
    }
    const dyUp: number = this.mochiDragStartY - point.windowY;
    const dxAbs: number = Math.abs(point.windowX - this.mochiDragStartX);
    const dtMs: number = Math.max(4, now - this.mochiDragLastTs);
    if (event.type === TouchType.Move) {
      const instVel: number = ((this.mochiDragLastY - point.windowY) / dtMs) * 1000;
      this.mochiDragVelocityUp = this.mochiDragVelocityUp * 0.4 + instVel * 0.6;
      this.mochiDragLastY = point.windowY;
      this.mochiDragLastTs = now;

      if (!this.mochiDragCommitted && dyUp >= 4 && dyUp >= dxAbs * 1.05) {
        this.mochiDragCommitted = true;
        this.pressedKey = '';
        this.dock.onCompanionDragStart(CompanionSheetTab.ACTIVITY);
      }
      if (this.mochiDragCommitted) {
        this.dock.onCompanionDragMove(Math.max(0, dyUp - 4));
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.setPressed(key, event);
      if (this.mochiDragCommitted) {
        this.lastMochiSwipeOpenMs = now;
        this.dock.onCompanionDragEnd(Math.max(0, dyUp - 4), this.mochiDragVelocityUp);
      }
      this.mochiDragActive = false;
      this.mochiDragCommitted = false;
    }
  }

  private shouldIgnoreClickAfterSwipe(): boolean {
    return (Date.now() - this.lastMochiSwipeOpenMs) < 380;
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
    if (this.session.reduceMotion) {
      return TransitionEffect.OPACITY.animation({ duration: 140, curve: Curve.EaseOut });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
        .animation({ duration: 220, curve: Curve.FastOutSlowIn }),
      TransitionEffect.OPACITY
        .animation({ duration: 110, curve: Curve.EaseIn })
    );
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
      if (this.session.voiceRecording) {
        // Live API 26 noise-reduced voice recording state triggered by long-pressing input zone
        Row({ space: 8 }) {
          LucideIcon({
            name: 'mic',
            iconSize: 16,
            tintColor: this.session.voiceCancelArmed ? this.dock.theme.danger : this.dock.theme.brand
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
        .width('100%')
        .height('100%')
        .padding({ left: 14, right: 14 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildRowCrossfade())
      } else if (this.session.miniBarMode === MiniBarMode.TTS) {
        Row({ space: 10 }) {
          this.renderMigratingMochi(
            this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockTts : null,
            'nuonuo_mochi_slot_tts',
            34
          );
          Text('糯糯正在朗读…')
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
        .animation({ curve: curves.springMotion(0.28, 0.80) })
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
      } else if (this.dock.miniBarExpandedVisual && this.isChatTabActive()) {
        // Unified Option A native HDS glass chat+Mochi capsule (both folded and unfolded)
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
          .scale(this.pressedKey === 'dock_plus' ? { x: 0.86, y: 0.86 } : { x: 1, y: 1 })
          .animation({ curve: curves.springMotion(0.28, 0.80) })
          .accessibilityText('添加附件')
          .onTouch((event: TouchEvent) => {
            this.setPressed('dock_plus', event);
          })
          .onClick(() => {
            this.dock.onPickAttachment();
          })

          // Live inline TextInput directly inside native HDS glass miniBar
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
              .onChange((val: string) => {
                this.chat.draftText = val;
              })
              .onSubmit(() => {
                this.dock.onSend();
              })
              .parallelGesture(
                LongPressGesture({ repeat: false, duration: 340 })
                  .onAction(() => {
                    this.dock.onStartVoice();
                  })
              )
          }
          .layoutWeight(1)
          .height('100%')
          .alignItems(VerticalAlign.Center)

          // Right slot: coral Send ↑ when text/attachments ready, else live Mochi -> Companion (tap or swipe up)
          Stack({ alignContent: Alignment.Center }) {
            if (this.canSendFromDock()) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({ name: 'arrow_up', iconSize: 17, tintColor: this.dock.theme.onBrand })
              }
              .width(38)
              .height(38)
              .backgroundColor(this.dock.theme.brand)
              .scale(this.pressedKey === 'dock_send' ? { x: 0.88, y: 0.88 } : { x: 1, y: 1 })
              .animation({ curve: curves.springMotion(0.28, 0.80) })
              .accessibilityText('发送消息')
              .onTouch((event: TouchEvent) => {
                this.setPressed('dock_send', event);
              })
              .onClick(() => {
                this.dock.onSend();
              })
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.scale({ x: 0.72, y: 0.72 }))
                  .animation({ curve: curves.springMotion(0.28, 0.82) })
              )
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
                }
                .id('nuonuo_mochi_card_chat')
                .width(40)
                .height(40)
                .borderRadius(20)
                .backgroundColor(this.dock.theme.isDark ? '#12FFFFFF' : '#0A14151A')
                .scale(this.pressedKey === 'dock_mochi' ? { x: 0.92, y: 0.92 } : { x: 1, y: 1 })
                .animation({ curve: curves.springMotion(0.26, 0.82) })
                .onAreaChange((_oldVal: Area, newVal: Area) => {
                  this.reportAnchorFromArea(newVal, 20);
                })
              }
              .width(46)
              .height('100%')
              .accessibilityText('糯糯伴随页，点按或上滑打开')
              .onTouch((event: TouchEvent) => {
                this.handleMochiInteractiveTouch('dock_mochi', event);
              })
              .onClick(() => {
                if (this.shouldIgnoreClickAfterSwipe()) {
                  return;
                }
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              })
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.scale({ x: 0.72, y: 0.72 }))
                  .animation({ curve: curves.springMotion(0.28, 0.82) })
              )
            }
          }
          .width(46)
          .height('100%')
        }
        .width('100%')
        .height('100%')
        .padding({ left: 8, right: 6 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildRowCrossfade())
      } else if (this.dock.miniBarExpandedVisual && this.companion.getPrimaryRunningTicket() !== null) {
        // Expanded HDS miniBar showing live background task progress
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
        .animation({ curve: curves.springMotion(0.28, 0.80) })
        .opacity(this.resolveSourceMochiOpacity())
        .transition(this.buildRowCrossfade())
        .accessibilityText('正在执行后台任务，再点或上滑展开糯糯伴随页')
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
      } else if (this.dock.miniBarExpandedVisual) {
        // Expanded HDS miniBar (unfolded non-chat tabs idle): mood + latest activity + chevron_up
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
        .animation({ curve: curves.springMotion(0.28, 0.80) })
        .opacity(this.resolveSourceMochiOpacity())
        .transition(this.buildRowCrossfade())
        .accessibilityText('再点或上滑展开糯糯伴随页')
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
        // Collapsed HDS miniBar orb (< 600vp): tap expands orb, swipe up opens Companion directly
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Center }) {
            this.renderMigratingMochi(
              this.dock.mochiBridge !== null ? this.dock.mochiBridge.dockOrb : null,
              'nuonuo_mochi_slot_orb',
              34
            );
            if (this.session.authenticated) {
              Circle()
                .width(7.5)
                .height(7.5)
                .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .position({ x: 27, y: 24 })
                .opacity(this.resolveSourceMochiOpacity())
            }
          }
          .width(36)
          .height(34)
        }
        .width('100%')
        .height('100%')
        .scale(this.pressedKey === 'dock_orb' ? { x: 0.92, y: 0.92 } : { x: 1, y: 1 })
        .animation({ curve: curves.springMotion(0.26, 0.82) })
        .accessibilityText('糯糯伴随球，轻点展开，上滑进入糯糯伴随页')
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          this.reportAnchorFromArea(newVal, 28);
        })
        .onTouch((event: TouchEvent) => {
          this.handleMochiInteractiveTouch('dock_orb', event);
        })
        .onClick(() => {
          if (this.shouldIgnoreClickAfterSwipe()) {
            return;
          }
          this.dock.onExpandFromOrb();
        })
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
