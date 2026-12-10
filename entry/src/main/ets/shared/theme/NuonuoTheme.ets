// Nuonuo Harmony v2 Design Tokens — 1:1 mirror of design-system/nuonuo-harmony/tokens.json
// Crisp Porcelain White Daylight × Muse Conversational Skeleton × Grok OLED Night Quiet
import { text } from '@kit.ArkGraphics2D';
import { ColorMetrics } from '@kit.ArkUI';
import { fileIo } from '@kit.CoreFileKit';

export function safeColorMetrics(color: ResourceColor): ColorMetrics {
  try {
    return ColorMetrics.resourceColor(color);
  } catch (err) {
    return ColorMetrics.rgba(0, 0, 0, 0);
  }
}

export interface AccentSwatch {
  brand: string;
  onBrand: string;
  soft: string;
  border: string;
  halo: string;
}

export interface AccentPresetSpec {
  key: string;
  label: string;
  light: AccentSwatch;
  dark: AccentSwatch;
}

export const ACCENT_PRESETS: Array<AccentPresetSpec> = [
  {
    key: 'berry',
    label: '绯珊瑚',
    light: { brand: '#C83B4E', onBrand: '#FFFFFF', soft: '#FCECEF', border: '#F2C0C7', halo: '#E8828E' },
    dark: { brand: '#E8757E', onBrand: '#141213', soft: '#2C181B', border: '#5E2E36', halo: '#D97A73' }
  },
  {
    key: 'ink',
    label: '徽墨',
    light: { brand: '#1C1E24', onBrand: '#FFFFFF', soft: '#ECEEF2', border: '#CDD1DB', halo: '#8D92A0' },
    dark: { brand: '#E4E4E7', onBrand: '#111214', soft: '#26272B', border: '#4A4C54', halo: '#A1A1AA' }
  },
  {
    key: 'mint',
    label: '鼠尾草',
    light: { brand: '#216A55', onBrand: '#FFFFFF', soft: '#EAF5F1', border: '#B8DFCF', halo: '#6BA892' },
    dark: { brand: '#5CC298', onBrand: '#0E1613', soft: '#162A22', border: '#2D5947', halo: '#4E9F7F' }
  },
  {
    key: 'sea',
    label: '暮海蓝',
    light: { brand: '#265B85', onBrand: '#FFFFFF', soft: '#ECF3F8', border: '#B9D4E8', halo: '#6C98BA' },
    dark: { brand: '#6EA8D6', onBrand: '#0E1419', soft: '#172633', border: '#2F526E', halo: '#5D92BC' }
  },
  {
    key: 'grape',
    label: '雾梅紫',
    light: { brand: '#6A498F', onBrand: '#FFFFFF', soft: '#F3EFF8', border: '#D4C3E6', halo: '#A484BE' },
    dark: { brand: '#B392D4', onBrand: '#151218', soft: '#251D2E', border: '#4D3B63', halo: '#9A7CB8' }
  },
  {
    key: 'slate',
    label: '岩青灰',
    light: { brand: '#475366', onBrand: '#FFFFFF', soft: '#EEF1F5', border: '#C7CFD9', halo: '#8490A3' },
    dark: { brand: '#9AA5B8', onBrand: '#111316', soft: '#1F242C', border: '#414C5E', halo: '#828DA0' }
  }
];

export function findAccentPreset(key: string): AccentPresetSpec {
  const normalized: string = key.trim().toLowerCase();
  for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
    if (ACCENT_PRESETS[i].key === normalized) {
      return ACCENT_PRESETS[i];
    }
  }
  return ACCENT_PRESETS[0];
}

export class NuonuoFont {
  public static readonly SANS: string = 'HarmonyOS Sans';
  // Registered synchronously via @kit.ArkGraphics2D FontCollection.loadFontSync() at launch
  // from HarmonyOS system serif font (/system/fonts/FZShuS-SC.ttf or NotoSerifCJK-Regular.ttc).
  public static readonly SERIF: string = 'NuonuoSerif';
  public static readonly TABULAR_NUMS: string = '"tnum" on';
  private static serifInitialized: boolean = false;

