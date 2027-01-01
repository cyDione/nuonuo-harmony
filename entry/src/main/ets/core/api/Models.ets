// Nuonuo Protocol 2.0 (v1) Strict ArkTS Data Models
// Strictly consumes public /v1/* HTTP & SSE protocol (x-nuonuo-protocol: 2.0).

export enum RootTab {
  CHAT = 0,
  FEED = 1,
  PROGRESS = 2
}

export enum CompanionSheetTab {
  ACTIVITY = 0,
  BROWSER = 1,
  IDENTITY = 2
}

export class MochiStatus {
  public static readonly IDLE: string = 'idle';
  public static readonly LISTENING: string = 'listening';
  public static readonly RECORDING: string = 'recording';
  public static readonly THINKING: string = 'thinking';
  public static readonly WORKING: string = 'working';
  public static readonly SPEAKING: string = 'speaking';
  public static readonly SUCCESS: string = 'success';
  public static readonly HAPPY: string = 'happy';
  public static readonly ERROR: string = 'error';
  public static readonly ALERT: string = 'alert';
  public static readonly SLEEPING: string = 'sleeping';
  public static readonly SLEEP: string = 'sleep';
}

export class SecondaryRoutes {
  public static readonly SETTINGS: string = 'settings_hub';
  public static readonly MAIN_CHAT: string = 'main_chat';
  public static readonly SIDE_CHAT: string = 'side_chat';
  public static readonly CONNECT: string = 'connect_server';
  public static readonly LIBRARY: string = 'artifact_library';
  public static readonly ARTIFACT_PREVIEW: string = 'artifact_preview';
  public static readonly PERMISSIONS: string = 'permissions_safety';
  public static readonly MODEL_ROUTING: string = 'model_routing';
  public static readonly MOOD_DETAIL: string = 'mood_detail';
  public static readonly MEMORIES: string = 'settings_memories';
  public static readonly SOURCES_ROUTINES: string = 'sources_routines';
  public static readonly DEVICES_SESSIONS: string = 'devices_sessions';
  public static readonly APPEARANCE: string = 'appearance_interaction';
  public static readonly PROACTIVE: string = 'settings_proactive';
  public static readonly SKILLS: string = 'settings_skills';
  public static readonly PROVIDERS: string = 'settings_providers';
  public static readonly USAGE: string = 'settings_usage';
  public static readonly NOTIFICATIONS: string = 'settings_notifications';
  public static readonly ROUTINES: string = 'settings_routines';
  public static readonly BROWSER_TAKEOVER: string = 'browser_takeover';
}

export interface TranscribeResponse {
  text: string;
  language?: string;
}

export interface LocalUiPrefs {
  themeModeOverride: string; // 'auto' | 'light' | 'dark'
  quietGuardEnabled: boolean;
  quietGuardFrom: string;
  quietGuardTo: string;
  handMode: string;
  userSplitWidthVp: number;
  fontScaleStep: number; // 0 = 紧凑, 1 = 标准, 2 = 适中, 3 = 偏大, 4 = 特大
  fontScaleV2?: boolean;
  clientAccent?: string; // 'berry' | 'ink' | 'mint' | 'sea' | 'grape' | 'slate'
  reduceMotion?: boolean;
  briefEnabled?: boolean;
  briefWeekdaysOnly?: boolean;
  localPreviewMode?: boolean;
  hdsMaterialTier?: string; // 'low' | 'medium' | 'high' (default 'high' = EXQUISITE)
  dirtyClientPrefs?: Array<string>;
}

export interface NavRouteParam {
  conversationId: string;
  title: string;
  artifactId?: string;
  fileSize?: number;
  mime?: string;
  browserKey?: string;
  browserReason?: string;
  browserInitialUrl?: string;
  browserHasDesktop?: boolean;
  browserComputerId?: string;
  ticketId?: string;
}

// ── Auth & Server Registry ───────────────────────────────────────────────────

export interface ApiErrorBody {
  code?: string;
  message?: string;
}

export interface ApiErrorEnvelope {
  error?: ApiErrorBody;
}

export interface DeviceRegistrationPayload {
  name: string;
  kind: string;
  platform: string;
  display: string;
}

export interface AuthMethodsCapabilities {
  pairing: boolean;
  password: boolean;
  passkey: boolean;
  passkeyConfigured?: boolean;
}

export interface ServerBrief {
  name: string;
  version: string;
  webUi?: boolean;
}

export interface AuthMethodsResponse {
  protocol: string;
  server: ServerBrief;
  webUi: boolean;
  methods: AuthMethodsCapabilities;
}

export interface DeviceSummary {
  id: string;
  name: string;
  kind: string;
  platform?: string;
  display?: string;
  scopes: Array<string>;
  createdAt?: number;
  lastSeenAt?: number | null;
  revokedAt?: number | null;
}

export interface SessionSummary {
  id: string;
  familyId?: string;
  deviceId: string;
  createdAt?: number;
  rotatedAt?: number | null;
  expiresAt?: number;
  revokedAt?: number | null;
  ip?: string | null;
  userAgent?: string | null;
}

export interface AuthTokenBundle {
  protocol: string;
  accessToken: string;
  expiresIn: number;
  expiresAt: number;
  refreshToken: string;
  refreshExpiresAt: number;
  device: DeviceSummary;
  session: SessionSummary;
}

