import { i18n } from '@kit.LocalizationKit';
import {
  AttentionOverview,
  BackgroundPause,
  DigestMatter,
  PauseAgreementView,
  PauseImpact,
  PauseResumeResult,
  PauseSourceView,
  PauseWithImpact,
  TicketFollowupSummary
} from './Models';

/**
 * Pure view-model / protocol helper for Gmail follow-up (`ticket.followup`),
 * attention / background pause / digest (`attention`) and timeline summaries (`tickets.timeline`).
 *
 * Design rules:
 * - Capability negotiation is explicit: callers pass `hello.features` / `hasScope()` results, never server versions.
 * - Unknown statuses, kinds and pause-resume results degrade to calm generic text and never throw.
 * - No mail body, draft body, token or secret is formatted, logged or persisted here; only non-secret summary metadata.
 */
export interface FollowupActionPermissions {
  canReschedule: boolean;
  canCancel: boolean;
  canRedraft: boolean;
  canRestart: boolean;
  canHandled: boolean;
  canAdoptRecommendation: boolean;
}

export interface ActionNotice {
  ok: boolean;
  conflict: boolean;
  message: string;
}

export interface PauseScopeOption {
  id: string;
  label: string;
}

export interface PauseImpactSummary {
  affectedLines: Array<string>;
  unaffectedLines: Array<string>;
  hasAffected: boolean;
  proactive: boolean;
}

export interface DueLocalResolution {
  ok: boolean;
  at: number;
  reason: string; // '' | 'invalid' | 'nonexistent' | 'ambiguous'
}

export class FollowupAttentionHelper {
  public static readonly FEATURE_FOLLOWUP: string = 'ticket.followup';
  public static readonly FEATURE_ATTENTION: string = 'attention';
  public static readonly FEATURE_TIMELINE: string = 'tickets.timeline';

  private static readonly ACTIVE_STATUSES: Array<string> = [
    'waiting', 'checking', 'needs_decision', 'unverifiable', 'draft_delivered'
  ];
  private static readonly RESCHEDULABLE_STATUSES: Array<string> = [
    'waiting', 'checking', 'needs_decision', 'unverifiable'
  ];
  private static readonly TERMINAL_STATUSES: Array<string> = [
    'replied_silent', 'replied_expired', 'cancelled', 'handled'
  ];

  // ── Capability negotiation ─────────────────────────────────────────────────

  public static hasFeature(features: Array<string> | undefined | null, feature: string): boolean {
    if (features === undefined || features === null || !Array.isArray(features)) {
      return false;
    }
    return features.indexOf(feature) >= 0;
  }

  public static isFollowupSupported(features: Array<string> | undefined | null): boolean {
    return FollowupAttentionHelper.hasFeature(features, FollowupAttentionHelper.FEATURE_FOLLOWUP);
  }

  public static isAttentionSupported(features: Array<string> | undefined | null): boolean {
    return FollowupAttentionHelper.hasFeature(features, FollowupAttentionHelper.FEATURE_ATTENTION);
  }

  public static isTimelineSupported(features: Array<string> | undefined | null): boolean {
    return FollowupAttentionHelper.hasFeature(features, FollowupAttentionHelper.FEATURE_TIMELINE);
  }

  // ── Follow-up summary presentation ─────────────────────────────────────────

  public static isActiveFollowupStatus(status: string): boolean {
    return FollowupAttentionHelper.ACTIVE_STATUSES.indexOf((status ?? '').trim()) >= 0;
  }

  public static isTerminalFollowupStatus(status: string): boolean {
    return FollowupAttentionHelper.TERMINAL_STATUSES.indexOf((status ?? '').trim()) >= 0;
  }