  public static ensureSerifLoaded(): void {
    if (NuonuoFont.serifInitialized) {
      return;
    }
    NuonuoFont.serifInitialized = true;
    const candidates: Array<string> = [
      '/system/fonts/FZShuS-SC.ttf',
      '/sys_prod/fonts/FZShuS-SC.ttf',
      '/system/fonts/NotoSerifCJK-Regular.ttc',
      '/system/fonts/NotoSerif[wdth,wght].ttf'
    ];
    try {
      const collection: text.FontCollection = text.FontCollection.getGlobalInstance();
      for (let i: number = 0; i < candidates.length; i++) {
        const path: string = candidates[i];
        try {
          if (fileIo.accessSync(path)) {
            collection.loadFontSync(NuonuoFont.SERIF, `file://${path}`);
            return;
          }
        } catch (err) {
          // try next candidate
        }
      }
    } catch (err) {
      // gracefully fall back to system default font
    }
  }
}

export class NuonuoSpace {
  public static readonly XS: number = 4;
  public static readonly SM: number = 8;
  public static readonly MD: number = 12;
  public static readonly BASE: number = 16;
  public static readonly LG: number = 20;
  public static readonly XL: number = 24;
  public static readonly XXL: number = 32;
  public static readonly TOUCH_MIN: number = 48;
}

export class NuonuoRadius {
  public static readonly SM: number = 10;
  public static readonly MD: number = 16;
  public static readonly BUBBLE: number = 18;
  public static readonly BUBBLE_TAIL: number = 6;
  public static readonly LG: number = 22;
  public static readonly SHEET: number = 28;
  public static readonly PILL: number = 999;
}

export class NuonuoMotion {
  public static readonly TAP_FEEDBACK_MS: number = 110;
  public static readonly STATE_TRANSITION_MS: number = 220;
}

export class NuonuoTypeScale {
  public static readonly HERO_SERIF: number = 26;
  public static readonly HERO_LINE_HEIGHT: number = 34;
  public static readonly CARD_SERIF: number = 18;
  public static readonly CARD_LINE_HEIGHT: number = 25;
  public static readonly SECTION_TITLE: number = 16;
  public static readonly BODY: number = 15;
  public static readonly BODY_LINE_HEIGHT: number = 23;
  public static readonly LABEL: number = 13.5;
  public static readonly CAPTION: number = 12;
}

const FONT_SCALE_FACTORS: Array<number> = [0.92, 1.0, 1.08, 1.18, 1.28];

@ObservedV2
export class NuonuoPalette {
  public readonly isDark: boolean;
  public readonly accentKey: string;
  public readonly fontScale: number;

  // Surfaces
  public readonly canvas: string;
  public readonly canvasGlow: string;
  public readonly canvasMid: string;
  public readonly canvasEnd: string;
  public readonly chatCanvas: string;
  public readonly card: string;
  public readonly subtle: string;
  public readonly assistantBubble: string;
  public readonly segmentTrack: string;
  public readonly segmentSelected: string;
  public readonly controlTrack: string;
  public readonly activeNeutralBg: string;
  public readonly activeNeutralBorder: string;
  public readonly glassTint: string;
  public readonly topBarButtonBg: string;

  // Borders
  public readonly hairline: string;
  public readonly assistantBubbleBorder: string;
  public readonly borderStrong: string;

  // Typography inks
  public readonly textPrimary: string;
  public readonly textSecondary: string;
  public readonly textTertiary: string;

  // Accents
  public readonly brand: string;
  public readonly onBrand: string;
  public readonly brandSoft: string;
  public readonly brandBorder: string;
  public readonly mochiHalo: string;
  // Night Quiet redline: active dock tab is strictly monochrome snow white (#F4F4F5), never glaring red.
  public readonly dockActive: string;

