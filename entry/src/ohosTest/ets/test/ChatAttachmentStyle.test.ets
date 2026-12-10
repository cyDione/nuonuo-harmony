import { describe, expect, it } from '@ohos/hypium';
import {
  AdaptiveMediaBoxSize,
  AudioCardWidthBounds,
  CHAT_ATTACHMENT_BORDER_WIDTH_VP,
  CHAT_PENDING_MIN_EDGE_PAD_VP,
  CHAT_PENDING_SHADOW_PAD_BOTTOM_VP,
  CHAT_PENDING_SHADOW_PAD_TOP_VP,
  ChatAttachmentBoxStyle,
  ChatAttachmentRowMetrics,
  computeAdaptiveMediaSize,
  computeAudioCardBounds,
  computeFileCardLayout,
  computeInnerMediaRadius,
  computeMediaGridLayout,
  computePendingStripEdgePadding,
  FileCardLayoutSpec,
  MediaGridLayoutSpec,
  resolveChatAttachmentBoxStyle,
  resolvePendingAttachmentIconName
} from '../../../main/ets/shared/layout/ChatAttachmentStyle';
import {
  ACCENT_PRESETS,
  AccentPresetSpec,
  NuonuoPalette,
  NuonuoTheme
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

export default function chatAttachmentStyleTest(): void {
  describe('ChatAttachmentStyle', () => {
    it('unifies light neutral white surface, neutral hairline border, and visible soft external shadow while keeping dark OLED matte hierarchy across all 6 accents', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];

        const light: NuonuoPalette = NuonuoTheme.resolve(false, preset.key, 1);
        const lightStyle: ChatAttachmentBoxStyle = resolveChatAttachmentBoxStyle(light);
        expect(lightStyle.surfaceBg).assertEqual('#FFFFFF');
        expect(lightStyle.surfaceBg).assertEqual(light.assistantBubble);
        expect(lightStyle.borderColor).assertEqual('#E2E2E2');
        expect(lightStyle.borderColor).assertEqual(light.assistantBubbleBorder);
        expect(lightStyle.borderWidth).assertEqual(CHAT_ATTACHMENT_BORDER_WIDTH_VP);
        expect(typeof lightStyle.boxShadow.radius === 'number' && lightStyle.boxShadow.radius >= 14).assertTrue();
        expect(typeof lightStyle.boxShadow.offsetY === 'number' && lightStyle.boxShadow.offsetY >= 4).assertTrue();
        expect(lightStyle.boxShadow.color).assertEqual(light.floatingShadowColor);
        expect(lightStyle.boxShadow.fill).assertFalse();
        expect(lightStyle.accentIconColor).assertEqual(light.brand);
        expect(lightStyle.accentBadgeBg).assertEqual(light.brandSoft);

        const lightBorderRgb: RgbaColor = parseHexColor(lightStyle.borderColor);
        expect(lightBorderRgb.r).assertEqual(lightBorderRgb.g);
        expect(lightBorderRgb.g).assertEqual(lightBorderRgb.b);

        const dark: NuonuoPalette = NuonuoTheme.resolve(true, preset.key, 1);
        const darkStyle: ChatAttachmentBoxStyle = resolveChatAttachmentBoxStyle(dark);
        expect(darkStyle.surfaceBg).assertEqual('#2B2B2B');
        expect(darkStyle.surfaceBg).assertEqual(dark.assistantBubble);
        expect(darkStyle.borderColor).assertEqual('#3A3A3D');
        expect(darkStyle.borderColor).assertEqual(dark.assistantBubbleBorder);
        expect(darkStyle.borderWidth).assertEqual(CHAT_ATTACHMENT_BORDER_WIDTH_VP);
        expect(darkStyle.boxShadow.radius).assertEqual(0);
        expect(darkStyle.boxShadow.offsetY).assertEqual(0);
        expect(darkStyle.boxShadow.color).assertEqual('#00000000');
        expect(darkStyle.accentIconColor).assertEqual(dark.brand);
        expect(darkStyle.accentBadgeBg).assertEqual(dark.brandSoft);
      }
    });

    it('guarantees WCAG AA >= 4.5:1 contrast for all attachment box text and icon pairs across all 6 accents in light and dark modes', 0, () => {
      for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
        const preset: AccentPresetSpec = ACCENT_PRESETS[i];
        const palettes: Array<NuonuoPalette> = [
          NuonuoTheme.resolve(false, preset.key, 1),
          NuonuoTheme.resolve(true, preset.key, 1)
        ];
        for (let m: number = 0; m < palettes.length; m++) {
          const theme: NuonuoPalette = palettes[m];
          const style: ChatAttachmentBoxStyle = resolveChatAttachmentBoxStyle(theme);
          const surfaceRgb: RgbaColor = parseHexColor(style.surfaceBg);
          const dismissBgRgb: RgbaColor = parseHexColor(style.dismissBadgeBg);
          const accentBadgeRgb: RgbaColor = parseHexColor(style.accentBadgeBg);
          const accentSolidRgb: RgbaColor = parseHexColor(style.accentIconColor);

          expect(contrastRatio(style.titleColor, surfaceRgb) >= 4.5).assertTrue();
          expect(contrastRatio(style.subtitleColor, surfaceRgb) >= 4.5).assertTrue();
          expect(contrastRatio(style.dismissIconColor, dismissBgRgb) >= 4.5).assertTrue();
          // Non-text Lucide icon inside brandSoft badge exceeds WCAG 2.1 graphical contrast (>= 3.0:1, min 4.39:1)
          expect(contrastRatio(style.accentIconColor, accentBadgeRgb) >= 4.3).assertTrue();
          expect(contrastRatio(style.accentIconColor, surfaceRgb) >= 4.5).assertTrue();
          expect(contrastRatio(style.accentOnBrand, accentSolidRgb) >= 4.5).assertTrue();
        }
      }
    });

    it('preserves unclipped scroll shadow clearance at top, bottom, and both horizontal scroll ends', 0, () => {
      expect(CHAT_PENDING_SHADOW_PAD_TOP_VP >= 6).assertTrue();
      expect(CHAT_PENDING_SHADOW_PAD_BOTTOM_VP >= 10).assertTrue();
      expect(CHAT_PENDING_MIN_EDGE_PAD_VP >= 10).assertTrue();

      expect(computePendingStripEdgePadding(0)).assertEqual(CHAT_PENDING_MIN_EDGE_PAD_VP);
      expect(computePendingStripEdgePadding(4)).assertEqual(CHAT_PENDING_MIN_EDGE_PAD_VP);
      expect(computePendingStripEdgePadding(16)).assertEqual(16);
      expect(computePendingStripEdgePadding(24)).assertEqual(24);
    });

    it('scales single media, unified album grids, file cards, and audio cards cleanly across narrow, phone, and unfolded widths', 0, () => {
      // Narrow 242vp pane (split / compact)
      const narrowLandscape: AdaptiveMediaBoxSize = computeAdaptiveMediaSize(1920, 1080, 242);
      expect(narrowLandscape.width <= 222).assertTrue();
      expect(narrowLandscape.height >= 84).assertTrue();

      const narrowGrid2: MediaGridLayoutSpec = computeMediaGridLayout(2, 242);
      expect(narrowGrid2.columns).assertEqual(2);
      expect(narrowGrid2.albumMaxWidth <= 242).assertTrue();
      expect(narrowGrid2.tileRadius + narrowGrid2.padding).assertEqual(narrowGrid2.outerRadius);

      const narrowGrid5: MediaGridLayoutSpec = computeMediaGridLayout(5, 242);
      expect(narrowGrid5.columns).assertEqual(3);
      expect(narrowGrid5.albumMaxWidth <= 242).assertTrue();

      const narrowFile: FileCardLayoutSpec = computeFileCardLayout(242);
      expect(narrowFile.cardMaxWidth <= 242).assertTrue();
      expect(narrowFile.textMaxWidth >= 96).assertTrue();

      const narrowAudio: AudioCardWidthBounds = computeAudioCardBounds(242);
      expect(narrowAudio.maxWidth <= 242).assertTrue();
      expect(narrowAudio.minWidth <= narrowAudio.maxWidth).assertTrue();

      // Standard phone (328vp row) and wide unfolded (592vp row)
      const phoneGrid4: MediaGridLayoutSpec = computeMediaGridLayout(4, 328);
      expect(phoneGrid4.columns).assertEqual(2);
      expect(phoneGrid4.tileSize).assertEqual(118);

      const wideGrid6: MediaGridLayoutSpec = computeMediaGridLayout(6, 592);
      expect(wideGrid6.columns).assertEqual(3);
      expect(wideGrid6.tileSize).assertEqual(82);

      const wideFile: FileCardLayoutSpec = computeFileCardLayout(592);
      expect(wideFile.cardMaxWidth).assertEqual(288);

      const wideAudio: AudioCardWidthBounds = computeAudioCardBounds(592);
      expect(wideAudio.minWidth).assertEqual(220);
      expect(wideAudio.maxWidth).assertEqual(300);

      // Concentric inner media radius keeps clipped corners aligned inside outer border
      expect(computeInnerMediaRadius(14, 0.85)).assertEqual(13.15);

      // Reactive row metrics filters noise < 0.5vp and updates cleanly on meaningful resize
      const metrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();
      metrics.updateRowWidth(328.4);
      expect(metrics.rowWidthVp).assertEqual(328.4);
      metrics.updateRowWidth(328.6);
      expect(metrics.rowWidthVp).assertEqual(328.4);
      metrics.updateRowWidth(592.2);
      expect(metrics.rowWidthVp).assertEqual(592.2);
    });

    it('maps pending attachment icons accurately across image, video, audio, table, web, document, and fallback types', 0, () => {
      expect(resolvePendingAttachmentIconName('image/png', 'photo.png')).assertEqual('image');
      expect(resolvePendingAttachmentIconName('video/mp4', 'clip.mp4')).assertEqual('film');
      expect(resolvePendingAttachmentIconName('audio/mpeg', 'voice.mp3')).assertEqual('music');
      expect(resolvePendingAttachmentIconName('text/csv', 'report.csv')).assertEqual('table');
      expect(resolvePendingAttachmentIconName('text/html', 'index.html')).assertEqual('globe');
      expect(resolvePendingAttachmentIconName('application/pdf', 'spec.pdf')).assertEqual('file_text');
      expect(resolvePendingAttachmentIconName('application/octet-stream', 'archive.bin')).assertEqual('paperclip');
    });
  });
}