  /** Mirrors `apps/web/src/tasks.tsx` `followupPhase`; unknown statuses stay forward-compatible. */
  public static followupPhase(followup: TicketFollowupSummary): string {
    const status: string = (followup.status ?? '').trim();
    if (status === 'waiting' || status === 'checking') {
      return 'waiting';
    }
    if (status === 'draft_delivered') {
      return 'delivered';
    }
    if (status === 'needs_decision' || status === 'unverifiable') {
      return 'attention';
    }
    if (status === 'replied_silent' || status === 'replied_expired' || status === 'cancelled' || status === 'handled') {
      return 'closed';
    }
    return 'unknown';
  }

  public static followupStatusLabel(status: string): string {
    switch ((status ?? '').trim()) {
      case 'waiting':
        return '等待回复';
      case 'checking':
        return '核实中';
      case 'draft_delivered':
        return '草稿已备';
      case 'replied_silent':
        return '对方已回复';
      case 'replied_expired':
        return '已回复（已过期）';
      case 'needs_decision':
        return '待决定';
      case 'unverifiable':
        return '无法核实';
      case 'cancelled':
        return '已取消';
      case 'handled':
        return '已处理';
      default:
        return '跟进状态未知';
    }
  }

  /** Tone key consumed by UI badge helpers: 'waiting' | 'attention' | 'done' | 'muted' | 'unknown'. */
  public static followupStatusTone(status: string): string {
    switch ((status ?? '').trim()) {
      case 'waiting':
      case 'checking':
        return 'waiting';
      case 'draft_delivered':
        return 'done';
      case 'needs_decision':
      case 'unverifiable':
        return 'attention';
      case 'replied_silent':
      case 'replied_expired':
      case 'cancelled':
      case 'handled':
        return 'muted';
      default:
        return 'unknown';
    }
  }

  public static followupTargetLabel(followup: TicketFollowupSummary): string {
    const label: string = (followup.targetLabel ?? '').trim();
    if (label.length > 0) {
      return label;
    }
    const email: string = (followup.targetEmail ?? '').trim();
    return email.length > 0 ? email : '对方';
  }

  public static followupDescription(followup: TicketFollowupSummary): string {
    const status: string = (followup.status ?? '').trim();
    const outcome: string = (followup.outcomeReason ?? '').trim();
    const detail: string = (followup.detail ?? '').trim();
    if (status === 'waiting' || status === 'checking') {
      return '等待对方回复，到期只读核对一次；未回时只在原对话给草稿。';
    }
    if (status === 'draft_delivered') {
      return '草稿已备好，未发送；可在原对话查看或标为已处理。';
    }
    if (status === 'needs_decision') {
      if (outcome === 'owner_resent') {
        return '用户已在原线程补发邮件，可按补发时间重新计时。';
      }
      const reason: string = detail.length > 0 ? detail : outcome;
      return reason.length > 0 ? `待决定：${reason}` : '待决定：请回到原对话查看结果。';
    }
    if (status === 'unverifiable') {
      const reason: string = detail.length > 0 ? detail : outcome;
      return reason.length > 0 ? `无法核实：${reason}` : '无法核实：可稍后重试或重新核实。';
    }
    if (status === 'cancelled') {
      return '跟进已取消。';
    }
    if (status === 'handled') {
      return '跟进已处理。';
    }
    if (status === 'replied_silent' || status === 'replied_expired') {
      return '对方已回复，本次跟进已结束。';
    }
    return '跟进状态由服务端更新。';
  }