  // Semantics
  public readonly success: string;
  public readonly successSoft: string;
  public readonly successBorder: string;
  public readonly onlineDot: string;
  public readonly warning: string;
  public readonly warningSoft: string;
  public readonly warningBorder: string;
  public readonly danger: string;
  public readonly dangerSoft: string;
  public readonly dangerBorder: string;

  // Elevation shadows (Figma v27 Porcelain Daylight soft air shadow / OLED zero shadow)
  public readonly cardShadowColor: string;
  public readonly floatingShadowColor: string;

  constructor(isDark: boolean, accentKey: string, fontScaleStep: number) {
    this.isDark = isDark;
    const preset: AccentPresetSpec = findAccentPreset(accentKey);
    this.accentKey = preset.key;
    const clampedStep: number = Math.min(FONT_SCALE_FACTORS.length - 1, Math.max(0, Math.round(fontScaleStep)));
    this.fontScale = FONT_SCALE_FACTORS[clampedStep];
    const swatch: AccentSwatch = isDark ? preset.dark : preset.light;

    if (isDark) {
      this.canvas = '#000000';
      this.canvasGlow = '#000000';
      this.canvasMid = '#000000';
      this.canvasEnd = '#000000';
      this.chatCanvas = '#000000';
      this.card = '#121214';
      this.subtle = '#1C1D20';
      this.assistantBubble = '#2B2B2B';
      this.segmentTrack = '#18181B';
      this.segmentSelected = '#2C2D32';
      this.controlTrack = '#323338';
      this.activeNeutralBg = '#232429';
      this.activeNeutralBorder = '#3A3C42';
      this.glassTint = '#CC141417';
      this.topBarButtonBg = '#E61E1F23';

      this.hairline = '#27282D';
      this.assistantBubbleBorder = '#3A3A3D';
      this.borderStrong = '#3F3F46';

      this.textPrimary = '#F4F4F5';
      this.textSecondary = '#A1A1AA';
      this.textTertiary = '#8A8B94';

      this.brand = swatch.brand;
      this.onBrand = swatch.onBrand;
      this.brandSoft = swatch.soft;
      this.brandBorder = swatch.border;
      this.mochiHalo = swatch.halo;
      this.dockActive = '#F4F4F5';

      this.success = '#5AC18E';
      this.successSoft = '#162B22';
      this.successBorder = '#2B5944';
      this.onlineDot = '#34D399';
      this.warning = '#E8A642';
      this.warningSoft = '#2E2212';
      this.warningBorder = '#5E441E';
      this.danger = '#F26D78';
      this.dangerSoft = '#33181C';
      this.dangerBorder = '#662C34';

      this.cardShadowColor = '#00000000';
      this.floatingShadowColor = '#00000000';
    } else {
      this.canvas = '#F6F7FA';
      this.canvasGlow = '#FFFFFF';
      this.canvasMid = '#FAFBFC';
      this.canvasEnd = '#F4F6FA';
      this.chatCanvas = '#F0F0F0';
      this.card = '#FFFFFF';
      this.subtle = '#EFF1F5';
      this.assistantBubble = '#FFFFFF';
      this.segmentTrack = '#EBEEF4';
      this.segmentSelected = '#FFFFFF';
      this.controlTrack = '#DDE1EC';
      this.activeNeutralBg = '#FFFFFF';
      this.activeNeutralBorder = '#E7E9EF';
      this.glassTint = '#E0FFFFFF';
      this.topBarButtonBg = '#E6FFFFFF';

      this.hairline = '#E7E9EF';
      this.assistantBubbleBorder = '#E2E2E2';
      this.borderStrong = '#D4D8E2';

      this.textPrimary = '#14151A';
      this.textSecondary = '#555966';
      this.textTertiary = '#6A6F7D';

      this.brand = swatch.brand;
      this.onBrand = swatch.onBrand;
      this.brandSoft = swatch.soft;
      this.brandBorder = swatch.border;
      this.mochiHalo = swatch.halo;
      this.dockActive = swatch.brand;

      this.success = '#216A55';
      this.successSoft = '#EAF5F1';
      this.successBorder = '#B8DFCF';
      this.onlineDot = '#10B981';
      this.warning = '#A35208';
      this.warningSoft = '#FDF3E7';
      this.warningBorder = '#F0D1A6';
      this.danger = '#C22A36';
      this.dangerSoft = '#FCECEE';
      this.dangerBorder = '#F2BCC1';

      this.cardShadowColor = '#0D14151A';
      this.floatingShadowColor = '#1714151A';
    }
  }

