import { describe, expect, it } from '@ohos/hypium';
import { CredentialProtocol } from '../../../main/ets/core/api/CredentialProtocol';
import {
  ApprovalItem,
  CredentialRequestView,
  CredentialSubmitPayload,
  CredentialTarget,
  CredentialsResponse,
  TicketItem
} from '../../../main/ets/core/api/Models';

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

function makeVaultRequest(overrides?: CredentialRequestOverrides): CredentialRequestView {
  const base: CredentialRequestView = {
    id: 'crq_1',
    conversationId: 'main',
    ticketId: 'tkt_1',
    sessionId: 'sess_1',
    title: '填写 Stripe API Key',
    reason: '查询账单需要访问 Stripe',
    target: {
      type: 'vault',
      kind: 'api_key',
      name: 'Stripe',
      service: 'stripe',
      hosts: ['api.stripe.com', 'dashboard.stripe.com'],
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

export default function credentialProtocolTest(): void {
  describe('CredentialProtocol', () => {
    it('negotiates credentials.v1 capability and fails closed when capability or admin scope is missing', 0, () => {
      expect(CredentialProtocol.hasCredentialFeature(['messages', 'credentials.v1'])).assertTrue();
      expect(CredentialProtocol.hasCredentialFeature(['messages', 'approvals'])).assertFalse();
      expect(CredentialProtocol.hasCredentialFeature([])).assertFalse();
      expect(CredentialProtocol.hasCredentialFeature(null)).assertFalse();

      const pending: CredentialRequestView = makeVaultRequest();
      expect(CredentialProtocol.isCredentialRequestSubmittable(pending, true, true)).assertTrue();
      expect(CredentialProtocol.isCredentialRequestSubmittable(pending, false, true)).assertFalse();
      expect(CredentialProtocol.isCredentialRequestSubmittable(pending, true, false)).assertFalse();
      expect(CredentialProtocol.isCredentialRequestSubmittable(makeVaultRequest({ canSubmit: false }), true, true)).assertFalse();
      expect(CredentialProtocol.isCredentialRequestSubmittable(makeVaultRequest({ status: 'submitted' }), true, true)).assertFalse();
      expect(CredentialProtocol.isCredentialRequestSubmittable(null, true, true)).assertFalse();
    });

    it('normalizes credentialRequest fields and tolerates old servers with missing/unknown fields', 0, () => {
      const raw: CredentialRequestView = JSON.parse(
        '{"id":"crq_2","conversationId":"cnv_9","title":"填写密钥","reason":"访问接口",' +
        '"target":{"type":"vault","kind":"login","name":"Mail","service":"gmail","hosts":["mail.example.com","",42],' +
        '"authConfig":{"scheme":"basic"}},' +
        '"accountPreset":"me@example.com","status":"pending","grantScope":null,"credentialId":null,' +
        '"resolvedSummary":null,"decidedBy":null,"createdAt":1700000001000,"resolvedAt":null,"canSubmit":true,' +
        '"secret":"SHOULD_NEVER_SURVIVE","futureField":{"x":1}}'
      ) as CredentialRequestView;
      const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(raw);
      expect(normalized !== null).assertTrue();
      if (normalized === null) {
        return;
      }
      expect(normalized.id).assertEqual('crq_2');
      expect(normalized.conversationId).assertEqual('cnv_9');
      expect(normalized.title).assertEqual('填写密钥');
      expect(normalized.status).assertEqual('pending');
      expect(normalized.canSubmit).assertTrue();
      expect(normalized.target !== undefined && normalized.target !== null).assertTrue();
      expect(normalized.target?.type).assertEqual('vault');
      expect(normalized.target?.kind).assertEqual('login');
      const hosts: Array<string> | undefined = normalized.target?.hosts;
      expect(hosts !== undefined && hosts.length === 1).assertTrue();
      expect(hosts !== undefined ? hosts[0] : '').assertEqual('mail.example.com');
      expect(normalized.target?.authConfig?.scheme).assertEqual('basic');
      expect(JSON.stringify(normalized).indexOf('SHOULD_NEVER_SURVIVE') < 0).assertTrue();
      expect(JSON.stringify(normalized).indexOf('futureField') < 0).assertTrue();

      // Old / malformed payloads: missing target, status, title never crash and are never treated as pending.
      const legacy: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(
        JSON.parse('{"id":"crq_legacy"}') as CredentialRequestView
      );
      expect(legacy !== null).assertTrue();
      if (legacy === null) {
        return;
      }
      expect(legacy.status).assertEqual('unknown');
      expect(CredentialProtocol.isCredentialRequestPending(legacy)).assertFalse();
      expect(legacy.target?.type).assertEqual('unknown');
      expect(CredentialProtocol.credentialTargetKindLabel(legacy.target)).assertEqual('未知目标');
      expect(CredentialProtocol.credentialTargetServiceLabel(legacy.target)).assertEqual('—');
      expect(CredentialProtocol.credentialTargetHosts(legacy.target).length).assertEqual(0);
      expect(CredentialProtocol.credentialTargetFieldLabel(legacy.target)).assertEqual('密钥');
      expect(CredentialProtocol.credentialStatusLabel(legacy.status)).assertEqual('状态：unknown');

      // Unknown future status stays readable but non-pending; missing id is rejected.
      const future: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(
        JSON.parse('{"id":"crq_future","status":"awaiting_owner","target":{"type":"quantum_vault"}}') as CredentialRequestView
      );
      expect(future !== null).assertTrue();
      if (future !== null) {
        expect(CredentialProtocol.isCredentialRequestPending(future)).assertFalse();
        expect(CredentialProtocol.credentialStatusLabel(future.status)).assertEqual('状态：awaiting_owner');
        expect(CredentialProtocol.credentialTargetKindLabel(future.target)).assertEqual('未知目标');
      }
      expect(CredentialProtocol.normalizeCredentialRequest(JSON.parse('{"title":"no id"}') as CredentialRequestView)).assertNull();
      expect(CredentialProtocol.normalizeCredentialRequest(null)).assertNull();
    });

    it('parses ticket credentialRequests, approval credential metadata, and deduplicates request lists', 0, () => {
      const pending: CredentialRequestView = makeVaultRequest();
      const resolved: CredentialRequestView = makeVaultRequest({ id: 'crq_done', status: 'submitted' });
      const duplicate: CredentialRequestView = makeVaultRequest();
      const list: Array<CredentialRequestView> = CredentialProtocol.normalizeCredentialRequests([
        pending,
        resolved,
        duplicate,
        JSON.parse('{"title":"invalid"}') as CredentialRequestView
      ]);
      expect(list.length).assertEqual(2);
      expect(list[0].id).assertEqual('crq_1');
      expect(list[1].id).assertEqual('crq_done');
      expect(CredentialProtocol.normalizeCredentialRequests(undefined).length).assertEqual(0);

      const ticket: TicketItem = {
        id: 'tkt_1',
        title: '查询账单',
        stage: 'waiting',
        stageLabel: '等待中',
        conversationId: 'main',
        createdAt: 1000,
        updatedAt: 2000,
        credentialRequests: [pending, resolved]
      };
      expect(ticket.credentialRequests !== undefined && ticket.credentialRequests.length === 2).assertTrue();

      const credentialApproval: ApprovalItem = {
        id: 'ap_1',
        ticketId: 'tkt_1',
        tool: 'credential_fetch',
        action: '使用已保存凭据',
        risk: 'external',
        reason: '访问 Stripe',
        createdAt: 1000,
        standing: true,
        credentialUse: true
      };
      expect(CredentialProtocol.credentialApprovalScopes(credentialApproval).join(',')).assertEqual('once,always');

      const writeApproval: ApprovalItem = {
        id: 'ap_2',
        ticketId: 'tkt_1',
        tool: 'browser_fill_credential',
        action: '代填凭据',
        risk: 'external',
        reason: '登录',
        createdAt: 1000,
        standing: true,
        credentialWrite: true
      };
      expect(CredentialProtocol.credentialApprovalScopes(writeApproval).join(',')).assertEqual('once');

      const exceptionApproval: ApprovalItem = {
        id: 'ap_3',
        ticketId: 'tkt_1',
        tool: 'credential_fetch',
        action: '一次性代用',
        risk: 'external',
        reason: '临时',
        createdAt: 1000,
        standing: true,
        credentialException: true
      };
      expect(CredentialProtocol.credentialApprovalScopes(exceptionApproval).join(',')).assertEqual('once');

      const normalApproval: ApprovalItem = {
        id: 'ap_4',
        ticketId: 'tkt_1',
        tool: 'shell',
        action: '执行命令',
        risk: 'high',
        reason: '普通审批',
        createdAt: 1000
      };
      expect(CredentialProtocol.credentialApprovalScopes(normalApproval).length).assertEqual(0);
    });

    it('redacts display metadata, grant scope options, and scrubs accidental secret echoes', 0, () => {
      const vaultTarget: CredentialTarget = {
        type: 'vault',
        kind: 'api_key',
        name: 'Stripe',
        service: 'stripe',
        hosts: ['api.stripe.com']
      };
      expect(CredentialProtocol.credentialTargetKindLabel(vaultTarget)).assertEqual('凭据库');
      expect(CredentialProtocol.credentialTargetServiceLabel(vaultTarget)).assertEqual('stripe');
      expect(CredentialProtocol.credentialTargetFieldLabel(vaultTarget)).assertEqual('API Key');
      expect(CredentialProtocol.credentialTargetHosts(vaultTarget).join(',')).assertEqual('api.stripe.com');
      expect(CredentialProtocol.credentialTargetConnectionHint(vaultTarget)).assertEqual('');
      expect(CredentialProtocol.credentialRequestGrantOptions(vaultTarget).join(',')).assertEqual('once,always');

      const loginTarget: CredentialTarget = { type: 'vault', kind: 'login', name: 'Mail', service: 'gmail', hosts: [] };
      expect(CredentialProtocol.credentialTargetFieldLabel(loginTarget)).assertEqual('密码');

      const sourceTarget: CredentialTarget = {
        type: 'source',
        sourceId: 'src_1',
        sourceTitle: 'Gmail',
        fieldKey: 'token',
        fieldLabel: '访问令牌'
      };
      expect(CredentialProtocol.credentialTargetKindLabel(sourceTarget)).assertEqual('来源');
      expect(CredentialProtocol.credentialTargetServiceLabel(sourceTarget)).assertEqual('Gmail');
      expect(CredentialProtocol.credentialTargetFieldLabel(sourceTarget)).assertEqual('访问令牌');
      expect(CredentialProtocol.credentialTargetConnectionHint(sourceTarget)).assertEqual('将保存到来源「Gmail」的「访问令牌」。');
      expect(CredentialProtocol.credentialRequestGrantOptions(sourceTarget).join(',')).assertEqual('once');

      const pluginTarget: CredentialTarget = {
        type: 'plugin',
        pluginId: 'pl_1',
        pluginName: 'Calendar',
        fieldKey: 'key',
        fieldLabel: '密钥'
      };
      expect(CredentialProtocol.credentialTargetKindLabel(pluginTarget)).assertEqual('插件');
      expect(CredentialProtocol.credentialRequestGrantOptions(pluginTarget).join(',')).assertEqual('once');

      const mcpTarget: CredentialTarget = {
        type: 'mcp',
        serverName: 'filesystem',
        slot: 'env',
        key: 'FS_TOKEN'
      };
      expect(CredentialProtocol.credentialTargetKindLabel(mcpTarget)).assertEqual('MCP 工具');
      expect(CredentialProtocol.credentialTargetServiceLabel(mcpTarget)).assertEqual('filesystem');
      expect(CredentialProtocol.credentialTargetFieldLabel(mcpTarget)).assertEqual('环境变量 FS_TOKEN');
      expect(CredentialProtocol.credentialTargetConnectionHint(mcpTarget)).assertEqual('将保存到 MCP 服务「filesystem」的环境变量 FS_TOKEN。');
      expect(CredentialProtocol.credentialRequestGrantOptions(mcpTarget).join(',')).assertEqual('once');

      expect(CredentialProtocol.credentialStatusLabel('pending')).assertEqual('待填写');
      expect(CredentialProtocol.credentialStatusLabel('submitted')).assertEqual('已安全保存');
      expect(CredentialProtocol.credentialStatusLabel('cancelled')).assertEqual('已取消');
      expect(CredentialProtocol.credentialStatusLabel('expired')).assertEqual('已过期');
      expect(CredentialProtocol.credentialStatusLabel('')).assertEqual('已处理');

      const submitted: CredentialRequestView = makeVaultRequest({
        status: 'submitted',
        resolvedSummary: 'account billing@acme.internal saved',
        grantScope: 'always'
      });
      expect(CredentialProtocol.resolveCredentialSummary(submitted)).assertEqual('已安全保存');
      expect(CredentialProtocol.credentialGrantScopeLabel(submitted.grantScope)).assertEqual('永久允许');
      expect(CredentialProtocol.credentialGrantScopeLabel('once')).assertEqual('仅本次');
      expect(CredentialProtocol.credentialGrantScopeLabel('unknown')).assertEqual('');

      const cancelled: CredentialRequestView = makeVaultRequest({ status: 'cancelled', resolvedSummary: '已取消：不需要了' });
      expect(CredentialProtocol.resolveCredentialSummary(cancelled)).assertEqual('已取消：不需要了');

      expect(CredentialProtocol.scrubSecretFromText('server echoed sk_live_12345 twice sk_live_12345', 'sk_live_12345'))
        .assertEqual('server echoed •••••• twice ••••••');
      expect(CredentialProtocol.scrubSecretFromText('plain error', 'sk_live_12345')).assertEqual('plain error');
      expect(CredentialProtocol.scrubSecretFromText('secret sk_live_12345', ''))
        .assertEqual('secret sk_live_12345');
    });

    it('builds grant-scoped submit payloads with explicit once/always semantics', 0, () => {
      const vault: CredentialRequestView = makeVaultRequest();
      const alwaysPayload: CredentialSubmitPayload = CredentialProtocol.buildSubmitPayload(
        vault,
        'sk_live_12345',
        'always',
        '  billing@acme.internal  '
      );
      expect(alwaysPayload.secret).assertEqual('sk_live_12345');
      expect(alwaysPayload.grant).assertEqual('always');
      expect(alwaysPayload.account).assertEqual('billing@acme.internal');

      const oncePayload: CredentialSubmitPayload = CredentialProtocol.buildSubmitPayload(vault, 'sk_live_12345', 'weird', '');
      expect(oncePayload.grant).assertEqual('once');
      expect(oncePayload.account === undefined).assertTrue();

      const mcp: CredentialRequestView = makeVaultRequest({
        id: 'crq_mcp',
        target: { type: 'mcp', serverName: 'filesystem', slot: 'header', key: 'Authorization' }
      });
      const mcpPayload: CredentialSubmitPayload = CredentialProtocol.buildSubmitPayload(mcp, 'tok', 'always', 'ignored');
      expect(mcpPayload.grant).assertEqual('once');
      expect(mcpPayload.account === undefined).assertTrue();
    });

    it('collects pending requests per conversation with hidden-id deduplication and main alias', 0, () => {
      const a: CredentialRequestView = makeVaultRequest({ id: 'crq_a', conversationId: 'cnv_main' });
      const b: CredentialRequestView = makeVaultRequest({ id: 'crq_b', conversationId: 'cnv_main' });
      const c: CredentialRequestView = makeVaultRequest({ id: 'crq_c', conversationId: 'cnv_side' });
      const done: CredentialRequestView = makeVaultRequest({ id: 'crq_done', conversationId: 'cnv_main', status: 'submitted' });
      const all: Array<CredentialRequestView> = [a, b, c, done];

      const hidden: Set<string> = new Set<string>();
      hidden.add('crq_b');
      const mainList: Array<CredentialRequestView> = CredentialProtocol.collectPendingForConversation(
        all, 'main', 'cnv_main', hidden
      );
      expect(mainList.length).assertEqual(1);
      expect(mainList[0].id).assertEqual('crq_a');

      const sideList: Array<CredentialRequestView> = CredentialProtocol.collectPendingForConversation(
        all, 'cnv_side', 'cnv_main'
      );
      expect(sideList.length).assertEqual(1);
      expect(sideList[0].id).assertEqual('crq_c');
      expect(CredentialProtocol.collectPendingForConversation(all, '', 'cnv_main').length).assertEqual(0);
    });

    it('normalizes credentials list responses and drops malformed entries', 0, () => {
      const raw: CredentialsResponse = JSON.parse(
        '{"credentials":[{"id":"crd_1","name":"Stripe","service":"stripe","kind":"api_key","hosts":["api.stripe.com"],' +
        '"authConfig":{"scheme":"bearer"},"policy":"ask","secretHint":"sk_…1234","hasSecret":true},' +
        '{"name":"missing id"},null],' +
        '"connections":{"providersCount":2,"authorizedSources":[{"id":"src_1","title":"Gmail","account":"me@example.com"},{"title":"no id"}],"mcpCount":3}}'
      ) as CredentialsResponse;
      const normalized: CredentialsResponse = CredentialProtocol.normalizeCredentialsResponse(raw);
      expect(normalized.credentials !== undefined && normalized.credentials.length === 1).assertTrue();
      expect(normalized.credentials?.[0].id).assertEqual('crd_1');
      expect(normalized.credentials?.[0].secretHint).assertEqual('sk_…1234');
      expect(normalized.connections?.providersCount).assertEqual(2);
      expect(normalized.connections?.mcpCount).assertEqual(3);
      expect(normalized.connections?.authorizedSources?.length).assertEqual(1);
      expect(CredentialProtocol.normalizeCredentialsResponse(undefined).credentials?.length).assertEqual(0);
    });
  });
}