export interface PairExchangeRequest {
  code: string;
  device: DeviceRegistrationPayload;
}

export interface PasswordLoginRequest {
  password: string;
  device: DeviceRegistrationPayload;
}

export interface RefreshTokenRequest {
  refreshToken: string;
}

export interface AssistantIdentity {
  name: string;
  avatar: string;
  color: string;
  language: string;
}

export interface ServerLimits {
  maxUpload: number;
  maxText: number;
}

export interface HelloResponse {
  protocol: string;
  server: ServerBrief;
  assistant: AssistantIdentity;
  device: DeviceSummary;
  sessionId: string;
  mainConversationId: string;
  features: Array<string>;
  limits: ServerLimits;
}

export interface ServerProfile {
  id: string;
  name: string;
  hostLabel: string;
  baseUrl: string;
  version: string;
  assistantName: string;
  assistantColor: string;
}

export interface ResourceTicketRequest {
  path: string;
  maxUses: number;
}

export interface ResourceTicketResponse {
  ticket: string;
  expiresAt: number;
}

export interface AuthStatusSummary {
  hasPassword: boolean;
  passkeyCount: number;
  activeDevices: number;
  activeSessions: number;
}

export interface HealthResponse {
  ok: boolean;
  version: string;
  protocol?: string;
  webUi?: boolean;
  uptimeMs?: number;
}

// ── SSE ──────────────────────────────────────────────────────────────────────

export interface SseFrame {
  eventType: string;
  data: string;
  /** SSE `id:` field carrying the `<bootId>:<seq>` event cursor; empty when absent. */
  id: string;
}

export interface SseControlPayload {
  bootId?: string;
  cursor?: string;
  reason?: string;
  replayed?: boolean;
  protocol?: string;
  device?: string;
  sessionId?: string;
}

// ── Conversations & Messages ─────────────────────────────────────────────────

export interface ConversationMeta {
  url?: string;
}

export interface ConversationItem {
  id: string;
  title: string;
  main?: boolean;
  pinned: boolean;
  archived: boolean;
  createdAt: number;
  updatedAt: number;
  lastMessage?: string | null;
  source?: string;
  origin?: string;
  threadId?: string | null;
  meta?: ConversationMeta;
  unread?: number;
  lastReadAt?: number;
}

export interface StopConversationResult {
  ok: boolean;
  stoppedTickets: Array<string>;
  cancelledRouter: boolean;
}

export interface AttachmentItem {
  id: string;
  name: string;
  mime: string;
  size: number;
}

export interface MessageTaskRef {
  id: string;
  title: string;
  state: string;
}

export interface MessageLegacyCardMeta {
  type?: string;
}

export interface MessageResultFileRef {
  id: string;
  name: string;
  mime?: string;
  size: number;
}

export interface MessageDeliveryResult {
  ticketId?: string;
  title?: string;
  summary?: string;
  files?: Array<MessageResultFileRef>;
}

export interface FollowupResultMeta {
  id: string;
  version: number;
  kind: string; // 'draft' | 'draft_failed' | 'needs_decision' | 'unverifiable' | future values
  status: string;
  targetEmail: string;
  targetLabel: string;
  subject: string;
  threadUrl?: string | null;
  dueAt: number;
  timezone: string;
  lastVerifiedAt: number;
  outcomeReason?: string | null;
  detail?: string | null;
  draftFailed?: boolean;
  expired?: boolean;
  resentAnchorMessageId?: string;
  resentAnchorSentAt?: number;
  recommendedDueAt?: number;
  recommendedReason?: string;
}

export interface MessageMeta {
  bubbles?: Array<string>;
  attachments?: Array<AttachmentItem>;
  result?: MessageDeliveryResult;
  kind?: string;
  count?: number;
  summary?: string;
  recalled?: boolean;
  card?: MessageLegacyCardMeta;
  credentialRequestId?: string;
  followup?: FollowupResultMeta;
}

export interface SurfaceTimelineItem {
  time: string;
  end?: string;
  title: string;
  subtitle?: string;
  highlight?: boolean;
}

export interface SurfaceChoiceOption {
  value: string;
  label: string;
  description?: string;
  meta?: string;
  price?: number;
}

export interface SurfaceActionItem {
  id: string;
  label: string;
  style?: string; // 'primary' | 'secondary' | 'ghost'
}

export interface SurfaceComponentNode {
  id: string;
  component: string;
  title?: string;
  subtitle?: string;
  badge?: string;
  tone?: string;
  children?: Array<string>;
  gap?: string;
  align?: string;
  wrap?: boolean;
  text?: string;
  variant?: string;
  label?: string;
  value?: string;
  sublabel?: string;
  mono?: boolean;
  emptyText?: string;
  items?: Array<SurfaceTimelineItem>;
  name?: string;
  address?: string;
  note?: string;
  url?: string;
  bind?: string;
  multiple?: boolean;
  options?: Array<SurfaceChoiceOption>;
  description?: string;
  min?: number;
  max?: number;
  step?: number;
  unit?: string;
  prefix?: string;
  mode?: string;
  placeholder?: string;
  multiline?: boolean;
  actions?: Array<SurfaceActionItem>;
}

