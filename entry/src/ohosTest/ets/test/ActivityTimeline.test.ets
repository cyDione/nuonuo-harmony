import { describe, expect, it } from '@ohos/hypium';
import { ActivityTimeline, ParsedActivityDetail } from '../../../main/ets/core/api/ActivityTimeline';
import { TicketDetail, TicketItem } from '../../../main/ets/core/api/Models';

export default function activityTimelineTest(): void {
  describe('ActivityTimeline', () => {
    it('strips markdown, shell noise, and trailing ellipsis from L1 card summary', 0, () => {
      const noisy: string = '已运行 echo "=== test ==="; curl -sL https://example.com\n连接正常，都实测过了。\n...\n| a | b |';
      expect(ActivityTimeline.cleanCardSummary(noisy)).assertEqual('连接正常，都实测过了。');

      const pureEllipsis: string = '...\n…\n{"ok": true}';
      expect(ActivityTimeline.cleanCardSummary(pureEllipsis)).assertEqual('');
    });

    it('maps server iconKind directly to Lucide icons', 0, () => {
      const t: TicketItem = {
        id: 'tkt_1',
        title: '检查网络',
        stage: 'working',
        stageLabel: '进行中',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 2000,
        iconKind: 'terminal'
      };
      expect(ActivityTimeline.resolveTicketIcon(t)).assertEqual('terminal');
    });

    it('pairs tool-call and tool-result by callId into chronological steps and separates thinking', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_mail',
          title: 'Provide Claude email verification code',
          stage: 'done',
          stageLabel: '已完成',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 4000,
          ended: { at: 4000, by: 'worker', outcome: 'completed' },
          latestReport: {
            summary: '已检查收件箱并完成验证。',
            at: 4000
          }
        },
        reports: [],
        transcript: [
          { id: '1', kind: 'thinking', text: '先查看收件箱前 10 封邮件', at: 1100 },
          {
            id: '2',
            kind: 'tool-call',
            callId: 'c1',
            tool: 'shell',
            input: { command: 'muse-mail messages list --limit 10' } as Object,
            at: 1200
          },
          {
            id: '3',
            kind: 'tool-result',
            callId: 'c1',
            tool: 'shell',
            output: 'Checked the first 10 messages for verification email.',
            at: 3708
          }
        ],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 1240, costUsd: 0.002 }
      };

      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail);
      expect(parsed.statusKind).assertEqual('done');
      expect(parsed.headline).assertEqual('已检查收件箱并完成验证。');
      expect(parsed.steps.length).assertEqual(1);
      expect(parsed.steps[0].callId).assertEqual('c1');
      expect(parsed.steps[0].durationLabel).assertEqual('2.5 s');
      expect(parsed.steps[0].commandOrInput).assertEqual('muse-mail messages list --limit 10');
      expect(parsed.thoughts.length).assertEqual(1);
    });

    it('humanizes shell banner diagnostics, report step, and omits zero-ms duration', 0, () => {
      const detail: TicketDetail = {
        ticket: {
          id: 'tkt_net',
          title: '检查网络连接状态',
          stage: 'done',
          stageLabel: '已完成',
          conversationId: 'main',
          createdAt: 1000,
          updatedAt: 2000,
          ended: { at: 2000, by: 'worker', outcome: 'completed' }
        },
        reports: [],
        transcript: [
          {
            id: 's1',
            kind: 'tool-call',
            callId: 'c1',
            tool: 'shell',
            input: { command: 'echo "=== 时间 ==="; date; echo "=== 默认路由 ==="; route -n get default' } as Object,
            at: 1500
          },
          {
            id: 'r1',
            kind: 'tool-result',
            callId: 'c1',
            tool: 'shell',
            output: '=== 时间 ===\n2026年12月03日 网络正常',
            at: 1501
          },
          {
            id: 's2',
            kind: 'tool-call',
            callId: 'c2',
            tool: 'report',
            input: { summary: '连接正常，都实测过了。' } as Object,
            at: 1900
          },
          {
            id: 'r2',
            kind: 'tool-result',
            callId: 'c2',
            tool: 'report',
            output: '{\n  "ok": true,\n  "saved": true\n}',
            at: 1900
          }
        ],
        running: false,
        jobs: [],
        browser: false,
        project: null,
        usage: { tokens: 500, costUsd: null }
      };

      const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail);
      expect(parsed.steps.length).assertEqual(2);
      expect(parsed.steps[0].title).assertEqual('诊断：时间、默认路由');
      expect(parsed.steps[0].brief).assertEqual('2026年12月03日 网络正常');
      expect(parsed.steps[0].durationLabel).assertEqual('');
      expect(parsed.steps[1].title).assertEqual('整理并提交执行总结');
      expect(parsed.steps[1].brief).assertEqual('连接正常，都实测过了。');
      expect(parsed.steps[1].durationLabel).assertEqual('');
      expect(parsed.steps[1].iconName).assertEqual('circle_check');
    });
  });
}
