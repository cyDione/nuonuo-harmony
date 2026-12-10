import { describe, expect, it } from '@ohos/hypium';
import {
  CHAT_HEADER_HERO_HEIGHT_VP,
  CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP,
  CHAT_HEADER_MOCHI_HEIGHT_VP,
  CHAT_HEADER_MOCHI_WIDTH_VP,
  CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP,
  CHAT_HEADER_NAME_GAP_VP,
  CHAT_HEADER_NAME_MAX_FONT_SCALE,
  CHAT_TITLE_BAR_HEIGHT_VP,
  CHAT_TOP_CONTENT_BASE_PADDING_VP,
  COMPANION_EDGE_PADDING_VP,
  COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP,
  COMPANION_MOCHI_SLOT_SIZE_VP,
  DOCK_BANNER_MOCHI_SLOT_SIZE_VP,
  DOCK_IDLE_MOCHI_SLOT_SIZE_VP,
  DOCK_ORB_MOCHI_SLOT_SIZE_VP,
  NATIVE_TITLE_BAR_ACTION_SIZE_VP,
  STANDARD_TITLE_BAR_HEIGHT_VP,
  ChatComposerActionState,
  isChatTitleMochiSlot,
  resolveChatComposerActionState,
  resolveChatHeaderHeroMaxWidth,
  resolveChatHeaderHeroTotalHeight,
  resolveChatHeaderLabelLineHeight,
  resolveExpectedMochiSlot,
  shouldShowMochiInMiniBar
} from '../../../main/ets/shared/layout/ChatChromePolicy';
import {
  FlightMochiTransform,
  MOCHI_CANONICAL_HEIGHT_VP,
  MOCHI_CANONICAL_WIDTH_VP,
  MeasuredRectVp,
  MorphCardFrame,
  SizeVp,
  areRectsNearlyEqual,
  buildCompanionTargetFallbackRect,
  buildTitleChatFallbackMochiRect,
  computeFlightMochiTransform,
  computeMochiRenderedGraphicSize,
  computeMochiUniformScaleForSlot,
  computeMorphCardFrame,
  deriveOriginCardRectFromMochi,
  isFlightLayerAlignedWithSlot,
  isValidCompanionTargetRect,
  rectFromTransformedCorners,
  resolveDefaultMochiSlotSize,
  resolveNavBackdropScale,
  restoreCenteredLayoutSize,
  unscaleRectAroundPivot
} from '../../../main/ets/shared/layout/MochiFlightGeometry';

function assertNear(actual: number, expected: number, epsilon: number = 0.001): void {
  expect(Math.abs(actual - expected) <= epsilon).assertTrue();
}

