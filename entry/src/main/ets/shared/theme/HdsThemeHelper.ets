import { ColorMetrics, LengthMetrics, uiMaterial } from '@kit.ArkUI';
import {
  HdsNavigationIconItemStyle,
  HdsNavigationTitleBarStyle,
  ScrollEffectType,
  TitleBarStyleOptions,
  hdsMaterial
} from '@kit.UIDesignKit';
import { StoreHub } from '../../core/store/StoreHub';
import { NuonuoPalette, safeColorMetrics } from './NuonuoTheme';

export type HdsMaterialTier = 'low' | 'medium' | 'high';

let cachedImmersiveSupported: boolean | null = null;
let cachedMaterialType: hdsMaterial.MaterialType | null = null;

export function normalizeHdsMaterialTier(raw?: string): HdsMaterialTier {
  if (raw === 'low' || raw === 'medium' || raw === 'high') {
    return raw;
  }
  return 'high';
}

export function isNativeImmersiveMaterialSupported(): boolean {
  if (cachedImmersiveSupported !== null) {
    return cachedImmersiveSupported;
  }
  try {
    cachedImmersiveSupported = uiMaterial.isImmersiveMaterialSupported();
  } catch (err) {
    cachedImmersiveSupported = false;
  }
  return cachedImmersiveSupported;
}

/**
 * Resolves the native HDS MaterialType: prefers IMMERSIVE when supported by the device so
 * high-performance HDS light-sense glass is always active rather than silently downgraded.
 */
export function resolveHdsMaterialType(): hdsMaterial.MaterialType {
  if (cachedMaterialType !== null) {
    return cachedMaterialType;
  }
  try {
    const types: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
    if (types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) >= 0) {
      cachedMaterialType = hdsMaterial.MaterialType.IMMERSIVE;
      return cachedMaterialType;
    }
  } catch (err) {
    // Fallback to ADAPTIVE when system material query is unavailable
  }
  cachedMaterialType = hdsMaterial.MaterialType.ADAPTIVE;
  return cachedMaterialType;
}

/**
 * Maps the persisted 3-tier user setting to the 3 native HarmonyOS HDS MaterialLevel values:
 * - 'high'   -> EXQUISITE (高 · 精美, highest performance — default)
 * - 'medium' -> GENTLE    (中 · 轻柔)
 * - 'low'    -> SMOOTH    (低 · 流畅)
 *
 * When `tier` is omitted, reads `StoreHub.get().session.hdsMaterialTier` directly so every
 * ArkUI V2 page calling `buildHdsTitleBarStyle(this.theme)` automatically tracks live tier changes.
 */
export function resolveHdsMaterialLevel(tier?: string): hdsMaterial.MaterialLevel {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return hdsMaterial.MaterialLevel.SMOOTH;
  }
  if (effective === 'medium') {
    return hdsMaterial.MaterialLevel.GENTLE;
  }
  return hdsMaterial.MaterialLevel.EXQUISITE;
}

/**
 * Native API 26 ImmersiveMaterial for floating title-bar capsules / circular action buttons.
 * Do NOT combine with opaque backgroundColor, border, or custom shadow when supported.
 */
export function buildHdsCapsuleMaterial(tier?: string, isDark: boolean = false): uiMaterial.ImmersiveMaterial {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: isDark ? 'rgba(30, 31, 35, 0.84)' : 'rgba(255, 255, 255, 0.78)',
      applyShadow: true,
      interactive: false,
      lightEffect: null
    });
  }
  if (effective === 'medium') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: isDark ? 'rgba(30, 31, 35, 0.62)' : undefined,
      applyShadow: true,
      interactive: true
    });
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: isDark ? 'rgba(30, 31, 35, 0.56)' : undefined,
    applyShadow: true,
    interactive: true,
    lightEffect: {}
  });
}

/**
 * Native API 26 ImmersiveMaterial for circular title-bar orbs (e.g. Companion Mochi emblem)
 * matching buildHdsCapsuleMaterial visually while allowing non-clickable orbs to disable press squish.
 */
