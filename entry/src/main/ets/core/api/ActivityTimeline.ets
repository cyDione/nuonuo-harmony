import { TicketDetail, TicketItem, TranscriptItem } from './Models';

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
 * Pure formatting and transcript timeline parser for Companion Activity L1/L2/L3 views.
 * Strictly zero any/unknown; filters shell/JSON noise and avoids awkward standalone ellipsis.
 */
export class ActivityTimeline {
  public static resolveTicketIcon(ticket: TicketItem): string {
    const kind: string = (ticket.iconKind ?? '').trim().toLowerCase();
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
   * Produces a clean, complete single sentence for L1 activity cards.
   * Strips markdown, shell commands, JSON fragments, and trailing ellipsis.
   * Returns empty string when no meaningful natural-language line exists.
   */
  public static cleanCardSummary(raw: string): string {
    if (!raw || raw.trim().length === 0) {
      return '';
    }
    const lines: Array<string> = raw.replace(/\r\n/g, '\n').split('\n');
    let picked: string = '';
    for (let i: number = 0; i < lines.length; i++) {
      const candidate: string = ActivityTimeline.stripLineNoise(lines[i]);
      if (candidate.length === 0) {
        continue;
      }
      if (ActivityTimeline.looksLikeNoiseLine(candidate)) {
        continue;
      }
      picked = candidate;
      break;
    }
    if (picked.length === 0) {
      return '';
    }
    // Trim to the first complete sentence so cards never break into dangling ellipsis
    const sentence: string = ActivityTimeline.extractCleanSentence(picked, 44);
    return sentence;
  }

  /**
   * Resolves the best clean one-liner for a TicketItem on L1 cards (never emits raw commands or ellipsis).
   */
  public static resolveCardSubtitle(ticket: TicketItem): string {
    if (ticket.ended !== undefined && ticket.ended !== null) {
      const reportText: string = ticket.latestReport !== undefined && ticket.latestReport !== null
        ? ticket.latestReport.summary
        : '';
      const cleanReport: string = ActivityTimeline.cleanCardSummary(reportText);
      if (cleanReport.length > 0) {
        return cleanReport;
      }
      if (ticket.ended.reason && ticket.ended.reason.trim().length > 0) {
        return ActivityTimeline.cleanCardSummary(ticket.ended.reason);
      }
      return '';
    }
    if (ticket.currentStep !== undefined && ticket.currentStep !== null) {
      const stepLabel: string = ActivityTimeline.cleanStepLabel(ticket.currentStep.label || ticket.currentStep.tool);
      if (stepLabel.length > 0) {
        return stepLabel;
      }
    }
    if (ticket.latestReport !== undefined && ticket.latestReport !== null) {
      return ActivityTimeline.cleanCardSummary(ticket.latestReport.summary);
    }
    return '';
  }

  public static resolveRunningProgressLine(ticket: TicketItem): string {
    const count: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 1;
    const stepText: string = ticket.currentStep !== undefined && ticket.currentStep !== null
      ? ActivityTimeline.cleanStepLabel(ticket.currentStep.label || ticket.currentStep.tool)
      : '';
    if (stepText.length > 0) {
      return `第 ${count} 步 · ${stepText}`;
    }
    return `正在处理 · 第 ${count} 步`;
  }

  public static parseTicketDetail(detail: TicketDetail): ParsedActivityDetail {
    const ticket: TicketItem = detail.ticket;
    const statusKind: string = ActivityTimeline.resolveStatusKind(ticket);
    const statusLabel: string = ActivityTimeline.resolveStatusLabel(ticket);

    let fullSummary: string = '';
    if (ticket.latestReport !== undefined && ticket.latestReport !== null &&
      ticket.latestReport.summary.trim().length > 0) {
      fullSummary = ticket.latestReport.summary.trim();
    } else if (detail.reports && detail.reports.length > 0) {
      const lastRep = detail.reports[detail.reports.length - 1];
      if (lastRep.summary && lastRep.summary.trim().length > 0) {
        fullSummary = lastRep.summary.trim();
      }
    }

    const headline: string = ActivityTimeline.cleanCardSummary(fullSummary);
    const steps: Array<TimelineStepItem> = [];
    const thoughts: Array<string> = [];
    const items: Array<TranscriptItem> = detail.transcript ?? [];

    // Collect tool-result items indexed by callId for O(1) pairing
    const resultsByCallId: Map<string, TranscriptItem> = new Map<string, TranscriptItem>();
    for (let i: number = 0; i < items.length; i++) {
      const it: TranscriptItem = items[i];
      if (it.kind === 'tool-result' && it.callId && it.callId.length > 0) {
        resultsByCallId.set(it.callId, it);
      }
    }

    let stepSeq: number = 0;
    for (let i: number = 0; i < items.length; i++) {
      const it: TranscriptItem = items[i];
      if (it.kind === 'tool-call') {
        stepSeq += 1;
        const callId: string = it.callId && it.callId.length > 0 ? it.callId : `step_${stepSeq}`;
        const matchedResult: TranscriptItem | undefined = resultsByCallId.get(callId);
        const toolName: string = it.tool && it.tool.length > 0 ? it.tool : 'tool';
        const inputText: string = ActivityTimeline.formatInputBlock(it.input);
        const rawOut: string = matchedResult !== undefined && matchedResult.output !== undefined
          ? String(matchedResult.output)
          : '';
        const finishedAt: number = matchedResult !== undefined ? matchedResult.at : 0;
        const hasResult: boolean = matchedResult !== undefined;
        const failed: boolean = hasResult && ActivityTimeline.isOutputError(rawOut);
        const stepStatus: string = !hasResult
          ? (detail.running ? 'running' : 'done')
          : (failed ? 'failed' : 'done');

        const title: string = ActivityTimeline.buildHumanStepTitle(toolName, it.input, stepStatus);
        const brief: string = ActivityTimeline.buildStepBrief(toolName, it.input, rawOut, stepStatus);
        const elapsedMs: number = finishedAt > 0 && it.at > 0 ? finishedAt - it.at : 0;
        const durationLabel: string = elapsedMs >= 50
          ? ActivityTimeline.formatDuration(elapsedMs)
          : '';

        steps.push({
          id: it.id || `tc_${stepSeq}`,
          callId: callId,
          tool: toolName,
          iconName: ActivityTimeline.resolveToolIcon(toolName),
          title: title,
          brief: brief,
          status: stepStatus,
          commandOrInput: inputText,
          outputText: rawOut.trim(),
          durationLabel: durationLabel,
          startedAt: it.at,
          finishedAt: finishedAt
        });
      } else if (it.kind === 'thinking' || it.kind === 'text') {
        const body: string = (it.text ?? it.message ?? '').trim();
        if (body.length > 0) {
          thoughts.push(body);
        }
      }
    }

    // Fallback when a completed ticket has reports or currentStep but empty transcript
    if (steps.length === 0 && ticket.currentStep !== undefined && ticket.currentStep !== null) {
      const st: string = ticket.currentStep.status === 'failed'
        ? 'failed'
        : (ticket.currentStep.status === 'running' ? 'running' : 'done');
      steps.push({
        id: 'current_step_fallback',
        callId: 'current',
        tool: ticket.currentStep.tool || 'worker',
        iconName: ActivityTimeline.resolveToolIcon(ticket.currentStep.tool || ''),
        title: ActivityTimeline.cleanStepLabel(ticket.currentStep.label || ticket.currentStep.tool || '执行步骤'),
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

  private static stripLineNoise(line: string): string {
    let s: string = line.trim();
    if (s.length === 0) {
      return '';
    }
    // Strip markdown heading/list/quote markers and inline marks
    s = s.replace(/^#{1,6}\s+/, '');
    s = s.replace(/^[-*•>]\s+/, '');
    s = s.replace(/\*\*([^*]+)\*\*/g, '$1');
    s = s.replace(/__([^_]+)__/g, '$1');
    s = s.replace(/`([^`]+)`/g, '$1');
    // Remove trailing ellipsis / dots
    s = s.replace(/(\.{2,}|…+)\s*$/g, '').trim();
    return s;
  }

  private static looksLikeNoiseLine(line: string): boolean {
    if (line.length === 0) {
      return true;
    }
    if (/^[-=_*|`~.\s…]+$/.test(line)) {
      return true;
    }
    if (/^[}\],;]+$/.test(line)) {
      return true;
    }
    if (/^"[^"]+"\s*:/.test(line)) {
      return true;
    }
    if (/^={2,}\s*.*\s*={2,}$/.test(line) || /^={3,}/.test(line)) {
      return true;
    }
    if (line.startsWith('{') || line.startsWith('[') || line.startsWith('```') || line.startsWith('|')) {
      return true;
    }
    if (line.startsWith('已运行 ') || line.startsWith('echo ') || line.startsWith('curl ') ||
      line.startsWith('$ ') || line.startsWith('/opt/') || line.startsWith('/usr/')) {
      return true;
    }
    return false;
  }

