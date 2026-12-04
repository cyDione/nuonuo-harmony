import { describe, expect, it } from '@ohos/hypium';
import { NuonuoMotion } from '../../../main/ets/shared/theme/NuonuoMotion';

export default function nuonuoMotionTest(): void {
  describe('NuonuoMotion', () => {
    it('returns native ClickEffect tokens in normal mode and null when reduceMotion is true', 0, () => {
      const card: ClickEffect | null = NuonuoMotion.clickCard(false);
      expect(card !== null).assertTrue();
      expect((card as ClickEffect).level).assertEqual(ClickEffectLevel.LIGHT);
      expect((card as ClickEffect).scale).assertEqual(0.975);
      expect(NuonuoMotion.clickCard(true) === null).assertTrue();

      const btn: ClickEffect | null = NuonuoMotion.clickButton(false);
      expect(btn !== null).assertTrue();
      expect((btn as ClickEffect).scale).assertEqual(0.95);
      expect(NuonuoMotion.clickButton(true) === null).assertTrue();

      const icon: ClickEffect | null = NuonuoMotion.clickIcon(false);
      expect(icon !== null).assertTrue();
      expect((icon as ClickEffect).level).assertEqual(ClickEffectLevel.MIDDLE);
      expect((icon as ClickEffect).scale).assertEqual(0.92);
      expect(NuonuoMotion.clickIcon(true) === null).assertTrue();
    });

    it('collapses spring and tab animations to crisp 120ms EaseOut when reduceMotion is true', 0, () => {
      const reducedSpring: AnimateParam = NuonuoMotion.snappySpring(true);
      expect(reducedSpring.duration).assertEqual(NuonuoMotion.DURATION_REDUCED_MS);
      expect(reducedSpring.curve).assertEqual(Curve.EaseOut);

      const reducedTab: AnimateParam = NuonuoMotion.tabPageAnimation(true);
      expect(reducedTab.duration).assertEqual(NuonuoMotion.DURATION_REDUCED_MS);

      const normalTab: AnimateParam = NuonuoMotion.tabPageAnimation(false);
      expect(normalTab.duration).assertEqual(NuonuoMotion.DURATION_TAB_MS);

      const reducedStage: AnimateParam = NuonuoMotion.activityStageSpring(true);
      expect(reducedStage.duration).assertEqual(NuonuoMotion.DURATION_REDUCED_MS);
      const reducedPop: AnimateParam = NuonuoMotion.activityPopSpring(true);
      expect(reducedPop.duration).assertEqual(NuonuoMotion.DURATION_REDUCED_MS);
      const normalRail: AnimateParam = NuonuoMotion.activityRailAnimation(false);
      expect(normalRail.duration).assertEqual(NuonuoMotion.DURATION_ACTIVITY_RAIL_MS);
      const reducedRail: AnimateParam = NuonuoMotion.activityRailAnimation(true);
      expect(reducedRail.duration).assertEqual(NuonuoMotion.DURATION_REDUCED_MS);
    });

    it('resolves official HarmonyOS preset haptic effectIds cleanly', 0, () => {
      expect(NuonuoMotion.resolveHapticEffectId('soft')).assertEqual('haptic.effect.soft');
      expect(NuonuoMotion.resolveHapticEffectId('confirm')).assertEqual('haptic.effect.hard');
      expect(NuonuoMotion.resolveHapticEffectId('success')).assertEqual('haptic.notice.success');
      expect(NuonuoMotion.resolveHapticEffectId('warning')).assertEqual('haptic.notice.warning');
    });
  });
}
