// Pure Protocol 2.0 helpers for secure credential input cards (`credentials.v1`).
// This module never accepts, stores, logs or persists secret values except to build the transient submit payload.

import {
  ApprovalItem,
  AuthorizedSourceBrief,
  CredentialAuthConfig,
  CredentialRequestView,
  CredentialsConnections,
  CredentialsResponse,
  CredentialSubmitPayload,
  CredentialTarget,
  CredentialView
} from './Models';

const CREDENTIAL_MASK: string = '••••••';
const CREDENTIAL_SAVED_SUMMARY: string = '已安全保存';

export class CredentialProtocol {
  public static readonly FEATURE_CREDENTIALS_V1: string = 'credentials.v1';

  public static hasCredentialFeature(features: Array<string> | null | undefined): boolean {
    if (!Array.isArray(features)) {
      return false;
    }
    for (let i: number = 0; i < features.length; i++) {
      if (features[i] === CredentialProtocol.FEATURE_CREDENTIALS_V1) {
        return true;
      }
    }
    return false;
  }

  public static normalizeAuthConfig(raw: CredentialAuthConfig | null | undefined): CredentialAuthConfig {
    if (raw === null || raw === undefined) {
      const fallback: CredentialAuthConfig = { scheme: 'bearer' };
      return fallback;
    }
    const scheme: string = typeof raw.scheme === 'string' && raw.scheme.length > 0 ? raw.scheme : 'bearer';
    const out: CredentialAuthConfig = { scheme: scheme };
    if (typeof raw.headerName === 'string' && raw.headerName.length > 0) {
      out.headerName = raw.headerName;
    }
    return out;
  }

  public static normalizeCredentialTarget(raw: CredentialTarget | null | undefined): CredentialTarget {
    if (raw === null || raw === undefined) {
      const fallback: CredentialTarget = { type: 'unknown' };
      return fallback;
    }
    const rawType: string | undefined = raw.type;
    const type: string = typeof rawType === 'string' && rawType.length > 0 ? rawType : 'unknown';
    const out: CredentialTarget = { type: type };
    if (typeof raw.kind === 'string' && raw.kind.length > 0) {
      out.kind = raw.kind;
    }
    if (typeof raw.name === 'string' && raw.name.length > 0) {
      out.name = raw.name;
    }
    if (typeof raw.service === 'string' && raw.service.length > 0) {
      out.service = raw.service;
    }
    if (Array.isArray(raw.hosts)) {
      const hosts: Array<string> = [];
      const rawHosts: Array<string> = raw.hosts;
      for (let i: number = 0; i < rawHosts.length; i++) {
        const host: string = rawHosts[i];
        if (typeof host === 'string' && host.length > 0) {
          hosts.push(host);
        }
      }
      out.hosts = hosts;
    }
    if (raw.authConfig !== null && raw.authConfig !== undefined) {
      out.authConfig = CredentialProtocol.normalizeAuthConfig(raw.authConfig);
    }
    if (typeof raw.credentialId === 'string' && raw.credentialId.length > 0) {
      out.credentialId = raw.credentialId;
    }
    if (typeof raw.sourceId === 'string' && raw.sourceId.length > 0) {
      out.sourceId = raw.sourceId;
    }
    if (typeof raw.sourceTitle === 'string' && raw.sourceTitle.length > 0) {
      out.sourceTitle = raw.sourceTitle;
    }
    if (typeof raw.pluginId === 'string' && raw.pluginId.length > 0) {
      out.pluginId = raw.pluginId;
    }
    if (typeof raw.pluginName === 'string' && raw.pluginName.length > 0) {
      out.pluginName = raw.pluginName;
    }
    if (typeof raw.fieldKey === 'string' && raw.fieldKey.length > 0) {
      out.fieldKey = raw.fieldKey;
    }
    if (typeof raw.fieldLabel === 'string' && raw.fieldLabel.length > 0) {
      out.fieldLabel = raw.fieldLabel;
    }
    if (typeof raw.serverName === 'string' && raw.serverName.length > 0) {
      out.serverName = raw.serverName;
    }
    if (typeof raw.slot === 'string' && raw.slot.length > 0) {
      out.slot = raw.slot;
    }
    if (typeof raw.key === 'string' && raw.key.length > 0) {
      out.key = raw.key;
    }
    return out;
  }

