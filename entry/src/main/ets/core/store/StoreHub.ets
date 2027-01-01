import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ActivityTimeline } from '../api/ActivityTimeline';
import { FollowupAttentionHelper } from '../api/FollowupAttentionHelper';
import {
  ApprovalItem,
  AuthMethodsResponse,
  AuthTokenBundle,
  ChatMessage,
  ClientPrefsInfo,
  HelloResponse,
  MochiStatus,
  PersonaInfo,
  ServerProfile,
  SseFrame,
  SurfaceActionResponse,
  TicketItem,
  V1StateSnapshot,
  V1StateTicketSummary
} from '../api/Models';
import { NuonuoApiError, NuonuoClient, SseEventCallbacks, SseReadyInfo } from '../api/NuonuoClient';
import { StateCursor, StateResyncTracker } from '../api/StateCursor';
import { AssetVault, VaultReadOutcome } from '../auth/AssetVault';
import { PairUriParser, ParsedPairUri } from '../auth/PairUriParser';
import { ServerRegistry } from '../auth/ServerRegistry';
import { AudioAttachmentPlayer } from '../audio/AudioAttachmentPlayer';
import { TtsPlayer } from '../audio/TtsPlayer';
import { VoiceRecorder, VoiceRecordingResult } from '../audio/VoiceRecorder';
import { ApprovalStore } from './ApprovalStore';
import { ChatStore } from './ChatStore';
import { ChatStopFeature, ConversationStopCoordinator, ConversationStopOutcome } from './ChatStopPolicy';
import { CompanionStore, WorkerStreamPart } from './CompanionStore';
import { CredentialStore } from './CredentialStore';
import { SessionStore } from './SessionStore';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';

const DOMAIN: number = 0x0000;
const TAG: string = 'StoreHub';

interface SseApprovalPayload {
  op?: string;
  approval?: ApprovalItem;
  id?: string;
}

interface SseMessagePayload {
  type?: string;
  conversationId?: string;
  messageId?: string;
  message?: ChatMessage;
  callId?: string;
  text?: string;
  ticketId?: string;
  role?: string;
  state?: string;
  part?: WorkerStreamPart;
  keys?: Array<string>;
  patch?: ClientPrefsInfo;
  title?: string;
  body?: string;
  silent?: boolean;
}

/**
 * Single root coordinator wiring NuonuoClient, VoiceRecorder, TtsPlayer,
 * and the four pure ArkUI V2 stores (Session / Chat / Approval / Companion).
 */
export class StoreHub {
  private static instance: StoreHub | null = null;

  public readonly registry: ServerRegistry = new ServerRegistry();
  public readonly client: NuonuoClient = new NuonuoClient();
  public readonly recorder: VoiceRecorder = new VoiceRecorder();

  public readonly session: SessionStore;
  public readonly chat: ChatStore;
  public readonly approvals: ApprovalStore;
  public readonly companion: CompanionStore;
  public readonly credentials: CredentialStore;

  private bootstrapped: boolean = false;
  private bootstrapPromise: Promise<void> | null = null;
  private inForeground: boolean = true;
  private sseHasConnectedOnce: boolean = false;
  private readonly resync: StateResyncTracker = new StateResyncTracker();
  private readonly stopCoordinator: ConversationStopCoordinator;