  public fs(baseFp: number): number {
    return Math.round(baseFp * this.fontScale * 10) / 10;
  }

  public canvasGradientColors(): Array<[ResourceColor, number]> {
    return [
      [this.canvasGlow, 0.0],
      [this.canvasMid, 0.45],
      [this.canvasEnd, 1.0]
    ];
  }

  public cardShadow(): ShadowOptions {
    return {
      radius: this.isDark ? 0 : 10,
      color: this.cardShadowColor,
      offsetX: 0,
      offsetY: this.isDark ? 0 : 2
    };
  }

  public floatingShadow(): ShadowOptions {
    return {
      radius: this.isDark ? 0 : 22,
      color: this.floatingShadowColor,
      offsetX: 0,
      offsetY: this.isDark ? 0 : 8
    };
  }
}

export class NuonuoTheme {
  public static readonly DEFAULT_LIGHT: NuonuoPalette = new NuonuoPalette(false, 'berry', 1);
  public static readonly DEFAULT_DARK: NuonuoPalette = new NuonuoPalette(true, 'berry', 1);

  public static findPreset(key: string): AccentPresetSpec {
    return findAccentPreset(key);
  }

  public static isValidAccent(key: string): boolean {
    const normalized: string = key.trim().toLowerCase();
    for (let i: number = 0; i < ACCENT_PRESETS.length; i++) {
      if (ACCENT_PRESETS[i].key === normalized) {
        return true;
      }
    }
    return false;
  }

  public static resolve(isDark: boolean, accentKey: string, fontScaleStep: number = 1): NuonuoPalette {
    return new NuonuoPalette(isDark, accentKey, fontScaleStep);
  }
}

export interface MarkdownBubbleColorStyle {
  codeBg: string;
  codeBorder: string;
  codeLangColor: string;
  codeLangOpacity: number;
  tableHeaderBg: string;
  tableHeaderTextColor: string;
  tableHeaderOpacity: number;
  quoteTextColor: string;
  quoteOpacity: number;
  bulletMarkerColor: string;
  bulletMarkerOpacity: number;
}

/**
 * Resolves Markdown inner block colors and opacities with targeted light-mode chat-bubble contrast guarantees.
 * - Dark mode and non-bubble readers (e.g. ArtifactPreviewPage) preserve existing colors/opacities verbatim.
 * - Light assistant bubble (#FFFFFF on #F0F0F0 neutral chat canvas) uses pure neutral #F5F5F5 + #E2E2E2 for
 *   code/table headers and textSecondary (#555966) for small language tags/quotes/bullets so every text pair
 *   stays >= 4.5:1 (18.23:1 body, 6.98:1 quote/bullet, 16.72:1 code text, 6.41:1 code lang/table header).
 * - Light user bubble (6 brand fills + #FFFFFF onBrand) keeps brand/onBrand fills and raises muted opacities
 *   so quote, bullet marker, table header, and code language labels stay >= 4.5:1 on all 6 presets.
 */