  /**
   * Normalizes a credential request view from JSON or SSE payloads.
   * Unknown fields are dropped; missing fields fall back to safe non-pending values so old servers never crash.
   * Extra fields (including any accidental `secret`) never survive normalization.
   */
  public static normalizeCredentialRequest(
    raw: CredentialRequestView | null | undefined
  ): CredentialRequestView | null {
    if (raw === null || raw === undefined) {
      return null;
    }
    const rawId: string | undefined = raw.id;
    const id: string = typeof rawId === 'string' ? rawId.trim() : '';
    if (id.length === 0) {
      return null;
    }
    const rawStatus: string | undefined = raw.status;
    const status: string = typeof rawStatus === 'string' && rawStatus.trim().length > 0 ? rawStatus.trim() : 'unknown';
    const out: CredentialRequestView = {
      id: id,
      conversationId: typeof raw.conversationId === 'string' ? raw.conversationId : '',
      ticketId: typeof raw.ticketId === 'string' ? raw.ticketId : null,
      sessionId: typeof raw.sessionId === 'string' ? raw.sessionId : null,
      title: typeof raw.title === 'string' ? raw.title : '',
      reason: typeof raw.reason === 'string' ? raw.reason : '',
      target: CredentialProtocol.normalizeCredentialTarget(raw.target),
      accountPreset: typeof raw.accountPreset === 'string' ? raw.accountPreset : null,
      status: status,
      grantScope: typeof raw.grantScope === 'string' ? raw.grantScope : null,
      credentialId: typeof raw.credentialId === 'string' ? raw.credentialId : null,
      resolvedSummary: typeof raw.resolvedSummary === 'string' ? raw.resolvedSummary : null,
      decidedBy: typeof raw.decidedBy === 'string' ? raw.decidedBy : null,
      createdAt: typeof raw.createdAt === 'number' && Number.isFinite(raw.createdAt) ? raw.createdAt : 0,
      resolvedAt: typeof raw.resolvedAt === 'number' && Number.isFinite(raw.resolvedAt) ? raw.resolvedAt : null
    };
    if (typeof raw.canSubmit === 'boolean') {
      out.canSubmit = raw.canSubmit;
    }
    return out;
  }

  public static normalizeCredentialRequests(
    rawList: Array<CredentialRequestView> | null | undefined
  ): Array<CredentialRequestView> {
    const out: Array<CredentialRequestView> = [];
    if (!Array.isArray(rawList)) {
      return out;
    }
    const seen: Set<string> = new Set<string>();
    for (let i: number = 0; i < rawList.length; i++) {
      const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(rawList[i]);
      if (normalized === null || seen.has(normalized.id)) {
        continue;
      }
      seen.add(normalized.id);
      out.push(normalized);
    }
    return out;
  }

  public static normalizeCredentialView(raw: CredentialView | null | undefined): CredentialView | null {
    if (raw === null || raw === undefined) {
      return null;
    }
    const rawId: string | undefined = raw.id;
    const id: string = typeof rawId === 'string' ? rawId.trim() : '';
    if (id.length === 0) {
      return null;
    }
    const out: CredentialView = { id: id };
    if (typeof raw.name === 'string') {
      out.name = raw.name;
    }
    if (typeof raw.service === 'string') {
      out.service = raw.service;
    }
    if (typeof raw.kind === 'string') {
      out.kind = raw.kind;
    }
    if (typeof raw.account === 'string') {
      out.account = raw.account;
    } else if (raw.account === null) {
      out.account = null;
    }
    if (Array.isArray(raw.hosts)) {
      const hosts: Array<string> = [];
      for (let i: number = 0; i < raw.hosts.length; i++) {
        const host: string = raw.hosts[i];
        if (typeof host === 'string' && host.length > 0) {
          hosts.push(host);
        }
      }
      out.hosts = hosts;
    }
    if (raw.authConfig !== null && raw.authConfig !== undefined) {
      out.authConfig = CredentialProtocol.normalizeAuthConfig(raw.authConfig);
    }
    if (typeof raw.policy === 'string') {
      out.policy = raw.policy;
    }
    if (typeof raw.secretHint === 'string') {
      out.secretHint = raw.secretHint;
    }
    if (typeof raw.hasSecret === 'boolean') {
      out.hasSecret = raw.hasSecret;
    }
    if (typeof raw.lastUsedAt === 'number' && Number.isFinite(raw.lastUsedAt)) {
      out.lastUsedAt = raw.lastUsedAt;
    } else if (raw.lastUsedAt === null) {
      out.lastUsedAt = null;
    }
    if (typeof raw.createdAt === 'number' && Number.isFinite(raw.createdAt)) {
      out.createdAt = raw.createdAt;
    }
    if (typeof raw.updatedAt === 'number' && Number.isFinite(raw.updatedAt)) {
      out.updatedAt = raw.updatedAt;
    }
    return out;
  }