export interface SurfaceResolution {
  actionId: string;
  label: string;
  values: Record<string, Object | null>;
  summary: string;
  at: number;
}

export interface NuonuoSurface {
  version: string;
  surfaceId: string;
  catalogId: string;
  root: string;
  components: Array<SurfaceComponentNode>;
  dataModel: Record<string, Object | null>;
  interactive: boolean;
  status?: string; // 'pending' | 'submitted'
  resolution?: SurfaceResolution;
}

export interface SurfaceCatalogLimits {
  maxComponents: number;
  maxDepth: number;
}

export interface SurfaceCatalogResponse {
  catalogId: string;
  protocolVersion?: string;
  version?: string;
  limits: SurfaceCatalogLimits;
  components: Array<string>;
  functions: Array<string>;
}

export interface SurfaceActionRequest {
  actionId: string;
  values: Record<string, Object | null>;
}

export interface SurfaceActionResponse {
  ok?: boolean;
  surface: NuonuoSurface;
  resolution?: SurfaceResolution;
  deliveredTo?: Array<string>;
  messageIds?: Array<string>;
  ticketId?: string;
}

// ── Credentials & Secure Credential Input Cards (credentials.v1) ─────────────

export interface CredentialAuthConfig {
  scheme: string; // 'bearer' | 'header' | 'basic' | future values
  headerName?: string;
}

/** Non-secret metadata of a saved credential; secret values never leave the server's encrypted store. */
export interface CredentialView {
  id: string;
  name?: string;
  service?: string;
  kind?: string; // 'api_key' | 'login' | future values
  account?: string | null;
  hosts?: Array<string>;
  authConfig?: CredentialAuthConfig;
  policy?: string; // 'ask' | 'always' | future values
  secretHint?: string;
  hasSecret?: boolean;
  lastUsedAt?: number | null;
  createdAt?: number;
  updatedAt?: number;
}

/** Deterministic target of a secure credential input card (`crq_*`). Unknown target types stay forward-compatible. */
export interface CredentialTarget {
  type?: string; // 'vault' | 'source' | 'plugin' | 'mcp' | future values
  kind?: string;
  name?: string;
  service?: string;
  hosts?: Array<string>;
  authConfig?: CredentialAuthConfig;
  credentialId?: string;
  sourceId?: string;
  sourceTitle?: string;
  pluginId?: string;
  pluginName?: string;
  fieldKey?: string;
  fieldLabel?: string;
  serverName?: string;
  slot?: string; // 'env' | 'header'
  key?: string;
}

/** Redacted credential request metadata. Optional fields tolerate older servers and unknown future fields. */
export interface CredentialRequestView {
  id: string;
  conversationId?: string;
  ticketId?: string | null;
  sessionId?: string | null;
  title?: string;
  reason?: string;
  target?: CredentialTarget;
  accountPreset?: string | null;
  status?: string; // 'pending' | 'submitted' | 'cancelled' | 'expired' | future values
  grantScope?: string | null; // 'once' | 'always' | null
  credentialId?: string | null;
  resolvedSummary?: string | null;
  decidedBy?: string | null;
  createdAt?: number;
  resolvedAt?: number | null;
  /** True only for an admin device when the request is still pending. */
  canSubmit?: boolean;
}

export interface AuthorizedSourceBrief {
  id: string;
  title?: string;
  account?: string;
}

export interface CredentialsConnections {
  providersCount?: number;
  authorizedSources?: Array<AuthorizedSourceBrief>;
  mcpCount?: number;
}

export interface CredentialsResponse {
  credentials?: Array<CredentialView>;
  connections?: CredentialsConnections;
}

export interface CredentialSubmitPayload {
  account?: string;
  secret: string;
  grant?: string; // 'once' | 'always'
}

export interface CredentialRequestSubmitResponse {
  request: CredentialRequestView;
  credential?: CredentialView;
}

export interface CredentialCancelPayload {
  reason?: string;
}

export interface CredentialRequestCancelResponse {
  request: CredentialRequestView;
}

export interface StateRouterStatus {
  state?: string;
}

export interface StateTicketSummary {
  id: string;
  conversationId?: string | null;
  title?: string;
  stage?: string;
  sessionState?: string;
  updatedAt?: number;
}

/** Lightweight `/v1/state` snapshot; credential fields are optional for older servers. */
export interface StateSnapshot {
  cursor?: string;
  bootId?: string;
  serverTime?: number;
  router?: StateRouterStatus;
  activeTickets?: Array<StateTicketSummary>;
  pendingApprovals?: Array<ApprovalItem>;
  pendingCredentialRequests?: Array<CredentialRequestView>;
}

export interface ChatMessage {
  id: string;
  conversationId: string;
  role: string; // 'user' | 'assistant' | 'system' | 'event'
  content: string;
  text?: string;
  createdAt: number;
  ticketId?: string | null;
  triggerId?: string | null;
  attachments?: Array<AttachmentItem>;
  taskId?: string | null;
  task?: MessageTaskRef | null;
  final?: boolean;
  recalled?: boolean;
  meta?: MessageMeta;
  surface?: NuonuoSurface | null;
  credentialRequest?: CredentialRequestView | null;
  // Client-only transient fields
  streaming?: boolean;
  clientId?: string;
  sendFailed?: boolean;
  errorText?: string;
}