  private constructor() {
    this.session = new SessionStore(this.registry, this.client);
    this.chat = new ChatStore(this.client);
    this.approvals = new ApprovalStore(this.client);
    this.companion = new CompanionStore(this.client);
    this.credentials = new CredentialStore(this.client);
    this.stopCoordinator = new ConversationStopCoordinator({
      hasChatStopFeature: () => this.session.hasFeature(ChatStopFeature.NAME),
      stopConversation: (conversationId: string) => this.client.stopConversation(conversationId),
      stopTicket: (ticketId: string) => this.client.stopTicket(ticketId),
      listRunningTicketIds: (conversationId: string) => {
        const mainId: string = this.session.getMainConversationId();
        const running: Array<TicketItem> = this.companion.getRunningTicketsForConversation(conversationId, mainId);
        const ids: Array<string> = [];
        for (let i: number = 0; i < running.length; i++) {
          ids.push(running[i].id);
        }
        return ids;
      }
    });

    this.client.setOnAuthLost(() => {
      this.handleAuthLost('当前登录会话已失效，请重新配对或登录');
    });

    this.approvals.setOnCountChange(() => {
      this.syncMochiSignals();
    });
    this.chat.setOnTypingChange(() => {
      this.syncMochiSignals();
    });
    this.chat.setOnReplyOutcome((kind: 'success' | 'error') => {
      this.session.triggerTransientMochiStatus(
        kind === 'error' ? MochiStatus.ERROR : MochiStatus.SUCCESS,
        kind === 'error' ? 2200 : 1800
      );
      if (kind === 'success' && this.inForeground) {
        NuonuoMotion.replyDelivered3dHaptic(this.session.reduceMotion);
      }
    });
    this.companion.setOnActiveWorkersChange(() => {
      this.syncMochiSignals();
    });
    this.companion.setOnTicketOutcome((kind: 'success' | 'error') => {
      this.session.triggerTransientMochiStatus(
        kind === 'error' ? MochiStatus.ERROR : MochiStatus.SUCCESS,
        kind === 'error' ? 2200 : 1800
      );
    });
    this.companion.setOnPersonaUpdated((p: PersonaInfo) => {
      this.session.syncAssistantName(p.name, p.color);
    });
    this.chat.setOnCredentialRequestSeen((request) => {
      this.credentials.handleMessageRequest(request);
    });
    this.credentials.setOnRequestChanged((request) => {
      this.chat.applyCredentialRequestUpdate(request);
    });
    this.companion.setOnTicketCredentialRequests((ticket) => {
      this.credentials.ingestTicketRequests(ticket);
    });
  }

  public static get(): StoreHub {
    if (StoreHub.instance === null) {
      StoreHub.instance = new StoreHub();
    }
    return StoreHub.instance;
  }

  public async bootstrap(context: common.Context): Promise<void> {
    if (this.bootstrapped) {
      return;
    }
    if (this.bootstrapPromise !== null) {
      return this.bootstrapPromise;
    }
    this.bootstrapPromise = this.runBootstrap(context);
    try {
      await this.bootstrapPromise;
      this.bootstrapped = true;
    } finally {
      this.bootstrapPromise = null;
    }
  }

  private async runBootstrap(context: common.Context): Promise<void> {
    await this.session.loadPersistedState(context);
    const active: ServerProfile | null = this.session.getActiveServer();
    if (active === null) {
      return;
    }
    this.client.configure(active.id, active.baseUrl);
    const vaultOutcome: VaultReadOutcome = await AssetVault.readRefreshTokenOutcome(active.id);
    if (vaultOutcome.status !== 'ok' || vaultOutcome.token.length === 0) {
      return;
    }
    await this.activateAuthenticatedSession();
  }

  // ── Pairing, Login & Server Management ─────────────────────────────────────

  public async probeServer(rawBaseUrl: string): Promise<AuthMethodsResponse> {
    return await this.client.fetchAuthMethods(rawBaseUrl);
  }

  public async pairWithCode(rawBaseUrl: string, rawCode: string, deviceName?: string): Promise<void> {
    const cleanUrl: string = PairUriParser.normalizeBaseUrl(rawBaseUrl);
    if (!PairUriParser.isValidServerUrl(cleanUrl)) {
      throw new Error('请输入有效的服务端地址（例如 http://192.168.1.10:7420）');
    }
    const cleanCode: string = PairUriParser.formatPairingCode(rawCode);
    if (cleanCode.length < 4) {
      throw new Error('请输入完整的配对码');
    }

    this.session.connecting = true;
    this.session.authError = '';
    try {
      const serverId: string = this.findOrCreateServerId(cleanUrl);
      const bundle: AuthTokenBundle = await this.client.exchangePairingCode(serverId, cleanUrl, cleanCode, deviceName);
      await this.completeServerConnection(serverId, cleanUrl, bundle);
    } finally {
      this.session.connecting = false;
    }
  }

  public async loginWithPassword(rawBaseUrl: string, password: string, deviceName?: string): Promise<void> {
    const cleanUrl: string = PairUriParser.normalizeBaseUrl(rawBaseUrl);
    if (!PairUriParser.isValidServerUrl(cleanUrl)) {
      throw new Error('请输入有效的服务端地址');
    }
    if (password.length === 0) {
      throw new Error('请输入 Owner 密码');
    }

    this.session.connecting = true;
    this.session.authError = '';
    try {
      const serverId: string = this.findOrCreateServerId(cleanUrl);
      const bundle: AuthTokenBundle = await this.client.loginWithPassword(serverId, cleanUrl, password, deviceName);
      await this.completeServerConnection(serverId, cleanUrl, bundle);
    } finally {
      this.session.connecting = false;
    }
  }

