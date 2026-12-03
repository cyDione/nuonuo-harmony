import { common } from '@kit.AbilityKit';
import { AttachmentItem } from '../../core/api/Models';
import { ChatStore } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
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
  @Param placeholder: string = '和糯糯说说…';
  @Param useSharedDraft: boolean = true;
  @Param autoFocusOnMount: boolean = false;
  @Event onSent: () => void = () => {};
  @Event onInputBlur: () => void = () => {};

  @Local private localInputText: string = '';
  @Local private uploading: boolean = false;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private session: SessionStore = StoreHub.get().session;
  private touchStartY: number = 0;
  private mountedAtMs: number = 0;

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

  private async handleSend(): Promise<void> {
    if (!this.canSend()) {
      return;
    }
    const textToSend: string = this.getCurrentText().trim();
    const attachCopy: Array<AttachmentItem> = this.chat.pendingAttachments.slice();
    this.setCurrentText('');
    this.chat.clearPendingAttachments();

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
    if (this.getCurrentText().trim().length > 0) {
      return;
    }
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (err) {
      // ignore
    }
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    StoreHub.get().startVoiceRecording(abilityCtx).catch(() => {});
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

      // Sleek 48vp air capsule (plus button + long-press-to-voice TextArea + send button when non-empty)
      Row({ space: 6 }) {
        if (this.session.voiceRecording) {
          Row({ space: 10 }) {
            LucideIcon({
              name: 'mic',
              iconSize: 16,
              tintColor: this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand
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
          .layoutWeight(1)
          .height(36)
          .padding({ left: 10, right: 10 })
          .alignItems(VerticalAlign.Center)
        } else {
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
          .accessibilityText('添加附件')
          .onClick(() => {
            this.pickAndUploadDocument();
          })

          // Input area: tap to type, long-press when empty to enter voice recording
          TextArea({
            text: this.getCurrentText(),
            placeholder: this.session.voiceTranscribing ? '正在转写语音…' : this.placeholder
          })
            .id(COMPOSER_INPUT_ID)
            .layoutWeight(1)
            .constraintSize({ minHeight: 36, maxHeight: 112 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14.5))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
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
            .parallelGesture(
              LongPressGesture({ repeat: false, duration: 340 })
                .onAction(() => {
                  this.startLongPressVoice();
                })
            )

          // Dynamic send button only when text or attachments are ready (zero mic button)
          if (this.canSend()) {
            Stack({ alignContent: Alignment.Center }) {
              LucideIcon({ name: 'arrow_up', iconSize: 16, tintColor: this.theme.onBrand })
            }
            .width(34)
            .height(34)
            .borderRadius(17)
            .backgroundColor(this.theme.brand)
            .accessibilityText('发送消息')
            .onClick(() => {
              this.handleSend();
            })
          }
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)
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
