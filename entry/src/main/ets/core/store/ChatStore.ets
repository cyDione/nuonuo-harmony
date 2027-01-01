import {
  AttachmentItem,
  ChatMessage,
  ConversationItem,
  CredentialRequestView,
  MessageMeta,
  MessageTaskRef,
  NuonuoSurface,
  TranscribeResponse
} from '../api/Models';
import { CredentialProtocol } from '../api/CredentialProtocol';
import { NuonuoClient } from '../api/NuonuoClient';

const DELTA_FLUSH_MS: number = 24;

/**
 * Fine-grained ArkUI V2 observable chat message wrapper.
 * Streaming deltas and surface submissions only re-render the single mutated bubble.
 */
@ObservedV2
export class ObservableMessage {
  public readonly id: string;
  public readonly conversationId: string;
  public readonly role: string;
  public readonly createdAt: number;
  public readonly ticketId: string | null;
  public readonly triggerId: string | null;
  public readonly taskId: string | null;
  public clientId: string;

  @Trace public content: string;
  @Trace public attachments: Array<AttachmentItem>;
  @Trace public task: MessageTaskRef | null;
  @Trace public final: boolean;
  @Trace public recalled: boolean;
  @Trace public meta: MessageMeta | null;
  @Trace public surface: NuonuoSurface | null;
  @Trace public credentialRequest: CredentialRequestView | null;
  @Trace public streaming: boolean;
  @Trace public sendFailed: boolean;
  @Trace public errorText: string;

  constructor(msg: ChatMessage) {
    this.id = msg.id;
    this.conversationId = msg.conversationId;
    this.role = msg.role;
    this.createdAt = msg.createdAt;
    this.ticketId = msg.ticketId !== undefined ? msg.ticketId : null;
    this.triggerId = msg.triggerId !== undefined ? msg.triggerId : null;
    this.taskId = msg.taskId !== undefined ? msg.taskId : null;
    this.clientId = msg.clientId ?? '';

    const textBody: string = msg.content && msg.content.length > 0 ? msg.content : (msg.text ?? '');
    this.content = textBody;
    this.attachments = ObservableMessage.normalizeAttachments(msg);
    this.task = msg.task !== undefined ? msg.task : null;
    this.final = msg.final === true;
    this.recalled = msg.recalled === true || (msg.meta !== undefined && msg.meta.recalled === true);
    this.meta = msg.meta !== undefined ? msg.meta : null;
    this.surface = msg.surface !== undefined ? msg.surface : null;
    this.credentialRequest = CredentialProtocol.normalizeCredentialRequest(msg.credentialRequest);
    this.streaming = msg.streaming === true;
    this.sendFailed = msg.sendFailed === true;
    this.errorText = msg.errorText ?? '';
  }

  public applyServerUpdate(msg: ChatMessage): void {
    const textBody: string = msg.content && msg.content.length > 0 ? msg.content : (msg.text ?? '');
    this.content = textBody;
    this.attachments = ObservableMessage.normalizeAttachments(msg);
    this.task = msg.task !== undefined ? msg.task : null;
    this.final = msg.final === true;
    this.recalled = msg.recalled === true || (msg.meta !== undefined && msg.meta.recalled === true);
    this.meta = msg.meta !== undefined ? msg.meta : null;
    this.surface = msg.surface !== undefined ? msg.surface : null;
    this.credentialRequest = CredentialProtocol.normalizeCredentialRequest(msg.credentialRequest);
    this.streaming = false;
    this.sendFailed = false;
    this.errorText = '';
  }

