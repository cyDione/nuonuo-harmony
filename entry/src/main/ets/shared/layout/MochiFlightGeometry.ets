/**
 * Pure, zero-UI-dependency geometry and transform helpers for the single shared Mochi BuilderNode,
 * centered carrier scaling, scaled-parent inverse mapping, and 1:1 flight interpolation.
 * Shared by MochiNodeBridge, NuonuoShell, and Hypium unit tests.
 */
import {
  CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP,
  CHAT_HEADER_MOCHI_HEIGHT_VP,
  CHAT_HEADER_MOCHI_WIDTH_VP,
  CHAT_HEADER_TOP_PADDING_VP,
  COMPANION_EDGE_PADDING_VP,
  COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP,
  COMPANION_MOCHI_SLOT_SIZE_VP,
  DOCK_BANNER_MOCHI_SLOT_SIZE_VP,
  DOCK_IDLE_MOCHI_SLOT_SIZE_VP,
  DOCK_ORB_MOCHI_SLOT_SIZE_VP,
  MochiSlotKey,
  STANDARD_TITLE_BAR_HEIGHT_VP,
  isChatTitleMochiSlot
} from './ChatChromePolicy';

export const MOCHI_VIEWBOX_WIDTH: number = 36;
export const MOCHI_VIEWBOX_HEIGHT: number = 26;

// Fixed intrinsic layout size of the single migrating Mochi BuilderNode across every host & flight slot.
// Keeping this size invariant eliminates 1-frame stale-size/top-left jumps during cross-container migration
// and guarantees crisp downscaling (never blurry upscaling) at all target slot sizes.
export const MOCHI_CANONICAL_WIDTH_VP: number = CHAT_HEADER_MOCHI_WIDTH_VP;
export const MOCHI_CANONICAL_HEIGHT_VP: number = CHAT_HEADER_MOCHI_HEIGHT_VP;

export const SHELL_NAV_BACKDROP_SCALE_DELTA: number = 0.035;

export interface SizeVp {
  width: number;
  height: number;
}

export interface MeasuredRectVp {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
}

export interface FlightMochiTransform {
  translateX: number;
  translateY: number;
  scale: number;
  centerX: number;
  centerY: number;
}

export interface MorphCardFrame {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
  opacity: number;
  contentScale: number;
  contentOpacity: number;
}

export function clampUnit(value: number): number {
  if (!Number.isFinite(value) || value <= 0) {
    return 0;
  }
  if (value >= 1) {
    return 1;
  }
  return value;
}

/**
 * Returns the default expected slot box (in vp) for each Mochi host slot.
 */
export function resolveDefaultMochiSlotSize(slot: MochiSlotKey): SizeVp {
  if (isChatTitleMochiSlot(slot) || slot === 'flight') {
    return { width: MOCHI_CANONICAL_WIDTH_VP, height: MOCHI_CANONICAL_HEIGHT_VP };
  }
  if (slot === 'companion') {
    return { width: COMPANION_MOCHI_SLOT_SIZE_VP, height: COMPANION_MOCHI_SLOT_SIZE_VP };
  }
  if (slot === 'dock_orb') {
    return { width: DOCK_ORB_MOCHI_SLOT_SIZE_VP, height: DOCK_ORB_MOCHI_SLOT_SIZE_VP };
  }
  if (slot === 'dock_idle') {
    return { width: DOCK_IDLE_MOCHI_SLOT_SIZE_VP, height: DOCK_IDLE_MOCHI_SLOT_SIZE_VP };
  }
  return { width: DOCK_BANNER_MOCHI_SLOT_SIZE_VP, height: DOCK_BANNER_MOCHI_SLOT_SIZE_VP };
}

/**
 * Computes the exact rendered official Mochi graphic box (preserving the 36:26 viewBox)
 * inside any container slot of size (slotWidthVp, slotHeightVp).
 */
