import { describe, expect, it } from '@ohos/hypium';
import {
  ChatMessage,
  CredentialRequestSubmitResponse,
  CredentialRequestView,
  CredentialSubmitPayload,
  CredentialTarget,
  StateSnapshot,
  TicketItem
} from '../../../main/ets/core/api/Models';
import { NuonuoApiError, NuonuoClient } from '../../../main/ets/core/api/NuonuoClient';
import { ChatStore } from '../../../main/ets/core/store/ChatStore';
import { CredentialStore } from '../../../main/ets/core/store/CredentialStore';

interface CredentialRequestOverrides {
  id?: string;
  conversationId?: string;
  ticketId?: string | null;
  sessionId?: string | null;
  title?: string;
  reason?: string;
  target?: CredentialTarget;
  accountPreset?: string | null;
  status?: string;
  grantScope?: string | null;
  credentialId?: string | null;
  resolvedSummary?: string | null;
  decidedBy?: string | null;
  createdAt?: number;
  resolvedAt?: number | null;
  canSubmit?: boolean;
}

function makeRequest(overrides?: CredentialRequestOverrides): CredentialRequestView {
  const base: CredentialRequestView = {
    id: 'crq_1',
    conversationId: 'cnv_main',
    ticketId: 'tkt_1',
    sessionId: 'sess_1',
    title: '填写 Stripe API Key',
    reason: '查询账单需要访问 Stripe',
    target: {
      type: 'vault',
      kind: 'api_key',
      name: 'Stripe',
      service: 'stripe',
      hosts: ['api.stripe.com'],
      authConfig: { scheme: 'bearer', headerName: 'Authorization' }
    },
    accountPreset: 'billing@acme.internal',
    status: 'pending',
    grantScope: null,
    credentialId: null,
    resolvedSummary: null,
    decidedBy: null,
    createdAt: 1700000000000,
    resolvedAt: null,
    canSubmit: true
  };
  if (overrides === undefined) {
    return base;
  }
  const merged: CredentialRequestView = {
    id: overrides.id !== undefined ? overrides.id : base.id,
    conversationId: overrides.conversationId !== undefined ? overrides.conversationId : base.conversationId,
    ticketId: overrides.ticketId !== undefined ? overrides.ticketId : base.ticketId,
    sessionId: overrides.sessionId !== undefined ? overrides.sessionId : base.sessionId,
    title: overrides.title !== undefined ? overrides.title : base.title,
    reason: overrides.reason !== undefined ? overrides.reason : base.reason,
    target: overrides.target !== undefined ? overrides.target : base.target,
    accountPreset: overrides.accountPreset !== undefined ? overrides.accountPreset : base.accountPreset,
    status: overrides.status !== undefined ? overrides.status : base.status,
    grantScope: overrides.grantScope !== undefined ? overrides.grantScope : base.grantScope,
    credentialId: overrides.credentialId !== undefined ? overrides.credentialId : base.credentialId,
    resolvedSummary: overrides.resolvedSummary !== undefined ? overrides.resolvedSummary : base.resolvedSummary,
    decidedBy: overrides.decidedBy !== undefined ? overrides.decidedBy : base.decidedBy,
    createdAt: overrides.createdAt !== undefined ? overrides.createdAt : base.createdAt,
    resolvedAt: overrides.resolvedAt !== undefined ? overrides.resolvedAt : base.resolvedAt,
    canSubmit: overrides.canSubmit !== undefined ? overrides.canSubmit : base.canSubmit
  };
  return merged;
}

class FakeCredentialClient extends NuonuoClient {
  public stateFetchCount: number = 0;
  public stateSnapshot: StateSnapshot = {};
  public stateFail: boolean = false;
  public submitCalls: number = 0;
  public submitPayloads: Array<CredentialSubmitPayload> = [];
  public submitResponse: CredentialRequestSubmitResponse | null = null;
  public failSubmitMessage: string = '';
  public failSubmitStatus: number = 500;
  public cancelCalls: number = 0;
  public cancelResponse: CredentialRequestView | null = null;
  public failCancelMessage: string = '';
  public messagesToReturn: Array<ChatMessage> = [];

  public override async fetchStateSnapshot(): Promise<StateSnapshot> {
    this.stateFetchCount += 1;
    if (this.stateFail) {
      throw new NuonuoApiError(503, 'unavailable', 'state unavailable');
    }
    return this.stateSnapshot;
  }