  /**
   * Server flags (`canReschedule` / `canCancel` / `canRedraft` / `canRestartFromFollowupSent`) are authoritative;
   * client scopes only narrow them. `redraft` additionally requires `chat`.
   */
  public static resolveFollowupPermissions(
    followup: TicketFollowupSummary | undefined | null,
    featureSupported: boolean,
    canWrite: boolean,
    canChat: boolean
  ): FollowupActionPermissions {
    if (followup === undefined || followup === null || !featureSupported) {
      return {
        canReschedule: false,
        canCancel: false,
        canRedraft: false,
        canRestart: false,
        canHandled: false,
        canAdoptRecommendation: false
      };
    }
    const status: string = (followup.status ?? '').trim();
    const active: boolean = FollowupAttentionHelper.ACTIVE_STATUSES.indexOf(status) >= 0;
    const canReschedule: boolean = canWrite && followup.canReschedule === true &&
      FollowupAttentionHelper.RESCHEDULABLE_STATUSES.indexOf(status) >= 0;
    const canCancel: boolean = canWrite && followup.canCancel === true &&
      !FollowupAttentionHelper.isTerminalFollowupStatus(status);
    const canRedraft: boolean = canWrite && canChat && followup.canRedraft === true;
    const canRestart: boolean = canWrite && followup.canRestartFromFollowupSent === true;
    const canHandled: boolean = canWrite && active;
    const hasRecommendation: boolean = followup.recommendedDueAt !== undefined &&
      followup.recommendedDueAt !== null &&
      followup.recommendedDueAt > 0 &&
      followup.recommendedReason !== undefined &&
      followup.recommendedReason.trim().length > 0;
    const canAdoptRecommendation: boolean = canReschedule && hasRecommendation;
    return {
      canReschedule: canReschedule,
      canCancel: canCancel,
      canRedraft: canRedraft,
      canRestart: canRestart,
      canHandled: canHandled,
      canAdoptRecommendation: canAdoptRecommendation
    };
  }

  public static followupDueLabel(followup: TicketFollowupSummary): string {
    const time: string = FollowupAttentionHelper.formatFollowupTime(followup.dueAt, followup.timezone);
    if (time.length === 0) {
      return '';
    }
    const tz: string = (followup.timezone ?? '').trim();
    return tz.length > 0 ? `${time}（${tz}）` : time;
  }

  public static followupRecommendedLabel(followup: TicketFollowupSummary): string {
    if (followup.recommendedDueAt === undefined || followup.recommendedDueAt === null || followup.recommendedDueAt <= 0) {
      return '';
    }
    return FollowupAttentionHelper.formatFollowupTime(followup.recommendedDueAt, followup.timezone);
  }

  // ── Follow-up due-time input & timezone wall-clock formatting ──────────────

  public static normalizeDueLocal(raw: string): string {
    return (raw ?? '').trim().replace('T', ' ');
  }

