import { common } from '@kit.AbilityKit';
import { AttachmentItem, MochiStatus, TicketItem } from '../../core/api/Models';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { AttachmentPickerHelper } from './AttachmentPickerHelper';

const COMPOSER_INPUT_ID: string = 'nuonuo_composer_textarea';

/**
 * Floating pill composer for unfolded chat, side chats, and folded keyboard-focused input.
 * - No standalone voice mic button: long-press the empty input field to trigger API 26
 *   noise-reduced voice recording (/v1/transcribe) with 9-bar coral waveform & slide-up cancel.
 * - Plus button opens HarmonyOS document/media picker (/v1/uploads).
 */
@ComponentV2
export struct ChatComposerBar {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param conversationId: string;
  @Param placeholder: string = '';
  @Param useSharedDraft: boolean = true;
  @Param autoFocusOnMount: boolean = false;
  @Event onSent: () => void = () => {};
  @Event onInputBlur: () => void = () => {};

  @Local private localInputText: string = '';
  @Local private uploading: boolean = false;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private touchStartY: number = 0;
  private mochiHoldStartX: number = 0;
  private mochiHoldStartY: number = 0;
  private mochiHoldTimerId: number = -1;
  private mountedAtMs: number = 0;

  aboutToDisappear(): void {
    this.clearMochiHoldTimer();
  }

  private clearMochiHoldTimer(): void {
    if (this.mochiHoldTimerId >= 0) {
      clearTimeout(this.mochiHoldTimerId);
      this.mochiHoldTimerId = -1;
    }
  }

  aboutToAppear(): void {
    this.mountedAtMs = Date.now();
    if (this.autoFocusOnMount) {
      setTimeout(() => {
        try {
          this.getUIContext().getFocusController().requestFocus(COMPOSER_INPUT_ID);
        } catch (err) {
          // ignore if unmounted before timer fires
        }
      }, 45);
    }
  }

  private getCurrentText(): string {
    return this.useSharedDraft ? this.chat.draftText : this.localInputText;
  }

  private setCurrentText(val: string): void {
    if (this.useSharedDraft) {
      this.chat.draftText = val;
    } else {
      this.localInputText = val;
    }
  }

  private canSend(): boolean {
    return (this.getCurrentText().trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.uploading && !this.chat.sendingMessage;
  }

  private getEffectiveConversationId(): string {
    return this.conversationId.length > 0
      ? this.conversationId
      : this.session.getMainConversationId();
  }

  private canShowStop(): boolean {
    if (this.canSend() || this.session.voiceRecording) {
      return false;
    }
    const targetId: string = this.getEffectiveConversationId();
    return this.chat.isConversationTyping(targetId) ||
      this.companion.hasRunningTicketForConversation(targetId, this.session.getMainConversationId());
  }

  private resolvePlaceholder(): string {
    if (this.session.voiceTranscribing) {
      return '正在转写语音…';
    }
    const targetId: string = this.getEffectiveConversationId();
    const runningForConv: Array<TicketItem> = this.companion.getRunningTicketsForConversation(
      targetId,
      this.session.getMainConversationId()
    );
    if (runningForConv.length > 0) {
      const title: string = (runningForConv[0].title || runningForConv[0].name || '正在执行任务').trim();
      if (title.length > 0) {
        return `${title}…`;
      }
    }
    if (this.chat.isConversationTyping(targetId)) {
      return '正在回复…';
    }
    return this.placeholder.length > 0 ? this.placeholder : `和${this.session.getAssistantName()}说说…`;
  }

  private handleStop(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    StoreHub.get().stopConversation(this.getEffectiveConversationId()).catch(() => {});
  }

  private async handleSend(): Promise<void> {
    if (!this.canSend()) {
      return;
    }
    const textToSend: string = this.getCurrentText().trim();
    const attachCopy: Array<AttachmentItem> = this.chat.pendingAttachments.slice();
    this.setCurrentText('');
    this.chat.clearPendingAttachments();
    NuonuoMotion.haptic('soft', this.session.reduceMotion);

    try {
      await this.chat.sendMessage(this.conversationId, textToSend, attachCopy);
      this.onSent();
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '发送失败';
      this.session.showSnack(msg, 'danger');
    }
  }

  private async pickAndUploadDocument(): Promise<void> {
    if (this.uploading) {
      return;
    }
    this.uploading = true;
    try {
      const hostCtx = this.getUIContext().getHostContext();
      await AttachmentPickerHelper.pickAndUpload(hostCtx, this.conversationId);
    } finally {
      this.uploading = false;
    }
  }

  private startLongPressVoice(): void {
    if (this.session.voiceRecording || this.session.voiceTranscribing) {
      return;
    }
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (err) {
      // ignore
    }
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    StoreHub.get().startVoiceRecording(abilityCtx).catch(() => {});
  }

  private handleMochiVoiceTriggerTouch(event: TouchEvent): void {
    const point: TouchObject | null = event.changedTouches.length > 0
      ? event.changedTouches[0]
      : (event.touches.length > 0 ? event.touches[0] : null);
    if (point === null) {
      return;
    }
    if (event.type === TouchType.Down) {
      this.clearMochiHoldTimer();
      if (this.session.voiceRecording || this.session.voiceTranscribing) {
        return;
      }
      this.mochiHoldStartX = point.windowX;
      this.mochiHoldStartY = point.windowY;
      this.mochiHoldTimerId = setTimeout(() => {
        this.mochiHoldTimerId = -1;
        this.startLongPressVoice();
      }, 360);
      return;
    }
    if (event.type === TouchType.Move) {
      const dist: number = Math.hypot(point.windowX - this.mochiHoldStartX, point.windowY - this.mochiHoldStartY);
      if (dist >= 9) {
        this.clearMochiHoldTimer();
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.clearMochiHoldTimer();
    }
  }

  private handleComposerTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.touchStartY = event.touches.length > 0 ? event.touches[0].windowY : 0;
      return;
    }
    if (!this.session.voiceRecording) {
      return;
    }
    if (event.type === TouchType.Move) {
      const curY: number = event.touches.length > 0 ? event.touches[0].windowY : this.touchStartY;
      const slideUpPx: number = this.touchStartY - curY;
      StoreHub.get().setVoiceCancelArmed(slideUpPx > 56);
      return;
    }
    if (event.type === TouchType.Up) {
      StoreHub.get().finishVoiceRecordingAndSend(this.conversationId).then((sentText: string) => {
        if (sentText.length > 0) {
          this.onSent();
        }
      }).catch(() => {});
      return;
    }
    if (event.type === TouchType.Cancel) {
      StoreHub.get().cancelVoiceRecording().catch(() => {});
    }
  }

