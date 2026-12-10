import { describe, expect, it } from '@ohos/hypium';
import {
  ASSISTANT_BUBBLE_INSET_H,
  ASSISTANT_BUBBLE_MAX_WIDTH_RATIO,
  buildMarkdownBlockKey,
  buildTableCellKey,
  buildTableRowKey,
  BULLET_SHRINK_GAP,
  ChatStreamLayoutMetrics,
  CODE_BLOCK_INSET_H,
  computeBubbleContentMaxWidth,
  computeBubbleMaxWidth,
  computeInnerBlockMaxWidth,
  computeStreamRowWidth,
  MarkdownBlock,
  MarkdownTableLayout,
  parseMarkdownBlocks,
  QUOTE_BLOCK_INSET_H,
  resolveBulletMarkerWidth,
  resolveEffectiveFontSizeVp,
  resolveMarkdownTableLayout,
  resolveTableCellPaddingH,
  resolveTableMinTextWidth,
  TABLE_CELL_BORDER_INSET_H,
  TABLE_OUTER_BORDER_INSET_H,
  USER_BUBBLE_INSET_H,
  USER_BUBBLE_MAX_WIDTH_RATIO
} from '../../../main/ets/shared/layout/MarkdownBubbleLayout';

export default function markdownBubbleLayoutTest(): void {
  describe('MarkdownBubbleLayout', () => {
    it('computes subpixel-safe bubble content widths strictly within 82%/88% row caps across form factors', 0, () => {
      // Portrait phone: 390vp screen with 16vp side padding -> 358vp row
      const phoneRow: number = computeStreamRowWidth(390, 16);
      expect(phoneRow).assertEqual(358);

      const userMaxBubble: number = computeBubbleMaxWidth(phoneRow, true);
      const userMaxContent: number = computeBubbleContentMaxWidth(phoneRow, true);
      expect(userMaxBubble <= phoneRow * USER_BUBBLE_MAX_WIDTH_RATIO).assertTrue();
      expect(userMaxContent + USER_BUBBLE_INSET_H <= phoneRow * USER_BUBBLE_MAX_WIDTH_RATIO).assertTrue();
      expect(userMaxContent).assertEqual(265.5);

      const assistantMaxBubble: number = computeBubbleMaxWidth(phoneRow, false);
      const assistantMaxContent: number = computeBubbleContentMaxWidth(phoneRow, false);
      expect(assistantMaxBubble <= phoneRow * ASSISTANT_BUBBLE_MAX_WIDTH_RATIO).assertTrue();
      expect(assistantMaxContent + ASSISTANT_BUBBLE_INSET_H <= phoneRow * ASSISTANT_BUBBLE_MAX_WIDTH_RATIO).assertTrue();
      expect(assistantMaxContent).assertEqual(283);

      // Narrow unfolded split pane (360vp content panel with 24vp padding -> 312vp row)
      const narrowRow: number = computeStreamRowWidth(360, 24);
      expect(narrowRow).assertEqual(312);
      const narrowAssistantContent: number = computeBubbleContentMaxWidth(narrowRow, false);
      expect(narrowAssistantContent > 0).assertTrue();
      expect(narrowAssistantContent + ASSISTANT_BUBBLE_INSET_H <= narrowRow * ASSISTANT_BUBBLE_MAX_WIDTH_RATIO)
        .assertTrue();

      // Unfolded wide / SideChatPage maxWidth 720vp
      const sideRow: number = computeStreamRowWidth(720, 16);
      expect(sideRow).assertEqual(688);
      const sideAssistantContent: number = computeBubbleContentMaxWidth(sideRow, false);
      expect(sideAssistantContent + ASSISTANT_BUBBLE_INSET_H <= sideRow * ASSISTANT_BUBBLE_MAX_WIDTH_RATIO)
        .assertTrue();

      // Guard invalid/non-positive widths
      expect(computeStreamRowWidth(0, 16)).assertEqual(0);
      expect(computeBubbleContentMaxWidth(20, false)).assertEqual(0);
    });

    it('subtracts inner block insets cleanly for code, quote, bullet, and adapts table padding', 0, () => {
      const contentW: number = 283;
      const codeTextW: number = computeInnerBlockMaxWidth(contentW, CODE_BLOCK_INSET_H);
      const quoteTextW: number = computeInnerBlockMaxWidth(contentW, QUOTE_BLOCK_INSET_H);
      expect(codeTextW + CODE_BLOCK_INSET_H <= contentW).assertTrue();
      expect(quoteTextW + QUOTE_BLOCK_INSET_H <= contentW).assertTrue();

      // Font scale 1.0x vs 1.28x bullet marker sizing
      const marker1x: number = resolveBulletMarkerWidth(15);
      const markerLarge: number = resolveBulletMarkerWidth(19.2);
      expect(markerLarge > marker1x).assertTrue();
      const bulletTextW: number = computeInnerBlockMaxWidth(contentW, markerLarge + BULLET_SHRINK_GAP);
      expect(bulletTextW + markerLarge + BULLET_SHRINK_GAP <= contentW).assertTrue();

      // Non-bubble caller (maxContentWidth = 0, e.g. ArtifactPreviewPage) keeps full 10vp cell padding
      expect(resolveTableCellPaddingH(4, 0)).assertEqual(10);
      // Bubble 2-col table keeps 10vp; 3-col and 4-col tighten cleanly in narrow bubbles
      expect(resolveTableCellPaddingH(2, 283)).assertEqual(10);
      expect(resolveTableCellPaddingH(3, 283)).assertEqual(8);
      expect(resolveTableCellPaddingH(3, 220)).assertEqual(6);
      expect(resolveTableCellPaddingH(4, 240)).assertEqual(4);
      expect(resolveTableCellPaddingH(4, 320)).assertEqual(6);
    });

    it('updates reactive ChatStreamLayoutMetrics on resize/rotation and filters sub-0.5vp jitter', 0, () => {
      const metrics: ChatStreamLayoutMetrics = new ChatStreamLayoutMetrics();
      expect(metrics.rowWidthVp).assertEqual(0);

      metrics.updateRowWidth(358.47);
      expect(metrics.rowWidthVp).assertEqual(358.4);

      // Ignore sub-0.5vp jitter
      metrics.updateRowWidth(358.7);
      expect(metrics.rowWidthVp).assertEqual(358.4);

      // Narrow sidebar resize
      metrics.updateRowWidth(292.9);
      expect(metrics.rowWidthVp).assertEqual(292.9);

      // Landscape rotation
      metrics.updateRowWidth(592);
      expect(metrics.rowWidthVp).assertEqual(592);
    });

    it('parses rich markdown verbatim and generates streaming-safe collision-resistant keys', 0, () => {
      const longUrl: string = 'https://api.nuonuo.example.com/v1/conversations/conv_20261209_0123456789/report.json';
      const richMd: string = [
        '# 长对话标题测试',
        '这是一段包含无空格长链接的正文：' + longUrl,
        '> 这是一段需要完整换行的引用文本',
        '- 第一条列表项',
        '```ts',
        'const endpoint = "' + longUrl + '";',
        '```',
        '| 字段 | 状态 | 备注 |',
        '| --- | --- | --- |',
        '| 宽度 | 正常 | 末列完整可读 |'
      ].join('\n');

      const blocks: Array<MarkdownBlock> = parseMarkdownBlocks(richMd);
      expect(blocks.length).assertEqual(6);
      expect(blocks[0].kind).assertEqual('heading');
      expect(blocks[1].kind).assertEqual('paragraph');
      expect(blocks[1].text.indexOf(longUrl) >= 0).assertTrue();
      // Never inject zero-width spaces into verbatim text
      expect(blocks[1].text.indexOf('\u200B')).assertEqual(-1);
      expect(blocks[2].kind).assertEqual('quote');
      expect(blocks[3].kind).assertEqual('bullet');
      expect(blocks[4].kind).assertEqual('code');
      expect(blocks[4].lang).assertEqual('ts');
      expect(blocks[5].kind).assertEqual('table');
      expect(blocks[5].rows.length).assertEqual(2);
      expect(blocks[5].rows[1][2]).assertEqual('末列完整可读');

      // Table streaming regression: rows 2 -> 3 and in-place cell updates MUST change block/row/cell keys
      const table2Rows: Array<MarkdownBlock> = parseMarkdownBlocks(
        '| 列一 | 列二 | 列三 |\n| --- | --- | --- |\n| A | B | C |'
      );
      const table3Rows: Array<MarkdownBlock> = parseMarkdownBlocks(
        '| 列一 | 列二 | 列三 |\n| --- | --- | --- |\n| A | B | C |\n| D | E | F |'
      );
      const table3RowsUpdatedCell: Array<MarkdownBlock> = parseMarkdownBlocks(
        '| 列一 | 列二 | 列三 |\n| --- | --- | --- |\n| A | B | C |\n| D | E | F_more |'
      );
      const key2: string = buildMarkdownBlockKey(table2Rows[0], 0);
      const key3: string = buildMarkdownBlockKey(table3Rows[0], 0);
      const key3Updated: string = buildMarkdownBlockKey(table3RowsUpdatedCell[0], 0);
      expect(key2 !== key3).assertTrue();
      expect(key3 !== key3Updated).assertTrue();
      expect(buildTableRowKey(0, 2, table3Rows[0].rows[2]) !== buildTableRowKey(0, 2, table3RowsUpdatedCell[0].rows[2]))
        .assertTrue();
      expect(buildTableCellKey(2, 2, 'F') !== buildTableCellKey(2, 2, 'F_more')).assertTrue();

      // Same-length different-content messages MUST produce different keys (prevents @ReusableV2 stale reuse)
      const msgA: Array<MarkdownBlock> = parseMarkdownBlocks('你好世界！');
      const msgB: Array<MarkdownBlock> = parseMarkdownBlocks('再见朋友！');
      expect(msgA[0].text.length).assertEqual(msgB[0].text.length);
      expect(buildMarkdownBlockKey(msgA[0], 0) !== buildMarkdownBlockKey(msgB[0], 0)).assertTrue();

      // Unchanged content yields stable key across re-renders (preserves SelectionContainer selection)
      expect(buildMarkdownBlockKey(msgA[0], 0)).assertEqual(buildMarkdownBlockKey(msgA[0], 0));
    });

    it('scrolls overflowing wide tables in narrow bubbles with readable columns and keeps regular tables fitted', 0, () => {
      // Exact simulator regression scenario: WithEnv FONT_SCALE (1.28) + NuonuoTheme step 4 (fs(13.5)=17.3)
      // in a 242vp assistant row (180.9vp table viewport) with an 8-column schedule table.
      const narrowAssistantW: number = computeBubbleContentMaxWidth(242, false);
      expect(narrowAssistantW).assertEqual(180.9);
      const step4FontVp: number = resolveEffectiveFontSizeVp(17.3, 1.28);
      expect(step4FontVp).assertEqual(22.14);

      const wideScheduleMd: string = [
        '| 时段 | 星期一 | 星期二 | 星期三 | 星期四 | 星期五 | 星期六 | 星期日 |',
        '| --- | --- | --- | --- | --- | --- | --- | --- |',
        '| 全天 | 阅读 | 写作 | 整理 | 放松 | 开会 | 🍡采购 | https://api.nuonuo.example.com/v1/summary.json |'
      ].join('\n');
      const wideBlocks: Array<MarkdownBlock> = parseMarkdownBlocks(wideScheduleMd);
      expect(wideBlocks.length).assertEqual(1);
      expect(wideBlocks[0].kind).assertEqual('table');
      expect(wideBlocks[0].level).assertEqual(8);
      expect(wideBlocks[0].rows[0][7]).assertEqual('星期日');
      expect(wideBlocks[0].rows[1][6]).assertEqual('🍡采购');
      expect(wideBlocks[0].rows[1][7]).assertEqual('https://api.nuonuo.example.com/v1/summary.json');
      expect(wideBlocks[0].rows[1][7].indexOf('\u200B')).assertEqual(-1);

      const wideNarrowLayout: MarkdownTableLayout = resolveMarkdownTableLayout(
        wideBlocks[0].level,
        narrowAssistantW,
        step4FontVp
      );
      expect(wideNarrowLayout.scrollable).assertTrue();
      expect(wideNarrowLayout.viewportWidth).assertEqual(180.9);
      expect(wideNarrowLayout.contentWidth > narrowAssistantW).assertTrue();
      expect(wideNarrowLayout.columnWidths.length).assertEqual(8);
      expect(wideNarrowLayout.minColumnTextWidth >= resolveTableMinTextWidth(step4FontVp, true)).assertTrue();
      // Every column's inner text box strictly exceeds 2 CJK glyphs / wide emoji at 22.14vp (prevents glyph clip)
      expect(wideNarrowLayout.minColumnTextWidth >= step4FontVp * 2).assertTrue();
      let colSum: number = 0;
      for (let i: number = 0; i < wideNarrowLayout.columnWidths.length; i++) {
        colSum += wideNarrowLayout.columnWidths[i];
        const borderInset: number = i > 0 ? TABLE_CELL_BORDER_INSET_H : 0;
        const cellTextBox: number = wideNarrowLayout.columnWidths[i] - wideNarrowLayout.cellPaddingH * 2 - borderInset;
        expect(cellTextBox >= wideNarrowLayout.minColumnTextWidth).assertTrue();
      }
      expect(colSum).assertEqual(wideNarrowLayout.contentWidth);

      // Regular 2-column and 3-column tables stay fitted (no horizontal Scroll) in phone and narrow assistant rows
      const step1FontVp: number = resolveEffectiveFontSizeVp(13.5, 1.0);
      expect(step1FontVp).assertEqual(13.5);

      const phoneAssistantW: number = computeBubbleContentMaxWidth(358, false);
      const regular2Col: MarkdownTableLayout = resolveMarkdownTableLayout(2, phoneAssistantW, step1FontVp);
      const regular3Col: MarkdownTableLayout = resolveMarkdownTableLayout(3, phoneAssistantW, step1FontVp);
      const regular4Col: MarkdownTableLayout = resolveMarkdownTableLayout(4, phoneAssistantW, step4FontVp);
      expect(regular2Col.scrollable).assertFalse();
      expect(regular2Col.contentWidth).assertEqual(phoneAssistantW);
      expect(regular2Col.cellPaddingH).assertEqual(resolveTableCellPaddingH(2, phoneAssistantW));
      expect(regular3Col.scrollable).assertFalse();
      expect(regular3Col.contentWidth).assertEqual(phoneAssistantW);
      expect(regular3Col.cellPaddingH).assertEqual(resolveTableCellPaddingH(3, phoneAssistantW));
      expect(regular4Col.scrollable).assertFalse();
      expect(regular4Col.contentWidth).assertEqual(phoneAssistantW);

      const narrow2ColStep4: MarkdownTableLayout = resolveMarkdownTableLayout(2, narrowAssistantW, step4FontVp);
      const narrow3ColStep4: MarkdownTableLayout = resolveMarkdownTableLayout(3, narrowAssistantW, step4FontVp);
      expect(narrow2ColStep4.scrollable).assertFalse();
      expect(narrow3ColStep4.scrollable).assertFalse();
      expect(narrow2ColStep4.minColumnTextWidth >= step4FontVp * 2).assertTrue();
      expect(narrow3ColStep4.minColumnTextWidth >= step4FontVp * 2).assertTrue();
    });

    it('protects unequal 4:6 two-column tables and recovers cleanly on width and font-scale changes', 0, () => {
      const step4FontVp: number = resolveEffectiveFontSizeVp(17.3, 1.28);
      const step1FontVp: number = resolveEffectiveFontSizeVp(13.5, 1.0);
      const narrowAssistantW: number = computeBubbleContentMaxWidth(242, false);
      const narrowUserW: number = computeBubbleContentMaxWidth(242, true);
      const wideAssistantW: number = computeBubbleContentMaxWidth(592, false);

      // 1. Unequal 4:6 two-column table at 150vp inner width & step 4:
      // Equal split would appear to fit ((148/2)-20=54 >= 45), but real col 0 (4/10) only gets 39.2vp < 45vp.
      const narrowTwoColStep4: MarkdownTableLayout = resolveMarkdownTableLayout(2, 150, step4FontVp);
      expect(narrowTwoColStep4.scrollable).assertTrue();
      expect(narrowTwoColStep4.contentWidth > 150).assertTrue();
      expect(narrowTwoColStep4.columnWidths.length).assertEqual(2);
      expect(narrowTwoColStep4.columnWidths[0] < narrowTwoColStep4.columnWidths[1]).assertTrue();
      expect(narrowTwoColStep4.columnWidths[0] + narrowTwoColStep4.columnWidths[1])
        .assertEqual(narrowTwoColStep4.contentWidth);
      expect(narrowTwoColStep4.columnWidths[0] - narrowTwoColStep4.cellPaddingH * 2 >=
        resolveTableMinTextWidth(step4FontVp, true)).assertTrue();
      expect(narrowTwoColStep4.columnWidths[1] - narrowTwoColStep4.cellPaddingH * 2 - TABLE_CELL_BORDER_INSET_H >=
        resolveTableMinTextWidth(step4FontVp, true)).assertTrue();

      // Font-scale recovery on the same 150vp 2-column table: step 4 -> step 1 recovers to fitted layout
      const narrowTwoColStep1: MarkdownTableLayout = resolveMarkdownTableLayout(2, 150, step1FontVp);
      expect(narrowTwoColStep1.scrollable).assertFalse();
      expect(narrowTwoColStep1.contentWidth).assertEqual(150);

      // 2. Width recovery: 8-column table at step 4 scrolls in 242vp narrow row and recovers to fitted in 592vp wide row
      const wide8ColNarrow: MarkdownTableLayout = resolveMarkdownTableLayout(8, narrowAssistantW, step4FontVp);
      const wide8ColRecovered: MarkdownTableLayout = resolveMarkdownTableLayout(8, wideAssistantW, step4FontVp);
      expect(wide8ColNarrow.scrollable).assertTrue();
      expect(wide8ColRecovered.scrollable).assertFalse();
      expect(wide8ColRecovered.contentWidth).assertEqual(wideAssistantW);
      expect(wide8ColRecovered.minColumnTextWidth >= resolveTableMinTextWidth(step4FontVp, false)).assertTrue();

      // 3. Font-scale recovery: 4-col in narrow assistant row (180.9vp) and 3-col in narrow user row (170.4vp)
      const fourColStep4: MarkdownTableLayout = resolveMarkdownTableLayout(4, narrowAssistantW, step4FontVp);
      const fourColStep1: MarkdownTableLayout = resolveMarkdownTableLayout(4, narrowAssistantW, step1FontVp);
      expect(fourColStep4.scrollable).assertTrue();
      expect(fourColStep1.scrollable).assertFalse();
      expect(fourColStep1.contentWidth).assertEqual(narrowAssistantW);

      const userThreeColStep4: MarkdownTableLayout = resolveMarkdownTableLayout(3, narrowUserW, step4FontVp);
      const userThreeColStep1: MarkdownTableLayout = resolveMarkdownTableLayout(3, narrowUserW, step1FontVp);
      expect(userThreeColStep4.scrollable).assertTrue();
      expect(userThreeColStep1.scrollable).assertFalse();
      expect(userThreeColStep1.contentWidth).assertEqual(narrowUserW);

      // 4. Scrollable width scales back down cleanly when font scale drops from step 4 to step 1 on 8-col narrow table
      const wide8ColStep1: MarkdownTableLayout = resolveMarkdownTableLayout(8, narrowAssistantW, step1FontVp);
      expect(wide8ColStep1.scrollable).assertTrue();
      expect(wide8ColStep1.contentWidth < wide8ColNarrow.contentWidth).assertTrue();

      // 5. Extreme system accessibility font scale (1.75x) remains safe and non-overflowing
      const extremeFontVp: number = resolveEffectiveFontSizeVp(17.3, 1.75);
      const extremeLayout: MarkdownTableLayout = resolveMarkdownTableLayout(8, narrowAssistantW, extremeFontVp);
      expect(extremeLayout.scrollable).assertTrue();
      expect(extremeLayout.minColumnTextWidth >= extremeFontVp * 2).assertTrue();
      expect(extremeLayout.contentWidth > narrowAssistantW + TABLE_OUTER_BORDER_INSET_H).assertTrue();

      // 6. Non-bubble reader (maxContentWidth = 0) preserves unbounded semantics & defensive guards
      const readerLayout: MarkdownTableLayout = resolveMarkdownTableLayout(8, 0, step4FontVp);
      expect(readerLayout.scrollable).assertFalse();
      expect(readerLayout.viewportWidth).assertEqual(0);
      expect(readerLayout.contentWidth).assertEqual(0);
      expect(readerLayout.cellPaddingH).assertEqual(10);

      const emptyColsLayout: MarkdownTableLayout = resolveMarkdownTableLayout(0, narrowAssistantW, step4FontVp);
      expect(emptyColsLayout.scrollable).assertFalse();
      expect(resolveEffectiveFontSizeVp(0, 0)).assertEqual(13.5);
    });
  });
}