  public static validateDueLocal(raw: string): string {
    const local: string = FollowupAttentionHelper.normalizeDueLocal(raw);
    const match: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/.exec(local);
    if (match === null) {
      return '时间格式应为 YYYY-MM-DD HH:mm';
    }
    const year: number = Number(match[1]);
    const month: number = Number(match[2]);
    const day: number = Number(match[3]);
    const hour: number = Number(match[4]);
    const minute: number = Number(match[5]);
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1 || day > 31 ||
      hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return '时间超出范围';
    }
    const check: Date = new Date(Date.UTC(year, month - 1, day));
    if (check.getUTCFullYear() !== year || check.getUTCMonth() !== month - 1 || check.getUTCDate() !== day) {
      return '日期不存在';
    }
    return '';
  }

  /** Resolves naive wall-clock input in an IANA timezone; refuses DST gaps/overlaps instead of guessing. */
  public static resolveDueLocal(raw: string, timezone: string): DueLocalResolution {
    const invalid: DueLocalResolution = { ok: false, at: 0, reason: 'invalid' };
    if (FollowupAttentionHelper.validateDueLocal(raw).length > 0) {
      return invalid;
    }
    const local: string = FollowupAttentionHelper.normalizeDueLocal(raw);
    const match: RegExpExecArray | null = /^(\d{4})-(\d{2})-(\d{2}) (\d{2}):(\d{2})$/.exec(local);
    if (match === null) {
      return invalid;
    }
    const year: number = Number(match[1]);
    const month: number = Number(match[2]);
    const day: number = Number(match[3]);
    const hour: number = Number(match[4]);
    const minute: number = Number(match[5]);
    const wallUtc: number = Date.UTC(year, month - 1, day, hour, minute, 0);
    const tz: string = (timezone ?? '').trim();
    if (!FollowupAttentionHelper.isValidTimeZone(tz)) {
      return invalid;
    }
    let zone: i18n.TimeZone;
    try {
      zone = tz.length > 0 ? i18n.getTimeZone(tz) : i18n.getTimeZone();
      zone.getOffset(wallUtc);
    } catch (err) {
      return invalid;
    }
    const probes: Array<number> = [wallUtc - 86400000, wallUtc - 50400000, wallUtc, wallUtc + 50400000, wallUtc + 86400000];
    const offsets: Array<number> = [];
    for (let i: number = 0; i < probes.length; i++) {
      const offset: number = zone.getOffset(probes[i]);
      if (Number.isFinite(offset) && offsets.indexOf(offset) < 0) {
        offsets.push(offset);
      }
    }
    const candidates: Array<number> = [];
    for (let i: number = 0; i < offsets.length; i++) {
      const candidate: number = wallUtc - offsets[i];
      const actualOffset: number = zone.getOffset(candidate);
      if (FollowupAttentionHelper.formatWallTime(candidate + actualOffset) === local) {
        if (candidates.indexOf(candidate) < 0) {
          candidates.push(candidate);
        }
      }
    }
    if (candidates.length === 0) {
      return { ok: false, at: 0, reason: 'nonexistent' };
    }
    if (candidates.length > 1) {
      return { ok: false, at: 0, reason: 'ambiguous' };
    }
    return { ok: true, at: candidates[0], reason: '' };
  }

  public static dueResolutionMessage(resolution: DueLocalResolution): string {
    if (resolution.ok) {
      return '';
    }
    if (resolution.reason === 'ambiguous') {
      return '当地时间因夏令时回拨有两个可能，请换一个时间';
    }
    if (resolution.reason === 'nonexistent') {
      return '当地时间因夏令时切换不存在，请换一个时间';
    }
    return '时间格式应为 YYYY-MM-DD HH:mm';
  }

  private static isValidTimeZone(tz: string): boolean {
    if (tz.length === 0) {
      return true;
    }
    try {
      const ids: Array<string> = i18n.TimeZone.getAvailableIDs();
      if (ids === undefined || ids === null || ids.length === 0) {
        return true;
      }
      const lower: string = tz.toLowerCase();
      for (let i: number = 0; i < ids.length; i++) {
        if (ids[i].toLowerCase() === lower) {
          return true;
        }
      }
      return false;
    } catch (err) {
      return false;
    }
  }

  /** Formats an instant as wall-clock `YYYY-MM-DD HH:mm` in the given IANA timezone. */
  public static formatFollowupTime(at: number, timezone: string): string {
    if (!Number.isFinite(at) || at <= 0) {
      return '';
    }
    const tz: string = (timezone ?? '').trim();
    if (tz.length > 0 && FollowupAttentionHelper.isValidTimeZone(tz)) {
      try {
        const zone: i18n.TimeZone = i18n.getTimeZone(tz);
        const offset: number = zone.getOffset(at);
        if (Number.isFinite(offset)) {
          return FollowupAttentionHelper.formatWallTime(at + offset);
        }
      } catch (err) {
        // Invalid or unsupported timezone id: fall back to device-local wall clock.
      }
    }
    const localOffset: number = -new Date(at).getTimezoneOffset() * 60000;
    return FollowupAttentionHelper.formatWallTime(at + localOffset);
  }

  /** `YYYY-MM-DDTHH:mm` input value for an instant in the follow-up's own timezone. */
  public static toFollowupInput(at: number, timezone: string): string {
    return FollowupAttentionHelper.formatFollowupTime(at, timezone).replace(' ', 'T');
  }

  public static defaultRestartInput(timezone: string): string {
    return FollowupAttentionHelper.toFollowupInput(Date.now() + 24 * 3600 * 1000, timezone);
  }

  private static formatWallTime(wallMs: number): string {
    const d: Date = new Date(wallMs);
    const yyyy: string = String(d.getUTCFullYear());
    const mo: string = String(d.getUTCMonth() + 1).padStart(2, '0');
    const dy: string = String(d.getUTCDate()).padStart(2, '0');
    const hh: string = String(d.getUTCHours()).padStart(2, '0');
    const mm: string = String(d.getUTCMinutes()).padStart(2, '0');
    return `${yyyy}-${mo}-${dy} ${hh}:${mm}`;
  }

  // ── Action error recovery (incl. 409 version conflict) ─────────────────────

  public static resolveActionFailure(status: number, rawMessage: string): ActionNotice {
    const message: string = (rawMessage ?? '').trim();
    if (status === 409) {
      return {
        ok: false,
        conflict: true,
        message: '跟进已被更新，已刷新，请重试。'
      };
    }
    if (status === 403) {
      return {
        ok: false,
        conflict: false,
        message: message.length > 0 ? message : '当前设备没有权限执行此操作。'
      };
    }
    if (status === 404) {
      return {
        ok: false,
        conflict: false,
        message: message.length > 0 ? message : '跟进记录不存在或任务已删除。'
      };
    }
    if (status === 400) {
      return {
        ok: false,
        conflict: false,
        message: message.length > 0 ? message : '请求无效，请检查时间或参数。'
      };
    }
    return {
      ok: false,
      conflict: false,
      message: message.length > 0 ? message : '操作失败，请稍后重试。'
    };
  }

  // ── Attention / pause / digest presentation ────────────────────────────────

  public static pauseKindLabel(kind: string): string {
    switch ((kind ?? '').trim()) {
      case 'source':
        return '来源';
      case 'followup':
        return '跟进';
      case 'routine':
        return '定时任务';
      case 'proactive':
        return '主动筛查';
      case 'task':
        return '任务';
      default:
        return '其他范围';
    }
  }

  public static pauseKinds(): Array<string> {
    return ['source', 'followup', 'routine', 'task', 'proactive'];
  }

  public static resolvePauseScopeOptions(overview: AttentionOverview | null, kind: string): Array<PauseScopeOption> {
    const options: Array<PauseScopeOption> = [];
    if (overview === null) {
      return options;
    }
    const agreements = overview.agreements;
    if (kind === 'source') {
      for (let i: number = 0; i < agreements.sources.length; i++) {
        const src: PauseSourceView = agreements.sources[i];
        options.push({ id: src.id, label: src.title.length > 0 ? src.title : src.id });
      }
    } else if (kind === 'followup') {
      for (let i: number = 0; i < agreements.followups.length; i++) {
        const f: PauseAgreementView = agreements.followups[i];
        const target: string = f.targetLabel.trim().length > 0 ? f.targetLabel.trim() : f.targetEmail.trim();
        const base: string = target.length > 0 ? target : f.id;
        options.push({ id: f.id, label: f.paused ? `${base} · 已暂停` : base });
      }
    } else if (kind === 'routine') {
      for (let i: number = 0; i < agreements.routines.length; i++) {
        const r = agreements.routines[i];
        options.push({ id: r.id, label: r.schedule.length > 0 ? `${r.name} · ${r.schedule}` : r.name });
      }
    } else if (kind === 'task') {
      for (let i: number = 0; i < agreements.tasks.length; i++) {
        const t = agreements.tasks[i];
        options.push({ id: t.id, label: t.title.length > 0 ? t.title : t.id });
      }
    } else if (kind === 'proactive') {
      options.push({ id: '*', label: '全部来源的主动筛查' });
    }
    return options;
  }

  public static resolvePauseScopeText(pause: PauseWithImpact): string {
    const kindLabel: string = FollowupAttentionHelper.pauseKindLabel(pause.kind);
    let title: string = pause.targetId;
    if (pause.kind === 'source' && pause.impact.sources.length > 0) {
      title = pause.impact.sources[0].title.length > 0 ? pause.impact.sources[0].title : pause.targetId;
    } else if (pause.kind === 'followup' && pause.impact.followups.length > 0) {
      const f: PauseAgreementView = pause.impact.followups[0];
      title = f.targetLabel.trim().length > 0 ? f.targetLabel.trim() : (f.targetEmail.trim().length > 0 ? f.targetEmail.trim() : pause.targetId);
    } else if (pause.kind === 'routine' && pause.impact.routines.length > 0) {
      title = pause.impact.routines[0].name.length > 0 ? pause.impact.routines[0].name : pause.targetId;
    } else if (pause.kind === 'task' && pause.impact.tasks.length > 0) {
      title = pause.impact.tasks[0].title.length > 0 ? pause.impact.tasks[0].title : pause.targetId;
    } else if (pause.kind === 'proactive') {
      title = pause.targetId === '*' ? '全部来源的主动筛查' : `来源「${pause.targetId}」的主动筛查`;
    }
    return `${kindLabel} · ${title}`;
  }

  /**
   * Builds the human-readable impact scope: every affected agreement plus the unaffected items
   * (`unaffected.otherSources`, manual work and approvals) that background pause never stops.
   */
  public static summarizePauseImpact(impact: PauseImpact | null): PauseImpactSummary {
    const affected: Array<string> = [];
    const unaffected: Array<string> = [];
    if (impact === null) {
      return { affectedLines: affected, unaffectedLines: unaffected, hasAffected: false, proactive: false };
    }
    for (let i: number = 0; i < impact.followups.length; i++) {
      const f: PauseAgreementView = impact.followups[i];
      const target: string = f.targetLabel.trim().length > 0 ? f.targetLabel.trim() : (f.targetEmail.trim().length > 0 ? f.targetEmail.trim() : f.id);
      affected.push(`跟进：${target}`);
    }
    for (let i: number = 0; i < impact.routines.length; i++) {
      const r = impact.routines[i];
      affected.push(r.schedule.length > 0 ? `定时任务：${r.name}（${r.schedule}）` : `定时任务：${r.name}`);
    }
    for (let i: number = 0; i < impact.sources.length; i++) {
      const s: PauseSourceView = impact.sources[i];
      affected.push(`来源：${s.title.length > 0 ? s.title : s.id}`);
    }
    for (let i: number = 0; i < impact.tasks.length; i++) {
      const t = impact.tasks[i];
      affected.push(`任务：${t.title.length > 0 ? t.title : t.id}`);
    }
    if (impact.proactive) {
      affected.push('主动筛查：暂停');
    }
    const otherTitles: Array<string> = [];
    for (let i: number = 0; i < impact.unaffected.otherSources.length; i++) {
      const src: PauseSourceView = impact.unaffected.otherSources[i];
      otherTitles.push(src.title.length > 0 ? src.title : src.id);
    }
    const unaffectedParts: Array<string> = [];
    if (otherTitles.length > 0) {
      unaffectedParts.push(`其他来源（${otherTitles.join('、')}）`);
    } else {
      unaffectedParts.push('其他来源');
    }
    if (impact.unaffected.manualWork) {
      unaffectedParts.push('手动工作');
    }
    if (impact.unaffected.approvals) {
      unaffectedParts.push('审批');
    }
    unaffected.push(`不受影响：${unaffectedParts.join('、')}。`);
    return {
      affectedLines: affected,
      unaffectedLines: unaffected,
      hasAffected: affected.length > 0,
      proactive: impact.proactive
    };
  }

  public static resolveResumeNotice(results: Array<PauseResumeResult>): string {
    let firstBad: string = '';
    let hasUnknown: boolean = false;
    for (let i: number = 0; i < results.length; i++) {
      const status: string = (results[i].status ?? '').trim();
      const detail: string = (results[i].detail ?? '').trim();
      if (status === 'unverifiable' || status === 'cancelled' || status === 'disabled' || status === 'still_paused') {
        if (firstBad.length === 0) {
          firstBad = detail.length > 0 ? detail : '已恢复，但部分项无法核实或仍在暂停。';
        }
      } else if (status !== 'resumed' && status !== 'rescheduled' && status !== 'preserved') {
        hasUnknown = true;
      }
    }
    if (firstBad.length > 0) {
      return firstBad;
    }
    if (hasUnknown) {
      return '已提交恢复，部分项状态未知，请稍后刷新。';
    }
    return '已恢复：只核实现状一次，不批量补报。';
  }

  public static resolvePauseActionNotice(status: number, rawMessage: string): ActionNotice {
    if (status === 409) {
      return {
        ok: false,
        conflict: true,
        message: rawMessage.trim().length > 0 ? rawMessage.trim() : '暂停状态已变化，已刷新，请重试。'
      };
    }
    return FollowupAttentionHelper.resolveActionFailure(status, rawMessage);
  }

  public static resolveDigestFact(matter: DigestMatter): string {
    const card = matter.card;
    if (card !== undefined && card !== null) {
      const label: string = card.label !== undefined ? card.label.trim() : '';
      const unit: string = card.unit !== undefined ? card.unit.trim() : '';
      const note: string = card.note !== undefined ? card.note.trim() : '';
      const prefix: string = label.length > 0 ? `${label} · ` : '';
      const moneyPrefix: string = unit === '¥' ? '¥' : '';
      const unitSuffix: string = unit.length > 0 && unit !== '¥' ? unit : '';
      const noteSuffix: string = note.length > 0 ? ` · ${note}` : '';
      return `${prefix}${moneyPrefix}${card.value}${unitSuffix}${noteSuffix}`;
    }
    const text: string = (matter.text ?? '').trim();
    if (text.length > 0) {
      return text;
    }
    return (matter.title ?? '').trim();
  }

  public static digestCheckedLabel(at: number): string {
    if (!Number.isFinite(at) || at <= 0) {
      return '';
    }
    const d: Date = new Date(at);
    const mo: string = String(d.getMonth() + 1).padStart(2, '0');
    const dy: string = String(d.getDate()).padStart(2, '0');
    const hh: string = String(d.getHours()).padStart(2, '0');
    const mm: string = String(d.getMinutes()).padStart(2, '0');
    return `${mo}-${dy} ${hh}:${mm}`;
  }

  public static resolveDigestConsumeNotice(deliveredCount: number, bannerSuppressed: boolean): string {
    if (deliveredCount <= 0) {
      return '没有新的有效变化，未发空摘要';
    }
    if (bannerSuppressed) {
      return `已汇总 ${deliveredCount} 条变化（当前静音/安静期/横幅关闭，仅站内汇总，未弹系统提醒）`;
    }
    return `已汇总 ${deliveredCount} 条变化`;
  }

  public static resolvePauseMuteHeadline(muted: boolean): string {
    return muted ? '普通提醒已静音（后台检查照常）' : '提醒与后台检查';
  }

  public static resolvePauseCountLabel(overview: AttentionOverview | null): string {
    if (overview === null) {
      return '';
    }
    const count: number = overview.pauses.length;
    return count > 0 ? `已暂停 ${count} 项` : '';
  }

  public static resolveDigestCountLabel(count: number): string {
    return `${count} 条待汇总`;
  }

  /** Maps a stored pause row to a selectable scope (used when resuming one row). */
  public static toResumeScope(pause: BackgroundPause): PauseScopeOption {
    return { id: pause.targetId, label: `${FollowupAttentionHelper.pauseKindLabel(pause.kind)} · ${pause.targetId}` };
  }
}
