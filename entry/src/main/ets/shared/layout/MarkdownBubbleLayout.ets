export const USER_BUBBLE_MAX_WIDTH_RATIO: number = 0.82;
export const ASSISTANT_BUBBLE_MAX_WIDTH_RATIO: number = 0.88;
export const USER_BUBBLE_PAD_H: number = 14;
export const ASSISTANT_BUBBLE_PAD_H: number = 15;
export const ASSISTANT_BUBBLE_BORDER_W: number = 0.85;
// Subpixel-safe horizontal insets: padding*2 + ceil(border*2) so rounded physical pixels never clip right glyphs.
export const USER_BUBBLE_INSET_H: number = USER_BUBBLE_PAD_H * 2;
export const ASSISTANT_BUBBLE_INSET_H: number = ASSISTANT_BUBBLE_PAD_H * 2 + Math.ceil(ASSISTANT_BUBBLE_BORDER_W * 2);

export const CODE_BLOCK_PAD_H: number = 12;
export const CODE_BLOCK_BORDER_W: number = 0.65;
export const CODE_BLOCK_INSET_H: number = CODE_BLOCK_PAD_H * 2 + Math.ceil(CODE_BLOCK_BORDER_W * 2);

export const QUOTE_BLOCK_PAD_LEFT: number = 12;
export const QUOTE_BLOCK_BORDER_LEFT: number = 2.5;
export const QUOTE_BLOCK_INSET_H: number = QUOTE_BLOCK_PAD_LEFT + Math.ceil(QUOTE_BLOCK_BORDER_LEFT);

export const BULLET_SHRINK_GAP: number = 4;

export const TABLE_OUTER_BORDER_W: number = CODE_BLOCK_BORDER_W;
// Subpixel-safe horizontal outer border budget: ceil(0.65 * 2) = 2vp so physical pixel rounding never eats into cells.
export const TABLE_OUTER_BORDER_INSET_H: number = Math.ceil(TABLE_OUTER_BORDER_W * 2);
export const TABLE_CELL_BORDER_W: number = 0.5;
export const TABLE_CELL_BORDER_INSET_H: number = Math.ceil(TABLE_CELL_BORDER_W);
export const TABLE_TWO_COL_FIRST_WEIGHT: number = 4;
export const TABLE_TWO_COL_SECOND_WEIGHT: number = 6;
export const TABLE_SCROLL_MIN_CELL_PAD_H: number = 6;
export const TABLE_FIT_MIN_TEXT_FLOOR_VP: number = 32;
export const TABLE_FIT_MIN_TEXT_EM: number = 2.0;
export const TABLE_SCROLL_MIN_TEXT_FLOOR_VP: number = 42;
export const TABLE_SCROLL_MIN_TEXT_EM: number = 2.25;

export interface MarkdownTableLayout {
  scrollable: boolean;
  viewportWidth: number;
  contentWidth: number;
  cellPaddingH: number;
  minColumnTextWidth: number;
  columnWidths: Array<number>;
}

export const DEFAULT_MARKDOWN_TABLE_LAYOUT: MarkdownTableLayout = {
  scrollable: false,
  viewportWidth: 0,
  contentWidth: 0,
  cellPaddingH: 10,
  minColumnTextWidth: 0,
  columnWidths: []
};

/**
 * Reactive container layout metrics shared from a scrollable chat stream to its @ReusableV2 ChatBubbleRow children.
 * Because ArkUI V2 ForEach with stable message IDs does not re-run itemGenerator on resize/rotation, observing an
 * @ObservedV2 reference lets every mounted bubble recompute its real content width immediately.
 */
@ObservedV2
export class ChatStreamLayoutMetrics {
  @Trace public rowWidthVp: number = 0;

  public updateRowWidth(nextWidthVp: number): void {
    if (!Number.isFinite(nextWidthVp) || nextWidthVp <= 0) {
      return;
    }
    const floored: number = Math.floor(nextWidthVp * 10) / 10;
    if (floored > 0 && Math.abs(this.rowWidthVp - floored) >= 0.5) {
      this.rowWidthVp = floored;
    }
  }
}

export interface MarkdownBlock {
  kind: string; // 'heading' | 'quote' | 'bullet' | 'code' | 'table' | 'paragraph'
  text: string;
  level: number;
  lang: string;
  rows: Array<Array<string>>;
}