export function buildHdsOrbMaterial(
  tier?: string,
  isDark: boolean = false,
  interactive: boolean = false
): uiMaterial.ImmersiveMaterial {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: isDark ? 'rgba(30, 31, 35, 0.84)' : 'rgba(255, 255, 255, 0.78)',
      applyShadow: true,
      interactive: false,
      lightEffect: null
    });
  }
  if (effective === 'medium') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: isDark ? 'rgba(30, 31, 35, 0.62)' : undefined,
      applyShadow: true,
      interactive: interactive
    });
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: isDark ? 'rgba(30, 31, 35, 0.56)' : undefined,
    applyShadow: true,
    interactive: interactive,
    lightEffect: interactive ? {} : null
  });
}

/**
 * Native API 26 ImmersiveMaterial for TabSegmentButtonV2.backgroundSystemMaterial hosted inside
 * HdsNavigation.titleBar. Applies a light porcelain / dark OLED glass track tint so the native
 * selected plate keeps crisp single-selection separation across light/dark modes and all 3 tiers.
 */
export function buildHdsSegmentMaterial(tier?: string, isDark: boolean = false): uiMaterial.Material {
  if (!isNativeImmersiveMaterialSupported()) {
    return uiMaterial.Material.empty;
  }
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: isDark ? 'rgba(24, 24, 27, 0.86)' : 'rgba(235, 238, 244, 0.84)',
      applyShadow: true,
      interactive: false,
      lightEffect: null
    });
  }
  if (effective === 'medium') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: isDark ? 'rgba(24, 24, 27, 0.68)' : 'rgba(235, 238, 244, 0.58)',
      applyShadow: true,
      interactive: true
    });
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: isDark ? 'rgba(24, 24, 27, 0.60)' : 'rgba(235, 238, 244, 0.48)',
    applyShadow: true,
    interactive: true,
    lightEffect: {}
  });
}

/**
 * Resolves the native BlurStyle for floating HdsActionBar controls across the 3 HDS material tiers.
 */
export function resolveHdsActionBarBlurStyle(tier?: string): BlurStyle {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return BlurStyle.COMPONENT_ULTRA_THICK;
  }
  if (effective === 'medium') {
    return BlurStyle.COMPONENT_REGULAR;
  }
  return BlurStyle.COMPONENT_ULTRA_THIN;
}

/**
 * Resolves the neutral translucent backgroundColor (ColorMetrics) for floating HdsActionBar controls.
 */
export function resolveHdsActionBarBgColor(theme: NuonuoPalette, tier?: string): ColorMetrics {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return safeColorMetrics(theme.isDark ? '#D91A1B1E' : '#E6FFFFFF');
  }
  if (effective === 'medium') {
    return safeColorMetrics(theme.isDark ? '#991E1F23' : '#B3FFFFFF');
  }
  return safeColorMetrics(theme.isDark ? '#6624252A' : '#85FFFFFF');
}

/**
 * Resolves the native BlurStyle for full-screen / half-modal overlay surfaces across the 3 HDS tiers.
 */
export function resolveHdsOverlayBlurStyle(tier?: string): BlurStyle {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return BlurStyle.Thick;
  }
  if (effective === 'medium') {
    return BlurStyle.Regular;
  }
  return BlurStyle.Thin;
}

/**
 * Resolves the pure neutral translucent tint for overlay / lightbox surfaces across the 3 HDS tiers.
 */
export function resolveHdsOverlayTint(theme: NuonuoPalette, tier?: string): string {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return theme.isDark ? '#E60E0E10' : '#EDF6F7FA';
  }
  if (effective === 'medium') {
    return theme.isDark ? '#C90C0C0E' : '#D4F6F7FA';
  }
  return theme.isDark ? '#AD0A0A0C' : '#BAF6F7FA';
}

/**
 * Native API 26 ImmersiveMaterial for floating File Info bindPopup (Popup supports
 * full-page ImmersiveMaterial across the entire viewport in HarmonyOS API 26).
 */