  private static normalizeAttachments(msg: ChatMessage): Array<AttachmentItem> {
    const out: Array<AttachmentItem> = [];
    const seen: Set<string> = new Set<string>();
    const pushItem = (id: string, name: string, rawMime: string | undefined, size: number): void => {
      if (!id || id.length === 0 || seen.has(id)) {
        return;
      }
      seen.add(id);
      const safeMime: string = rawMime && rawMime.length > 0 && rawMime !== 'application/octet-stream'
        ? rawMime
        : ObservableMessage.inferMime(name);
      out.push({
        id: id,
        name: name,
        mime: safeMime,
        size: size >= 0 ? size : 0
      });
    };

    if (msg.attachments) {
      for (let i: number = 0; i < msg.attachments.length; i++) {
        const a: AttachmentItem = msg.attachments[i];
        pushItem(a.id, a.name, a.mime, a.size);
      }
    }
    if (msg.meta && msg.meta.attachments) {
      for (let i: number = 0; i < msg.meta.attachments.length; i++) {
        const a: AttachmentItem = msg.meta.attachments[i];
        pushItem(a.id, a.name, a.mime, a.size);
      }
    }
    if (msg.meta && msg.meta.result && msg.meta.result.files) {
      const files = msg.meta.result.files;
      for (let i: number = 0; i < files.length; i++) {
        const f = files[i];
        pushItem(f.id, f.name, f.mime, f.size);
      }
    }
    return out;
  }

  private static inferMime(fileName: string): string {
    const lower: string = (fileName || '').toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.md') || lower.endsWith('.markdown')) return 'text/markdown';
    if (lower.endsWith('.txt') || lower.endsWith('.log')) return 'text/plain';
    if (lower.endsWith('.json')) return 'application/json';
    if (lower.endsWith('.csv') || lower.endsWith('.tsv')) return 'text/csv';
    if (lower.endsWith('.html') || lower.endsWith('.htm')) return 'text/html';
    if (lower.endsWith('.zip')) return 'application/zip';
    return 'application/octet-stream';
  }
}

interface PendingDeltaEntry {
  conversationId: string;
  callId: string;
  text: string;
}

/**
 * Pure ArkUI V2 conversation & message store.
 * Supports bidirectional main chat + pushed side chat, 24ms streaming delta coalescing,
 * idempotent clientId messaging, ?after= foreground catch-up, and voice transcribe-to-send.
 */
@ObservedV2
export class ChatStore {
  @Trace public conversations: Array<ConversationItem> = [];
  @Trace public archivedConversations: Array<ConversationItem> = [];
  @Trace public activeConversationId: string = 'main';
  @Trace public activeMessages: Array<ObservableMessage> = [];

  @Trace public sideConversationId: string = '';
  @Trace public sideMessages: Array<ObservableMessage> = [];

  @Trace public isAssistantTyping: boolean = false;
  @Trace public isAssistantStreaming: boolean = false;
  @Trace public typingConversationId: string = '';
  @Trace public loadingMessages: boolean = false;
  @Trace public sendingMessage: boolean = false;
  @Trace public draftText: string = '';
  @Trace public pendingAttachments: Array<AttachmentItem> = [];

  private readonly client: NuonuoClient;
  private readonly messageCache: Map<string, Array<ObservableMessage>> = new Map<string, Array<ObservableMessage>>();
  private readonly pendingDeltas: Map<string, PendingDeltaEntry> = new Map<string, PendingDeltaEntry>();
  private deltaTimerId: number = -1;
  private onTypingChangeCb: ((typing: boolean) => void) | null = null;
  private onReplyOutcomeCb: ((kind: 'success' | 'error') => void) | null = null;
  private onCredentialRequestSeenCb: ((request: CredentialRequestView) => void) | null = null;

  constructor(client: NuonuoClient) {
    this.client = client;
  }

  public setOnTypingChange(cb: (typing: boolean) => void): void {
    this.onTypingChangeCb = cb;
  }

  public setOnReplyOutcome(cb: (kind: 'success' | 'error') => void): void {
    this.onReplyOutcomeCb = cb;
  }

  public setOnCredentialRequestSeen(cb: (request: CredentialRequestView) => void): void {
    this.onCredentialRequestSeenCb = cb;
  }

  public clear(): void {
    this.clearDeltaTimer();
    this.pendingDeltas.clear();
    this.messageCache.clear();
    this.conversations = [];
    this.archivedConversations = [];
    this.activeConversationId = 'main';
    this.activeMessages = [];
    this.sideConversationId = '';
    this.sideMessages = [];
    this.draftText = '';
    this.pendingAttachments = [];
    this.setTyping(false, '');
  }

  public getConversation(conversationId: string): ConversationItem | null {
    for (let i: number = 0; i < this.conversations.length; i++) {
      if (this.conversations[i].id === conversationId) {
        return this.conversations[i];
      }
    }
    return null;
  }

