import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AssetVault, VaultReadOutcome } from '../auth/AssetVault';
import { PairUriParser } from '../auth/PairUriParser';
import { BrowserHelper, ImagePayloadCheck, StreamUrlClassification } from './BrowserHelper';
import {
  AccessEnvelope,
  AccessSettings,
  ActivityEnvelope,
  ApiErrorEnvelope,
  ApprovalDecisionRequest,
  ApprovalItem,
  ApprovalsEnvelope,
  ArtifactItem,
  ArtifactsEnvelope,
  AttachmentItem,
  AttentionOverview,
  AuditEntry,
  AuditEnvelope,
  AuthMethodsResponse,
  AuthStatusSummary,
  AuthTokenBundle,
  BrowserHandoffResult,
  BrowserInputAction,
  BrowserInputResult,
  BrowserOpenResult,
  BrowsersOverview,
  CatalogResponse,
  ChatMessage,
  ClientPrefsEnvelope,
  ClientPrefsInfo,
  ClientPrefsPatchPayload,
  CloudDesktopStreamResult,
  ComputerView,
  ComputersEnvelope,
  ConversationEnvelope,
  ConversationItem,
  ConversationsEnvelope,
  CreateConversationRequest,
  CreateGoalStepRequest,
  CredentialCancelPayload,
  CredentialRequestCancelResponse,
  CredentialRequestSubmitResponse,
  CredentialRequestView,
  CredentialsResponse,
  CredentialSubmitPayload,
  CredentialView,
  DeviceRegistrationPayload,
  DeviceSummary,
  DevicesEnvelope,
  DigestConsumeResponse,
  DigestEnvelope,
  ExecutionEnvelope,
  ExecutionSettings,
  FeedEnvelope,
  FeedItem,
  FeedItemEnvelope,
  FollowupActionResponse,
  FollowupDueRequest,
  FollowupSettingsPatch,
  FollowupSettingsResponse,
  FollowupVersionRequest,
  GoalEnvelope,
  GoalItem,
  GoalSuggestEnvelope,
  GoalSuggestedStep,
  GoalsEnvelope,
  GrantItem,
  GrantsEnvelope,
  HealthResponse,
  HelloResponse,
  IdeaBatch,
  IdeaGoResponse,
  IdeaSettings,
  IdeaSettingsEnvelope,
  IdeasEnvelope,
  InstructionsState,
  InstructionsVersion,
  MemoriesEnvelope,
  MemoryItem,
  MemoryMarkdownEnvelope,
  MessageEnvelope,
  MessagesEnvelope,
  ModelOptionsResponse,
  MoodEnvelope,
  MoodView,
  NotifyEnvelope,
  NotifyQuiet,
  NotifySettings,
  PairExchangeRequest,
  PasswordLoginRequest,
  PatchConversationRequest,
  PatchGoalRequest,
  PauseCreateRequest,
  PauseCreateResponse,
  PausePreviewRequest,
  PausePreviewResponse,
  PauseResumeRequest,
  PauseResumeResponse,
  PauseScope,
  PersonaEnvelope,
  PersonaInfo,
  ProactiveEnvelope,
  ProactiveSettings,
  ProviderItem,
  ProvidersEnvelope,
  RefreshTokenRequest,
  ResourceTicketRequest,
  ResourceTicketResponse,
  ReviewEnvelope,
  ReviewSettings,
  RoleConfig,
  RolesResponse,
  RoutineItem,
  RoutinesEnvelope,
  SendMessageRequest,
  SessionSummary,
  SessionsEnvelope,
  SkillEnvelope,
  SkillItem,
  SkillsEnvelope,
  SourceInfo,
  SourcesEnvelope,
  SpeechRequest,
  SseControlPayload,
  SseFrame,
  StateSnapshot,
  StopConversationResult,
  SurfaceActionRequest,
  SurfaceActionResponse,
  SurfaceCatalogResponse,
  TicketDetail,
  TicketBrowserStateResponse,
  TicketItem,
  TicketsEnvelope,
  TranscribeResponse,
  UploadEnvelope,
  UsageEnvelope,
  UsageRow,
  V1StateSnapshot
} from './Models';
import { SseParser } from './SseParser';
import { CredentialProtocol } from './CredentialProtocol';
import { StateCursor } from './StateCursor';

const DOMAIN: number = 0x0000;
const TAG: string = 'NuonuoClient';

interface BrowserReturnReceipt {
  ok: boolean;
}

export class NuonuoApiError extends Error {
  public readonly status: number;
  public readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
    this.name = 'NuonuoApiError';
  }
}

function buildJsonHeaders(token: string): Record<string, string> {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'Accept': 'application/json'
  };
  if (token.length > 0) {
    headers['Authorization'] = `Bearer ${token}`;
  }
  return headers;
}

export function buildSseHeaders(token: string, lastEventId: string = ''): Record<string, string> {
  const headers: Record<string, string> = {
    'Accept': 'text/event-stream',
    'Cache-Control': 'no-cache',
    'Authorization': `Bearer ${token}`
  };
  if (lastEventId.length > 0) {
    headers['Last-Event-ID'] = lastEventId;
  }
  return headers;
}

function formatNetworkError(be: BusinessError): string {
  const code: number = be.code ?? 0;
  if (code === 2300007) {
    return `无法连接到服务端 (${code})，请确认服务已启动并监听局域网端口`;
  }
  if (code === 2300028) {
    return `连接服务端超时 (${code})，请确认手机与服务端在同一局域网且防火墙未拦截`;
  }
  if (code === 2300006) {
    return `无法解析服务端地址 (${code})，请检查 IP 或域名`;
  }
  if (code === 2300060 || code === 2300051) {
    return `HTTPS 证书校验失败 (${code})，局域网直连请使用 http://`;
  }
  if (be.message && be.message.length > 0) {
    return `网络错误 (${code})：${be.message}`;
  }
  return `无法连接服务端 (${code})`;
}

function extractApiError(statusCode: number, bodyText: string): NuonuoApiError {
  try {
    if (bodyText.trim().length > 0) {
      const parsed: ApiErrorEnvelope = JSON.parse(bodyText) as ApiErrorEnvelope;
      if (parsed.error && parsed.error.message) {
        return new NuonuoApiError(statusCode, parsed.error.code ?? 'http', parsed.error.message);
      }
    }
  } catch (error) {
    // non-json error response
  }
  return new NuonuoApiError(statusCode, 'http', `请求失败 (HTTP ${statusCode})`);
}

interface HttpResultEnvelope {
  statusCode: number;
  bodyText: string;
}

interface BinaryResultEnvelope {
  statusCode: number;
  data: ArrayBuffer;
  contentType: string;
  errorText: string;
}

function extractBinaryBuffer(result: string | Object | ArrayBuffer): ArrayBuffer {
  if (result instanceof ArrayBuffer) {
    return result;
  }
  if (result instanceof Uint8Array) {
    return result.buffer.slice(result.byteOffset, result.byteOffset + result.byteLength);
  }
  return new ArrayBuffer(0);
}

function extractHeaderContentType(header: Object | undefined): string {
  if (header === undefined || header === null || typeof header !== 'object') {
    return '';
  }
  const rec: Record<string, Object> = header as Record<string, Object>;
  const keys: Array<string> = Object.keys(rec);
  for (let i: number = 0; i < keys.length; i++) {
    const k: string = keys[i];
    if (k.toLowerCase() === 'content-type') {
      const val: Object = rec[k];
      return typeof val === 'string' ? val : String(val);
    }
  }
  return '';
}

function decodeUtf8Preview(buf: ArrayBuffer, maxBytes: number = 1024): string {
  if (buf.byteLength === 0) {
    return '';
  }
  try {
    const sliceLen: number = Math.min(buf.byteLength, maxBytes);
    const dec: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    return dec.decodeToString(new Uint8Array(buf, 0, sliceLen), { stream: false });
  } catch (e) {
    return '';
  }
}

export interface SseReadyInfo {
  bootId: string;
  cursor: string;
  replayed: boolean;
}

export interface SseEventCallbacks {
  onReady: (info: SseReadyInfo) => void;
  onFrame: (frame: SseFrame) => void;
  onDisconnected: (fatalAuth: boolean) => void;
}

export interface CreateSkillPayload {
  name: string;
  when: string;
  steps: string;
  enabled?: boolean;
}

export interface PatchSkillPayload {
  name?: string;
  when?: string;
  steps?: string;
  enabled?: boolean;
}

export interface MoodValuesPatch {
  mood?: number;
  energy?: number;
  patience?: number;
  trust?: number;
}

export interface MoodTonePatch {
  x: number;
  y: number;
}

export interface MoodConfigPatch {
  up?: number;
  down?: number;
  diary?: boolean;
}

export interface MoodUpdatePayload {
  enabled?: boolean;
  values?: MoodValuesPatch;
  tone?: MoodTonePatch;
  config?: MoodConfigPatch;
}

export interface IdeaCadencePayload {
  cadence: string;
}

export interface TriggerFeedbackPayload {
  useful: boolean;
}

export interface MoodDiaryPinPayload {
  pinned: boolean;
}

export interface MemoryPatchPayload {
  action: string; // 'confirm' | 'reject' | 'edit'
  text?: string;
}

export interface AddMemoryPayload {
  kind: string;
  text: string;
}

export interface BrowserKeyPayload {
  key: string;
  note?: string;
}

export interface BrowserOpenPayload {
  url?: string;
}

export interface BrowserInputPayload {
  key: string;
  mode?: string;
  action: BrowserInputAction;
}

export interface CloudDesktopRequestPayload {
  viewOnly?: boolean;
}

export interface InstructionsUpdatePayload {
  body: string;
}

export interface FeedReactPayload {
  reaction: string | null;
}

export interface FeedSavePayload {
  saved: boolean;
}

export interface NotifyPatchPayload {
  quiet?: NotifyQuiet;
  message?: boolean;
  price?: boolean;
  feed?: boolean;
  ideas?: boolean;
}

export interface SourceUpdatePayload {
  enabled: boolean;
  config: Record<string, Object>;
}

export interface RoutineTogglePayload {
  enabled: boolean;
}

export class NuonuoClient {
  private baseUrl: string = '';
  private serverId: string = '';
  // Security redline: accessToken stays strictly in memory, never written to disk or hilog.
  private accessToken: string = '';
  private accessExpiresAt: number = 0;
  private proactiveRefreshTimer: number = -1;
  private refreshInFlight: Promise<string> | null = null;
  private sseRequest: http.HttpRequest | null = null;
  private sseRunning: boolean = false;
  private sseBackoffMs: number = 1000;
  private sseTimerId: number = -1;
  private sseHeartbeatTimerId: number = -1;
  private sseLastActivityAt: number = 0;
  private sseLastEventId: string = '';
  private onAuthLostCb: (() => void) | null = null;

