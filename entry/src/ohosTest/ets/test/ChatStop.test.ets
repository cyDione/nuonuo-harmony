import { describe, expect, it } from '@ohos/hypium';
import { StopConversationResult } from '../../../main/ets/core/api/Models';
import { NuonuoApiError } from '../../../main/ets/core/api/NuonuoClient';
import {
  ChatStopFeature,
  ConversationStopCoordinator,
  ConversationStopDeps,
  ConversationStopOutcome
} from '../../../main/ets/core/store/ChatStopPolicy';

class FakeStopBackend {
  public conversationCalls: Array<string> = [];
  public ticketCalls: Array<string> = [];
  public runningIds: Array<string> = [];
  public conversationResult: StopConversationResult = {
    ok: true,
    stoppedTickets: [],
    cancelledRouter: false
  };
  public conversationError: NuonuoApiError | null = null;
  public deferred: boolean = false;
  public pendingResolve: ((value: StopConversationResult) => void) | null = null;

  public async stopConversation(conversationId: string): Promise<StopConversationResult> {
    this.conversationCalls.push(conversationId);
    if (this.deferred) {
      return await new Promise<StopConversationResult>(
        (resolve: (value: StopConversationResult) => void, _reject: (err: Error) => void) => {
          this.pendingResolve = resolve;
        }
      );
    }
    if (this.conversationError !== null) {
      throw this.conversationError;
    }
    return this.conversationResult;
  }

  public async stopTicket(ticketId: string): Promise<void> {
    this.ticketCalls.push(ticketId);
  }

  public listRunning(_conversationId: string): Array<string> {
    return this.runningIds.slice();
  }
}

function makeCoordinator(backend: FakeStopBackend, advertised: boolean): ConversationStopCoordinator {
  const deps: ConversationStopDeps = {
    hasChatStopFeature: () => ChatStopFeature.isAdvertised(advertised ? ['messages', 'chat.stop'] : ['messages']),
    stopConversation: (conversationId: string) => backend.stopConversation(conversationId),
    stopTicket: (ticketId: string) => backend.stopTicket(ticketId),
    listRunningTicketIds: (conversationId: string) => backend.listRunning(conversationId)
  };
  return new ConversationStopCoordinator(deps);
}