  public async switchServer(serverId: string): Promise<boolean> {
    this.sseHasConnectedOnce = false;
    this.resync.reset();
    this.client.stopEventsStream();
    this.client.clearInMemoryToken();
    this.resetDomainStores();
    await this.session.selectActiveServerId(serverId);

    const target: ServerProfile | null = this.session.getActiveServer();
    if (target === null) {
      this.session.markAuthLost('');
      return false;
    }
    this.client.configure(target.id, target.baseUrl);
    const outcome: VaultReadOutcome = await AssetVault.readRefreshTokenOutcome(target.id);
    if (outcome.status !== 'ok' || outcome.token.length === 0) {
      this.session.markAuthLost('该服务器尚未配对，请重新扫码或登录');
      return false;
    }
    return await this.activateAuthenticatedSession();
  }

  public async disconnectCurrentServer(removeProfile: boolean = false): Promise<void> {
    const currentId: string = this.session.activeServerId;
    this.sseHasConnectedOnce = false;
    this.resync.reset();
    await this.stopTts();
    await AudioAttachmentPlayer.get().stop();
    await this.cancelVoiceRecording();
    await this.client.logout();
    this.resetDomainStores();
    this.session.markAuthLost('');
    if (removeProfile && currentId.length > 0) {
      await this.session.removeServer(currentId);
    }
  }

  /**
   * Deletes a saved server connection history record and its hardware-backed refresh token.
   * Safely disconnects first if the deleted server is currently active.
   */
  public async deleteServerRecord(serverId: string): Promise<boolean> {
    if (!serverId || serverId.length === 0) {
      return false;
    }
    let label: string = '';
    for (let i: number = 0; i < this.session.servers.length; i++) {
      if (this.session.servers[i].id === serverId) {
        const srv: ServerProfile = this.session.servers[i];
        label = (srv.name || srv.hostLabel || srv.baseUrl).trim();
        break;
      }
    }
    const wasActive: boolean = this.session.activeServerId === serverId;
    if (wasActive && this.session.authenticated) {
      await this.disconnectCurrentServer(true);
    } else {
      await AssetVault.deleteRefreshToken(serverId);
      await this.session.removeServer(serverId);
    }
    this.session.showSnack(label.length > 0 ? `已删除记录 ${label}` : '已删除服务器记录', 'neutral');
    return wasActive;
  }

  public handleIncomingPairUri(rawUri: string): ParsedPairUri | null {
    const parsed: ParsedPairUri | null = PairUriParser.parse(rawUri);
    if (parsed !== null) {
      this.session.pendingPairUri = rawUri;
    }
    return parsed;
  }

  // ── Lifecycle: Foreground / Background ─────────────────────────────────────

  public onForeground(): void {
    this.inForeground = true;
    this.session.recomputeTheme();
    if (!this.session.authenticated) {
      return;
    }
    this.startSse();
    // Protocol 2.0 reconnect snapshot + after-cursor message catch-up (legacy servers fall back gracefully).
    this.reconcileStateDirect('foreground', true).catch(() => {});
  }

  private refreshAttentionCapabilities(): void {
    if (!this.session.hasScope('tasks:read')) {
      return;
    }
    if (this.session.hasFeature(FollowupAttentionHelper.FEATURE_ATTENTION)) {
      this.companion.refreshAttention().catch(() => {});
      this.companion.refreshDigest().catch(() => {});
    }
  }

  private refreshCredentialCapabilities(): void {
    if (this.session.hasCredentialsV1() && this.session.hasScope('chat')) {
      this.credentials.refreshPending().catch(() => {});
    }
  }

  public onBackground(): void {
    this.inForeground = false;
    this.cancelVoiceRecording().catch(() => {});
    this.client.stopEventsStream();
  }

  // ── Voice Recording (API 26 Noise-Reduced) & TTS ───────────────────────────

  public async startVoiceRecording(context: common.UIAbilityContext): Promise<void> {
    if (this.session.voiceRecording || this.session.voiceTranscribing) {
      return;
    }
    await this.stopTts();
    await AudioAttachmentPlayer.get().stop();
    this.session.setVoiceState(true, false, 0, 0, false);
    try {
      await this.recorder.start(context, (level: number, elapsedMs: number) => {
        if (this.session.voiceRecording) {
          this.session.voiceLevel = level;
          this.session.voiceElapsedMs = elapsedMs;
        }
      });
    } catch (err) {
      this.session.setVoiceState(false, false, 0, 0, false);
      const msg: string = err instanceof Error ? err.message : '无法启动录音';
      this.session.showSnack(msg, 'warning');
      throw err as Error;
    }
  }