export interface CreateConversationRequest {
  title?: string;
}

export interface PatchConversationRequest {
  title?: string;
  pinned?: boolean;
  archived?: boolean;
}

export interface SendMessageRequest {
  text: string;
  content: string;
  clientId: string;
  attachments?: Array<string>;
  replyTo?: string;
}

export interface SpeechRequest {
  text: string;
  format?: string;
}

// ── Approvals, Grants & Audit ────────────────────────────────────────────────

export interface ApprovalCardRow {
  label: string;
  value: string;
}

export interface ApprovalCard {
  title: string;
  note?: string;
  rows: Array<ApprovalCardRow>;
  confirm: string;
}

export interface ApprovalItem {
  id: string;
  ticketId: string;
  taskId?: string;
  task?: string | null;
  tool: string;
  action: string;
  command?: string;
  risk: string;
  reason: string;
  createdAt: number;
  card?: ApprovalCard | null;
  standing?: boolean;
  /** True when this approval asks to use a saved credential (仅本次 / 永久允许). */
  credentialUse?: boolean;
  credentialWrite?: boolean;
  credentialException?: boolean;
  adminOnly?: boolean;
}

export interface ApprovalDecisionRequest {
  approve: boolean;
  note?: string;
  scope?: string; // 'once' | 'task' | 'always'
}

// ── GET /v1/state Reconnect Snapshot ─────────────────────────────────────────

export interface V1StateRouter {
  state: string; // 'running' | 'idle'
}

export interface V1StateTicketSummary {
  id: string;
  conversationId: string | null;
  title: string;
  stage: string;
  sessionState: string; // 'running' | 'idle'
  updatedAt: number;
}

export interface V1StateSnapshot {
  cursor: string;
  bootId: string;
  serverTime: number;
  router: V1StateRouter;
  activeTickets: Array<V1StateTicketSummary>;
  pendingApprovals: Array<ApprovalItem>;
  /** Optional for older servers; only populated when `credentials.v1` is advertised. */
  pendingCredentialRequests?: Array<CredentialRequestView>;
}

export interface GrantItem {
  id: string;
  ticketId: string;
  label: string;
  title: string;
  createdAt: number;
  standing: boolean;
}

export interface AuditEntry {
  id: number;
  at: number;
  ticketId: string | null;
  actor: string;
  action: string;
  tool: string | null;
  input: string | null;
  risk: string | null;
  decision: string;
  reason: string | null;
}

// ── Tickets (活动) ────────────────────────────────────────────────────────────

export interface CurrentStep {
  tool: string;
  label: string;
  status: string; // 'running' | 'done' | 'failed'
  command?: string;
}

export interface TicketHumanAction {
  question: string;
  options?: Array<string>;
  kind?: string;
  at?: number;
  surface?: NuonuoSurface | null;
}

export interface TicketReport {
  id?: number;
  status: string;
  summary: string;
  humanAction?: TicketHumanAction | null;
  at: number;
}

export interface TicketEnded {
  at: number;
  by: string;
  outcome: string;
  reason?: string;
}

/** Optional summary attached to a task (`ticket.followup` capability) for an active Gmail follow-up; never carries mail or draft bodies. */
export interface TicketFollowupSummary {
  id: string;
  version: number;
  status: string; // FollowupStatus; unknown future values are rendered generically
  targetEmail: string;
  targetLabel: string;
  dueAt: number;
  timezone: string;
  lastVerifiedAt?: number | null;
  detail?: string | null;
  outcomeReason?: string | null;
  canReschedule: boolean;
  canCancel: boolean;
  canRedraft: boolean;
  canRestartFromFollowupSent: boolean;
  recommendedDueAt?: number;
  recommendedReason?: string;
  paused?: boolean;
  threadUrl?: string;
}

export interface TicketItem {
  id: string;
  title: string;
  name?: string;
  note?: string | null;
  stage: string;
  stageLabel: string;
  conversationId: string | null;
  source?: string;
  directory?: string;
  latestReport?: TicketReport | null;
  attention?: TicketHumanAction | null;
  attentionDeferredAt?: number | null;
  approvals?: Array<ApprovalItem>;
  ended?: TicketEnded | null;
  createdAt: number;
  updatedAt: number;
  proactive?: boolean;
  why?: string | null;
  kind?: string;
  stepCount?: number;
  currentStep?: CurrentStep | null;
  iconKind?: string;
  runningJobs?: number;
  cardSummary?: string;
  /** Secure credential input cards attached to this task (optional for older servers). */
  credentialRequests?: Array<CredentialRequestView>;
  followup?: TicketFollowupSummary;
  followupTask?: boolean;
}

export interface FollowupVersionRequest {
  version: number;
}

export interface FollowupDueInput {
  dueAt?: number;
  dueLocal?: string;
  timezone?: string;
}

export interface FollowupDueRequest extends FollowupDueInput {
  version: number;
}

export interface FollowupActionResponse {
  followup: TicketFollowupSummary;
  ticket?: TicketItem;
}

export interface FollowupSettings {
  enabled: boolean;
  halted: boolean;
  updatedAt: number;
}

export interface FollowupStats {
  events: Record<string, number>;
  failures: Record<string, number>;
  updatedAt: number;
}

export interface FollowupSettingsResponse {
  settings: FollowupSettings;
  stats?: FollowupStats;
}