export function computeMochiRenderedGraphicSize(slotWidthVp: number, slotHeightVp: number): SizeVp {
  if (!Number.isFinite(slotWidthVp) || !Number.isFinite(slotHeightVp) || slotWidthVp <= 0 || slotHeightVp <= 0) {
    return { width: 0, height: 0 };
  }
  const graphicScale: number = Math.min(
    slotWidthVp / MOCHI_VIEWBOX_WIDTH,
    slotHeightVp / MOCHI_VIEWBOX_HEIGHT
  );
  return {
    width: MOCHI_VIEWBOX_WIDTH * graphicScale,
    height: MOCHI_VIEWBOX_HEIGHT * graphicScale
  };
}

/**
 * Computes the exact uniform scale factor to apply to the fixed canonical (67.6x49.4vp) Mochi
 * BuilderNode so its rendered 36:26 graphic matches a host slot of (slotWidthVp, slotHeightVp)
 * pixel-for-pixel with zero aspect distortion and zero arbitrary upper clamp.
 */
export function computeMochiUniformScaleForSlot(slotWidthVp: number, slotHeightVp: number): number {
  if (!Number.isFinite(slotWidthVp) || !Number.isFinite(slotHeightVp) || slotWidthVp <= 0 || slotHeightVp <= 0) {
    return 1;
  }
  const slotGraphicScale: number = Math.min(
    slotWidthVp / MOCHI_VIEWBOX_WIDTH,
    slotHeightVp / MOCHI_VIEWBOX_HEIGHT
  );
  const canonicalGraphicScale: number = Math.min(
    MOCHI_CANONICAL_WIDTH_VP / MOCHI_VIEWBOX_WIDTH,
    MOCHI_CANONICAL_HEIGHT_VP / MOCHI_VIEWBOX_HEIGHT
  );
  if (canonicalGraphicScale <= 0) {
    return 1;
  }
  return slotGraphicScale / canonicalGraphicScale;
}

/**
 * Builds a validated vp-space rect from two transformed corner points (local (0,0) and (layoutW,layoutH)).
 */
export function rectFromTransformedCorners(
  p0x: number,
  p0y: number,
  p1x: number,
  p1y: number,
  fallbackRadius: number
): MeasuredRectVp | null {
  if (!Number.isFinite(p0x) || !Number.isFinite(p0y) || !Number.isFinite(p1x) || !Number.isFinite(p1y)) {
    return null;
  }
  const width: number = Math.abs(p1x - p0x);
  const height: number = Math.abs(p1y - p0y);
  if (width < 4 || height < 4) {
    return null;
  }
  const x: number = Math.min(p0x, p1x);
  const y: number = Math.min(p0y, p1y);
  const maxR: number = Math.min(width, height) * 0.5;
  const radius: number = Number.isFinite(fallbackRadius) && fallbackRadius > 0
    ? Math.min(fallbackRadius, maxR)
    : maxR;
  return {
    x: x,
    y: y,
    width: width,
    height: height,
    radius: radius
  };
}

/**
 * Inverts an axis-aligned ancestor scale transform around a known pivot point in the same
 * coordinate space (e.g., HdsNavigation backdrop scale around shell center or pressed pill center).
 */
export function unscaleRectAroundPivot(
  rect: MeasuredRectVp,
  scaleX: number,
  scaleY: number,
  pivotX: number,
  pivotY: number
): MeasuredRectVp {
  if (!Number.isFinite(scaleX) || !Number.isFinite(scaleY) || scaleX <= 0.05 || scaleY <= 0.05) {
    return rect;
  }
  const cx: number = rect.x + rect.width * 0.5;
  const cy: number = rect.y + rect.height * 0.5;
  const restoredCx: number = pivotX + (cx - pivotX) / scaleX;
  const restoredCy: number = pivotY + (cy - pivotY) / scaleY;
  const restoredW: number = rect.width / scaleX;
  const restoredH: number = rect.height / scaleY;
  return {
    x: restoredCx - restoredW * 0.5,
    y: restoredCy - restoredH * 0.5,
    width: restoredW,
    height: restoredH,
    radius: Math.min(rect.radius / Math.min(scaleX, scaleY), Math.min(restoredW, restoredH) * 0.5)
  };
}