export function computeStreamRowWidth(streamLayoutWidthVp: number, horizontalPaddingVp: number): number {
  if (!Number.isFinite(streamLayoutWidthVp) || streamLayoutWidthVp <= 0) {
    return 0;
  }
  const safePad: number = Number.isFinite(horizontalPaddingVp) && horizontalPaddingVp > 0 ? horizontalPaddingVp : 0;
  const raw: number = streamLayoutWidthVp - safePad * 2;
  if (raw <= 0) {
    return 0;
  }
  return Math.floor(raw * 10) / 10;
}

export function computeBubbleMaxWidth(rowWidthVp: number, isUser: boolean): number {
  if (!Number.isFinite(rowWidthVp) || rowWidthVp <= 0) {
    return 0;
  }
  const ratio: number = isUser ? USER_BUBBLE_MAX_WIDTH_RATIO : ASSISTANT_BUBBLE_MAX_WIDTH_RATIO;
  return Math.floor(rowWidthVp * ratio * 10) / 10;
}

export function computeBubbleContentMaxWidth(rowWidthVp: number, isUser: boolean): number {
  const maxBubbleW: number = computeBubbleMaxWidth(rowWidthVp, isUser);
  if (maxBubbleW <= 0) {
    return 0;
  }
  const insetH: number = isUser ? USER_BUBBLE_INSET_H : ASSISTANT_BUBBLE_INSET_H;
  const available: number = Math.floor((maxBubbleW - insetH) * 10) / 10;
  return available > 0 ? available : 0;
}

export function computeInnerBlockMaxWidth(maxContentWidthVp: number, horizontalInsetVp: number): number {
  if (!Number.isFinite(maxContentWidthVp) || maxContentWidthVp <= 0) {
    return 0;
  }
  const safeInset: number = Number.isFinite(horizontalInsetVp) && horizontalInsetVp > 0 ? horizontalInsetVp : 0;
  const available: number = Math.floor((maxContentWidthVp - safeInset) * 10) / 10;
  return available > 0 ? available : 0;
}

export function resolveBulletMarkerWidth(scaledFontSize: number): number {
  const safeFont: number = Number.isFinite(scaledFontSize) && scaledFontSize > 0 ? scaledFontSize : 15;
  return Math.ceil(Math.max(10, safeFont * 0.7));
}

export function resolveTableCellPaddingH(colCount: number, maxContentWidthVp: number): number {
  if (!Number.isFinite(maxContentWidthVp) || maxContentWidthVp <= 0) {
    return 10;
  }
  if (colCount <= 2) {
    return 10;
  }
  if (colCount === 3) {
    return maxContentWidthVp < 260 ? 6 : 8;
  }
  const colBudget: number = maxContentWidthVp / colCount;
  return colBudget < 64 ? 4 : 6;
}

/**
 * Computes the effective rendered font size in vp by combining the fp value passed to Text.fontSize()
 * (already scaled by NuonuoPalette.fs) with the active ArkUI FONT_SCALE environment factor (WithEnv / system).
 */
export function resolveEffectiveFontSizeVp(fontSizeFp: number, envFontScale: number): number {
  const safeFp: number = Number.isFinite(fontSizeFp) && fontSizeFp > 0 ? fontSizeFp : 13.5;
  const safeScale: number = Number.isFinite(envFontScale) && envFontScale > 0 ? envFontScale : 1;
  return Math.round(safeFp * safeScale * 100) / 100;
}

/**
 * Returns the minimum readable inner text width (excluding padding and borders) for each table column in vp.
 * Guarantees at least 2 full CJK glyphs (or 1.5+ wide emoji glyphs) per line when fitted, and comfortable
 * multi-character columns when horizontally scrollable so no cell or last column can clip.
 */
export function resolveTableMinTextWidth(effectiveFontSizeVp: number, scrollableMode: boolean): number {
  const safeFontVp: number = Number.isFinite(effectiveFontSizeVp) && effectiveFontSizeVp > 0
    ? effectiveFontSizeVp
    : 13.5;
  const floorVp: number = scrollableMode ? TABLE_SCROLL_MIN_TEXT_FLOOR_VP : TABLE_FIT_MIN_TEXT_FLOOR_VP;
  const emFactor: number = scrollableMode ? TABLE_SCROLL_MIN_TEXT_EM : TABLE_FIT_MIN_TEXT_EM;
  return Math.max(floorVp, Math.ceil(safeFontVp * emFactor));
}

