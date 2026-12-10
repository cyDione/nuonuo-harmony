import {
  COMPANION_EDGE_PADDING_VP,
  COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP,
  COMPANION_MOCHI_SLOT_SIZE_VP,
  NATIVE_TITLE_BAR_ACTION_SIZE_VP,
  STANDARD_TITLE_BAR_HEIGHT_VP
} from '../../shared/layout/ChatChromePolicy';

export const COMPANION_CLOSE_BUTTON_SIZE_VP: number = NATIVE_TITLE_BAR_ACTION_SIZE_VP;
export const COMPANION_SIDE_ORB_SIZE_VP: number = COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP;
export { COMPANION_EDGE_PADDING_VP, COMPANION_MOCHI_SLOT_SIZE_VP };

/**
 * Pure, zero-UI-dependency layout geometry and invariants for CompanionSheet's native HdsNavigation titleBar.
 * Left Mochi circle, center TabSegmentButtonV2 outer track height, and right native close button all share
 * the measured 40vp API 26 HdsNavigation action button diameter with mirrored 16vp outer margins.
 * Shared directly by CompanionTitleBar, CompanionSheet, and Hypium unit tests.
 */

export const COMPANION_TITLE_BAR_HEIGHT_VP: number = STANDARD_TITLE_BAR_HEIGHT_VP;
export const COMPANION_RIGHT_MENU_RESERVE_VP: number = COMPANION_CLOSE_BUTTON_SIZE_VP;
export const COMPANION_MOCHI_SLOT_INSET_VP: number = (COMPANION_SIDE_ORB_SIZE_VP - COMPANION_MOCHI_SLOT_SIZE_VP) / 2;

export const COMPANION_STATUS_DOT_SIZE_VP: number = 8;

export const COMPANION_SEGMENT_TAB_COUNT: number = 3;
export const COMPANION_SEGMENT_HEIGHT_VP: number = COMPANION_CLOSE_BUTTON_SIZE_VP;
export const COMPANION_SEGMENT_PADDING_VP: number = 2;
export const COMPANION_SEGMENT_ITEM_HEIGHT_VP: number = COMPANION_SEGMENT_HEIGHT_VP - COMPANION_SEGMENT_PADDING_VP * 2;
export const COMPANION_SEGMENT_RADIUS_VP: number = COMPANION_SEGMENT_HEIGHT_VP / 2;
export const COMPANION_SEGMENT_ITEM_RADIUS_VP: number = COMPANION_SEGMENT_ITEM_HEIGHT_VP / 2;
export const COMPANION_SEGMENT_ICON_SIZE_VP: number = 20;
export const COMPANION_SEGMENT_ITEM_PAD_V_VP: number = 4;
export const COMPANION_SEGMENT_ITEM_PAD_H_VP: number = 8;

export const COMPANION_SEGMENT_TARGET_ITEM_WIDTH_VP: number = COMPANION_CLOSE_BUTTON_SIZE_VP;
export const COMPANION_SEGMENT_MAX_WIDTH_VP: number =
  COMPANION_SEGMENT_TARGET_ITEM_WIDTH_VP * COMPANION_SEGMENT_TAB_COUNT + COMPANION_SEGMENT_PADDING_VP * 2;

export const COMPANION_MIN_TOUCH_TARGET_VP: number = 48;
export const COMPANION_SEGMENT_TOUCH_HEIGHT_VP: number = Math.max(
  COMPANION_MIN_TOUCH_TARGET_VP,
  COMPANION_SEGMENT_HEIGHT_VP
);
export const COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP: number = -(
  (COMPANION_SEGMENT_TOUCH_HEIGHT_VP - COMPANION_SEGMENT_HEIGHT_VP) / 2
);
export const COMPANION_CONTENT_TOP_GAP_VP: number = 12;

/**
 * Computes the top-left (x === y) offset in vp to seat a circular status badge cleanly on the
 * 45-degree bottom-right rim of a circular orb without overflowing the orb bounds.
 */
export function resolveCompanionOrbBadgeOffset(orbSizeVp: number, badgeSizeVp: number): number {
  if (!Number.isFinite(orbSizeVp) || !Number.isFinite(badgeSizeVp) || orbSizeVp <= 0 || badgeSizeVp <= 0) {
    return 0;
  }
  const radius: number = orbSizeVp / 2;
  const rimCenter: number = radius + radius * Math.SQRT1_2;
  const rawPos: number = rimCenter - badgeSizeVp / 2;
  const maxPos: number = Math.max(0, orbSizeVp - badgeSizeVp);
  return Math.round(Math.max(0, Math.min(maxPos, rawPos)) * 10) / 10;
}

export const COMPANION_STATUS_DOT_OFFSET_VP: number = resolveCompanionOrbBadgeOffset(
  COMPANION_SIDE_ORB_SIZE_VP,
  COMPANION_STATUS_DOT_SIZE_VP
);

export interface CompanionHeaderMetrics {
  containerWidthVp: number;
  titleBarHeightVp: number;
  edgePadVp: number;
  minSideGapVp: number;
  actualSideGapVp: number;
  leftOrbSizeVp: number;
  rightMenuReserveVp: number;
  mochiSlotSizeVp: number;
  segmentWidthVp: number;
  segmentHeightVp: number;
  segmentItemWidthVp: number;
  segmentItemHeightVp: number;
  segmentPaddingVp: number;
  segmentStartXVp: number;
  contentTopPaddingVp: number;
}

/**
 * Clamps any tab index into the fixed 3-tab Companion range [0, 2] (Activity / Browser / Identity).
 */
