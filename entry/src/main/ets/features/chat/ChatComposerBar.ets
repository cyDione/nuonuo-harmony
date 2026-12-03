import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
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
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Floating pill composer sitting cleanly above the 3-tab HdsTabs dock.
 * Supports multi-line text, document attachment upload (/v1/uploads),
 * and press-and-hold API 26 noise-reduced voice recording (/v1/transcribe).
 */
@ComponentV2
export struct ChatComposerBar {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param conversationId: string;
  @Param placeholder: string = '和糯糯说说…';
  @Event onSent: () => void = () => {};

  @Local private inputText: string = '';
  @Local private uploading: boolean = false;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private session: SessionStore = StoreHub.get().session;
  private touchStartY: number = 0;

  private canSend(): boolean {
    return (this.inputText.trim().length > 0 || this.chat.pendingAttachments.length > 0) &&
      !this.uploading && !this.chat.sendingMessage;
  }

  private async handleSend(): Promise<void> {
    if (!this.canSend()) {
      return;
    }
    const textToSend: string = this.inputText.trim();
    const attachCopy: Array<AttachmentItem> = this.chat.pendingAttachments.slice();
    this.inputText = '';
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
    const hostCtx = this.getUIContext().getHostContext();
    if (hostCtx === undefined) {
      return;
    }
    try {
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(hostCtx);
      const selectOpts: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      selectOpts.maxSelectNumber = 1;
      const uris: Array<string> = await docPicker.select(selectOpts);
      if (uris.length === 0) {
        return;
      }
      const uri: string = uris[0];
      const fileName: string = ChatComposerBar.extractFileName(uri);
      this.uploading = true;
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        const maxSize: number = 25 * 1024 * 1024;
        if (stat.size <= 0 || stat.size > maxSize) {
          this.session.showSnack('文件大小须在 25MB 以内', 'warning');
          return;
        }
        const buf: ArrayBuffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buf);
        const mime: string = FormatUtil.guessMime(fileName);
        const uploaded: AttachmentItem = await StoreHub.get().client.uploadFile(
          fileName,
          mime,
          new Uint8Array(buf),
          this.conversationId
        );
        this.chat.addPendingAttachment(uploaded);
        this.session.showSnack(`已添加附件 ${uploaded.name}`, 'neutral');
      } finally {
        fileIo.closeSync(file.fd);
      }
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '附件上传失败';
      this.session.showSnack(msg, 'warning');
    } finally {
      this.uploading = false;
    }
  }

  private handleVoiceTouch(event: TouchEvent): void {
    const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (event.type === TouchType.Down) {
      this.touchStartY = event.touches.length > 0 ? event.touches[0].windowY : 0;
      StoreHub.get().startVoiceRecording(abilityCtx).catch(() => {});
      return;
    }
    if (event.type === TouchType.Move && this.session.voiceRecording) {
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

  private static extractFileName(uri: string): string {
    const clean: string = uri.split('?')[0];
    const idx: number = clean.lastIndexOf('/');
    const raw: string = idx >= 0 && idx < clean.length - 1 ? clean.substring(idx + 1) : 'attachment.bin';
    try {
      return decodeURIComponent(raw);
    } catch (err) {
      return raw;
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
      // Figma 03_Chat_OLED floating voice gesture hint pill while holding mic
      if (this.session.voiceRecording) {
        Row() {
          Text(this.session.voiceCancelArmed ? '松手取消本次语音' : '↑ 上滑取消 · 松手直发')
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
        .justifyContent(FlexAlign.End)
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

      // Main floating composer pill (Figma v27 sleek 48vp air capsule + live coral waveform while recording)
      Row({ space: 6 }) {
        if (this.session.voiceRecording) {
          Row({ space: 10 }) {
            Text(`降噪收音 ${this.formatVoiceTimer()}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(13))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.session.voiceCancelArmed ? this.theme.danger : this.theme.textPrimary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)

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
          .padding({ left: 10, right: 6 })
          .alignItems(VerticalAlign.Center)
        } else {
          // Bare plus attachment button (36x36 invisible touch target matching Figma)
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

          // Input area
          TextArea({
            text: this.inputText,
            placeholder: this.session.voiceTranscribing ? '正在转写语音…' : this.placeholder
          })
            .layoutWeight(1)
            .constraintSize({ minHeight: 36, maxHeight: 112 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14.5))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
            .backgroundColor(Color.Transparent)
            .padding({ left: 2, right: 4, top: 7, bottom: 7 })
            .onChange((val: string) => {
              this.inputText = val;
            })
        }

        // Dynamic send OR press-and-hold noise-reduced voice button (Figma 34x34 compact circle)
        if (this.canSend() && !this.session.voiceRecording) {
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
        } else {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({
              name: 'mic',
              iconSize: 18,
              tintColor: this.session.voiceRecording ? this.theme.onBrand : this.theme.textSecondary
            })
          }
          .width(34)
          .height(34)
          .borderRadius(17)
          .backgroundColor(this.session.voiceRecording
            ? (this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand)
            : Color.Transparent)
          .accessibilityText('按住说话')
          .onTouch((event: TouchEvent) => {
            this.handleVoiceTouch(event);
          })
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
    }
    .width('100%')
  }
}
