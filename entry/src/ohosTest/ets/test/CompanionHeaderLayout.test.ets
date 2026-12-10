import { describe, expect, it } from '@ohos/hypium';
import {
  COMPANION_CLOSE_BUTTON_SIZE_VP,
  COMPANION_CONTENT_TOP_GAP_VP,
  COMPANION_EDGE_PADDING_VP,
  COMPANION_MIN_TOUCH_TARGET_VP,
  COMPANION_MOCHI_SLOT_INSET_VP,
  COMPANION_MOCHI_SLOT_SIZE_VP,
  COMPANION_RIGHT_MENU_RESERVE_VP,
  COMPANION_SEGMENT_HEIGHT_VP,
  COMPANION_SEGMENT_ICON_SIZE_VP,
  COMPANION_SEGMENT_ITEM_HEIGHT_VP,
  COMPANION_SEGMENT_ITEM_PAD_H_VP,
  COMPANION_SEGMENT_ITEM_PAD_V_VP,
  COMPANION_SEGMENT_ITEM_RADIUS_VP,
  COMPANION_SEGMENT_MAX_WIDTH_VP,
  COMPANION_SEGMENT_PADDING_VP,
  COMPANION_SEGMENT_RADIUS_VP,
  COMPANION_SEGMENT_TAB_COUNT,
  COMPANION_SEGMENT_TARGET_ITEM_WIDTH_VP,
  COMPANION_SEGMENT_TOUCH_HEIGHT_VP,
  COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP,
  COMPANION_SIDE_ORB_SIZE_VP,
  COMPANION_STATUS_DOT_OFFSET_VP,
  COMPANION_STATUS_DOT_SIZE_VP,
  COMPANION_TITLE_BAR_HEIGHT_VP,
  CompanionHeaderMetrics,
  normalizeCompanionTabIndex,
  resolveCompanionContentTopPadding,
  resolveCompanionHeaderMetrics,
  resolveCompanionOrbBadgeOffset,
  resolveCompanionSegmentItemCenterX,
  resolveCompanionTitleBarCenterY
} from '../../../main/ets/features/companion/CompanionHeaderLayout';

