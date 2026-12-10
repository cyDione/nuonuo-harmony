import { describe, expect, it } from '@ohos/hypium';
import {
  ACCENT_PRESETS,
  AccentPresetSpec,
  ChatSidebarColorStyle,
  MarkdownBubbleColorStyle,
  NuonuoPalette,
  NuonuoTheme,
  resolveChatSidebarColors,
  resolveCompanionCanvasColor,
  resolveMarkdownBubbleColors
} from '../../../main/ets/shared/theme/NuonuoTheme';

interface RgbaColor {
  r: number;
  g: number;
  b: number;
  a: number;
}

function parseHexColor(hex: string): RgbaColor {
  const clean: string = hex.startsWith('#') ? hex.substring(1) : hex;
  if (clean.length === 8) {
    return {
      a: parseInt(clean.substring(0, 2), 16) / 255,
      r: parseInt(clean.substring(2, 4), 16),
      g: parseInt(clean.substring(4, 6), 16),
      b: parseInt(clean.substring(6, 8), 16)
    };
  }
  return {
    a: 1,
    r: parseInt(clean.substring(0, 2), 16),
    g: parseInt(clean.substring(2, 4), 16),
    b: parseInt(clean.substring(4, 6), 16)
  };
}

function compositeOver(fg: RgbaColor, bg: RgbaColor, extraAlpha: number = 1): RgbaColor {
  const alpha: number = Math.max(0, Math.min(1, fg.a * extraAlpha));
  return {
    r: fg.r * alpha + bg.r * (1 - alpha),
    g: fg.g * alpha + bg.g * (1 - alpha),
    b: fg.b * alpha + bg.b * (1 - alpha),
    a: 1
  };
}