  private static extractCleanSentence(text: string, maxLen: number): string {
    const clean: string = text.replace(/\s+/g, ' ').trim();
    // Try natural sentence delimiters first
    const delims: Array<string> = ['。', '！', '？', '；', '. ', '! ', '? '];
    let firstEnd: number = -1;
    for (let i: number = 0; i < delims.length; i++) {
      const idx: number = clean.indexOf(delims[i]);
      if (idx > 0 && (firstEnd < 0 || idx < firstEnd)) {
        firstEnd = idx + (delims[i].length === 1 ? 1 : 0);
      }
    }
    if (firstEnd > 0 && firstEnd <= maxLen) {
      return clean.substring(0, firstEnd).trim();
    }
    if (clean.length <= maxLen) {
      return clean;
    }
    // Cut at a natural comma/space boundary without emitting ugly ellipsis
    const slice: string = clean.substring(0, maxLen);
    const breakChars: Array<string> = ['，', '、', ',', ' '];
    let bestCut: number = -1;
    for (let i: number = 0; i < breakChars.length; i++) {
      const idx: number = slice.lastIndexOf(breakChars[i]);
      if (idx >= 12 && idx > bestCut) {
        bestCut = idx;
      }
    }
    if (bestCut >= 12) {
      return slice.substring(0, bestCut).trim();
    }
    return slice.trim();
  }