  public configure(serverId: string, rawBaseUrl: string): void {
    this.serverId = serverId;
    this.baseUrl = PairUriParser.normalizeBaseUrl(rawBaseUrl);
    this.sseLastEventId = '';
  }

  public getLastEventId(): string {
    return this.sseLastEventId;
  }

  public resetSseCursor(): void {
    this.sseLastEventId = '';
  }

  /**
   * Advances the resume cursor from a GET /v1/state snapshot without regressing within a boot epoch.
   */
  public applyStateCursor(cursor: string): void {
    if (StateCursor.isValid(cursor)) {
      this.sseLastEventId = StateCursor.merge(this.sseLastEventId, cursor);
    }
  }

  public getBaseUrl(): string {
    return this.baseUrl;
  }

  public setOnAuthLost(cb: () => void): void {
    this.onAuthLostCb = cb;
  }

  public hasSessionToken(): boolean {
    return this.accessToken.length > 0 && (this.accessExpiresAt <= 0 || Date.now() + 60000 < this.accessExpiresAt);
  }

  public clearInMemoryToken(): void {
    this.clearProactiveRefresh();
    this.accessToken = '';
    this.accessExpiresAt = 0;
    this.sseLastEventId = '';
  }

  private clearProactiveRefresh(): void {
    if (this.proactiveRefreshTimer >= 0) {
      clearTimeout(this.proactiveRefreshTimer);
      this.proactiveRefreshTimer = -1;
    }
  }

  private recordTokenBundle(bundle: AuthTokenBundle): void {
    this.accessToken = bundle.accessToken;
    if (bundle.expiresAt && bundle.expiresAt > Date.now()) {
      this.accessExpiresAt = bundle.expiresAt;
    } else {
      const ttlSec: number = bundle.expiresIn && bundle.expiresIn > 0 ? bundle.expiresIn : 900;
      this.accessExpiresAt = Date.now() + ttlSec * 1000;
    }
    if (this.sseRunning) {
      this.scheduleProactiveRefresh();
    }
  }

  private scheduleProactiveRefresh(): void {
    this.clearProactiveRefresh();
    if (this.accessToken.length === 0 || !this.sseRunning) {
      return;
    }
    const remainingMs: number = this.accessExpiresAt > 0
      ? (this.accessExpiresAt - Date.now() - 180000)
      : 720000;
    const waitMs: number = Math.max(30000, remainingMs);
    this.proactiveRefreshTimer = setTimeout(() => {
      this.proactiveRefreshTimer = -1;
      if (!this.sseRunning) {
        return;
      }
      this.refreshSingleFlight()
        .then(() => {
          this.scheduleProactiveRefresh();
        })
        .catch(() => {
          // Next API call or SSE reconnect will handle retry/error
        });
    }, waitMs);
  }

  public static createClientId(): string {
    try {
      return util.generateRandomUUID(true);
    } catch (error) {
      return `nn_${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
    }
  }

  private buildDevicePayload(customName?: string): DeviceRegistrationPayload {
    const trimmedCustom: string = customName ? customName.trim() : '';
    const rawMarket: string = deviceInfo.marketName ?? '';
    const fallbackName: string = rawMarket.length > 0 ? rawMarket : 'HarmonyOS Device';
    const finalName: string = trimmedCustom.length > 0 ? trimmedCustom.slice(0, 60) : fallbackName.slice(0, 60);
    const devType: string = deviceInfo.deviceType ?? '';
    const kindStr: string = devType === '2in1'
      ? 'desktop'
      : (devType === 'tablet' ? 'tablet' : 'phone');
    const payload: DeviceRegistrationPayload = {
      name: finalName,
      kind: kindStr,
      platform: 'harmonyos',
      display: 'full'
    };
    return payload;
  }

  // ── Public Auth ────────────────────────────────────────────────────────────

  public async fetchAuthMethods(rawBaseUrl: string): Promise<AuthMethodsResponse> {
    const cleanBase: string = PairUriParser.normalizeBaseUrl(rawBaseUrl);
    const res: HttpResultEnvelope = await this.rawRequest(
      `${cleanBase}/v1/auth/methods`,
      http.RequestMethod.GET,
      '',
      ''
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    return JSON.parse(res.bodyText) as AuthMethodsResponse;
  }

  public async exchangePairingCode(
    serverId: string,
    rawBaseUrl: string,
    code: string,
    deviceName?: string
  ): Promise<AuthTokenBundle> {
    this.configure(serverId, rawBaseUrl);
    const body: PairExchangeRequest = {
      code: code.trim(),
      device: this.buildDevicePayload(deviceName)
    };
    const res: HttpResultEnvelope = await this.rawRequest(
      `${this.baseUrl}/v1/auth/pair/exchange`,
      http.RequestMethod.POST,
      JSON.stringify(body),
      ''
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    const bundle: AuthTokenBundle = JSON.parse(res.bodyText) as AuthTokenBundle;
    if (!bundle || !bundle.accessToken || !bundle.refreshToken) {
      throw new NuonuoApiError(502, 'invalid_auth_bundle', '服务端返回的认证凭证格式不完整');
    }
    // Security redline: persist refreshToken atomically into AssetStore BEFORE activating accessToken.
    await AssetVault.saveRefreshToken(serverId, bundle.refreshToken);
    this.recordTokenBundle(bundle);
    return bundle;
  }

  public async loginWithPassword(
    serverId: string,
    rawBaseUrl: string,
    password: string,
    deviceName?: string
  ): Promise<AuthTokenBundle> {
    this.configure(serverId, rawBaseUrl);
    const body: PasswordLoginRequest = {
      password: password,
      device: this.buildDevicePayload(deviceName)
    };
    const res: HttpResultEnvelope = await this.rawRequest(
      `${this.baseUrl}/v1/auth/password/login`,
      http.RequestMethod.POST,
      JSON.stringify(body),
      ''
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    const bundle: AuthTokenBundle = JSON.parse(res.bodyText) as AuthTokenBundle;
    if (!bundle || !bundle.accessToken || !bundle.refreshToken) {
      throw new NuonuoApiError(502, 'invalid_auth_bundle', '服务端返回的登录凭证格式不完整');
    }
    await AssetVault.saveRefreshToken(serverId, bundle.refreshToken);
    this.recordTokenBundle(bundle);
    return bundle;
  }

  public async logout(): Promise<void> {
    try {
      if (this.accessToken.length > 0 && this.baseUrl.length > 0) {
        await this.authorizedJson('/v1/auth/logout', http.RequestMethod.POST, '{}');
      }
    } catch (error) {
      // always clear local credentials even if server unreachable
    } finally {
      this.stopEventsStream();
      this.clearInMemoryToken();
      if (this.serverId.length > 0) {
        await AssetVault.deleteRefreshToken(this.serverId);
      }
    }
  }

  /**
   * Strict Single-Flight Refresh Token Rotation.
   * Reuses a single in-flight Promise across concurrent 401 responses to prevent replay revocation.
   */
  public async refreshSingleFlight(): Promise<string> {
    if (this.refreshInFlight !== null) {
      return this.refreshInFlight;
    }
    this.refreshInFlight = this.executeRefreshInternal();
    try {
      const nextToken: string = await this.refreshInFlight;
      return nextToken;
    } finally {
      this.refreshInFlight = null;
    }
  }

  private async executeRefreshInternal(): Promise<string> {
    if (this.serverId.length === 0 || this.baseUrl.length === 0) {
      throw new NuonuoApiError(401, 'unconfigured', '尚未配置服务端地址');
    }
    const vaultOutcome: VaultReadOutcome = await AssetVault.readRefreshTokenOutcome(this.serverId);
    if (vaultOutcome.status === 'transient_error') {
      throw new NuonuoApiError(0, 'vault_busy', `安全凭据服务暂忙 (${vaultOutcome.code})，正在自动重试`);
    }
    if (vaultOutcome.status !== 'ok' || vaultOutcome.token.length === 0) {
      this.clearInMemoryToken();
      if (this.onAuthLostCb !== null) {
        this.onAuthLostCb();
      }
      throw new NuonuoApiError(401, 'missing_refresh', '缺少刷新凭证，请重新扫码或登录');
    }
    const currentRefresh: string = vaultOutcome.token;

    const reqBody: RefreshTokenRequest = { refreshToken: currentRefresh };
    const res: HttpResultEnvelope = await this.rawRequest(
      `${this.baseUrl}/v1/auth/refresh`,
      http.RequestMethod.POST,
      JSON.stringify(reqBody),
      ''
    );

    if (res.statusCode === 401 || res.statusCode === 403) {
      this.clearInMemoryToken();
      await AssetVault.deleteRefreshToken(this.serverId);
      if (this.onAuthLostCb !== null) {
        this.onAuthLostCb();
      }
      throw extractApiError(res.statusCode, res.bodyText);
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }

    const bundle: AuthTokenBundle = JSON.parse(res.bodyText) as AuthTokenBundle;
    // Persist new single-use refreshToken BEFORE releasing queued callers.
    await AssetVault.saveRefreshToken(this.serverId, bundle.refreshToken);
    this.recordTokenBundle(bundle);
    return this.accessToken;
  }

  // ── Handshake & Resource Tickets ───────────────────────────────────────────

  public async fetchHello(): Promise<HelloResponse> {
    const text: string = await this.authorizedJson('/v1/hello', http.RequestMethod.GET, '');
    return JSON.parse(text) as HelloResponse;
  }

  /** Lightweight reconnect state snapshot; `pendingCredentialRequests` is optional on older servers. */
  public async fetchStateSnapshot(): Promise<StateSnapshot> {
    const text: string = await this.authorizedJson('/v1/state', http.RequestMethod.GET, '');
    return JSON.parse(text) as StateSnapshot;
  }

  public async fetchHealth(): Promise<HealthResponse> {
    const text: string = await this.authorizedJson('/v1/health', http.RequestMethod.GET, '');
    return JSON.parse(text) as HealthResponse;
  }

  /**
   * Lightweight reconnect snapshot: cursor, bootId, router state, active tickets and pending approvals.
   */
  public async fetchState(): Promise<V1StateSnapshot> {
    const text: string = await this.authorizedJson('/v1/state', http.RequestMethod.GET, '');
    const parsed: V1StateSnapshot = JSON.parse(text) as V1StateSnapshot;
    if (!parsed) {
      throw new NuonuoApiError(502, 'invalid_state', '服务端返回的状态快照格式不完整');
    }
    return parsed;
  }

  /**
   * Request a 30-second single-path temporary ticket for ArkWeb / protected images / downloads.
   * Never exposes accessToken or refreshToken in URL queries.
   */
  public async createResourceTicket(resourcePath: string, maxUses: number = 4): Promise<string> {
    const pathnameOnly: string = resourcePath.split('?')[0];
    const payload: ResourceTicketRequest = {
      path: pathnameOnly,
      maxUses: maxUses
    };
    const text: string = await this.authorizedJson(
      '/v1/auth/resource-ticket',
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const res: ResourceTicketResponse = JSON.parse(text) as ResourceTicketResponse;
    const sep: string = resourcePath.indexOf('?') >= 0 ? '&' : '?';
    return `${this.baseUrl}${resourcePath}${sep}ticket=${encodeURIComponent(res.ticket)}`;
  }

  // ── Conversations, Messages, Uploads, TTS ──────────────────────────────────

  public async fetchConversations(archived: boolean = false): Promise<Array<ConversationItem>> {
    const qs: string = archived ? '?archived=1' : '';
    const text: string = await this.authorizedJson(`/v1/conversations${qs}`, http.RequestMethod.GET, '');
    const env: ConversationsEnvelope = JSON.parse(text) as ConversationsEnvelope;
    return env.conversations ?? [];
  }

  public async createConversation(title?: string): Promise<ConversationItem> {
    const payload: CreateConversationRequest = title && title.trim().length > 0 ? { title: title.trim() } : {};
    const text: string = await this.authorizedJson(
      '/v1/conversations',
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const env: ConversationEnvelope = JSON.parse(text) as ConversationEnvelope;
    return env.conversation;
  }

  public async patchConversation(conversationId: string, patch: PatchConversationRequest): Promise<ConversationItem> {
    const text: string = await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(patch),
      'PATCH'
    );
    const env: ConversationEnvelope = JSON.parse(text) as ConversationEnvelope;
    return env.conversation;
  }

  public async deleteConversation(conversationId: string): Promise<void> {
    await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}`,
      http.RequestMethod.DELETE,
      ''
    );
  }

