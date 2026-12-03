// Nuonuo Harmony v2 Design Tokens — 1:1 mirror of design-system/nuonuo-harmony/tokens.json
// Crisp Porcelain White Daylight × Muse Conversational Skeleton × Grok OLED Night Quiet
import { ColorMetrics } from '@kit.ArkUI';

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
    light: { brand: '#C83B4E', onBrand: '#FFFFFF', soft: '#FCECEF', halo: '#E8828E' },
    dark: { brand: '#E8757E', onBrand: '#141312', soft: '#2A181B', halo: '#D97A73' }
  },
  {
    key: 'ink',
    label: '徽墨',
    light: { brand: '#1C1E24', onBrand: '#FFFFFF', soft: '#ECEEF2', halo: '#8D92A0' },
    dark: { brand: '#E4E4E7', onBrand: '#111214', soft: '#242529', halo: '#A1A1AA' }
  },
  {
    key: 'mint',
    label: '鼠尾草',
    light: { brand: '#216A55', onBrand: '#FFFFFF', soft: '#EAF5F1', halo: '#6BA892' },
    dark: { brand: '#5CC298', onBrand: '#101614', soft: '#152620', halo: '#4E9F7F' }
  },
  {
    key: 'sea',
    label: '暮海蓝',
    light: { brand: '#265B85', onBrand: '#FFFFFF', soft: '#ECF3F8', halo: '#6C98BA' },
    dark: { brand: '#6EA8D6', onBrand: '#101418', soft: '#16222C', halo: '#5D92BC' }
  },
  {
    key: 'grape',
    label: '雾梅紫',
    light: { brand: '#6A498F', onBrand: '#FFFFFF', soft: '#F3EFF8', halo: '#A484BE' },
    dark: { brand: '#B392D4', onBrand: '#151218', soft: '#231B2B', halo: '#9A7CB8' }
  },
  {
    key: 'slate',
    label: '岩青灰',
    light: { brand: '#475366', onBrand: '#FFFFFF', soft: '#EEF1F5', halo: '#8490A3' },
    dark: { brand: '#9AA5B8', onBrand: '#111316', soft: '#1D2128', halo: '#828DA0' }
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
  public static readonly SERIF: string = 'Newsreader, Noto Serif CJK SC, Songti SC, serif';
  public static readonly TABULAR_NUMS: string = '"tnum" on';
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
  public readonly card: string;
  public readonly subtle: string;
  public readonly glassTint: string;

  // Borders
  public readonly hairline: string;
  public readonly borderStrong: string;

  // Typography inks
  public readonly textPrimary: string;
  public readonly textSecondary: string;
  public readonly textTertiary: string;

  // Accents
  public readonly brand: string;
  public readonly onBrand: string;
  public readonly brandSoft: string;
  public readonly mochiHalo: string;
  // Night Quiet redline: active dock tab is strictly monochrome snow white (#F4F4F5), never glaring red.
  public readonly dockActive: string;

  // Semantics
  public readonly success: string;
  public readonly successSoft: string;
  public readonly warning: string;
  public readonly warningSoft: string;
  public readonly danger: string;
  public readonly dangerSoft: string;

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
      this.card = '#111214';
      this.subtle = '#1B1C20';
      this.glassTint = '#CC121316';

      this.hairline = '#27282D';
      this.borderStrong = '#3A3C44';

      this.textPrimary = '#F4F4F5';
      this.textSecondary = '#A1A1AA';
      this.textTertiary = '#8A8B94';

      this.brand = swatch.brand;
      this.onBrand = swatch.onBrand;
      this.brandSoft = swatch.soft;
      this.mochiHalo = swatch.halo;
      this.dockActive = '#F4F4F5';

      this.success = '#5AC18E';
      this.successSoft = '#13261E';
      this.warning = '#E8A642';
      this.warningSoft = '#291E0F';
      this.danger = '#F26D78';
      this.dangerSoft = '#2C1518';
    } else {
      this.canvas = '#F6F7FA';
      this.canvasGlow = '#FFFFFF';
      this.card = '#FFFFFF';
      this.subtle = '#EFF1F5';
      this.glassTint = '#E0FFFFFF';

      this.hairline = '#E7E9EF';
      this.borderStrong = '#D4D8E2';

      this.textPrimary = '#14151A';
      this.textSecondary = '#555966';
      this.textTertiary = '#6A6F7D';

      this.brand = swatch.brand;
      this.onBrand = swatch.onBrand;
      this.brandSoft = swatch.soft;
      this.mochiHalo = swatch.halo;
      this.dockActive = swatch.brand;

      this.success = '#216A55';
      this.successSoft = '#EAF5F1';
      this.warning = '#A35208';
      this.warningSoft = '#FDF3E7';
      this.danger = '#C22A36';
      this.dangerSoft = '#FCECEE';
    }
  }

  public fs(baseFp: number): number {
    return Math.round(baseFp * this.fontScale * 10) / 10;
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

// ArkUI V2 @Provider / @Consumer cross-file reactive theme key (paired with API 26 WithEnv FONT_SCALE).
export const NUONUO_THEME_KEY: string = 'nuonuoTheme';