  public getMainConversation(): ConversationItem | null {
    for (let i: number = 0; i < this.conversations.length; i++) {
      if (this.conversations[i].main === true || this.conversations[i].id === 'main') {
        return this.conversations[i];
      }
    }
    return this.conversations.length > 0 ? this.conversations[0] : null;
  }

  public getSideConversations(): Array<ConversationItem> {
    const list: Array<ConversationItem> = [];
    for (let i: number = 0; i < this.conversations.length; i++) {
      const item: ConversationItem = this.conversations[i];
      if (item.main !== true && item.id !== 'main') {
        list.push(item);
      }
    }
    return list;
  }

  public async refreshConversations(includeArchived: boolean = false): Promise<void> {
    const items: Array<ConversationItem> = await this.client.fetchConversations(false);
    this.conversations = items;
    const mainConv: ConversationItem | null = this.getMainConversation();
    if (mainConv !== null && (this.activeConversationId === 'main' || this.activeConversationId.length === 0)) {
      this.activeConversationId = mainConv.id;
    }
    if (includeArchived) {
      this.archivedConversations = await this.client.fetchConversations(true);
    }
  }

  public async loadConversation(conversationId: string, asSideChat: boolean = false): Promise<void> {
    if (asSideChat) {
      this.sideConversationId = conversationId;
      const cached: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
      if (cached !== undefined) {
        this.sideMessages = cached.slice();
      } else {
        this.sideMessages = [];
      }
    } else {
      this.activeConversationId = conversationId;
      const cached: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
      if (cached !== undefined) {
        this.activeMessages = cached.slice();
      } else {
        this.activeMessages = [];
      }
    }

    this.loadingMessages = true;
    try {
      const fetched: Array<ChatMessage> = await this.client.fetchMessages(conversationId, '', 80);
      const wrapped: Array<ObservableMessage> = [];
      for (let i: number = 0; i < fetched.length; i++) {
        this.notifyCredentialRequestFromMessage(fetched[i]);
        wrapped.push(new ObservableMessage(fetched[i]));
      }
      this.messageCache.set(conversationId, wrapped);
      this.syncExposedList(conversationId);
      this.client.markConversationRead(conversationId).catch(() => {});
    } finally {
      this.loadingMessages = false;
    }
  }

  /**
   * Foreground delta recovery: pulls missed messages using ?after=<lastServerMessageId>.
   */
  public async catchUpConversation(conversationId: string, notifyNewAssistant: boolean = false): Promise<void> {
    if (conversationId.length === 0) {
      return;
    }
    const existing: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    const lastId: string = existing !== undefined ? ChatStore.findLastServerMessageId(existing) : '';
    const fetched: Array<ChatMessage> = await this.client.fetchMessages(conversationId, lastId, 80);
    if (fetched.length === 0) {
      return;
    }
    let receivedNewAssistant: boolean = false;
    for (let i: number = 0; i < fetched.length; i++) {
      const msg: ChatMessage = fetched[i];
      const existed: boolean = this.hasMessageId(conversationId, msg.id);
      if (msg.role === 'assistant' && !msg.recalled && !existed) {
        receivedNewAssistant = true;
      }
      this.upsertMessage(msg);
    }
    if (notifyNewAssistant && receivedNewAssistant) {
      this.removeStreamingDrafts(conversationId);
      this.setTyping(false, '');
      if (this.onReplyOutcomeCb !== null) {
        this.onReplyOutcomeCb('success');
      }
    }
  }

  public hasMessageId(conversationId: string, messageId: string): boolean {
    const list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    if (list === undefined) {
      return false;
    }
    for (let i: number = list.length - 1; i >= 0; i--) {
      if (list[i].id === messageId) {
        return true;
      }
    }
    return false;
  }

