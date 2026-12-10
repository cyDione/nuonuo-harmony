import { SelectionContainer, SelectionContainerAttribute } from '@kit.ArkUI';
import {
  BULLET_SHRINK_GAP,
  buildMarkdownBlockKey,
  buildTableCellKey,
  buildTableRowKey,
  CODE_BLOCK_BORDER_W,
  CODE_BLOCK_INSET_H,
  CODE_BLOCK_PAD_H,
  computeInnerBlockMaxWidth,
  DEFAULT_MARKDOWN_TABLE_LAYOUT,
  MarkdownBlock,
  MarkdownTableLayout,
  parseMarkdownBlocks,
  QUOTE_BLOCK_BORDER_LEFT,
  QUOTE_BLOCK_INSET_H,
  QUOTE_BLOCK_PAD_LEFT,
  resolveBulletMarkerWidth,
  resolveEffectiveFontSizeVp,
  resolveMarkdownTableLayout,
  TABLE_CELL_BORDER_W,
  TABLE_OUTER_BORDER_W,
  TABLE_TWO_COL_FIRST_WEIGHT,
  TABLE_TWO_COL_SECOND_WEIGHT
} from '../layout/MarkdownBubbleLayout';
import {
  MarkdownBubbleColorStyle,
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  resolveMarkdownBubbleColors
} from '../theme/NuonuoTheme';

/**
 * Selectable rich-text renderer backed by HarmonyOS API 26 SelectionContainer.
 * Enables smooth cross-paragraph text selection and copy inside chat bubbles and briefings.
 *
 * When `shrinkWrap` is true inside a chat bubble, callers pass the bubble's real inner content width
 * (`maxContentWidth` in vp) so every block (paragraphs, headings, quotes, lists, fenced code, and tables)
 * wraps cleanly inside the actual content area without resolving `width('100%')` against outer row ancestors.
 */
@ComponentV2
export struct MarkdownTextView {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Env(WritableEnvKey.FONT_SCALE) envFontScale: number;
  @Require @Param content: string;
  @Param textColor: string = '';
  @Param baseFontSize: number = NuonuoTypeScale.BODY;
  @Param useSerifHeadings: boolean = false;
  @Param shrinkWrap: boolean = false;
  @Param onAssistantBubble: boolean = false;
  @Param invertedOnBrand: boolean = false;
  @Param maxContentWidth: number = 0;

  @Computed
  get blocks(): Array<MarkdownBlock> {
    return parseMarkdownBlocks(this.content);
  }

  @Computed
  get tableLayouts(): Array<MarkdownTableLayout> {
    const effectiveCellFontVp: number = resolveEffectiveFontSizeVp(
      this.theme.fs(this.baseFontSize - 1.5),
      this.envFontScale
    );
    const boundedWidth: number = this.hasBoundedShrinkWidth() ? this.maxContentWidth : 0;
    const layouts: Array<MarkdownTableLayout> = [];
    for (let i: number = 0; i < this.blocks.length; i++) {
      const block: MarkdownBlock = this.blocks[i];
      if (block.kind === 'table') {
        layouts.push(resolveMarkdownTableLayout(block.level, boundedWidth, effectiveCellFontVp));
      } else {
        layouts.push(DEFAULT_MARKDOWN_TABLE_LAYOUT);
      }
    }
    return layouts;
  }

  @Computed
  get colorStyle(): MarkdownBubbleColorStyle {
    return resolveMarkdownBubbleColors(
      this.theme,
      this.onAssistantBubble,
      this.invertedOnBrand,
      this.getEffectiveTextColor()
    );
  }

  private getEffectiveTextColor(): string {
    return this.textColor.length > 0 ? this.textColor : this.theme.textPrimary;
  }

  private hasBoundedShrinkWidth(): boolean {
    return this.shrinkWrap && Number.isFinite(this.maxContentWidth) && this.maxContentWidth > 0;
  }

  private resolveBlockConstraint(horizontalInsetVp: number): ConstraintSizeOptions {
    if (!this.hasBoundedShrinkWidth()) {
      return {};
    }
    return { maxWidth: computeInnerBlockMaxWidth(this.maxContentWidth, horizontalInsetVp) };
  }