/**
 * Restores a node's unscaled layout size while preserving its exact center (valid when scaling
 * is centered on the node itself, such as a concentric circular orb press).
 */
export function restoreCenteredLayoutSize(
  rect: MeasuredRectVp,
  layoutWidthVp: number,
  layoutHeightVp: number
): MeasuredRectVp {
  if (!Number.isFinite(layoutWidthVp) || !Number.isFinite(layoutHeightVp) ||
    layoutWidthVp <= 0 || layoutHeightVp <= 0) {
    return rect;
  }
  const cx: number = rect.x + rect.width * 0.5;
  const cy: number = rect.y + rect.height * 0.5;
  return {
    x: cx - layoutWidthVp * 0.5,
    y: cy - layoutHeightVp * 0.5,
    width: layoutWidthVp,
    height: layoutHeightVp,
    radius: Math.min(rect.radius, Math.min(layoutWidthVp, layoutHeightVp) * 0.5)
  };
}

/**
 * Computes the exact GPU translate + uniform scale for the fixed 67.6x49.4vp flight layer
 * so both endpoints (progress = 0 and progress = 1) share the EXACT center and rendered
 * graphic scale of the origin and target Mochi slots with zero frame-0 handoff delta.
 */
export function computeFlightMochiTransform(
  origin: MeasuredRectVp,
  target: MeasuredRectVp,
  progress: number
): FlightMochiTransform {
  const p: number = clampUnit(progress);
  const originCx: number = origin.x + origin.width * 0.5;
  const originCy: number = origin.y + origin.height * 0.5;
  const targetCx: number = target.x + target.width * 0.5;
  const targetCy: number = target.y + target.height * 0.5;

  const centerX: number = originCx + (targetCx - originCx) * p;
  const centerY: number = originCy + (targetCy - originCy) * p;

  const originScale: number = computeMochiUniformScaleForSlot(origin.width, origin.height);
  const targetScale: number = computeMochiUniformScaleForSlot(target.width, target.height);
  const scale: number = originScale + (targetScale - originScale) * p;

  return {
    translateX: centerX - MOCHI_CANONICAL_WIDTH_VP * 0.5,
    translateY: centerY - MOCHI_CANONICAL_HEIGHT_VP * 0.5,
    scale: scale,
    centerX: centerX,
    centerY: centerY
  };
}

/**
 * Computes the backdrop scale applied to HdsNavigation while Companion opens/closes.
 * Disabled when reduceMotion is active so layout & motion stay calm and stationary.
 */
export function resolveNavBackdropScale(progress: number, reduceMotion: boolean): number {
  if (reduceMotion) {
    return 1.0;
  }
  return 1.0 - SHELL_NAV_BACKDROP_SCALE_DELTA * clampUnit(progress);
}

/**
 * Computes the expanding/shrinking Companion morph card frame relative to nuonuo_shell_root.
 * Preserves the real origin card radius (e.g. 36.4vp for Chat's 72.8vp circle, 28vp for 56vp miniBar orb).
 */