export interface FollowupSettingsPatch {
  enabled?: boolean;
  halted?: boolean;
}

// ── Attention / Background Pause / Digest (attention capability) ─────────────

export interface PauseScope {
  kind: string; // 'source' | 'followup' | 'routine' | 'proactive' | 'task' | future values
  targetId?: string;
  reason?: string;
}

export interface ResolvedPauseScope {
  kind: string;
  targetId: string;
  scopeKey: string;
}

export interface BackgroundPause {
  id: string;
  kind: string;
  targetId: string;
  scopeKey: string;
  reason?: string | null;
  pausedAt: number;
  pausedBy: string;
  resumedAt?: number | null;
  active: boolean;
  version: number;
  createdAt: number;
  updatedAt: number;
}

export interface PauseAgreementView {
  id: string;
  ticketId: string;
  source: string;
  status: string;
  version: number;
  targetLabel: string;
  targetEmail: string;
  dueAt: number;
  timezone: string;
  paused: boolean;
  threadUrl?: string;
}

export interface PauseRoutineView {
  id: string;
  name: string;
  schedule: string;
  enabled: boolean;
  next?: number | null;
}

export interface PauseSourceView {
  id: string;
  title: string;
  enabled: boolean;
  authorized?: boolean;
}

export interface PauseTaskView {
  id: string;
  title: string;
  source: string;
  stage: string;
}

export interface PauseUnaffected {
  otherSources: Array<PauseSourceView>;
  manualWork: boolean;
  approvals: boolean;
}

export interface PauseImpact {
  scopes: Array<ResolvedPauseScope>;
  sources: Array<PauseSourceView>;
  followups: Array<PauseAgreementView>;
  routines: Array<PauseRoutineView>;
  tasks: Array<PauseTaskView>;
  proactive: boolean;
  unaffected: PauseUnaffected;
}

export interface PauseAgreements {
  followups: Array<PauseAgreementView>;
  routines: Array<PauseRoutineView>;
  sources: Array<PauseSourceView>;
  tasks: Array<PauseTaskView>;
}

export interface MuteImpact {
  muted: boolean;
  ordinaryReminders: boolean;
  checksContinue: boolean;
  siteResultsContinue: boolean;
  approvalsUnaffected: boolean;
  agreements: PauseAgreements;
}

export interface PauseWithImpact extends BackgroundPause {
  impact: PauseImpact;
}

export interface AttentionOverview {
  epoch: number;
  muted: boolean;
  pauses: Array<PauseWithImpact>;
  muteImpact: MuteImpact;
  agreements: PauseAgreements;
}

export interface PauseResumeResult {
  scopeKey?: string;
  id?: string;
  status: string; // 'resumed' | 'unverifiable' | 'cancelled' | 'still_paused' | 'disabled' | 'rescheduled' | 'preserved' | future values
  detail?: string;
}

export interface PausePreviewRequest {
  scopes?: Array<PauseScope>;
  mute?: boolean;
}

export interface PausePreviewResponse {
  pause: PauseImpact;
  mute?: MuteImpact;
}

export interface PauseCreateRequest {
  scopes: Array<PauseScope>;
}

export interface PauseCreateResponse {
  pauses: Array<BackgroundPause>;
  impact: PauseImpact;
  overview: AttentionOverview;
}

export interface PauseResumeRequest {
  scopes?: Array<PauseScope>;
}

export interface PauseResumeResponse {
  resumed: Array<BackgroundPause>;
  results: Array<PauseResumeResult>;
  impact: PauseImpact;
  overview: AttentionOverview;
}

export interface DigestCard {
  label?: string;
  value: number;
  was?: number;
  unit?: string;
  note?: string;
  series?: Array<number>;
}

export interface DigestMatter {
  id: string;
  matterKey?: string;
  source?: string;
  title: string;
  text: string;
  card?: DigestCard | null;
  kind: string; // 'price' | 'feed' | future values
  checkedAt: number;
  version: number;
  status?: string;
}

export interface DigestEnvelope {
  matters: Array<DigestMatter>;
  count: number;
}

export interface DigestConsumeResponse {
  delivered: Array<DigestMatter>;
  bannerSuppressed?: boolean;
  reason?: string;
}

export interface TranscriptItem {
  id: string;
  kind: string;
  callId?: string;
  text?: string;
  tool?: string;
  input?: Object;
  output?: string;
  message?: string;
  summary?: string;
  type?: string;
  at: number;
}

export interface TicketJob {
  jobId: string;
  command: string;
  startedAt: number;
}

export interface TicketUsage {
  tokens: number;
  costUsd: number | null;
}

export interface TicketFileRef {
  id: string;
  name: string;
  size: number;
}

export interface TicketTimelineStep {
  id: string;
  callId: string;
  tool: string;
  iconKind: string;
  title: string;
  brief: string;
  status: string; // 'running' | 'done' | 'failed'
  commandOrInput: string;
  outputText: string;
  note?: string;
  durationMs: number;
  startedAt: number;
  finishedAt: number;
}

export interface TicketTimelineThought {
  id: string;
  kind: string; // 'reasoning' | 'text'
  text: string;
  at: number;
}