  private resolveTableWidth(): Length {
    if (this.hasBoundedShrinkWidth()) {
      return this.maxContentWidth;
    }
    return '100%';
  }

  private getTableLayout(idx: number): MarkdownTableLayout {
    const layouts: Array<MarkdownTableLayout> = this.tableLayouts;
    if (idx >= 0 && idx < layouts.length) {
      return layouts[idx];
    }
    return DEFAULT_MARKDOWN_TABLE_LAYOUT;
  }

  private resolveTableColumnWeight(colCount: number, colIdx: number): number {
    if (colCount === 2) {
      return colIdx === 0 ? TABLE_TWO_COL_FIRST_WEIGHT : TABLE_TWO_COL_SECOND_WEIGHT;
    }
    return 1;
  }

  private getTableScrollBarColor(): string {
    if (this.invertedOnBrand) {
      return this.theme.onBrand === '#FFFFFF' ? '#59FFFFFF' : '#4D000000';
    }
    return this.theme.isDark ? '#66F4F4F5' : '#4D14151A';
  }

  build() {
    SelectionContainer() {
      Column({ space: 6 }) {
        ForEach(this.blocks, (block: MarkdownBlock, idx: number) => {
          if (block.kind === 'heading') {
            Text(block.text)
              .fontFamily(this.useSerifHeadings ? NuonuoFont.SERIF : NuonuoFont.SANS)
              .fontSize(this.theme.fs(block.level === 1 ? this.baseFontSize + 3 : this.baseFontSize + 1.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getEffectiveTextColor())
              .lineHeight(this.theme.fs(this.baseFontSize + 9))
              .wordBreak(WordBreak.BREAK_WORD)
              .width(this.shrinkWrap ? undefined : '100%')
              .constraintSize(this.resolveBlockConstraint(0))
          } else if (block.kind === 'code') {
            Column({ space: 4 }) {
              if (block.lang.length > 0) {
                Text(block.lang)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11))
                  .fontColor(this.colorStyle.codeLangColor)
                  .opacity(this.colorStyle.codeLangOpacity)
                  .wordBreak(WordBreak.BREAK_WORD)
                  .constraintSize(this.resolveBlockConstraint(CODE_BLOCK_INSET_H))
              }
              Text(block.text)
                .fontFamily('monospace')
                .fontSize(this.theme.fs(13))
                .fontColor(this.invertedOnBrand ? this.getEffectiveTextColor() : this.theme.textPrimary)
                .lineHeight(this.theme.fs(19))
                .wordBreak(WordBreak.BREAK_WORD)
                .width(this.shrinkWrap ? undefined : '100%')
                .constraintSize(this.resolveBlockConstraint(CODE_BLOCK_INSET_H))
            }
            .width(this.shrinkWrap ? undefined : '100%')
            .constraintSize(this.resolveBlockConstraint(0))
            .alignItems(HorizontalAlign.Start)
            .padding({
              left: CODE_BLOCK_PAD_H,
              right: CODE_BLOCK_PAD_H,
              top: NuonuoSpace.SM,
              bottom: NuonuoSpace.SM
            })
            .backgroundColor(this.colorStyle.codeBg)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: CODE_BLOCK_BORDER_W, color: this.colorStyle.codeBorder })
          } else if (block.kind === 'table') {
            Column() {
              if (this.getTableLayout(idx).scrollable) {
                Scroll() {
                  Column() {
                    ForEach(block.rows, (row: Array<string>, rIdx: number) => {
                      Row() {
                        ForEach(row, (cell: string, cIdx: number) => {
                          Text(cell)
                            .fontFamily(NuonuoFont.SANS)
                            .fontSize(this.theme.fs(this.baseFontSize - 1.5))
                            .fontWeight(rIdx === 0 ? FontWeight.Medium : FontWeight.Normal)
                            .fontColor(rIdx === 0 ? this.colorStyle.tableHeaderTextColor : this.getEffectiveTextColor())
                            .opacity(rIdx === 0 ? this.colorStyle.tableHeaderOpacity : 1)
                            .fontFeature(NuonuoFont.TABULAR_NUMS)
                            .lineHeight(this.theme.fs(this.baseFontSize + 5))
                            .wordBreak(WordBreak.BREAK_WORD)
                            .padding({
                              left: this.getTableLayout(idx).cellPaddingH,
                              right: this.getTableLayout(idx).cellPaddingH,
                              top: 8,
                              bottom: 8
                            })
                            .layoutWeight(this.resolveTableColumnWeight(row.length, cIdx))
                            .border({
                              width: { left: cIdx > 0 ? TABLE_CELL_BORDER_W : 0 },
                              color: this.colorStyle.codeBorder
                            })
                        }, (cell: string, cIdx: number) => buildTableCellKey(rIdx, cIdx, cell))
                      }
                      .width('100%')
                      .alignItems(VerticalAlign.Top)
                      .backgroundColor(rIdx === 0 ? this.colorStyle.tableHeaderBg : Color.Transparent)
                      .border({
                        width: { top: rIdx > 0 ? TABLE_CELL_BORDER_W : 0 },
                        color: this.colorStyle.codeBorder
                      })
                    }, (row: Array<string>, rIdx: number) => buildTableRowKey(idx, rIdx, row))
                  }
                  .width(this.getTableLayout(idx).contentWidth)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .align(Alignment.TopStart)
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Auto)
                .scrollBarWidth(3)
                .scrollBarColor(this.getTableScrollBarColor())
                .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: false })
                .nestedScroll({
                  scrollForward: NestedScrollMode.SELF_ONLY,
                  scrollBackward: NestedScrollMode.SELF_ONLY
                })
              } else {
                ForEach(block.rows, (row: Array<string>, rIdx: number) => {
                  Row() {
                    ForEach(row, (cell: string, cIdx: number) => {
                      Text(cell)
                        .fontFamily(NuonuoFont.SANS)
                        .fontSize(this.theme.fs(this.baseFontSize - 1.5))
                        .fontWeight(rIdx === 0 ? FontWeight.Medium : FontWeight.Normal)
                        .fontColor(rIdx === 0 ? this.colorStyle.tableHeaderTextColor : this.getEffectiveTextColor())
                        .opacity(rIdx === 0 ? this.colorStyle.tableHeaderOpacity : 1)
                        .fontFeature(NuonuoFont.TABULAR_NUMS)
                        .lineHeight(this.theme.fs(this.baseFontSize + 5))
                        .wordBreak(WordBreak.BREAK_WORD)
                        .padding({
                          left: this.getTableLayout(idx).cellPaddingH,
                          right: this.getTableLayout(idx).cellPaddingH,
                          top: 8,
                          bottom: 8
                        })
                        .layoutWeight(this.resolveTableColumnWeight(row.length, cIdx))
                        .border({
                          width: { left: cIdx > 0 ? TABLE_CELL_BORDER_W : 0 },
                          color: this.colorStyle.codeBorder
                        })
                    }, (cell: string, cIdx: number) => buildTableCellKey(rIdx, cIdx, cell))
                  }
                  .width('100%')
                  .alignItems(VerticalAlign.Top)
                  .backgroundColor(rIdx === 0 ? this.colorStyle.tableHeaderBg : Color.Transparent)
                  .border({
                    width: { top: rIdx > 0 ? TABLE_CELL_BORDER_W : 0 },
                    color: this.colorStyle.codeBorder
                  })
                }, (row: Array<string>, rIdx: number) => buildTableRowKey(idx, rIdx, row))
              }
            }
            .width(this.resolveTableWidth())
            .constraintSize(this.resolveBlockConstraint(0))
            .borderRadius(NuonuoRadius.SM)
            .border({ width: TABLE_OUTER_BORDER_W, color: this.colorStyle.codeBorder })
            .clip(true)
            .margin({ top: 2, bottom: 2 })
          } else if (block.kind === 'quote') {
            Column() {
              Text(block.text)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(this.baseFontSize - 0.5))
                .fontColor(this.colorStyle.quoteTextColor)
                .opacity(this.colorStyle.quoteOpacity)
                .lineHeight(this.theme.fs(this.baseFontSize + 7))
                .wordBreak(WordBreak.BREAK_WORD)
                .width(this.shrinkWrap ? undefined : '100%')
                .constraintSize(this.resolveBlockConstraint(QUOTE_BLOCK_INSET_H))
            }
            .width(this.shrinkWrap ? undefined : '100%')
            .constraintSize(this.resolveBlockConstraint(0))
            .alignItems(HorizontalAlign.Start)
            .padding({ left: QUOTE_BLOCK_PAD_LEFT, top: 2, bottom: 2 })
            .border({
              width: { left: QUOTE_BLOCK_BORDER_LEFT },
              color: this.invertedOnBrand ? this.getEffectiveTextColor() : this.theme.brand
            })
          } else if (block.kind === 'bullet') {
            if (this.hasBoundedShrinkWidth()) {
              Row({ space: BULLET_SHRINK_GAP }) {
                Text('·')
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.colorStyle.bulletMarkerColor)
                  .opacity(this.colorStyle.bulletMarkerOpacity)
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                  .width(resolveBulletMarkerWidth(this.theme.fs(this.baseFontSize)))
                  .textAlign(TextAlign.Center)
                Text(block.text)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontColor(this.getEffectiveTextColor())
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                  .wordBreak(WordBreak.BREAK_WORD)
                  .constraintSize(this.resolveBlockConstraint(
                    resolveBulletMarkerWidth(this.theme.fs(this.baseFontSize)) + BULLET_SHRINK_GAP
                  ))
              }
              .constraintSize(this.resolveBlockConstraint(0))
              .alignItems(VerticalAlign.Top)
            } else if (this.shrinkWrap) {
              Flex({ direction: FlexDirection.Row, alignItems: ItemAlign.Start }) {
                Text('·')
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.colorStyle.bulletMarkerColor)
                  .opacity(this.colorStyle.bulletMarkerOpacity)
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                  .margin({ right: BULLET_SHRINK_GAP })
                  .flexShrink(0)
                Text(block.text)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontColor(this.getEffectiveTextColor())
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                  .wordBreak(WordBreak.BREAK_WORD)
                  .flexShrink(1)
              }
            } else {
              Row({ space: 8 }) {
                Text('·')
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.colorStyle.bulletMarkerColor)
                  .opacity(this.colorStyle.bulletMarkerOpacity)
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                Text(block.text)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(this.baseFontSize))
                  .fontColor(this.getEffectiveTextColor())
                  .lineHeight(this.theme.fs(this.baseFontSize + 8))
                  .wordBreak(WordBreak.BREAK_WORD)
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            }
          } else {
            Text(block.text)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(this.baseFontSize))
              .fontColor(this.getEffectiveTextColor())
              .lineHeight(this.theme.fs(this.baseFontSize + 8))
              .wordBreak(WordBreak.BREAK_WORD)
              .width(this.shrinkWrap ? undefined : '100%')
              .constraintSize(this.resolveBlockConstraint(0))
          }
        }, (block: MarkdownBlock, idx: number) => buildMarkdownBlockKey(block, idx))
      }
      .width(this.shrinkWrap ? undefined : '100%')
      .constraintSize(this.resolveBlockConstraint(0))
      .alignItems(HorizontalAlign.Start)
    }
    .align(Alignment.TopStart)
    .copyOption(CopyOptions.LocalDevice)
    .caretColor(this.invertedOnBrand ? this.getEffectiveTextColor() : this.theme.brand)
    .selectedBackgroundColor(this.invertedOnBrand
      ? (this.theme.onBrand === '#FFFFFF' ? '#40FFFFFF' : '#33000000')
      : this.theme.brandSoft)
    .width(this.shrinkWrap ? undefined : '100%')
    .constraintSize(this.resolveBlockConstraint(0))
  }
}
