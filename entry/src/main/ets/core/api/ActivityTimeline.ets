import {
  TicketDetail,
  TicketItem,
  TicketTimelineStep,
  TicketTimelineThought,
  TranscriptItem
} from './Models';

export interface TimelineStepItem {
  id: string;
  callId: string;
  tool: string;
  iconName: string;
  title: string;
  brief: string;
  status: string; // 'done' | 'running' | 'failed'
  commandOrInput: string;
  outputText: string;
  durationLabel: string;
  startedAt: number;
  finishedAt: number;
}

export interface ParsedActivityDetail {
  statusKind: string; // 'running' | 'done' | 'failed' | 'attention'
  statusLabel: string;
  headline: string;
  fullSummary: string;
  steps: Array<TimelineStepItem>;
  thoughts: Array<string>;
}

/**
 * Thin view-model mapper for Companion Activity L1/L2/L3 views.
 * Consumes server-computed structured timeline fields (`tickets.timeline` feature on `/v1/tickets*`)
 * as the single source of truth, with minimal graceful degradation for older daemons.
 */
export class ActivityTimeline {
  public static readonly SERVER_TIMELINE_FEATURE: string = 'tickets.timeline';

  public static resolveIconFromKind(iconKind: string | undefined): string {
    const kind: string = (iconKind ?? '').trim().toLowerCase();
    if (kind === 'terminal') {
      return 'terminal';
    }
    if (kind === 'file') {
      return 'file_text';
    }
    if (kind === 'web') {
      return 'globe';
    }
    if (kind === 'settings') {
      return 'settings';
    }
    if (kind === 'memory') {
      return 'book_open';
    }
    if (kind === 'error') {
      return 'shield_alert';
    }
    if (kind === 'check') {
      return 'circle_check';
    }
    return '';
  }

  public static resolveTicketIcon(ticket: TicketItem): string {
    const mapped: string = ActivityTimeline.resolveIconFromKind(ticket.iconKind);
    if (mapped.length > 0) {
      return mapped;
    }
    if (ticket.currentStep !== undefined && ticket.currentStep !== null) {
      return ActivityTimeline.resolveToolIcon(ticket.currentStep.tool);
    }
    if (ticket.ended !== undefined && ticket.ended !== null) {
      return ticket.ended.outcome === 'completed' ? 'circle_check' : 'shield_alert';
    }
    return 'activity';
  }

  public static resolveToolIcon(toolName: string): string {
    const t: string = toolName.trim().toLowerCase();
    if (t.indexOf('shell') >= 0 || t.indexOf('exec') >= 0 || t.indexOf('job') >= 0 || t.indexOf('bash') >= 0) {
      return 'terminal';
    }
    if (t.indexOf('file') >= 0 || t.indexOf('read') >= 0 || t.indexOf('write') >= 0 || t.indexOf('edit') >= 0) {
      return 'file_text';
    }
    if (t.indexOf('web') >= 0 || t.indexOf('browser') >= 0 || t.indexOf('fetch') >= 0 || t.indexOf('search') >= 0) {
      return 'globe';
    }
    if (t.indexOf('remember') >= 0 || t.indexOf('memory') >= 0) {
      return 'book_open';
    }
    if (t.indexOf('setting') >= 0 || t.indexOf('routine') >= 0 || t.indexOf('proactive') >= 0 || t.indexOf('instruction') >= 0) {
      return 'settings';
    }
    if (t === 'report' || t === 'finish' || t === 'complete') {
      return 'circle_check';
    }
    return 'activity';
  }

  public static resolveStatusKind(ticket: TicketItem): string {
    if (ticket.attention !== undefined && ticket.attention !== null) {
      return 'attention';
    }
    if (ticket.ended !== undefined && ticket.ended !== null) {
      return ticket.ended.outcome === 'completed' ? 'done' : 'failed';
    }
    return 'running';
  }

  public static resolveStatusLabel(ticket: TicketItem): string {
    const kind: string = ActivityTimeline.resolveStatusKind(ticket);
    if (kind === 'attention') {
      return '待确认';
    }
    if (kind === 'done') {
      return '已完成';
    }
    if (kind === 'failed') {
      return '未完成';
    }
    return '进行中';
  }

  /**
   * Resolves the L1 activity card subtitle:
   * - Prefers server-cleaned `ticket.cardSummary` when available.
   * - Falls back to a lightweight first-line preview for legacy daemons without `tickets.timeline`.
   */
  public static resolveCardSubtitle(ticket: TicketItem, serverTimelineSupported: boolean = true): string {
    if (ticket.cardSummary !== undefined) {
      return ticket.cardSummary.trim();
    }
    if (serverTimelineSupported) {
      // Modern server intentionally omits or leaves cardSummary empty when there is no clean line
      if (ticket.currentStep !== undefined && ticket.currentStep !== null && ticket.ended === null) {
        return ActivityTimeline.firstCleanLine(ticket.currentStep.label || ticket.currentStep.tool, 34);
      }
    }
    if (ticket.ended !== undefined && ticket.ended !== null) {
      if (ticket.latestReport !== undefined && ticket.latestReport !== null) {
        return ActivityTimeline.firstCleanLine(ticket.latestReport.summary, 44);
      }
      if (ticket.ended.reason !== undefined) {
        return ActivityTimeline.firstCleanLine(ticket.ended.reason, 44);
      }
      return '';
    }
    if (ticket.currentStep !== undefined && ticket.currentStep !== null) {
      return ActivityTimeline.firstCleanLine(ticket.currentStep.label || ticket.currentStep.tool, 34);
    }
    if (ticket.latestReport !== undefined && ticket.latestReport !== null) {
      return ActivityTimeline.firstCleanLine(ticket.latestReport.summary, 44);
    }
    return '';
  }