  public static normalizeCredentialsResponse(raw: CredentialsResponse | null | undefined): CredentialsResponse {
    const credentials: Array<CredentialView> = [];
    if (raw !== null && raw !== undefined && Array.isArray(raw.credentials)) {
      for (let i: number = 0; i < raw.credentials.length; i++) {
        const normalized: CredentialView | null = CredentialProtocol.normalizeCredentialView(raw.credentials[i]);
        if (normalized !== null) {
          credentials.push(normalized);
        }
      }
    }
    const connections: CredentialsConnections = {
      providersCount: 0,
      authorizedSources: [],
      mcpCount: 0
    };
    if (raw !== null && raw !== undefined && raw.connections !== undefined && raw.connections !== null) {
      const rawConn: CredentialsConnections = raw.connections;
      connections.providersCount = typeof rawConn.providersCount === 'number' && Number.isFinite(rawConn.providersCount)
        ? rawConn.providersCount
        : 0;
      connections.mcpCount = typeof rawConn.mcpCount === 'number' && Number.isFinite(rawConn.mcpCount)
        ? rawConn.mcpCount
        : 0;
      const sources: Array<AuthorizedSourceBrief> = [];
      if (Array.isArray(rawConn.authorizedSources)) {
        for (let i: number = 0; i < rawConn.authorizedSources.length; i++) {
          const src: AuthorizedSourceBrief = rawConn.authorizedSources[i];
          if (src === null || src === undefined || typeof src.id !== 'string' || src.id.length === 0) {
            continue;
          }
          const brief: AuthorizedSourceBrief = { id: src.id };
          if (typeof src.title === 'string') {
            brief.title = src.title;
          }
          if (typeof src.account === 'string') {
            brief.account = src.account;
          }
          sources.push(brief);
        }
      }
      connections.authorizedSources = sources;
    }
    return { credentials: credentials, connections: connections };
  }

  public static isCredentialRequestPending(request: CredentialRequestView | null | undefined): boolean {
    return request !== undefined && request !== null && request.status === 'pending';
  }

  /**
   * Fail closed: an explicit `credentials.v1` capability, `admin` scope, pending status and a non-false
   * `canSubmit` are all required before the card exposes secret input controls.
   */
  public static isCredentialRequestSubmittable(
    request: CredentialRequestView | null | undefined,
    featureEnabled: boolean,
    hasAdminScope: boolean
  ): boolean {
    if (!featureEnabled || !hasAdminScope) {
      return false;
    }
    if (request === undefined || request === null) {
      return false;
    }
    if (request.status !== 'pending' || request.canSubmit === false) {
      return false;
    }
    return true;
  }

  /** Only vault targets offer 「永久允许」; source/plugin/mcp cards are a one-time secret fill. */
  public static credentialRequestGrantOptions(target: CredentialTarget | null | undefined): Array<string> {
    if (target !== null && target !== undefined && target.type === 'vault') {
      const options: Array<string> = ['once', 'always'];
      return options;
    }
    const onceOnly: Array<string> = ['once'];
    return onceOnly;
  }

  public static resolveGrantScope(target: CredentialTarget | null | undefined, grant: string): string {
    if (target !== null && target !== undefined && target.type === 'vault' && grant === 'always') {
      return 'always';
    }
    return 'once';
  }

  public static buildSubmitPayload(
    request: CredentialRequestView,
    secret: string,
    grant: string,
    account?: string
  ): CredentialSubmitPayload {
    const target: CredentialTarget | undefined = request.target;
    const payload: CredentialSubmitPayload = {
      secret: secret,
      grant: CredentialProtocol.resolveGrantScope(target, grant)
    };
    if (target !== null && target !== undefined && target.type === 'vault' &&
      account !== undefined && account.trim().length > 0) {
      payload.account = account.trim();
    }
    return payload;
  }

