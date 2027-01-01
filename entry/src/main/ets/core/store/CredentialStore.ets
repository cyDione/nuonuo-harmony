import { CredentialProtocol } from '../api/CredentialProtocol';
import {
  CredentialRequestSubmitResponse,
  CredentialRequestView,
  CredentialSubmitPayload,
  StateSnapshot,
  TicketItem
} from '../api/Models';
import { NuonuoApiError, NuonuoClient } from '../api/NuonuoClient';

/**
 * Pure ArkUI V2 store for secure credential input cards (`credentials.v1`).
 * Security: secrets are accepted only as transient method arguments, forwarded directly to the client,
 * and never stored in observable state, persisted, or logged.
 */
@ObservedV2
export class CredentialStore {
  @Trace public requests: Array<CredentialRequestView> = [];
  @Trace public featureEnabled: boolean = false;
  @Trace public loading: boolean = false;
  @Trace public submittingId: string = '';
  @Trace public cancellingId: string = '';

  private readonly client: NuonuoClient;
  private onRequestChangedCb: ((request: CredentialRequestView) => void) | null = null;
  private refreshInFlight: boolean = false;
  private refreshQueued: boolean = false;

  constructor(client: NuonuoClient) {
    this.client = client;
  }

  public setOnRequestChanged(cb: (request: CredentialRequestView) => void): void {
    this.onRequestChangedCb = cb;
  }

  /** Clears all credential request state (used on auth loss / server switch / disconnect). */
  public clear(): void {
    this.requests = [];
    this.featureEnabled = false;
    this.loading = false;
    this.submittingId = '';
    this.cancellingId = '';
    this.refreshInFlight = false;
    this.refreshQueued = false;
  }

  /** Enables credential-card networking only when `hello.features` advertises `credentials.v1`. */
  public setFeatureEnabled(enabled: boolean): void {
    this.featureEnabled = enabled;
    if (!enabled) {
      this.requests = [];
    }
  }

  public findRequest(requestId: string): CredentialRequestView | null {
    for (let i: number = 0; i < this.requests.length; i++) {
      if (this.requests[i].id === requestId) {
        return this.requests[i];
      }
    }
    return null;
  }

  public getPendingForConversation(
    conversationId: string,
    mainConversationId: string = '',
    hiddenIds?: Set<string>
  ): Array<CredentialRequestView> {
    return CredentialProtocol.collectPendingForConversation(
      this.requests,
      conversationId,
      mainConversationId,
      hiddenIds
    );
  }

  public getPendingForTicket(ticketId: string): Array<CredentialRequestView> {
    const out: Array<CredentialRequestView> = [];
    if (ticketId.length === 0) {
      return out;
    }
    for (let i: number = 0; i < this.requests.length; i++) {
      const request: CredentialRequestView = this.requests[i];
      if (CredentialProtocol.isCredentialRequestPending(request) && request.ticketId === ticketId) {
        out.push(request);
      }
    }
    return out;
  }

  /**
   * Refreshes pending credential requests from `GET /v1/state`.
   * Skips networking entirely when the server does not advertise `credentials.v1`.
   */
  public async refreshPending(): Promise<void> {
    if (!this.featureEnabled) {
      return;
    }
    if (this.refreshInFlight) {
      this.refreshQueued = true;
      return;
    }
    this.refreshInFlight = true;
    this.loading = true;
    try {
      const snapshot: StateSnapshot = await this.client.fetchStateSnapshot();
      this.applySnapshotRequests(snapshot.pendingCredentialRequests);
    } finally {
      this.refreshInFlight = false;
      this.loading = false;
      if (this.refreshQueued) {
        this.refreshQueued = false;
        this.refreshPending().catch(() => {});
      }
    }
  }

  /**
   * Replaces pending credential requests from a `/v1/state` snapshot (`pendingCredentialRequests`).
   * Tolerates older servers that omit the field and is a no-op when `credentials.v1` is absent.
   */
  public applySnapshotRequests(rawList: Array<CredentialRequestView> | undefined): void {
    if (!this.featureEnabled) {
      return;
    }
    const normalized: Array<CredentialRequestView> = CredentialProtocol.normalizeCredentialRequests(rawList);
    const pending: Array<CredentialRequestView> = [];
    for (let i: number = 0; i < normalized.length; i++) {
      if (CredentialProtocol.isCredentialRequestPending(normalized[i])) {
        pending.push(normalized[i]);
      }
    }
    this.requests = pending;
    for (let i: number = 0; i < pending.length; i++) {
      this.notifyChanged(pending[i]);
    }
  }

  /** Ingests pending credential requests attached to a ticket (`TicketItem.credentialRequests`). */
  public ingestTicketRequests(ticket: TicketItem): void {
    if (!this.featureEnabled) {
      return;
    }
    const rawList: Array<CredentialRequestView> | undefined = ticket.credentialRequests;
    const normalized: Array<CredentialRequestView> = CredentialProtocol.normalizeCredentialRequests(rawList);
    for (let i: number = 0; i < normalized.length; i++) {
      this.upsertIncoming(normalized[i]);
    }
  }

  /** Ingests a credential request attached to a message (`ChatMessage.credentialRequest`). */
  public handleMessageRequest(request: CredentialRequestView | null | undefined): void {
    if (!this.featureEnabled) {
      return;
    }
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(request);
    if (normalized === null) {
      return;
    }
    this.upsertIncoming(normalized);
  }