  public setVoiceCancelArmed(armed: boolean): void {
    if (this.session.voiceRecording) {
      this.session.voiceCancelArmed = armed;
    }
  }

  public async cancelVoiceRecording(): Promise<void> {
    if (!this.session.voiceRecording && !this.recorder.isRecording()) {
      return;
    }
    await this.recorder.cancel();
    this.session.setVoiceState(false, false, 0, 0, false);
  }

  /**
   * Finishes noise-reduced recording, transcribes via POST /v1/transcribe,
   * and sends recognized speech directly to the target conversation (Main Chat or active Side Chat).
   */
  public async finishVoiceRecordingAndSend(targetConversationId: string): Promise<string> {
    if (!this.session.voiceRecording) {
      return '';
    }
    if (this.session.voiceCancelArmed) {
      await this.cancelVoiceRecording();
      this.session.showSnack('已取消语音发送', 'neutral');
      return '';
    }

    const result: VoiceRecordingResult = await this.recorder.stopAndBuildWav();
    if (result.durationMs < 350 || result.wavBytes.byteLength <= 44) {
      this.session.setVoiceState(false, false, 0, 0, false);
      this.session.showSnack('说话时间太短，请按住重试', 'neutral');
      return '';
    }

    this.session.setVoiceState(false, true, 0, result.durationMs, false);
    try {
      const convId: string = targetConversationId.length > 0
        ? targetConversationId
        : this.session.getMainConversationId();
      const text: string = await this.chat.transcribeAndSendVoice(result.wavBytes, convId);
      if (text.length === 0) {
        this.session.showSnack('未识别到清晰语音，请重试', 'warning');
      }
      return text;
    } catch (err) {
      this.session.triggerTransientMochiStatus(MochiStatus.ERROR, 2200);
      const msg: string = err instanceof NuonuoApiError && err.status === 409
        ? '服务端尚未配置语音转写模型，请在设置中配置后再试'
        : (err instanceof Error ? err.message : '语音识别失败');
      this.session.showSnack(msg, 'danger');
      return '';
    } finally {
      this.session.setVoiceState(false, false, 0, 0, false);
    }
  }

  public async playMessageTts(context: common.Context, messageId: string, textBody: string): Promise<void> {
    if (this.session.ttsPlayingMessageId === messageId) {
      await this.stopTts();
      return;
    }
    if (textBody.trim().length === 0) {
      return;
    }
    await AudioAttachmentPlayer.get().stop();
    try {
      const audioBuf: ArrayBuffer = await this.client.fetchSpeechAudio(textBody);
      await TtsPlayer.playAudioBuffer(context, messageId, audioBuf, () => {
        this.session.setTtsPlayingMessageId(TtsPlayer.getPlayingMessageId());
      });
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '语音朗读不可用';
      this.session.showSnack(msg, 'warning');
      this.session.setTtsPlayingMessageId('');
    }
  }

  public async stopTts(): Promise<void> {
    await TtsPlayer.stop();
    this.session.setTtsPlayingMessageId('');
  }

  // ── Conversation Universal Stop ────────────────────────────────────────────

  public isConversationBusy(conversationId: string): boolean {
    const mainId: string = this.session.getMainConversationId();
    const targetId: string = conversationId.length > 0 ? conversationId : mainId;
    if (this.chat.isConversationTyping(targetId)) {
      return true;
    }
    return this.companion.hasRunningTicketForConversation(targetId, mainId);
  }

  public async stopConversation(conversationId: string): Promise<void> {
    const mainId: string = this.session.getMainConversationId();
    const targetId: string = conversationId.length > 0 ? conversationId : mainId;
    if (this.stopCoordinator.isStopping()) {
      return;
    }
    this.chat.clearTypingState(targetId);
    try {
      const outcome: ConversationStopOutcome | null = await this.stopCoordinator.stop(targetId);
      if (outcome === null) {
        return;
      }
      if (outcome.usedConversationStop && !outcome.ok) {
        hilog.warn(DOMAIN, TAG, 'stopConversation returned ok=false');
      }
      this.companion.scheduleTicketsRefresh(60);
      if (this.companion.activeTicketDetailId.length > 0) {
        this.companion.scheduleTicketDetailRefresh(this.companion.activeTicketDetailId, 80);
      }
      this.session.showSnack('已停止', 'neutral');
    } catch (err) {
      const msg: string = err instanceof Error ? err.message : '停止失败';
      this.session.showSnack(msg, 'warning');
      this.companion.scheduleTicketsRefresh(100);
    }
  }