export interface TicketDetail {
  ticket: TicketItem;
  reports: Array<TicketReport>;
  transcript: Array<TranscriptItem>;
  running: boolean;
  jobs: Array<TicketJob>;
  browser: boolean;
  project: string | null;
  usage: TicketUsage;
  files?: Array<TicketFileRef>;
  summaryHeadline?: string;
  fullSummary?: string;
  steps?: Array<TicketTimelineStep>;
  thoughts?: Array<TicketTimelineThought>;
}

// ── Artifacts (成果归档库) ────────────────────────────────────────────────────

export interface ArtifactItem {
  id: string;
  ticketId: string;
  path: string;
  name: string;
  size: number;
  createdAt: number;
  title: string;
  conversationId: string | null;
  text: boolean;
}

// ── Feed (动态) ──────────────────────────────────────────────────────────────

export interface FeedCardMetric {
  label?: string;
  value: number;
  was?: number;
  unit?: string;
  note?: string;
  series?: Array<number>;
}

export interface FeedAction {
  label: string;
  say: string;
}

export interface FeedItem {
  id: string;
  at: number;
  title: string;
  text: string;
  icon: string;
  card?: FeedCardMetric | null;
  action?: FeedAction | null;
  conversationId: string | null;
  ticketId: string | null;
  seen: boolean;
  dismissed: boolean;
  reaction: string | null; // 'up' | 'down' | null
  saved: boolean;
}

// ── Ideas & Goals (推进) ─────────────────────────────────────────────────────

export interface IdeaItem {
  id: string;
  kind: string;
  label: string;
  text: string;
  action: string;
  say: string;
  tone: string;
  dismissed?: boolean;
  done?: boolean;
}

export interface IdeaMoreItem {
  id: string;
  text: string;
  say: string;
  done?: boolean;
}

export interface IdeaBatch {
  at: number;
  cards: Array<IdeaItem>;
  more: Array<IdeaMoreItem>;
  seen?: boolean;
}

export interface IdeaSettings {
  cadence: string; // 'daily' | 'weekly' | 'off'
  hour: number;
}

export interface GoalHeadline {
  value: string;
  unit?: string;
  note?: string;
}

export interface GoalItem {
  id: string;
  title: string;
  icon: string;
  style: string; // 'amount' | 'days'
  unit: string;
  current: number;
  target: number;
  note: string | null;
  headline?: GoalHeadline | null;
  pinned: boolean;
  status: string; // 'active' | 'done' | 'dropped'
  parentId: string | null;
  position: number | null;
  createdAt: number;
  updatedAt: number;
}

export interface GoalLogEntry {
  id: string;
  goalId: string;
  at: number;
  text: string;
  delta: number | null;
  goal: string;
}

export interface GoalSuggestedStep {
  title: string;
  target: number;
  unit?: string;
  style?: string;
}

export interface CreateGoalStepRequest {
  title: string;
  target: number;
  unit?: string;
  style?: string;
  note?: string;
  parentId?: string;
}

export interface PatchGoalRequest {
  pinned?: boolean;
  status?: string;
  title?: string;
}

// ── Browsers & Computers (浏览器 / Instabox) ─────────────────────────────────

export interface OpenPageItem {
  key: string;
  kind: string; // 'cloud' | 'local'
  computerId?: string;
  browser: string;
  tab: string;
  title: string;
  url: string;
  handoff: boolean;
  hasDesktop: boolean;
}

export interface BrowserComputerSummary {
  id: string;
  title: string;
  state: string;
  hasDesktop: boolean;
}

export interface BrowsersOverview {
  available: boolean;
  computer: BrowserComputerSummary | null;
  pages: Array<OpenPageItem>;
}

export interface BrowserOpenResult {
  key: string;
  url?: string;
  hasDesktop?: boolean;
  computerId?: string;
}

export interface BrowserHandoffResult {
  ok: boolean;
  key?: string;
  url: string;
  title: string;
  hasDesktop: boolean;
  computerId?: string;
}

export interface BrowserInputAction {
  type: string; // 'click' | 'drag' | 'scroll' | 'type' | 'paste' | 'key' | 'goto' | 'reload'
  x?: number;
  y?: number;
  button?: string; // 'left' | 'right' | 'middle'
  double?: boolean;
  fromX?: number;
  fromY?: number;
  toX?: number;
  toY?: number;
  dy?: number;
  dx?: number;
  text?: string;
  key?: string;
  url?: string;
}

export interface BrowserInputResult {
  ok: boolean;
  url?: string;
  title?: string;
  key?: string;
}

export interface CloudDesktopStreamResult {
  ok: boolean;
  url: string | null;
  expiresAt?: string;
}

export interface TicketBrowserPageState {
  url: string;
  title: string;
  handoff: boolean;
}

export interface BrowserStepItem {
  n: number;
  at: number;
  action: string;
  url: string;
  title: string;
  shot: boolean;
}

export interface TicketBrowserStateResponse {
  state: TicketBrowserPageState | null;
  steps: Array<BrowserStepItem>;
}

export interface ComputerView {
  id: string;
  title: string;
  description?: string;
  pluginId: string;
  workspace: string;
  state: string;
  detail?: string;
}

// ── Identity: Persona, Instructions, Memory, Skills, Mood (它是谁) ───────────

