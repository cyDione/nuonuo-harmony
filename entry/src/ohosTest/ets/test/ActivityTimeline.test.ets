import { describe, expect, it } from '@ohos/hypium';
import { ActivityTimeline, ParsedActivityDetail } from '../../../main/ets/core/api/ActivityTimeline';
import { TicketDetail, TicketItem } from '../../../main/ets/core/api/Models';

export default function activityTimelineTest(): void {
  describe('ActivityTimeline', () => {
    it('consumes server cardSummary directly on L1 cards and running progress line', 0, () => {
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
        cardSummary: '正在执行网络诊断命令'
      };
      expect(ActivityTimeline.resolveRunningProgressLine(runningTicket)).assertEqual('第 3 步 · 正在执行网络诊断命令');
    });

    it('consumes server-structured steps, thoughts, and summaryHeadline when tickets.timeline is available', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_server',
          title: '检查服务器健康状态',
          stage: 'ended',
          stageLabel: '已完成',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 4000,
          ended: { at: 4000, by: 'worker', outcome: 'completed' },
          cardSummary: '健康巡检结果'
        },
        reports: [],
        transcript: [],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 1240, costUsd: 0.002 },
        summaryHeadline: '健康巡检结果',
        fullSummary: '磁盘与本地网关均正常。',
        steps: [
          {
            id: 's1',
            callId: 'c1',
            tool: 'shell',
            iconKind: 'terminal',
            title: '诊断：时间、默认路由',
            brief: '2026年12月04日 网络正常',
            status: 'done',
            commandOrInput: 'echo "=== 时间 ==="; date',
            outputText: '2026年12月04日 网络正常',
            durationMs: 2508,
            startedAt: 1200,
            finishedAt: 3708
          },
          {
            id: 's2',
            callId: 'c2',
            tool: 'report',
            iconKind: 'check',
            title: '整理并提交执行总结',
            brief: '连接正常，都实测过了。',
            status: 'done',
            commandOrInput: '连接正常，都实测过了。',
            outputText: '{"ok": true}',
            durationMs: 12,
            startedAt: 3800,
            finishedAt: 3812
          }
        ],
        thoughts: [
          { id: 'th1', kind: 'reasoning', text: '先检查磁盘和路由状态', at: 1100 }
        ]
      };

      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, true);
      expect(parsed.statusKind).assertEqual('done');
      expect(parsed.headline).assertEqual('健康巡检结果');
      expect(parsed.fullSummary).assertEqual('磁盘与本地网关均正常。');
      expect(parsed.steps.length).assertEqual(2);
      expect(parsed.steps[0].iconName).assertEqual('terminal');
      expect(parsed.steps[0].title).assertEqual('诊断：时间、默认路由');
      expect(parsed.steps[0].durationLabel).assertEqual('2.5 s');
      expect(parsed.steps[1].iconName).assertEqual('circle_check');
      expect(parsed.steps[1].durationLabel).assertEqual('');
      expect(parsed.thoughts.length).assertEqual(1);
      expect(parsed.thoughts[0]).assertEqual('先检查磁盘和路由状态');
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
      expect(parsed.steps[0].commandOrInput).assertEqual('ls -la');
      expect(parsed.steps[0].durationLabel).assertEqual('300 ms');
      expect(parsed.thoughts.length).assertEqual(1);
      expect(parsed.thoughts[0]).assertEqual('先看收件箱');
    });
  });
}
