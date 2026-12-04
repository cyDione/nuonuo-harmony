import { curves } from '@kit.ArkUI';
import { ActivityTimeline } from '../../core/api/ActivityTimeline';
import { CompanionSheetTab, RootTab, TicketItem } from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { MiniBarMode, SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { NuonuoFont, NuonuoPalette, NuonuoTheme } from '../../shared/theme/NuonuoTheme';

export const COMPANION_GEOMETRY_ID: string = 'nuonuo_companion_morph';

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

  public onPickAttachment: () => void = () => {};
  public onSend: () => void = () => {};
  public onStartVoice: () => void = () => {};
  public onVoiceTouch: (event: TouchEvent) => void = () => {};
  public onOpenCompanion: (tab: CompanionSheetTab) => void = () => {};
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

  private static readonly DOCK_WAVE_FACTORS: Array<number> = [0.42, 0.78, 1.0, 0.65, 0.94, 0.52, 0.85, 0.48, 0.72];

  private isChatTabActive(): boolean {
    return this.dock.currentTabIndex === (RootTab.CHAT as number);
  }

  private canSendFromDock(): boolean {
    return (this.chat.draftText.trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.dock.dockUploading && !this.chat.sendingMessage;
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
          MochiMascot({
            status: this.session.mochiStatus,
            orbSize: 34,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })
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
        .transition(this.buildRowCrossfade())
        .onClick(() => {
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              }
            })
        )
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

          // Right slot: coral Send ↑ when text/attachments ready, else live Mochi -> Companion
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
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  MochiMascot({
                    status: this.session.mochiStatus,
                    orbSize: 28,
                    enableGlow: true,
                    reduceMotion: this.session.reduceMotion
                  })
                  if (this.session.authenticated) {
                    Circle()
                      .width(7)
                      .height(7)
                      .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                      .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                      .strokeWidth(1.5)
                      .margin({ right: 0, bottom: 1 })
                  }
                }
                .width(30)
                .height(28)
              }
              .width(40)
              .height(40)
              .backgroundColor(this.dock.theme.isDark ? '#12FFFFFF' : '#0A14151A')
              .scale(this.pressedKey === 'dock_mochi' ? { x: 0.88, y: 0.88 } : { x: 1, y: 1 })
              .animation({ curve: curves.springMotion(0.28, 0.80) })
              .accessibilityText('糯糯伴随页')
              .onTouch((event: TouchEvent) => {
                this.setPressed('dock_mochi', event);
              })
              .onClick(() => {
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              })
              .gesture(
                PanGesture({ direction: PanDirection.Up, distance: 10 })
                  .onActionEnd((event: GestureEvent) => {
                    if (event.offsetY <= -20 || event.velocityY <= -400) {
                      this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
                    }
                  })
              )
              .transition(
                TransitionEffect.OPACITY
                  .combine(TransitionEffect.scale({ x: 0.72, y: 0.72 }))
                  .animation({ curve: curves.springMotion(0.28, 0.82) })
              )
            }
          }
          .width(40)
          .height(40)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 8, right: 8 })
        .alignItems(VerticalAlign.Center)
        .transition(this.buildRowCrossfade())
      } else if (this.dock.miniBarExpandedVisual && this.companion.getPrimaryRunningTicket() !== null) {
        // Expanded HDS miniBar showing live background task progress
        Row({ space: 10 }) {
          MochiMascot({
            status: this.session.mochiStatus,
            orbSize: 34,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })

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
        .transition(this.buildRowCrossfade())
        .accessibilityText('正在执行后台任务，再点或上滑展开糯糯伴随页')
        .onTouch((event: TouchEvent) => {
          this.setPressed('dock_task', event);
        })
        .onClick(() => {
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      } else if (this.dock.miniBarExpandedVisual) {
        // Expanded HDS miniBar (unfolded non-chat tabs idle): mood + latest activity + chevron_up
        Row({ space: 10 }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 32,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
            if (this.session.authenticated) {
              Circle()
                .width(7)
                .height(7)
                .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .margin({ right: 1, bottom: 2 })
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
        .transition(this.buildRowCrossfade())
        .accessibilityText('再点或上滑展开糯糯伴随页')
        .onTouch((event: TouchEvent) => {
          this.setPressed('dock_idle', event);
        })
        .onClick(() => {
          this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 10 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -20 || event.velocityY <= -400) {
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      } else {
        // Collapsed HDS miniBar orb (< 600vp): inherits native HDS glass circle seamlessly
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.BottomEnd }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 34,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
            if (this.session.authenticated) {
              Circle()
                .width(7.5)
                .height(7.5)
                .fill(this.session.online ? this.dock.theme.onlineDot : this.dock.theme.warning)
                .stroke(this.dock.theme.isDark ? '#1D1E22' : '#F4F6FA')
                .strokeWidth(1.5)
                .margin({ right: 0, bottom: 2 })
            }
          }
          .width(36)
          .height(34)
        }
        .width('100%')
        .height('100%')
        .scale(this.pressedKey === 'dock_orb' ? { x: 0.88, y: 0.88 } : { x: 1, y: 1 })
        .animation({ curve: curves.springMotion(0.28, 0.80) })
        .accessibilityText('糯糯伴随球，轻点展开，上滑进入糯糯伴随页')
        .onTouch((event: TouchEvent) => {
          this.setPressed('dock_orb', event);
        })
        .onClick(() => {
          this.dock.onExpandFromOrb();
        })
        .gesture(
          PanGesture({ direction: PanDirection.Up, distance: 12 })
            .onActionEnd((event: GestureEvent) => {
              if (event.offsetY <= -24 || event.velocityY <= -420) {
                this.dock.onOpenCompanion(CompanionSheetTab.ACTIVITY);
              }
            })
        )
      }
    }
    .id('nuonuo_mochi_pill')
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent)
    .onTouch((event: TouchEvent) => {
      this.dock.onVoiceTouch(event);
    })
    .geometryTransition(COMPANION_GEOMETRY_ID, { follow: true })
    .transition(TransitionEffect.OPACITY)
  }
}