  private static readonly WAVE_FACTORS: Array<number> = [0.42, 0.78, 1.0, 0.65, 0.94, 0.52, 0.85, 0.48, 0.72];

  private formatVoiceTimer(): string {
    const totalSec: number = Math.max(0, Math.floor(this.session.voiceElapsedMs / 1000));
    const mm: string = Math.floor(totalSec / 60).toString().padStart(2, '0');
    const ss: string = (totalSec % 60).toString().padStart(2, '0');
    return `${mm}:${ss}`;
  }

  private computeWaveBarHeight(factor: number): number {
    const level: number = Math.min(1, Math.max(0.22, this.session.voiceLevel));
    return Math.round(5 + level * factor * 13);
  }

  build() {
    Column({ space: 8 }) {
      // Floating voice cancel hint pill while holding input to record
      if (this.session.voiceRecording) {
        Row() {
          Text(this.session.voiceCancelArmed ? '松手取消' : '上滑取消')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textSecondary)
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .backgroundColor(this.session.voiceCancelArmed ? this.theme.dangerSoft : this.theme.topBarButtonBg)
            .borderRadius(14)
            .border({
              width: 0.85,
              color: this.session.voiceCancelArmed ? this.theme.danger : this.theme.hairline
            })
            .shadow(this.theme.cardShadow())
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      }

      // Pending attachment chips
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
          .padding({ left: 4, right: 4 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      // Sleek 48vp air capsule (plus button + native TextArea + Send/Stop/Mochi long-press voice slot)
      Stack({ alignContent: Alignment.Center }) {
        Row({ space: 6 }) {
          // Bare plus attachment button (36x36)
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({
              name: 'plus',
              iconSize: 19,
              tintColor: this.uploading ? this.theme.brand : this.theme.textSecondary
            })
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor(Color.Transparent)
          .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
          .accessibilityText('添加附件')
          .onClick(() => {
            this.pickAndUploadDocument();
          })

          // Input area: pure native TextArea (preserves full long-press text selection & paste menu)
          TextArea({
            text: this.getCurrentText(),
            placeholder: this.resolvePlaceholder()
          })
            .id(COMPOSER_INPUT_ID)
            .layoutWeight(1)
            .constraintSize({ minHeight: 36, maxHeight: 112 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14.5))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.session.voiceTranscribing ? this.theme.brand : this.theme.textTertiary)
            .caretColor(this.theme.brand)
            .backgroundColor(Color.Transparent)
            .padding({ left: 2, right: 8, top: 7, bottom: 7 })
            .onChange((val: string) => {
              this.setCurrentText(val);
            })
            .onBlur(() => {
              if (Date.now() - this.mountedAtMs > 320) {
                this.onInputBlur();
              }
            })

          // Smooth calm Stop slot (■) matched 1:1 to Mochi's 36x36 circle
          Row() {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              LucideIcon({ name: 'square', iconSize: 14, tintColor: this.theme.danger })
            }
            .id('nuonuo_composer_stop_btn')
            .width(36)
            .height(36)
            .backgroundColor(this.theme.dangerSoft)
            .border({
              width: 0.75,
              color: this.theme.isDark ? '#40F06A77' : '#2AD94657'
            })
            .focusOnTouch(false)
            .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
            .accessibilityText('停止当前回复或任务')
            .enabled(this.canShowStop())
            .onClick(() => {
              this.handleStop();
            })
          }
          .width(this.canShowStop() ? 38 : 0)
          .height(36)
          .justifyContent(FlexAlign.End)
          .alignItems(VerticalAlign.Center)
          .opacity(this.canShowStop() ? 1 : 0)
          .clip(true)
          .hitTestBehavior(this.canShowStop() ? HitTestMode.Default : HitTestMode.None)
          .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))

          // Right slot: 36x36 coral Send ↑ when text/attachments ready, else 36x36 Mochi (long-press for voice input)
          Stack({ alignContent: Alignment.Center }) {
            if (this.canSend()) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({ name: 'arrow_up', iconSize: 17, tintColor: this.theme.onBrand })
              }
              .id('nuonuo_composer_send_btn')
              .width(36)
              .height(36)
              .backgroundColor(this.theme.brand)
              .focusOnTouch(false)
              .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
              .accessibilityText('发送消息')
              .onClick(() => {
                this.handleSend();
              })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            } else {
              Stack({ alignContent: Alignment.Center }) {
                MochiMascot({
                  status: this.session.mochiStatus,
                  orbSize: 26,
                  enableGlow: false,
                  reduceMotion: this.session.reduceMotion
                })
              }
              .id('nuonuo_composer_mochi_btn')
              .width(36)
              .height(36)
              .borderRadius(18)
              .backgroundColor(this.theme.isDark ? '#12FFFFFF' : '#0A14151A')
              .accessibilityText(`长按${this.session.getAssistantName()}语音输入`)
              .onTouch((event: TouchEvent) => {
                this.handleMochiVoiceTriggerTouch(event);
              })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }
          }
          .width(36)
          .height(36)
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .opacity(this.session.voiceRecording ? 0 : 1)
        .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))

        if (this.session.voiceRecording) {
          Row({ space: 8 }) {
            MochiMascot({
              status: MochiStatus.LISTENING,
              orbSize: 26,
              enableGlow: false,
              reduceMotion: this.session.reduceMotion,
              voiceLevel: this.session.voiceLevel
            })

            Text(`正在收音 ${this.formatVoiceTimer()}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(13))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textPrimary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)

            Blank()

            Row({ space: 3 }) {
              ForEach(ChatComposerBar.WAVE_FACTORS, (factor: number, idx: number) => {
                Column()
                  .width(3)
                  .height(this.computeWaveBarHeight(factor))
                  .borderRadius(1.5)
                  .backgroundColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand)
                  .opacity(idx % 2 === 0 ? 0.95 : 0.55)
              }, (_f: number, idx: number) => `wave_${idx}`)
            }
            .height(22)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
          .height(36)
          .padding({ left: 10, right: 10 })
          .alignItems(VerticalAlign.Center)
          .hitTestBehavior(HitTestMode.None)
          .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
        }
      }
      .width('100%')
      .padding({ left: 6, right: 7, top: 6, bottom: 6 })
      .backgroundColor(this.theme.topBarButtonBg)
      .borderRadius(24)
      .border({
        width: this.session.voiceRecording ? 1.15 : 0.85,
        color: this.session.voiceRecording
          ? (this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand)
          : this.theme.hairline
      })
      .shadow(this.theme.floatingShadow())
      .onTouch((event: TouchEvent) => {
        this.handleComposerTouch(event);
      })
    }
    .width('100%')
  }
}