  public async markConversationRead(conversationId: string): Promise<void> {
    await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}/read`,
      http.RequestMethod.POST,
      '{}'
    );
  }

  public async compactConversation(conversationId: string): Promise<void> {
    await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}/compact`,
      http.RequestMethod.POST,
      '{}'
    );
  }

  public async stopConversation(conversationId: string): Promise<StopConversationResult> {
    const text: string = await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}/stop`,
      http.RequestMethod.POST,
      '{}'
    );
    return JSON.parse(text) as StopConversationResult;
  }

  public async fetchMessages(conversationId: string, afterId: string = '', limit: number = 80): Promise<Array<ChatMessage>> {
    const suffix: string = afterId.length > 0
      ? `?after=${encodeURIComponent(afterId)}&limit=${limit}`
      : `?limit=${limit}`;
    const text: string = await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}/messages${suffix}`,
      http.RequestMethod.GET,
      ''
    );
    const env: MessagesEnvelope = JSON.parse(text) as MessagesEnvelope;
    return env.messages ?? [];
  }

  public async sendMessage(
    conversationId: string,
    textBody: string,
    clientId: string,
    attachmentIds?: Array<string>,
    replyToTicketId?: string
  ): Promise<ChatMessage> {
    const payload: SendMessageRequest = {
      text: textBody,
      content: textBody,
      clientId: clientId,
      attachments: attachmentIds && attachmentIds.length > 0 ? attachmentIds : undefined,
      replyTo: replyToTicketId && replyToTicketId.length > 0 ? replyToTicketId : undefined
    };
    const text: string = await this.authorizedJson(
      `/v1/conversations/${encodeURIComponent(conversationId)}/messages`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const env: MessageEnvelope = JSON.parse(text) as MessageEnvelope;
    return env.message;
  }

  public async recallMessage(messageId: string): Promise<void> {
    await this.authorizedJson(
      `/v1/messages/${encodeURIComponent(messageId)}/recall`,
      http.RequestMethod.POST,
      '{}'
    );
  }

  public async regenerateMessage(messageId: string): Promise<void> {
    await this.authorizedJson(
      `/v1/messages/${encodeURIComponent(messageId)}/regenerate`,
      http.RequestMethod.POST,
      '{}'
    );
  }

  public async uploadFile(
    fileName: string,
    mimeType: string,
    fileBytes: Uint8Array,
    conversationId?: string
  ): Promise<AttachmentItem> {
    if (this.baseUrl.length === 0) {
      throw new NuonuoApiError(0, 'unconfigured', '尚未连接服务端');
    }
    if (this.accessToken.length === 0) {
      await this.refreshSingleFlight();
    }
    const boundary: string = `----NuonuoHarmonyBoundary${Date.now()}`;
    const bodyBuffer: ArrayBuffer = this.buildMultipartBody(boundary, fileName, mimeType, fileBytes, conversationId);
    let res: HttpResultEnvelope = await this.rawMultipartUpload('/v1/uploads', boundary, bodyBuffer, this.accessToken);
    if (res.statusCode === 401) {
      const freshToken: string = await this.refreshSingleFlight();
      res = await this.rawMultipartUpload('/v1/uploads', boundary, bodyBuffer, freshToken);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    const env: UploadEnvelope = JSON.parse(res.bodyText) as UploadEnvelope;
    return env.upload;
  }

  public async transcribeAudio(wavBytes: Uint8Array, fileName: string = 'voice.wav'): Promise<TranscribeResponse> {
    if (this.baseUrl.length === 0) {
      throw new NuonuoApiError(0, 'unconfigured', '尚未连接服务端');
    }
    const maxBytes: number = 25 * 1024 * 1024;
    if (wavBytes.byteLength === 0) {
      throw new NuonuoApiError(400, 'invalid', '录音内容为空');
    }
    if (wavBytes.byteLength > maxBytes) {
      throw new NuonuoApiError(400, 'too_large', '录音超过 25MB 上限');
    }
    if (this.accessToken.length === 0) {
      await this.refreshSingleFlight();
    }
    const boundary: string = `----NuonuoHarmonyVoice${Date.now()}`;
    const bodyBuffer: ArrayBuffer = this.buildMultipartBody(boundary, fileName, 'audio/wav', wavBytes);
    let res: HttpResultEnvelope = await this.rawMultipartUpload('/v1/transcribe', boundary, bodyBuffer, this.accessToken);
    if (res.statusCode === 401) {
      const freshToken: string = await this.refreshSingleFlight();
      res = await this.rawMultipartUpload('/v1/transcribe', boundary, bodyBuffer, freshToken);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    const parsed: TranscribeResponse = JSON.parse(res.bodyText) as TranscribeResponse;
    return parsed;
  }

  public async discardUpload(uploadId: string): Promise<void> {
    await this.authorizedJson(`/v1/uploads/${encodeURIComponent(uploadId)}`, http.RequestMethod.DELETE, '');
  }

  public async fetchSpeechAudio(textBody: string): Promise<ArrayBuffer> {
    const payload: SpeechRequest = {
      text: textBody.slice(0, 3800),
      format: 'mp3'
    };
    return await this.authorizedBinary('/v1/speech', http.RequestMethod.POST, JSON.stringify(payload));
  }

  // ── Nuonuo Surface v1 (A2UI v1.0 Wire-Compatible Generative Cards) ─────────

  public async fetchSurfaceCatalog(): Promise<SurfaceCatalogResponse> {
    const text: string = await this.authorizedJson('/v1/surfaces/catalog', http.RequestMethod.GET, '');
    return JSON.parse(text) as SurfaceCatalogResponse;
  }

  public async submitSurfaceAction(
    surfaceId: string,
    actionId: string,
    values: Record<string, Object | null>
  ): Promise<SurfaceActionResponse> {
    const payload: SurfaceActionRequest = {
      actionId: actionId,
      values: values
    };
    const text: string = await this.authorizedJson(
      `/v1/surfaces/${encodeURIComponent(surfaceId)}/action`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    return JSON.parse(text) as SurfaceActionResponse;
  }

  // ── Approvals, Grants & Audit ──────────────────────────────────────────────

  public async fetchApprovals(): Promise<Array<ApprovalItem>> {
    const text: string = await this.authorizedJson('/v1/approvals', http.RequestMethod.GET, '');
    const env: ApprovalsEnvelope = JSON.parse(text) as ApprovalsEnvelope;
    return env.approvals ?? [];
  }

  public async submitApproval(approvalId: string, approve: boolean, scope?: string, note?: string): Promise<void> {
    const payload: ApprovalDecisionRequest = {
      approve: approve,
      scope: scope,
      note: note
    };
    await this.authorizedJson(
      `/v1/approvals/${encodeURIComponent(approvalId)}`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
  }

  public async fetchGrants(): Promise<Array<GrantItem>> {
    const text: string = await this.authorizedJson('/v1/grants', http.RequestMethod.GET, '');
    const env: GrantsEnvelope = JSON.parse(text) as GrantsEnvelope;
    return env.grants ?? [];
  }

  public async revokeGrant(grantId: string): Promise<void> {
    await this.authorizedJson(`/v1/grants/${encodeURIComponent(grantId)}`, http.RequestMethod.DELETE, '');
  }

  public async fetchAudit(limit: number = 100): Promise<Array<AuditEntry>> {
    const text: string = await this.authorizedJson(`/v1/audit?limit=${limit}`, http.RequestMethod.GET, '');
    const env: AuditEnvelope = JSON.parse(text) as AuditEnvelope;
    return env.entries ?? [];
  }

  // ── Credentials (credentials.v1, admin-only routes) ────────────────────────

  /** Saved credentials (non-secret metadata) and connection counts. */
  public async fetchCredentials(): Promise<CredentialsResponse> {
    const text: string = await this.authorizedJson('/v1/credentials', http.RequestMethod.GET, '');
    const raw: CredentialsResponse = JSON.parse(text) as CredentialsResponse;
    return CredentialProtocol.normalizeCredentialsResponse(raw);
  }

  /**
   * Submits a secure credential input card. The secret travels only in this request body; it is never logged,
   * stored on disk, or echoed into thrown error messages.
   */
  public async submitCredentialRequest(
    requestId: string,
    input: CredentialSubmitPayload
  ): Promise<CredentialRequestSubmitResponse> {
    try {
      const text: string = await this.authorizedJson(
        `/v1/credential-requests/${encodeURIComponent(requestId)}/submit`,
        http.RequestMethod.POST,
        JSON.stringify(input)
      );
      const raw: CredentialRequestSubmitResponse = JSON.parse(text) as CredentialRequestSubmitResponse;
      const normalizedRequest: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(raw.request);
      if (normalizedRequest === null) {
        throw new NuonuoApiError(500, 'invalid_response', '服务端返回了无效的凭据请求');
      }
      const response: CredentialRequestSubmitResponse = { request: normalizedRequest };
      if (raw.credential !== undefined && raw.credential !== null) {
        const credential: CredentialView | null = CredentialProtocol.normalizeCredentialView(raw.credential);
        if (credential !== null) {
          response.credential = credential;
        }
      }
      return response;
    } catch (err) {
      if (err instanceof NuonuoApiError) {
        const safeMessage: string = CredentialProtocol.scrubSecretFromText(err.message, input.secret);
        if (safeMessage !== err.message) {
          throw new NuonuoApiError(err.status, err.code, safeMessage);
        }
        throw err;
      }
      if (err instanceof Error) {
        const safeMessage: string = CredentialProtocol.scrubSecretFromText(err.message, input.secret);
        if (safeMessage !== err.message) {
          throw new Error(safeMessage);
        }
        throw err;
      }
      throw new Error('提交失败，请重试');
    }
  }

  /** Cancels a pending secure credential input card. */
  public async cancelCredentialRequest(requestId: string, reason?: string): Promise<CredentialRequestView> {
    let body: string = '{}';
    if (reason !== undefined && reason.length > 0) {
      const payload: CredentialCancelPayload = { reason: reason };
      body = JSON.stringify(payload);
    }
    const text: string = await this.authorizedJson(
      `/v1/credential-requests/${encodeURIComponent(requestId)}/cancel`,
      http.RequestMethod.POST,
      body
    );
    const raw: CredentialRequestCancelResponse = JSON.parse(text) as CredentialRequestCancelResponse;
    const normalized: CredentialRequestView | null = CredentialProtocol.normalizeCredentialRequest(raw.request);
    if (normalized === null) {
      throw new NuonuoApiError(500, 'invalid_response', '服务端返回了无效的凭据请求');
    }
    return normalized;
  }

  // ── Tickets (活动) ──────────────────────────────────────────────────────────

  public async fetchTickets(): Promise<Array<TicketItem>> {
    const text: string = await this.authorizedJson('/v1/tickets', http.RequestMethod.GET, '');
    const env: TicketsEnvelope = JSON.parse(text) as TicketsEnvelope;
    return env.tickets ?? [];
  }

  public async fetchTicketDetail(ticketId: string): Promise<TicketDetail> {
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}`,
      http.RequestMethod.GET,
      ''
    );
    return JSON.parse(text) as TicketDetail;
  }

  public async stopTicket(ticketId: string): Promise<void> {
    await this.authorizedJson(`/v1/tickets/${encodeURIComponent(ticketId)}/stop`, http.RequestMethod.POST, '{}');
  }

  public async retryTicket(ticketId: string): Promise<void> {
    await this.authorizedJson(`/v1/tickets/${encodeURIComponent(ticketId)}/retry`, http.RequestMethod.POST, '{}');
  }

  // ── Gmail follow-up (`ticket.followup` capability) ─────────────────────────
  // Every owner action is version-fenced: stale `version` answers 409 conflict and must be refreshed before retry.

  public async fetchFollowupSettings(): Promise<FollowupSettingsResponse> {
    const text: string = await this.authorizedJson('/v1/followups/settings', http.RequestMethod.GET, '');
    return JSON.parse(text) as FollowupSettingsResponse;
  }

  public async updateFollowupSettings(patch: FollowupSettingsPatch): Promise<FollowupSettingsResponse> {
    const text: string = await this.authorizedJson('/v1/followups/settings', http.RequestMethod.PUT, JSON.stringify(patch));
    return JSON.parse(text) as FollowupSettingsResponse;
  }

  public async rescheduleFollowup(ticketId: string, input: FollowupDueRequest): Promise<FollowupActionResponse> {
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}/followup/reschedule`,
      http.RequestMethod.POST,
      JSON.stringify(input)
    );
    return JSON.parse(text) as FollowupActionResponse;
  }

  public async cancelFollowup(ticketId: string, version: number): Promise<FollowupActionResponse> {
    const payload: FollowupVersionRequest = { version: version };
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}/followup/cancel`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    return JSON.parse(text) as FollowupActionResponse;
  }

  public async handleFollowup(ticketId: string, version: number): Promise<FollowupActionResponse> {
    const payload: FollowupVersionRequest = { version: version };
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}/followup/handled`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    return JSON.parse(text) as FollowupActionResponse;
  }

  public async redraftFollowup(ticketId: string, version: number): Promise<FollowupActionResponse> {
    const payload: FollowupVersionRequest = { version: version };
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}/followup/redraft`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    return JSON.parse(text) as FollowupActionResponse;
  }

  public async restartFollowup(ticketId: string, input: FollowupDueRequest): Promise<FollowupActionResponse> {
    const text: string = await this.authorizedJson(
      `/v1/tickets/${encodeURIComponent(ticketId)}/followup/restart`,
      http.RequestMethod.POST,
      JSON.stringify(input)
    );
    return JSON.parse(text) as FollowupActionResponse;
  }

  // ── Attention / background pause / digest (`attention` capability) ─────────

  public async fetchAttention(): Promise<AttentionOverview> {
    const text: string = await this.authorizedJson('/v1/attention', http.RequestMethod.GET, '');
    return JSON.parse(text) as AttentionOverview;
  }

  public async previewAttention(input: PausePreviewRequest): Promise<PausePreviewResponse> {
    const text: string = await this.authorizedJson(
      '/v1/attention/preview',
      http.RequestMethod.POST,
      JSON.stringify(input)
    );
    return JSON.parse(text) as PausePreviewResponse;
  }

  public async pauseBackground(scopes: Array<PauseScope>): Promise<PauseCreateResponse> {
    const payload: PauseCreateRequest = { scopes: scopes };
    const text: string = await this.authorizedJson('/v1/pauses', http.RequestMethod.POST, JSON.stringify(payload));
    return JSON.parse(text) as PauseCreateResponse;
  }

  public async resumeBackground(scopes?: Array<PauseScope>): Promise<PauseResumeResponse> {
    const payload: PauseResumeRequest = scopes !== undefined && scopes.length > 0 ? { scopes: scopes } : {};
    const text: string = await this.authorizedJson('/v1/pauses/resume', http.RequestMethod.POST, JSON.stringify(payload));
    return JSON.parse(text) as PauseResumeResponse;
  }

  public async fetchDigest(): Promise<DigestEnvelope> {
    const text: string = await this.authorizedJson('/v1/digest', http.RequestMethod.GET, '');
    return JSON.parse(text) as DigestEnvelope;
  }

  public async consumeDigest(): Promise<DigestConsumeResponse> {
    const text: string = await this.authorizedJson('/v1/digest/consume', http.RequestMethod.POST, '{}');
    return JSON.parse(text) as DigestConsumeResponse;
  }

  // ── Artifacts (成果归档库) & Unified Attachment Fetch ──────────────────────

  public static resolveAttachmentPath(attachmentId: string): string {
    const safeId: string = encodeURIComponent(attachmentId);
    return attachmentId.startsWith('art_') ? `/v1/artifacts/${safeId}` : `/v1/uploads/${safeId}`;
  }

  public async fetchArtifacts(): Promise<Array<ArtifactItem>> {
    const text: string = await this.authorizedJson('/v1/artifacts', http.RequestMethod.GET, '');
    const env: ArtifactsEnvelope = JSON.parse(text) as ArtifactsEnvelope;
    return env.artifacts ?? [];
  }

  public async fetchArtifactText(artifactId: string): Promise<string> {
    return await this.authorizedJson(NuonuoClient.resolveAttachmentPath(artifactId), http.RequestMethod.GET, '');
  }

  public async fetchAttachmentBytes(attachmentId: string): Promise<ArrayBuffer> {
    return await this.authorizedBinary(NuonuoClient.resolveAttachmentPath(attachmentId), http.RequestMethod.GET, '');
  }

  public async requestAttachmentTicketUrl(attachmentId: string): Promise<string> {
    return await this.createResourceTicket(NuonuoClient.resolveAttachmentPath(attachmentId), 4);
  }

  // ── Feed (动态) ─────────────────────────────────────────────────────────────

  public async fetchFeed(): Promise<FeedEnvelope> {
    const text: string = await this.authorizedJson('/v1/feed', http.RequestMethod.GET, '');
    return JSON.parse(text) as FeedEnvelope;
  }

  public async markFeedSeen(): Promise<void> {
    await this.authorizedJson('/v1/feed/seen', http.RequestMethod.POST, '{}');
  }

  public async reactFeed(feedId: string, reaction: string | null): Promise<FeedItem> {
    const payload: FeedReactPayload = { reaction: reaction };
    const text: string = await this.authorizedJson(
      `/v1/feed/${encodeURIComponent(feedId)}/react`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const env: FeedItemEnvelope = JSON.parse(text) as FeedItemEnvelope;
    return env.item;
  }

  public async saveFeed(feedId: string, saved: boolean): Promise<FeedItem> {
    const payload: FeedSavePayload = { saved: saved };
    const text: string = await this.authorizedJson(
      `/v1/feed/${encodeURIComponent(feedId)}/save`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const env: FeedItemEnvelope = JSON.parse(text) as FeedItemEnvelope;
    return env.item;
  }

  public async dismissFeed(feedId: string): Promise<void> {
    await this.authorizedJson(`/v1/feed/${encodeURIComponent(feedId)}/dismiss`, http.RequestMethod.POST, '{}');
  }

  // ── Ideas & Goals (推进) ────────────────────────────────────────────────────

  public async fetchIdeas(): Promise<IdeasEnvelope> {
    const text: string = await this.authorizedJson('/v1/ideas', http.RequestMethod.GET, '');
    return JSON.parse(text) as IdeasEnvelope;
  }

  public async refreshIdeas(): Promise<IdeaBatch | null> {
    const text: string = await this.authorizedJson('/v1/ideas/refresh', http.RequestMethod.POST, '{}');
    const env: IdeasEnvelope = JSON.parse(text) as IdeasEnvelope;
    return env.batch;
  }

  public async dismissIdea(ideaId: string): Promise<void> {
    await this.authorizedJson(`/v1/ideas/${encodeURIComponent(ideaId)}/dismiss`, http.RequestMethod.POST, '{}');
  }

  public async goIdea(ideaId: string): Promise<string> {
    const text: string = await this.authorizedJson(
      `/v1/ideas/${encodeURIComponent(ideaId)}/go`,
      http.RequestMethod.POST,
      '{}'
    );
    const res: IdeaGoResponse = JSON.parse(text) as IdeaGoResponse;
    return res.conversationId;
  }

  public async fetchGoals(): Promise<GoalsEnvelope> {
    const text: string = await this.authorizedJson('/v1/goals', http.RequestMethod.GET, '');
    return JSON.parse(text) as GoalsEnvelope;
  }

  public async createGoalStep(payload: CreateGoalStepRequest): Promise<GoalItem> {
    const text: string = await this.authorizedJson('/v1/goals', http.RequestMethod.POST, JSON.stringify(payload));
    const env: GoalEnvelope = JSON.parse(text) as GoalEnvelope;
    return env.goal;
  }

  public async patchGoal(goalId: string, patch: PatchGoalRequest): Promise<GoalItem> {
    const text: string = await this.authorizedJson(
      `/v1/goals/${encodeURIComponent(goalId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(patch),
      'PATCH'
    );
    const env: GoalEnvelope = JSON.parse(text) as GoalEnvelope;
    return env.goal;
  }

  public async deleteGoal(goalId: string): Promise<void> {
    await this.authorizedJson(`/v1/goals/${encodeURIComponent(goalId)}`, http.RequestMethod.DELETE, '');
  }

  public async suggestGoalSteps(goalId: string): Promise<Array<GoalSuggestedStep>> {
    const text: string = await this.authorizedJson(
      `/v1/goals/${encodeURIComponent(goalId)}/suggest`,
      http.RequestMethod.POST,
      '{}'
    );
    const env: GoalSuggestEnvelope = JSON.parse(text) as GoalSuggestEnvelope;
    return env.steps ?? [];
  }

  // ── Browsers & Computers (浏览器 / Instabox) ────────────────────────────────

  public async fetchBrowsers(): Promise<BrowsersOverview> {
    const text: string = await this.authorizedJson('/v1/browsers', http.RequestMethod.GET, '');
    const parsed: BrowsersOverview = JSON.parse(text) as BrowsersOverview;
    return {
      available: parsed.available !== false,
      computer: parsed.computer ?? null,
      pages: Array.isArray(parsed.pages) ? parsed.pages : []
    };
  }

  public async openBrowserPage(url?: string): Promise<BrowserOpenResult> {
    const payload: BrowserOpenPayload = url && url.trim().length > 0 ? { url: url.trim() } : {};
    const text: string = await this.authorizedJson('/v1/browsers/open', http.RequestMethod.POST, JSON.stringify(payload));
    const parsed: BrowserOpenResult = JSON.parse(text) as BrowserOpenResult;
    return {
      key: typeof parsed.key === 'string' ? parsed.key.trim() : '',
      url: typeof parsed.url === 'string' ? parsed.url : undefined,
      hasDesktop: parsed.hasDesktop,
      computerId: typeof parsed.computerId === 'string' ? parsed.computerId : undefined
    };
  }

  public async closeBrowserPage(key: string): Promise<void> {
    const payload: BrowserKeyPayload = { key: key };
    await this.authorizedJson('/v1/browsers/close', http.RequestMethod.POST, JSON.stringify(payload));
  }

  public async handoffBrowserPage(key: string): Promise<BrowserHandoffResult> {
    const payload: BrowserKeyPayload = { key: key };
    const text: string = await this.authorizedJson('/v1/browsers/handoff', http.RequestMethod.POST, JSON.stringify(payload));
    const parsed: BrowserHandoffResult = JSON.parse(text) as BrowserHandoffResult;
    return {
      ok: parsed.ok === true,
      key: typeof parsed.key === 'string' && parsed.key.trim().length > 0 ? parsed.key.trim() : undefined,
      url: typeof parsed.url === 'string' ? parsed.url : '',
      title: typeof parsed.title === 'string' ? parsed.title : '',
      hasDesktop: parsed.hasDesktop === true,
      computerId: typeof parsed.computerId === 'string' ? parsed.computerId : undefined
    };
  }

  public async returnBrowserPage(key: string, note?: string): Promise<void> {
    const payload: BrowserKeyPayload = { key: key, note: note };
    const text: string = await this.authorizedJson('/v1/browsers/return', http.RequestMethod.POST, JSON.stringify(payload));
    if (text.trim().length > 0) {
      const receipt: BrowserReturnReceipt = JSON.parse(text) as BrowserReturnReceipt;
      if (receipt.ok !== true) {
        throw new NuonuoApiError(200, 'return_rejected', '服务端未确认交还，请重试');
      }
    }
  }

  public async sendBrowserInput(
    key: string,
    action: BrowserInputAction,
    mode?: string
  ): Promise<BrowserInputResult> {
    const payload: BrowserInputPayload = mode !== undefined && mode.length > 0
      ? { key: key, mode: mode, action: action }
      : { key: key, action: action };
    const text: string = await this.authorizedJson('/v1/browsers/input', http.RequestMethod.POST, JSON.stringify(payload));
    return JSON.parse(text) as BrowserInputResult;
  }

  public async fetchBrowserScreenshot(key: string): Promise<ArrayBuffer> {
    return await this.authorizedImageBinary(
      `/v1/browsers/screenshot?key=${encodeURIComponent(key)}`
    );
  }

  public async requestCloudDesktop(
    computerId: string,
    viewOnly: boolean = false
  ): Promise<CloudDesktopStreamResult> {
    const payload: CloudDesktopRequestPayload = { viewOnly: viewOnly };
    const text: string = await this.authorizedJson(
      `/v1/computers/${encodeURIComponent(computerId)}/desktop`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
    const parsed: CloudDesktopStreamResult = JSON.parse(text) as CloudDesktopStreamResult;
    return {
      ok: parsed.ok !== false,
      url: typeof parsed.url === 'string' && parsed.url.trim().length > 0 ? parsed.url.trim() : null,
      expiresAt: typeof parsed.expiresAt === 'string' ? parsed.expiresAt : undefined
    };
  }

  /**
   * Resolves a cloud desktop stream URL safely for ArkWeb rendering:
   * - Absolute HTTP(S) URLs are kept as-is.
   * - Protected relative `/v1/*` paths obtain a 30-second single-path temporary ticket via
   *   `POST /v1/auth/resource-ticket` (never embedding accessToken or refreshToken in URLs).
   * - Other root-relative paths are resolved against the configured server baseUrl.
   * - Unsupported or empty URLs return '' so the caller falls back cleanly to screenshot canvas.
   */
  public async resolveCloudDesktopStreamUrl(rawUrl: string | null | undefined): Promise<string> {
    const classified: StreamUrlClassification = BrowserHelper.classifyStreamUrl(rawUrl);
    if (classified.kind === 'absolute_http') {
      return classified.normalized;
    }
    if (classified.kind === 'relative_v1') {
      return await this.createResourceTicket(classified.normalized, 8);
    }
    if (classified.kind === 'relative_root') {
      if (this.baseUrl.length === 0) {
        return '';
      }
      return `${this.baseUrl}${classified.normalized}`;
    }
    return '';
  }

  public async fetchCloudDesktopScreenshot(computerId: string): Promise<ArrayBuffer> {
    return await this.authorizedImageBinary(
      `/v1/computers/${encodeURIComponent(computerId)}/desktop/screenshot`
    );
  }

  public async fetchTicketBrowserState(ticketId: string): Promise<TicketBrowserStateResponse> {
    const text: string = await this.authorizedJson(
      `/v1/browser/${encodeURIComponent(ticketId)}/state`,
      http.RequestMethod.GET,
      ''
    );
    const parsed: TicketBrowserStateResponse = JSON.parse(text) as TicketBrowserStateResponse;
    return {
      state: parsed.state ?? null,
      steps: Array.isArray(parsed.steps) ? parsed.steps : []
    };
  }

  public async fetchTicketBrowserScreenshot(ticketId: string): Promise<ArrayBuffer> {
    return await this.authorizedImageBinary(
      `/v1/browser/${encodeURIComponent(ticketId)}/screenshot`
    );
  }

  public async fetchTicketBrowserStepShot(ticketId: string, stepIndex: number): Promise<ArrayBuffer> {
    return await this.authorizedImageBinary(
      `/v1/browser/${encodeURIComponent(ticketId)}/steps/${stepIndex}`
    );
  }

  public async fetchComputers(): Promise<Array<ComputerView>> {
    const text: string = await this.authorizedJson('/v1/computers', http.RequestMethod.GET, '');
    const env: ComputersEnvelope = JSON.parse(text) as ComputersEnvelope;
    return env.computers ?? [];
  }

  public async wakeComputer(computerId: string): Promise<Array<ComputerView>> {
    const text: string = await this.authorizedJson(
      `/v1/computers/${encodeURIComponent(computerId)}/wake`,
      http.RequestMethod.POST,
      '{}'
    );
    const env: ComputersEnvelope = JSON.parse(text) as ComputersEnvelope;
    return env.computers ?? [];
  }

  // ── Identity: Persona, SOUL.md, Memories, Skills, Mood (它是谁) ─────────────

  public async fetchPersona(): Promise<PersonaInfo> {
    const text: string = await this.authorizedJson('/v1/persona', http.RequestMethod.GET, '');
    const env: PersonaEnvelope = JSON.parse(text) as PersonaEnvelope;
    return env.persona;
  }

  public async updatePersona(patch: Partial<PersonaInfo>): Promise<PersonaInfo> {
    const text: string = await this.authorizedJson('/v1/persona', http.RequestMethod.PUT, JSON.stringify(patch));
    const env: PersonaEnvelope = JSON.parse(text) as PersonaEnvelope;
    return env.persona;
  }

  public async fetchClientPrefs(): Promise<ClientPrefsInfo> {
    const text: string = await this.authorizedJson('/v1/settings/client-prefs', http.RequestMethod.GET, '');
    const env: ClientPrefsEnvelope = JSON.parse(text) as ClientPrefsEnvelope;
    return env.prefs ?? {};
  }

  public async updateClientPrefs(patch: ClientPrefsPatchPayload): Promise<ClientPrefsInfo> {
    const text: string = await this.authorizedJson('/v1/settings/client-prefs', http.RequestMethod.PUT, JSON.stringify(patch));
    const env: ClientPrefsEnvelope = JSON.parse(text) as ClientPrefsEnvelope;
    return env.prefs ?? {};
  }

  public async fetchInstructions(): Promise<InstructionsState> {
    const text: string = await this.authorizedJson('/v1/instructions', http.RequestMethod.GET, '');
    return JSON.parse(text) as InstructionsState;
  }

  public async updateInstructions(bodyText: string): Promise<InstructionsVersion> {
    const payload: InstructionsUpdatePayload = { body: bodyText };
    const text: string = await this.authorizedJson('/v1/instructions', http.RequestMethod.PUT, JSON.stringify(payload));
    const parsed: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
    return parsed['current'] as InstructionsVersion;
  }

  public async fetchMemories(): Promise<Array<MemoryItem>> {
    const text: string = await this.authorizedJson('/v1/memories?status=active,pending', http.RequestMethod.GET, '');
    const env: MemoriesEnvelope = JSON.parse(text) as MemoriesEnvelope;
    return env.memories ?? [];
  }

  public async addMemory(kind: string, textBody: string): Promise<void> {
    const payload: AddMemoryPayload = { kind: kind, text: textBody };
    await this.authorizedJson('/v1/memories', http.RequestMethod.POST, JSON.stringify(payload));
  }

  public async patchMemory(memoryId: string, action: string, textBody?: string): Promise<void> {
    const payload: MemoryPatchPayload = { action: action, text: textBody };
    await this.authorizedJson(
      `/v1/memories/${encodeURIComponent(memoryId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(payload),
      'PATCH'
    );
  }

  public async deleteMemory(memoryId: string): Promise<void> {
    await this.authorizedJson(`/v1/memories/${encodeURIComponent(memoryId)}`, http.RequestMethod.DELETE, '');
  }

  public async fetchMemoryMarkdown(): Promise<string> {
    const text: string = await this.authorizedJson('/v1/memories/markdown', http.RequestMethod.GET, '');
    const env: MemoryMarkdownEnvelope = JSON.parse(text) as MemoryMarkdownEnvelope;
    return env.markdown ?? '';
  }

  public async fetchSkills(): Promise<Array<SkillItem>> {
    const text: string = await this.authorizedJson('/v1/skills', http.RequestMethod.GET, '');
    const env: SkillsEnvelope = JSON.parse(text) as SkillsEnvelope;
    return env.skills ?? [];
  }

  public async createSkill(payload: CreateSkillPayload): Promise<SkillItem> {
    const text: string = await this.authorizedJson('/v1/skills', http.RequestMethod.POST, JSON.stringify(payload));
    const env: SkillEnvelope = JSON.parse(text) as SkillEnvelope;
    return env.skill;
  }

  public async patchSkill(skillId: string, patch: PatchSkillPayload): Promise<SkillItem> {
    const text: string = await this.authorizedJson(
      `/v1/skills/${encodeURIComponent(skillId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(patch),
      'PATCH'
    );
    const env: SkillEnvelope = JSON.parse(text) as SkillEnvelope;
    return env.skill;
  }

  public async deleteSkill(skillId: string): Promise<void> {
    await this.authorizedJson(`/v1/skills/${encodeURIComponent(skillId)}`, http.RequestMethod.DELETE, '');
  }

  public async fetchMood(): Promise<MoodView> {
    const text: string = await this.authorizedJson('/v1/mood', http.RequestMethod.GET, '');
    const env: MoodEnvelope = JSON.parse(text) as MoodEnvelope;
    return env.mood;
  }

  public async updateMood(payload: MoodUpdatePayload): Promise<MoodView> {
    const text: string = await this.authorizedJson('/v1/mood', http.RequestMethod.PUT, JSON.stringify(payload));
    const env: MoodEnvelope = JSON.parse(text) as MoodEnvelope;
    return env.mood;
  }

  public async resetMood(): Promise<MoodView> {
    const text: string = await this.authorizedJson('/v1/mood/reset', http.RequestMethod.POST, '{}');
    const env: MoodEnvelope = JSON.parse(text) as MoodEnvelope;
    return env.mood;
  }

  public async pinMoodDiary(entryId: string, pinned: boolean): Promise<void> {
    const payload: MoodDiaryPinPayload = { pinned: pinned };
    await this.authorizedJson(
      `/v1/mood/diary/${encodeURIComponent(entryId)}`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
  }

  public async deleteMoodDiary(entryId: string): Promise<void> {
    await this.authorizedJson(`/v1/mood/diary/${encodeURIComponent(entryId)}`, http.RequestMethod.DELETE, '');
  }

  public async updateIdeaSettings(cadence: string): Promise<IdeaSettings> {
    const payload: IdeaCadencePayload = { cadence: cadence };
    const text: string = await this.authorizedJson('/v1/settings/ideas', http.RequestMethod.PUT, JSON.stringify(payload));
    const parsed: IdeaSettingsEnvelope = JSON.parse(text) as IdeaSettingsEnvelope;
    if (parsed.settings !== undefined && parsed.settings !== null) {
      return parsed.settings;
    }
    return {
      cadence: parsed.cadence ?? cadence,
      hour: parsed.hour ?? 8
    };
  }

  public async fetchActivityEvents(): Promise<ActivityEnvelope> {
    const text: string = await this.authorizedJson('/v1/activity', http.RequestMethod.GET, '');
    return JSON.parse(text) as ActivityEnvelope;
  }

  public async actTrigger(triggerId: string): Promise<void> {
    await this.authorizedJson(`/v1/triggers/${encodeURIComponent(triggerId)}/act`, http.RequestMethod.POST, '{}');
  }

  public async feedbackTrigger(triggerId: string, useful: boolean): Promise<void> {
    const payload: TriggerFeedbackPayload = { useful: useful };
    await this.authorizedJson(
      `/v1/triggers/${encodeURIComponent(triggerId)}/feedback`,
      http.RequestMethod.POST,
      JSON.stringify(payload)
    );
  }

  public async fetchProactiveSettings(): Promise<ProactiveEnvelope> {
    const text: string = await this.authorizedJson('/v1/settings/proactive', http.RequestMethod.GET, '');
    return JSON.parse(text) as ProactiveEnvelope;
  }

  public async saveProactiveSettings(settings: ProactiveSettings): Promise<ProactiveSettings> {
    const text: string = await this.authorizedJson('/v1/settings/proactive', http.RequestMethod.PUT, JSON.stringify(settings));
    const parsed: ProactiveEnvelope = JSON.parse(text) as ProactiveEnvelope;
    if (parsed.settings !== undefined && parsed.settings !== null) {
      return parsed.settings;
    }
    return JSON.parse(text) as ProactiveSettings;
  }

  public async testNotification(): Promise<void> {
    await this.authorizedJson('/v1/notifications/test', http.RequestMethod.POST, '{}');
  }

  // ── Settings: Permissions, Models, Notify, Sources, Routines, Devices ──────

  public async fetchReviewSettings(): Promise<ReviewSettings> {
    const text: string = await this.authorizedJson('/v1/settings/review', http.RequestMethod.GET, '');
    const env: ReviewEnvelope = JSON.parse(text) as ReviewEnvelope;
    return env.settings;
  }

  public async saveReviewSettings(settings: ReviewSettings): Promise<ReviewSettings> {
    const clean: ReviewSettings = {
      external: settings.external,
      destructive: settings.destructive,
      mode: settings.mode,
      rules: settings.rules ?? [],
      allow: settings.allow ?? [],
      deny: settings.deny ?? []
    };
    const text: string = await this.authorizedJson('/v1/settings/review', http.RequestMethod.PUT, JSON.stringify(clean));
    const env: ReviewEnvelope = JSON.parse(text) as ReviewEnvelope;
    return env.settings;
  }

  public async fetchExecutionSettings(): Promise<ExecutionSettings> {
    const text: string = await this.authorizedJson('/v1/settings/execution', http.RequestMethod.GET, '');
    const env: ExecutionEnvelope = JSON.parse(text) as ExecutionEnvelope;
    return env.settings;
  }

  public async saveExecutionSettings(settings: ExecutionSettings): Promise<ExecutionSettings> {
    const clean: ExecutionSettings = {
      maxWorkers: settings.maxWorkers,
      foregroundSeconds: settings.foregroundSeconds,
      timeoutMinutes: settings.timeoutMinutes,
      blockedCommands: settings.blockedCommands ?? [],
      workspaceRoots: settings.workspaceRoots ?? [],
      sandbox: {
        mode: settings.sandbox.mode,
        image: settings.sandbox.image,
        network: settings.sandbox.network
      },
      environment: settings.environment
    };
    const text: string = await this.authorizedJson('/v1/settings/execution', http.RequestMethod.PUT, JSON.stringify(clean));
    const env: ExecutionEnvelope = JSON.parse(text) as ExecutionEnvelope;
    return env.settings;
  }

  public async fetchAccessSettings(): Promise<AccessSettings> {
    const text: string = await this.authorizedJson('/v1/settings/access', http.RequestMethod.GET, '');
    const env: AccessEnvelope = JSON.parse(text) as AccessEnvelope;
    return env.settings;
  }

  public async fetchCatalog(): Promise<CatalogResponse> {
    const text: string = await this.authorizedJson('/v1/catalog', http.RequestMethod.GET, '');
    const parsed: CatalogResponse = JSON.parse(text) as CatalogResponse;
    return {
      roles: Array.isArray(parsed.roles) ? parsed.roles : [],
      reasoningLevels: Array.isArray(parsed.reasoningLevels) ? parsed.reasoningLevels : []
    };
  }

  public async fetchProviders(): Promise<Array<ProviderItem>> {
    const text: string = await this.authorizedJson('/v1/providers', http.RequestMethod.GET, '');
    const env: ProvidersEnvelope = JSON.parse(text) as ProvidersEnvelope;
    return env.providers ?? [];
  }

  public async fetchProviderModels(providerId: string, roleId?: string): Promise<Array<string>> {
    const qs: string = roleId ? `?role=${encodeURIComponent(roleId)}` : '';
    const text: string = await this.authorizedJson(
      `/v1/providers/${encodeURIComponent(providerId)}/models${qs}`,
      http.RequestMethod.GET,
      ''
    );
    const res: ModelOptionsResponse = JSON.parse(text) as ModelOptionsResponse;
    return res.models ?? [];
  }

  public async fetchRoles(): Promise<RolesResponse> {
    const text: string = await this.authorizedJson('/v1/roles', http.RequestMethod.GET, '');
    const parsed: RolesResponse = JSON.parse(text) as RolesResponse;
    return {
      configs: parsed.configs ?? {},
      defaults: parsed.defaults ?? {},
      resolved: parsed.resolved ?? {}
    };
  }

  public async saveRole(roleId: string, config: RoleConfig): Promise<void> {
    await this.authorizedJson(`/v1/roles/${encodeURIComponent(roleId)}`, http.RequestMethod.PUT, JSON.stringify(config));
  }

  public async fetchUsage(days: number = 30): Promise<Array<UsageRow>> {
    const text: string = await this.authorizedJson(`/v1/usage?days=${days}`, http.RequestMethod.GET, '');
    const env: UsageEnvelope = JSON.parse(text) as UsageEnvelope;
    return env.rows ?? [];
  }

  public async fetchNotifySettings(): Promise<NotifySettings> {
    const text: string = await this.authorizedJson('/v1/settings/notifications', http.RequestMethod.GET, '');
    const env: NotifyEnvelope = JSON.parse(text) as NotifyEnvelope;
    return env.settings;
  }

  public async saveNotifySettings(patch: NotifyPatchPayload): Promise<NotifySettings> {
    const text: string = await this.authorizedJson('/v1/settings/notifications', http.RequestMethod.PUT, JSON.stringify(patch));
    const env: NotifyEnvelope = JSON.parse(text) as NotifyEnvelope;
    return env.settings;
  }

  public async fetchSources(): Promise<Array<SourceInfo>> {
    const text: string = await this.authorizedJson('/v1/sources', http.RequestMethod.GET, '');
    const env: SourcesEnvelope = JSON.parse(text) as SourcesEnvelope;
    return env.sources ?? [];
  }

  public async saveSource(sourceId: string, enabled: boolean, config: Record<string, Object>): Promise<Array<SourceInfo>> {
    const payload: SourceUpdatePayload = { enabled: enabled, config: config };
    const text: string = await this.authorizedJson(
      `/v1/sources/${encodeURIComponent(sourceId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(payload)
    );
    const env: SourcesEnvelope = JSON.parse(text) as SourcesEnvelope;
    return env.sources ?? [];
  }

  public async pollSourceNow(sourceId: string): Promise<Array<SourceInfo>> {
    const text: string = await this.authorizedJson(
      `/v1/sources/${encodeURIComponent(sourceId)}/poll`,
      http.RequestMethod.POST,
      '{}'
    );
    const env: SourcesEnvelope = JSON.parse(text) as SourcesEnvelope;
    return env.sources ?? [];
  }

  public async fetchRoutines(): Promise<Array<RoutineItem>> {
    const text: string = await this.authorizedJson('/v1/routines', http.RequestMethod.GET, '');
    const env: RoutinesEnvelope = JSON.parse(text) as RoutinesEnvelope;
    return env.routines ?? [];
  }

  public async toggleRoutine(routineId: string, enabled: boolean): Promise<void> {
    const payload: RoutineTogglePayload = { enabled: enabled };
    await this.authorizedJson(
      `/v1/routines/${encodeURIComponent(routineId)}`,
      http.RequestMethod.PUT,
      JSON.stringify(payload),
      'PATCH'
    );
  }

  public async runRoutineNow(routineId: string): Promise<void> {
    await this.authorizedJson(`/v1/routines/${encodeURIComponent(routineId)}/run`, http.RequestMethod.POST, '{}');
  }

  public async fetchAuthStatus(): Promise<AuthStatusSummary> {
    const text: string = await this.authorizedJson('/v1/auth/status', http.RequestMethod.GET, '');
    return JSON.parse(text) as AuthStatusSummary;
  }

  public async fetchDevices(): Promise<Array<DeviceSummary>> {
    const text: string = await this.authorizedJson('/v1/devices', http.RequestMethod.GET, '');
    const env: DevicesEnvelope = JSON.parse(text) as DevicesEnvelope;
    return env.devices ?? [];
  }

  public async revokeDevice(deviceId: string): Promise<void> {
    await this.authorizedJson(`/v1/devices/${encodeURIComponent(deviceId)}`, http.RequestMethod.DELETE, '');
  }

  public async fetchSessions(): Promise<Array<SessionSummary>> {
    const text: string = await this.authorizedJson('/v1/sessions', http.RequestMethod.GET, '');
    const env: SessionsEnvelope = JSON.parse(text) as SessionsEnvelope;
    return env.sessions ?? [];
  }

  public async revokeSession(sessionId: string): Promise<void> {
    await this.authorizedJson(`/v1/sessions/${encodeURIComponent(sessionId)}`, http.RequestMethod.DELETE, '');
  }

  // ── SSE Realtime Stream ────────────────────────────────────────────────────

  private sseGen: number = 0;

  public startEventsStream(callbacks: SseEventCallbacks): void {
    if (this.baseUrl.length === 0 || this.accessToken.length === 0) {
      return;
    }
    this.stopEventsStream();
    this.sseRunning = true;
    this.sseBackoffMs = 1000;
    this.scheduleProactiveRefresh();
    this.openSseConnection(callbacks);
  }

  public stopEventsStream(): void {
    this.sseRunning = false;
    this.sseGen += 1;
    this.clearProactiveRefresh();
    this.clearSseHeartbeat();
    if (this.sseTimerId >= 0) {
      clearTimeout(this.sseTimerId);
      this.sseTimerId = -1;
    }
    if (this.sseRequest !== null) {
      try {
        this.sseRequest.destroy();
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'SSE destroy warning');
      }
      this.sseRequest = null;
    }
  }

  private clearSseHeartbeat(): void {
    if (this.sseHeartbeatTimerId >= 0) {
      clearInterval(this.sseHeartbeatTimerId);
      this.sseHeartbeatTimerId = -1;
    }
  }

  private startSseHeartbeat(callbacks: SseEventCallbacks, expectedGen: number, req: http.HttpRequest): void {
    this.clearSseHeartbeat();
    this.sseLastActivityAt = Date.now();
    // Daemon emits SSE `ping` every 20s; reconnect automatically if silent for >45s (half-open socket recovery).
    this.sseHeartbeatTimerId = setInterval(() => {
      if (!this.sseRunning || expectedGen !== this.sseGen) {
        this.clearSseHeartbeat();
        return;
      }
      if (Date.now() - this.sseLastActivityAt > 45000) {
        hilog.warn(DOMAIN, TAG, 'SSE heartbeat timeout, reconnecting stream');
        this.clearSseHeartbeat();
        this.cleanupSseRequest(req);
        this.sseBackoffMs = 1000;
        this.scheduleSseReconnect(callbacks, expectedGen);
      }
    }, 10000);
  }

  private openSseConnection(callbacks: SseEventCallbacks): void {
    if (!this.sseRunning || this.baseUrl.length === 0) {
      return;
    }
    const myGen: number = ++this.sseGen;
    let closedOnce: boolean = false;
    const req: http.HttpRequest = http.createHttp();
    this.sseRequest = req;
    const parser: SseParser = new SseParser();

    const handleTerminalClose = (statusCode: number): void => {
      if (closedOnce || myGen !== this.sseGen) {
        return;
      }
      closedOnce = true;
      this.clearSseHeartbeat();
      this.cleanupSseRequest(req);
      if (!this.sseRunning) {
        return;
      }
      if (statusCode === 401) {
        this.refreshSingleFlight()
          .then(() => {
            if (this.sseRunning && myGen === this.sseGen) {
              this.scheduleProactiveRefresh();
              this.openSseConnection(callbacks);
            }
          })
          .catch(() => {
            this.sseRunning = false;
            callbacks.onDisconnected(true);
          });
        return;
      }
      if (statusCode === 403) {
        this.sseRunning = false;
        callbacks.onDisconnected(true);
        return;
      }
      this.scheduleSseReconnect(callbacks, myGen);
    };

    const handleFrame = (frame: SseFrame): void => {
      if (myGen !== this.sseGen) {
        return;
      }
      this.consumeSseFrameCursor(frame);
      if (frame.eventType === 'ready') {
        this.sseBackoffMs = 1000;
        callbacks.onReady(NuonuoClient.parseReadyInfo(frame.data));
      }
      callbacks.onFrame(frame);
    };

    req.on('dataReceive', (chunk: ArrayBuffer) => {
      if (myGen !== this.sseGen) {
        return;
      }
      this.sseLastActivityAt = Date.now();
      parser.feed(chunk, (frame: SseFrame) => {
        handleFrame(frame);
      });
    });

    req.on('dataEnd', () => {
      if (myGen !== this.sseGen) {
        return;
      }
      parser.flush((frame: SseFrame) => {
        handleFrame(frame);
      });
      // Do NOT call handleTerminalClose(0) here: requestInStream's Promise always resolves with the real HTTP statusCode
      // (including 401 on expired access tokens), avoiding the 20ms timer race that previously swallowed 401 refreshes.
    });

    const launchStream = (token: string): void => {
      if (!this.sseRunning || myGen !== this.sseGen) {
        this.cleanupSseRequest(req);
        return;
      }
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        header: buildSseHeaders(token, this.sseLastEventId),
        readTimeout: 0,
        connectTimeout: 15000,
        usingCache: false
      };

      this.startSseHeartbeat(callbacks, myGen, req);
      req.requestInStream(`${this.baseUrl}/v1/events`, options)
        .then((code: number) => {
          if (code >= 200 && code < 300) {
            this.sseBackoffMs = 1000;
          }
          handleTerminalClose(code);
        })
        .catch((err: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'SSE stream error code=%{public}d', err.code);
          handleTerminalClose(0);
        });
    };

    if (!this.hasSessionToken()) {
      this.refreshSingleFlight()
        .then((fresh: string) => {
          this.scheduleProactiveRefresh();
          launchStream(fresh);
        })
        .catch((err: Object) => {
          const fatal: boolean = err instanceof NuonuoApiError && (err.status === 401 || err.status === 403);
          this.cleanupSseRequest(req);
          if (fatal) {
            this.sseRunning = false;
            callbacks.onDisconnected(true);
          } else {
            this.scheduleSseReconnect(callbacks, myGen);
          }
        });
    } else {
      launchStream(this.accessToken);
    }
  }

  private consumeSseFrameCursor(frame: SseFrame): void {
    if (frame.id.length > 0 && StateCursor.isValid(frame.id)) {
      this.sseLastEventId = StateCursor.merge(this.sseLastEventId, frame.id);
      return;
    }
    if (frame.eventType === 'ready' || frame.eventType === 'reset') {
      const cursor: string = StateCursor.extractControlCursor(frame.data);
      if (cursor.length > 0) {
        this.sseLastEventId = StateCursor.merge(this.sseLastEventId, cursor);
      }
    }
  }

  private static parseReadyInfo(data: string): SseReadyInfo {
    const payload: SseControlPayload | null = StateCursor.parseControlPayload(data);
    if (payload === null) {
      const empty: SseReadyInfo = { bootId: '', cursor: '', replayed: false };
      return empty;
    }
    const info: SseReadyInfo = {
      bootId: typeof payload.bootId === 'string' ? payload.bootId : '',
      cursor: typeof payload.cursor === 'string' ? payload.cursor : '',
      replayed: payload.replayed === true
    };
    return info;
  }

  private cleanupSseRequest(req: http.HttpRequest): void {
    try {
      req.destroy();
    } catch (error) {
      // ignore
    }
    if (this.sseRequest === req) {
      this.sseRequest = null;
    }
  }

  private scheduleSseReconnect(callbacks: SseEventCallbacks, expectedGen: number): void {
    if (!this.sseRunning || expectedGen !== this.sseGen) {
      return;
    }
    callbacks.onDisconnected(false);
    if (this.sseTimerId >= 0) {
      clearTimeout(this.sseTimerId);
    }
    const delay: number = this.sseBackoffMs;
    this.sseBackoffMs = Math.min(20000, Math.round(this.sseBackoffMs * 1.8));
    this.sseTimerId = setTimeout(() => {
      this.sseTimerId = -1;
      if (this.sseRunning && expectedGen === this.sseGen) {
        this.openSseConnection(callbacks);
      }
    }, delay);
  }

  // ── Internal HTTP Transport ────────────────────────────────────────────────

  private async authorizedJson(
    path: string,
    method: http.RequestMethod,
    body: string,
    methodOverride?: string
  ): Promise<string> {
    if (this.baseUrl.length === 0) {
      throw new NuonuoApiError(0, 'unconfigured', '尚未连接服务端');
    }
    if (!this.hasSessionToken()) {
      await this.refreshSingleFlight();
    }
    let res: HttpResultEnvelope = await this.rawRequest(
      `${this.baseUrl}${path}`,
      method,
      body,
      this.accessToken,
      methodOverride
    );
    if (res.statusCode === 401) {
      const freshToken: string = await this.refreshSingleFlight();
      res = await this.rawRequest(
        `${this.baseUrl}${path}`,
        method,
        body,
        freshToken,
        methodOverride
      );
    }
    if (res.statusCode === 204) {
      return '';
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.bodyText);
    }
    return res.bodyText;
  }

  private async authorizedBinaryEnvelope(
    path: string,
    method: http.RequestMethod,
    body: string,
    acceptHeader: string = '*/*'
  ): Promise<BinaryResultEnvelope> {
    if (this.baseUrl.length === 0) {
      throw new NuonuoApiError(0, 'unconfigured', '尚未连接服务端');
    }
    if (!this.hasSessionToken()) {
      await this.refreshSingleFlight();
    }
    let res: BinaryResultEnvelope = await this.rawBinaryRequest(
      `${this.baseUrl}${path}`,
      method,
      body,
      this.accessToken,
      acceptHeader
    );
    if (res.statusCode === 401) {
      const freshToken: string = await this.refreshSingleFlight();
      res = await this.rawBinaryRequest(
        `${this.baseUrl}${path}`,
        method,
        body,
        freshToken,
        acceptHeader
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw extractApiError(res.statusCode, res.errorText);
    }
    return res;
  }

  private async authorizedBinary(
    path: string,
    method: http.RequestMethod,
    body: string
  ): Promise<ArrayBuffer> {
    const res: BinaryResultEnvelope = await this.authorizedBinaryEnvelope(path, method, body, '*/*');
    return res.data;
  }

  private async authorizedImageBinary(path: string): Promise<ArrayBuffer> {
    const res: BinaryResultEnvelope = await this.authorizedBinaryEnvelope(
      path,
      http.RequestMethod.GET,
      '',
      'image/png, image/jpeg, image/webp, image/*;q=0.9, */*;q=0.5'
    );
    if (res.statusCode === 204 || res.data.byteLength < 8) {
      hilog.warn(
        DOMAIN,
        TAG,
        'Screenshot empty payload status=%{public}d bytes=%{public}d',
        res.statusCode,
        res.data.byteLength
      );
      throw new NuonuoApiError(res.statusCode, 'empty_payload', '远端画面为空或尚未就绪');
    }
    const check: ImagePayloadCheck = BrowserHelper.validateImagePayload(res.data, res.contentType);
    if (!check.valid) {
      hilog.warn(
        DOMAIN,
        TAG,
        'Screenshot invalid image payload status=%{public}d bytes=%{public}d reason=%{public}s ct=%{public}s',
        res.statusCode,
        res.data.byteLength,
        check.reason,
        res.contentType
      );
      if (check.reason === 'non_image_payload') {
        const preview: string = decodeUtf8Preview(res.data, 1024);
        const maybeApiErr: NuonuoApiError = extractApiError(res.statusCode, preview);
        if (maybeApiErr.code !== 'http') {
          throw maybeApiErr;
        }
        throw new NuonuoApiError(res.statusCode, 'non_image_payload', '服务端返回了非图片画面响应');
      }
      throw new NuonuoApiError(res.statusCode, check.reason, '暂不支持当前远端画面格式');
    }
    return res.data;
  }

  private async rawRequest(
    url: string,
    method: http.RequestMethod,
    body: string,
    token: string,
    methodOverride?: string
  ): Promise<HttpResultEnvelope> {
    const req: http.HttpRequest = http.createHttp();
    const isPatch: boolean = methodOverride === 'PATCH';
    const headers: Record<string, string> = buildJsonHeaders(token);
    const options: http.HttpRequestOptions = {
      method: isPatch ? http.RequestMethod.PUT : method,
      customMethod: isPatch ? 'PATCH' : undefined,
      header: headers,
      extraData: body.length > 0 ? body : undefined,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 12000,
      readTimeout: 30000,
      usingCache: false
    };
    try {
      const resp: http.HttpResponse = await req.request(url, options);
      if (isPatch && (resp.responseCode === 404 || resp.responseCode === 405)) {
        // Fallback for HarmonyOS API 12-22 where customMethod is ignored and PUT was sent instead of PATCH
        return await this.rawPatchViaPostOverride(url, body, token);
      }
      const bodyStr: string = typeof resp.result === 'string'
        ? resp.result
        : (resp.result !== undefined && resp.result !== null ? JSON.stringify(resp.result) : '');
      const envelope: HttpResultEnvelope = {
        statusCode: resp.responseCode,
        bodyText: bodyStr
      };
      return envelope;
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      if (isPatch && be.code === 401) {
        return await this.rawPatchViaPostOverride(url, body, token);
      }
      const msg: string = formatNetworkError(be);
      throw new NuonuoApiError(0, 'network', msg);
    } finally {
      req.destroy();
    }
  }

  private async rawPatchViaPostOverride(
    url: string,
    body: string,
    token: string
  ): Promise<HttpResultEnvelope> {
    const req: http.HttpRequest = http.createHttp();
    const headers: Record<string, string> = buildJsonHeaders(token);
    headers['X-HTTP-Method-Override'] = 'PATCH';
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: body.length > 0 ? body : undefined,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 12000,
      readTimeout: 30000,
      usingCache: false
    };
    try {
      const resp: http.HttpResponse = await req.request(url, options);
      const bodyStr: string = typeof resp.result === 'string'
        ? resp.result
        : (resp.result !== undefined && resp.result !== null ? JSON.stringify(resp.result) : '');
      const envelope: HttpResultEnvelope = {
        statusCode: resp.responseCode,
        bodyText: bodyStr
      };
      return envelope;
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      const msg: string = formatNetworkError(be);
      throw new NuonuoApiError(0, 'network', msg);
    } finally {
      req.destroy();
    }
  }

  private async rawBinaryRequest(
    url: string,
    method: http.RequestMethod,
    body: string,
    token: string,
    acceptHeader: string = '*/*'
  ): Promise<BinaryResultEnvelope> {
    const req: http.HttpRequest = http.createHttp();
    const headers: Record<string, string> = {
      'Accept': acceptHeader,
      'Cache-Control': 'no-cache',
      'Authorization': `Bearer ${token}`
    };
    if (body.length > 0) {
      headers['Content-Type'] = 'application/json';
    }
    const options: http.HttpRequestOptions = {
      method: method,
      header: headers,
      extraData: body.length > 0 ? body : undefined,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: 12000,
      readTimeout: 30000,
      maxLimit: 20 * 1024 * 1024,
      usingCache: false
    };
    try {
      const resp: http.HttpResponse = await req.request(url, options);
      const buf: ArrayBuffer = extractBinaryBuffer(resp.result);
      const contentType: string = extractHeaderContentType(resp.header);
      let errText: string = '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        if (typeof resp.result === 'string') {
          errText = resp.result;
        } else {
          errText = decodeUtf8Preview(buf, 2048);
        }
        hilog.warn(
          DOMAIN,
          TAG,
          'Binary HTTP non-2xx status=%{public}d bytes=%{public}d ct=%{public}s',
          resp.responseCode,
          buf.byteLength,
          contentType
        );
      }
      const env: BinaryResultEnvelope = {
        statusCode: resp.responseCode,
        data: buf,
        contentType: contentType,
        errorText: errText
      };
      return env;
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'Binary HTTP network error code=%{public}d', be.code ?? 0);
      const msg: string = formatNetworkError(be);
      throw new NuonuoApiError(0, 'network', msg);
    } finally {
      req.destroy();
    }
  }

  private buildMultipartBody(
    boundary: string,
    fileName: string,
    mimeType: string,
    fileBytes: Uint8Array,
    conversationId?: string
  ): ArrayBuffer {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const parts: Array<Uint8Array> = [];

    if (conversationId && conversationId.length > 0) {
      const convPart: string =
        `--${boundary}\r\n` +
        `Content-Disposition: form-data; name="conversation"\r\n\r\n` +
        `${conversationId}\r\n`;
      parts.push(encoder.encodeInto(convPart));
    }

    const safeName: string = fileName.replace(/"/g, '_');
    const safeMime: string = mimeType.length > 0 ? mimeType : 'application/octet-stream';
    const fileHeader: string =
      `--${boundary}\r\n` +
      `Content-Disposition: form-data; name="file"; filename="${safeName}"\r\n` +
      `Content-Type: ${safeMime}\r\n\r\n`;
    parts.push(encoder.encodeInto(fileHeader));
    parts.push(fileBytes);
    parts.push(encoder.encodeInto(`\r\n--${boundary}--\r\n`));

    let totalLen: number = 0;
    for (let i: number = 0; i < parts.length; i++) {
      totalLen += parts[i].byteLength;
    }
    const merged: Uint8Array = new Uint8Array(totalLen);
    let offset: number = 0;
    for (let i: number = 0; i < parts.length; i++) {
      merged.set(parts[i], offset);
      offset += parts[i].byteLength;
    }
    return merged.buffer;
  }

  private async rawMultipartUpload(
    path: string,
    boundary: string,
    bodyBuffer: ArrayBuffer,
    token: string
  ): Promise<HttpResultEnvelope> {
    const req: http.HttpRequest = http.createHttp();
    const headers: Record<string, string> = {
      'Content-Type': `multipart/form-data; boundary=${boundary}`,
      'Accept': 'application/json',
      'Authorization': `Bearer ${token}`
    };
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: bodyBuffer,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: 20000,
      readTimeout: 60000,
      usingCache: false
    };
    try {
      const resp: http.HttpResponse = await req.request(`${this.baseUrl}${path}`, options);
      const bodyStr: string = typeof resp.result === 'string' ? resp.result : JSON.stringify(resp.result);
      return { statusCode: resp.responseCode, bodyText: bodyStr };
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      throw new NuonuoApiError(0, 'network', be.message ? `上传失败：${be.message}` : '上传网络错误');
    } finally {
      req.destroy();
    }
  }
}
