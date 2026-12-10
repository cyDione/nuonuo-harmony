import { AttachmentItem } from '../../core/api/Models';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import {
  CHAT_PENDING_MIN_EDGE_PAD_VP,
  CHAT_PENDING_SHADOW_PAD_BOTTOM_VP,
  CHAT_PENDING_SHADOW_PAD_TOP_VP,
  ChatAttachmentBoxStyle,
  computePendingStripEdgePadding,
  resolveChatAttachmentBoxStyle,
  resolvePendingAttachmentIconName
} from '../../shared/layout/ChatAttachmentStyle';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Shared horizontally scrollable pending-attachment strip for Main Chat (ChatPage) and Side Chat (ChatComposerBar).
 * - Unified neutral porcelain white surface + thin neutral border + visible soft external shadow in light mode,
 *   OLED elevated neutral charcoal + matte border (zero shadow) in dark mode.
 * - Reserves explicit top, bottom, start, and end shadow clearance inside the inner Row so Scroll never clips
 *   chip shadows at either end or along the top/bottom edges.
 */
@ComponentV2
export struct ChatPendingAttachmentBar {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param items: Array<AttachmentItem>;
  @Param stripId: string = 'nuonuo_pending_att_strip';
  @Param horizontalEdgePadding: number = CHAT_PENDING_MIN_EDGE_PAD_VP;
  @Event onRemove: (attachmentId: string) => void = () => {};

  private readonly session: SessionStore = StoreHub.get().session;

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  private resolveEdgePadding(): number {
    return computePendingStripEdgePadding(this.horizontalEdgePadding);
  }

  private resolveChipId(attachmentId: string): string {
    return `${this.stripId}_chip_${attachmentId}`;
  }

  build() {
    if (this.items.length > 0) {
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.items, (att: AttachmentItem) => {
            Row({ space: 7 }) {
              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({
                  name: resolvePendingAttachmentIconName(att.mime, att.name),
                  iconSize: 13,
                  tintColor: this.boxStyle.accentIconColor
                })
              }
              .width(22)
              .height(22)
              .borderRadius(11)
              .backgroundColor(this.boxStyle.accentBadgeBg)

              Text(FormatUtil.middleTruncate(att.name, 20))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.boxStyle.titleColor)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 150 })

              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({
                  name: 'x',
                  iconSize: 12,
                  tintColor: this.boxStyle.dismissIconColor
                })
              }
              .width(20)
              .height(20)
              .borderRadius(10)
              .backgroundColor(this.boxStyle.dismissBadgeBg)
            }
            .id(this.resolveChipId(att.id))
            .padding({ left: 7, right: 7, top: 6, bottom: 6 })
            .backgroundColor(this.boxStyle.surfaceBg)
            .borderRadius(NuonuoRadius.PILL)
            .border({
              width: this.boxStyle.borderWidth,
              color: this.boxStyle.borderColor
            })
            .shadow(this.boxStyle.boxShadow)
            .alignItems(VerticalAlign.Center)
            .responseRegion({ x: 0, y: -7, width: '100%', height: 48 })
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .accessibilityText(`移除待发附件 ${att.name}`)
            .onClick(() => {
              this.onRemove(att.id);
            })
          }, (att: AttachmentItem) => att.id)
        }
        .padding({
          left: this.resolveEdgePadding(),
          right: this.resolveEdgePadding(),
          top: CHAT_PENDING_SHADOW_PAD_TOP_VP,
          bottom: CHAT_PENDING_SHADOW_PAD_BOTTOM_VP
        })
      }
      .id(this.stripId)
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .align(Alignment.Start)
      .width('100%')
    }
  }
}
