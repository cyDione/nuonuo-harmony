import { ApprovalCardRow, ApprovalItem } from '../../core/api/Models';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../theme/NuonuoTheme';
import { FormatUtil } from '../utils/FormatUtil';
import { LucideIcon } from './LucideIcon';

/**
 * Physically isolated hardcoded high-risk approval ticket card.
 * Security redline: NEVER rendered via Nuonuo Surface v1 (SurfaceCard).
 * Strictly enforces Nuonuo server 2-tier vs 3-tier approval semantics with single-tap actions.
 */
@ComponentV2
export struct PaymentTicketCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param approval: ApprovalItem;
  @Param isAdmin: boolean = false;
  @Param submitting: boolean = false;
  @Event onDecision: (approve: boolean, scope?: string) => void = () => {};

  private isStandingSupported(): boolean {
    if (this.approval.standing === true) {
      return true;
    }
    return false;
  }

  private isHighDanger(): boolean {
    const risk: string = (this.approval.risk ?? '').toLowerCase();
    return risk === 'high' || risk === 'payment' || risk === 'critical' || risk === 'destructive';
  }

  private resolveTitle(): string {
    if (this.approval.card !== undefined && this.approval.card !== null && this.approval.card.title.trim().length > 0) {
      return this.approval.card.title.trim();
    }
    if (this.approval.task && this.approval.task.trim().length > 0) {
      return this.approval.task.trim();
    }
    return `${this.approval.tool} · ${this.approval.action}`;
  }

  private resolveConfirmLabel(): string {
    if (this.approval.card !== undefined && this.approval.card !== null && this.approval.card.confirm.trim().length > 0) {
      return this.approval.card.confirm.trim();
    }
    return this.isStandingSupported() ? '仅本次' : '确认本次';
  }

  private resolveNote(): string {
    if (this.approval.card !== undefined && this.approval.card !== null &&
      this.approval.card.note !== undefined && this.approval.card.note.trim().length > 0) {
      return this.approval.card.note.trim();
    }
    return this.approval.reason;
  }

  private resolveRows(): Array<ApprovalCardRow> {
    if (this.approval.card !== undefined && this.approval.card !== null &&
      Array.isArray(this.approval.card.rows) && this.approval.card.rows.length > 0) {
      return this.approval.card.rows;
    }
    const fallback: Array<ApprovalCardRow> = [
      { label: '执行动作', value: this.approval.action || this.approval.tool }
    ];
    if (this.approval.command && this.approval.command.trim().length > 0) {
      fallback.push({ label: '命令详情', value: this.approval.command.trim() });
    }
    return fallback;
  }

  build() {
    Column({ space: NuonuoSpace.MD }) {
      // Header bar: high-visibility danger/warning badge + timestamp
      Row({ space: NuonuoSpace.SM }) {
        Row({ space: 6 }) {
          LucideIcon({
            name: 'shield_alert',
            iconSize: 16,
            tintColor: this.isHighDanger() ? this.theme.danger : this.theme.warning
          })
          Text(this.isHighDanger() ? '高危操作确认' : '需要你点头')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isHighDanger() ? this.theme.danger : this.theme.warning)
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .backgroundColor(this.isHighDanger() ? this.theme.dangerSoft : this.theme.warningSoft)
        .borderRadius(NuonuoRadius.PILL)

        Blank()

        Text(FormatUtil.relativeTime(this.approval.createdAt))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')

      // Plain-language title & consequence note
      Column({ space: 4 }) {
        Text(this.resolveTitle())
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .lineHeight(this.theme.fs(NuonuoTypeScale.CARD_LINE_HEIGHT))

        if (this.resolveNote().length > 0) {
          Text(this.resolveNote())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .lineHeight(this.theme.fs(20))
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      // Structured detail rows (amounts, recipients, commands)
      Column({ space: 8 }) {
        ForEach(this.resolveRows(), (row: ApprovalCardRow, idx: number) => {
          Row({ space: NuonuoSpace.MD }) {
            Text(row.label)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textTertiary)
              .width(72)

            Text(row.value)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .layoutWeight(1)
              .textAlign(TextAlign.End)
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)
        }, (row: ApprovalCardRow, idx: number) => `${idx}_${row.label}`)
      }
      .width('100%')
      .padding(NuonuoSpace.MD)
      .backgroundColor(this.theme.subtle)
      .borderRadius(NuonuoRadius.SM)

      // Ticket tear perforation hairline
      Row()
        .width('100%')
        .height(0.75)
        .backgroundColor(this.theme.hairline)

      // Single-tap actions strictly aligned with server 2-tier or 3-tier semantics
      if (this.isStandingSupported()) {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Button('拒绝')
              .type(ButtonType.Capsule)
              .height(NuonuoSpace.TOUCH_MIN)
              .layoutWeight(1)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .enabled(!this.submitting)
              .onClick(() => {
                this.onDecision(false, undefined);
              })

            Button(this.resolveConfirmLabel())
              .type(ButtonType.Capsule)
              .height(NuonuoSpace.TOUCH_MIN)
              .layoutWeight(1)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.isHighDanger() ? this.theme.danger : this.theme.brand)
              .enabled(!this.submitting)
              .onClick(() => {
                this.onDecision(true, 'once');
              })
          }
          .width('100%')

          Button(this.isAdmin ? '始终允许此类操作' : '本次任务内允许')
            .type(ButtonType.Capsule)
            .width('100%')
            .height(44)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)
            .backgroundColor(this.theme.brandSoft)
            .enabled(!this.submitting)
            .onClick(() => {
              this.onDecision(true, this.isAdmin ? 'always' : 'task');
            })
        }
        .width('100%')
      } else {
        Row({ space: 12 }) {
          Button('拒绝')
            .type(ButtonType.Capsule)
            .height(NuonuoSpace.TOUCH_MIN)
            .layoutWeight(1)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.subtle)
            .enabled(!this.submitting)
            .onClick(() => {
              this.onDecision(false, undefined);
            })

          Button(this.resolveConfirmLabel())
            .type(ButtonType.Capsule)
            .height(NuonuoSpace.TOUCH_MIN)
            .layoutWeight(1.3)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.isHighDanger() ? this.theme.danger : this.theme.brand)
            .enabled(!this.submitting)
            .onClick(() => {
              this.onDecision(true, 'once');
            })
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(NuonuoSpace.BASE)
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.LG)
    .border({
      width: 1,
      color: this.isHighDanger() ? this.theme.danger : this.theme.borderStrong
    })
  }
}