export function buildHdsInfoPanelMaterial(tier?: string, isDark: boolean = false): uiMaterial.ImmersiveMaterial {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: isDark ? 'rgba(22, 23, 26, 0.88)' : 'rgba(255, 255, 255, 0.88)',
      applyShadow: true,
      lightEffect: null
    });
  }
  if (effective === 'medium') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: isDark ? 'rgba(22, 23, 26, 0.66)' : 'rgba(255, 255, 255, 0.54)',
      applyShadow: true
    });
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: isDark ? 'rgba(22, 23, 26, 0.58)' : 'rgba(255, 255, 255, 0.36)',
    applyShadow: true,
    lightEffect: {}
  });
}

/**
 * Native API 26 ImmersiveMaterial for translucent half-modal sheets (SheetOptions.systemMaterial).
 * Uses translucent styles across all 3 tiers so the sheet never collapses into an opaque slab.
 */
export function buildHdsSheetMaterial(tier?: string, isDark: boolean = false): uiMaterial.ImmersiveMaterial {
  const effective: HdsMaterialTier = normalizeHdsMaterialTier(
    tier !== undefined ? tier : StoreHub.get().session.hdsMaterialTier
  );
  if (effective === 'low') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.THICK,
      materialColor: isDark ? 'rgba(16, 16, 18, 0.72)' : 'rgba(248, 249, 252, 0.76)',
      applyShadow: true
    });
  }
  if (effective === 'medium') {
    return new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.REGULAR,
      materialColor: isDark ? 'rgba(16, 16, 18, 0.44)' : 'rgba(255, 255, 255, 0.36)',
      applyShadow: true
    });
  }
  return new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    materialColor: isDark ? 'rgba(16, 16, 18, 0.24)' : 'rgba(255, 255, 255, 0.18)',
    applyShadow: true
  });
}

/**
 * Unified HDS titleBar style builder for HdsNavigation & HdsNavDestination.
 * Defaults to the user's selected native HDS tier (defaulting to EXQUISITE / highest performance)
 * and lets native HDS immersive glass render behind menu & back buttons when supported.
 */
export function buildHdsTitleBarStyle(
  theme: NuonuoPalette,
  materialLevel?: hdsMaterial.MaterialLevel,
  scrolledLightBg?: string
): TitleBarStyleOptions {
  const resolvedLevel: hdsMaterial.MaterialLevel = materialLevel !== undefined
    ? materialLevel
    : resolveHdsMaterialLevel();
  const immersiveSupported: boolean = isNativeImmersiveMaterialSupported();
  const iconStyle: HdsNavigationIconItemStyle = immersiveSupported
    ? { iconColor: theme.textPrimary }
    : { backgroundColor: theme.topBarButtonBg, iconColor: theme.textPrimary };

  const originalStyle: HdsNavigationTitleBarStyle = {
    backgroundStyle: {
      backgroundColor: '#00000000'
    },
    contentStyle: {
      titleStyle: {
        mainTitleColor: theme.textPrimary,
        subTitleColor: theme.textSecondary
      },
      menuStyle: iconStyle,
      backIconStyle: iconStyle
    }
  };
  const resolvedLightScrolledBg: string = scrolledLightBg !== undefined && scrolledLightBg.length > 0
    ? scrolledLightBg
    : '#E6FFFFFF';
  const scrolledStyle: HdsNavigationTitleBarStyle = {
    backgroundStyle: {
      backgroundColor: theme.isDark ? '#E6000000' : resolvedLightScrolledBg
    },
    contentStyle: {
      titleStyle: {
        mainTitleColor: theme.textPrimary,
        subTitleColor: theme.textSecondary
      },
      menuStyle: iconStyle,
      backIconStyle: iconStyle
    }
  };
  return {
    scrollEffectOpts: {
      enableScrollEffect: true,
      scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
      blurEffectiveStartOffset: LengthMetrics.vp(0),
      blurEffectiveEndOffset: LengthMetrics.vp(20)
    },
    originalStyle: originalStyle,
    scrollEffectStyle: scrolledStyle,
    systemMaterialEffect: {
      materialType: resolveHdsMaterialType(),
      materialLevel: resolvedLevel
    }
  };
}
