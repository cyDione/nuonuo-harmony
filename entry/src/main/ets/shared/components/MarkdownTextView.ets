import { SelectionContainer, SelectionContainerAttribute } from '@kit.ArkUI';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../theme/NuonuoTheme';

interface MarkdownBlock {
  kind: string; // 'heading' | 'quote' | 'bullet' | 'code' | 'paragraph'
  text: string;
  level: number;
  lang: string;
}

function parseMarkdownBlocks(raw: string): Array<MarkdownBlock> {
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
        lang: ''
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
          lang: codeLang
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

    if (trimmed.startsWith('### ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(4)), level: 3, lang: '' });
      continue;
    }
    if (trimmed.startsWith('## ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(3)), level: 2, lang: '' });
      continue;
    }
    if (trimmed.startsWith('# ')) {
      flushParagraph();
      blocks.push({ kind: 'heading', text: stripInlineMarks(trimmed.substring(2)), level: 1, lang: '' });
      continue;
    }
    if (trimmed.startsWith('> ')) {
      flushParagraph();
      blocks.push({ kind: 'quote', text: stripInlineMarks(trimmed.substring(2)), level: 0, lang: '' });
      continue;
    }
    if (trimmed.startsWith('- ') || trimmed.startsWith('* ') || trimmed.startsWith('• ')) {
      flushParagraph();
      blocks.push({ kind: 'bullet', text: stripInlineMarks(trimmed.substring(2)), level: 0, lang: '' });
      continue;
    }
    paraLines.push(stripInlineMarks(line));
  }

  if (inCode && codeLines.length > 0) {
    blocks.push({ kind: 'code', text: codeLines.join('\n'), level: 0, lang: codeLang });
  }
  flushParagraph();
  return blocks;
}

function stripInlineMarks(text: string): string {
  return text
    .replace(/\*\*([^*]+)\*\*/g, '$1')
    .replace(/__([^_]+)__/g, '$1')
    .replace(/`([^`]+)`/g, '$1');
}

/**
 * Selectable rich-text renderer backed by HarmonyOS API 26 SelectionContainer.
 * Enables smooth cross-paragraph text selection and copy inside chat bubbles and briefings.
 */
@ComponentV2
export struct MarkdownTextView {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param content: string;
  @Param textColor: string = '';
  @Param baseFontSize: number = NuonuoTypeScale.BODY;
  @Param useSerifHeadings: boolean = false;
  @Param shrinkWrap: boolean = false;

  private getEffectiveTextColor(): string {
    return this.textColor.length > 0 ? this.textColor : this.theme.textPrimary;
  }

  build() {
    SelectionContainer() {
      Column({ space: 6 }) {
        ForEach(parseMarkdownBlocks(this.content), (block: MarkdownBlock, idx: number) => {
          if (block.kind === 'heading') {
            Text(block.text)
              .fontFamily(this.useSerifHeadings ? NuonuoFont.SERIF : NuonuoFont.SANS)
              .fontSize(this.theme.fs(block.level === 1 ? this.baseFontSize + 3 : this.baseFontSize + 1.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.getEffectiveTextColor())
              .lineHeight(this.theme.fs(this.baseFontSize + 9))
              .width(this.shrinkWrap ? undefined : '100%')
          } else if (block.kind === 'code') {
            Column({ space: 4 }) {
              if (block.lang.length > 0) {
                Text(block.lang)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11))
                  .fontColor(this.theme.textTertiary)
              }
              Text(block.text)
                .fontFamily('monospace')
                .fontSize(this.theme.fs(13))
                .fontColor(this.theme.textPrimary)
                .lineHeight(this.theme.fs(19))
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD, top: NuonuoSpace.SM, bottom: NuonuoSpace.SM })
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.65, color: this.theme.hairline })
          } else if (block.kind === 'quote') {
            Row({ space: NuonuoSpace.SM }) {
              Column()
                .width(2.5)
                .height('100%')
                .backgroundColor(this.theme.brand)
                .borderRadius(2)
              Text(block.text)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(this.baseFontSize - 0.5))
                .fontColor(this.theme.textSecondary)
                .lineHeight(this.theme.fs(this.baseFontSize + 7))
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          } else if (block.kind === 'bullet') {
            Row({ space: 8 }) {
              Text('·')
                .fontSize(this.theme.fs(this.baseFontSize))
                .fontWeight(FontWeight.Bold)
                .fontColor(this.theme.textSecondary)
              Text(block.text)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(this.baseFontSize))
                .fontColor(this.getEffectiveTextColor())
                .lineHeight(this.theme.fs(this.baseFontSize + 8))
                .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          } else {
            Text(block.text)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(this.baseFontSize))
              .fontColor(this.getEffectiveTextColor())
              .lineHeight(this.theme.fs(this.baseFontSize + 8))
              .width(this.shrinkWrap ? undefined : '100%')
          }
        }, (block: MarkdownBlock, idx: number) => `${idx}_${block.kind}_${block.text.length}`)
      }
      .width(this.shrinkWrap ? undefined : '100%')
      .alignItems(HorizontalAlign.Start)
    }
    .copyOption(CopyOptions.LocalDevice)
    .caretColor(this.theme.brand)
    .selectedBackgroundColor(this.theme.brandSoft)
    .width(this.shrinkWrap ? undefined : '100%')
  }
}
