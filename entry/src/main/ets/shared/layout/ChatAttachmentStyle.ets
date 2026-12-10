import { NuonuoPalette } from '../theme/NuonuoTheme';
import { FormatUtil } from '../utils/FormatUtil';

export const CHAT_ATTACHMENT_BORDER_WIDTH_VP: number = 0.85;
export const CHAT_ATTACHMENT_GRID_TILE_BORDER_WIDTH_VP: number = 0.5;
export const CHAT_ATTACHMENT_CARD_RADIUS_VP: number = 16;
export const CHAT_ATTACHMENT_AUDIO_RADIUS_VP: number = 18;
export const CHAT_ATTACHMENT_MEDIA_RADIUS_VP: number = 14;
export const CHAT_ATTACHMENT_GRID_TILE_RADIUS_VP: number = 10;

export const CHAT_MEDIA_GRID_PAD_VP: number = 6;
export const CHAT_MEDIA_GRID_GAP_VP: number = 5;

// Soft visible external shadow in px for HarmonyOS API 26 ShadowOptions (derived from NuonuoPalette tokens).
// At 3.0x-3.25x phone density, 18px radius ~= 5.5-6vp soft halo and 5px Y offset ~= 1.5-1.7vp subtle lift;
// at 2.0x tablet density, 9vp / 2.5vp remains airy and strictly lighter than floatingShadow() (22px / 8px).
export const CHAT_ATTACHMENT_LIGHT_SHADOW_RADIUS_PX: number = 18;
export const CHAT_ATTACHMENT_LIGHT_SHADOW_OFFSET_Y_PX: number = 5;

// Unclipped shadow clearance inside horizontal Scroll for pending attachment bars (top / bottom / both ends).
export const CHAT_PENDING_SHADOW_PAD_TOP_VP: number = 8;
export const CHAT_PENDING_SHADOW_PAD_BOTTOM_VP: number = 12;
export const CHAT_PENDING_MIN_EDGE_PAD_VP: number = 10;
export const CHAT_PENDING_ATTACH_EXTRA_MARGIN_VP: number = 50;

export interface ChatAttachmentBoxStyle {
  surfaceBg: string;
  borderColor: string;
  borderWidth: number;
  boxShadow: ShadowOptions;
  titleColor: string;
  subtitleColor: string;
  accentIconColor: string;
  accentBadgeBg: string;
  accentOnBrand: string;
  dismissIconColor: string;
  dismissBadgeBg: string;
  mediaPlaceholderBg: string;
  videoFallbackBg: string;
  gridTileBorderColor: string;
  waveInactiveColor: string;
  waveInactiveOpacity: number;
}

export interface AdaptiveMediaBoxSize {
  width: number;
  height: number;
}

export interface MediaGridLayoutSpec {
  columns: number;
  tileSize: number;
  gap: number;
  padding: number;
  albumMaxWidth: number;
  outerRadius: number;
  tileRadius: number;
}

export interface FileCardLayoutSpec {
  cardMaxWidth: number;
  textMaxWidth: number;
}

export interface AudioCardWidthBounds {
  minWidth: number;
  maxWidth: number;
}

/**
 * Reactive container layout metrics passed from ChatAttachmentList to child cards inside ForEach.
 * Observing an @ObservedV2 reference lets mounted attachment cards adapt immediately on fold/unfold
 * or resize without mutating ForEach keys or rebuilding media tiles.
 */