  /**
   * Submits a secure credential input card via `POST /v1/credential-requests/:id/submit`.
   * The `secret` argument is never retained in any field of this store.
   */
  public async submitRequest(
    request: CredentialRequestView,
    secret: string,
    grant: string,
    account?: string
  ): Promise<CredentialRequestView> {
    if (!this.featureEnabled) {
      throw new Error('当前服务端不支持安全凭据卡片');
    }
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(request);
    if (normalized === null) {
      throw new Error('凭据请求无效');
    }
    if (!CredentialProtocol.isCredentialRequestPending(normalized)) {
      throw new Error('这个凭据请求已经处理过了');
    }
    if (normalized.canSubmit === false) {
      throw new Error('请在管理员设备填写此凭据');
    }
    if (secret.length === 0) {
      throw new Error('请填写密钥');
    }
    const payload: CredentialSubmitPayload = CredentialProtocol.buildSubmitPayload(normalized, secret, grant, account);
    this.submittingId = normalized.id;
    try {
      const response: CredentialRequestSubmitResponse = await this.client.submitCredentialRequest(normalized.id, payload);
      const updated: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(response.request);
      if (updated === null) {
        throw new Error('服务端返回了无效的凭据请求');
      }
      this.upsertIncoming(updated);
      return updated;
    } catch (err) {
      if (err instanceof NuonuoApiError) {
        const safeMessage: string = CredentialProtocol.scrubSecretFromText(err.message, secret);
        if (safeMessage !== err.message) {
          throw new NuonuoApiError(err.status, err.code, safeMessage);
        }
        throw err;
      }
      if (err instanceof Error) {
        const safeMessage: string = CredentialProtocol.scrubSecretFromText(err.message, secret);
        if (safeMessage !== err.message) {
          throw new Error(safeMessage);
        }
        throw err;
      }
      throw new Error('提交失败，请重试');
    } finally {
      if (this.submittingId === normalized.id) {
        this.submittingId = '';
      }
    }
  }

  /** Cancels a pending credential input card via `POST /v1/credential-requests/:id/cancel`. */
  public async cancelRequest(request: CredentialRequestView, reason?: string): Promise<CredentialRequestView> {
    if (!this.featureEnabled) {
      throw new Error('当前服务端不支持安全凭据卡片');
    }
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(request);
    if (normalized === null) {
      throw new Error('凭据请求无效');
    }
    if (!CredentialProtocol.isCredentialRequestPending(normalized)) {
      throw new Error('这个凭据请求已经处理过了');
    }
    if (normalized.canSubmit === false) {
      throw new Error('请在管理员设备填写此凭据');
    }
    this.cancellingId = normalized.id;
    try {
      const updated: CredentialRequestView = await this.client.cancelCredentialRequest(normalized.id, reason);
      this.upsertIncoming(updated);
      return updated;
    } finally {
      if (this.cancellingId === normalized.id) {
        this.cancellingId = '';
      }
    }
  }

  private upsertIncoming(incoming: CredentialRequestView): void {
    const merged: CredentialRequestView = this.mergeWithExisting(incoming);
    const next: Array<CredentialRequestView> = [];
    let replaced: boolean = false;
    for (let i: number = 0; i < this.requests.length; i++) {
      const existing: CredentialRequestView = this.requests[i];
      if (existing.id === merged.id) {
        replaced = true;
        if (CredentialProtocol.isCredentialRequestPending(merged)) {
          next.push(merged);
        }
      } else {
        next.push(existing);
      }
    }
    if (!replaced && CredentialProtocol.isCredentialRequestPending(merged)) {
      next.unshift(merged);
    }
    this.requests = next;
    this.notifyChanged(merged);
  }

  /**
   * SSE message frames are enriched for non-admin callers (`canSubmit: false`), while `/v1/state`
   * is caller-aware. Preserve admin-aware submittability and account preset from the state snapshot.
   */
  private mergeWithExisting(incoming: CredentialRequestView): CredentialRequestView {
    if (!CredentialProtocol.isCredentialRequestPending(incoming)) {
      return incoming;
    }
    const existing: CredentialRequestView | null = this.findRequest(incoming.id);
    if (existing === null || !CredentialProtocol.isCredentialRequestPending(existing)) {
      return incoming;
    }
    if (existing.canSubmit === true && incoming.canSubmit !== true) {
      const merged: CredentialRequestView = {
        id: incoming.id,
        conversationId: incoming.conversationId,
        ticketId: incoming.ticketId,
        sessionId: incoming.sessionId,
        title: incoming.title,
        reason: incoming.reason,
        target: incoming.target,
        accountPreset: existing.accountPreset !== undefined && existing.accountPreset !== null
          ? existing.accountPreset
          : incoming.accountPreset,
        status: incoming.status,
        grantScope: incoming.grantScope,
        credentialId: incoming.credentialId,
        resolvedSummary: incoming.resolvedSummary,
        decidedBy: incoming.decidedBy,
        createdAt: incoming.createdAt,
        resolvedAt: incoming.resolvedAt,
        canSubmit: true
      };
      return merged;
    }
    return incoming;
  }

  private notifyChanged(request: CredentialRequestView): void {
    if (this.onRequestChangedCb !== null) {
      this.onRequestChangedCb(request);
    }
  }
}