export default function chatChromePolicyTest(): void {
  describe('ChatChromePolicy', () => {
    it('restores explicit Mic for empty drafts, Send for text or attachments, Stop while generating, and zero Mochi in composer', 0, () => {
      // Empty draft -> explicit Mic, no Stop, zero Mochi
      const idleEmpty: ChatComposerActionState = resolveChatComposerActionState('', 0, false, false, false, false);
      expect(idleEmpty.rightAction).assertEqual('mic');
      expect(idleEmpty.showStop).assertFalse();
      expect(idleEmpty.showVoiceOverlay).assertFalse();
      expect(idleEmpty.showMochiInComposer).assertFalse();

      // Whitespace-only draft still counts as empty -> Mic
      const spaceOnly: ChatComposerActionState = resolveChatComposerActionState('   \n  ', 0, false, false, false, false);
      expect(spaceOnly.rightAction).assertEqual('mic');
      expect(spaceOnly.showMochiInComposer).assertFalse();

      // Text draft -> Send, hides Stop
      const withText: ChatComposerActionState = resolveChatComposerActionState('你好', 0, false, false, false, true);
      expect(withText.rightAction).assertEqual('send');
      expect(withText.showStop).assertFalse();
      expect(withText.showMochiInComposer).assertFalse();

      // Attachment-only draft -> Send
      const withAttachment: ChatComposerActionState = resolveChatComposerActionState('', 1, false, false, false, false);
      expect(withAttachment.rightAction).assertEqual('send');
      expect(withAttachment.showStop).assertFalse();
      expect(withAttachment.showMochiInComposer).assertFalse();

      // Generating with empty draft -> keeps Stop alongside Mic
      const generating: ChatComposerActionState = resolveChatComposerActionState('', 0, false, false, false, true);
      expect(generating.rightAction).assertEqual('mic');
      expect(generating.showStop).assertTrue();
      expect(generating.showMochiInComposer).assertFalse();

      // Recording state -> voice overlay active, hides Stop, zero Mochi in input/recording bar
      const recording: ChatComposerActionState = resolveChatComposerActionState('', 0, false, false, true, true);
      expect(recording.showVoiceOverlay).assertTrue();
      expect(recording.showStop).assertFalse();
      expect(recording.showMochiInComposer).assertFalse();

      // Uploading / sending locks out Send cleanly
      const uploading: ChatComposerActionState = resolveChatComposerActionState('hi', 1, true, false, false, false);
      expect(uploading.rightAction).assertEqual('mic');
      const sending: ChatComposerActionState = resolveChatComposerActionState('hi', 0, false, true, false, false);
      expect(sending.rightAction).assertEqual('mic');
    });

    it('enforces single-Mochi placement: top-center on Chat tab (zero dock duplicate) and HDS miniBar orb on Feed/Plan', 0, () => {
      // Chat tab (0) NEVER renders Mochi in bottom miniBar, regardless of fold state or live mode
      expect(shouldShowMochiInMiniBar(0)).assertFalse();
      expect(resolveExpectedMochiSlot(0, true, 'idle', false, false, false)).assertEqual('title_chat_folded');
      expect(resolveExpectedMochiSlot(0, false, 'idle', false, false, false)).assertEqual('title_chat_folded');
      expect(resolveExpectedMochiSlot(0, true, 'tts', false, false, false)).assertEqual('title_chat_folded');
      expect(resolveExpectedMochiSlot(0, true, 'approval', false, false, false)).assertEqual('title_chat_folded');
      expect(resolveExpectedMochiSlot(0, true, 'idle', true, false, true)).assertEqual('title_chat_folded');
      expect(resolveExpectedMochiSlot(0, true, 'idle', false, true, false)).assertEqual('title_chat_unfolded');
      expect(isChatTitleMochiSlot('title_chat_folded')).assertTrue();
      expect(isChatTitleMochiSlot('title_chat_unfolded')).assertTrue();
      expect(isChatTitleMochiSlot('dock_orb')).assertFalse();

      // Feed (1) and Plan (2) keep native HDS miniBar Mochi companion orb across modes
      expect(shouldShowMochiInMiniBar(1)).assertTrue();
      expect(shouldShowMochiInMiniBar(2)).assertTrue();
      expect(resolveExpectedMochiSlot(1, false, 'idle', false, false, false)).assertEqual('dock_orb');
      expect(resolveExpectedMochiSlot(1, true, 'idle', false, false, false)).assertEqual('dock_idle');
      expect(resolveExpectedMochiSlot(1, true, 'idle', false, false, true)).assertEqual('dock_task');
      expect(resolveExpectedMochiSlot(1, true, 'idle', false, true, false)).assertEqual('dock_orb');
      expect(resolveExpectedMochiSlot(2, true, 'tts', false, false, false)).assertEqual('dock_tts');
      expect(resolveExpectedMochiSlot(2, true, 'approval', false, false, false)).assertEqual('dock_approval');
    });

    it('sizes 1.3x Chat header Mochi (67.6x49.4 inside 72.8vp HDS circle) separately from 40vp Companion circle with safe clearances across widths and font scales', 0, () => {
      // Exact 1.3x figure from 52x38 -> 67.6x49.4 inside a 72.8x72.8 (56 * 1.3) circular HDS material button
      expect(CHAT_HEADER_MOCHI_WIDTH_VP).assertEqual(67.6);
      expect(CHAT_HEADER_MOCHI_HEIGHT_VP).assertEqual(49.4);
      expect(CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP).assertEqual(72.8);
      assertNear(CHAT_HEADER_MOCHI_WIDTH_VP, 52 * 1.3, 0.0001);
      assertNear(CHAT_HEADER_MOCHI_HEIGHT_VP, 38 * 1.3, 0.0001);
      assertNear(CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP, 56 * 1.3, 0.0001);
      expect(CHAT_HEADER_MOCHI_WIDTH_VP < CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP).assertTrue();
      expect(CHAT_HEADER_MOCHI_HEIGHT_VP < CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP).assertTrue();
      expect(CHAT_HEADER_NAME_GAP_VP >= 2 && CHAT_HEADER_NAME_GAP_VP <= 4).assertTrue();

      // Standard MINI bar is 56vp; Chat FULL titleBar is 112vp; first message top padding clears 112vp + breathing gap
      expect(STANDARD_TITLE_BAR_HEIGHT_VP).assertEqual(56);
      expect(CHAT_TITLE_BAR_HEIGHT_VP).assertEqual(112);
      expect(CHAT_HEADER_HERO_HEIGHT_VP).assertEqual(99);
      expect(CHAT_HEADER_HERO_HEIGHT_VP <= CHAT_TITLE_BAR_HEIGHT_VP).assertTrue();
      expect(CHAT_TOP_CONTENT_BASE_PADDING_VP >= CHAT_TITLE_BAR_HEIGHT_VP + 12).assertTrue();

      // Companion uses a separate 40vp outer circle shared with the native close button (36x36 inner Mochi slot)
      expect(NATIVE_TITLE_BAR_ACTION_SIZE_VP).assertEqual(40);
      expect(COMPANION_EDGE_PADDING_VP).assertEqual(16);
      expect(COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP).assertEqual(NATIVE_TITLE_BAR_ACTION_SIZE_VP);
      expect(COMPANION_MOCHI_SLOT_SIZE_VP).assertEqual(36);
      expect(CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP > COMPANION_MOCHI_OUTER_CIRCLE_SIZE_VP).assertTrue();

      // Unscaled base fp lineHeight (15fp) + maxFontScale(1.25) avoids double-scaling under WithEnv:
      // even at system font scale 4 (1.75x), rendered lineHeight is 15 * 1.25 = 18.75vp (<= 19vp),
      // keeping total hero height (4 + 72.8 + 3 + 19 = 98.8vp) strictly inside 99vp hero budget & 112vp FULL titleBar.
      expect(CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP).assertEqual(15);
      expect(CHAT_HEADER_NAME_MAX_FONT_SCALE).assertEqual(1.25);
      const fontScales: Array<number> = [1.0, 1.15, 1.25, 1.45, 1.75];
      for (let i: number = 0; i < fontScales.length; i++) {
        const fs: number = fontScales[i];
        const effectiveLineH: number = resolveChatHeaderLabelLineHeight(fs);
        expect(effectiveLineH >= CHAT_HEADER_NAME_BASE_LINE_HEIGHT_FP && effectiveLineH <= 19).assertTrue();
        expect(resolveChatHeaderHeroTotalHeight(fs) <= CHAT_HEADER_HERO_HEIGHT_VP).assertTrue();
        expect(resolveChatHeaderHeroTotalHeight(fs) <= CHAT_TITLE_BAR_HEIGHT_VP).assertTrue();
      }

      // Narrow phone (320vp & 360vp): 72.8vp circle + name safe zone clear left 40vp switcher & right 40vp Settings menu
      const ultraNarrowMax: number = resolveChatHeaderHeroMaxWidth(320, false, 240);
      expect(ultraNarrowMax >= CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP && ultraNarrowMax <= 184).assertTrue();
      expect((320 - ultraNarrowMax) / 2 >= COMPANION_EDGE_PADDING_VP + NATIVE_TITLE_BAR_ACTION_SIZE_VP + 12).assertTrue();
      const narrowMax: number = resolveChatHeaderHeroMaxWidth(360, false, 256);
      expect(narrowMax >= 100 && narrowMax <= 220).assertTrue();
      expect((360 - narrowMax) / 2 >= COMPANION_EDGE_PADDING_VP + NATIVE_TITLE_BAR_ACTION_SIZE_VP + 12).assertTrue();

      // Unfolded split screen (600vp & 720vp): clears left sidebar divider and right native HDS Settings menu
      const unfoldedCompactMax: number = resolveChatHeaderHeroMaxWidth(600, true, 240);
      expect(unfoldedCompactMax >= CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP && unfoldedCompactMax <= 240).assertTrue();
      const unfoldedMax: number = resolveChatHeaderHeroMaxWidth(720, true, 256);
      expect(unfoldedMax >= 100 && unfoldedMax <= 240).assertTrue();
    });

    it('scales fixed canonical 67.6x49.4 Mochi BuilderNode identically across all hosts and flight with zero 2.0 cap and zero endpoint drift', 0, () => {
      // Fixed intrinsic BuilderNode size matches Chat 67.6x49.4 so every other slot downscales cleanly
      expect(MOCHI_CANONICAL_WIDTH_VP).assertEqual(67.6);
      expect(MOCHI_CANONICAL_HEIGHT_VP).assertEqual(49.4);

      const canonicalGraphic: SizeVp = computeMochiRenderedGraphicSize(
        MOCHI_CANONICAL_WIDTH_VP,
        MOCHI_CANONICAL_HEIGHT_VP
      );
      assertNear(canonicalGraphic.width, 67.6, 0.0001);
      assertNear(canonicalGraphic.height, (67.6 * 26.0) / 36.0, 0.0001);

      // Companion 36x36 inner slot renders the official 36:26 viewBox at exact 36x26vp
      const companionGraphic: SizeVp = computeMochiRenderedGraphicSize(
        COMPANION_MOCHI_SLOT_SIZE_VP,
        COMPANION_MOCHI_SLOT_SIZE_VP
      );
      assertNear(companionGraphic.width, 36.0, 0.0001);
      assertNear(companionGraphic.height, 26.0, 0.0001);

      // Every host slot's uniform carrier scale reproduces the exact 36:26 rendered graphic box
      const slotBoxes: Array<SizeVp> = [
        resolveDefaultMochiSlotSize('title_chat_folded'),
        resolveDefaultMochiSlotSize('title_chat_unfolded'),
        resolveDefaultMochiSlotSize('flight'),
        resolveDefaultMochiSlotSize('companion'),
        resolveDefaultMochiSlotSize('dock_orb'),
        resolveDefaultMochiSlotSize('dock_task'),
        resolveDefaultMochiSlotSize('dock_idle')
      ];
      for (let i: number = 0; i < slotBoxes.length; i++) {
        const box: SizeVp = slotBoxes[i];
        const s: number = computeMochiUniformScaleForSlot(box.width, box.height);
        expect(s > 0 && s <= 1.0001).assertTrue();
        const expectedGraphic: SizeVp = computeMochiRenderedGraphicSize(box.width, box.height);
        assertNear(canonicalGraphic.width * s, expectedGraphic.width, 0.0001);
        assertNear(canonicalGraphic.height * s, expectedGraphic.height, 0.0001);
      }

      // Specific ratio checks: Chat 67.6x49.4 -> 1.0, Companion 36x36 -> 36/67.6, dock_orb 38 -> 38/67.6
      assertNear(computeMochiUniformScaleForSlot(67.6, 49.4), 1.0, 0.0001);
      assertNear(computeMochiUniformScaleForSlot(COMPANION_MOCHI_SLOT_SIZE_VP, COMPANION_MOCHI_SLOT_SIZE_VP), 36 / 67.6, 0.0001);
      assertNear(computeMochiUniformScaleForSlot(DOCK_ORB_MOCHI_SLOT_SIZE_VP, DOCK_ORB_MOCHI_SLOT_SIZE_VP), 38 / 67.6, 0.0001);
      assertNear(computeMochiUniformScaleForSlot(DOCK_BANNER_MOCHI_SLOT_SIZE_VP, DOCK_BANNER_MOCHI_SLOT_SIZE_VP), 34 / 67.6, 0.0001);
      assertNear(computeMochiUniformScaleForSlot(DOCK_IDLE_MOCHI_SLOT_SIZE_VP, DOCK_IDLE_MOCHI_SLOT_SIZE_VP), 32 / 67.6, 0.0001);

      // Zero arbitrary 2.0 upper cap if a future host slot exceeds 2x canonical
      expect(computeMochiUniformScaleForSlot(180, 140) > 2.5).assertTrue();

      // Flight endpoint parity: Chat (67.6x49.4) <-> Companion (36x36)
      const chatOrigin: MeasuredRectVp = { x: 161.2, y: 54.7, width: 67.6, height: 49.4, radius: 24.7 };
      const companionTarget: MeasuredRectVp = { x: 18, y: 49, width: 36, height: 36, radius: 18 };

      const fStart: FlightMochiTransform = computeFlightMochiTransform(chatOrigin, companionTarget, 0);
      assertNear(fStart.centerX, chatOrigin.x + chatOrigin.width * 0.5, 0.0001);
      assertNear(fStart.centerY, chatOrigin.y + chatOrigin.height * 0.5, 0.0001);
      assertNear(fStart.translateX + MOCHI_CANONICAL_WIDTH_VP * 0.5, fStart.centerX, 0.0001);
      assertNear(fStart.translateY + MOCHI_CANONICAL_HEIGHT_VP * 0.5, fStart.centerY, 0.0001);
      assertNear(fStart.scale, 1.0, 0.0001);

      const fEnd: FlightMochiTransform = computeFlightMochiTransform(chatOrigin, companionTarget, 1);
      assertNear(fEnd.centerX, companionTarget.x + companionTarget.width * 0.5, 0.0001);
      assertNear(fEnd.centerY, companionTarget.y + companionTarget.height * 0.5, 0.0001);
      assertNear(fEnd.translateX + MOCHI_CANONICAL_WIDTH_VP * 0.5, fEnd.centerX, 0.0001);
      assertNear(fEnd.translateY + MOCHI_CANONICAL_HEIGHT_VP * 0.5, fEnd.centerY, 0.0001);
      assertNear(fEnd.scale, 36 / 67.6, 0.0001);
      assertNear(canonicalGraphic.width * fEnd.scale, 36.0, 0.0001);
      assertNear(canonicalGraphic.height * fEnd.scale, 26.0, 0.0001);

      // Flight endpoint parity: Non-chat miniBar dock_orb (38x38) <-> Companion (36x36)
      const orbOrigin: MeasuredRectVp = { x: 329, y: 765, width: 38, height: 38, radius: 19 };
      const orbStart: FlightMochiTransform = computeFlightMochiTransform(orbOrigin, companionTarget, 0);
      assertNear(orbStart.centerX, 348, 0.0001);
      assertNear(orbStart.centerY, 784, 0.0001);
      assertNear(orbStart.scale, 38 / 67.6, 0.0001);
    });

    it('inverts ancestor backdrop/press scales, cancels narrow-screen global X offset, and honors reduceMotion', 0, () => {
      // Narrow-screen shell centered on wide simulator (rootWinX = 275vp):
      // window corners [436.2..503.8] minus rootWinX=275 resolve to shell-local [161.2..228.8], centerX=195
      const localRect: MeasuredRectVp | null = rectFromTransformedCorners(
        436.2 - 275,
        54.7,
        503.8 - 275,
        104.1,
        24.7
      );
      expect(localRect !== null).assertTrue();
      if (localRect !== null) {
        assertNear(localRect.x, 161.2, 0.001);
        assertNear(localRect.y, 54.7, 0.001);
        assertNear(localRect.width, 67.6, 0.001);
        assertNear(localRect.height, 49.4, 0.001);
      }

      // Inverse of HdsNavigation backdrop scale (0.965) around shell center (195, 422)
      const s: number = resolveNavBackdropScale(1, false);
      assertNear(s, 0.965, 0.0001);
      const restCx: number = 195;
      const restCy: number = 79.4;
      const scaledW: number = 67.6 * s;
      const scaledH: number = 49.4 * s;
      const scaledCx: number = 195 + (restCx - 195) * s;
      const scaledCy: number = 422 + (restCy - 422) * s;
      const scaledRect: MeasuredRectVp = {
        x: scaledCx - scaledW * 0.5,
        y: scaledCy - scaledH * 0.5,
        width: scaledW,
        height: scaledH,
        radius: 24.7 * s
      };
      const restored: MeasuredRectVp = unscaleRectAroundPivot(scaledRect, s, s, 195, 422);
      assertNear(restored.x + restored.width * 0.5, restCx, 0.001);
      assertNear(restored.y + restored.height * 0.5, restCy, 0.001);
      assertNear(restored.width, 67.6, 0.001);
      assertNear(restored.height, 49.4, 0.001);

      // Concentric press-scale restoration preserves center while restoring layout size
      const pressedOrb: MeasuredRectVp = { x: 330.52, y: 766.52, width: 34.96, height: 34.96, radius: 17.48 };
      const restoredOrb: MeasuredRectVp = restoreCenteredLayoutSize(pressedOrb, 38, 38);
      assertNear(restoredOrb.x + restoredOrb.width * 0.5, 348, 0.001);
      assertNear(restoredOrb.y + restoredOrb.height * 0.5, 784, 0.001);
      assertNear(restoredOrb.width, 38, 0.001);
      assertNear(restoredOrb.height, 38, 0.001);

      // Companion target validation: accepts 36x36 slot, rejects collapsed 0.22-scaled 7.92x7.92, null, and oversized
      expect(isValidCompanionTargetRect({ x: 18, y: 49, width: 36, height: 36, radius: 18 })).assertTrue();
      expect(isValidCompanionTargetRect({ x: 4, y: 9, width: 7.92, height: 7.92, radius: 3.96 })).assertFalse();
      expect(isValidCompanionTargetRect(null)).assertFalse();
      expect(isValidCompanionTargetRect({ x: 0, y: 0, width: 120, height: 120, radius: 60 })).assertFalse();

      // Companion fallback rect aligns with CompanionTitleBar (36x36 centered inside 40vp orb in 56vp MINI titleBar,
      // mirrored 16vp edge margin on both narrow 320vp and standard 390vp viewports -> x=18, y=safeTop-topBleed+10)
      const compFallbackNarrow: MeasuredRectVp = buildCompanionTargetFallbackRect(39, 0, 320);
      assertNear(compFallbackNarrow.x, 18, 0.001);
      assertNear(compFallbackNarrow.y, 49, 0.001);
      assertNear(compFallbackNarrow.width, 36, 0.001);
      assertNear(compFallbackNarrow.height, 36, 0.001);
      assertNear(compFallbackNarrow.y + compFallbackNarrow.height * 0.5, 39 + 28, 0.001);

      const compFallback: MeasuredRectVp = buildCompanionTargetFallbackRect(39, 0, 390);
      assertNear(compFallback.x, 18, 0.001);
      assertNear(compFallback.y, 49, 0.001);
      assertNear(compFallback.width, 36, 0.001);
      assertNear(compFallback.radius, 18, 0.001);

      const compFallbackWithBleed: MeasuredRectVp = buildCompanionTargetFallbackRect(39, 39, 390);
      assertNear(compFallbackWithBleed.x, 18, 0.001);
      assertNear(compFallbackWithBleed.y, 10, 0.001);
      assertNear(compFallbackWithBleed.y + compFallbackWithBleed.height * 0.5, 28, 0.001);

      const chatFallbackFolded: MeasuredRectVp = buildTitleChatFallbackMochiRect(390, 39, false, 240);
      assertNear(chatFallbackFolded.x + chatFallbackFolded.width * 0.5, 195, 0.001);
      assertNear(chatFallbackFolded.y + chatFallbackFolded.height * 0.5, 39 + 4 + 36.4, 0.001);
      assertNear(chatFallbackFolded.width, 67.6, 0.001);
      assertNear(chatFallbackFolded.height, 49.4, 0.001);

      const chatFallbackUnfolded: MeasuredRectVp = buildTitleChatFallbackMochiRect(720, 39, true, 256);
      assertNear(chatFallbackUnfolded.x + chatFallbackUnfolded.width * 0.5, 256 + (720 - 256) * 0.5, 0.001);
      assertNear(chatFallbackUnfolded.y + chatFallbackUnfolded.height * 0.5, 39 + 4 + 36.4, 0.001);

      // Origin card derivation for Chat yields concentric 72.8x72.8 circle (radius 36.4)
      const derivedChatCard: MeasuredRectVp = deriveOriginCardRectFromMochi(
        'title_chat_folded',
        chatFallbackFolded,
        CHAT_HEADER_MOCHI_CIRCLE_SIZE_VP
      );
      assertNear(derivedChatCard.width, 72.8, 0.001);
      assertNear(derivedChatCard.height, 72.8, 0.001);
      assertNear(derivedChatCard.radius, 36.4, 0.001);

      // Morph card frame in normal vs reduceMotion modes
      const normalStart: MorphCardFrame = computeMorphCardFrame(derivedChatCard, 390, 844, 0, 0, false);
      assertNear(normalStart.width, 72.8, 0.001);
      assertNear(normalStart.radius, 36.4, 0.001);
      const normalEnd: MorphCardFrame = computeMorphCardFrame(derivedChatCard, 390, 844, 0, 1, false);
      assertNear(normalEnd.x, 0, 0.001);
      assertNear(normalEnd.width, 390, 0.001);
      assertNear(normalEnd.height, 844, 0.001);
      assertNear(normalEnd.radius, 0, 0.001);

      // reduceMotion: stationary full-screen fade, zero backdrop scale
      assertNear(resolveNavBackdropScale(1, true), 1.0, 0.0001);
      const reducedMid: MorphCardFrame = computeMorphCardFrame(derivedChatCard, 390, 844, 0, 0.5, true);
      assertNear(reducedMid.x, 0, 0.001);
      assertNear(reducedMid.width, 390, 0.001);
      assertNear(reducedMid.height, 844, 0.001);
      assertNear(reducedMid.radius, 0, 0.001);
      assertNear(reducedMid.contentScale, 1.0, 0.001);
      assertNear(reducedMid.opacity, 0.5, 0.001);

      // Flight layer alignment gate catches stale placeholder / cross-tab rects and passes exact parked rects
      const unfoldedChatSlot: MeasuredRectVp = { x: 454.2, y: 54.7, width: 67.6, height: 49.4, radius: 24.7 };
      const stalePlaceholderFlight: MeasuredRectVp = { x: 161.2, y: 15.7, width: 67.6, height: 49.4, radius: 24.7 };
      expect(isFlightLayerAlignedWithSlot(stalePlaceholderFlight, unfoldedChatSlot)).assertFalse();
      expect(isFlightLayerAlignedWithSlot(unfoldedChatSlot, unfoldedChatSlot)).assertTrue();

      // Scaled flight alignment for Companion 36x36 slot: flight is 67.6*(36/67.6) x 49.4*(36/67.6) centered on slot
      const compSlot: MeasuredRectVp = { x: 18, y: 49, width: 36, height: 36, radius: 18 };
      const compScale: number = computeMochiUniformScaleForSlot(36, 36);
      const compFlightW: number = MOCHI_CANONICAL_WIDTH_VP * compScale;
      const compFlightH: number = MOCHI_CANONICAL_HEIGHT_VP * compScale;
      const alignedCompFlight: MeasuredRectVp = {
        x: (compSlot.x + compSlot.width * 0.5) - compFlightW * 0.5,
        y: (compSlot.y + compSlot.height * 0.5) - compFlightH * 0.5,
        width: compFlightW,
        height: compFlightH,
        radius: compFlightH * 0.5
      };
      expect(isFlightLayerAlignedWithSlot(alignedCompFlight, compSlot)).assertTrue();
      expect(isFlightLayerAlignedWithSlot(unfoldedChatSlot, compSlot)).assertFalse();

      // Snapshot equality guard avoids redundant @Local rewrites within 0.25vp
      expect(areRectsNearlyEqual(unfoldedChatSlot, { x: 454.3, y: 54.8, width: 67.6, height: 49.4, radius: 24.7 })).assertTrue();
      expect(areRectsNearlyEqual(unfoldedChatSlot, { x: 455.7, y: 54.7, width: 67.6, height: 49.4, radius: 24.7 })).assertFalse();
    });
  });
}