export default function companionHeaderLayoutTest(): void {
  describe('CompanionHeaderLayout', () => {
    it('matches left Mochi circle, segment track height, and native close button to shared 40vp size with 36x36 inner slot and 40vp-derived badge offset', 0, () => {
      expect(COMPANION_TITLE_BAR_HEIGHT_VP).assertEqual(56);
      expect(COMPANION_CLOSE_BUTTON_SIZE_VP).assertEqual(40);
      expect(COMPANION_SIDE_ORB_SIZE_VP).assertEqual(COMPANION_CLOSE_BUTTON_SIZE_VP);
      expect(COMPANION_RIGHT_MENU_RESERVE_VP).assertEqual(COMPANION_CLOSE_BUTTON_SIZE_VP);
      expect(COMPANION_SEGMENT_HEIGHT_VP).assertEqual(COMPANION_CLOSE_BUTTON_SIZE_VP);
      expect(COMPANION_MOCHI_SLOT_SIZE_VP).assertEqual(36);
      expect(COMPANION_MOCHI_SLOT_INSET_VP).assertEqual(2);
      expect(COMPANION_EDGE_PADDING_VP).assertEqual(16);

      // Status badge sits cleanly on the 45-degree bottom-right rim of the 40vp orb (zero overflow even with 1.5vp stroke)
      expect(COMPANION_STATUS_DOT_SIZE_VP).assertEqual(8);
      expect(COMPANION_STATUS_DOT_OFFSET_VP).assertEqual(30.1);
      expect(COMPANION_STATUS_DOT_OFFSET_VP >= 0).assertTrue();
      expect(COMPANION_STATUS_DOT_OFFSET_VP + COMPANION_STATUS_DOT_SIZE_VP + 0.75 <= COMPANION_SIDE_ORB_SIZE_VP)
        .assertTrue();
      const dotCenter: number = COMPANION_STATUS_DOT_OFFSET_VP + COMPANION_STATUS_DOT_SIZE_VP / 2;
      const orbRadius: number = COMPANION_SIDE_ORB_SIZE_VP / 2;
      const distFromOrbCenter: number = Math.hypot(dotCenter - orbRadius, dotCenter - orbRadius);
      expect(distFromOrbCenter <= orbRadius && distFromOrbCenter >= orbRadius - 2).assertTrue();
      expect(resolveCompanionOrbBadgeOffset(0, 8)).assertEqual(0);
    });

    it('enforces exact compact concentric TabSegmentButtonV2 geometry (124x40 track = 3x40 + 2x2vp, 36vp selected plate, 48vp touch height)', 0, () => {
      // buttonMinHeight (40) === itemMinHeight (36) + 2 * buttonPadding (2)
      expect(COMPANION_SEGMENT_HEIGHT_VP).assertEqual(40);
      expect(COMPANION_SEGMENT_PADDING_VP).assertEqual(2);
      expect(COMPANION_SEGMENT_ITEM_HEIGHT_VP).assertEqual(36);
      expect(COMPANION_SEGMENT_HEIGHT_VP)
        .assertEqual(COMPANION_SEGMENT_ITEM_HEIGHT_VP + COMPANION_SEGMENT_PADDING_VP * 2);
      // Concentric outer/inner pill radii: outerRadius (20) - buttonPadding (2) === innerRadius (18)
      expect(COMPANION_SEGMENT_RADIUS_VP).assertEqual(20);
      expect(COMPANION_SEGMENT_ITEM_RADIUS_VP).assertEqual(18);
      expect(COMPANION_SEGMENT_RADIUS_VP - COMPANION_SEGMENT_PADDING_VP)
        .assertEqual(COMPANION_SEGMENT_ITEM_RADIUS_VP);
      // Compact 3-tab track width: 3 * 40 + 2 * 2 = 124vp (neither crushed to 40vp nor stretched wide)
      expect(COMPANION_SEGMENT_TARGET_ITEM_WIDTH_VP).assertEqual(40);
      expect(COMPANION_SEGMENT_MAX_WIDTH_VP).assertEqual(124);
      expect(COMPANION_SEGMENT_MAX_WIDTH_VP > COMPANION_CLOSE_BUTTON_SIZE_VP).assertTrue();
      // Vertical touch region expands to >= 48vp while fitting strictly inside the 56vp native MINI titleBar
      expect(COMPANION_SEGMENT_TOUCH_HEIGHT_VP >= COMPANION_MIN_TOUCH_TARGET_VP).assertTrue();
      const segTopInBar: number = (COMPANION_TITLE_BAR_HEIGHT_VP - COMPANION_SEGMENT_HEIGHT_VP) / 2;
      expect(segTopInBar + COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP >= 0).assertTrue();
      expect(segTopInBar + COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP + COMPANION_SEGMENT_TOUCH_HEIGHT_VP <= COMPANION_TITLE_BAR_HEIGHT_VP)
        .assertTrue();
      // Icon + symmetric vertical padding fits cleanly inside 36vp selected plate height
      expect(COMPANION_SEGMENT_ICON_SIZE_VP + COMPANION_SEGMENT_ITEM_PAD_V_VP * 2 <= COMPANION_SEGMENT_ITEM_HEIGHT_VP)
        .assertTrue();
      // Unified vertical centerline across left 40vp orb, 40vp segment capsule, and right 40vp native close button
      expect(resolveCompanionTitleBarCenterY()).assertEqual(28);
    });

    it('keeps compact 124vp 3-tab capsule dead-centered with mirrored 16vp left/right margins across narrow, standard, and unfolded widths', 0, () => {
      const widths: Array<number> = [320, 340, 360, 390, 412, 480, 600, 720, 1024];
      for (let i: number = 0; i < widths.length; i++) {
        const w: number = widths[i];
        const m: CompanionHeaderMetrics = resolveCompanionHeaderMetrics(w, 38.8);
        // Mirrored 16vp left & right outer margins on ALL widths including narrow (< 350vp) screens
        expect(m.edgePadVp).assertEqual(16);
        // Symmetric 40vp left orb & 40vp right native HDS close reservation with 36x36 inner Mochi slot
        expect(m.leftOrbSizeVp).assertEqual(40);
        expect(m.rightMenuReserveVp).assertEqual(40);
        expect(m.mochiSlotSizeVp).assertEqual(36);
        // Compact 40vp per tab, 124vp total track width (never stretched wide with screen width)
        expect(m.segmentHeightVp).assertEqual(40);
        expect(m.segmentItemHeightVp).assertEqual(36);
        expect(m.segmentPaddingVp).assertEqual(2);
        expect(m.segmentItemWidthVp).assertEqual(40);
        expect(m.segmentWidthVp).assertEqual(124);
        expect(m.segmentItemWidthVp % 2).assertEqual(0);
        expect(m.segmentWidthVp)
          .assertEqual(m.segmentItemWidthVp * COMPANION_SEGMENT_TAB_COUNT + m.segmentPaddingVp * 2);
        expect(m.segmentWidthVp <= COMPANION_SEGMENT_MAX_WIDTH_VP).assertTrue();
        // Every item holds the icon + symmetric horizontal padding without clipping
        expect(m.segmentItemWidthVp >= COMPANION_SEGMENT_ICON_SIZE_VP + COMPANION_SEGMENT_ITEM_PAD_H_VP * 2)
          .assertTrue();
        // Symmetric non-overlapping clearance from both left 40vp orb and right 40vp native close button
        expect(m.actualSideGapVp >= m.minSideGapVp).assertTrue();
        const rightGap: number = (w - m.edgePadVp - m.rightMenuReserveVp) - (m.segmentStartXVp + m.segmentWidthVp);
        expect(Math.abs(m.actualSideGapVp - rightGap) <= 0.1).assertTrue();

        // Tab 1 (middle tab: 浏览器) sits at exact horizontal center of container
        const c0: number = resolveCompanionSegmentItemCenterX(m, 0);
        const c1: number = resolveCompanionSegmentItemCenterX(m, 1);
        const c2: number = resolveCompanionSegmentItemCenterX(m, 2);
        expect(Math.abs(c1 - w / 2) <= 0.1).assertTrue();
        // Equal 40vp spacing across all 3 icon/backplate centers
        expect(Math.abs((c1 - c0) - m.segmentItemWidthVp) <= 0.001).assertTrue();
        expect(Math.abs((c2 - c1) - m.segmentItemWidthVp) <= 0.001).assertTrue();
      }

      // Ultra-narrow fallback width still quantizes evenly without collapsing below icon + padding
      const ultraNarrow: CompanionHeaderMetrics = resolveCompanionHeaderMetrics(244, 0);
      expect(ultraNarrow.edgePadVp).assertEqual(16);
      expect(ultraNarrow.segmentItemWidthVp).assertEqual(36);
      expect(ultraNarrow.segmentWidthVp).assertEqual(112);
      expect(ultraNarrow.actualSideGapVp >= ultraNarrow.minSideGapVp).assertTrue();
    });

    it('reserves true safe area + native 56vp titleBar height + breathing gap for first scrolled item', 0, () => {
      expect(resolveCompanionContentTopPadding(0))
        .assertEqual(COMPANION_TITLE_BAR_HEIGHT_VP + COMPANION_CONTENT_TOP_GAP_VP);
      expect(resolveCompanionContentTopPadding(-10))
        .assertEqual(COMPANION_TITLE_BAR_HEIGHT_VP + COMPANION_CONTENT_TOP_GAP_VP);
      expect(resolveCompanionContentTopPadding(38.8))
        .assertEqual(Math.round((38.8 + COMPANION_TITLE_BAR_HEIGHT_VP + COMPANION_CONTENT_TOP_GAP_VP) * 10) / 10);
      expect(resolveCompanionContentTopPadding(52))
        .assertEqual(52 + COMPANION_TITLE_BAR_HEIGHT_VP + COMPANION_CONTENT_TOP_GAP_VP);
    });

    it('clamps tab index to single valid selection in [0, 2]', 0, () => {
      expect(normalizeCompanionTabIndex(-5)).assertEqual(0);
      expect(normalizeCompanionTabIndex(0)).assertEqual(0);
      expect(normalizeCompanionTabIndex(1)).assertEqual(1);
      expect(normalizeCompanionTabIndex(2)).assertEqual(2);
      expect(normalizeCompanionTabIndex(99)).assertEqual(2);
      expect(normalizeCompanionTabIndex(Number.NaN)).assertEqual(0);
    });
  });
}