  public static resolveRunningProgressLine(ticket: TicketItem): string {
    const count: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 1;
    const stepText: string = ticket.cardSummary !== undefined && ticket.cardSummary.trim().length > 0
      ? ticket.cardSummary.trim()
      : (ticket.currentStep !== undefined && ticket.currentStep !== null
        ? ActivityTimeline.firstCleanLine(ticket.currentStep.label || ticket.currentStep.tool, 34)
        : '');
    if (stepText.length > 0) {
      return `第 ${count} 步 · ${stepText}`;
    }
    return `正在处理 · 第 ${count} 步`;
  }

  /**
   * Maps `GET /v1/tickets/:id` into L2/L3 view state.
   * Directly consumes server-computed `steps` / `thoughts` / `summaryHeadline` / `fullSummary`
   * whenever present, falling back to minimal transcript pairing only for legacy servers.
   */
  public static parseTicketDetail(detail: TicketDetail, serverTimelineSupported: boolean = true): ParsedActivityDetail {
    const ticket: TicketItem = detail.ticket;
    const statusKind: string = ActivityTimeline.resolveStatusKind(ticket);
    const statusLabel: string = ActivityTimeline.resolveStatusLabel(ticket);

    // Primary path: consume server-structured timeline (`tickets.timeline`)
    if (detail.steps !== undefined && (serverTimelineSupported || detail.steps.length > 0)) {
      const fullSummary: string = ActivityTimeline.resolveFullSummary(detail);
      const headline: string = detail.summaryHeadline !== undefined
        ? detail.summaryHeadline.trim()
        : (ticket.cardSummary !== undefined ? ticket.cardSummary.trim() : ActivityTimeline.firstCleanLine(fullSummary, 44));

      const steps: Array<TimelineStepItem> = [];
      for (let i: number = 0; i < detail.steps.length; i++) {
        steps.push(ActivityTimeline.mapServerStep(detail.steps[i]));
      }

      const thoughts: Array<string> = [];
      if (detail.thoughts !== undefined) {
        for (let i: number = 0; i < detail.thoughts.length; i++) {
          const item: TicketTimelineThought = detail.thoughts[i];
          const text: string = item.text.trim();
          if (text.length > 0) {
            thoughts.push(text);
          }
        }
      }

      return {
        statusKind: statusKind,
        statusLabel: statusLabel,
        headline: headline,
        fullSummary: fullSummary,
        steps: steps,
        thoughts: thoughts
      };
    }

    // Legacy fallback path: minimal O(1) transcript pairing when connected to an older daemon
    return ActivityTimeline.parseLegacyTranscript(detail, statusKind, statusLabel);
  }

  private static mapServerStep(step: TicketTimelineStep): TimelineStepItem {
    const mappedIcon: string = ActivityTimeline.resolveIconFromKind(step.iconKind);
    const iconName: string = mappedIcon.length > 0 ? mappedIcon : ActivityTimeline.resolveToolIcon(step.tool);
    const durationLabel: string = step.durationMs >= 50
      ? ActivityTimeline.formatDuration(step.durationMs)
      : '';
    return {
      id: step.id,
      callId: step.callId,
      tool: step.tool,
      iconName: iconName,
      title: step.title.length > 0 ? step.title : step.tool,
      brief: step.brief,
      status: step.status,
      commandOrInput: step.commandOrInput,
      outputText: step.outputText,
      durationLabel: durationLabel,
      startedAt: step.startedAt,
      finishedAt: step.finishedAt
    };
  }

