import { describe, expect, it } from '@ohos/hypium';
import {
  ApprovalItem,
  ChatMessage,
  V1StateTicketSummary
} from '../../../main/ets/core/api/Models';
import { NuonuoClient } from '../../../main/ets/core/api/NuonuoClient';
import { StateCursor, StateResyncTracker } from '../../../main/ets/core/api/StateCursor';
import { ApprovalStore } from '../../../main/ets/core/store/ApprovalStore';
import { ChatStore } from '../../../main/ets/core/store/ChatStore';
import { CompanionStore } from '../../../main/ets/core/store/CompanionStore';

class FakeChatClient extends NuonuoClient {
  public afterIds: Array<string> = [];
  public lastLimit: number = 0;
  public responses: Array<Array<ChatMessage>> = [];

  public override async fetchMessages(_conversationId: string, afterId: string = '', limit: number = 80): Promise<Array<ChatMessage>> {
    this.afterIds.push(afterId);
    this.lastLimit = limit;
    const next: Array<ChatMessage> | undefined = this.responses.shift();
    return next ?? [];
  }
}

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

function makeMessage(id: string, role: string, content: string): ChatMessage {
  return {
    id: id,
    conversationId: 'main',
    role: role,
    content: content,
    createdAt: 1
  };
}

function makeTicket(id: string, sessionState: string): V1StateTicketSummary {
  return {
    id: id,
    conversationId: 'main',
    title: id,
    stage: 'working',
    sessionState: sessionState,
    updatedAt: 2
  };
}

function makeApproval(id: string): ApprovalItem {
  return {
    id: id,
    ticketId: 'tkt_live',
    tool: 'shell',
    action: 'run',
    risk: 'high',
    reason: 'test',
    createdAt: 3
  };
}