export interface PersonaInfo {
  name: string;
  avatar: string;
  color: string;
  personality: string;
  limits: Array<string>;
  role: string; // 'all' | 'life' | 'work' | 'study'
  language: string; // 'zh' | 'en' | 'auto'
}

export interface ClientPrefsInfo {
  theme?: string; // 'light' | 'dark' | 'system'
  accent?: string; // 'berry' | 'ink' | 'mint' | 'sea' | 'grape' | 'slate'
  text?: string; // 'small' | 'normal' | 'large'
  reduceMotion?: boolean;
}

export interface ClientPrefsEnvelope {
  prefs: ClientPrefsInfo;
}

export interface ClientPrefsPatchPayload {
  accent?: string;
  theme?: string;
  text?: string;
  reduceMotion?: boolean;
  broadcast?: boolean;
}

export interface InstructionsVersion {
  version: number;
  body: string;
  at: number;
  by: string;
  note?: string;
}

export interface InstructionsState {
  current: InstructionsVersion;
  history: Array<InstructionsVersion>;
}

export interface MemoryItem {
  id: string;
  kind: string;
  text: string;
  scope?: string | null;
  status: string; // 'active' | 'pending'
  trust?: string;
  createdBy?: string;
  createdAt?: number;
  updatedAt?: number;
}

export interface SkillItem {
  id: string;
  name: string;
  when: string;
  steps: string;
  enabled: boolean;
  by: string;
  plugin?: string;
  createdAt: number;
  updatedAt: number;
}

export interface MoodStance {
  id: string;
  name: string;
  why: string;
}

export interface MoodConfig {
  up: number;
  down: number;
  diary: boolean;
}

export interface MoodBaseline {
  mood: number;
  energy: number;
  patience: number;
  trust: number;
}

export interface MoodPoint {
  at: number;
  mood: number;
  energy: number;
  patience?: number;
  trust: number;
  attitude?: string;
  note?: string;
}

export interface MoodDiaryEntry {
  id: string;
  at: number;
  text: string;
  mood: number;
  pinned: boolean;
}

export interface MoodTone {
  x: number;
  y: number;
  id: string;
  label: string;
  strength: number;
}

export interface MoodView {
  enabled: boolean;
  mood: number;
  energy: number;
  patience: number;
  trust: number;
  summary: string;
  history: Array<MoodPoint>;
  stance: MoodStance;
  config: MoodConfig;
  baseline: MoodBaseline;
  diary: Array<MoodDiaryEntry>;
  tone?: MoodTone;
}

// ── Activity Events & Proactive Settings (动态 · 主动) ───────────────────────

export interface ActivityProactiveInfo {
  act: boolean;
  reason: string;
  mode: string;
  title?: string;
  goal?: string;
}

export interface ActivityFeedbackInfo {
  useful: boolean;
}

export interface ActivityOutcomeInfo {
  tone: string; // 'ok' | 'muted' | 'warn' | 'accent'
  text: string;
}

export interface ActivityEvent {
  id: string;
  source: string;
  actor: string;
  human: boolean;
  at: number;
  text: string;
  url: string | null;
  conversationId: string | null;
  thread: string;
  proactive: ActivityProactiveInfo | null;
  feedback: ActivityFeedbackInfo | null;
  ticketId: string | null;
  outcome: ActivityOutcomeInfo;
}

export interface ActivityEnvelope {
  proactive: string;
  events: Array<ActivityEvent>;
}

export interface ProactiveBudget {
  concurrent: number;
  daily: number;
}

export interface ProactiveSettings {
  mode: string; // 'off' | 'observe' | 'auto'
  strategy: string;
  sources: Array<string>;
  ignoreActors: Array<string>;
  budget: ProactiveBudget;
  version: number;
  by?: string;
  at?: number;
}

export interface ProactiveEnvelope {
  settings: ProactiveSettings;
  defaults: ProactiveSettings;
}

export interface IdeaSettingsEnvelope {
  settings?: IdeaSettings;
  cadence?: string;
  hour?: number;
}

// ── Settings: Permissions, Models, Notify, Sources, Routines ─────────────────

export interface ReviewSettings {
  external: string; // 'allow' | 'review' | 'ask' | 'deny'
  destructive: string; // 'review' | 'ask' | 'deny'
  mode: string; // 'model' | 'ask'
  rules: Array<string>;
  allow: Array<string>;
  deny: Array<string>;
}

export interface SandboxSettings {
  mode: string; // 'off' | 'external' | 'all'
  image: string;
  network: string; // 'bridge' | 'none'
}

export interface ExecutionSettings {
  maxWorkers: number;
  foregroundSeconds: number;
  timeoutMinutes: number;
  blockedCommands: Array<string>;
  workspaceRoots: Array<string>;
  sandbox: SandboxSettings;
  environment?: string; // 'auto' | 'local'
}

export interface AccessFolder {
  path: string;
  write: boolean;
}

export interface AccessSettings {
  folders: Array<AccessFolder>;
  never: Array<string>;
  locked: Array<string>;
  apps: Record<string, string>;
  sources: Record<string, string>;
}

export interface ProviderItem {
  id: string;
  kind: string;
  name: string;
  baseUrl: string | null;
  hasKey: boolean;
  keyHint?: string;
  keyEnv?: string;
}

export interface RoleSpec {
  id: string;
  label: string;
  duty: string;
  advice: string;
  inherits?: string;
  optional?: boolean;
  kind: string;
  defaultReasoning?: string;
}

