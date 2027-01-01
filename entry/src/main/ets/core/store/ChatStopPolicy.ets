import { StopConversationResult } from '../api/Models';
import { NuonuoApiError } from '../api/NuonuoClient';

/**
 * Capability negotiation for `POST /v1/conversations/:id/stop` (`chat.stop` in hello.features).
 * Never checks server version numbers directly.
 */
export class ChatStopFeature {
  public static readonly NAME: string = 'chat.stop';

  public static isAdvertised(features: Array<string> | null | undefined): boolean {
    if (features === null || features === undefined || !Array.isArray(features)) {
      return false;
    }
    return features.indexOf(ChatStopFeature.NAME) >= 0;
  }
}

export interface ConversationStopDeps {
  hasChatStopFeature: () => boolean;
  stopConversation: (conversationId: string) => Promise<StopConversationResult>;
  stopTicket: (ticketId: string) => Promise<void>;
  listRunningTicketIds: (conversationId: string) => Array<string>;
}

export interface ConversationStopOutcome {
  ok: boolean;
  usedConversationStop: boolean;
  stoppedTicketIds: Array<string>;
  cancelledRouter: boolean;
  fellBackToTickets: boolean;
}

/**
 * Executes conversation-level stop when the server advertises `chat.stop`,
 * and degrades to per-ticket stop on legacy servers (or 404/405/501 mis-advertisement).
 */
export class ConversationStopCoordinator {
  private readonly deps: ConversationStopDeps;
  private running: boolean = false;

  constructor(deps: ConversationStopDeps) {
    this.deps = deps;
  }

  public isStopping(): boolean {
    return this.running;
  }

  public async stop(conversationId: string): Promise<ConversationStopOutcome | null> {
    if (this.running) {
      return null;
    }
    this.running = true;
    try {
      let attemptedConversationStop: boolean = false;
      if (this.deps.hasChatStopFeature()) {
        attemptedConversationStop = true;
        try {
          const res: StopConversationResult = await this.deps.stopConversation(conversationId);
          const outcome: ConversationStopOutcome = {
            ok: res.ok === true,
            usedConversationStop: true,
            stoppedTicketIds: res.stoppedTickets ?? [],
            cancelledRouter: res.cancelledRouter === true,
            fellBackToTickets: false
          };
          return outcome;
        } catch (err) {
          const unsupported: boolean = err instanceof NuonuoApiError &&
            (err.status === 404 || err.status === 405 || err.status === 501);
          if (!unsupported) {
            throw err as Error;
          }
        }
      }

      const ticketIds: Array<string> = this.deps.listRunningTicketIds(conversationId).slice();
      for (let i: number = 0; i < ticketIds.length; i++) {
        await this.deps.stopTicket(ticketIds[i]);
      }
      const fallback: ConversationStopOutcome = {
        ok: true,
        usedConversationStop: false,
        stoppedTicketIds: ticketIds,
        cancelledRouter: false,
        fellBackToTickets: attemptedConversationStop
      };
      return fallback;
    } finally {
      this.running = false;
    }
  }
}