export default function stateResyncTest(): void {
  describe('StateResync', () => {
    it('NNA-STATE-01 parses and merges <bootId>:<seq> cursors without regression', 0, () => {
      const first = StateCursor.parse('b1b2c3d4:10');
      expect(first !== null).assertTrue();
      expect(first !== null ? first.bootId : '').assertEqual('b1b2c3d4');
      expect(first !== null ? first.seq : -1).assertEqual(10);
      expect(StateCursor.parse('') === null).assertTrue();
      expect(StateCursor.isValid('no-colon')).assertFalse();
      expect(StateCursor.isValid('boot:abc')).assertFalse();
      expect(StateCursor.isValid('boot:-1')).assertFalse();
      expect(StateCursor.isValid('boot:1:2')).assertFalse();
      expect(StateCursor.isValid('boot with space:1')).assertFalse();

      expect(StateCursor.merge('boot:10', 'boot:9')).assertEqual('boot:10');
      expect(StateCursor.merge('boot:10', 'boot:11')).assertEqual('boot:11');
      expect(StateCursor.merge('boot:10', 'nextboot:1')).assertEqual('nextboot:1');
      expect(StateCursor.merge('', 'boot:5')).assertEqual('boot:5');
      expect(StateCursor.merge('boot:10', 'invalid')).assertEqual('boot:10');
    });

    it('NNA-STATE-02 initial ready fetches snapshot; clean replay skips it; reset+ready fetches once', 0, () => {
      const tracker: StateResyncTracker = new StateResyncTracker();

      // Initial connect (replayed:false) must reconcile via GET /v1/state
      expect(tracker.shouldReconcileOnReady('b1b2c3d4:10', false)).assertTrue();
      expect(tracker.lastCursor).assertEqual('b1b2c3d4:10');
      expect(tracker.bootId).assertEqual('b1b2c3d4');

      // Live events advance cursor
      tracker.noteEventId('b1b2c3d4:11');
      tracker.noteEventId('b1b2c3d4:14');
      expect(tracker.lastCursor).assertEqual('b1b2c3d4:14');

      // Clean short-drop reconnect with replayed:true must NOT refetch snapshot
      expect(tracker.shouldReconcileOnReady('b1b2c3d4:15', true)).assertFalse();
      expect(tracker.lastCursor).assertEqual('b1b2c3d4:15');

      // Server restart: reset + ready(replayed:false) pair triggers exactly ONE reconcile
      const resetCursor: string = tracker.beginReset('99887766:1');
      expect(resetCursor).assertEqual('99887766:1');
      expect(tracker.getNeedsStateSync()).assertTrue();
      const token: number = tracker.startReconcile(tracker.lastCursor);
      expect(tracker.isReconciling()).assertTrue();
      expect(tracker.shouldReconcileOnReady('99887766:1', false)).assertFalse();
      expect(tracker.finishReconcile(token, '99887766:1')).assertTrue();
      expect(tracker.isReconciling()).assertFalse();
      expect(tracker.lastCursor).assertEqual('99887766:1');

      // Stale snapshot cursor within same boot never regresses the cursor
      const token2: number = tracker.startReconcile(tracker.lastCursor);
      expect(tracker.finishReconcile(token2, '99887766:0')).assertTrue();
      expect(tracker.lastCursor).assertEqual('99887766:1');

      // Superseded in-flight reconcile is discarded
      const staleToken: number = tracker.startReconcile(tracker.lastCursor);
      const freshToken: number = tracker.startReconcile(tracker.lastCursor);
      expect(tracker.finishReconcile(staleToken, '99887766:9')).assertFalse();
      expect(tracker.lastCursor).assertEqual('99887766:1');
      expect(tracker.finishReconcile(freshToken, '99887766:2')).assertTrue();
      expect(tracker.lastCursor).assertEqual('99887766:2');

      // Failed reconcile clears the dedupe window so the next ready retries
      const failed: number = tracker.startReconcile(tracker.lastCursor);
      tracker.cancelReconcile(failed);
      expect(tracker.shouldReconcileOnReady('99887766:2', false)).assertTrue();
    });

    it('NNA-STATE-04 applies snapshot atomically: router idle, zombie worker cleared, running worker text kept', 0, async () => {
      const client: NuonuoClient = new NuonuoClient();
      const companion: CompanionStore = new CompanionStore(client);
      const approvals: ApprovalStore = new ApprovalStore(client);

      companion.handleWorkerPart('tkt_zombie', { kind: 'text', delta: '僵尸输出' });
      companion.handleWorkerPart('tkt_live', { kind: 'text', delta: '实时进度' });
      companion.handleWorkerSessionState('tkt_zombie', 'running');
      companion.handleWorkerSessionState('tkt_live', 'running');
      approvals.applyPendingSnapshot([makeApproval('apv_old')]);
      expect(companion.getWorkerState('tkt_zombie')).assertEqual('running');
      expect(companion.getWorkerLiveText('tkt_zombie')).assertEqual('僵尸输出');
      expect(approvals.pendingCount).assertEqual(1);

      companion.applyStateSnapshot([makeTicket('tkt_live', 'running'), makeTicket('tkt_idle', 'idle')]);
      approvals.applyPendingSnapshot([makeApproval('apv_live')]);

      expect(companion.getWorkerState('tkt_zombie')).assertEqual('');
      expect(companion.getWorkerLiveText('tkt_zombie')).assertEqual('');
      expect(companion.getWorkerState('tkt_live')).assertEqual('running');
      expect(companion.getWorkerLiveText('tkt_live')).assertEqual('实时进度');
      expect(companion.getWorkerState('tkt_idle')).assertEqual('');
      expect(companion.activeTicketCount).assertEqual(2);
      expect(approvals.pendingCount).assertEqual(1);
      expect(approvals.approvals[0].id).assertEqual('apv_live');

      // Empty activeTickets wipes all running state/text
      companion.applyStateSnapshot([]);
      expect(companion.getWorkerState('tkt_live')).assertEqual('');
      expect(companion.getWorkerLiveText('tkt_live')).assertEqual('');
      expect(companion.activeTicketCount).assertEqual(0);
      companion.clear();
      approvals.clear();
      await sleep(1);
    });

    it('NNA-STATE-05 router snapshot clears stale streaming drafts and idle typing state', 0, async () => {
      const client: NuonuoClient = new NuonuoClient();
      const chat: ChatStore = new ChatStore(client);

      chat.handleSseSessionState('router', 'running');
      expect(chat.isAssistantTyping).assertTrue();
      chat.handleSseReplyDelta('main', 'call_1', '流式草稿');
      await sleep(40);
      expect(chat.activeMessages.length).assertEqual(1);
      expect(chat.activeMessages[0].id).assertEqual('stream_call_1');

      chat.applyRouterSnapshotState('idle');
      expect(chat.isAssistantTyping).assertFalse();
      expect(chat.isAssistantStreaming).assertFalse();
      expect(chat.activeMessages.length).assertEqual(0);

      chat.applyRouterSnapshotState('running');
      expect(chat.isAssistantTyping).assertTrue();
      chat.clear();
    });

    it('NNA-STATE-06 reconnect catch-up uses after cursor and deduplicates merged messages', 0, async () => {
      const client: FakeChatClient = new FakeChatClient();
      const chat: ChatStore = new ChatStore(client);

      chat.handleSseMessage('main', 'm1', makeMessage('m1', 'user', '第一条'));
      chat.handleSseMessage('main', 'm2', makeMessage('m2', 'assistant', '第二条'));
      chat.handleSseMessage('main', 'local_pending', makeMessage('local_pending', 'user', '本地乐观'));

      // Server returns an already-known message plus a new one
      client.responses.push([
        makeMessage('m2', 'assistant', '第二条'),
        makeMessage('m3', 'assistant', '断线期间新回复')
      ]);
      await chat.catchUpConversation('main');

      expect(client.afterIds.length).assertEqual(1);
      expect(client.afterIds[0]).assertEqual('m2');
      expect(client.lastLimit).assertEqual(80);
      expect(chat.activeMessages.length).assertEqual(4);
      let m2Count: number = 0;
      let hasM3: boolean = false;
      for (let i: number = 0; i < chat.activeMessages.length; i++) {
        if (chat.activeMessages[i].id === 'm2') {
          m2Count += 1;
        }
        if (chat.activeMessages[i].id === 'm3') {
          hasM3 = true;
        }
      }
      expect(m2Count).assertEqual(1);
      expect(hasM3).assertTrue();

      // Second catch-up advances the after cursor to the newest server message
      client.responses.push([]);
      await chat.catchUpConversation('main');
      expect(client.afterIds.length).assertEqual(2);
      expect(client.afterIds[1]).assertEqual('m3');
      chat.clear();
    });
  });
}
