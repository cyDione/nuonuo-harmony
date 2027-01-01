import { describe, expect, it } from '@ohos/hypium';
import { buildSseHeaders } from '../../../main/ets/core/api/NuonuoClient';
import { StateCursor, StateResyncTracker } from '../../../main/ets/core/api/StateCursor';

export default function stateSecurityTest(): void {
  describe('StateSecurity', () => {
    it('NNA-SEC-01 SSE headers keep bearer token in Authorization and resume only via Last-Event-ID', 0, () => {
      const headers: Record<string, string> = buildSseHeaders('nna_memory_only', 'b1b2c3d4:10');
      expect(headers['Authorization']).assertEqual('Bearer nna_memory_only');
      expect(headers['Last-Event-ID']).assertEqual('b1b2c3d4:10');
      expect(headers['Accept']).assertEqual('text/event-stream');
      expect(headers['Cache-Control']).assertEqual('no-cache');

      const keys: Array<string> = Object.keys(headers);
      expect(keys.length).assertEqual(4);
      expect(keys.indexOf('Authorization') >= 0).assertTrue();
      expect(keys.indexOf('Last-Event-ID') >= 0).assertTrue();
      expect(keys.indexOf('access_token') >= 0).assertFalse();
      expect(keys.indexOf('refreshToken') >= 0).assertFalse();
      expect(keys.indexOf('ticket') >= 0).assertFalse();

      // No cursor -> no Last-Event-ID header
      const initial: Record<string, string> = buildSseHeaders('nna_memory_only');
      const initialKeys: Array<string> = Object.keys(initial);
      expect(initialKeys.length).assertEqual(3);
      expect(initialKeys.indexOf('Last-Event-ID') < 0).assertTrue();

      // Cursor tracker accepts only `<bootId>:<seq>` and ignores raw token strings
      const tracker: StateResyncTracker = new StateResyncTracker();
      tracker.noteEventId('nna_secret_token');
      expect(tracker.lastCursor).assertEqual('');
      tracker.noteEventId('boot:1');
      expect(tracker.lastCursor).assertEqual('boot:1');
    });

    it('NNA-SEC-02 cursor validation hardens malformed SSE/control payloads', 0, () => {
      expect(StateCursor.isValid('')).assertFalse();
      expect(StateCursor.isValid(':1')).assertFalse();
      expect(StateCursor.isValid('boot:')).assertFalse();
      expect(StateCursor.isValid('boot:1.5')).assertFalse();
      expect(StateCursor.isValid('boot: 1')).assertFalse();
      expect(StateCursor.isValid('boot:1 ')).assertTrue();
      expect(StateCursor.merge('boot:10', 'boot:not-a-seq')).assertEqual('boot:10');

      expect(StateCursor.parseControlPayload('not-json') === null).assertTrue();
      expect(StateCursor.extractControlCursor('{"cursor":"boot:12"}')).assertEqual('boot:12');
      expect(StateCursor.extractControlCursor('{"cursor":"bad cursor"}')).assertEqual('');
      expect(StateCursor.extractControlCursor('{"cursor":123}')).assertEqual('');
      expect(StateCursor.extractControlCursor('')).assertEqual('');

      const tracker: StateResyncTracker = new StateResyncTracker();
      tracker.noteControlCursor('b1b2c3d4:3');
      tracker.reset();
      expect(tracker.lastCursor).assertEqual('');
      expect(tracker.bootId).assertEqual('');
      expect(tracker.getReconciledCursor()).assertEqual('');
      expect(tracker.getNeedsStateSync()).assertFalse();
    });

    it('NNA-SEC-05 snapshot reconciliation only stores validated cursor/boot metadata', 0, () => {
      const tracker: StateResyncTracker = new StateResyncTracker();
      tracker.noteEventId('boot:7');
      const token: number = tracker.startReconcile(tracker.lastCursor);
      expect(tracker.finishReconcile(token, '{"accessToken":"nna_leak"}')).assertTrue();
      expect(tracker.lastCursor).assertEqual('boot:7');
      expect(tracker.bootId).assertEqual('boot');
      expect(tracker.finishReconcile(token, 'boot:8')).assertTrue();
      expect(tracker.lastCursor).assertEqual('boot:8');
      expect(tracker.bootId).assertEqual('boot');
    });
  });
}