  public override async submitCredentialRequest(
    _requestId: string,
    input: CredentialSubmitPayload
  ): Promise<CredentialRequestSubmitResponse> {
    this.submitCalls += 1;
    const recorded: CredentialSubmitPayload = { secret: input.secret, grant: input.grant };
    if (input.account !== undefined) {
      recorded.account = input.account;
    }
    this.submitPayloads.push(recorded);
    if (this.failSubmitMessage.length > 0) {
      throw new NuonuoApiError(this.failSubmitStatus, 'failed', this.failSubmitMessage);
    }
    if (this.submitResponse === null) {
      throw new NuonuoApiError(500, 'no_response', 'missing fake response');
    }
    return this.submitResponse;
  }

  public override async cancelCredentialRequest(_requestId: string, _reason?: string): Promise<CredentialRequestView> {
    this.cancelCalls += 1;
    if (this.failCancelMessage.length > 0) {
      throw new NuonuoApiError(500, 'cancel_failed', this.failCancelMessage);
    }
    if (this.cancelResponse === null) {
      throw new NuonuoApiError(500, 'no_response', 'missing fake response');
    }
    return this.cancelResponse;
  }

  public override async fetchMessages(
    _conversationId: string,
    _afterId: string = '',
    _limit: number = 80
  ): Promise<Array<ChatMessage>> {
    return this.messagesToReturn;
  }
}