@ObservedV2
export class ChatAttachmentRowMetrics {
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

/**
 * Resolves the unified external drop shadow for chat attachment containers (pending strip chips,
 * standalone file cards, audio player cards, standalone media frames, and multi-media album frames).
 * - Light mode (#F0F0F0 chatCanvas): visible soft external shadow reusing NuonuoPalette.floatingShadowColor
 *   with fill: false so shadows remain crisp and purely exterior.
 * - Dark mode (#000000 OLED chatCanvas): reuses NuonuoPalette.cardShadow() (zero OLED shadow).
 */
export function resolveChatAttachmentShadow(theme: NuonuoPalette): ShadowOptions {
  const baseCardShadow: ShadowOptions = theme.cardShadow();
  if (theme.isDark) {
    return {
      radius: 0,
      color: theme.cardShadowColor,
      offsetX: 0,
      offsetY: 0,
      fill: false
    };
  }
  const baseRadius: number = typeof baseCardShadow.radius === 'number' ? baseCardShadow.radius : 10;
  const baseOffsetY: number = typeof baseCardShadow.offsetY === 'number' ? baseCardShadow.offsetY : 2;
  return {
    radius: Math.max(baseRadius, CHAT_ATTACHMENT_LIGHT_SHADOW_RADIUS_PX),
    color: theme.floatingShadowColor,
    offsetX: 0,
    offsetY: Math.max(baseOffsetY, CHAT_ATTACHMENT_LIGHT_SHADOW_OFFSET_Y_PX),
    fill: false
  };
}

/**
 * Resolves the unified visual tokens for all chat attachment boxes across main chat, side chat,
 * and both sender roles (user and assistant share the exact same container surface, border, and shadow;
 * brand accent is reserved strictly for icons and interactive audio/badge emphasis).
 */
export function resolveChatAttachmentBoxStyle(theme: NuonuoPalette): ChatAttachmentBoxStyle {
  return {
    surfaceBg: theme.assistantBubble,
    borderColor: theme.assistantBubbleBorder,
    borderWidth: CHAT_ATTACHMENT_BORDER_WIDTH_VP,
    boxShadow: resolveChatAttachmentShadow(theme),
    titleColor: theme.textPrimary,
    subtitleColor: theme.textSecondary,
    accentIconColor: theme.brand,
    accentBadgeBg: theme.brandSoft,
    accentOnBrand: theme.onBrand,
    dismissIconColor: theme.textSecondary,
    dismissBadgeBg: theme.isDark ? '#353538' : '#F2F2F2',
    mediaPlaceholderBg: theme.isDark ? theme.subtle : '#F5F5F5',
    videoFallbackBg: theme.isDark ? '#141416' : '#1E1F23',
    gridTileBorderColor: theme.isDark ? '#24FFFFFF' : '#14000000',
    waveInactiveColor: theme.textSecondary,
    waveInactiveOpacity: theme.isDark ? 0.36 : 0.28
  };
}

/**
 * Resolves the Lucide icon name for a pending attachment chip in main/side chat composer bars.
 */
export function resolvePendingAttachmentIconName(mime: string, fileName: string): string {
  if (FormatUtil.isImageAttachment(mime, fileName)) {
    return 'image';
  }
  return FormatUtil.fileIconName(mime, fileName);
}

/**
 * Ensures horizontal Scroll edge padding in pending attachment bars is always wide enough
 * to prevent start/end chip drop shadows from clipping at the scroll viewport boundaries.
 */
export function computePendingStripEdgePadding(preferredEdgePadVp: number): number {
  if (!Number.isFinite(preferredEdgePadVp) || preferredEdgePadVp < CHAT_PENDING_MIN_EDGE_PAD_VP) {
    return CHAT_PENDING_MIN_EDGE_PAD_VP;
  }
  return Math.round(preferredEdgePadVp);
}

/**
 * Computes concentric inner border radius for clipped media layers nested inside a bordered frame.
 */
export function computeInnerMediaRadius(outerRadiusVp: number, borderWidthVp: number): number {
  const inner: number = outerRadiusVp - borderWidthVp;
  return inner > 0 ? Math.round(inner * 100) / 100 : 0;
}

/**
 * Computes responsive single-image / single-video display dimensions while preserving natural aspect
 * ratio and clamping safely within narrow message rows (e.g. 242vp split panes) and wide screens.
 */
export function computeAdaptiveMediaSize(
  natW: number,
  natH: number,
  maxAvailableWidthVp: number = 0,
  defaultW: number = 164,
  defaultH: number = 164
): AdaptiveMediaBoxSize {
  const boundedMaxW: number = Number.isFinite(maxAvailableWidthVp) && maxAvailableWidthVp > 0
    ? Math.max(120, Math.min(236, Math.floor(maxAvailableWidthVp * 0.92)))
    : 236;
  const maxH: number = 256;
  const minW: number = Math.min(92, boundedMaxW);
  const minH: number = 84;
  if (!Number.isFinite(natW) || !Number.isFinite(natH) || natW <= 0 || natH <= 0) {
    const safeDefW: number = Math.min(defaultW, boundedMaxW);
    const scale: number = defaultW > 0 ? safeDefW / defaultW : 1;
    const safeDefH: number = Math.max(minH, Math.round(defaultH * scale));
    return { width: safeDefW, height: safeDefH };
  }
  const rawRatio: number = natW / natH;
  const ratio: number = Math.max(0.52, Math.min(1.92, rawRatio));
  let w: number = 176;
  let h: number = 176;
  if (ratio >= 0.94 && ratio <= 1.06) {
    w = Math.min(176, boundedMaxW);
    h = Math.round(w / ratio);
  } else if (ratio > 1.06) {
    w = Math.min(boundedMaxW, Math.round(184 + (ratio - 1.0) * 68));
    h = Math.round(w / ratio);
  } else {
    h = Math.min(maxH, Math.round(192 + (1.0 - ratio) * 140));
    w = Math.round(h * ratio);
    if (w > boundedMaxW) {
      w = boundedMaxW;
      h = Math.round(w / ratio);
    }
  }
  w = Math.max(minW, Math.min(boundedMaxW, w));
  h = Math.max(minH, Math.min(maxH, h));
  return { width: w, height: h };
}

/**
 * Computes unified album-card grid layout for 2+ media attachments.
 * A single outer bordered + shadowed container wraps crisp inner tiles (zero per-tile drop shadows)
 * so narrow gutters never accumulate dirty stacked shadows, and album width never overflows narrow panes.
 */
export function computeMediaGridLayout(mediaCount: number, maxAvailableWidthVp: number = 0): MediaGridLayoutSpec {
  const columns: number = (mediaCount === 2 || mediaCount === 4) ? 2 : 3;
  const pad: number = CHAT_MEDIA_GRID_PAD_VP;
  const gap: number = CHAT_MEDIA_GRID_GAP_VP;
  const borderInset: number = Math.ceil(CHAT_ATTACHMENT_BORDER_WIDTH_VP * 2);
  const idealTileSize: number = columns === 2 ? 118 : 82;
  const idealAlbumWidth: number = idealTileSize * columns + gap * (columns - 1) + pad * 2 + borderInset;

  let maxAlbumWidth: number = idealAlbumWidth;
  if (Number.isFinite(maxAvailableWidthVp) && maxAvailableWidthVp > 0) {
    maxAlbumWidth = Math.min(idealAlbumWidth, Math.max(140, Math.floor(maxAvailableWidthVp * 0.96)));
  }

  const availableForTiles: number = Math.max(
    columns * 40,
    maxAlbumWidth - pad * 2 - borderInset - gap * (columns - 1)
  );
  const tileSize: number = Math.max(40, Math.min(idealTileSize, Math.floor(availableForTiles / columns)));
  const actualAlbumWidth: number = tileSize * columns + gap * (columns - 1) + pad * 2 + borderInset;

  return {
    columns: columns,
    tileSize: tileSize,
    gap: gap,
    padding: pad,
    albumMaxWidth: actualAlbumWidth,
    outerRadius: CHAT_ATTACHMENT_CARD_RADIUS_VP,
    tileRadius: CHAT_ATTACHMENT_GRID_TILE_RADIUS_VP
  };
}

/**
 * Computes responsive max width for standalone file attachment cards and their multi-line filename column.
 */
export function computeFileCardLayout(maxAvailableWidthVp: number = 0): FileCardLayoutSpec {
  const idealCardMax: number = 288;
  const cardMaxWidth: number = Number.isFinite(maxAvailableWidthVp) && maxAvailableWidthVp > 0
    ? Math.max(168, Math.min(idealCardMax, Math.floor(maxAvailableWidthVp * 0.88)))
    : 264;
  // Horizontal chrome inside file card: left pad (10) + icon badge (36) + gap (10) + right pad (14) + border (2) = 72vp
  const chromeInset: number = 72;
  const textMaxWidth: number = Math.max(96, cardMaxWidth - chromeInset);
  return {
    cardMaxWidth: cardMaxWidth,
    textMaxWidth: textMaxWidth
  };
}

/**
 * Computes responsive width bounds for inline audio player attachment cards.
 */
export function computeAudioCardBounds(maxAvailableWidthVp: number = 0): AudioCardWidthBounds {
  const idealMax: number = 300;
  const maxWidth: number = Number.isFinite(maxAvailableWidthVp) && maxAvailableWidthVp > 0
    ? Math.max(180, Math.min(idealMax, Math.floor(maxAvailableWidthVp * 0.94)))
    : idealMax;
  const minWidth: number = Math.min(220, maxWidth);
  return {
    minWidth: minWidth,
    maxWidth: maxWidth
  };
}