export default function chatStopTest(): void {
  describe('ChatStop', () => {
    it('NNA-STOP-01 negotiates chat.stop via hello.features and calls conversation stop once', 0, async () => {
      expect(ChatStopFeature.isAdvertised(['messages', 'chat.stop'])).assertTrue();
      expect(ChatStopFeature.isAdvertised(['messages'])).assertFalse();
      expect(ChatStopFeature.isAdvertised(null)).assertFalse();
      expect(ChatStopFeature.isAdvertised(undefined)).assertFalse();

      const backend: FakeStopBackend = new FakeStopBackend();
      backend.runningIds = ['tkt_1'];
      backend.conversationResult = {
        ok: true,
        stoppedTickets: ['tkt_1'],
        cancelledRouter: true
      };
      const coordinator: ConversationStopCoordinator = makeCoordinator(backend, true);
      const outcome: ConversationStopOutcome | null = await coordinator.stop('conv_1');

      expect(outcome !== null).assertTrue();
      expect(outcome !== null ? outcome.usedConversationStop : false).assertTrue();
      expect(outcome !== null ? outcome.ok : false).assertTrue();
      expect(outcome !== null ? outcome.cancelledRouter : false).assertTrue();
      expect(outcome !== null ? outcome.stoppedTicketIds.length : -1).assertEqual(1);
      expect(backend.conversationCalls.length).assertEqual(1);
      expect(backend.conversationCalls[0]).assertEqual('conv_1');
      expect(backend.ticketCalls.length).assertEqual(0);
    });

    it('NNA-STOP-02 legacy server without chat.stop falls back to per-ticket stop for running tickets only', 0, async () => {
      const backend: FakeStopBackend = new FakeStopBackend();
      backend.runningIds = ['tkt_1', 'tkt_2'];
      const coordinator: ConversationStopCoordinator = makeCoordinator(backend, false);
      const outcome: ConversationStopOutcome | null = await coordinator.stop('conv_legacy');

      expect(outcome !== null).assertTrue();
      expect(outcome !== null ? outcome.usedConversationStop : true).assertFalse();
      expect(outcome !== null ? outcome.fellBackToTickets : true).assertFalse();
      expect(backend.conversationCalls.length).assertEqual(0);
      expect(backend.ticketCalls.length).assertEqual(2);
      expect(backend.ticketCalls[0]).assertEqual('tkt_1');
      expect(backend.ticketCalls[1]).assertEqual('tkt_2');

      // No running tickets -> no network calls and still reports success
      const emptyBackend: FakeStopBackend = new FakeStopBackend();
      const emptyCoordinator: ConversationStopCoordinator = makeCoordinator(emptyBackend, false);
      const emptyOutcome: ConversationStopOutcome | null = await emptyCoordinator.stop('conv_empty');
      expect(emptyOutcome !== null && emptyOutcome.ok).assertTrue();
      expect(emptyBackend.ticketCalls.length).assertEqual(0);
    });

    it('NNA-STOP-03 falls back on 404/405/501, surfaces real errors, and guards concurrent stops', 0, async () => {
      // Mis-advertised chat.stop -> 404 falls back to per-ticket stop
      const notFoundBackend: FakeStopBackend = new FakeStopBackend();
      notFoundBackend.runningIds = ['tkt_9'];
      notFoundBackend.conversationError = new NuonuoApiError(404, 'missing', 'not found');
      const notFoundCoordinator: ConversationStopCoordinator = makeCoordinator(notFoundBackend, true);
      const notFoundOutcome: ConversationStopOutcome | null = await notFoundCoordinator.stop('conv_404');
      expect(notFoundOutcome !== null).assertTrue();
      expect(notFoundOutcome !== null ? notFoundOutcome.usedConversationStop : true).assertFalse();
      expect(notFoundOutcome !== null ? notFoundOutcome.fellBackToTickets : false).assertTrue();
      expect(notFoundBackend.ticketCalls.length).assertEqual(1);
      expect(notFoundBackend.ticketCalls[0]).assertEqual('tkt_9');

      // Real server failure propagates and releases the in-flight guard
      const failingBackend: FakeStopBackend = new FakeStopBackend();
      failingBackend.runningIds = ['tkt_5'];
      failingBackend.conversationError = new NuonuoApiError(500, 'internal', 'boom');
      const failingCoordinator: ConversationStopCoordinator = makeCoordinator(failingBackend, true);
      let rejected: boolean = false;
      try {
        await failingCoordinator.stop('conv_500');
      } catch (err) {
        rejected = true;
      }
      expect(rejected).assertTrue();
      expect(failingBackend.ticketCalls.length).assertEqual(0);
      expect(failingCoordinator.isStopping()).assertFalse();

      // Concurrent stop is ignored while one stop is in flight
      const slowBackend: FakeStopBackend = new FakeStopBackend();
      slowBackend.deferred = true;
      slowBackend.conversationResult = { ok: false, stoppedTickets: [], cancelledRouter: false };
      const slowCoordinator: ConversationStopCoordinator = makeCoordinator(slowBackend, true);
      const first: Promise<ConversationStopOutcome | null> = slowCoordinator.stop('conv_slow');
      const second: ConversationStopOutcome | null = await slowCoordinator.stop('conv_slow');
      expect(second === null).assertTrue();
      expect(slowBackend.conversationCalls.length).assertEqual(1);
      const resolve: ((value: StopConversationResult) => void) | null = slowBackend.pendingResolve;
      if (resolve !== null) {
        resolve(slowBackend.conversationResult);
      }
      const firstOutcome: ConversationStopOutcome | null = await first;
      expect(firstOutcome !== null && firstOutcome.ok === false).assertTrue();
      expect(slowCoordinator.isStopping()).assertFalse();
    });
  });
}