export function normalizeCompanionTabIndex(raw: number): number {
  if (!Number.isFinite(raw)) {
    return 0;
  }
  const rounded: number = Math.trunc(raw);
  if (rounded <= 0) {
    return 0;
  }
  if (rounded >= COMPANION_SEGMENT_TAB_COUNT - 1) {
    return COMPANION_SEGMENT_TAB_COUNT - 1;
  }
  return rounded;
}

/**
 * Computes top padding inside the root Scroll so the first item clears the real status bar
 * safe area + native 56vp HdsNavigation MINI titleBar + calm breathing gap while scrolling
 * cleanly underneath the native titleBar.
 */
export function resolveCompanionContentTopPadding(topSafeAreaVp: number): number {
  const safeTop: number = Number.isFinite(topSafeAreaVp) && topSafeAreaVp > 0 ? topSafeAreaVp : 0;
  return Math.round((safeTop + COMPANION_TITLE_BAR_HEIGHT_VP + COMPANION_CONTENT_TOP_GAP_VP) * 10) / 10;
}

/**
 * Computes deterministic, symmetrically centered geometry for the Companion native HdsNavigation
 * titleBar across narrow phones, standard phones, and unfolded tablets/foldables.
 * Mirrors the right native HdsNavigation menu margin (16vp) on the left across all widths and
 * reserves symmetric 40vp left (Mochi orb) and right (native close menu) zones so the compact
 * 124vp (3x40 + 2x2vp) TabSegmentButtonV2 stays dead-centered horizontally without stretching wide.
 */
export function resolveCompanionHeaderMetrics(
  containerWidthVp: number,
  topSafeAreaVp: number = 0
): CompanionHeaderMetrics {
  const safeW: number = Number.isFinite(containerWidthVp) && containerWidthVp > 0 ? containerWidthVp : 390;
  const edgePadVp: number = COMPANION_EDGE_PADDING_VP;
  const minSideGapVp: number = safeW < 370 ? 8 : 12;
  const symmetricReserveVp: number = Math.max(COMPANION_SIDE_ORB_SIZE_VP, COMPANION_RIGHT_MENU_RESERVE_VP);
  const sideFootprint: number = edgePadVp * 2 + symmetricReserveVp * 2 + minSideGapVp * 2;
  const innerPadTotal: number = COMPANION_SEGMENT_PADDING_VP * 2;
  const minItemWidth: number = COMPANION_SEGMENT_ICON_SIZE_VP + COMPANION_SEGMENT_ITEM_PAD_H_VP * 2;
  const minSegmentWidth: number = minItemWidth * COMPANION_SEGMENT_TAB_COUNT + innerPadTotal;
  const rawAvailable: number = Math.max(minSegmentWidth, Math.floor(safeW - sideFootprint));
  const cappedAvailable: number = Math.min(COMPANION_SEGMENT_MAX_WIDTH_VP, rawAvailable);

  const innerAvailable: number = Math.max(
    minItemWidth * COMPANION_SEGMENT_TAB_COUNT,
    cappedAvailable - innerPadTotal
  );
  // Quantize each tab width to an even integer (40vp target across standard/narrow/wide widths)
  // so icon center === native selected backplate center with 0vp drift.
  const evenItemWidth: number = Math.max(
    minItemWidth,
    Math.floor(innerAvailable / (COMPANION_SEGMENT_TAB_COUNT * 2)) * 2
  );
  const segmentWidthVp: number = evenItemWidth * COMPANION_SEGMENT_TAB_COUNT + innerPadTotal;
  const segmentStartXVp: number = Math.round(((safeW - segmentWidthVp) / 2) * 10) / 10;
  const actualSideGapVp: number = Math.round((segmentStartXVp - (edgePadVp + symmetricReserveVp)) * 10) / 10;

  return {
    containerWidthVp: safeW,
    titleBarHeightVp: COMPANION_TITLE_BAR_HEIGHT_VP,
    edgePadVp: edgePadVp,
    minSideGapVp: minSideGapVp,
    actualSideGapVp: actualSideGapVp,
    leftOrbSizeVp: COMPANION_SIDE_ORB_SIZE_VP,
    rightMenuReserveVp: COMPANION_RIGHT_MENU_RESERVE_VP,
    mochiSlotSizeVp: COMPANION_MOCHI_SLOT_SIZE_VP,
    segmentWidthVp: segmentWidthVp,
    segmentHeightVp: COMPANION_SEGMENT_HEIGHT_VP,
    segmentItemWidthVp: evenItemWidth,
    segmentItemHeightVp: COMPANION_SEGMENT_ITEM_HEIGHT_VP,
    segmentPaddingVp: COMPANION_SEGMENT_PADDING_VP,
    segmentStartXVp: segmentStartXVp,
    contentTopPaddingVp: resolveCompanionContentTopPadding(topSafeAreaVp)
  };
}

/**
 * Returns the exact horizontal center (in titleBar vp coordinates) of segment tabIndex [0..2],
 * shared identically by both the Lucide icon and the native TabSegmentButtonV2 selected backplate.
 */
export function resolveCompanionSegmentItemCenterX(metrics: CompanionHeaderMetrics, tabIndex: number): number {
  const idx: number = normalizeCompanionTabIndex(tabIndex);
  return metrics.segmentStartXVp +
    metrics.segmentPaddingVp +
    idx * metrics.segmentItemWidthVp +
    metrics.segmentItemWidthVp / 2;
}

/**
 * Returns the unified vertical centerline (in titleBar vp coordinates) shared by the left 40vp Mochi orb,
 * centered 40vp segment capsule (36vp selected backplate + 2vp padding), and right 40vp native close button.
 */
export function resolveCompanionTitleBarCenterY(): number {
  return COMPANION_TITLE_BAR_HEIGHT_VP / 2;
}
