import { ApprovalCardRow, ApprovalItem } from '../../core/api/Models';
import { NuonuoMotion } from '../theme/NuonuoMotion';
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
  @Param reduceMotion: boolean = false;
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
    return '同意这一次';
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
      // Header bar: Figma soft isolation pill + timestamp
      Row({ space: NuonuoSpace.SM }) {
        Row({ space: 5 }) {
          LucideIcon({
            name: 'shield_alert',
            iconSize: 13,
            tintColor: this.isHighDanger() ? this.theme.danger : this.theme.brand
          })
          Text('待你确认')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isHighDanger() ? this.theme.danger : this.theme.brand)
        }
        .padding({ left: 10, right: 10, top: 4, bottom: 4 })
        .backgroundColor(this.isHighDanger() ? this.theme.dangerSoft : this.theme.brandSoft)
        .borderRadius(NuonuoRadius.PILL)
        .border({ width: 0.75, color: this.isHighDanger() ? this.theme.dangerBorder : this.theme.brandBorder })

        Blank()

        Text(FormatUtil.relativeTime(this.approval.createdAt))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')

      // Plain-language title & consequence note (Figma Sans Semibold 15fp)
      Column({ space: 5 }) {
        Text(this.resolveTitle())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(15))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .lineHeight(this.theme.fs(22))

        if (this.resolveNote().length > 0) {
          Text(this.resolveNote())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textSecondary)
            .lineHeight(this.theme.fs(19))
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      // Structured detail rows only when server supplies meaningful key/value details
      if (this.resolveRows().length > 0) {
        Column({ space: 6 }) {
          ForEach(this.resolveRows(), (row: ApprovalCardRow, idx: number) => {
            Row({ space: NuonuoSpace.MD }) {
              Text(row.label)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textTertiary)
                .width(68)

              Text(row.value)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12.5))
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
        .padding({ left: 12, right: 12, top: 9, bottom: 9 })
        .backgroundColor(this.theme.canvas)
        .borderRadius(12)
      }

      // True dashed ticket tear perforation line (Figma 02_Chat)
      Row()
        .width('100%')
        .height(1)
        .border({
          width: { top: 1 },
          color: this.theme.borderStrong,
          style: BorderStyle.Dashed
        })

      // Single-tap actions strictly aligned with server 2-tier or 3-tier semantics (Figma left primary, right outline)
      if (this.isStandingSupported()) {
        Row({ space: 8 }) {
          Button(this.resolveConfirmLabel())
            .type(ButtonType.Capsule)
            .height(40)
            .layoutWeight(1.1)
            .fontSize(this.theme.fs(13))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.theme.brand)
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('confirm', this.reduceMotion);
              this.onDecision(true, 'once');
            })

          Button(this.isAdmin ? '始终允许' : '这件事里都同意')
            .type(ButtonType.Capsule)
            .height(40)
            .layoutWeight(1.3)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.subtle)
            .border({ width: 0.85, color: this.theme.hairline })
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('confirm', this.reduceMotion);
              this.onDecision(true, this.isAdmin ? 'always' : 'task');
            })

          Button('不同意')
            .type(ButtonType.Capsule)
            .height(40)
            .layoutWeight(0.85)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textSecondary)
            .backgroundColor(Color.Transparent)
            .border({ width: 0.85, color: this.theme.hairline })
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('warning', this.reduceMotion);
              this.onDecision(false, undefined);
            })
        }
        .width('100%')
      } else {
        Row({ space: 10 }) {
          Button(this.resolveConfirmLabel())
            .type(ButtonType.Capsule)
            .height(42)
            .layoutWeight(1.85)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.isHighDanger() ? this.theme.danger : this.theme.brand)
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('confirm', this.reduceMotion);
              this.onDecision(true, 'once');
            })

          Button('不同意')
            .type(ButtonType.Capsule)
            .height(42)
            .layoutWeight(1)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.card)
            .border({ width: 0.85, color: this.theme.hairline })
            .enabled(!this.submitting)
            .clickEffect(NuonuoMotion.clickButton(this.reduceMotion))
            .onClick(() => {
              NuonuoMotion.haptic('warning', this.reduceMotion);
              this.onDecision(false, undefined);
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
      width: 0.85,
      color: this.theme.hairline
    })
    .shadow(this.theme.cardShadow())
  }
}