  private static cleanStepLabel(raw: string): string {
    let s: string = raw.replace(/\s+/g, ' ').trim();
    s = s.replace(/(\.{2,}|…+)\s*$/g, '').trim();
    if (s.startsWith('已运行 ')) {
      const cmd: string = s.substring(4).trim();
      if (cmd.indexOf('curl') >= 0 || cmd.indexOf('ping') >= 0) {
        return '执行网络诊断命令';
      }
      if (cmd.length > 26) {
        return '执行终端命令';
      }
      return `运行 ${cmd}`;
    }
    if (s.length > 34) {
      return ActivityTimeline.extractCleanSentence(s, 34);
    }
    return s;
  }

  private static extractInputString(input: Object | undefined, field: string): string {
    if (input === undefined || input === null) {
      return '';
    }
    try {
      const map: Record<string, Object> = input as Record<string, Object>;
      const val: Object | undefined = map[field];
      if (typeof val === 'string') {
        return val.trim();
      }
      if (typeof val === 'number' || typeof val === 'boolean') {
        return String(val);
      }
    } catch (err) {
      return '';
    }
    return '';
  }

  private static formatInputBlock(input: Object | undefined): string {
    if (input === undefined || input === null) {
      return '';
    }
    const cmd: string = ActivityTimeline.extractInputString(input, 'command');
    if (cmd.length > 0) {
      return cmd;
    }
    const filePath: string = ActivityTimeline.extractInputString(input, 'path');
    if (filePath.length > 0) {
      return filePath;
    }
    const url: string = ActivityTimeline.extractInputString(input, 'url');
    if (url.length > 0) {
      return url;
    }
    const query: string = ActivityTimeline.extractInputString(input, 'query');
    if (query.length > 0) {
      return query;
    }
    const summary: string = ActivityTimeline.extractInputString(input, 'summary');
    if (summary.length > 0) {
      return summary;
    }
    try {
      const text: string = JSON.stringify(input, null, 2);
      if (text === '{}' || text === 'null') {
        return '';
      }
      return text;
    } catch (err) {
      return '';
    }
  }

  private static extractShellBannerLabels(cmd: string): Array<string> {
    const labels: Array<string> = [];
    const seen: Set<string> = new Set<string>();
    const re: RegExp = /echo\s+["']={2,}\s*([^="'\n]+?)\s*={2,}["']/g;
    let match: RegExpExecArray | null = re.exec(cmd);
    while (match !== null && labels.length < 3) {
      const label: string = (match[1] ?? '').trim();
      if (label.length > 0 && !seen.has(label)) {
        seen.add(label);
        labels.push(label);
      }
      match = re.exec(cmd);
    }
    return labels;
  }

