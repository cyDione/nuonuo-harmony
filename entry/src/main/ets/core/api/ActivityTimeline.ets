import {
  TicketDetail,
  TicketItem,
  TicketTimelineStep,
  TicketTimelineThought,
  TranscriptItem
} from './Models';

/**
 * Single chronological tool-call step in L2/L3 Activity trace.
 * Preserves 1:1 fidelity with actual tool invocations (including parallel concurrent calls)
 * and uses lightweight generic Chinese tool-category labels (zero extra AI calls, zero regex guessing).
 */
export interface TimelineStepItem {
  id: string;
  callId: string;
  tool: string;
  iconName: string;
  title: string;
  targetLine: string;
  brief: string;
  status: string; // 'done' | 'running' | 'failed'
  commandOrInput: string;
  outputText: string;
  durationMs: number;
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
 * Thin chronological view-model mapper for Companion Activity L1/L2/L3 views.
 * - Maps common tools to simple, universal Chinese action names (`执行命令`, `搜索`, `访问网页`, `读取文件`, `调用 xxx`)
 *   purely locally (0 AI calls, 0 over-specific heuristics).
 * - Preserves exact chronological execution order (earliest at top, extending downward;
 *   parallel concurrent tool calls each render as their own live running row).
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
    if (ticket.currentStep !== undefined && ticket.currentStep !== null &&
      (ticket.ended === undefined || ticket.ended === null)) {
      return ActivityTimeline.resolveToolIcon(ticket.currentStep.tool);
    }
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

  /**
   * Maps a raw tool identifier to its clean semantic Lucide icon name.
   */
  public static resolveToolIcon(toolName: string): string {
    const t: string = (toolName ?? '').trim().toLowerCase();
    if (t.indexOf('search') >= 0 || t.indexOf('find') >= 0 || t.indexOf('grep') >= 0) {
      return 'search';
    }
    if (t === 'shell' || t === 'local_shell' || t === 'computer' ||
      t.indexOf('exec') >= 0 || t.indexOf('bash') >= 0 || t.indexOf('job') >= 0) {
      return 'terminal';
    }
    if (t.indexOf('web') >= 0 || t.indexOf('browser') >= 0 || t.indexOf('fetch') >= 0 || t.indexOf('http') >= 0) {
      return 'globe';
    }
    if (t.indexOf('file') >= 0 || t.indexOf('read') >= 0 || t.indexOf('write') >= 0 ||
      t.indexOf('edit') >= 0 || t.indexOf('dir') >= 0 || t.indexOf('path') >= 0) {
      return 'file_text';
    }
    if (t.indexOf('remember') >= 0 || t.indexOf('memory') >= 0 || t === 'recall') {
      return 'book_open';
    }
    if (t.indexOf('setting') >= 0 || t.indexOf('routine') >= 0 || t.indexOf('proactive') >= 0 ||
      t.indexOf('instruction') >= 0 || t.indexOf('skill') >= 0) {
      return 'settings';
    }
    if (t === 'report' || t === 'finish' || t === 'complete') {
      return 'sparkles';
    }
    return 'activity';
  }

  /**
   * Maps common tool names to simple, generic Chinese action names (zero AI, zero over-specific guessing).
   * Unrecognized / plugin / MCP tools display transparently as `调用 <toolName>`.
   */
  public static resolveToolDisplayTitle(toolName: string): string {
    const raw: string = (toolName ?? '').trim();
    const t: string = raw.toLowerCase();
    if (t.length === 0) {
      return '执行工具';
    }
    if (t === 'shell' || t === 'local_shell' || t === 'exec' || t === 'bash' || t === 'computer') {
      return '执行命令';
    }
    if (t.indexOf('search') >= 0 || t.indexOf('grep') >= 0 || t === 'find_files' || t === 'find_by_name') {
      return '搜索';
    }
    if (t === 'web_fetch' || t === 'fetch' || t.indexOf('browser') >= 0 || t.indexOf('web') >= 0) {
      return '访问网页';
    }
    if (t === 'read_file' || t === 'view_file') {
      return '读取文件';
    }
    if (t === 'write_file' || t === 'create_file') {
      return '写入文件';
    }
    if (t === 'edit_file' || t === 'patch_file' || t === 'replace_file') {
      return '编辑文件';
    }
    if (t === 'list_dir') {
      return '查看目录';
    }
    if (t === 'remember' || t === 'save_memory') {
      return '写入记忆';
    }
    if (t.indexOf('memory') >= 0 || t === 'recall') {
      return '检索记忆';
    }
    if (t === 'update_my_settings' || t === 'get_my_settings' ||
      t === 'update_instructions' || t === 'update_proactive') {
      return '调整设置';
    }
    if (t === 'schedule_routine' || t === 'update_routine') {
      return '定时任务';
    }
    if (t === 'propose_skill' || t.indexOf('skill') >= 0) {
      return '配置技能';
    }
    if (t === 'report' || t === 'finish' || t === 'complete') {
      return '汇报结果';
    }
    if (t === 'start_task' || t === 'subagent' || t === 'spawn') {
      return '派发任务';
    }
    if (t.indexOf('job') >= 0) {
      return '查询进程';
    }
    return `调用 ${raw}`;
  }