  public static credentialTargetHosts(target: CredentialTarget | null | undefined): Array<string> {
    const out: Array<string> = [];
    if (target === null || target === undefined || target.type !== 'vault' || !Array.isArray(target.hosts)) {
      return out;
    }
    for (let i: number = 0; i < target.hosts.length; i++) {
      const host: string = target.hosts[i];
      if (typeof host === 'string' && host.length > 0) {
        out.push(host);
      }
    }
    return out;
  }

  public static credentialTargetKindLabel(target: CredentialTarget | null | undefined): string {
    if (target === null || target === undefined) {
      return '未知目标';
    }
    if (target.type === 'vault') {
      return '凭据库';
    }
    if (target.type === 'source') {
      return '来源';
    }
    if (target.type === 'plugin') {
      return '插件';
    }
    if (target.type === 'mcp') {
      return 'MCP 工具';
    }
    return '未知目标';
  }

  public static credentialTargetServiceLabel(target: CredentialTarget | null | undefined): string {
    if (target === null || target === undefined) {
      return '—';
    }
    if (target.type === 'vault') {
      const service: string = typeof target.service === 'string' ? target.service.trim() : '';
      if (service.length > 0) {
        return service;
      }
      const name: string = typeof target.name === 'string' ? target.name.trim() : '';
      return name.length > 0 ? name : '—';
    }
    if (target.type === 'source') {
      const title: string = typeof target.sourceTitle === 'string' ? target.sourceTitle.trim() : '';
      return title.length > 0 ? title : '—';
    }
    if (target.type === 'plugin') {
      const name: string = typeof target.pluginName === 'string' ? target.pluginName.trim() : '';
      return name.length > 0 ? name : '—';
    }
    if (target.type === 'mcp') {
      const server: string = typeof target.serverName === 'string' ? target.serverName.trim() : '';
      return server.length > 0 ? server : '—';
    }
    const fallbackName: string = typeof target.name === 'string' ? target.name.trim() : '';
    if (fallbackName.length > 0) {
      return fallbackName;
    }
    const fallbackService: string = typeof target.service === 'string' ? target.service.trim() : '';
    return fallbackService.length > 0 ? fallbackService : '—';
  }

  public static credentialTargetFieldLabel(target: CredentialTarget | null | undefined): string {
    if (target === null || target === undefined) {
      return '密钥';
    }
    if (target.type === 'vault') {
      return target.kind === 'login' ? '密码' : 'API Key';
    }
    if (target.type === 'source' || target.type === 'plugin') {
      const label: string = typeof target.fieldLabel === 'string' ? target.fieldLabel.trim() : '';
      return label.length > 0 ? label : '密钥';
    }
    if (target.type === 'mcp') {
      const slotLabel: string = target.slot === 'env' ? '环境变量' : '请求头';
      const key: string = typeof target.key === 'string' ? target.key.trim() : '';
      return key.length > 0 ? `${slotLabel} ${key}` : slotLabel;
    }
    return '密钥';
  }

  public static credentialTargetConnectionHint(target: CredentialTarget | null | undefined): string {
    if (target === null || target === undefined) {
      return '';
    }
    if (target.type === 'source') {
      const title: string = typeof target.sourceTitle === 'string' && target.sourceTitle.trim().length > 0
        ? target.sourceTitle.trim()
        : '来源';
      const field: string = CredentialProtocol.credentialTargetFieldLabel(target);
      return `将保存到来源「${title}」的「${field}」。`;
    }
    if (target.type === 'plugin') {
      const name: string = typeof target.pluginName === 'string' && target.pluginName.trim().length > 0
        ? target.pluginName.trim()
        : '插件';
      const field: string = CredentialProtocol.credentialTargetFieldLabel(target);
      return `将保存到插件「${name}」的「${field}」。`;
    }
    if (target.type === 'mcp') {
      const server: string = typeof target.serverName === 'string' && target.serverName.trim().length > 0
        ? target.serverName.trim()
        : 'MCP 服务';
      const slotLabel: string = target.slot === 'env' ? '环境变量' : '请求头';
      const key: string = typeof target.key === 'string' ? target.key.trim() : '';
      return key.length > 0
        ? `将保存到 MCP 服务「${server}」的${slotLabel} ${key}。`
        : `将保存到 MCP 服务「${server}」的${slotLabel}。`;
    }
    return '';
  }

