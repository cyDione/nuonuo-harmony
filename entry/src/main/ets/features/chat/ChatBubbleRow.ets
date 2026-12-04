import { pasteboard } from '@kit.BasicServicesKit';
import { AttachmentItem, NuonuoSurface } from '../../core/api/Models';
import { ObservableMessage } from '../../core/store/ChatStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MarkdownTextView } from '../../shared/components/MarkdownTextView';
import { SurfaceCard } from '../../shared/components/SurfaceCard';
import { SurfaceDataMap } from '../../shared/surface/SurfaceEvaluator';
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
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Bidirectional IM light-bubble message row (@ReusableV2 for LazyColumnLayout pool).
 * - User: right-aligned cool porcelain (#EFF1F5 / #1B1C20) pill-tailed bubble.
 * - Assistant: left-aligned pure porcelain (#FFFFFF / #111214) hairline bubble with consecutive header merging.
 * - Nuonuo Surface v1 cards render flat/unbubbled directly below assistant text.
 * - ZERO tool-call noise inside chat stream.
 */
@ReusableV2
@ComponentV2
export struct ChatBubbleRow {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param message: ObservableMessage;
  @Param mergeHeader: boolean = false;
  @Param showTimeDivider: boolean = false;
  @Param assistantName: string = '糯糯';
  @Param animateEntrance: boolean = false;
  @Event onRetryFailed: (localMessageId: string) => void = () => {};
  @Event onRegenerate: (messageId: string) => void = () => {};
  @Event onRecall: (messageId: string) => void = () => {};

  @Local private submittingSurface: boolean = false;
  private readonly session: SessionStore = StoreHub.get().session;

  private isUser(): boolean {
    return this.message.role === 'user';
  }

  private isSystemNotice(): boolean {
    return this.message.role === 'system' || this.message.role === 'event';
  }

  private isPlayingTts(): boolean {
    return this.session.ttsPlayingMessageId.length > 0 &&
      this.session.ttsPlayingMessageId === this.message.id;
  }

  private copyMessageText(): void {
    const body: string = this.message.content.trim();
    if (body.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      const sysBoard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      sysBoard.setData(data).then(() => {
        this.session.showSnack('已复制到剪贴板', 'neutral');
      }).catch(() => {});
    } catch (err) {
      // ignore clipboard errors
    }
  }

  private toggleTts(): void {
    const ctx = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    StoreHub.get().playMessageTts(ctx, this.message.id, this.message.content).catch(() => {});
  }

  private async handleSurfaceSubmit(surfaceId: string, actionId: string, values: SurfaceDataMap): Promise<void> {
    if (this.submittingSurface) {
      return;
    }
    this.submittingSurface = true;
    try {
      await StoreHub.get().submitSurfaceAction(surfaceId, actionId, values);
      this.session.showSnack('已提交你的选择', 'success');
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '提交失败，请重试';
      this.session.showSnack(msg, 'danger');
    } finally {
      this.submittingSurface = false;
    }
  }

  @Builder
  private renderUserMenu() {
    Menu() {
      MenuItem({ content: '复制' })
        .onClick(() => {
          this.copyMessageText();
        })
      if (!this.message.id.startsWith('local_') && !this.message.sendFailed) {
        MenuItem({ content: '撤回' })
          .onClick(() => {
            this.onRecall(this.message.id);
          })
      }
    }
  }

  @Builder
  private renderAssistantMenu() {
    Menu() {
      MenuItem({ content: '复制' })
        .onClick(() => {
          this.copyMessageText();
        })
      MenuItem({ content: this.isPlayingTts() ? '停止朗读' : '朗读' })
        .onClick(() => {
          this.toggleTts();
        })
      if (!this.message.streaming && !this.message.id.startsWith('stream_')) {
        MenuItem({ content: '重写' })
          .onClick(() => {
            this.onRegenerate(this.message.id);
          })
        MenuItem({ content: '撤回' })
          .onClick(() => {
            this.onRecall(this.message.id);
          })
      }
    }
  }

  @Builder
  private renderAttachments(items: Array<AttachmentItem>) {
    if (items.length > 0) {
      Flex({ wrap: FlexWrap.Wrap, justifyContent: this.isUser() ? FlexAlign.End : FlexAlign.Start }) {
        ForEach(items, (att: AttachmentItem) => {
          Row({ space: 6 }) {
            LucideIcon({ name: 'file_text', iconSize: 13, tintColor: this.theme.textSecondary })
            Text(att.name)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 160 })
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.SM)
          .border({ width: 0.65, color: this.theme.hairline })
          .margin({ right: 6, bottom: 6 })
          .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
        }, (att: AttachmentItem) => att.id)
      }
      .width('100%')
    }
  }

  private formatTimeDivider(ts: number): string {
    if (ts <= 0) {
      return '';
    }
    const d: Date = new Date(ts);
    const now: Date = new Date();
    const hh: string = d.getHours().toString().padStart(2, '0');
    const mm: string = d.getMinutes().toString().padStart(2, '0');
    const sameDay: boolean = d.getFullYear() === now.getFullYear() &&
      d.getMonth() === now.getMonth() && d.getDate() === now.getDate();
    if (sameDay) {
      return `今天 · ${hh}:${mm}`;
    }
    const yest: Date = new Date(now.getTime() - 86400000);
    const isYesterday: boolean = d.getFullYear() === yest.getFullYear() &&
      d.getMonth() === yest.getMonth() && d.getDate() === yest.getDate();
    if (isYesterday) {
      return `昨天 · ${hh}:${mm}`;
    }
    const mo: string = (d.getMonth() + 1).toString().padStart(2, '0');
    const da: string = d.getDate().toString().padStart(2, '0');
    return `${mo}-${da} · ${hh}:${mm}`;
  }

  private formatBubbleClock(ts: number): string {
    if (ts <= 0) {
      return '';
    }
    const d: Date = new Date(ts);
    const hh: string = d.getHours().toString().padStart(2, '0');
    const mm: string = d.getMinutes().toString().padStart(2, '0');
    return `${hh}:${mm}`;
  }

  @Builder
  private renderTimeDivider() {
    if (this.showTimeDivider && this.message.createdAt > 0) {
      Row() {
        Text(this.formatTimeDivider(this.message.createdAt))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 6, bottom: 6 })
    }
  }

  build() {
    if (this.isSystemNotice()) {
      Row() {
        Text(this.message.content)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
          .textAlign(TextAlign.Center)
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .backgroundColor(this.theme.subtle)
          .borderRadius(NuonuoRadius.PILL)
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .padding({ top: 4, bottom: 4 })
    } else if (this.isUser()) {
      // User right-aligned light IM bubble
      Column({ space: 4 }) {
        this.renderTimeDivider();
        this.renderAttachments(this.message.attachments);

        if (this.message.recalled) {
          Text('你撤回了一条消息')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        } else if (this.message.content.length > 0) {
          Column() {
            MarkdownTextView({
              content: this.message.content,
              textColor: this.theme.textPrimary,
              shrinkWrap: true
            })
          }
          .alignItems(HorizontalAlign.Start)
          .constraintSize({ maxWidth: '82%' })
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.theme.subtle)
          .borderRadius({
            topLeft: NuonuoRadius.BUBBLE,
            topRight: NuonuoRadius.BUBBLE,
            bottomLeft: NuonuoRadius.BUBBLE,
            bottomRight: NuonuoRadius.BUBBLE_TAIL
          })
          .clip(true)
          .bindContextMenu(this.renderUserMenu(), ResponseType.LongPress)
        }

        if (this.message.sendFailed) {
          Row({ space: 6 }) {
            LucideIcon({ name: 'refresh_cw', iconSize: 13, tintColor: this.theme.danger })
            Text(this.message.errorText.length > 0 ? `${this.message.errorText} · 点此重试` : '发送失败 · 点此重试')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.danger)
          }
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(this.theme.dangerSoft)
          .borderRadius(NuonuoRadius.PILL)
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.onRetryFailed(this.message.id);
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.End)
      .padding({ top: this.mergeHeader ? 2 : 6, bottom: 2 })
      .transition(this.animateEntrance
        ? NuonuoMotion.liveMessageTransition(true, this.session.reduceMotion)
        : TransitionEffect.IDENTITY)
    } else {
      // Assistant left-aligned porcelain light bubble + unbubbled SurfaceCard (Figma 02_Chat)
      Column({ space: 6 }) {
        this.renderTimeDivider();

        if (!this.mergeHeader) {
          Row({ space: 6 }) {
            Image($r('app.media.mochi_idle'))
              .width(18)
              .height(18)
              .objectFit(ImageFit.Contain)
              .draggable(false)
            Text(this.message.createdAt > 0 && !this.message.streaming
              ? `${this.assistantName} · ${this.formatBubbleClock(this.message.createdAt)}`
              : this.assistantName)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .padding({ left: 2 })
          .alignItems(VerticalAlign.Center)
        }

        if (this.message.recalled) {
          Text('消息已撤回')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
        } else if (this.message.content.length > 0) {
          Column({ space: 6 }) {
            MarkdownTextView({
              content: this.message.content,
              textColor: this.theme.textPrimary,
              shrinkWrap: true
            })

            this.renderAttachments(this.message.attachments);
          }
          .constraintSize({ maxWidth: '88%' })
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 15, right: 15, top: 11, bottom: 11 })
          .backgroundColor(this.theme.card)
          .borderRadius({
            topLeft: NuonuoRadius.BUBBLE,
            topRight: NuonuoRadius.BUBBLE,
            bottomRight: NuonuoRadius.BUBBLE,
            bottomLeft: NuonuoRadius.BUBBLE_TAIL
          })
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)
          .bindContextMenu(this.renderAssistantMenu(), ResponseType.LongPress)
        }

        // Nuonuo Surface v1 generative card renders flat/unbubbled
        if (this.message.surface !== null && !this.message.recalled) {
          SurfaceCard({
            surface: this.message.surface as NuonuoSurface,
            submitting: this.submittingSurface,
            reduceMotion: this.session.reduceMotion,
            onSubmitAction: (surfaceId: string, actionId: string, values: SurfaceDataMap) => {
              this.handleSurfaceSubmit(surfaceId, actionId, values);
            }
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ top: this.mergeHeader ? 2 : 8, bottom: 2 })
      .transition(this.animateEntrance
        ? NuonuoMotion.liveMessageTransition(false, this.session.reduceMotion)
        : TransitionEffect.IDENTITY)
    }
  }
}