  public async sendMessage(
    conversationId: string,
    rawText: string,
    attachments?: Array<AttachmentItem>,
    replyToTicketId?: string
  ): Promise<ChatMessage | null> {
    const trimmed: string = rawText.trim();
    const attachList: Array<AttachmentItem> = attachments ? attachments.slice() : [];
    if (trimmed.length === 0 && attachList.length === 0) {
      return null;
    }
    const clientId: string = NuonuoClient.createClientId();
    const optimisticId: string = `local_${clientId}`;
    const optimistic: ChatMessage = {
      id: optimisticId,
      conversationId: conversationId,
      role: 'user',
      content: trimmed,
      createdAt: Date.now(),
      attachments: attachList,
      clientId: clientId,
      streaming: false,
      sendFailed: false
    };
    const optimisticNode: ObservableMessage = new ObservableMessage(optimistic);
    this.appendMessageNode(conversationId, optimisticNode);

    const attachIds: Array<string> = [];
    for (let i: number = 0; i < attachList.length; i++) {
      attachIds.push(attachList[i].id);
    }

    this.sendingMessage = true;
    this.setTyping(true, conversationId);
    try {
      const saved: ChatMessage = await this.client.sendMessage(
        conversationId,
        trimmed,
        clientId,
        attachIds.length > 0 ? attachIds : undefined,
        replyToTicketId
      );
      this.replaceOptimisticWithSaved(conversationId, optimisticId, saved);
      return saved;
    } catch (err) {
      optimisticNode.sendFailed = true;
      optimisticNode.errorText = err instanceof Error ? err.message : '发送失败，点击重试';
      this.setTyping(false, '');
      if (this.onReplyOutcomeCb !== null) {
        this.onReplyOutcomeCb('error');
      }
      throw err as Error;
    } finally {
      this.sendingMessage = false;
    }
  }

