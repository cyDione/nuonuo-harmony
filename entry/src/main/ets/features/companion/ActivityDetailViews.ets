import { pasteboard } from '@kit.BasicServicesKit';
import { SelectionContainer, SelectionContainerAttribute } from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import {
  ActivityTimeline,
  ParsedActivityDetail,
  TimelineStepItem
} from '../../core/api/ActivityTimeline';
import { TicketDetail, TicketFileRef } from '../../core/api/Models';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MarkdownTextView } from '../../shared/components/MarkdownTextView';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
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
 * L2 — Activity Dynamic Timeline Page pushed inside Companion's inner HdsNavigation.
 * Displays status badge, clean title & headline, full natural-language summary,
 * chronological vertical tool-step timeline, and a collapsed-by-default "思考与消耗" drawer.
 */
@ComponentV2
export struct ActivityDetailPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticketId: string;
  @Event onSelectStep: (step: TimelineStepItem) => void = () => {};
  @Event onOpenArtifact: (artifactId: string, title: string) => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private traceExpanded: boolean = false;
  @Local private errorText: string = '';
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadDetail();
  }

  aboutToDisappear(): void {
    if (this.companion.activeTicketDetailId === this.ticketId) {
      this.companion.clearActiveTicketDetail();
    }
  }

  private loadDetail(): void {
    this.errorText = '';
    this.companion.loadTicketDetail(this.ticketId).catch((err: Object) => {
      this.errorText = err instanceof Error ? err.message : '加载活动详情失败';
    });
  }

  private getCurrentDetail(): TicketDetail | null {
    const d: TicketDetail | null = this.companion.activeTicketDetail;
    if (d !== null && d.ticket.id === this.ticketId) {
      return d;
    }
    return null;
  }

  private badgeFg(kind: string): string {
    if (kind === 'done') {
      return this.theme.success;
    }
    if (kind === 'failed') {
      return this.theme.danger;
    }
    if (kind === 'attention') {
      return this.theme.warning;
    }
    return this.theme.brand;
  }

  private badgeBg(kind: string): string {
    if (kind === 'done') {
      return this.theme.successSoft;
    }
    if (kind === 'failed') {
      return this.theme.dangerSoft;
    }
    if (kind === 'attention') {
      return this.theme.warningSoft;
    }
    return this.theme.brandSoft;
  }

  @Builder
  private renderTimelineStep(step: TimelineStepItem, isLast: boolean) {
    Column() {
      // Top row: status icon + step title + chevron
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          if (step.status === 'done') {
            LucideIcon({ name: 'circle_check', iconSize: 19, tintColor: this.theme.success })
          } else if (step.status === 'failed') {
            LucideIcon({ name: 'shield_alert', iconSize: 19, tintColor: this.theme.danger })
          } else {
            Stack({ alignContent: Alignment.Center }) {
              Circle()
                .width(18)
                .height(18)
                .fill(this.theme.brandSoft)
              Circle()
                .width(8)
                .height(8)
                .fill(this.theme.brand)
            }
          }
        }
        .width(20)
        .height(20)

        Text(step.title)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .lineHeight(this.theme.fs(20))
          .layoutWeight(1)

        LucideIcon({ name: 'chevron_right', iconSize: 16, tintColor: this.theme.textTertiary })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Sub-row: natural-height brief + optional duration with continuous hairline rail centered under icon
      Column() {
        Column({ space: 4 }) {
          if (step.brief.length > 0) {
            Text(step.brief)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .lineHeight(this.theme.fs(18))
              .width('100%')
          }

          if (step.durationLabel.length > 0) {
            Text(step.durationLabel)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11))
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ left: 21.25, right: 20, top: 1, bottom: isLast ? 4 : 16 })
        .constraintSize({ minHeight: isLast ? 0 : 18 })
        .border({
          width: { left: isLast ? 0 : 1.5 },
          color: this.theme.hairline
        })
      }
      .width('100%')
      .padding({ left: 9.25, top: 3 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.onSelectStep(step);
    })
  }

  @Builder
  private renderDetailBody(detail: TicketDetail, parsed: ParsedActivityDetail) {
    Column({ space: NuonuoSpace.BASE }) {
      // Top summary header card
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text(parsed.statusLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.badgeFg(parsed.statusKind))
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(this.badgeBg(parsed.statusKind))
            .borderRadius(NuonuoRadius.PILL)

          Blank()

          if (parsed.statusKind === 'running') {
            Button('停止')
              .type(ButtonType.Capsule)
              .height(30)
              .fontSize(this.theme.fs(12))
              .fontColor(this.theme.danger)
              .backgroundColor(this.theme.dangerSoft)
              .onClick(() => {
                this.companion.stopTicket(detail.ticket.id).then(() => {
                  this.loadDetail();
                }).catch(() => {});
              })
          } else if (parsed.statusKind === 'failed') {
            Button('重试')
              .type(ButtonType.Capsule)
              .height(30)
              .fontSize(this.theme.fs(12))
              .fontColor(this.theme.brand)
              .backgroundColor(this.theme.brandSoft)
              .onClick(() => {
                this.companion.retryTicket(detail.ticket.id).then(() => {
                  this.loadDetail();
                }).catch(() => {});
              })
          }
        }
        .width('100%')

        Text(detail.ticket.title || detail.ticket.name || '后台活动')
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(21))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .lineHeight(this.theme.fs(28))

        if (parsed.headline.length > 0) {
          Text(parsed.headline)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .lineHeight(this.theme.fs(21))
        }

        Row({ space: 10 }) {
          Text(FormatUtil.relativeTime(detail.ticket.updatedAt || detail.ticket.createdAt))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)

          if (parsed.steps.length > 0) {
            Text(`·  ${parsed.steps.length} 个执行步骤`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
        }

        if (detail.files !== undefined && detail.files.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(detail.files, (file: TicketFileRef) => {
              Row({ space: 6 }) {
                LucideIcon({ name: 'file_text', iconSize: 13, tintColor: this.theme.brand })
                Text(file.name)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textPrimary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 180 })
              }
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.PILL)
              .margin({ right: 8, top: 6 })
              .onClick(() => {
                this.onOpenArtifact(file.id, file.name);
              })
            }, (file: TicketFileRef) => file.id)
          }
          .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })

      // Full natural-language report summary card
      if (parsed.fullSummary.length > 0 && parsed.fullSummary !== parsed.headline) {
        Column({ space: 8 }) {
          Text('执行总结')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)

          MarkdownTextView({
            content: parsed.fullSummary,
            textColor: this.theme.textPrimary,
            baseFontSize: NuonuoTypeScale.LABEL
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
      }

      // Chronological vertical step timeline
      Column({ space: NuonuoSpace.MD }) {
        Row() {
          Text(`执行轨迹 (${parsed.steps.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
        }
        .width('100%')

        if (parsed.steps.length === 0) {
          Text(detail.running ? '糯糯正在准备执行步骤…' : '本次活动没有额外的工具调用轨迹。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .padding({ top: 8, bottom: 8 })
        } else {
          Column() {
            ForEach(parsed.steps, (step: TimelineStepItem, idx: number) => {
              this.renderTimelineStep(step, idx === parsed.steps.length - 1);
            }, (step: TimelineStepItem) => `${step.id}_${step.status}_${step.outputText.length}`)
          }
          .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })

      // Collapsed-by-default "思考与消耗" meta drawer
      if (parsed.thoughts.length > 0 || (detail.usage !== undefined && detail.usage.tokens > 0)) {
        Column({ space: NuonuoSpace.SM }) {
          Row({ space: 8 }) {
            Text('查看思考与消耗')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textSecondary)
              .layoutWeight(1)

            if (detail.usage !== undefined && detail.usage.tokens > 0) {
              Text(detail.usage.tokens >= 1000
                ? `${(detail.usage.tokens / 1000).toFixed(1)}k tokens`
                : `${detail.usage.tokens} tokens`)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }

            LucideIcon({
              name: this.traceExpanded ? 'chevron_up' : 'chevron_down',
              iconSize: 15,
              tintColor: this.theme.textTertiary
            })
          }
          .width('100%')
          .padding({ top: 2, bottom: 2 })
          .onClick(() => {
            this.traceExpanded = !this.traceExpanded;
          })

          if (this.traceExpanded) {
            if (detail.usage !== undefined && detail.usage.tokens > 0) {
              Row({ space: 12 }) {
                Text(`用量：${detail.usage.tokens} tokens`)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textSecondary)
                  .fontFeature(NuonuoFont.TABULAR_NUMS)
                if (detail.usage.costUsd !== null && detail.usage.costUsd > 0) {
                  Text(`估算：$${detail.usage.costUsd.toFixed(4)}`)
                    .fontSize(this.theme.fs(12))
                    .fontColor(this.theme.textTertiary)
                    .fontFeature(NuonuoFont.TABULAR_NUMS)
                }
              }
              .width('100%')
              .padding({ top: 4 })
            }

            ForEach(parsed.thoughts, (thought: string, idx: number) => {
              Column() {
                SelectionContainer() {
                  Text(thought)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(12.5))
                    .fontColor(this.theme.textSecondary)
                    .lineHeight(this.theme.fs(19))
                    .width('100%')
                }
                .copyOption(CopyOptions.LocalDevice)
                .width('100%')
              }
              .width('100%')
              .padding(NuonuoSpace.MD)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
            }, (_thought: string, idx: number) => `th_${idx}`)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
      }
    }
    .width('100%')
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.BASE }) {
          if (this.errorText.length > 0) {
            Column({ space: 10 }) {
              LucideIcon({ name: 'shield_alert', iconSize: 26, tintColor: this.theme.danger })
              Text(this.errorText)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
              Button('重新加载')
                .type(ButtonType.Capsule)
                .height(34)
                .fontSize(this.theme.fs(12.5))
                .fontColor(this.theme.onBrand)
                .backgroundColor(this.theme.brand)
                .onClick(() => {
                  this.loadDetail();
                })
            }
            .width('100%')
            .padding({ top: 64 })
            .alignItems(HorizontalAlign.Center)
          } else if (this.getCurrentDetail() === null) {
            Column({ space: 10 }) {
              LoadingProgress()
                .width(32)
                .height(32)
                .color(this.theme.brand)
              Text('正在加载活动轨迹…')
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textTertiary)
            }
            .width('100%')
            .padding({ top: 80 })
            .alignItems(HorizontalAlign.Center)
          } else {
            this.renderDetailBody(
              this.getCurrentDetail() as TicketDetail,
              ActivityTimeline.parseTicketDetail(
                this.getCurrentDetail() as TicketDetail,
                this.session.hasFeature(ActivityTimeline.SERVER_TIMELINE_FEATURE)
              )
            );
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({
          left: NuonuoSpace.BASE,
          right: NuonuoSpace.BASE,
          top: 64 + this.winUtil.topSafeAreaVp,
          bottom: 40 + this.winUtil.bottomSafeAreaVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: { title: { mainTitle: '活动详情' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}

/**
 * L3 — Activity Single Step Internal Detail Page pushed from L2 timeline.
 * Shows full step title, tool & timing metadata, monospace command/input block,
 * and selectable full tool output with one-tap copy.
 */
@ComponentV2
export struct ActivityStepPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param step: TimelineStepItem;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private expandFullOutput: boolean = false;
  private readonly scroller: Scroller = new Scroller();

  private copyPlainText(text: string, label: string): void {
    const body: string = text.trim();
    if (body.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.session.showSnack(`已复制${label}`, 'neutral');
      }).catch(() => {});
    } catch (err) {
      // ignore clipboard errors
    }
  }

  private getDisplayOutput(): string {
    const full: string = this.step.outputText;
    if (this.expandFullOutput || full.length <= 2000) {
      return full;
    }
    return full.substring(0, 2000);
  }

  private statusLabel(): string {
    if (this.step.status === 'failed') {
      return '执行失败';
    }
    if (this.step.status === 'running') {
      return '运行中';
    }
    return '执行完成';
  }

  private statusFg(): string {
    if (this.step.status === 'failed') {
      return this.theme.danger;
    }
    if (this.step.status === 'running') {
      return this.theme.brand;
    }
    return this.theme.success;
  }

  private statusBg(): string {
    if (this.step.status === 'failed') {
      return this.theme.dangerSoft;
    }
    if (this.step.status === 'running') {
      return this.theme.brandSoft;
    }
    return this.theme.successSoft;
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.BASE }) {
          // Header block: full step title + tool & timing badges
          Column({ space: 10 }) {
            Text(this.step.title)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(18))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .lineHeight(this.theme.fs(25))

            Flex({ wrap: FlexWrap.Wrap }) {
              Text(this.statusLabel())
                .fontSize(this.theme.fs(11.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.statusFg())
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(this.statusBg())
                .borderRadius(NuonuoRadius.PILL)
                .margin({ right: 8, bottom: 6 })

              Row({ space: 5 }) {
                LucideIcon({ name: this.step.iconName, iconSize: 13, tintColor: this.theme.textSecondary })
                Text(this.step.tool)
                  .fontFamily('monospace')
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.PILL)
              .margin({ right: 8, bottom: 6 })

              if (this.step.durationLabel.length > 0) {
                Text(`耗时 ${this.step.durationLabel}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textTertiary)
                  .fontFeature(NuonuoFont.TABULAR_NUMS)
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .margin({ right: 8, bottom: 6 })
              }
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Command / Input arguments card
          if (this.step.commandOrInput.length > 0) {
            Column({ space: 10 }) {
              Row() {
                Text('执行指令与参数')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textTertiary)
                Blank()
                Row({ space: 4 }) {
                  LucideIcon({ name: 'copy', iconSize: 13, tintColor: this.theme.textSecondary })
                  Text('复制')
                    .fontSize(this.theme.fs(12))
                    .fontColor(this.theme.textSecondary)
                }
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
                .onClick(() => {
                  this.copyPlainText(this.step.commandOrInput, '命令参数');
                })
              }
              .width('100%')

              Column() {
                SelectionContainer() {
                  Text(this.step.commandOrInput)
                    .fontFamily('monospace')
                    .fontSize(this.theme.fs(13))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(20))
                    .width('100%')
                }
                .copyOption(CopyOptions.LocalDevice)
                .caretColor(this.theme.brand)
                .selectedBackgroundColor(this.theme.brandSoft)
                .width('100%')
              }
              .width('100%')
              .padding(NuonuoSpace.MD)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(NuonuoSpace.BASE)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.LG)
            .border({ width: 0.65, color: this.theme.hairline })
          }

          // Output card
          Column({ space: 10 }) {
            Row() {
              Text('执行输出')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textTertiary)
              Blank()
              if (this.step.outputText.length > 0) {
                Row({ space: 4 }) {
                  LucideIcon({ name: 'copy', iconSize: 13, tintColor: this.theme.textSecondary })
                  Text('复制')
                    .fontSize(this.theme.fs(12))
                    .fontColor(this.theme.textSecondary)
                }
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
                .onClick(() => {
                  this.copyPlainText(this.step.outputText, '执行输出');
                })
              }
            }
            .width('100%')

            if (this.step.outputText.length === 0) {
              Text(this.step.status === 'running' ? '正在执行中，等待返回结果…' : '该步骤未返回文本输出。')
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
            } else {
              Column() {
                SelectionContainer() {
                  Text(this.getDisplayOutput())
                    .fontFamily('monospace')
                    .fontSize(this.theme.fs(12.5))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(20))
                    .width('100%')
                }
                .copyOption(CopyOptions.LocalDevice)
                .caretColor(this.theme.brand)
                .selectedBackgroundColor(this.theme.brandSoft)
                .width('100%')
              }
              .width('100%')
              .padding(NuonuoSpace.MD)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)

              if (!this.expandFullOutput && this.step.outputText.length > 2000) {
                Button(`展开全部输出（共 ${this.step.outputText.length} 字）`)
                  .type(ButtonType.Capsule)
                  .height(34)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.brand)
                  .backgroundColor(this.theme.brandSoft)
                  .onClick(() => {
                    this.expandFullOutput = true;
                  })
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({
          left: NuonuoSpace.BASE,
          right: NuonuoSpace.BASE,
          top: 64 + this.winUtil.topSafeAreaVp,
          bottom: 40 + this.winUtil.bottomSafeAreaVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: { title: { mainTitle: '步骤详情' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}
