import { describe, expect, it } from '@ohos/hypium';
import { ActivityTimeline, ParsedActivityDetail } from '../../../main/ets/core/api/ActivityTimeline';
import { TicketDetail, TicketItem } from '../../../main/ets/core/api/Models';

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
            input: { command: 'ls -la' } as Object,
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
  });
}
