import { ApprovalItem, AuditEntry, GrantItem } from '../api/Models';
import { NuonuoClient } from '../api/NuonuoClient';

/**
 * High-risk approval, standing grant, and security audit store.
 * Physical safety isolation: consumed strictly by hardcoded PaymentTicketCard & Permissions page,
 * never via generic Nuonuo Surface v1 cards.
 */
@ObservedV2
export class ApprovalStore {
  @Trace public approvals: Array<ApprovalItem> = [];
  @Trace public grants: Array<GrantItem> = [];
  @Trace public auditEntries: Array<AuditEntry> = [];
  @Trace public pendingCount: number = 0;
  @Trace public submittingId: string = '';
  @Trace public loading: boolean = false;

  private readonly client: NuonuoClient;
  private onCountChangeCb: ((count: number) => void) | null = null;

  constructor(client: NuonuoClient) {
    this.client = client;
  }

  public setOnCountChange(cb: (count: number) => void): void {
    this.onCountChangeCb = cb;
  }

  public clear(): void {
    this.approvals = [];
    this.grants = [];
    this.auditEntries = [];
    this.submittingId = '';
    this.syncCount();
  }

  public async refreshApprovals(): Promise<void> {
    this.loading = true;
    try {
      const items: Array<ApprovalItem> = await this.client.fetchApprovals();
      this.approvals = items;
      this.syncCount();
    } finally {
      this.loading = false;
    }
  }

  /**
   * Replaces the pending approval queue from a `GET /v1/state` snapshot.
   * High-risk tickets remain rendered exclusively by hardcoded PaymentTicketCard.
   */
  public applyPendingSnapshot(pending: Array<ApprovalItem>): void {
    this.approvals = pending.slice();
    this.syncCount();
  }

  public async refreshGrants(): Promise<void> {
    this.grants = await this.client.fetchGrants();
  }

  public async refreshAudit(limit: number = 100): Promise<void> {
    this.auditEntries = await this.client.fetchAudit(limit);
  }

  public handleSseApproval(op: string, approval?: ApprovalItem, resolvedId?: string): void {
    if (op === 'requested' && approval !== undefined) {
      const next: Array<ApprovalItem> = [];
      let updated: boolean = false;
      for (let i: number = 0; i < this.approvals.length; i++) {
        if (this.approvals[i].id === approval.id) {
          next.push(approval);
          updated = true;
        } else {
          next.push(this.approvals[i]);
        }
      }
      if (!updated) {
        next.unshift(approval);
      }
      this.approvals = next;
      this.syncCount();
      return;
    }
    if (op === 'resolved' && resolvedId !== undefined && resolvedId.length > 0) {
      this.removeLocalApproval(resolvedId);
    }
  }

  /**
   * Strictly follows Nuonuo server 2-tier / 3-tier approval semantics:
   * - Reject: { approve: false }
   * - Single-use / payment / destructive: { approve: true, scope: 'once' } (or omitted)
   * - Standing-capable: 'once' | 'task' | 'always' (non-admin capped to 'task')
   */
  public async submitDecision(
    approvalId: string,
    approve: boolean,
    scope: string | undefined,
    isAdmin: boolean,
    note?: string
  ): Promise<void> {
    if (this.submittingId === approvalId) {
      return;
    }
    this.submittingId = approvalId;
    try {
      let effectiveScope: string | undefined = undefined;
      if (approve && scope !== undefined && scope.length > 0) {
        if (scope === 'always' && !isAdmin) {
          effectiveScope = 'task';
        } else {
          effectiveScope = scope;
        }
      }
      await this.client.submitApproval(approvalId, approve, effectiveScope, note);
      this.removeLocalApproval(approvalId);
      if (approve && (effectiveScope === 'task' || effectiveScope === 'always')) {
        this.refreshGrants().catch(() => {});
      }
    } finally {
      if (this.submittingId === approvalId) {
        this.submittingId = '';
      }
    }
  }

  public async revokeGrant(grantId: string): Promise<void> {
    await this.client.revokeGrant(grantId);
    const next: Array<GrantItem> = [];
    for (let i: number = 0; i < this.grants.length; i++) {
      if (this.grants[i].id !== grantId) {
        next.push(this.grants[i]);
      }
    }
    this.grants = next;
  }

  public getApprovalForTicket(ticketId: string): ApprovalItem | null {
    for (let i: number = 0; i < this.approvals.length; i++) {
      if (this.approvals[i].ticketId === ticketId) {
        return this.approvals[i];
      }
    }
    return null;
  }

  private removeLocalApproval(approvalId: string): void {
    const next: Array<ApprovalItem> = [];
    for (let i: number = 0; i < this.approvals.length; i++) {
      if (this.approvals[i].id !== approvalId) {
        next.push(this.approvals[i]);
      }
    }
    this.approvals = next;
    this.syncCount();
  }

  private syncCount(): void {
    this.pendingCount = this.approvals.length;
    if (this.onCountChangeCb !== null) {
      this.onCountChangeCb(this.pendingCount);
    }
  }
}