/**
 * Deterministically resolves bubble table layout from column count, real bubble inner width, and effective cell
 * font size in vp.
 * - Non-bubble / unbounded readers (`maxContentWidthVp <= 0`) stay unbounded (`scrollable: false`, `viewportWidth: 0`).
 * - Regular tables whose columns all meet the readable minimum (accounting for outer borders, cell dividers,
 *   horizontal cell padding, and 4:6 two-column weights) remain fitted with native word wrapping and no Scroll.
 * - Wide tables that cannot fit activate horizontal scrolling with explicit `contentWidth > viewportWidth` while
 *   preserving layout proportions and keeping the viewport strictly inside the bubble.
 */
export function resolveMarkdownTableLayout(
  colCount: number,
  maxContentWidthVp: number,
  effectiveFontSizeVp: number
): MarkdownTableLayout {
  const safeCols: number = Number.isFinite(colCount) ? Math.floor(colCount) : 0;
  if (safeCols <= 0) {
    return DEFAULT_MARKDOWN_TABLE_LAYOUT;
  }
  if (!Number.isFinite(maxContentWidthVp) || maxContentWidthVp <= 0) {
    return {
      scrollable: false,
      viewportWidth: 0,
      contentWidth: 0,
      cellPaddingH: resolveTableCellPaddingH(safeCols, 0),
      minColumnTextWidth: 0,
      columnWidths: []
    };
  }

  const innerViewportW: number = computeInnerBlockMaxWidth(maxContentWidthVp, TABLE_OUTER_BORDER_INSET_H);
  const fittedPadH: number = resolveTableCellPaddingH(safeCols, maxContentWidthVp);
  const fitMinText: number = resolveTableMinTextWidth(effectiveFontSizeVp, false);
  const scrollMinText: number = resolveTableMinTextWidth(effectiveFontSizeVp, true);

  if (safeCols === 2) {
    const totalWeight: number = TABLE_TWO_COL_FIRST_WEIGHT + TABLE_TWO_COL_SECOND_WEIGHT;
    const fittedCol0W: number = (innerViewportW * TABLE_TWO_COL_FIRST_WEIGHT) / totalWeight;
    const fittedCol1W: number = (innerViewportW * TABLE_TWO_COL_SECOND_WEIGHT) / totalWeight;
    const fittedCol0Text: number = fittedCol0W - fittedPadH * 2;
    const fittedCol1Text: number = fittedCol1W - fittedPadH * 2 - TABLE_CELL_BORDER_INSET_H;
    if (fittedCol0Text >= fitMinText && fittedCol1Text >= fitMinText) {
      return {
        scrollable: false,
        viewportWidth: maxContentWidthVp,
        contentWidth: maxContentWidthVp,
        cellPaddingH: fittedPadH,
        minColumnTextWidth: Math.floor(Math.min(fittedCol0Text, fittedCol1Text) * 10) / 10,
        columnWidths: [Math.floor(fittedCol0W * 10) / 10, Math.floor(fittedCol1W * 10) / 10]
      };
    }

    const scrollPadH: number = Math.max(fittedPadH, TABLE_SCROLL_MIN_CELL_PAD_H);
    const minCol0Outer: number = scrollMinText + scrollPadH * 2;
    const minCol1Outer: number = scrollMinText + scrollPadH * 2 + TABLE_CELL_BORDER_INSET_H;
    const reqFromCol0: number = Math.ceil((minCol0Outer * totalWeight) / TABLE_TWO_COL_FIRST_WEIGHT);
    const reqFromCol1: number = Math.ceil((minCol1Outer * totalWeight) / TABLE_TWO_COL_SECOND_WEIGHT);
    const contentW: number = Math.max(reqFromCol0, reqFromCol1, Math.ceil(maxContentWidthVp));
    const col0W: number = Math.floor(((contentW * TABLE_TWO_COL_FIRST_WEIGHT) / totalWeight) * 10) / 10;
    const col1W: number = Math.floor((contentW - col0W) * 10) / 10;
    const actualMinText: number = Math.min(col0W - scrollPadH * 2, col1W - scrollPadH * 2 - TABLE_CELL_BORDER_INSET_H);
    return {
      scrollable: true,
      viewportWidth: maxContentWidthVp,
      contentWidth: contentW,
      cellPaddingH: scrollPadH,
      minColumnTextWidth: Math.floor(actualMinText * 10) / 10,
      columnWidths: [col0W, col1W]
    };
  }

  const borderInset: number = safeCols > 1 ? TABLE_CELL_BORDER_INSET_H : 0;
  const fittedColW: number = innerViewportW / safeCols;
  const fittedColText: number = fittedColW - fittedPadH * 2 - borderInset;
  if (fittedColText >= fitMinText) {
    const roundedColW: number = Math.floor(fittedColW * 10) / 10;
    const cols: Array<number> = [];
    for (let i: number = 0; i < safeCols; i++) {
      cols.push(roundedColW);
    }
    return {
      scrollable: false,
      viewportWidth: maxContentWidthVp,
      contentWidth: maxContentWidthVp,
      cellPaddingH: fittedPadH,
      minColumnTextWidth: Math.floor(fittedColText * 10) / 10,
      columnWidths: cols
    };
  }

  const scrollPadH: number = Math.max(fittedPadH, TABLE_SCROLL_MIN_CELL_PAD_H);
  const colW: number = Math.max(
    scrollMinText + scrollPadH * 2 + borderInset,
    Math.ceil(maxContentWidthVp / safeCols)
  );
  const contentW: number = colW * safeCols;
  const cols: Array<number> = [];
  for (let i: number = 0; i < safeCols; i++) {
    cols.push(colW);
  }
  const actualMinText: number = colW - scrollPadH * 2 - borderInset;
  return {
    scrollable: true,
    viewportWidth: maxContentWidthVp,
    contentWidth: contentW,
    cellPaddingH: scrollPadH,
    minColumnTextWidth: Math.floor(actualMinText * 10) / 10,
    columnWidths: cols
  };
}