  public async retryFailedMessage(conversationId: string, localMessageId: string): Promise<void> {
    const list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    if (list === undefined) {
      return;
    }
    let target: ObservableMessage | null = null;
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id === localMessageId) {
        target = list[i];
        break;
      }
    }
    if (target === null) {
      return;
    }
    const stableClientId: string = target.clientId.length > 0
      ? target.clientId
      : NuonuoClient.createClientId();
    target.clientId = stableClientId;
    target.sendFailed = false;
    target.errorText = '';

    const attachIds: Array<string> = [];
    for (let i: number = 0; i < target.attachments.length; i++) {
      attachIds.push(target.attachments[i].id);
    }

    try {
      const saved: ChatMessage = await this.client.sendMessage(
        conversationId,
        target.content,
        stableClientId,
        attachIds.length > 0 ? attachIds : undefined
      );
      this.replaceOptimisticWithSaved(conversationId, localMessageId, saved);
      this.setTyping(true, conversationId);
    } catch (err) {
      target.sendFailed = true;
      target.errorText = err instanceof Error ? err.message : '重试失败';
      this.setTyping(false, '');
      if (this.onReplyOutcomeCb !== null) {
        this.onReplyOutcomeCb('error');
      }
      throw err as Error;
    }
  }

  /**
   * Long-press Mochi / voice key end-to-end flow:
   * Uploads noise-reduced WAV to POST /v1/transcribe and sends recognized text directly into chat.
   */
  public async transcribeAndSendVoice(
    wavBytes: Uint8Array,
    targetConversationId: string
  ): Promise<string> {
    const result: TranscribeResponse = await this.client.transcribeAudio(wavBytes, 'voice.wav');
    const recognized: string = (result.text ?? '').trim();
    if (recognized.length === 0) {
      return '';
    }
    await this.sendMessage(targetConversationId, recognized);
    return recognized;
  }

  public async createSideChat(title?: string): Promise<ConversationItem> {
    const created: ConversationItem = await this.client.createConversation(title);
    const next: Array<ConversationItem> = [created];
    for (let i: number = 0; i < this.conversations.length; i++) {
      if (this.conversations[i].id !== created.id) {
        next.push(this.conversations[i]);
      }
    }
    this.conversations = next;
    return created;
  }

  public async renameConversation(conversationId: string, title: string): Promise<void> {
    const updated: ConversationItem = await this.client.patchConversation(conversationId, { title: title.trim() });
    this.replaceConversationItem(updated);
  }

  public async togglePinConversation(conversationId: string, pinned: boolean): Promise<void> {
    const updated: ConversationItem = await this.client.patchConversation(conversationId, { pinned: pinned });
    this.replaceConversationItem(updated);
  }

  public async deleteConversation(conversationId: string): Promise<void> {
    await this.client.deleteConversation(conversationId);
    const next: Array<ConversationItem> = [];
    for (let i: number = 0; i < this.conversations.length; i++) {
      if (this.conversations[i].id !== conversationId) {
        next.push(this.conversations[i]);
      }
    }
    this.conversations = next;
    this.messageCache.delete(conversationId);
    if (this.sideConversationId === conversationId) {
      this.sideConversationId = '';
      this.sideMessages = [];
    }
  }

  public async recallMessage(conversationId: string, messageId: string): Promise<void> {
    await this.client.recallMessage(messageId);
    const list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    if (list !== undefined) {
      for (let i: number = 0; i < list.length; i++) {
        if (list[i].id === messageId) {
          list[i].recalled = true;
          break;
        }
      }
    }
  }

  public async regenerateMessage(conversationId: string, messageId: string): Promise<void> {
    await this.client.regenerateMessage(messageId);
    this.setTyping(true, conversationId);
  }

  public addPendingAttachment(item: AttachmentItem): void {
    const next: Array<AttachmentItem> = this.pendingAttachments.slice();
    next.push(item);
    this.pendingAttachments = next;
  }

  public removePendingAttachment(uploadId: string, discardRemote: boolean = true): void {
    const next: Array<AttachmentItem> = [];
    for (let i: number = 0; i < this.pendingAttachments.length; i++) {
      if (this.pendingAttachments[i].id !== uploadId) {
        next.push(this.pendingAttachments[i]);
      }
    }
    this.pendingAttachments = next;
    if (discardRemote) {
      this.client.discardUpload(uploadId).catch(() => {});
    }
  }

  public clearPendingAttachments(): void {
    this.pendingAttachments = [];
  }

  public isConversationTyping(conversationId: string): boolean {
    if (this.sendingMessage && conversationId === this.activeConversationId) {
      return true;
    }
    if (!this.isAssistantTyping) {
      return false;
    }
    return this.typingConversationId.length === 0 || this.typingConversationId === conversationId;
  }

  public clearTypingState(conversationId: string): void {
    this.clearDeltaTimer();
    if (conversationId.length > 0) {
      const toRemove: Array<string> = [];
      this.pendingDeltas.forEach((entry: PendingDeltaEntry, key: string) => {
        if (entry.conversationId === conversationId) {
          toRemove.push(key);
        }
      });
      for (let i: number = 0; i < toRemove.length; i++) {
        this.pendingDeltas.delete(toRemove[i]);
      }
      const list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
      if (list !== undefined) {
        let changed: boolean = false;
        const kept: Array<ObservableMessage> = [];
        for (let i: number = 0; i < list.length; i++) {
          const item: ObservableMessage = list[i];
          if (item.id.startsWith('stream_')) {
            if (item.content.trim().length === 0) {
              changed = true;
            } else {
              item.streaming = false;
              kept.push(item);
            }
          } else {
            kept.push(item);
          }
        }
        if (changed) {
          this.messageCache.set(conversationId, kept);
          this.syncExposedList(conversationId);
        }
      }
    } else {
      this.pendingDeltas.clear();
    }
    this.setTyping(false, '');
  }

  // ── SSE Handlers ───────────────────────────────────────────────────────────

  public handleSseReplyDelta(conversationId: string, callId: string, fullText: string): void {
    const key: string = `${conversationId}:${callId}`;
    this.pendingDeltas.set(key, {
      conversationId: conversationId,
      callId: callId,
      text: fullText
    });
    if (this.deltaTimerId < 0) {
      this.deltaTimerId = setTimeout(() => {
        this.deltaTimerId = -1;
        this.flushPendingDeltas();
      }, DELTA_FLUSH_MS);
    }
  }

  public handleSseMessage(conversationId: string, messageId: string, embedded?: ChatMessage): void {
    if (embedded !== undefined) {
      const isNewAssistant: boolean = embedded.role === 'assistant' && !embedded.recalled &&
        !this.hasMessageId(conversationId, embedded.id);
      const wasActiveReply: boolean = embedded.role === 'assistant' && !embedded.recalled &&
        (this.isAssistantTyping || this.isAssistantStreaming);
      this.removeStreamingDrafts(conversationId);
      this.upsertMessage(embedded);
      if (embedded.role === 'assistant') {
        this.setTyping(false, '');
        if ((wasActiveReply || isNewAssistant) && this.onReplyOutcomeCb !== null) {
          this.onReplyOutcomeCb('success');
        }
      }
      return;
    }
    if (conversationId === this.activeConversationId || conversationId === this.sideConversationId) {
      this.catchUpConversation(conversationId, true).catch(() => {});
    }
  }

  /**
   * Applies the authoritative router state from a `GET /v1/state` snapshot.
   * Idle snapshots also drop stale streaming drafts left over from missed SSE events.
   */
  public applyRouterSnapshotState(state: string): void {
    this.handleSseSessionState('router', state);
    const busy: boolean = state === 'running' || state === 'thinking' || state === 'streaming';
    if (!busy) {
      this.clearDeltaTimer();
      this.pendingDeltas.clear();
      this.removeStreamingDrafts(this.activeConversationId);
      if (this.sideConversationId.length > 0) {
        this.removeStreamingDrafts(this.sideConversationId);
      }
    }
  }

  public handleSseSessionState(role: string, state: string): void {
    if (role !== 'router') {
      return;
    }
    if (state === 'streaming') {
      this.isAssistantStreaming = true;
    }
    const busy: boolean = state === 'running' || state === 'thinking' || state === 'streaming';
    const targetConvId: string = this.typingConversationId.length > 0
      ? this.typingConversationId
      : (this.sideConversationId.length > 0 ? this.sideConversationId : this.activeConversationId);
    this.setTyping(busy, busy ? targetConvId : '');
  }

  public applySubmittedSurface(surfaceId: string, updatedSurface: NuonuoSurface): void {
    this.messageCache.forEach((list: Array<ObservableMessage>) => {
      for (let i: number = 0; i < list.length; i++) {
        const current: NuonuoSurface | null = list[i].surface;
        if (current !== null && current.surfaceId === surfaceId) {
          list[i].surface = updatedSurface;
        }
      }
    });
  }

  /** Propagates a resolved/updated credential request to every message bubble carrying that request. */
  public applyCredentialRequestUpdate(request: CredentialRequestView): void {
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(request);
    if (normalized === null) {
      return;
    }
    this.messageCache.forEach((list: Array<ObservableMessage>) => {
      for (let i: number = 0; i < list.length; i++) {
        const current: CredentialRequestView | null = list[i].credentialRequest;
        if (current !== null && current.id === normalized.id) {
          list[i].credentialRequest = normalized;
        }
      }
    });
  }

  // ── Internal Helpers ───────────────────────────────────────────────────────

  private flushPendingDeltas(): void {
    if (this.pendingDeltas.size === 0) {
      return;
    }
    const entries: Array<PendingDeltaEntry> = [];
    this.pendingDeltas.forEach((entry: PendingDeltaEntry) => {
      entries.push(entry);
    });
    this.pendingDeltas.clear();

    for (let i: number = 0; i < entries.length; i++) {
      const entry: PendingDeltaEntry = entries[i];
      const streamId: string = `stream_${entry.callId}`;
      const list: Array<ObservableMessage> = this.ensureList(entry.conversationId);
      let existing: ObservableMessage | null = null;
      for (let j: number = list.length - 1; j >= 0; j--) {
        if (list[j].id === streamId) {
          existing = list[j];
          break;
        }
      }
      if (existing !== null) {
        existing.content = entry.text;
        existing.streaming = true;
      } else {
        const draft: ChatMessage = {
          id: streamId,
          conversationId: entry.conversationId,
          role: 'assistant',
          content: entry.text,
          createdAt: Date.now(),
          streaming: true
        };
        list.push(new ObservableMessage(draft));
        this.syncExposedList(entry.conversationId);
      }
      this.isAssistantStreaming = true;
      this.setTyping(true, entry.conversationId);
    }
  }

  private removeStreamingDrafts(conversationId: string): void {
    const list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    if (list === undefined) {
      return;
    }
    let removed: boolean = false;
    const kept: Array<ObservableMessage> = [];
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id.startsWith('stream_')) {
        removed = true;
      } else {
        kept.push(list[i]);
      }
    }
    if (removed) {
      this.messageCache.set(conversationId, kept);
      this.syncExposedList(conversationId);
    }
  }

  private upsertMessage(msg: ChatMessage): void {
    const list: Array<ObservableMessage> = this.ensureList(msg.conversationId);
    this.notifyCredentialRequestFromMessage(msg);
    for (let i: number = list.length - 1; i >= 0; i--) {
      if (list[i].id === msg.id) {
        list[i].applyServerUpdate(msg);
        return;
      }
      if (msg.clientId && msg.clientId.length > 0 && list[i].clientId === msg.clientId) {
        list[i] = new ObservableMessage(msg);
        this.syncExposedList(msg.conversationId);
        return;
      }
    }
    list.push(new ObservableMessage(msg));
    this.syncExposedList(msg.conversationId);
  }

  private notifyCredentialRequestFromMessage(msg: ChatMessage): void {
    if (this.onCredentialRequestSeenCb === null) {
      return;
    }
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(msg.credentialRequest);
    if (normalized !== null) {
      this.onCredentialRequestSeenCb(normalized);
    }
  }

  private appendMessageNode(conversationId: string, node: ObservableMessage): void {
    const list: Array<ObservableMessage> = this.ensureList(conversationId);
    list.push(node);
    this.syncExposedList(conversationId);
  }

  private replaceOptimisticWithSaved(conversationId: string, optimisticId: string, saved: ChatMessage): void {
    const list: Array<ObservableMessage> = this.ensureList(conversationId);
    let alreadyHasSaved: boolean = false;
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id === saved.id) {
        list[i].applyServerUpdate(saved);
        alreadyHasSaved = true;
        break;
      }
    }
    const next: Array<ObservableMessage> = [];
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id === optimisticId) {
        if (!alreadyHasSaved) {
          next.push(new ObservableMessage(saved));
          alreadyHasSaved = true;
        }
      } else {
        next.push(list[i]);
      }
    }
    if (!alreadyHasSaved) {
      next.push(new ObservableMessage(saved));
    }
    this.messageCache.set(conversationId, next);
    this.syncExposedList(conversationId);
  }

  private replaceConversationItem(updated: ConversationItem): void {
    const next: Array<ConversationItem> = [];
    let found: boolean = false;
    for (let i: number = 0; i < this.conversations.length; i++) {
      if (this.conversations[i].id === updated.id) {
        next.push(updated);
        found = true;
      } else {
        next.push(this.conversations[i]);
      }
    }
    if (!found) {
      next.unshift(updated);
    }
    this.conversations = next;
  }

  private ensureList(conversationId: string): Array<ObservableMessage> {
    let list: Array<ObservableMessage> | undefined = this.messageCache.get(conversationId);
    if (list === undefined) {
      list = [];
      this.messageCache.set(conversationId, list);
    }
    return list;
  }

  private syncExposedList(conversationId: string): void {
    const list: Array<ObservableMessage> = this.ensureList(conversationId);
    if (conversationId === this.activeConversationId) {
      this.activeMessages = list.slice();
    }
    if (conversationId === this.sideConversationId) {
      this.sideMessages = list.slice();
    }
  }

  private setTyping(typing: boolean, conversationId: string): void {
    this.isAssistantTyping = typing;
    if (!typing) {
      this.isAssistantStreaming = false;
    }
    this.typingConversationId = typing ? conversationId : '';
    if (this.onTypingChangeCb !== null) {
      this.onTypingChangeCb(typing);
    }
  }

  private clearDeltaTimer(): void {
    if (this.deltaTimerId >= 0) {
      clearTimeout(this.deltaTimerId);
      this.deltaTimerId = -1;
    }
  }

  private static findLastServerMessageId(list: Array<ObservableMessage>): string {
    for (let i: number = list.length - 1; i >= 0; i--) {
      const id: string = list[i].id;
      if (!id.startsWith('local_') && !id.startsWith('stream_')) {
        return id;
      }
    }
    return '';
  }
}
