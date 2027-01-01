import { describe, expect, it } from '@ohos/hypium';
import { ActivityTimeline, ParsedActivityDetail } from '../../../main/ets/core/api/ActivityTimeline';
import { TicketDetail, TicketItem } from '../../../main/ets/core/api/Models';

interface TranscriptCommandInput {
  command: string;
}

export default function activityTimelineTest(): void {
  describe('ActivityTimeline', () => {
    it('maps common tools to simple generic Chinese labels without over-specific heuristics', 0, () => {
      expect(ActivityTimeline.resolveToolDisplayTitle('shell')).assertEqual('执行命令');
      expect(ActivityTimeline.resolveToolDisplayTitle('local_shell')).assertEqual('执行命令');
      expect(ActivityTimeline.resolveToolDisplayTitle('web_search')).assertEqual('搜索');
      expect(ActivityTimeline.resolveToolDisplayTitle('web_fetch')).assertEqual('访问网页');
      expect(ActivityTimeline.resolveToolDisplayTitle('read_file')).assertEqual('读取文件');
      expect(ActivityTimeline.resolveToolDisplayTitle('edit_file')).assertEqual('编辑文件');
      expect(ActivityTimeline.resolveToolDisplayTitle('report')).assertEqual('汇报结果');
      expect(ActivityTimeline.resolveToolDisplayTitle('github_list_prs')).assertEqual('调用 github_list_prs');

      expect(ActivityTimeline.resolveToolIcon('shell')).assertEqual('terminal');
      expect(ActivityTimeline.resolveToolIcon('web_search')).assertEqual('search');
      expect(ActivityTimeline.resolveToolIcon('web_fetch')).assertEqual('globe');
      expect(ActivityTimeline.resolveToolIcon('read_file')).assertEqual('file_text');
      expect(ActivityTimeline.resolveToolIcon('report')).assertEqual('sparkles');
    });

    it('consumes server cardSummary directly on L1 cards and generic tool title on running progress line', 0, () => {
      const doneTicket: TicketItem = {
        id: 'tkt_1',
        title: '检查网络连接状态',
        stage: 'ended',
        stageLabel: '已完成',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 2000,
        ended: { at: 2000, by: 'worker', outcome: 'completed' },
        iconKind: 'terminal',
        cardSummary: '连接正常，都实测过了。'
      };
      expect(ActivityTimeline.resolveTicketIcon(doneTicket)).assertEqual('terminal');
      expect(ActivityTimeline.resolveCardSubtitle(doneTicket, true)).assertEqual('连接正常，都实测过了。');

      const runningTicket: TicketItem = {
        id: 'tkt_2',
        title: '排查接口',
        stage: 'working',
        stageLabel: '进行中',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 2000,
        stepCount: 3,
        currentStep: {
          tool: 'shell',
          label: '正在运行 curl',
          status: 'running',
          command: 'curl -sI https://example.com'
        }
      };
      expect(ActivityTimeline.resolveRunningProgressLine(runningTicket)).assertEqual('第 3 步 · 执行命令');
    });

    it('preserves chronological per-tool steps including parallel concurrent running calls', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_parallel',
          title: '并行检查任务',
          stage: 'working',
          stageLabel: '进行中',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 5000,
          ended: null
        },
        reports: [],
        transcript: [],
        running: true,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 500, costUsd: null },
        steps: [
          {
            id: '10.0',
            callId: 'c1',
            tool: 'shell',
            iconKind: 'terminal',
            title: '检查系统状态',
            brief: 'ok',
            status: 'done',
            commandOrInput: 'uname -a',
            outputText: 'Darwin',
            durationMs: 120,
            startedAt: 1000,
            finishedAt: 1120
          },
          {
            id: '12.0',
            callId: 'c2',
            tool: 'shell',
            iconKind: 'terminal',
            title: '请求外部接口',
            brief: '等待',
            status: 'running',
            commandOrInput: 'curl -sI https://example.com',
            outputText: '',
            durationMs: 0,
            startedAt: 1500,
            finishedAt: 0
          },
          {
            id: '12.1',
            callId: 'c3',
            tool: 'web_fetch',
            iconKind: 'web',
            title: '访问 httpbin.org',
            brief: '等待',
            status: 'running',
            commandOrInput: 'https://httpbin.org/get',
            outputText: '',
            durationMs: 0,
            startedAt: 1500,
            finishedAt: 0
          },
          {
            id: '13.0',
            callId: 'c_report',
            tool: 'report',
            iconKind: 'check',
            title: '同步阶段进展',
            brief: '已完成第一步',
            status: 'done',
            commandOrInput: '已完成第一步',
            outputText: '{"ok":true}',
            durationMs: 5,
            startedAt: 1600,
            finishedAt: 1605
          }
        ]
      };

      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, true);
      // Internal `report` progress notification is omitted from execution steps
      expect(parsed.steps.length).assertEqual(3);
      // Chronological order: earliest at index 0, parallel running calls follow in order
      expect(parsed.steps[0].title).assertEqual('执行命令');
      expect(parsed.steps[0].targetLine).assertEqual('uname -a');
      expect(parsed.steps[0].status).assertEqual('done');
      expect(parsed.steps[0].durationLabel).assertEqual('120 ms');

      expect(parsed.steps[1].title).assertEqual('执行命令');
      expect(parsed.steps[1].targetLine).assertEqual('curl -sI https://example.com');
      expect(parsed.steps[1].status).assertEqual('running');

      expect(parsed.steps[2].title).assertEqual('访问网页');
      expect(parsed.steps[2].iconName).assertEqual('globe');
      expect(parsed.steps[2].targetLine).assertEqual('https://httpbin.org/get');
      expect(parsed.steps[2].status).assertEqual('running');
    });

    it('keeps detached background shell jobs in running status until they leave detail.jobs', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_bg_jobs',
          title: '并行后台命令',
          stage: 'working',
          stageLabel: '进行中',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 2000,
          ended: null
        },
        reports: [],
        transcript: [],
        running: true,
        jobs: [
          { jobId: 'job_alpha123', command: 'sleep 5 && df -h', startedAt: 1200 }
        ],
        browser: false,
        project: null,
        usage: { tokens: 200, costUsd: null },
        steps: [
          {
            id: '10.0',
            callId: 'c1',
            tool: 'shell',
            iconKind: 'terminal',
            title: '执行命令',
            brief: '',
            status: 'done',
            commandOrInput: 'sleep 3 && uname -a',
            outputText: '[job_done999 仍在运行，已转入后台 (0s)。]',
            durationMs: 20,
            startedAt: 1000,
            finishedAt: 1020
          },
          {
            id: '10.1',
            callId: 'c2',
            tool: 'shell',
            iconKind: 'terminal',
            title: '执行命令',
            brief: '',
            status: 'done',
            commandOrInput: 'sleep 5 && df -h',
            outputText: '[job_alpha123 仍在运行，已转入后台 (0s)。]',
            durationMs: 20,
            startedAt: 1000,
            finishedAt: 1020
          }
        ]
      };
      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, true);
      expect(parsed.steps[0].status).assertEqual('done');
      expect(parsed.steps[1].status).assertEqual('running');
      expect(parsed.steps[1].durationLabel).assertEqual('');
    });

    it('gracefully degrades to lightweight transcript pairing on legacy daemons without steps', 0, () => {
      const legacyShellInput: TranscriptCommandInput = { command: 'ls -la' };
      const legacyDetail: TicketDetail = {
        ticket: {
          id: 'tkt_legacy',
          title: 'Legacy server task',
          stage: 'ended',
          stageLabel: '已完成',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 4000,
          ended: { at: 4000, by: 'worker', outcome: 'completed' },
          latestReport: {
            status: 'ready',
            summary: '旧版服务端已完成检查。',
            at: 4000
          }
        },
        reports: [],
        transcript: [
          { id: '1', kind: 'reasoning', text: '先看收件箱', at: 1100 },
          {
            id: '2',
            kind: 'tool-call',
            callId: 'c1',
            tool: 'shell',
            input: legacyShellInput,
            at: 1200
          },
          {
            id: '3',
            kind: 'tool-result',
            callId: 'c1',
            tool: 'shell',
            output: 'total 16',
            at: 1500
          }
        ],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 120, costUsd: null }
      };

      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(legacyDetail, false);
      expect(parsed.headline).assertEqual('旧版服务端已完成检查。');
      expect(parsed.steps.length).assertEqual(1);
      expect(parsed.steps[0].callId).assertEqual('c1');
      expect(parsed.steps[0].title).assertEqual('执行命令');
      expect(parsed.steps[0].targetLine).assertEqual('ls -la');
      expect(parsed.steps[0].durationLabel).assertEqual('300 ms');
      expect(parsed.thoughts.length).assertEqual(1);
      expect(parsed.thoughts[0]).assertEqual('先看收件箱');
    });

    it('NNA-TIMELINE-01 consumes server cardSummary and summaryHeadline/fullSummary directly', 0, () => {
      const ticket: TicketItem = {
        id: 'tkt_summary',
        title: '检查服务健康',
        stage: 'ended',
        stageLabel: '已完成',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 3000,
        ended: { at: 3000, by: 'worker', outcome: 'completed' },
        cardSummary: '健康巡检结果'
      };
      expect(ActivityTimeline.resolveCardSubtitle(ticket, true)).assertEqual('健康巡检结果');

      const detail: TicketDetail = {
        ticket: ticket,
        reports: [],
        transcript: [],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 100, costUsd: null },
        summaryHeadline: '健康巡检结果',
        fullSummary: '磁盘与本地网关均正常。\n\n无异常项。',
        steps: [],
        thoughts: []
      };
      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, true);
      expect(parsed.headline).assertEqual('健康巡检结果');
      expect(parsed.fullSummary).assertEqual('磁盘与本地网关均正常。\n\n无异常项。');
      expect(parsed.statusKind).assertEqual('done');
    });

    it('NNA-TIMELINE-02 consumes ordered steps and thoughts and stays forward-compatible with unknown kinds', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_steps',
          title: '检索与汇总',
          stage: 'working',
          stageLabel: '进行中',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 2000,
          ended: null
        },
        reports: [],
        transcript: [],
        running: true,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 10, costUsd: null },
        summaryHeadline: '正在汇总结果',
        fullSummary: '正在汇总结果',
        steps: [
          {
            id: '1.0',
            callId: 'c1',
            tool: 'web_search',
            iconKind: 'web',
            title: '搜索资料',
            brief: '已找到 3 条',
            status: 'done',
            commandOrInput: 'nuonuo protocol',
            outputText: '...',
            durationMs: 80,
            startedAt: 1000,
            finishedAt: 1080
          },
          {
            id: '2.0',
            callId: 'c2',
            tool: 'future_tool',
            iconKind: 'future',
            title: '未来工具',
            brief: '',
            status: 'future_status',
            commandOrInput: 'x',
            outputText: '',
            durationMs: 0,
            startedAt: 1100,
            finishedAt: 0
          }
        ],
        thoughts: [
          { id: 'th1', kind: 'reasoning', text: '先查公开协议', at: 900 },
          { id: 'th2', kind: 'future_kind', text: '未知类型的思考也保留', at: 950 },
          { id: 'th3', kind: 'text', text: '   ', at: 960 }
        ]
      };
      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, true);
      expect(parsed.steps.length).assertEqual(2);
      expect(parsed.steps[0].title).assertEqual('搜索');
      expect(parsed.steps[1].status).assertEqual('future_status');
      expect(parsed.steps[1].title).assertEqual('调用 future_tool');
      expect(parsed.thoughts.length).assertEqual(2);
      expect(parsed.thoughts[0]).assertEqual('先查公开协议');
      expect(parsed.thoughts[1]).assertEqual('未知类型的思考也保留');
    });

    it('NNA-TIMELINE-03 degrades gracefully when timeline feature or fields are absent', 0, () => {
      const noSummaryTicket: TicketItem = {
        id: 'tkt_no_summary',
        title: '旧服务端任务',
        stage: 'ended',
        stageLabel: '已完成',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 2000,
        ended: { at: 2000, by: 'worker', outcome: 'completed' },
        latestReport: { status: 'ready', summary: '旧版报告摘要。', at: 2000 },
        cardSummary: '   '
      };
      expect(ActivityTimeline.resolveCardSubtitle(noSummaryTicket, false)).assertEqual('旧版报告摘要。');

      const echoInput: TranscriptCommandInput = { command: 'echo hi' };
      const legacy: TicketDetail = {
        ticket: noSummaryTicket,
        reports: [],
        transcript: [
          { id: '1', kind: 'tool-call', callId: 'c1', tool: 'shell', input: echoInput, at: 1100 },
          { id: '2', kind: 'tool-result', callId: 'c1', tool: 'shell', output: 'hi', at: 1150 }
        ],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 1, costUsd: null }
      };
      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(legacy, false);
      expect(parsed.headline).assertEqual('旧版报告摘要。');
      expect(parsed.steps.length).assertEqual(1);
      expect(parsed.steps[0].title).assertEqual('执行命令');
      expect(parsed.thoughts.length).assertEqual(0);

      expect(ActivityTimeline.resolveStatusLabel({
        id: 'tkt_attention',
        title: '待确认',
        stage: 'waiting',
        stageLabel: '待确认',
        conversationId: 'main',
        createdAt: 1,
        updatedAt: 1,
        attention: { question: '要继续吗？', at: 1 }
      })).assertEqual('待确认');
    });
  });
}