export function computeMorphCardFrame(
  originCard: MeasuredRectVp,
  shellWidthVp: number,
  fullScreenHeightVp: number,
  pageTopInWindowVp: number,
  progress: number,
  reduceMotion: boolean
): MorphCardFrame {
  const p: number = clampUnit(progress);
  const safeW: number = Math.max(1, shellWidthVp);
  const safeH: number = Math.max(1, fullScreenHeightVp);
  const targetY: number = -Math.max(0, pageTopInWindowVp);

  if (reduceMotion) {
    return {
      x: 0,
      y: targetY,
      width: safeW,
      height: safeH,
      radius: 0,
      opacity: p,
      contentScale: 1,
      contentOpacity: p
    };
  }

  const x: number = originCard.x * (1 - p);
  const y: number = originCard.y + (targetY - originCard.y) * p;
  const width: number = originCard.width + (safeW - originCard.width) * p;
  const height: number = originCard.height + (safeH - originCard.height) * p;

  const startRadius: number = originCard.radius > 0
    ? Math.min(originCard.radius, Math.min(originCard.width, originCard.height) * 0.5)
    : 28;
  const midRadius: number = Math.min(startRadius, 24);
  let radius: number = 0;
  if (p <= 0.85) {
    radius = startRadius - (startRadius - midRadius) * (p / 0.85);
  } else {
    const tEnd: number = (p - 0.85) / 0.15;
    radius = Math.max(0, midRadius * (1 - tEnd * tEnd));
  }

  const opacity: number = clampUnit(p / 0.14);
  const contentScale: number = Math.max(0.22, Math.min(1, width / safeW));
  const contentOpacity: number = clampUnit((p - 0.18) / 0.34);

  return {
    x: x,
    y: y,
    width: width,
    height: height,
    radius: radius,
    opacity: opacity,
    contentScale: contentScale,
    contentOpacity: contentOpacity
  };
}

/**
 * Derives the enclosing origin card rect from a measured Mochi slot rect when the outer
 * card node itself wasn't directly measured.
 */
export function deriveOriginCardRectFromMochi(
  slot: MochiSlotKey,
  mochiRect: MeasuredRectVp,
  fallbackPillWidth: number
): MeasuredRectVp {
  const cx: number = mochiRect.x + mochiRect.width * 0.5;
  const cy: number = mochiRect.y + mochiRect.height * 0.5;
  if (isChatTitleMochiSlot(slot)) {
    const d: number = CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP;
    return {
      x: cx - d * 0.5,
      y: cy - d * 0.5,
      width: d,
      height: d,
      radius: d * 0.5
    };
  }
  if (slot === 'dock_orb') {
    return {
      x: cx - 28,
      y: cy - 28,
      width: 56,
      height: 56,
      radius: 28
    };
  }
  const pillW: number = fallbackPillWidth >= 80 ? fallbackPillWidth : 284;
  return {
    x: mochiRect.x - 10,
    y: cy - 28,
    width: pillW,
    height: 56,
    radius: 28
  };
}

/**
 * Validates a measured 'nuonuo_companion_mochi_slot' rect.
 * Accepts the 36x36vp target slot cleanly while rejecting collapsed morph frames or full-bar rects.
 */
export function isValidCompanionTargetRect(rect: MeasuredRectVp | null): boolean {
  if (rect === null) {
    return false;
  }
  return Number.isFinite(rect.x) &&
    Number.isFinite(rect.y) &&
    rect.width >= 20 &&
    rect.width <= 64 &&
    rect.height >= 20 &&
    rect.height <= 64;
}

/**
 * Fallback rect for CompanionSheet's 'nuonuo_companion_mochi_slot' relative to nuonuo_shell_root
 * aligned with CompanionTitleBar's native 56vp HdsNavigation MINI titleBar (36x36vp square carrier
 * centered inside the 40x40vp circular glass orb, symmetric 16vp edgePad across all widths).
 */
export function buildCompanionTargetFallbackRect(
  topSafeAreaVp: number,
  pageTopInWindowVp: number,
  _shellWidthVp: number = 390
): MeasuredRectVp {
  const topBleed: number = Math.max(0, pageTopInWindowVp);
  const safeTop: number = Math.max(0, Math.max(topSafeAreaVp, topBleed));
  const inset: number = (COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP - COMPANION_MOCHI_SLOT_SIZE_VP) * 0.5;
  const verticalOffset: number = (STANDARD_TITLE_BAR_HEIGHT_VP - COMPANION_MOCHI_SLOT_SIZE_VP) * 0.5;
  return {
    x: COMPANION_EDGE_PADDING_VP + inset,
    y: Math.max(verticalOffset, safeTop - topBleed + verticalOffset),
    width: COMPANION_MOCHI_SLOT_SIZE_VP,
    height: COMPANION_MOCHI_SLOT_SIZE_VP,
    radius: COMPANION_MOCHI_SLOT_SIZE_VP * 0.5
  };
}

