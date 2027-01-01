import { describe, expect, it } from '@ohos/hypium';
import {
  ActionNotice,
  DueLocalResolution,
  FollowupActionPermissions,
  FollowupAttentionHelper,
  PauseImpactSummary,
  PauseScopeOption
} from '../../../main/ets/core/api/FollowupAttentionHelper';
import {
  AttentionOverview,
  DigestMatter,
  MuteImpact,
  PauseAgreementView,
  PauseImpact,
  PauseResumeResult,
  PauseRoutineView,
  PauseSourceView,
  PauseTaskView,
  PauseWithImpact,
  TicketFollowupSummary
} from '../../../main/ets/core/api/Models';

function makeFollowup(status: string): TicketFollowupSummary {
  return {
    id: 'fup_1',
    version: 3,
    status: status,
    targetEmail: 'xiaolin@example.com',
    targetLabel: '小林',
    dueAt: 1798855200000,
    timezone: 'Asia/Shanghai',
    lastVerifiedAt: null,
    detail: null,
    outcomeReason: null,
    canReschedule: true,
    canCancel: true,
    canRedraft: false,
    canRestartFromFollowupSent: false
  };
}

function makePauseSource(id: string, title: string): PauseSourceView {
  return { id: id, title: title, enabled: true };
}

function makeAgreement(id: string, paused: boolean): PauseAgreementView {
  return {
    id: id,
    ticketId: 'tkt_1',
    source: 'gmail',
    status: 'waiting',
    version: 2,
    targetLabel: '小林',
    targetEmail: 'xiaolin@example.com',
    dueAt: 1798855200000,
    timezone: 'Asia/Shanghai',
    paused: paused
  };
}

function makeImpact(): PauseImpact {
  const source: PauseSourceView = makePauseSource('gmail', 'Gmail');
  const other: PauseSourceView = makePauseSource('calendar', '日历');
  const routine: PauseRoutineView = { id: 'rt_1', name: '晨间简报', schedule: '每天 08:00', enabled: true, next: 1798855200000 };
  const task: PauseTaskView = { id: 'tkt_1', title: '跟进小林报价', source: 'webchat', stage: 'working' };
  return {
    scopes: [{ kind: 'source', targetId: 'gmail', scopeKey: 'source:gmail' }],
    sources: [source],
    followups: [makeAgreement('fup_1', true)],
    routines: [routine],
    tasks: [task],
    proactive: true,
    unaffected: {
      otherSources: [other],
      manualWork: true,
      approvals: true
    }
  };
}

function makeOverview(): AttentionOverview {
  const impact: PauseImpact = makeImpact();
  const pause: PauseWithImpact = {
    id: 'pz_1',
    kind: 'source',
    targetId: 'gmail',
    scopeKey: 'source:gmail',
    reason: null,
    pausedAt: 1798855200000,
    pausedBy: 'owner',
    resumedAt: null,
    active: true,
    version: 1,
    createdAt: 1798855200000,
    updatedAt: 1798855200000,
    impact: impact
  };
  const muteImpact: MuteImpact = {
    muted: false,
    ordinaryReminders: true,
    checksContinue: true,
    siteResultsContinue: true,
    approvalsUnaffected: true,
    agreements: {
      followups: impact.followups,
      routines: impact.routines,
      sources: impact.sources,
      tasks: impact.tasks
    }
  };
  return {
    epoch: 7,
    muted: false,
    pauses: [pause],
    muteImpact: muteImpact,
    agreements: muteImpact.agreements
  };
}