export default function credentialStoreTest(): void {
  describe('CredentialStore', () => {
    it('degrades gracefully when credentials.v1 is absent and skips state fetches', 0, async () => {
      const client: FakeCredentialClient = new FakeCredentialClient();
      const store: CredentialStore = new CredentialStore(client);
      const pending: CredentialRequestView = makeRequest();

      await store.refreshPending();
      expect(client.stateFetchCount).assertEqual(0);

      const ticket: TicketItem = {
        id: 'tkt_1',
        title: '任务',
        stage: 'working',
        stageLabel: '进行中',
        conversationId: 'cnv_main',
        createdAt: 1000,
        updatedAt: 2000,
        credentialRequests: [pending]
      };
      store.ingestTicketRequests(ticket);
      store.handleMessageRequest(pending);
      expect(store.requests.length).assertEqual(0);

      let submitError: string = '';
      try {
        await store.submitRequest(pending, 'sk_secret', 'once');
      } catch (err) {
        submitError = err instanceof Error ? err.message : '';
      }
      expect(submitError).assertEqual('当前服务端不支持安全凭据卡片');
      expect(client.submitCalls).assertEqual(0);

      // Feature advertised -> state snapshot fetch runs; missing pendingCredentialRequests field is tolerated.
      store.setFeatureEnabled(true);
      client.stateSnapshot = {};
      await store.refreshPending();
      expect(client.stateFetchCount).assertEqual(1);
      expect(store.requests.length).assertEqual(0);

      client.stateSnapshot = {
        pendingCredentialRequests: [
          pending,
          makeRequest({ id: 'crq_done', status: 'submitted' }),
          JSON.parse('{"id":"crq_legacy"}') as CredentialRequestView
        ]
      };
      await store.refreshPending();
      expect(store.requests.length).assertEqual(1);
      expect(store.requests[0].id).assertEqual('crq_1');

      // State refresh failure propagates without sticking loading state.
      client.stateFail = true;
      let stateFailed: boolean = false;
      try {
        await store.refreshPending();
      } catch (err) {
        stateFailed = err instanceof NuonuoApiError && err.status === 503;
      }
      expect(stateFailed).assertTrue();
      expect(store.loading).assertFalse();
    });

    it('merges message updates with admin-aware state metadata and ingests ticket requests', 0, async () => {
      const client: FakeCredentialClient = new FakeCredentialClient();
      const store: CredentialStore = new CredentialStore(client);
      store.setFeatureEnabled(true);
      client.stateSnapshot = { pendingCredentialRequests: [makeRequest({ canSubmit: true })] };
      await store.refreshPending();

      const changedLog: Array<CredentialRequestView> = [];
      store.setOnRequestChanged((request: CredentialRequestView) => {
        changedLog.push(request);
      });

      // SSE message frames are enriched for non-admin callers; admin-aware canSubmit/accountPreset must survive.
      store.handleMessageRequest(makeRequest({ canSubmit: false, accountPreset: null }));
      const live: CredentialRequestView | null = store.findRequest('crq_1');
      expect(live !== null).assertTrue();
      expect(live?.canSubmit).assertTrue();
      expect(live?.accountPreset).assertEqual('billing@acme.internal');
      expect(changedLog.length).assertEqual(1);
      expect(changedLog[0].canSubmit).assertTrue();

      const ticket: TicketItem = {
        id: 'tkt_ticket',
        title: '任务',
        stage: 'waiting',
        stageLabel: '等待中',
        conversationId: 'cnv_ticket',
        createdAt: 1000,
        updatedAt: 2000,
        credentialRequests: [
          makeRequest({ id: 'crq_ticket_pending', conversationId: 'cnv_ticket', ticketId: 'tkt_ticket' }),
          makeRequest({ id: 'crq_ticket_done', conversationId: 'cnv_ticket', ticketId: 'tkt_ticket', status: 'submitted' })
        ]
      };
      store.ingestTicketRequests(ticket);
      expect(store.findRequest('crq_ticket_pending') !== null).assertTrue();
      expect(store.findRequest('crq_ticket_done')).assertNull();
      expect(store.getPendingForTicket('tkt_ticket').length).assertEqual(1);
      expect(store.getPendingForConversation('cnv_ticket', 'cnv_main').length).assertEqual(1);
      expect(store.getPendingForConversation('main', 'cnv_main').length).assertEqual(1);

      // A resolved request is removed from pending state and propagated to message bubbles.
      store.handleMessageRequest(makeRequest({ status: 'submitted', resolvedSummary: '已安全保存' }));
      expect(store.findRequest('crq_1')).assertNull();
      const lastChanged: CredentialRequestView = changedLog[changedLog.length - 1];
      expect(lastChanged.status).assertEqual('submitted');
      expect(lastChanged.resolvedSummary).assertEqual('已安全保存');
    });

    it('submits with explicit grant scope and never retains or echoes the secret on failure', 0, async () => {
      const client: FakeCredentialClient = new FakeCredentialClient();
      const store: CredentialStore = new CredentialStore(client);
      store.setFeatureEnabled(true);
      const pending: CredentialRequestView = makeRequest();
      client.stateSnapshot = { pendingCredentialRequests: [pending] };
      await store.refreshPending();

      const secret: string = 'sk_live_SUPER_SECRET_98765';
      client.submitResponse = {
        request: makeRequest({ status: 'submitted', resolvedSummary: '已安全保存', grantScope: 'always', canSubmit: false })
      };
      let changedCount: number = 0;
      store.setOnRequestChanged((_request: CredentialRequestView) => {
        changedCount += 1;
      });

      const updated: CredentialRequestView = await store.submitRequest(pending, secret, 'always', '  billing@acme.internal  ');
      expect(updated.status).assertEqual('submitted');
      expect(updated.grantScope).assertEqual('always');
      expect(client.submitCalls).assertEqual(1);
      expect(client.submitPayloads[0].secret).assertEqual(secret);
      expect(client.submitPayloads[0].grant).assertEqual('always');
      expect(client.submitPayloads[0].account).assertEqual('billing@acme.internal');
      expect(store.findRequest('crq_1')).assertNull();
      expect(store.submittingId).assertEqual('');
      expect(changedCount).assertEqual(1);
      const persistedState: string = JSON.stringify(store.requests) + store.submittingId + store.cancellingId;
      expect(persistedState.indexOf(secret) < 0).assertTrue();

      // Server failure echoing the secret is scrubbed before surfacing and leaves the request pending.
      store.handleMessageRequest(pending);
      client.submitPayloads = [];
      client.failSubmitMessage = `server rejected ${secret} for crq_1`;
      let failureMessage: string = '';
      let failureStatus: number = 0;
      try {
        await store.submitRequest(pending, secret, 'once', '');
      } catch (err) {
        failureMessage = err instanceof Error ? err.message : '';
        failureStatus = err instanceof NuonuoApiError ? err.status : 0;
      }
      expect(failureStatus).assertEqual(500);
      expect(failureMessage.indexOf(secret) < 0).assertTrue();
      expect(failureMessage.indexOf('••••••') >= 0).assertTrue();
      expect(store.submittingId).assertEqual('');
      expect(store.findRequest('crq_1') !== null).assertTrue();
      expect((JSON.stringify(store.requests) + failureMessage).indexOf(secret) < 0).assertTrue();

      // Empty secret and non-submittable requests never hit the network.
      const callsBefore: number = client.submitCalls;
      let emptyError: string = '';
      try {
        await store.submitRequest(pending, '', 'once');
      } catch (err) {
        emptyError = err instanceof Error ? err.message : '';
      }
      expect(emptyError).assertEqual('请填写密钥');
      expect(client.submitCalls).assertEqual(callsBefore);

      const nonAdmin: CredentialRequestView = makeRequest({ id: 'crq_non_admin', canSubmit: false });
      let deniedError: string = '';
      try {
        await store.submitRequest(nonAdmin, secret, 'once');
      } catch (err) {
        deniedError = err instanceof Error ? err.message : '';
      }
      expect(deniedError).assertEqual('请在管理员设备填写此凭据');
      expect(client.submitCalls).assertEqual(callsBefore);

      // Non-vault targets are forced to one-time fill and never send an account.
      const sourceRequest: CredentialRequestView = makeRequest({
        id: 'crq_source',
        target: { type: 'source', sourceId: 'src_1', sourceTitle: 'Gmail', fieldKey: 'token', fieldLabel: '令牌' }
      });
      client.failSubmitMessage = '';
      client.submitPayloads = [];
      client.submitResponse = {
        request: makeRequest({ id: 'crq_source', status: 'submitted', resolvedSummary: '已安全保存', canSubmit: false })
      };
      await store.submitRequest(sourceRequest, 'tok_123', 'always', 'ignored@example.com');
      expect(client.submitPayloads[0].grant).assertEqual('once');
      expect(client.submitPayloads[0].account === undefined).assertTrue();
    });

    it('cancels pending requests and keeps errors secret-safe', 0, async () => {
      const client: FakeCredentialClient = new FakeCredentialClient();
      const store: CredentialStore = new CredentialStore(client);
      store.setFeatureEnabled(true);
      const pending: CredentialRequestView = makeRequest();
      client.stateSnapshot = { pendingCredentialRequests: [pending] };
      await store.refreshPending();

      client.cancelResponse = makeRequest({ status: 'cancelled', resolvedSummary: '已取消', canSubmit: false });
      const cancelled: CredentialRequestView = await store.cancelRequest(pending);
      expect(cancelled.status).assertEqual('cancelled');
      expect(client.cancelCalls).assertEqual(1);
      expect(store.findRequest('crq_1')).assertNull();
      expect(store.cancellingId).assertEqual('');

      store.handleMessageRequest(pending);
      client.failCancelMessage = 'cancel rejected sk_secret_cancel';
      let cancelError: string = '';
      try {
        await store.cancelRequest(pending);
      } catch (err) {
        cancelError = err instanceof Error ? err.message : '';
      }
      expect(cancelError).assertEqual('cancel rejected sk_secret_cancel');
      expect(store.cancellingId).assertEqual('');
      expect(store.findRequest('crq_1') !== null).assertTrue();

      store.setFeatureEnabled(false);
      let disabledError: string = '';
      try {
        await store.cancelRequest(pending);
      } catch (err) {
        disabledError = err instanceof Error ? err.message : '';
      }
      expect(disabledError).assertEqual('当前服务端不支持安全凭据卡片');
    });

    it('normalizes message credentialRequest, drops extra secret fields, and syncs resolved updates', 0, async () => {
      const client: FakeCredentialClient = new FakeCredentialClient();
      const chat: ChatStore = new ChatStore(client);
      const rawMessage: ChatMessage = JSON.parse(
        '{"id":"msg_cred","conversationId":"main","role":"assistant","content":"请在卡片里填写","createdAt":1000,' +
        '"credentialRequest":{"id":"crq_msg","conversationId":"main","title":"填写密钥","reason":"访问接口",' +
        '"target":{"type":"vault","kind":"api_key","service":"stripe","hosts":["api.stripe.com"]},' +
        '"status":"pending","canSubmit":true,"secret":"LEAK_ME_NOT"}}'
      ) as ChatMessage;
      client.messagesToReturn = [rawMessage];
      const seenLog: Array<CredentialRequestView> = [];
      chat.setOnCredentialRequestSeen((request: CredentialRequestView) => {
        seenLog.push(request);
      });

      await chat.loadConversation('main', false);
      expect(chat.activeMessages.length).assertEqual(1);
      const attached: CredentialRequestView | null = chat.activeMessages[0].credentialRequest;
      expect(attached !== null).assertTrue();
      expect(attached?.id).assertEqual('crq_msg');
      expect(attached?.canSubmit).assertTrue();
      expect(JSON.stringify(attached).indexOf('LEAK_ME_NOT') < 0).assertTrue();
      expect(seenLog.length).assertEqual(1);
      expect(seenLog[0].id).assertEqual('crq_msg');

      chat.applyCredentialRequestUpdate(makeRequest({
        id: 'crq_msg',
        conversationId: 'main',
        status: 'submitted',
        resolvedSummary: '已安全保存',
        canSubmit: false
      }));
      expect(chat.activeMessages[0].credentialRequest?.status).assertEqual('submitted');
      expect(chat.activeMessages[0].credentialRequest?.resolvedSummary).assertEqual('已安全保存');
    });
  });
}