  public static credentialStatusLabel(status: string | null | undefined): string {
    const value: string = typeof status === 'string' ? status.trim() : '';
    if (value === 'pending') {
      return '待填写';
    }
    if (value === 'submitted') {
      return CREDENTIAL_SAVED_SUMMARY;
    }
    if (value === 'cancelled') {
      return '已取消';
    }
    if (value === 'expired') {
      return '已过期';
    }
    return value.length > 0 ? `状态：${value}` : '已处理';
  }

  /** Resolved view summary; submitted requests always show the fixed server-safe summary, never account/hint/secret. */
  public static resolveCredentialSummary(request: CredentialRequestView): string {
    if (request.status === 'submitted') {
      return CREDENTIAL_SAVED_SUMMARY;
    }
    if (typeof request.resolvedSummary === 'string' && request.resolvedSummary.trim().length > 0) {
      return request.resolvedSummary.trim();
    }
    if (CredentialProtocol.isCredentialRequestPending(request)) {
      return '';
    }
    if (typeof request.reason === 'string' && request.reason.trim().length > 0) {
      return request.reason.trim();
    }
    return '已处理';
  }

  public static credentialGrantScopeLabel(scope: string | null | undefined): string {
    if (scope === 'once') {
      return '仅本次';
    }
    if (scope === 'always') {
      return '永久允许';
    }
    return '';
  }

  /** Scope choices on a credential-use approval: only explicit standing allows 永久允许 (fail closed). */
  public static credentialApprovalScopes(approval: ApprovalItem): Array<string> {
    const credentialUse: boolean = approval.credentialUse === true;
    const credentialWrite: boolean = approval.credentialWrite === true;
    const credentialException: boolean = approval.credentialException === true;
    const onceOnly: Array<string> = ['once'];
    const both: Array<string> = ['once', 'always'];
    if (!credentialUse && !credentialWrite && !credentialException) {
      return [];
    }
    if (credentialWrite || credentialException) {
      return onceOnly;
    }
    return approval.standing === true ? both : onceOnly;
  }

  public static collectPendingForConversation(
    requests: Array<CredentialRequestView>,
    conversationId: string,
    mainConversationId: string,
    hiddenIds?: Set<string>
  ): Array<CredentialRequestView> {
    const out: Array<CredentialRequestView> = [];
    if (conversationId.length === 0) {
      return out;
    }
    const seen: Set<string> = new Set<string>();
    for (let i: number = 0; i < requests.length; i++) {
      const request: CredentialRequestView = requests[i];
      if (!CredentialProtocol.isCredentialRequestPending(request) || seen.has(request.id)) {
        continue;
      }
      if (hiddenIds !== undefined && hiddenIds.has(request.id)) {
        continue;
      }
      const conv: string = typeof request.conversationId === 'string' ? request.conversationId : '';
      const isMainView: boolean = conversationId === 'main' ||
        (mainConversationId.length > 0 && conversationId === mainConversationId);
      const matches: boolean = isMainView
        ? (conv === 'main' || conv === conversationId || (mainConversationId.length > 0 && conv === mainConversationId))
        : conv === conversationId;
      if (!matches) {
        continue;
      }
      seen.add(request.id);
      out.push(request);
    }
    return out;
  }

  /** Removes any accidental echo of a submitted secret from text before showing it or rethrowing. */
  public static scrubSecretFromText(text: string, secret: string): string {
    if (typeof text !== 'string' || text.length === 0 || typeof secret !== 'string' || secret.length === 0) {
      return typeof text === 'string' ? text : '';
    }
    let result: string = '';
    let cursor: number = 0;
    let found: number = text.indexOf(secret, cursor);
    if (found < 0) {
      return text;
    }
    while (found >= 0) {
      result += text.substring(cursor, found);
      result += CREDENTIAL_MASK;
      cursor = found + secret.length;
      found = text.indexOf(secret, cursor);
    }
    result += text.substring(cursor);
    return result;
  }
}