  private static parseLegacyTranscript(
    detail: TicketDetail,
    statusKind: string,
    statusLabel: string
  ): ParsedActivityDetail {
    const ticket: TicketItem = detail.ticket;
    const fullSummary: string = ActivityTimeline.resolveFullSummary(detail);
    const headline: string = ActivityTimeline.firstCleanLine(fullSummary, 44);
    const steps: Array<TimelineStepItem> = [];
    const thoughts: Array<string> = [];
    const items: Array<TranscriptItem> = detail.transcript ?? [];

    const resultsByCallId: Map<string, TranscriptItem> = new Map<string, TranscriptItem>();
    for (let i: number = 0; i < items.length; i++) {
      const it: TranscriptItem = items[i];
      if (it.kind === 'tool-result' && it.callId !== undefined && it.callId.length > 0) {
        resultsByCallId.set(it.callId, it);
      }
    }

    let stepSeq: number = 0;
    for (let i: number = 0; i < items.length; i++) {
      const it: TranscriptItem = items[i];
      if (it.kind === 'tool-call') {
        stepSeq += 1;
        const callId: string = it.callId !== undefined && it.callId.length > 0 ? it.callId : `step_${stepSeq}`;
        const matchedResult: TranscriptItem | undefined = resultsByCallId.get(callId);
        const toolName: string = it.tool !== undefined && it.tool.length > 0 ? it.tool : 'tool';
        const inputText: string = ActivityTimeline.stringifyInputFallback(it.input);
        const rawOut: string = matchedResult !== undefined && matchedResult.output !== undefined
          ? String(matchedResult.output).trim()
          : '';
        const finishedAt: number = matchedResult !== undefined ? matchedResult.at : 0;
        const stepStatus: string = matchedResult === undefined
          ? (detail.running ? 'running' : 'done')
          : 'done';
        const elapsedMs: number = finishedAt > 0 && it.at > 0 ? finishedAt - it.at : 0;

        steps.push({
          id: it.id.length > 0 ? it.id : `tc_${stepSeq}`,
          callId: callId,
          tool: toolName,
          iconName: ActivityTimeline.resolveToolIcon(toolName),
          title: toolName,
          brief: stepStatus === 'running'
            ? '正在等待执行结果'
            : ActivityTimeline.firstCleanLine(rawOut || inputText, 44),
          status: stepStatus,
          commandOrInput: inputText,
          outputText: rawOut,
          durationLabel: elapsedMs >= 50 ? ActivityTimeline.formatDuration(elapsedMs) : '',
          startedAt: it.at,
          finishedAt: finishedAt
        });
      } else if (it.kind === 'reasoning' || it.kind === 'thinking' || it.kind === 'text') {
        const body: string = (it.text ?? it.message ?? '').trim();
        if (body.length > 0) {
          thoughts.push(body);
        }
      }
    }

    if (steps.length === 0 && ticket.currentStep !== undefined && ticket.currentStep !== null) {
      const st: string = ticket.currentStep.status === 'failed'
        ? 'failed'
        : (ticket.currentStep.status === 'running' ? 'running' : 'done');
      steps.push({
        id: 'current_step_fallback',
        callId: 'current',
        tool: ticket.currentStep.tool || 'worker',
        iconName: ActivityTimeline.resolveToolIcon(ticket.currentStep.tool || ''),
        title: ActivityTimeline.firstCleanLine(ticket.currentStep.label || ticket.currentStep.tool || '执行步骤', 34),
        brief: headline,
        status: st,
        commandOrInput: ticket.currentStep.label || '',
        outputText: fullSummary,
        durationLabel: '',
        startedAt: ticket.createdAt,
        finishedAt: ticket.updatedAt
      });
    }

    return {
      statusKind: statusKind,
      statusLabel: statusLabel,
      headline: headline,
      fullSummary: fullSummary,
      steps: steps,
      thoughts: thoughts
    };
  }

  private static resolveFullSummary(detail: TicketDetail): string {
    if (detail.fullSummary !== undefined && detail.fullSummary.trim().length > 0) {
      return detail.fullSummary.trim();
    }
    const ticket: TicketItem = detail.ticket;
    if (ticket.latestReport !== undefined && ticket.latestReport !== null &&
      ticket.latestReport.summary.trim().length > 0) {
      return ticket.latestReport.summary.trim();
    }
    if (detail.reports && detail.reports.length > 0) {
      for (let i: number = 0; i < detail.reports.length; i++) {
        const summary: string = detail.reports[i].summary.trim();
        if (summary.length > 0) {
          return summary;
        }
      }
    }
    return '';
  }

  private static stringifyInputFallback(input: Object | undefined): string {
    if (input === undefined || input === null) {
      return '';
    }
    try {
      const map: Record<string, Object> = input as Record<string, Object>;
      const keys: Array<string> = ['command', 'path', 'url', 'query', 'summary'];
      for (let i: number = 0; i < keys.length; i++) {
        const val: Object | undefined = map[keys[i]];
        if (typeof val === 'string' && val.trim().length > 0) {
          return val.trim();
        }
      }
      const text: string = JSON.stringify(input, null, 2);
      return text === '{}' || text === 'null' ? '' : text;
    } catch (err) {
      return '';
    }
  }

  private static firstCleanLine(raw: string, maxLen: number): string {
    if (!raw || raw.trim().length === 0) {
      return '';
    }
    const lines: Array<string> = raw.replace(/\r\n/g, '\n').split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const line: string = lines[i].trim().replace(/^#{1,6}\s+/, '').replace(/(\.{2,}|…+)\s*$/g, '').trim();
      if (line.length === 0 || line.startsWith('```') || line.startsWith('{') || line.startsWith('[')) {
        continue;
      }
      const compact: string = line.replace(/\s+/g, ' ');
      return compact.length <= maxLen ? compact : compact.substring(0, maxLen).trim();
    }
    return '';
  }

  public static formatDuration(ms: number): string {
    if (ms < 1000) {
      return `${Math.max(1, Math.round(ms))} ms`;
    }
    const sec: number = Math.round(ms / 100) / 10;
    return `${sec} s`;
  }
}
