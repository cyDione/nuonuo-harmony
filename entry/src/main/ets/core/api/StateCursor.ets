import { SseControlPayload } from './Models';

/**
 * Parsed `<bootId>:<seq>` SSE epoch cursor (Protocol 2.0 EventHub).
 */
export interface ParsedEventCursor {
  bootId: string;
  seq: number;
}

/**
 * Pure cursor parsing/merging helpers shared by NuonuoClient (Last-Event-ID)
 * and StoreHub (/v1/state reconciliation).
 */
export class StateCursor {
  public static parse(raw: string): ParsedEventCursor | null {
    if (raw.length === 0) {
      return null;
    }
    const trimmed: string = raw.trim();
    if (trimmed.length === 0) {
      return null;
    }
    const match: RegExpExecArray | null = /^([^:\s]+):(\d+)$/.exec(trimmed);
    if (match === null) {
      return null;
    }
    const seq: number = Number(match[2]);
    if (!Number.isFinite(seq) || Math.floor(seq) !== seq || seq < 0 || seq > 9007199254740991) {
      return null;
    }
    const parsed: ParsedEventCursor = {
      bootId: match[1],
      seq: seq
    };
    return parsed;
  }

  public static isValid(raw: string): boolean {
    return StateCursor.parse(raw) !== null;
  }

  /**
   * Never regresses the cursor within the same boot epoch; accepts a newer seq or a new bootId.
   */
  public static merge(current: string, candidate: string): string {
    const trimmedCandidate: string = candidate.trim();
    const cand: ParsedEventCursor | null = StateCursor.parse(trimmedCandidate);
    if (cand === null) {
      return current;
    }
    const cur: ParsedEventCursor | null = StateCursor.parse(current);
    if (cur === null) {
      return trimmedCandidate;
    }
    if (cur.bootId !== cand.bootId) {
      return trimmedCandidate;
    }
    return cand.seq >= cur.seq ? trimmedCandidate : current;
  }

  public static parseControlPayload(data: string): SseControlPayload | null {
    try {
      const parsed: SseControlPayload = JSON.parse(data) as SseControlPayload;
      return parsed;
    } catch (error) {
      return null;
    }
  }

  public static extractControlCursor(data: string): string {
    const payload: SseControlPayload | null = StateCursor.parseControlPayload(data);
    if (payload === null || typeof payload.cursor !== 'string') {
      return '';
    }
    return StateCursor.isValid(payload.cursor) ? payload.cursor.trim() : '';
  }
}

/**
 * Deterministic SSE cursor + /v1/state reconciliation state machine.
 * Guarantees:
 * - initial `ready(replayed:false)` and `reset` trigger a snapshot fetch;
 * - a `reset` + `ready(replayed:false)` pair triggers only ONE snapshot fetch;
 * - clean short-drop reconnect `ready(replayed:true)` skips the snapshot fetch;
 * - snapshot cursor merges never regress within a boot epoch.
 */
export class StateResyncTracker {
  public lastCursor: string = '';
  public bootId: string = '';
  private needsStateSync: boolean = false;
  private reconciledCursor: string = '';
  private reconcileSeq: number = 0;
  private reconciling: boolean = false;

  public reset(): void {
    this.lastCursor = '';
    this.bootId = '';
    this.needsStateSync = false;
    this.reconciledCursor = '';
    this.reconcileSeq += 1;
    this.reconciling = false;
  }

  public noteEventId(id: string): void {
    if (!StateCursor.isValid(id)) {
      return;
    }
    this.lastCursor = StateCursor.merge(this.lastCursor, id);
    const parsed: ParsedEventCursor | null = StateCursor.parse(this.lastCursor);
    if (parsed !== null) {
      this.bootId = parsed.bootId;
    }
  }

  public noteControlCursor(cursor: string): void {
    this.noteEventId(cursor);
  }

  public beginReset(cursor: string): string {
    this.noteControlCursor(cursor);
    this.needsStateSync = true;
    return this.lastCursor;
  }

  public startReconcile(triggerCursor: string): number {
    this.reconciledCursor = triggerCursor;
    this.needsStateSync = false;
    this.reconcileSeq += 1;
    this.reconciling = true;
    return this.reconcileSeq;
  }

  public isCurrentReconcile(token: number): boolean {
    return token === this.reconcileSeq;
  }

  public isReconciling(): boolean {
    return this.reconciling;
  }

  public cancelReconcile(token: number): void {
    if (token === this.reconcileSeq) {
      this.reconciling = false;
      this.reconciledCursor = '';
    }
  }

  public applySnapshotCursor(snapshotCursor: string): string {
    if (StateCursor.isValid(snapshotCursor)) {
      this.lastCursor = StateCursor.merge(this.lastCursor, snapshotCursor);
      const parsed: ParsedEventCursor | null = StateCursor.parse(this.lastCursor);
      if (parsed !== null) {
        this.bootId = parsed.bootId;
      }
    }
    return this.lastCursor;
  }

  public finishReconcile(token: number, snapshotCursor: string): boolean {
    if (token !== this.reconcileSeq) {
      return false;
    }
    this.reconciling = false;
    this.applySnapshotCursor(snapshotCursor);
    return true;
  }

  public markDirectSnapshot(snapshotCursor: string): void {
    this.applySnapshotCursor(snapshotCursor);
    this.reconciledCursor = this.lastCursor;
    this.needsStateSync = false;
    this.reconcileSeq += 1;
    this.reconciling = false;
  }

  public shouldReconcileOnReady(readyCursor: string, replayed: boolean): boolean {
    this.noteControlCursor(readyCursor);
    if (!replayed || this.needsStateSync) {
      if (!this.needsStateSync && this.reconciledCursor.length > 0 && this.reconciledCursor === this.lastCursor) {
        this.reconciledCursor = '';
        return false;
      }
      return true;
    }
    this.reconciledCursor = '';
    return false;
  }

  public getNeedsStateSync(): boolean {
    return this.needsStateSync;
  }

  public getReconciledCursor(): string {
    return this.reconciledCursor;
  }
}
