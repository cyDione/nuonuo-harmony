import { describe, expect, it } from '@ohos/hypium';
import { NuonuoSurface } from '../../../../main/ets/core/api/Models';
import {
  evaluateSurfaceText,
  formatSurfaceCardTitle,
  getSurfaceValue,
  setSurfaceValue,
  SurfaceDataMap
} from '../../../../main/ets/shared/surface/SurfaceEvaluator';
import {
  loadFixtureASubscriptionAudit,
  loadFixtureBSchedulePlace
} from '../../../../main/ets/shared/surface/SurfaceFixtures';

export default function surfaceEvaluatorTest() {
  describe('NuonuoSurfaceEvaluatorTest', () => {
    it('evaluates_fixture_A_reactive_sum_count_currency', 0, () => {
      const surface: NuonuoSurface = loadFixtureASubscriptionAudit();
      const root = surface.components[0];
      const actions = surface.components[3];

      // Initial state: cloud_a (820) + board_b (600) = 1420, count = 2
      expect(evaluateSurfaceText(root.badge ?? '', surface.dataModel)).assertEqual('省 ¥1,420/年');
      expect(evaluateSurfaceText((actions.actions ?? [])[0].label, surface.dataModel)).assertEqual('草拟退订（2 项）');

      // Select all 3 items -> 820 + 600 + 198 = 1618, count = 3
      const nextModel: SurfaceDataMap = setSurfaceValue(
        surface.dataModel,
        '@selected',
        ['cloud_a', 'board_b', 'music_c']
      );
      expect(evaluateSurfaceText(root.badge ?? '', nextModel)).assertEqual('省 ¥1,618/年');
      expect(evaluateSurfaceText((actions.actions ?? [])[0].label, nextModel)).assertEqual('草拟退订（3 项）');

      // Uncheck all -> 0, count = 0
      const emptyModel: SurfaceDataMap = setSurfaceValue(nextModel, '@selected', []);
      expect(evaluateSurfaceText(root.badge ?? '', emptyModel)).assertEqual('省 ¥0/年');
      expect(evaluateSurfaceText((actions.actions ?? [])[0].label, emptyModel)).assertEqual('草拟退订（0 项）');
    });

    it('formats_fixture_B_date_title_and_daysBetween', 0, () => {
      const surface: NuonuoSurface = loadFixtureBSchedulePlace();
      const root = surface.components[0];
      const formatted = formatSurfaceCardTitle(root.title ?? '');
      expect(formatted.isDate).assertTrue();
      expect(formatted.text.indexOf('11 月 28 日') >= 0).assertTrue();

      const tripModel: SurfaceDataMap = {
        'trip': { 'start': '2026-11-28', 'end': '2026-12-01' }
      };
      expect(evaluateSurfaceText('共 ${daysBetween(@trip.start, @trip.end)} 晚', tripModel)).assertEqual('共 3 晚');
      expect(evaluateSurfaceText('出发：@{trip/start}', tripModel)).assertEqual('出发：2026-11-28');
    });

    it('blocks_prototype_pollution_paths', 0, () => {
      const model: SurfaceDataMap = { 'safe': 'ok' };
      const mutated: SurfaceDataMap = setSurfaceValue(model, '@__proto__.polluted', 'bad');
      expect(getSurfaceValue(mutated, '@__proto__.polluted')).assertUndefined();
      expect(getSurfaceValue(mutated, '@constructor.prototype')).assertUndefined();
      expect(getSurfaceValue(mutated, '@safe')).assertEqual('ok');
    });
  });
}
