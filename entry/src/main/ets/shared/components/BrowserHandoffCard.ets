import { TicketItem } from '../../core/api/Models';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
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
import { LucideIcon } from './LucideIcon';

/**
 * Porcelain / Grok OLED task browser handoff card ("需要你在浏览器里操作一下").
 * Surfaced inline in Main Chat, Side Chat, Companion Activity, and Activity Detail
 * whenever an active ticket reports `attention.kind === 'handoff'`.
 */
@ComponentV2
export struct BrowserHandoffCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticket: TicketItem;
  @Event onOpenBrowser: (ticket: TicketItem) => void = () => {};

  @Local private session: SessionStore = StoreHub.get().session;

  private resolveQuestion(): string {
    if (this.ticket.attention !== undefined && this.ticket.attention !== null &&
      this.ticket.attention.question.trim().length > 0) {
      return this.ticket.attention.question.trim();
    }
    return '请打开浏览器完成登录或确认，完成后交还继续执行';
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          LucideIcon({ name: 'globe', iconSize: 16, tintColor: this.theme.brand })
        }
        .width(32)
        .height(32)
        .borderRadius(10)
        .backgroundColor(this.theme.brandSoft)

        Column({ space: 2 }) {
          Text('需要你在浏览器里操作一下')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
          if (this.ticket.title.trim().length > 0) {
            Text(this.ticket.title.trim())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text('待接管')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.warning)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.theme.warningSoft)
          .borderRadius(NuonuoRadius.PILL)
          .border({ width: 0.75, color: this.theme.warningBorder })
          .flexShrink(0)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.resolveQuestion())
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
        .fontColor(this.theme.textSecondary)
        .lineHeight(this.theme.fs(21))
        .width('100%')

      Row({ space: 10 }) {
        Button(this.session.isAdmin() ? '打开浏览器' : '查看接管说明')
          .type(ButtonType.Capsule)
          .controlSize(ControlSize.SMALL)
          .constraintSize({ minHeight: 36 })
          .padding({ left: 18, right: 18, top: 8, bottom: 8 })
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.session.isAdmin() ? this.theme.onBrand : this.theme.textPrimary)
          .backgroundColor(this.session.isAdmin() ? this.theme.brand : this.theme.subtle)
          .border({
            width: this.session.isAdmin() ? 0 : 0.75,
            color: this.theme.hairline
          })
          .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            NuonuoMotion.haptic('soft', this.session.reduceMotion);
            this.onOpenBrowser(this.ticket);
          })

        if (!this.session.isAdmin()) {
          Text('需管理员设备权限')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.textTertiary)
            .layoutWeight(1)
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(NuonuoSpace.BASE)
    .backgroundColor(this.theme.card)
    .borderRadius(20)
    .border({ width: 1.0, color: this.theme.brandBorder })
    .shadow(this.theme.cardShadow())
  }
}