  // ── Nuonuo Surface v1 Action Submit ────────────────────────────────────────

  public async submitSurfaceAction(
    surfaceId: string,
    actionId: string,
    values: Record<string, Object | null>
  ): Promise<SurfaceActionResponse> {
    const res: SurfaceActionResponse = await this.client.submitSurfaceAction(surfaceId, actionId, values);
    if (res.surface !== undefined && res.surface !== null) {
      this.chat.applySubmittedSurface(surfaceId, res.surface);
      this.companion.applySubmittedSurface(surfaceId, res.surface);
    }
    return res;
  }

  // ── Internal Session & SSE Wiring ──────────────────────────────────────────

  private async completeServerConnection(
    serverId: string,
    cleanUrl: string,
    _bundle: AuthTokenBundle
  ): Promise<void> {
    const hostLabel: string = cleanUrl.replace(/^https?:\/\//i, '');
    const profile: ServerProfile = {
      id: serverId,
      name: hostLabel,
      hostLabel: hostLabel,
      baseUrl: cleanUrl,
      version: '',
      assistantName: '糯糯',
      assistantColor: '#C83B4E'
    };
    await this.session.upsertServer(profile, true);
    await this.activateAuthenticatedSession();
  }

  private async activateAuthenticatedSession(): Promise<boolean> {
    this.session.connecting = true;
    try {
      const hello: HelloResponse = await this.client.fetchHello();
      this.session.applyHello(hello);
      this.companion.setServerTimelineSupported(
        this.session.hasFeature(ActivityTimeline.SERVER_TIMELINE_FEATURE)
      );
      await this.hydrateInitialData(hello);
      if (this.inForeground) {
        this.startSse();
      }
      return true;
    } catch (err) {
      if (err instanceof NuonuoApiError && (err.status === 401 || err.status === 403)) {
        this.handleAuthLost(err.message);
      } else {
        this.session.online = false;
        this.session.authError = err instanceof Error ? err.message : '无法连接到服务端';
        hilog.warn(DOMAIN, TAG, 'Initial handshake failed');
      }
      return false;
    } finally {
      this.session.connecting = false;
    }
  }

  private async hydrateInitialData(hello: HelloResponse): Promise<void> {
    const mainId: string = hello.mainConversationId.length > 0 ? hello.mainConversationId : 'main';
    const tasks: Array<Promise<void>> = [
      this.session.syncServerClientPrefs(),
      this.reconcileStateDirect('login', false)
    ];

    const credentialFeature: boolean = this.session.hasCredentialsV1();
    this.credentials.setFeatureEnabled(credentialFeature);
    if (this.session.hasScope('chat')) {
      tasks.push(this.chat.refreshConversations().catch(() => {}));
      tasks.push(this.chat.loadConversation(mainId, false).catch(() => {}));
      if (!this.session.hasScope('tasks:read')) {
        tasks.push(this.companion.refreshPersona().catch(() => {}));
      }
    }
    if (this.session.hasScope('approvals')) {
      tasks.push(this.approvals.refreshApprovals().catch(() => {}));
    }
    if (this.session.hasScope('tasks:read')) {
      tasks.push(this.companion.refreshTickets().catch(() => {}));
      tasks.push(this.companion.refreshFeed().catch(() => {}));
      tasks.push(this.companion.refreshIdentity().catch(() => {}));
      if (this.session.hasFeature(FollowupAttentionHelper.FEATURE_ATTENTION)) {
        tasks.push(this.companion.refreshAttention().catch(() => {}));
        tasks.push(this.companion.refreshDigest().catch(() => {}));
      }
    }
    if (this.session.hasFeature(FollowupAttentionHelper.FEATURE_FOLLOWUP) && this.session.isAdmin()) {
      tasks.push(this.companion.refreshFollowupSettings().catch(() => {}));
    }
    await Promise.all(tasks);
  }

  private startSse(): void {
    const callbacks: SseEventCallbacks = {
      onReady: (info: SseReadyInfo) => {
        const isReconnect: boolean = this.sseHasConnectedOnce;
        this.sseHasConnectedOnce = true;
        this.session.online = true;
        this.session.recomputeMochiState();
        const needsReconcile: boolean = this.resync.shouldReconcileOnReady(info.cursor, info.replayed);
        if (needsReconcile) {
          this.reconcileStateFromServer('ready').catch(() => {});
        } else if (isReconnect && !this.resync.isReconciling() && this.session.authenticated) {
          // Clean short-drop replay (`replayed:true`) caught up via cursor; only pull missed messages after last id.
          this.catchUpConversationsViaAfterCursor();
        }
      },
      onFrame: (frame: SseFrame) => {
        this.dispatchSseFrame(frame);
      },
      onDisconnected: (fatalAuth: boolean) => {
        this.session.online = false;
        this.session.recomputeMochiState();
        if (fatalAuth) {
          this.handleAuthLost('认证凭据已失效，请重新配对或登录');
        }
      }
    };
    this.client.startEventsStream(callbacks);
  }

  private catchUpConversationsViaAfterCursor(): void {
    if (!this.session.hasScope('chat')) {
      return;
    }
    const activeConvId: string = this.chat.activeConversationId.length > 0
      ? this.chat.activeConversationId
      : this.session.getMainConversationId();
    this.chat.catchUpConversation(activeConvId).catch(() => {});
    if (this.chat.sideConversationId.length > 0) {
      this.chat.catchUpConversation(this.chat.sideConversationId).catch(() => {});
    }
  }

  /**
   * Login / foreground snapshot fetch (`GET /v1/state`). Gracefully degrades on legacy servers.
   */
  private async reconcileStateDirect(reason: string, triggerFollowUp: boolean): Promise<void> {
    if (!this.session.authenticated) {
      return;
    }
    const token: number = this.resync.startReconcile(this.resync.lastCursor);
    try {
      const snap: V1StateSnapshot = await this.client.fetchState();
      const snapCursor: string = typeof snap.cursor === 'string' ? snap.cursor : '';
      if (!this.resync.finishReconcile(token, snapCursor)) {
        return;
      }
      this.resync.markDirectSnapshot(snapCursor);
      this.client.applyStateCursor(snapCursor);
      this.applyStateSnapshot(snap);
      if (triggerFollowUp) {
        this.afterStateReconciled(true);
      }
    } catch (err) {
      this.resync.cancelReconcile(token);
      // Legacy servers without GET /v1/state keep the existing hydration / foreground catch-up path.
      hilog.warn(DOMAIN, TAG, 'state snapshot unavailable reason=%{public}s', reason);
      if (triggerFollowUp) {
        this.runLegacyForegroundCatchUp();
      }
    }
  }

  /**
   * SSE reset/ready triggered snapshot reconciliation with generation-token race protection.
   */
  private async reconcileStateFromServer(reason: string): Promise<void> {
    if (!this.session.authenticated) {
      return;
    }
    const token: number = this.resync.startReconcile(this.resync.lastCursor);
    try {
      const snap: V1StateSnapshot = await this.client.fetchState();
      const snapCursor: string = typeof snap.cursor === 'string' ? snap.cursor : '';
      if (!this.resync.finishReconcile(token, snapCursor)) {
        return;
      }
      this.client.applyStateCursor(snapCursor);
      this.applyStateSnapshot(snap);
      this.afterStateReconciled(false);
    } catch (err) {
      this.resync.cancelReconcile(token);
      hilog.warn(DOMAIN, TAG, 'state reconcile failed reason=%{public}s', reason);
    }
  }

  private applyStateSnapshot(snap: V1StateSnapshot): void {
    const routerState: string = snap.router !== undefined && snap.router !== null &&
      typeof snap.router.state === 'string' && snap.router.state.length > 0
      ? snap.router.state
      : 'idle';
    this.chat.applyRouterSnapshotState(routerState);
    const tickets: Array<V1StateTicketSummary> = Array.isArray(snap.activeTickets) ? snap.activeTickets : [];
    this.companion.applyStateSnapshot(tickets);
    if (this.session.hasScope('approvals') && Array.isArray(snap.pendingApprovals)) {
      this.approvals.applyPendingSnapshot(snap.pendingApprovals);
    }
    if (this.credentials.featureEnabled) {
      this.credentials.applySnapshotRequests(snap.pendingCredentialRequests);
    }
    this.syncMochiSignals();
  }

  private afterStateReconciled(fullTicketsRefresh: boolean): void {
    this.catchUpConversationsViaAfterCursor();
    this.refreshAttentionCapabilities();
    if (this.session.hasScope('tasks:read')) {
      if (fullTicketsRefresh) {
        this.companion.refreshTickets().catch(() => {});
      } else {
        this.companion.scheduleTicketsRefresh(60);
      }
      if (this.companion.activeTicketDetailId.length > 0) {
        this.companion.scheduleTicketDetailRefresh(this.companion.activeTicketDetailId, 60);
      }
    }
  }

  private runLegacyForegroundCatchUp(): void {
    this.catchUpConversationsViaAfterCursor();
    this.refreshAttentionCapabilities();
    this.refreshCredentialCapabilities();
    if (this.session.hasScope('approvals')) {
      this.approvals.refreshApprovals().catch(() => {});
    }
    if (this.session.hasScope('tasks:read')) {
      this.companion.refreshTickets().catch(() => {});
    }
  }

  private dispatchSseFrame(frame: SseFrame): void {
    const evt: string = frame.eventType;
    if (frame.id.length > 0) {
      this.resync.noteEventId(frame.id);
    }
    if (evt === 'reset') {
      let cursor: string = frame.id;
      if (cursor.length === 0) {
        cursor = StateCursor.extractControlCursor(frame.data);
      }
      this.resync.beginReset(cursor);
      this.reconcileStateFromServer('reset').catch(() => {});
      return;
    }
    if (evt === 'ready' || evt === 'ping') {
      return;
    }
    if (evt === 'approval') {
      try {
        const parsed: SseApprovalPayload = JSON.parse(frame.data) as SseApprovalPayload;
        if (typeof parsed.op === 'string') {
          this.approvals.handleSseApproval(parsed.op, parsed.approval, parsed.id);
          if (this.session.hasScope('tasks:read')) {
            this.companion.scheduleTicketsRefresh(140);
          }
        }
      } catch (err) {
        // Ignore malformed approval payload without tearing down SSE
      }
      return;
    }
    if (evt !== 'message') {
      // Forward compatibility redline: silently ignore unknown SSE event types
      return;
    }

    let payload: SseMessagePayload;
    try {
      payload = JSON.parse(frame.data) as SseMessagePayload;
    } catch (err) {
      return;
    }
    const kind: string = payload.type ?? '';
    switch (kind) {
      case 'message.created':
      case 'message.updated':
        if (typeof payload.conversationId === 'string' && typeof payload.messageId === 'string') {
          this.chat.handleSseMessage(payload.conversationId, payload.messageId, payload.message);
        }
        if (payload.message !== undefined && payload.message !== null) {
          this.credentials.handleMessageRequest(payload.message.credentialRequest);
        }
        break;
      case 'reply.delta':
        if (typeof payload.conversationId === 'string' && typeof payload.callId === 'string' &&
          typeof payload.text === 'string') {
          this.chat.handleSseReplyDelta(payload.conversationId, payload.callId, payload.text);
          if (this.inForeground && payload.text.length > 0) {
            NuonuoMotion.replyStreamHaptic(this.session.reduceMotion);
          }
        }
        break;
      case 'conversation.updated':
        this.chat.refreshConversations().catch(() => {});
        break;
      case 'session.state':
        if (typeof payload.role === 'string' && typeof payload.state === 'string') {
          this.chat.handleSseSessionState(payload.role, payload.state);
          if (payload.role !== 'router') {
            if (typeof payload.ticketId === 'string' && payload.ticketId.length > 0) {
              this.companion.handleWorkerSessionState(payload.ticketId, payload.state);
            }
            this.companion.scheduleTicketsRefresh(80);
          }
        }
        break;
      case 'worker.part':
        if (typeof payload.ticketId === 'string' && payload.ticketId.length > 0 &&
          payload.part !== undefined && payload.part !== null) {
          this.companion.handleWorkerPart(payload.ticketId, payload.part);
        }
        break;
      case 'ticket.updated':
      case 'ticket.step':
      case 'agent.step':
      case 'agent.tool':
        this.companion.scheduleTicketsRefresh(80);
        if (typeof payload.ticketId === 'string' && payload.ticketId.length > 0) {
          this.companion.scheduleTicketDetailRefresh(payload.ticketId, 80);
        } else if (this.companion.activeTicketDetailId.length > 0) {
          this.companion.scheduleTicketDetailRefresh(this.companion.activeTicketDetailId, 80);
        }
        break;
      case 'activity.updated':
        this.companion.refreshActivityEvents().catch(() => {});
        break;
      case 'feed.updated':
        this.companion.refreshFeed().catch(() => {});
        break;
      case 'goals.updated':
        this.companion.refreshGoals().catch(() => {});
        break;
      case 'ideas.updated':
        this.companion.refreshIdeas().catch(() => {});
        break;
      case 'persona.updated':
        this.companion.refreshPersona().catch(() => {});
        break;
      case 'skills.updated':
        this.companion.refreshSkills().catch(() => {});
        break;
      case 'prefs.updated':
        if (payload.patch !== undefined && payload.patch !== null) {
          this.session.applyRemoteClientPrefs(payload.patch).catch(() => {});
        }
        break;
      case 'settings.updated':
        if (Array.isArray(payload.keys)) {
          this.handleSettingsUpdatedKeys(payload.keys);
        }
        break;
      case 'pause.updated':
        // Forward-compatible: refresh attention overview + pending digest when the server advertises `attention`.
        this.refreshAttentionCapabilities();
        break;
      case 'notice':
        if (payload.silent !== true) {
          const text: string = (payload.title && payload.title.length > 0)
            ? payload.title
            : (payload.body ?? '');
          if (text.length > 0) {
            this.session.showSnack(text, 'neutral');
          }
        }
        break;
      default:
        // Silently ignore unknown future Protocol 2.0 event types
        break;
    }
  }

  private handleSettingsUpdatedKeys(keys: Array<string>): void {
    if (keys.indexOf('mood') >= 0) {
      this.companion.refreshMood().catch(() => {});
    }
    if (keys.indexOf('persona') >= 0) {
      this.companion.refreshPersona().catch(() => {});
    }
    if (keys.indexOf('instructions') >= 0) {
      this.companion.refreshInstructions().catch(() => {});
    }
    if (keys.indexOf('ideas') >= 0) {
      this.companion.refreshIdeas().catch(() => {});
    }
    if (keys.indexOf('notify') >= 0) {
      this.companion.refreshNotifySettings().catch(() => {});
      this.refreshAttentionCapabilities();
    }
    if (keys.indexOf('attention') >= 0) {
      this.refreshAttentionCapabilities();
    }
    if (keys.indexOf('followups') >= 0) {
      if (this.session.hasFeature(FollowupAttentionHelper.FEATURE_FOLLOWUP) && this.session.isAdmin()) {
        this.companion.refreshFollowupSettings().catch(() => {});
      }
      if (this.session.hasScope('tasks:read')) {
        this.companion.scheduleTicketsRefresh(60);
        if (this.companion.activeTicketDetailId.length > 0) {
          this.companion.scheduleTicketDetailRefresh(this.companion.activeTicketDetailId, 60);
        }
      }
    }
    if (keys.indexOf('tickets') >= 0 && this.session.hasScope('tasks:read')) {
      this.companion.scheduleTicketsRefresh(80);
      if (this.companion.activeTicketDetailId.length > 0) {
        this.companion.scheduleTicketDetailRefresh(this.companion.activeTicketDetailId, 80);
      }
    }
    if (keys.indexOf('proactive') >= 0) {
      this.companion.refreshProactiveSettings().catch(() => {});
    }
    if (keys.indexOf('review') >= 0 || keys.indexOf('execution') >= 0 || keys.indexOf('access') >= 0) {
      this.companion.refreshSecuritySettings().catch(() => {});
    }
    if (keys.indexOf('sources') >= 0 || keys.indexOf('routines') >= 0) {
      this.companion.refreshSourcesAndRoutines().catch(() => {});
    }
    if (keys.indexOf('roles') >= 0) {
      this.companion.refreshModelsAndUsage().catch(() => {});
    }
    if (keys.indexOf('credentials') >= 0 && this.session.hasCredentialsV1() && this.session.hasScope('chat')) {
      this.credentials.refreshPending().catch(() => {});
    }
  }

  private handleAuthLost(message: string): void {
    this.sseHasConnectedOnce = false;
    this.resync.reset();
    this.client.stopEventsStream();
    this.client.resetSseCursor();
    this.resetDomainStores();
    this.session.markAuthLost(message);
  }

  private resetDomainStores(): void {
    this.chat.clear();
    this.approvals.clear();
    this.companion.clear();
    this.credentials.clear();
  }

  private syncMochiSignals(): void {
    this.session.updateSignalCounts(
      this.approvals.pendingCount,
      this.companion.activeTicketCount,
      this.chat.isAssistantTyping,
      this.chat.isAssistantStreaming
    );
  }

  private findOrCreateServerId(cleanUrl: string): string {
    const normalized: string = cleanUrl.toLowerCase();
    for (let i: number = 0; i < this.session.servers.length; i++) {
      if (this.session.servers[i].baseUrl.toLowerCase() === normalized) {
        return this.session.servers[i].id;
      }
    }
    return `srv_${Date.now().toString(36)}_${Math.floor(Math.random() * 9999)}`;
  }
}