export function resolveMarkdownBubbleColors(
  theme: NuonuoPalette,
  onAssistantBubble: boolean,
  invertedOnBrand: boolean,
  effectiveTextColor: string
): MarkdownBubbleColorStyle {
  if (invertedOnBrand) {
    const isLightOnBrand: boolean = !theme.isDark;
    const isWhiteInk: boolean = theme.onBrand === '#FFFFFF';
    const tintedBg: string = isWhiteInk ? '#24000000' : '#18000000';
    const tintedBorder: string = isWhiteInk ? '#33FFFFFF' : '#26000000';
    return {
      codeBg: tintedBg,
      codeBorder: tintedBorder,
      codeLangColor: effectiveTextColor,
      codeLangOpacity: isLightOnBrand ? 0.85 : 0.72,
      tableHeaderBg: tintedBg,
      tableHeaderTextColor: effectiveTextColor,
      tableHeaderOpacity: 0.85,
      quoteTextColor: effectiveTextColor,
      quoteOpacity: isLightOnBrand ? 0.95 : 0.86,
      bulletMarkerColor: effectiveTextColor,
      bulletMarkerOpacity: isLightOnBrand ? 0.95 : 0.78
    };
  }
  if (onAssistantBubble && !theme.isDark) {
    return {
      codeBg: '#F5F5F5',
      codeBorder: theme.assistantBubbleBorder,
      codeLangColor: theme.textSecondary,
      codeLangOpacity: 1,
      tableHeaderBg: '#F5F5F5',
      tableHeaderTextColor: theme.textSecondary,
      tableHeaderOpacity: 1,
      quoteTextColor: theme.textSecondary,
      quoteOpacity: 1,
      bulletMarkerColor: theme.textSecondary,
      bulletMarkerOpacity: 1
    };
  }
  return {
    codeBg: theme.subtle,
    codeBorder: theme.hairline,
    codeLangColor: theme.textTertiary,
    codeLangOpacity: 1,
    tableHeaderBg: theme.subtle,
    tableHeaderTextColor: theme.textSecondary,
    tableHeaderOpacity: 1,
    quoteTextColor: theme.textSecondary,
    quoteOpacity: 1,
    bulletMarkerColor: theme.textSecondary,
    bulletMarkerOpacity: 1
  };
}

export interface ChatSidebarColorStyle {
  panelBg: string;
  contentBg: string;
  dividerColor: string;
  activeRowBg: string;
  activeRowBorder: string;
  activeTitleColor: string;
  inactiveTitleColor: string;
  metaColor: string;
}

/**
 * Resolves unfolded Chat HdsSideBar colors directly from folded Chat baseline tokens so left rail
 * and right chat stream share one continuous neutral surface without inventing a separate palette:
 * - Light: #F0F0F0 chatCanvas, #E2E2E2 neutral divider & active rim, #FFFFFF active row, #555966 meta (>= 6.13:1).
 * - Dark: #000000 OLED chatCanvas, #27282D hairline divider, #232429 charcoal active row, #3A3A3D active rim.
 */
export function resolveChatSidebarColors(theme: NuonuoPalette): ChatSidebarColorStyle {
  return {
    panelBg: theme.chatCanvas,
    contentBg: theme.chatCanvas,
    dividerColor: theme.isDark ? theme.hairline : theme.assistantBubbleBorder,
    activeRowBg: theme.isDark ? theme.activeNeutralBg : theme.assistantBubble,
    activeRowBorder: theme.assistantBubbleBorder,
    activeTitleColor: theme.textPrimary,
    inactiveTitleColor: theme.isDark ? theme.textSecondary : theme.textPrimary,
    metaColor: theme.isDark ? theme.textTertiary : theme.textSecondary
  };
}

/**
 * Resolves the stable opaque neutral backdrop for CompanionSheet so folded and unfolded Companion
 * blank areas render the exact same page canvas (#F6F7FA light / #000000 dark) without underlying
 * chat bubbles or split-screen seams bleeding through.
 */
export function resolveCompanionCanvasColor(theme: NuonuoPalette): string {
  return theme.canvas;
}

// ArkUI V2 @Provider / @Consumer cross-file reactive theme key (paired with API 26 WithEnv FONT_SCALE).
export const NUONUO_THEME_KEY: string = 'nuonuoTheme';