function relativeLuminance(c: RgbaColor): number {
  const toLinear = (channel: number): number => {
    const s: number = channel / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * toLinear(c.r) + 0.7152 * toLinear(c.g) + 0.0722 * toLinear(c.b);
}

function contrastRatio(fgHex: string, bg: RgbaColor, fgOpacity: number = 1): number {
  const effFg: RgbaColor = compositeOver(parseHexColor(fgHex), bg, fgOpacity);
  const l1: number = relativeLuminance(effFg);
  const l2: number = relativeLuminance(bg);
  const hi: number = Math.max(l1, l2);
  const lo: number = Math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

export default function nuonuoThemeTest(): void {
  describe('NuonuoTheme', () => {
    it('defines pure white light assistant bubbles on neutral #F0F0F0 chatCanvas while preserving other pages, OLED dark, and 6 brand fills', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];

        const light: NuonuoPalette = NuonuoTheme.resolve(false, preset.key, 1);
        expect(light.chatCanvas).assertEqual('#F0F0F0');
        expect(light.assistantBubble).assertEqual('#FFFFFF');
        expect(light.assistantBubbleBorder).assertEqual('#E2E2E2');
        // Non-chat pages keep porcelain daylight canvas untouched
        expect(light.canvas).assertEqual('#F6F7FA');
        expect(light.canvasGlow).assertEqual('#FFFFFF');
        expect(light.canvasMid).assertEqual('#FAFBFC');
        expect(light.canvasEnd).assertEqual('#F4F6FA');
        expect(light.card).assertEqual('#FFFFFF');
        expect(light.subtle).assertEqual('#EFF1F5');
        expect(light.hairline).assertEqual('#E7E9EF');
        expect(light.brand).assertEqual(preset.light.brand);
        expect(light.onBrand).assertEqual(preset.light.onBrand);

        // Verify pure neutral gray (R == G == B, zero blue cast) for light chatCanvas and assistantBubbleBorder
        const chatBgRgb: RgbaColor = parseHexColor(light.chatCanvas);
        expect(chatBgRgb.r).assertEqual(chatBgRgb.g);
        expect(chatBgRgb.g).assertEqual(chatBgRgb.b);
        const asstBorderRgb: RgbaColor = parseHexColor(light.assistantBubbleBorder);
        expect(asstBorderRgb.r).assertEqual(asstBorderRgb.g);
        expect(asstBorderRgb.g).assertEqual(asstBorderRgb.b);

        const dark: NuonuoPalette = NuonuoTheme.resolve(true, preset.key, 1);
        expect(dark.chatCanvas).assertEqual('#000000');
        expect(dark.assistantBubble).assertEqual('#2B2B2B');
        expect(dark.assistantBubbleBorder).assertEqual('#3A3A3D');
        expect(dark.canvas).assertEqual('#000000');
        expect(dark.card).assertEqual('#121214');
        expect(dark.subtle).assertEqual('#1C1D20');
        expect(dark.hairline).assertEqual('#27282D');
        expect(dark.textSecondary).assertEqual('#A1A1AA');
        expect(dark.brand).assertEqual(preset.dark.brand);
        expect(dark.onBrand).assertEqual(preset.dark.onBrand);
      }
    });

    it('keeps all light-mode chat Markdown and #F0F0F0 metadata text pairs >= 4.5:1 across pure-white assistant bubble and all 6 user brand fills', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];
        const light: NuonuoPalette = NuonuoTheme.resolve(false, preset.key, 1);

        // Chat canvas metadata (time dividers, recalled caption, system notice pill)
        const chatCanvasBg: RgbaColor = parseHexColor(light.chatCanvas);
        const noticePillBg: RgbaColor = parseHexColor('#E5E5E5');
        expect(contrastRatio(light.textPrimary, chatCanvasBg) >= 4.5).assertTrue();
        expect(contrastRatio(light.textSecondary, chatCanvasBg) >= 4.5).assertTrue();
        expect(contrastRatio(light.textSecondary, noticePillBg) >= 4.5).assertTrue();

        // Assistant bubble (#FFFFFF) with neutral #F5F5F5 code/table blocks & #E2E2E2 border
        const asstBg: RgbaColor = parseHexColor(light.assistantBubble);
        const asstStyle: MarkdownBubbleColorStyle = resolveMarkdownBubbleColors(light, true, false, light.textPrimary);
        const asstCodeBg: RgbaColor = compositeOver(parseHexColor(asstStyle.codeBg), asstBg);
        const asstTableHdrBg: RgbaColor = compositeOver(parseHexColor(asstStyle.tableHeaderBg), asstBg);

        expect(asstStyle.codeBg).assertEqual('#F5F5F5');
        expect(asstStyle.codeBorder).assertEqual('#E2E2E2');
        expect(asstStyle.tableHeaderBg).assertEqual('#F5F5F5');
        expect(contrastRatio(light.textPrimary, asstBg) >= 4.5).assertTrue();
        expect(contrastRatio(asstStyle.quoteTextColor, asstBg, asstStyle.quoteOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(asstStyle.bulletMarkerColor, asstBg, asstStyle.bulletMarkerOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(asstStyle.tableHeaderTextColor, asstTableHdrBg, asstStyle.tableHeaderOpacity) >= 4.5)
          .assertTrue();
        expect(contrastRatio(asstStyle.codeLangColor, asstCodeBg, asstStyle.codeLangOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(light.textPrimary, asstCodeBg) >= 4.5).assertTrue();

        // User bubble (6 brand fills + #FFFFFF onBrand)
        const userBg: RgbaColor = parseHexColor(light.brand);
        const userStyle: MarkdownBubbleColorStyle = resolveMarkdownBubbleColors(light, false, true, light.onBrand);
        const userCodeBg: RgbaColor = compositeOver(parseHexColor(userStyle.codeBg), userBg);
        const userTableHdrBg: RgbaColor = compositeOver(parseHexColor(userStyle.tableHeaderBg), userBg);

        expect(contrastRatio(light.onBrand, userBg) >= 4.5).assertTrue();
        expect(contrastRatio(userStyle.quoteTextColor, userBg, userStyle.quoteOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(userStyle.bulletMarkerColor, userBg, userStyle.bulletMarkerOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(userStyle.tableHeaderTextColor, userTableHdrBg, userStyle.tableHeaderOpacity) >= 4.5)
          .assertTrue();
        expect(contrastRatio(userStyle.codeLangColor, userCodeBg, userStyle.codeLangOpacity) >= 4.5).assertTrue();
        expect(contrastRatio(light.onBrand, userCodeBg) >= 4.5).assertTrue();
      }
    });

    it('leaves dark mode and non-bubble ArtifactPreview Markdown colors and opacities unchanged', 0, () => {
      const light: NuonuoPalette = NuonuoTheme.resolve(false, 'berry', 1);
      const dark: NuonuoPalette = NuonuoTheme.resolve(true, 'berry', 1);

      const nonBubbleLight: MarkdownBubbleColorStyle = resolveMarkdownBubbleColors(light, false, false, light.textPrimary);
      expect(nonBubbleLight.codeBg).assertEqual('#EFF1F5');
      expect(nonBubbleLight.codeBorder).assertEqual('#E7E9EF');
      expect(nonBubbleLight.codeLangColor).assertEqual('#6A6F7D');
      expect(nonBubbleLight.codeLangOpacity).assertEqual(1);
      expect(nonBubbleLight.tableHeaderBg).assertEqual('#EFF1F5');
      expect(nonBubbleLight.tableHeaderTextColor).assertEqual('#555966');
      expect(nonBubbleLight.tableHeaderOpacity).assertEqual(1);
      expect(nonBubbleLight.quoteOpacity).assertEqual(1);
      expect(nonBubbleLight.bulletMarkerOpacity).assertEqual(1);

      const darkAsst: MarkdownBubbleColorStyle = resolveMarkdownBubbleColors(dark, true, false, dark.textPrimary);
      expect(darkAsst.codeBg).assertEqual('#1C1D20');
      expect(darkAsst.codeBorder).assertEqual('#27282D');
      expect(darkAsst.codeLangColor).assertEqual('#8A8B94');
      expect(darkAsst.codeLangOpacity).assertEqual(1);
      expect(darkAsst.tableHeaderBg).assertEqual('#1C1D20');
      expect(darkAsst.tableHeaderTextColor).assertEqual('#A1A1AA');
      expect(darkAsst.tableHeaderOpacity).assertEqual(1);
      expect(darkAsst.quoteOpacity).assertEqual(1);
      expect(darkAsst.bulletMarkerOpacity).assertEqual(1);

      const darkUser: MarkdownBubbleColorStyle = resolveMarkdownBubbleColors(dark, false, true, dark.onBrand);
      expect(darkUser.codeBg).assertEqual('#18000000');
      expect(darkUser.codeBorder).assertEqual('#26000000');
      expect(darkUser.codeLangOpacity).assertEqual(0.72);
      expect(darkUser.tableHeaderOpacity).assertEqual(0.85);
      expect(darkUser.quoteOpacity).assertEqual(0.86);
      expect(darkUser.bulletMarkerOpacity).assertEqual(0.78);
    });

    it('aligns unfolded Chat HdsSideBar palette to folded chatCanvas with pure neutral rims and WCAG AA contrast across all 6 accents', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];

        const light: NuonuoPalette = NuonuoTheme.resolve(false, preset.key, 1);
        const lightBar: ChatSidebarColorStyle = resolveChatSidebarColors(light);
        expect(lightBar.panelBg).assertEqual(light.chatCanvas);
        expect(lightBar.contentBg).assertEqual(light.chatCanvas);
        expect(lightBar.panelBg).assertEqual('#F0F0F0');
        expect(lightBar.dividerColor).assertEqual('#E2E2E2');
        expect(lightBar.activeRowBg).assertEqual('#FFFFFF');
        expect(lightBar.activeRowBorder).assertEqual('#E2E2E2');

        const lightDividerRgb: RgbaColor = parseHexColor(lightBar.dividerColor);
        expect(lightDividerRgb.r).assertEqual(lightDividerRgb.g);
        expect(lightDividerRgb.g).assertEqual(lightDividerRgb.b);
        const lightRimRgb: RgbaColor = parseHexColor(lightBar.activeRowBorder);
        expect(lightRimRgb.r).assertEqual(lightRimRgb.g);
        expect(lightRimRgb.g).assertEqual(lightRimRgb.b);

        const lightPanelBg: RgbaColor = parseHexColor(lightBar.panelBg);
        const lightActiveBg: RgbaColor = parseHexColor(lightBar.activeRowBg);
        expect(contrastRatio(lightBar.inactiveTitleColor, lightPanelBg) >= 4.5).assertTrue();
        expect(contrastRatio(lightBar.metaColor, lightPanelBg) >= 4.5).assertTrue();
        expect(contrastRatio(lightBar.activeTitleColor, lightActiveBg) >= 4.5).assertTrue();
        expect(contrastRatio(lightBar.metaColor, lightActiveBg) >= 4.5).assertTrue();
        expect(contrastRatio(light.brand, lightActiveBg) >= 4.5).assertTrue();

        const dark: NuonuoPalette = NuonuoTheme.resolve(true, preset.key, 1);
        const darkBar: ChatSidebarColorStyle = resolveChatSidebarColors(dark);
        expect(darkBar.panelBg).assertEqual(dark.chatCanvas);
        expect(darkBar.contentBg).assertEqual(dark.chatCanvas);
        expect(darkBar.panelBg).assertEqual('#000000');
        expect(darkBar.dividerColor).assertEqual('#27282D');
        expect(darkBar.activeRowBg).assertEqual('#232429');
        expect(darkBar.activeRowBorder).assertEqual('#3A3A3D');

        const darkPanelBg: RgbaColor = parseHexColor(darkBar.panelBg);
        const darkActiveBg: RgbaColor = parseHexColor(darkBar.activeRowBg);
        expect(contrastRatio(darkBar.inactiveTitleColor, darkPanelBg) >= 4.5).assertTrue();
        expect(contrastRatio(darkBar.metaColor, darkPanelBg) >= 4.5).assertTrue();
        expect(contrastRatio(darkBar.activeTitleColor, darkActiveBg) >= 4.5).assertTrue();
        expect(contrastRatio(darkBar.metaColor, darkActiveBg) >= 4.5).assertTrue();
        expect(contrastRatio(dark.brand, darkActiveBg) >= 4.5).assertTrue();
      }
    });

    it('provides an opaque neutral CompanionSheet canvas matching page tokens in both light and dark modes', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];

        const light: NuonuoPalette = NuonuoTheme.resolve(false, preset.key, 1);
        const lightCompanionBg: string = resolveCompanionCanvasColor(light);
        expect(lightCompanionBg).assertEqual(light.canvas);
        expect(lightCompanionBg).assertEqual('#F6F7FA');
        const lightBgRgb: RgbaColor = parseHexColor(lightCompanionBg);
        expect(lightBgRgb.a).assertEqual(1);
        expect(contrastRatio(light.textPrimary, lightBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(light.textSecondary, lightBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(light.textTertiary, lightBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(light.danger, lightBgRgb) >= 4.5).assertTrue();

        const dark: NuonuoPalette = NuonuoTheme.resolve(true, preset.key, 1);
        const darkCompanionBg: string = resolveCompanionCanvasColor(dark);
        expect(darkCompanionBg).assertEqual(dark.canvas);
        expect(darkCompanionBg).assertEqual('#000000');
        const darkBgRgb: RgbaColor = parseHexColor(darkCompanionBg);
        expect(darkBgRgb.a).assertEqual(1);
        expect(contrastRatio(dark.textPrimary, darkBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(dark.textSecondary, darkBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(dark.textTertiary, darkBgRgb) >= 4.5).assertTrue();
        expect(contrastRatio(dark.danger, darkBgRgb) >= 4.5).assertTrue();
      }
    });
  });
}