export default function followupAttentionTest(): void {
  describe('FollowupAttentionHelper', () => {
    it('NNA-FUP-01 negotiates ticket.followup via hello.features and degrades gracefully when absent', 0, () => {
      expect(FollowupAttentionHelper.hasFeature(['messages', 'ticket.followup'], 'ticket.followup')).assertTrue();
      expect(FollowupAttentionHelper.isFollowupSupported(['ticket.followup'])).assertTrue();
      expect(FollowupAttentionHelper.isFollowupSupported(['messages', 'attention'])).assertFalse();
      expect(FollowupAttentionHelper.isFollowupSupported(undefined)).assertFalse();
      expect(FollowupAttentionHelper.isFollowupSupported(null)).assertFalse();

      const f: TicketFollowupSummary = makeFollowup('waiting');
      const unsupported: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(f, false, true, true);
      expect(unsupported.canReschedule).assertFalse();
      expect(unsupported.canCancel).assertFalse();
      expect(unsupported.canRedraft).assertFalse();
      expect(unsupported.canRestart).assertFalse();
      expect(unsupported.canHandled).assertFalse();
      expect(unsupported.canAdoptRecommendation).assertFalse();

      const missing: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(undefined, true, true, true);
      expect(missing.canReschedule).assertFalse();
    });

    it('NNA-FUP-02 maps phases, labels, tones and unknown statuses forward-compatibly', 0, () => {
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('waiting'))).assertEqual('waiting');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('checking'))).assertEqual('waiting');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('draft_delivered'))).assertEqual('delivered');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('needs_decision'))).assertEqual('attention');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('unverifiable'))).assertEqual('attention');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('handled'))).assertEqual('closed');
      expect(FollowupAttentionHelper.followupPhase(makeFollowup('future_status'))).assertEqual('unknown');

      expect(FollowupAttentionHelper.followupStatusLabel('waiting')).assertEqual('等待回复');
      expect(FollowupAttentionHelper.followupStatusLabel('draft_delivered')).assertEqual('草稿已备');
      expect(FollowupAttentionHelper.followupStatusLabel('needs_decision')).assertEqual('待决定');
      expect(FollowupAttentionHelper.followupStatusLabel('unverifiable')).assertEqual('无法核实');
      expect(FollowupAttentionHelper.followupStatusLabel('cancelled')).assertEqual('已取消');
      expect(FollowupAttentionHelper.followupStatusLabel('handled')).assertEqual('已处理');
      expect(FollowupAttentionHelper.followupStatusLabel('future_status')).assertEqual('跟进状态未知');

      expect(FollowupAttentionHelper.followupStatusTone('waiting')).assertEqual('waiting');
      expect(FollowupAttentionHelper.followupStatusTone('needs_decision')).assertEqual('attention');
      expect(FollowupAttentionHelper.followupStatusTone('draft_delivered')).assertEqual('done');
      expect(FollowupAttentionHelper.followupStatusTone('handled')).assertEqual('muted');
      expect(FollowupAttentionHelper.followupStatusTone('future_status')).assertEqual('unknown');

      expect(FollowupAttentionHelper.followupDescription(makeFollowup('future_status'))).assertEqual('跟进状态由服务端更新。');
      const resent: TicketFollowupSummary = makeFollowup('needs_decision');
      resent.outcomeReason = 'owner_resent';
      expect(FollowupAttentionHelper.followupDescription(resent)).assertEqual('用户已在原线程补发邮件，可按补发时间重新计时。');
      const unverifiable: TicketFollowupSummary = makeFollowup('unverifiable');
      unverifiable.outcomeReason = 'source_disabled';
      expect(FollowupAttentionHelper.followupDescription(unverifiable)).assertEqual('无法核实：source_disabled');
    });

    it('NNA-FUP-03 derives action permissions from server flags plus tasks:write/chat scopes', 0, () => {
      const waiting: TicketFollowupSummary = makeFollowup('waiting');
      waiting.recommendedDueAt = 1798941600000;
      waiting.recommendedReason = '休假回执写明返岗日期';
      const full: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(waiting, true, true, true);
      expect(full.canReschedule).assertTrue();
      expect(full.canCancel).assertTrue();
      expect(full.canHandled).assertTrue();
      expect(full.canAdoptRecommendation).assertTrue();
      expect(full.canRedraft).assertFalse();
      expect(full.canRestart).assertFalse();

      const readOnly: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(waiting, true, false, true);
      expect(readOnly.canReschedule).assertFalse();
      expect(readOnly.canCancel).assertFalse();
      expect(readOnly.canHandled).assertFalse();
      expect(readOnly.canAdoptRecommendation).assertFalse();

      const draftFailed: TicketFollowupSummary = makeFollowup('draft_delivered');
      draftFailed.outcomeReason = 'draft_failed';
      draftFailed.canRedraft = true;
      draftFailed.canReschedule = false;
      const noChat: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(draftFailed, true, true, false);
      expect(noChat.canRedraft).assertFalse();
      expect(noChat.canReschedule).assertFalse();
      const withChat: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(draftFailed, true, true, true);
      expect(withChat.canRedraft).assertTrue();
      expect(withChat.canHandled).assertTrue();

      const ownerResent: TicketFollowupSummary = makeFollowup('needs_decision');
      ownerResent.outcomeReason = 'owner_resent';
      ownerResent.canRestartFromFollowupSent = true;
      const restart: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(ownerResent, true, true, true);
      expect(restart.canRestart).assertTrue();

      const handled: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(makeFollowup('handled'), true, true, true);
      expect(handled.canHandled).assertFalse();
      expect(handled.canCancel).assertFalse();
      expect(handled.canReschedule).assertFalse();

      const unknown: FollowupActionPermissions = FollowupAttentionHelper.resolveFollowupPermissions(makeFollowup('future_status'), true, true, true);
      expect(unknown.canHandled).assertFalse();
      expect(unknown.canReschedule).assertFalse();
    });

    it('NNA-FUP-04 validates due time and resolves wall-clock input in the follow-up timezone', 0, () => {
      expect(FollowupAttentionHelper.validateDueLocal('')).assertEqual('时间格式应为 YYYY-MM-DD HH:mm');
      expect(FollowupAttentionHelper.validateDueLocal('2027/01/02 10:00')).assertEqual('时间格式应为 YYYY-MM-DD HH:mm');
      expect(FollowupAttentionHelper.validateDueLocal('2027-02-30 10:00')).assertEqual('日期不存在');
      expect(FollowupAttentionHelper.validateDueLocal('2027-01-02T10:00')).assertEqual('');
      expect(FollowupAttentionHelper.validateDueLocal('2027-01-02 10:00')).assertEqual('');

      const ok: DueLocalResolution = FollowupAttentionHelper.resolveDueLocal('2027-01-02 10:00', 'Asia/Shanghai');
      expect(ok.ok).assertTrue();
      expect(FollowupAttentionHelper.formatFollowupTime(ok.at, 'Asia/Shanghai')).assertEqual('2027-01-02 10:00');
      expect(FollowupAttentionHelper.toFollowupInput(ok.at, 'Asia/Shanghai')).assertEqual('2027-01-02T10:00');

      const badTz: DueLocalResolution = FollowupAttentionHelper.resolveDueLocal('2027-01-02 10:00', 'Not/AZone');
      expect(badTz.ok).assertFalse();
      expect(badTz.reason).assertEqual('invalid');

      const gap: DueLocalResolution = FollowupAttentionHelper.resolveDueLocal('2027-03-14 02:30', 'America/New_York');
      expect(gap.ok).assertFalse();
      expect(gap.reason).assertEqual('nonexistent');
      expect(FollowupAttentionHelper.dueResolutionMessage(gap)).assertEqual('当地时间因夏令时切换不存在，请换一个时间');

      const overlap: DueLocalResolution = FollowupAttentionHelper.resolveDueLocal('2027-11-07 01:30', 'America/New_York');
      expect(overlap.ok).assertFalse();
      expect(overlap.reason).assertEqual('ambiguous');
      expect(FollowupAttentionHelper.dueResolutionMessage(overlap)).assertEqual('当地时间因夏令时回拨有两个可能，请换一个时间');
    });

    it('NNA-FUP-05 maps 409 version conflicts and HTTP errors into recoverable notices', 0, () => {
      const conflict: ActionNotice = FollowupAttentionHelper.resolveActionFailure(409, '跟进已被更新，请刷新后重试');
      expect(conflict.ok).assertFalse();
      expect(conflict.conflict).assertTrue();
      expect(conflict.message).assertEqual('跟进已被更新，已刷新，请重试。');

      const forbidden: ActionNotice = FollowupAttentionHelper.resolveActionFailure(403, '');
      expect(forbidden.conflict).assertFalse();
      expect(forbidden.message).assertEqual('当前设备没有权限执行此操作。');

      const missing: ActionNotice = FollowupAttentionHelper.resolveActionFailure(404, '');
      expect(missing.message).assertEqual('跟进记录不存在或任务已删除。');

      const badRequest: ActionNotice = FollowupAttentionHelper.resolveActionFailure(400, '当地时间因夏令时切换不存在');
      expect(badRequest.message).assertEqual('当地时间因夏令时切换不存在');

      const serverError: ActionNotice = FollowupAttentionHelper.resolveActionFailure(500, '');
      expect(serverError.message).assertEqual('操作失败，请稍后重试。');
    });

    it('NNA-FUP-06 formats only non-secret follow-up metadata (target, due, recommendation)', 0, () => {
      const f: TicketFollowupSummary = makeFollowup('waiting');
      expect(FollowupAttentionHelper.followupTargetLabel(f)).assertEqual('小林');
      const noLabel: TicketFollowupSummary = makeFollowup('waiting');
      noLabel.targetLabel = '  ';
      expect(FollowupAttentionHelper.followupTargetLabel(noLabel)).assertEqual('xiaolin@example.com');
      const noBoth: TicketFollowupSummary = makeFollowup('waiting');
      noBoth.targetLabel = '';
      noBoth.targetEmail = '';
      expect(FollowupAttentionHelper.followupTargetLabel(noBoth)).assertEqual('对方');

      const dueLabel: string = FollowupAttentionHelper.followupDueLabel(f);
      expect(dueLabel.indexOf('2027-01-02') >= 0).assertTrue();
      expect(dueLabel.indexOf('Asia/Shanghai') >= 0).assertTrue();

      f.recommendedDueAt = 1798941600000;
      f.recommendedReason = '休假回执写明返岗日期';
      expect(FollowupAttentionHelper.followupRecommendedLabel(f)).assertEqual('2027-01-03 10:00');
    });

    it('NNA-PAUSE-01 negotiates attention feature and labels known/unknown pause kinds', 0, () => {
      expect(FollowupAttentionHelper.isAttentionSupported(['attention'])).assertTrue();
      expect(FollowupAttentionHelper.isAttentionSupported(['messages'])).assertFalse();
      expect(FollowupAttentionHelper.isAttentionSupported(undefined)).assertFalse();

      expect(FollowupAttentionHelper.pauseKindLabel('source')).assertEqual('来源');
      expect(FollowupAttentionHelper.pauseKindLabel('followup')).assertEqual('跟进');
      expect(FollowupAttentionHelper.pauseKindLabel('routine')).assertEqual('定时任务');
      expect(FollowupAttentionHelper.pauseKindLabel('proactive')).assertEqual('主动筛查');
      expect(FollowupAttentionHelper.pauseKindLabel('task')).assertEqual('任务');
      expect(FollowupAttentionHelper.pauseKindLabel('future_kind')).assertEqual('其他范围');
      expect(FollowupAttentionHelper.pauseKinds().length).assertEqual(5);
    });

    it('NNA-PAUSE-02 resolves selectable pause scopes from the overview for every kind', 0, () => {
      const overview: AttentionOverview = makeOverview();
      const sources: Array<PauseScopeOption> = FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'source');
      expect(sources.length).assertEqual(1);
      expect(sources[0].id).assertEqual('gmail');
      expect(sources[0].label).assertEqual('Gmail');

      const followups: Array<PauseScopeOption> = FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'followup');
      expect(followups.length).assertEqual(1);
      expect(followups[0].label).assertEqual('小林 · 已暂停');

      const routines: Array<PauseScopeOption> = FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'routine');
      expect(routines[0].label).assertEqual('晨间简报 · 每天 08:00');

      const tasks: Array<PauseScopeOption> = FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'task');
      expect(tasks[0].label).assertEqual('跟进小林报价');

      const proactive: Array<PauseScopeOption> = FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'proactive');
      expect(proactive.length).assertEqual(1);
      expect(proactive[0].id).assertEqual('*');

      expect(FollowupAttentionHelper.resolvePauseScopeOptions(overview, 'future_kind').length).assertEqual(0);
      expect(FollowupAttentionHelper.resolvePauseScopeOptions(null, 'source').length).assertEqual(0);
    });

    it('NNA-PAUSE-03 renders active pause scope text with forward-compatible fallback', 0, () => {
      const overview: AttentionOverview = makeOverview();
      const pause: PauseWithImpact = overview.pauses[0];
      expect(FollowupAttentionHelper.resolvePauseScopeText(pause)).assertEqual('来源 · Gmail');

      const unknownPause: PauseWithImpact = {
        id: 'pz_future',
        kind: 'future_kind',
        targetId: 'xyz',
        scopeKey: 'future_kind:xyz',
        reason: null,
        pausedAt: 1,
        pausedBy: 'owner',
        resumedAt: null,
        active: true,
        version: 1,
        createdAt: 1,
        updatedAt: 1,
        impact: makeImpact()
      };
      expect(FollowupAttentionHelper.resolvePauseScopeText(unknownPause)).assertEqual('其他范围 · xyz');
      expect(FollowupAttentionHelper.resolvePauseCountLabel(overview)).assertEqual('已暂停 1 项');
      expect(FollowupAttentionHelper.resolvePauseMuteHeadline(overview.muted)).assertEqual('提醒与后台检查');
    });

    it('NNA-PAUSE-04 impact summary lists affected scopes and unaffected items before pausing', 0, () => {
      const summary: PauseImpactSummary = FollowupAttentionHelper.summarizePauseImpact(makeImpact());
      expect(summary.hasAffected).assertTrue();
      expect(summary.proactive).assertTrue();
      expect(summary.affectedLines.indexOf('跟进：小林') >= 0).assertTrue();
      expect(summary.affectedLines.indexOf('定时任务：晨间简报（每天 08:00）') >= 0).assertTrue();
      expect(summary.affectedLines.indexOf('来源：Gmail') >= 0).assertTrue();
      expect(summary.affectedLines.indexOf('任务：跟进小林报价') >= 0).assertTrue();
      expect(summary.affectedLines.indexOf('主动筛查：暂停') >= 0).assertTrue();
      expect(summary.unaffectedLines.length).assertEqual(1);
      const unaffected: string = summary.unaffectedLines[0];
      expect(unaffected.indexOf('其他来源（日历）') >= 0).assertTrue();
      expect(unaffected.indexOf('手动工作') >= 0).assertTrue();
      expect(unaffected.indexOf('审批') >= 0).assertTrue();

      const empty: PauseImpactSummary = FollowupAttentionHelper.summarizePauseImpact(null);
      expect(empty.hasAffected).assertFalse();
      expect(empty.affectedLines.length).assertEqual(0);
      expect(empty.unaffectedLines.length).assertEqual(0);
    });

    it('NNA-PAUSE-05 maps resume results including warning and unknown statuses', 0, () => {
      const resumed: PauseResumeResult = { status: 'resumed' };
      const preserved: PauseResumeResult = { status: 'preserved' };
      expect(FollowupAttentionHelper.resolveResumeNotice([resumed, preserved])).assertEqual('已恢复：只核实现状一次，不批量补报。');

      const unverifiable: PauseResumeResult = { status: 'unverifiable', detail: '来源不可用，无法核实现状' };
      expect(FollowupAttentionHelper.resolveResumeNotice([unverifiable])).assertEqual('来源不可用，无法核实现状');

      const stillPaused: PauseResumeResult = { status: 'still_paused' };
      expect(FollowupAttentionHelper.resolveResumeNotice([stillPaused])).assertEqual('已恢复，但部分项无法核实或仍在暂停。');

      const futureStatus: PauseResumeResult = { status: 'future_state' };
      expect(FollowupAttentionHelper.resolveResumeNotice([futureStatus])).assertEqual('已提交恢复，部分项状态未知，请稍后刷新。');
    });

    it('NNA-PAUSE-06 maps pause conflicts and notice tones recoverably', 0, () => {
      const conflict: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(409, '');
      expect(conflict.conflict).assertTrue();
      expect(conflict.message).assertEqual('暂停状态已变化，已刷新，请重试。');
      const detail: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(409, '任务已结束');
      expect(detail.message).assertEqual('任务已结束');
      const missing: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(404, '');
      expect(missing.message).assertEqual('跟进记录不存在或任务已删除。');
      expect(FollowupAttentionHelper.resolvePauseMuteHeadline(true)).assertEqual('普通提醒已静音（后台检查照常）');
    });

    it('NNA-PAUSE-07 formats digest matters and consume notices without leaking bodies', 0, () => {
      const price: DigestMatter = {
        id: 'm1',
        matterKey: 'price:btc',
        source: 'price',
        title: 'BTC',
        text: 'ignored when card exists',
        card: { label: 'BTC', value: 68000, was: 69000, unit: '¥', note: '较昨日下降' },
        kind: 'price',
        checkedAt: 1798855200000,
        version: 2,
        status: 'pending'
      };
      expect(FollowupAttentionHelper.resolveDigestFact(price)).assertEqual('BTC · ¥68000 · 较昨日下降');
      const feed: DigestMatter = {
        id: 'm2',
        title: '新动态',
        text: '一条待汇总的普通变化',
        kind: 'feed',
        checkedAt: 1798855200000,
        version: 1
      };
      expect(FollowupAttentionHelper.resolveDigestFact(feed)).assertEqual('一条待汇总的普通变化');
      const titleOnly: DigestMatter = {
        id: 'm3',
        title: '仅有标题',
        text: '',
        kind: 'future_kind',
        checkedAt: 0,
        version: 1
      };
      expect(FollowupAttentionHelper.resolveDigestFact(titleOnly)).assertEqual('仅有标题');
      expect(FollowupAttentionHelper.resolveDigestConsumeNotice(0, false)).assertEqual('没有新的有效变化，未发空摘要');
      expect(FollowupAttentionHelper.resolveDigestConsumeNotice(2, true)).assertEqual('已汇总 2 条变化（当前静音/安静期/横幅关闭，仅站内汇总，未弹系统提醒）');
      expect(FollowupAttentionHelper.resolveDigestConsumeNotice(2, false)).assertEqual('已汇总 2 条变化');
      expect(FollowupAttentionHelper.resolveDigestCountLabel(3)).assertEqual('3 条待汇总');
      expect(FollowupAttentionHelper.digestCheckedLabel(0)).assertEqual('');
      expect(FollowupAttentionHelper.digestCheckedLabel(1798855200000).length).assertEqual(11);
    });
  });
}