  private static pickFirstRealCommandLine(cmd: string): string {
    const lines: Array<string> = cmd.replace(/\r\n/g, '\n').split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const s: string = lines[i].trim();
      if (s.length === 0 || s.startsWith('#') || s === 'set -e' || s === 'set -euo pipefail') {
        continue;
      }
      return s;
    }
    return cmd.trim();
  }

  private static buildHumanStepTitle(toolName: string, input: Object | undefined, status: string): string {
    const t: string = toolName.trim().toLowerCase();
    const cmd: string = ActivityTimeline.extractInputString(input, 'command');
    const pathStr: string = ActivityTimeline.extractInputString(input, 'path');
    const urlStr: string = ActivityTimeline.extractInputString(input, 'url');
    const queryStr: string = ActivityTimeline.extractInputString(input, 'query');

    if (t === 'report' || t === 'finish' || t === 'complete') {
      return '整理并提交执行总结';
    }
    if (t === 'shell' || t === 'exec' || t === 'bash' || t.startsWith('job_')) {
      if (cmd.length > 0) {
        const banners: Array<string> = ActivityTimeline.extractShellBannerLabels(cmd);
        if (banners.length === 1) {
          const prefix: string = status === 'running' ? '正在检查：' : (status === 'failed' ? '检查异常：' : '检查：');
          return `${prefix}${banners[0]}`;
        }
        if (banners.length >= 2) {
          const suffix: string = banners.length > 2 ? '等' : '';
          const prefix: string = status === 'running' ? '正在诊断：' : (status === 'failed' ? '诊断异常：' : '诊断：');
          return `${prefix}${banners[0]}、${banners[1]}${suffix}`;
        }
        const firstLine: string = ActivityTimeline.pickFirstRealCommandLine(cmd);
        const prefix: string = status === 'running' ? '正在执行：' : (status === 'failed' ? '执行失败：' : '执行命令：');
        return `${prefix}${ActivityTimeline.extractCleanSentence(firstLine, 32)}`;
      }
      return status === 'running' ? '正在执行终端命令' : '执行终端命令';
    }
    if (t.indexOf('read') >= 0 && pathStr.length > 0) {
      return `读取 ${ActivityTimeline.basename(pathStr)}`;
    }
    if ((t.indexOf('write') >= 0 || t.indexOf('edit') >= 0) && pathStr.length > 0) {
      return `更新 ${ActivityTimeline.basename(pathStr)}`;
    }
    if (t.indexOf('search') >= 0 && queryStr.length > 0) {
      return `检索：${ActivityTimeline.extractCleanSentence(queryStr, 28)}`;
    }
    if ((t.indexOf('fetch') >= 0 || t.indexOf('browser') >= 0) && urlStr.length > 0) {
      return `访问 ${ActivityTimeline.shortHost(urlStr)}`;
    }
    if (t === 'remember') {
      return '整理并记录记忆';
    }
    if (t === 'update_my_settings') {
      return '调整助理与偏好设置';
    }
    if (t === 'schedule_routine' || t === 'update_routine') {
      return '配置例行任务';
    }
    return toolName;
  }

  private static buildStepBrief(toolName: string, input: Object | undefined, rawOutput: string, status: string): string {
    if (status === 'running') {
      return '正在等待执行结果';
    }
    const t: string = toolName.trim().toLowerCase();
    if (t === 'report' || t === 'finish' || t === 'complete') {
      const summary: string = ActivityTimeline.extractInputString(input, 'summary');
      const cleanSummary: string = ActivityTimeline.cleanCardSummary(summary);
      if (cleanSummary.length > 0) {
        return cleanSummary;
      }
      return '已完成阶段总结汇报';
    }
    const cleanOut: string = ActivityTimeline.cleanCardSummary(rawOutput);
    if (cleanOut.length > 0) {
      return cleanOut;
    }
    if (status === 'failed') {
      return '执行返回异常，点击查看完整输出';
    }
    const pathStr: string = ActivityTimeline.extractInputString(input, 'path');
    if (pathStr.length > 0) {
      return pathStr;
    }
    const urlStr: string = ActivityTimeline.extractInputString(input, 'url');
    if (urlStr.length > 0) {
      return urlStr;
    }
    if (rawOutput.trim().length > 0) {
      return `已完成 ${toolName}，点击查看完整返回`;
    }
    return '已完成';
  }

  private static isOutputError(rawOutput: string): boolean {
    const s: string = rawOutput.trim();
    if (s.length === 0) {
      return false;
    }
    if (s.indexOf('"ok":false') >= 0 || s.indexOf('"ok": false') >= 0) {
      return true;
    }
    if (/退出码\s+(?!0\b)-?\d+/.test(s) || /exit\s*code\s*[:=]?\s*(?!0\b)-?\d+/i.test(s)) {
      return true;
    }
    if (/^(Error:|Failed\b)/i.test(s)) {
      return true;
    }
    return false;
  }

  private static formatDuration(ms: number): string {
    if (ms < 1000) {
      return `${Math.max(1, Math.round(ms))} ms`;
    }
    const sec: number = Math.round(ms / 100) / 10;
    return `${sec} s`;
  }

  private static basename(p: string): string {
    const clean: string = p.replace(/\/+$/, '');
    const idx: number = clean.lastIndexOf('/');
    return idx >= 0 && idx < clean.length - 1 ? clean.substring(idx + 1) : clean;
  }

  private static shortHost(rawUrl: string): string {
    const stripped: string = rawUrl.replace(/^https?:\/\//i, '');
    const slash: number = stripped.indexOf('/');
    return slash > 0 ? stripped.substring(0, slash) : stripped;
  }
}
