import { common } from '@kit.AbilityKit';
import { AttachmentItem, TicketItem } from '../../core/api/Models';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { CHAT_PENDING_MIN_EDGE_PAD_VP } from '../../shared/layout/ChatAttachmentStyle';
import {
  CHAT_VOICE_HOLD_THRESHOLD_MS,
  ChatComposerActionState,
  resolveChatComposerActionState
} from '../../shared/layout/ChatChromePolicy';
import { resolveHdsActionBarBlurStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoTheme
} from '../../shared/theme/NuonuoTheme';
import { AttachmentPickerHelper } from './AttachmentPickerHelper';
import { ChatPendingAttachmentBar } from './ChatPendingAttachmentBar';

const COMPOSER_INPUT_ID: string = 'nuonuo_composer_textarea';

/**
 * Floating pill composer for SideChatPage.
 * - Explicit Lucide mic voice key when draft & attachments are empty (hold to record, slide up to cancel, release to transcribe & send).
 * - Switches cleanly to Send ↑ when text or attachments are ready; retains calm Stop ■ while generating.
 * - Zero Mochi mascot graphics inside the input or recording overlay.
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
  private mochiVoiceTriggered: boolean = false;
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

  private isConversationBusy(): boolean {
    const targetId: string = this.getEffectiveConversationId();
    return this.chat.isConversationTyping(targetId) ||
      this.companion.hasRunningTicketForConversation(targetId, this.session.getMainConversationId());
  }

  private resolveActionState(): ChatComposerActionState {
    return resolveChatComposerActionState(
      this.getCurrentText(),
      this.chat.pendingAttachments.length,
      this.uploading,
      this.chat.sendingMessage,
      this.session.voiceRecording,
      this.isConversationBusy()
    );
  }

  private canSend(): boolean {
    return this.resolveActionState().rightAction === 'send';
  }

  private getEffectiveConversationId(): string {
    return this.conversationId.length > 0
      ? this.conversationId
      : this.session.getMainConversationId();
  }

  private canShowStop(): boolean {
    return this.resolveActionState().showStop;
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

  private async pickAndUploadMedia(): Promise<void> {
    if (this.uploading) {
      return;
    }
    this.uploading = true;
    try {
      const hostCtx = this.getUIContext().getHostContext();
      await AttachmentPickerHelper.pickAndUploadMedia(hostCtx, this.conversationId);
    } finally {
      this.uploading = false;
    }
  }

  @Builder
  private renderAttachMenuRow(iconName: string, title: string) {
    Row({ space: 10 }) {
      LucideIcon({ name: iconName, iconSize: 18, tintColor: this.theme.textPrimary })
      Text(title)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(15))
        .fontColor(this.theme.textPrimary)
    }
    .padding({ left: 12, right: 18, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderAttachMenu() {
    Menu() {
      MenuItem(this.renderAttachMenuRow('image', '图片与视频'))
        .onClick(() => {
          this.pickAndUploadMedia();
        })
      MenuItem(this.renderAttachMenuRow('file_text', '文件'))
        .onClick(() => {
          this.pickAndUploadDocument();
        })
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

  private handleMicVoiceTriggerTouch(event: TouchEvent): void {
    const point: TouchObject | null = event.changedTouches.length > 0
      ? event.changedTouches[0]
      : (event.touches.length > 0 ? event.touches[0] : null);
    if (point === null) {
      return;
    }
    if (event.type === TouchType.Down) {
      this.clearMochiHoldTimer();
      this.mochiVoiceTriggered = false;
      if (this.session.voiceRecording || this.session.voiceTranscribing) {
        return;
      }
      this.mochiHoldStartX = point.windowX;
      this.mochiHoldStartY = point.windowY;
      this.mochiHoldTimerId = setTimeout(() => {
        this.mochiHoldTimerId = -1;
        this.mochiVoiceTriggered = true;
        this.startLongPressVoice();
      }, CHAT_VOICE_HOLD_THRESHOLD_MS);
      return;
    }
    if (event.type === TouchType.Move) {
      const dist: number = Math.hypot(point.windowX - this.mochiHoldStartX, point.windowY - this.mochiHoldStartY);
      if (dist >= 16) {
        this.clearMochiHoldTimer();
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.clearMochiHoldTimer();
    }
  }

  private handleComposerTouch(event: TouchEvent): void {
    const point: TouchObject | null = event.touches.length > 0
      ? event.touches[0]
      : (event.changedTouches.length > 0 ? event.changedTouches[0] : null);
    if (event.type === TouchType.Down) {
      this.touchStartY = point !== null ? point.windowY : 0;
      return;
    }
    if (!this.session.voiceRecording) {
      return;
    }
    if (event.type === TouchType.Move) {
      const curY: number = point !== null ? point.windowY : this.touchStartY;
      const slideUpVp: number = this.touchStartY - curY;
      const wasArmed: boolean = this.session.voiceCancelArmed;
      const nextArmed: boolean = slideUpVp > 52;
      if (!wasArmed && nextArmed) {
        NuonuoMotion.haptic('warning', this.session.reduceMotion);
      }
      StoreHub.get().setVoiceCancelArmed(nextArmed);
      return;
    }
    if (event.type === TouchType.Up) {
      StoreHub.get().finishVoiceRecordingAndSend(this.getEffectiveConversationId()).then((sentText: string) => {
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
    Column({ space: 0 }) {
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
        .margin({ bottom: 8 })
      }

      // Pending attachment chips (shared component with unclipped top/bottom/end shadow clearance)
      if (this.chat.pendingAttachments.length > 0) {
        ChatPendingAttachmentBar({
          items: this.chat.pendingAttachments,
          stripId: 'nuonuo_side_pending_att_strip',
          horizontalEdgePadding: CHAT_PENDING_MIN_EDGE_PAD_VP,
          onRemove: (attachmentId: string) => {
            this.chat.removePendingAttachment(attachmentId, true);
          }
        })
      }

      // Sleek 48vp air capsule (plus button + native TextArea + Send/Stop/Mic long-press voice slot)
      Stack({ alignContent: Alignment.Center }) {
        Row({ space: 6 }) {
          // Bare plus attachment button (36x36) with native menu choosing Photo/Video vs File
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
          .accessibilityText('添加图片或文件')
          .bindMenu(this.renderAttachMenu(), { offset: { x: 0, y: -12 } })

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
            .keyboardAppearance(this.theme.isDark ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE)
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

          // Right slot: 36x36 brand Send ↑ when text/attachments ready, else explicit 36x36 Mic voice key
          Stack({ alignContent: Alignment.Center }) {
            if (this.canSend()) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                LucideIcon({ name: 'arrow_up', iconSize: 17, tintColor: this.theme.onBrand })
              }
              .id('nuonuo_composer_send_btn')
              .width(36)
              .height(36)
              .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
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
                LucideIcon({
                  name: 'mic',
                  iconSize: 17,
                  tintColor: this.session.voiceTranscribing ? this.theme.brand : this.theme.textPrimary
                })
              }
              .id('nuonuo_composer_mic_btn')
              .width(36)
              .height(36)
              .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
              .borderRadius(18)
              .backgroundColor(this.session.voiceTranscribing
                ? this.theme.brandSoft
                : (this.theme.isDark ? '#1FFFFFFF' : '#1214151A'))
              .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
              .accessibilityText('按住麦克风说话，上滑取消')
              .onTouch((event: TouchEvent) => {
                this.handleMicVoiceTriggerTouch(event);
              })
              .onClick(() => {
                if (this.mochiVoiceTriggered || this.session.voiceRecording || this.session.voiceTranscribing) {
                  this.mochiVoiceTriggered = false;
                  return;
                }
                this.session.showSnack('按住麦克风说话，上滑取消', 'neutral');
              })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }
          }
          .width(36)
          .height(36)
          .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)
        .opacity(this.session.voiceRecording ? 0 : 1)
        .animation(NuonuoMotion.activityFlowCurve(this.session.reduceMotion))

        if (this.session.voiceRecording) {
          Row({ space: 8 }) {
            Stack({ alignContent: Alignment.Center }) {
              LucideIcon({
                name: 'mic',
                iconSize: 14,
                tintColor: this.session.voiceCancelArmed ? this.theme.danger : this.theme.brand
              })
            }
            .width(26)
            .height(26)
            .borderRadius(13)
            .backgroundColor(this.session.voiceCancelArmed ? this.theme.dangerSoft : this.theme.brandSoft)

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
      .backgroundColor(this.theme.glassTint)
      .backgroundBlurStyle(resolveHdsActionBarBlurStyle(this.session.hdsMaterialTier))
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