  /**
   * Extracts a clean single-line target/command subtitle from a tool's input (e.g. shell command, URL, file path).
   */
  public static formatCompactTargetLine(toolName: string, commandOrInput: string): string {
    const t: string = (toolName ?? '').trim().toLowerCase();
    if (t === 'report' || t === 'finish' || t === 'complete') {
      return '';
    }
    const raw: string = (commandOrInput ?? '').trim();
    if (raw.length === 0) {
      return '';
    }
    const lines: Array<string> = raw.replace(/\r\n/g, '\n').split('\n');
    let first: string = '';
    for (let i: number = 0; i < lines.length; i++) {
      const candidate: string = lines[i].trim();
      if (candidate.length > 0 && !candidate.startsWith('#')) {
        first = candidate.replace(/\s+/g, ' ');
        break;
      }
    }
    if (first.length === 0) {
      return '';
    }
    return first.length > 76 ? `${first.substring(0, 76)}…` : first;
  }

  public static formatToolReelLine(step: TimelineStepItem): string {
    const label: string = ActivityTimeline.resolveToolDisplayTitle(step.tool);
    if (step.targetLine.length > 0) {
      return `${label} · ${step.targetLine}`;
    }
    return label;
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

  public static resolveCardSubtitle(ticket: TicketItem, serverTimelineSupported: boolean = true): string {
    if (ticket.cardSummary !== undefined && ticket.cardSummary !== null && ticket.cardSummary.trim().length > 0) {
      return ticket.cardSummary.trim();
    }
    if (serverTimelineSupported) {
      if (ticket.currentStep !== undefined && ticket.currentStep !== null && ticket.ended === null) {
        return ActivityTimeline.resolveToolDisplayTitle(ticket.currentStep.tool);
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
      return ActivityTimeline.resolveToolDisplayTitle(ticket.currentStep.tool);
    }
    if (ticket.latestReport !== undefined && ticket.latestReport !== null) {
      return ActivityTimeline.firstCleanLine(ticket.latestReport.summary, 44);
    }
    return '';
  }

  public static resolveRunningProgressLine(ticket: TicketItem): string {
    const count: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 1;
    const stepText: string = ticket.currentStep !== undefined && ticket.currentStep !== null
      ? ActivityTimeline.resolveToolDisplayTitle(ticket.currentStep.tool)
      : (ticket.cardSummary !== undefined ? ticket.cardSummary.trim() : '');
    if (stepText.length > 0) {
      return `第 ${count} 步 · ${stepText}`;
    }
    return `正在处理 · 第 ${count} 步`;
  }

  /**
   * Maps `GET /v1/tickets/:id` into chronological L2/L3 view state.
   */
  public static parseTicketDetail(detail: TicketDetail, serverTimelineSupported: boolean = true): ParsedActivityDetail {
    const ticket: TicketItem = detail.ticket;
    const statusKind: string = ActivityTimeline.resolveStatusKind(ticket);
    const statusLabel: string = ActivityTimeline.resolveStatusLabel(ticket);

    if (detail.steps !== undefined && detail.steps !== null && (serverTimelineSupported || detail.steps.length > 0)) {
      const fullSummary: string = ActivityTimeline.resolveFullSummary(detail);
      const headline: string = detail.summaryHeadline !== undefined && detail.summaryHeadline !== null &&
        detail.summaryHeadline.trim().length > 0
        ? detail.summaryHeadline.trim()
        : (ticket.cardSummary !== undefined && ticket.cardSummary !== null && ticket.cardSummary.trim().length > 0
          ? ticket.cardSummary.trim()
          : ActivityTimeline.firstCleanLine(fullSummary, 44));

      const activeJobIds: Set<string> = ActivityTimeline.collectActiveJobIds(detail);
      const steps: Array<TimelineStepItem> = [];
      for (let i: number = 0; i < detail.steps.length; i++) {
        const rawStep: TicketTimelineStep = detail.steps[i];
        if (ActivityTimeline.isHiddenInternalTool(rawStep.tool) && rawStep.status !== 'failed') {
          continue;
        }
        steps.push(ActivityTimeline.mapServerStep(rawStep, activeJobIds));
      }

      const thoughts: Array<string> = [];
      if (detail.thoughts !== undefined && detail.thoughts !== null) {
        for (let i: number = 0; i < detail.thoughts.length; i++) {
          const item: TicketTimelineThought = detail.thoughts[i];
          // Unknown future thought kinds are still accepted; only empty text is skipped.
          const text: string = item !== undefined && item !== null ? (item.text ?? '').trim() : '';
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

    return ActivityTimeline.parseLegacyTranscript(detail, statusKind, statusLabel);
  }

  public static isHiddenInternalTool(toolName: string): boolean {
    const t: string = (toolName ?? '').trim().toLowerCase();
    return t === 'report' ||
      t === 'handback' ||
      t === 'finish' ||
      t === 'complete' ||
      t === 'job_status' ||
      t === 'local_job_status';
  }

  private static collectActiveJobIds(detail: TicketDetail): Set<string> {
    const ids: Set<string> = new Set<string>();
    if (detail.jobs !== undefined && detail.jobs.length > 0) {
      for (let i: number = 0; i < detail.jobs.length; i++) {
        const jid: string = (detail.jobs[i].jobId ?? '').trim();
        if (jid.length > 0) {
          ids.add(jid);
        }
      }
    }
    return ids;
  }

  private static isDetachedJobStillRunning(outputText: string, activeJobIds: Set<string>): boolean {
    if (activeJobIds.size === 0 || outputText.length === 0) {
      return false;
    }
    const match: RegExpExecArray | null = /\[(job_[a-zA-Z0-9_-]+)/.exec(outputText);
    if (match !== null && match.length > 1) {
      return activeJobIds.has(match[1]);
    }
    return false;
  }

  private static resolveReportTitle(serverTitle: string): string {
    const s: string = (serverTitle ?? '').trim();
    if (s.indexOf('同步') >= 0 || s.indexOf('进展') >= 0) {
      return '同步进展';
    }
    return '汇报结果';
  }

  private static mapServerStep(step: TicketTimelineStep, activeJobIds: Set<string>): TimelineStepItem {
    const iconName: string = ActivityTimeline.resolveToolIcon(step.tool);
    const detachedRunning: boolean = step.status === 'done' &&
      ActivityTimeline.isDetachedJobStillRunning(step.outputText, activeJobIds);
    const resolvedStatus: string = detachedRunning ? 'running' : step.status;
    const durationMs: number = !detachedRunning && step.durationMs > 0 ? step.durationMs : 0;
    const durationLabel: string = durationMs >= 50
      ? ActivityTimeline.formatDuration(durationMs)
      : '';
    const lowerTool: string = (step.tool ?? '').trim().toLowerCase();
    const displayTitle: string = (lowerTool === 'report' || lowerTool === 'finish' || lowerTool === 'complete')
      ? ActivityTimeline.resolveReportTitle(step.title)
      : ActivityTimeline.resolveToolDisplayTitle(step.tool);
    return {
      id: step.id,
      callId: step.callId,
      tool: step.tool,
      iconName: iconName,
      title: displayTitle,
      targetLine: ActivityTimeline.formatCompactTargetLine(step.tool, step.commandOrInput),
      brief: step.brief,
      status: resolvedStatus,
      commandOrInput: step.commandOrInput,
      outputText: step.outputText,
      durationMs: durationMs,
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
        if (ActivityTimeline.isHiddenInternalTool(toolName) && stepStatus !== 'failed') {
          continue;
        }
        const elapsedMs: number = finishedAt > 0 && it.at > 0 ? finishedAt - it.at : 0;

        steps.push({
          id: it.id.length > 0 ? it.id : `tc_${stepSeq}`,
          callId: callId,
          tool: toolName,
          iconName: ActivityTimeline.resolveToolIcon(toolName),
          title: ActivityTimeline.resolveToolDisplayTitle(toolName),
          targetLine: ActivityTimeline.formatCompactTargetLine(toolName, inputText),
          brief: stepStatus === 'running'
            ? '正在等待执行结果'
            : ActivityTimeline.firstCleanLine(rawOut || inputText, 44),
          status: stepStatus,
          commandOrInput: inputText,
          outputText: rawOut,
          durationMs: elapsedMs > 0 ? elapsedMs : 0,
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
      const fallbackTool: string = ticket.currentStep.tool || 'worker';
      const fallbackCmd: string = ticket.currentStep.command || ticket.currentStep.label || '';
      steps.push({
        id: 'current_step_fallback',
        callId: 'current',
        tool: fallbackTool,
        iconName: ActivityTimeline.resolveToolIcon(fallbackTool),
        title: ActivityTimeline.resolveToolDisplayTitle(fallbackTool),
        targetLine: ActivityTimeline.formatCompactTargetLine(fallbackTool, fallbackCmd),
        brief: headline,
        status: st,
        commandOrInput: fallbackCmd,
        outputText: fullSummary,
        durationMs: 0,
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
    if (detail.fullSummary !== undefined && detail.fullSummary !== null && detail.fullSummary.trim().length > 0) {
      return detail.fullSummary.trim();
    }
    const ticket: TicketItem = detail.ticket;
    if (ticket.latestReport !== undefined && ticket.latestReport !== null &&
      ticket.latestReport.summary !== undefined && ticket.latestReport.summary !== null &&
      ticket.latestReport.summary.trim().length > 0) {
      return ticket.latestReport.summary.trim();
    }
    if (detail.reports && detail.reports.length > 0) {
      for (let i: number = 0; i < detail.reports.length; i++) {
        const raw: string = detail.reports[i].summary ?? '';
        const summary: string = raw.trim();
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