/**
 * Fallback rect for the centered Chat top 67.6x49.4vp Mochi slot inside its 72.8x72.8vp circle
 * relative to nuonuo_shell_root.
 */
export function buildTitleChatFallbackMochiRect(
  shellWidthVp: number,
  topSafeAreaVp: number,
  isUnfolded: boolean,
  sideBarWidthVp: number
): MeasuredRectVp {
  const safeW: number = Math.max(320, shellWidthVp);
  const centerX: number = isUnfolded
    ? sideBarWidthVp + (safeW - sideBarWidthVp) * 0.5
    : safeW * 0.5;
  const circleTopY: number = Math.max(0, topSafeAreaVp) + CHAT_HEADER_TOP_PADDING_VP;
  const centerY: number = circleTopY + CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP * 0.5;
  return {
    x: centerX - CHAT_HEADER_MOCHI_WIDTH_VP * 0.5,
    y: centerY - CHAT_HEADER_MOCHI_HEIGHT_VP * 0.5,
    width: CHAT_HEADER_MOCHI_WIDTH_VP,
    height: CHAT_HEADER_MOCHI_HEIGHT_VP,
    radius: CHAT_HEADER_MOCHI_HEIGHT_VP * 0.5
  };
}

/**
 * Returns true when two MeasuredRectVp snapshots match within toleranceVp across origin, size, and radius.
 * Used to avoid redundant @Local snapshot writes during idle pre-positioning.
 */
export function areRectsNearlyEqual(
  a: MeasuredRectVp,
  b: MeasuredRectVp,
  toleranceVp: number = 0.25
): boolean {
  return Math.abs(a.x - b.x) <= toleranceVp &&
    Math.abs(a.y - b.y) <= toleranceVp &&
    Math.abs(a.width - b.width) <= toleranceVp &&
    Math.abs(a.height - b.height) <= toleranceVp &&
    Math.abs(a.radius - b.radius) <= toleranceVp;
}

/**
 * Verifies via actual measured transformed bounds (two-corner FrameNode.convertPosition in nuonuo_shell_root)
 * that the persistent 67.6x49.4vp flight layer is already parked at the exact center and uniform 36:26 scale
 * of a resting host slot before migrating the single shared Mochi BuilderNode and revealing flight.
 */
export function isFlightLayerAlignedWithSlot(
  flightRect: MeasuredRectVp | null,
  slotRect: MeasuredRectVp | null,
  toleranceVp: number = 1.0
): boolean {
  if (flightRect === null || slotRect === null) {
    return false;
  }
  const fCx: number = flightRect.x + flightRect.width * 0.5;
  const fCy: number = flightRect.y + flightRect.height * 0.5;
  const sCx: number = slotRect.x + slotRect.width * 0.5;
  const sCy: number = slotRect.y + slotRect.height * 0.5;
  if (Math.abs(fCx - sCx) > toleranceVp || Math.abs(fCy - sCy) > toleranceVp) {
    return false;
  }
  const expectedScale: number = computeMochiUniformScaleForSlot(slotRect.width, slotRect.height);
  const expectedW: number = MOCHI_CANONICAL_WIDTH_VP * expectedScale;
  const expectedH: number = MOCHI_CANONICAL_HEIGHT_VP * expectedScale;
  return Math.abs(flightRect.width - expectedW) <= toleranceVp &&
    Math.abs(flightRect.height - expectedH) <= toleranceVp;
}