export interface CatalogResponse {
  roles: Array<RoleSpec>;
  reasoningLevels: Array<string>;
}

export interface ModelRef {
  providerId: string;
  model: string;
}

export interface RoleConfig {
  chain: Array<ModelRef>;
  enabled: boolean;
  reasoning?: string;
  temperature?: number;
  maxOutputTokens?: number;
  dailyTokenLimit?: number;
  dailyCostLimitUsd?: number;
}

export interface RoleTodayUsage {
  tokens: number;
  costUsd: number;
}

export interface ModelReasoningInfo {
  supported: boolean;
  fixedById: boolean;
  canDisable: boolean;
  levels: Array<string>;
}

export interface RoleResolved {
  source: string;
  model: ModelRef;
  effectiveReasoning?: string;
  defaultReasoning?: string;
  reasoningInfo?: ModelReasoningInfo;
  today: RoleTodayUsage;
}

export interface RolesResponse {
  configs: Record<string, RoleConfig>;
  defaults?: Record<string, string>;
  resolved: Record<string, RoleResolved | null>;
}

export interface UsageRow {
  role: string;
  providerId: string;
  model: string;
  calls: number;
  failures: number;
  inputTokens: number;
  outputTokens: number;
  cacheReadTokens: number;
  reasoningTokens: number;
  costUsd: number | null;
}

export interface NotifyQuiet {
  on: boolean;
  from: string;
  to: string;
}

export interface NotifySettings {
  message: boolean;
  price: boolean;
  feed: boolean;
  ideas: boolean;
  banner: boolean;
  sound: boolean;
  tone: string;
  badge: boolean;
  quiet: NotifyQuiet;
}

export interface SourceHealth {
  status: string; // 'off' | 'starting' | 'ok' | 'error'
  detail?: string;
  at: number;
}

export interface SourceInfo {
  id: string;
  title: string;
  description: string;
  authorized?: boolean;
  enabled: boolean;
  config: Record<string, Object>;
  health: SourceHealth;
  facts: Record<string, string>;
}

export interface RoutineItem {
  id: string;
  name: string;
  schedule: string;
  prompt: string;
  enabled: boolean;
  conversationId: string | null;
  lastFiredAt: number | null;
  next: number | null;
}

// ── Wrapped API Response Envelopes ───────────────────────────────────────────

export interface ConversationsEnvelope {
  conversations: Array<ConversationItem>;
}

export interface ConversationEnvelope {
  conversation: ConversationItem;
}

export interface MessagesEnvelope {
  conversationId: string;
  conversation?: ConversationItem;
  messages: Array<ChatMessage>;
}

export interface MessageEnvelope {
  message: ChatMessage;
  duplicate?: boolean;
}

export interface UploadEnvelope {
  upload: AttachmentItem;
}

export interface ApprovalsEnvelope {
  approvals: Array<ApprovalItem>;
}

export interface GrantsEnvelope {
  grants: Array<GrantItem>;
}

export interface AuditEnvelope {
  entries: Array<AuditEntry>;
}

export interface TicketsEnvelope {
  tickets: Array<TicketItem>;
}

export interface ArtifactsEnvelope {
  artifacts: Array<ArtifactItem>;
}

export interface FeedEnvelope {
  items: Array<FeedItem>;
  unseen: number;
}

export interface FeedItemEnvelope {
  item: FeedItem;
}

export interface IdeasEnvelope {
  batch: IdeaBatch | null;
  settings: IdeaSettings;
}

export interface IdeaGoResponse {
  conversationId: string;
}

export interface GoalsEnvelope {
  goals: Array<GoalItem>;
  week: Array<GoalLogEntry>;
}

export interface GoalEnvelope {
  goal: GoalItem;
}

export interface GoalSuggestEnvelope {
  steps: Array<GoalSuggestedStep>;
}

export interface PersonaEnvelope {
  persona: PersonaInfo;
}

export interface MoodEnvelope {
  mood: MoodView;
}

export interface MemoriesEnvelope {
  memories: Array<MemoryItem>;
}

export interface MemoryMarkdownEnvelope {
  markdown: string;
}

export interface SkillsEnvelope {
  skills: Array<SkillItem>;
}

export interface SkillEnvelope {
  skill: SkillItem;
}

export interface ReviewEnvelope {
  settings: ReviewSettings;
}

export interface ExecutionEnvelope {
  settings: ExecutionSettings;
}

export interface AccessEnvelope {
  settings: AccessSettings;
}

export interface NotifyEnvelope {
  settings: NotifySettings;
}

export interface ProvidersEnvelope {
  providers: Array<ProviderItem>;
}

export interface UsageEnvelope {
  since: number;
  rows: Array<UsageRow>;
}

export interface SourcesEnvelope {
  sources: Array<SourceInfo>;
}

export interface RoutinesEnvelope {
  routines: Array<RoutineItem>;
}

export interface DevicesEnvelope {
  devices: Array<DeviceSummary>;
}

export interface SessionsEnvelope {
  sessions: Array<SessionSummary>;
}

export interface ComputersEnvelope {
  computers: Array<ComputerView>;
  environment?: string;
}

export interface ModelOptionsResponse {
  models: Array<string>;
}