export function stripInlineMarks(text: string): string {
  return text
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/`([^`]+)`/g, '$1');
}

function parseTableCells(line: string): Array<string> {
  let trimmed: string = line.trim();
  if (trimmed.indexOf('|') < 0) {
    return [];
  }
  if (trimmed.startsWith('|')) {
    trimmed = trimmed.substring(1);
  }
  if (trimmed.endsWith('|')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  const parts: Array<string> = trimmed.split('|');
  const cells: Array<string> = [];
  for (let i: number = 0; i < parts.length; i++) {
    cells.push(stripInlineMarks(parts[i].trim()));
  }
  return cells;
}

function isTableSeparatorLine(line: string): boolean {
  const trimmed: string = line.trim();
  if (trimmed.indexOf('|') < 0 || trimmed.indexOf('-') < 0) {
    return false;
  }
  const rawCells: Array<string> = parseTableCells(trimmed);
  if (rawCells.length < 2) {
    return false;
  }
  for (let i: number = 0; i < rawCells.length; i++) {
    if (!/^:?-+:?$/.test(rawCells[i])) {
      return false;
    }
  }
  return true;
}

function normalizeTableRow(cells: Array<string>, colCount: number): Array<string> {
  const row: Array<string> = [];
  for (let i: number = 0; i < colCount; i++) {
    if (i < cells.length) {
      row.push(cells[i]);
    } else {
      row.push('');
    }
  }
  return row;
}

export function parseMarkdownBlocks(raw: string): Array<MarkdownBlock> {
  const blocks: Array<MarkdownBlock> = [];
  if (!raw || raw.length === 0) {
    return blocks;
  }
  const normalized: string = raw.replace(/\r\n/g, '\n');
  const lines: Array<string> = normalized.split('\n');
  let inCode: boolean = false;
  let codeLang: string = '';
  let codeLines: Array<string> = [];
  let paraLines: Array<string> = [];

  const flushParagraph = (): void => {
    if (paraLines.length > 0) {
      blocks.push({
        kind: 'paragraph',
        text: paraLines.join('\n'),
        level: 0,
        lang: '',
        rows: []
      });
      paraLines = [];
    }
  };

  for (let i: number = 0; i < lines.length; i++) {
    const line: string = lines[i];
    const trimmed: string = line.trim();

    if (trimmed.startsWith('```')) {
      if (inCode) {
        blocks.push({
          kind: 'code',
          text: codeLines.join('\n'),
          level: 0,
          lang: codeLang,
          rows: []
        });
        codeLines = [];
        codeLang = '';
        inCode = false;
      } else {
        flushParagraph();
        inCode = true;
        codeLang = trimmed.substring(3).trim();
      }
      continue;
    }

    if (inCode) {
      codeLines.push(line);
      continue;
    }

    if (trimmed.length === 0) {
      flushParagraph();
      continue;
    }

    // GFM pipe table detection (header row + separator row + body rows)
    if (i + 1 < lines.length && isTableSeparatorLine(lines[i + 1])) {
      const headerCells: Array<string> = parseTableCells(trimmed);
      if (headerCells.length >= 2) {
        flushParagraph();
        const colCount: number = headerCells.length;
        const rows: Array<Array<string>> = [headerCells];
        let j: number = i + 2;
        while (j < lines.length) {
          const nextTrim: string = lines[j].trim();
          if (nextTrim.length === 0 || nextTrim.indexOf('|') < 0) {
            break;
          }
          if (isTableSeparatorLine(nextTrim)) {
            j += 1;
            continue;
          }
          const bodyCells: Array<string> = parseTableCells(nextTrim);
          if (bodyCells.length < 2) {
            break;
          }
          rows.push(normalizeTableRow(bodyCells, colCount));
          j += 1;
        }
        blocks.push({
          kind: 'table',
          text: `table_${rows.length}x${colCount}`,
          level: colCount,
          lang: '',
          rows: rows
        });
        i = j - 1;
        continue;
      }
    }

    if (trimmed.startsWith('### ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(4)), level: 3, lang: '', rows: [] });
      continue;
    }
    if (trimmed.startsWith('## ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(3)), level: 2, lang: '', rows: [] });
      continue;
    }
    if (trimmed.startsWith('# ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(2)), level: 1, lang: '', rows: [] });
      continue;
    }
    if (trimmed.startsWith('> ')) {
      flushParagraph();
      blocks.push({ kind: 'quote', text: stripInlineMarks(trimmed.substring(2)), level: 0, lang: '', rows: [] });
      continue;
    }
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ') || trimmed.startsWith('• ')) {
      flushParagraph();
      blocks.push({ kind: 'bullet', text: stripInlineMarks(trimmed.substring(2)), level: 0, lang: '', rows: [] });
      continue;
    }
    paraLines.push(stripInlineMarks(line));
  }

  if (inCode && codeLines.length > 0) {
    blocks.push({ kind: 'code', text: codeLines.join('\n'), level: 0, lang: codeLang, rows: [] });
  }
  flushParagraph();
  return blocks;
}

export function hashString32(input: string): string {
  let hash: number = 0x811c9dc5;
  for (let i: number = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return (hash >>> 0).toString(36);
}

export function buildMarkdownBlockKey(block: MarkdownBlock, idx: number): string {
  if (block.kind === 'table') {
    const serializedRows: Array<string> = [];
    for (let r: number = 0; r < block.rows.length; r++) {
      serializedRows.push(block.rows[r].join('\u001f'));
    }
    const payload: string = serializedRows.join('\u001e');
    return `${idx}_table_${block.rows.length}x${block.level}_${payload.length}_${hashString32(payload)}`;
  }
  if (block.kind === 'code') {
    return `${idx}_code_${block.lang}_${block.text.length}_${hashString32(block.text)}`;
  }
  if (block.kind === 'heading') {
    return `${idx}_h${block.level}_${block.text.length}_${hashString32(block.text)}`;
  }
  return `${idx}_${block.kind}_${block.text.length}_${hashString32(block.text)}`;
}

export function buildTableRowKey(blockIdx: number, rowIdx: number, row: Array<string>): string {
  const payload: string = row.join('\u001f');
  return `r_${blockIdx}_${rowIdx}_${row.length}_${payload.length}_${hashString32(payload)}`;
}

export function buildTableCellKey(rowIdx: number, colIdx: number, cell: string): string {
  return `c_${rowIdx}_${colIdx}_${cell.length}_${hashString32(cell)}`;
}
