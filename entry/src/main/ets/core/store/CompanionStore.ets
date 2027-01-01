import {
  ActivityTimeline,
  ParsedActivityDetail,
  TimelineStepItem
} from '../api/ActivityTimeline';
import { BrowserHelper } from '../api/BrowserHelper';
import {
  AccessSettings,
  ActivityEnvelope,
  ActivityEvent,
  ArtifactItem,
  AttentionOverview,
  AuthStatusSummary,
  BrowserHandoffResult,
  BrowserInputAction,
  BrowserInputResult,
  BrowserOpenResult,
  BrowsersOverview,
  CatalogResponse,
  CloudDesktopStreamResult,
  ComputerView,
  CreateGoalStepRequest,
  CredentialRequestView,
  DeviceSummary,
  DigestEnvelope,
  DigestMatter,
  ExecutionSettings,
  FeedEnvelope,
  FeedItem,
  FollowupActionResponse,
  FollowupDueInput,
  FollowupDueRequest,
  FollowupSettingsPatch,
  FollowupSettingsResponse,
  GoalItem,
  GoalLogEntry,
  GoalsEnvelope,
  GoalSuggestedStep,
  IdeaBatch,
  IdeasEnvelope,
  IdeaSettings,
  InstructionsState,
  MemoryItem,
  MoodView,
  NotifySettings,
  NuonuoSurface,
  OpenPageItem,
  PatchGoalRequest,
  PauseImpact,
  PausePreviewRequest,
  PauseResumeResponse,
  PauseScope,
  PersonaInfo,
  ProactiveEnvelope,
  ProactiveSettings,
  ProviderItem,
  ReviewSettings,
  RoleConfig,
  RolesResponse,
  RoleSpec,
  RoutineItem,
  SessionSummary,
  SkillItem,
  SourceInfo,
  TicketBrowserStateResponse,
  TicketDetail,
  TicketFollowupSummary,
  TicketItem,
  UsageRow,
  V1StateTicketSummary
} from '../api/Models';
import {
  ActionNotice,
  FollowupAttentionHelper
} from '../api/FollowupAttentionHelper';
import {
  CreateSkillPayload,
  MoodUpdatePayload,
  NotifyPatchPayload,
  NuonuoApiError,
  NuonuoClient,
  PatchSkillPayload
} from '../api/NuonuoClient';

export interface WorkerStreamPart {
  kind?: string;
  id?: string;
  tool?: string;
  delta?: string;
  message?: string;
}

/**
 * Pure ArkUI V2 store for Feed, Artifacts Archive, Plan (Goals & Ideas),
 * Companion (Activity / Browser / Identity: Persona, Mood, Memories, Skills),
 * and Server Settings. Zero showcase/demo pollution.
 */
@ObservedV2
export class CompanionStore {
  // Feed & Artifacts Archive
  @Trace public feedItems: Array<FeedItem> = [];
  @Trace public feedUnseen: number = 0;
  @Trace public artifacts: Array<ArtifactItem> = [];

  // Plan (Goals & Ideas)
  @Trace public goals: Array<GoalItem> = [];
  @Trace public goalLogs: Array<GoalLogEntry> = [];
  @Trace public ideaBatch: IdeaBatch | null = null;
  @Trace public ideaSettings: IdeaSettings | null = null;

  // Companion Activity & Browsers
  @Trace public tickets: Array<TicketItem> = [];
  @Trace public activeTicketCount: number = 0;
  @Trace public activeTicketDetailId: string = '';
  @Trace public activeTicketDetail: TicketDetail | null = null;
  @Trace public activeTicketParsed: ParsedActivityDetail | null = null;
  @Trace public activeTicketSteps: Array<TimelineStepItem> = [];
  @Trace public loadingTicketDetail: boolean = false;
  @Trace public workerStateSeq: number = 0;
  @Trace public workerTextSeq: number = 0;
  @Trace public activityEvents: Array<ActivityEvent> = [];
  @Trace public proactiveModeLabel: string = 'off';
  @Trace public browsers: BrowsersOverview | null = null;
  @Trace public computers: Array<ComputerView> = [];

  // Attention / background pause / digest (`attention` capability)
  @Trace public attentionOverview: AttentionOverview | null = null;
  @Trace public attentionPreview: PauseImpact | null = null;
  @Trace public attentionBusy: boolean = false;
  @Trace public attentionNotice: string = '';
  @Trace public attentionNoticeTone: string = 'neutral';
  @Trace public digestMatters: Array<DigestMatter> = [];
  @Trace public digestCount: number = 0;
  @Trace public digestBusy: boolean = false;
  @Trace public digestNotice: string = '';
  @Trace public digestNoticeTone: string = 'neutral';

  // Gmail follow-up (`ticket.followup` capability)
  @Trace public followupSettingsResponse: FollowupSettingsResponse | null = null;
  @Trace public followupSettingsBusy: boolean = false;
  @Trace public followupBusyTicketId: string = '';
  @Trace public followupNoticeTicketId: string = '';
  @Trace public followupNotice: string = '';
  @Trace public followupNoticeTone: string = 'neutral';

  // Companion Identity (它是谁)
  @Trace public persona: PersonaInfo | null = null;
  @Trace public mood: MoodView | null = null;
  @Trace public instructions: InstructionsState | null = null;
  @Trace public memories: Array<MemoryItem> = [];
  @Trace public pendingMemories: Array<MemoryItem> = [];
  @Trace public activeMemories: Array<MemoryItem> = [];
  @Trace public skills: Array<SkillItem> = [];

  // Settings Data
  @Trace public reviewSettings: ReviewSettings | null = null;
  @Trace public executionSettings: ExecutionSettings | null = null;
  @Trace public accessSettings: AccessSettings | null = null;
  @Trace public notifySettings: NotifySettings | null = null;
  @Trace public proactiveSettings: ProactiveSettings | null = null;
  @Trace public providers: Array<ProviderItem> = [];
  @Trace public catalogRoles: Array<RoleSpec> = [];
  @Trace public reasoningLevels: Array<string> = [];
  @Trace public rolesResponse: RolesResponse | null = null;
  @Trace public usageRows: Array<UsageRow> = [];
  @Trace public sources: Array<SourceInfo> = [];
  @Trace public routines: Array<RoutineItem> = [];
  @Trace public devices: Array<DeviceSummary> = [];
  @Trace public sessions: Array<SessionSummary> = [];
  @Trace public authStatus: AuthStatusSummary | null = null;

  @Trace public loadingSection: string = '';

  private readonly client: NuonuoClient;
  private onActiveWorkersChangeCb: ((count: number) => void) | null = null;
  private onPersonaUpdatedCb: ((persona: PersonaInfo) => void) | null = null;
  private onTicketOutcomeCb: ((kind: 'success' | 'error') => void) | null = null;
  private onTicketCredentialRequestsCb: ((ticket: TicketItem) => void) | null = null;
  private serverTimelineSupported: boolean = true;
  private readonly workerStateMap: Map<string, string> = new Map<string, string>();
  private readonly workerTextMap: Map<string, string> = new Map<string, string>();
  private readonly workerPendingToolMap: Map<string, string> = new Map<string, string>();
  private workerTextFlushTimer: number = -1;
  private ticketsRefreshTimer: number = -1;
  private ticketsRefreshInFlight: boolean = false;
  private ticketsRefreshPending: boolean = false;
  private ticketsRefreshSeq: number = 0;
  private detailRefreshTimer: number = -1;
  private detailRefreshInFlight: boolean = false;
  private detailRefreshPending: boolean = false;
  private detailRefreshSeq: number = 0;
  private browsersRefreshTimer: number = -1;
  private browsersRefreshInFlight: boolean = false;
  private browsersRefreshPending: boolean = false;
  private browsersRefreshSeq: number = 0;
  private browserSessionGeneration: number = 0;
  private browsersBgRunId: number = 0;

  constructor(client: NuonuoClient) {
    this.client = client;
  }

  public setOnActiveWorkersChange(cb: (count: number) => void): void {
    this.onActiveWorkersChangeCb = cb;
  }

  public setOnPersonaUpdated(cb: (persona: PersonaInfo) => void): void {
    this.onPersonaUpdatedCb = cb;
  }

  public setOnTicketOutcome(cb: (kind: 'success' | 'error') => void): void {
    this.onTicketOutcomeCb = cb;
  }

  public setOnTicketCredentialRequests(cb: (ticket: TicketItem) => void): void {
    this.onTicketCredentialRequestsCb = cb;
  }

  public setServerTimelineSupported(supported: boolean): void {
    this.serverTimelineSupported = supported;
    if (this.activeTicketDetail !== null) {
      this.syncParsedActiveTicket(this.activeTicketDetail);
    }
  }

  public clear(): void {
    this.browserSessionGeneration += 1;
    this.clearActivityTimers();
    this.workerStateMap.clear();
    this.workerTextMap.clear();
    this.workerPendingToolMap.clear();
    this.workerStateSeq += 1;
    this.workerTextSeq += 1;
    this.ticketsRefreshInFlight = false;
    this.ticketsRefreshPending = false;
    this.ticketsRefreshSeq += 1;
    this.detailRefreshInFlight = false;
    this.detailRefreshPending = false;
    this.detailRefreshSeq += 1;
    this.browsersRefreshInFlight = false;
    this.browsersRefreshPending = false;
    this.browsersRefreshSeq += 1;
    this.browsersBgRunId += 1;
    this.feedItems = [];
    this.feedUnseen = 0;
    this.artifacts = [];
    this.goals = [];
    this.goalLogs = [];
    this.ideaBatch = null;
    this.ideaSettings = null;
    this.tickets = [];
    this.activeTicketCount = 0;
    this.activeTicketDetailId = '';
    this.activeTicketDetail = null;
    this.activeTicketParsed = null;
    this.activeTicketSteps = [];
    this.loadingTicketDetail = false;
    this.activityEvents = [];
    this.proactiveModeLabel = 'off';
    this.browsers = null;
    this.computers = [];
    this.attentionOverview = null;
    this.attentionPreview = null;
    this.attentionBusy = false;
    this.attentionNotice = '';
    this.attentionNoticeTone = 'neutral';
    this.digestMatters = [];
    this.digestCount = 0;
    this.digestBusy = false;
    this.digestNotice = '';
    this.digestNoticeTone = 'neutral';
    this.followupSettingsResponse = null;
    this.followupSettingsBusy = false;
    this.followupBusyTicketId = '';
    this.followupNoticeTicketId = '';
    this.followupNotice = '';
    this.followupNoticeTone = 'neutral';
    this.persona = null;
    this.mood = null;
    this.instructions = null;
    this.memories = [];
    this.pendingMemories = [];
    this.activeMemories = [];
    this.skills = [];
    this.reviewSettings = null;
    this.executionSettings = null;
    this.accessSettings = null;
    this.notifySettings = null;
    this.proactiveSettings = null;
    this.providers = [];
    this.catalogRoles = [];
    this.reasoningLevels = [];
    this.rolesResponse = null;
    this.usageRows = [];
    this.sources = [];
    this.routines = [];
    this.devices = [];
    this.sessions = [];
    this.authStatus = null;
    this.loadingSection = '';
    if (this.onActiveWorkersChangeCb !== null) {
      this.onActiveWorkersChangeCb(0);
    }
  }

  // ── Feed & Artifacts ───────────────────────────────────────────────────────

  public async refreshFeed(): Promise<void> {
    const env: FeedEnvelope = await this.client.fetchFeed();
    const visible: Array<FeedItem> = [];
    for (let i: number = 0; i < env.items.length; i++) {
      if (!env.items[i].dismissed) {
        visible.push(env.items[i]);
      }
    }
    this.feedItems = visible;
    this.feedUnseen = env.unseen ?? 0;
  }

  public async markFeedSeen(): Promise<void> {
    await this.client.markFeedSeen();
    this.feedUnseen = 0;
  }

  public async reactFeed(feedId: string, reaction: string | null): Promise<void> {
    const updated: FeedItem = await this.client.reactFeed(feedId, reaction);
    this.replaceFeedItem(updated);
  }

  public async saveFeed(feedId: string, saved: boolean): Promise<void> {
    const updated: FeedItem = await this.client.saveFeed(feedId, saved);
    this.replaceFeedItem(updated);
  }

  public async dismissFeed(feedId: string): Promise<void> {
    await this.client.dismissFeed(feedId);
    const next: Array<FeedItem> = [];
    for (let i: number = 0; i < this.feedItems.length; i++) {
      if (this.feedItems[i].id !== feedId) {
        next.push(this.feedItems[i]);
      }
    }
    this.feedItems = next;
  }

  public async refreshArtifacts(): Promise<void> {
    this.artifacts = await this.client.fetchArtifacts();
  }

  /**
   * Security redline: obtains a 30-second single-path temporary ticket for ArkWeb / downloads.
   * Supports both assistant artifacts (`art_*`) and user uploads (`upl_*`).
   * Never attaches accessToken or refreshToken to URLs.
   */
  public async requestArtifactPreviewUrl(artifactId: string): Promise<string> {
    return await this.client.requestAttachmentTicketUrl(artifactId);
  }

  public async fetchArtifactText(artifactId: string): Promise<string> {
    return await this.client.fetchArtifactText(artifactId);
  }

  public async fetchAttachmentBytes(attachmentId: string): Promise<ArrayBuffer> {
    return await this.client.fetchAttachmentBytes(attachmentId);
  }

  // ── Plan: Goals & Ideas ────────────────────────────────────────────────────

  public async refreshGoals(): Promise<void> {
    const env: GoalsEnvelope = await this.client.fetchGoals();
    this.goals = env.goals ?? [];
    this.goalLogs = env.week ?? [];
  }

  public async createGoalStep(payload: CreateGoalStepRequest): Promise<GoalItem> {
    const created: GoalItem = await this.client.createGoalStep(payload);
    await this.refreshGoals();
    return created;
  }

  public async patchGoal(goalId: string, patch: PatchGoalRequest): Promise<void> {
    await this.client.patchGoal(goalId, patch);
    await this.refreshGoals();
  }

  public async deleteGoal(goalId: string): Promise<void> {
    await this.client.deleteGoal(goalId);
    await this.refreshGoals();
  }

  public async suggestGoalSteps(goalId: string): Promise<Array<GoalSuggestedStep>> {
    return await this.client.suggestGoalSteps(goalId);
  }

  public async refreshIdeas(): Promise<void> {
    const env: IdeasEnvelope = await this.client.fetchIdeas();
    this.ideaBatch = env.batch;
    this.ideaSettings = env.settings;
  }

  public async triggerRefreshIdeas(): Promise<void> {
    this.loadingSection = 'ideas';
    try {
      const batch: IdeaBatch | null = await this.client.refreshIdeas();
      this.ideaBatch = batch;
    } finally {
      if (this.loadingSection === 'ideas') {
        this.loadingSection = '';
      }
    }
  }

  public async dismissIdea(ideaId: string): Promise<void> {
    await this.client.dismissIdea(ideaId);
    await this.refreshIdeas();
  }

  public async goIdea(ideaId: string): Promise<string> {
    return await this.client.goIdea(ideaId);
  }

  public async updateIdeaCadence(cadence: string): Promise<void> {
    this.ideaSettings = await this.client.updateIdeaSettings(cadence);
  }

  // ── Companion: Activity & Browsers ─────────────────────────────────────────

  private clearActivityTimers(): void {
    if (this.workerTextFlushTimer >= 0) {
      clearTimeout(this.workerTextFlushTimer);
      this.workerTextFlushTimer = -1;
    }
    if (this.ticketsRefreshTimer >= 0) {
      clearTimeout(this.ticketsRefreshTimer);
      this.ticketsRefreshTimer = -1;
    }
    if (this.detailRefreshTimer >= 0) {
      clearTimeout(this.detailRefreshTimer);
      this.detailRefreshTimer = -1;
    }
    if (this.browsersRefreshTimer >= 0) {
      clearTimeout(this.browsersRefreshTimer);
      this.browsersRefreshTimer = -1;
    }
  }

  private scheduleWorkerTextFlush(): void {
    if (this.workerTextFlushTimer >= 0) {
      return;
    }
    // Coalesce high-frequency token deltas (~8 UI updates/sec) to keep cards & animations 120fps smooth.
    this.workerTextFlushTimer = setTimeout(() => {
      this.workerTextFlushTimer = -1;
      this.workerTextSeq += 1;
    }, 120);
  }

  private flushWorkerTextImmediately(): void {
    if (this.workerTextFlushTimer >= 0) {
      clearTimeout(this.workerTextFlushTimer);
      this.workerTextFlushTimer = -1;
    }
    this.workerTextSeq += 1;
  }

  public static resolveStepStableKey(step: TimelineStepItem): string {
    return step.callId.length > 0 ? step.callId : step.id;
  }

  private static humanizePendingTool(toolName: string): string {
    const t: string = toolName.trim().toLowerCase();
    if (t.length === 0) {
      return '';
    }
    if (t === 'report' || t === 'finish' || t === 'complete') {
      return '正在整理执行结果…';
    }
    if (t.indexOf('shell') >= 0 || t.indexOf('exec') >= 0 || t.indexOf('bash') >= 0) {
      return '正在准备执行命令…';
    }
    if (t.indexOf('job') >= 0) {
      return '正在检查后台进程…';
    }
    if (t.indexOf('web') >= 0 || t.indexOf('browser') >= 0 || t.indexOf('fetch') >= 0 || t.indexOf('search') >= 0) {
      return '正在准备访问网页…';
    }
    if (t.indexOf('read') >= 0 || t.indexOf('write') >= 0 || t.indexOf('edit') >= 0 || t.indexOf('file') >= 0) {
      return '正在准备处理文件…';
    }
    return `正在准备调用 ${toolName}…`;
  }

  private syncParsedActiveTicket(detail: TicketDetail): void {
    const parsed: ParsedActivityDetail = ActivityTimeline.parseTicketDetail(detail, this.serverTimelineSupported);
    this.activeTicketParsed = parsed;
    this.activeTicketSteps = parsed.steps;
  }

  public findTicket(ticketId: string): TicketItem | null {
    const list: Array<TicketItem> = this.tickets;
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id === ticketId) {
        return list[i];
      }
    }
    return null;
  }

  public findActiveTicketStep(stepKey: string): TimelineStepItem | null {
    const steps: Array<TimelineStepItem> = this.activeTicketSteps;
    for (let i: number = 0; i < steps.length; i++) {
      if (steps[i].callId === stepKey || steps[i].id === stepKey) {
        return steps[i];
      }
    }
    return null;
  }

  public getWorkerState(ticketId: string): string {
    // Touch @Trace sequence so ArkUI V2 observers re-evaluate when state changes.
    if (this.workerStateSeq < 0) {
      return '';
    }
    return this.workerStateMap.get(ticketId) ?? '';
  }

  public isTicketWorkerRunning(ticketId: string): boolean {
    return this.getWorkerState(ticketId) === 'running';
  }

  public isTicketLiveRunning(ticket: TicketItem | null): boolean {
    if (ticket === null) {
      return false;
    }
    if ((ticket.ended !== null && ticket.ended !== undefined) || ticket.stage === 'ended') {
      return false;
    }
    return true;
  }

  public getWorkerLiveText(ticketId: string): string {
    // Touch @Trace sequence so ArkUI V2 observers re-evaluate when streaming text arrives.
    if (this.workerTextSeq < 0) {
      return '';
    }
    return this.workerTextMap.get(ticketId) ?? '';
  }

  public getWorkerPendingToolLabel(ticketId: string): string {
    if (this.workerStateSeq < 0) {
      return '';
    }
    const raw: string = this.workerPendingToolMap.get(ticketId) ?? '';
    return CompanionStore.humanizePendingTool(raw);
  }

  private static firstCompactLine(raw: string): string {
    const lines: Array<string> = raw.replace(/\r\n/g, '\n').split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const s: string = lines[i].trim();
      if (s.length > 0 && !s.startsWith('#')) {
        return s.replace(/\s+/g, ' ');
      }
    }
    return '';
  }

  private static isShellLikeTool(toolName: string): boolean {
    const t: string = toolName.trim().toLowerCase();
    return t === 'shell' || t === 'local_shell' || t === 'computer' || t === 'exec' || t === 'bash';
  }

  public resolveTicketLiveIconName(ticketId: string, ticket: TicketItem | null): string {
    const pendingTool: string = this.workerStateSeq >= 0 ? (this.workerPendingToolMap.get(ticketId) ?? '') : '';
    if (pendingTool.length > 0) {
      return ActivityTimeline.resolveToolIcon(pendingTool);
    }
    if (ticket !== null && ticket.currentStep !== undefined && ticket.currentStep !== null) {
      return ActivityTimeline.resolveToolIcon(ticket.currentStep.tool);
    }
    if (ticket !== null) {
      const mapped: string = ActivityTimeline.resolveTicketIcon(ticket);
      if (mapped !== 'circle_check' && mapped !== 'shield_alert') {
        return mapped;
      }
    }
    return 'activity';
  }

  /**
   * Resolves the single-line vertical-reel tool string (`执行命令 · <command>`) shown while a ticket is executing.
   */
  public resolveRunningToolReelLine(
    ticketId: string,
    ticket: TicketItem | null,
    detail: TicketDetail | null
  ): string {
    if (detail !== null && detail.ticket.id === ticketId) {
      const steps: Array<TimelineStepItem> = this.activeTicketSteps;
      let runningCount: number = 0;
      let latestRunning: TimelineStepItem | null = null;
      for (let i: number = 0; i < steps.length; i++) {
        if (steps[i].status === 'running') {
          runningCount += 1;
          latestRunning = steps[i];
        }
      }
      if (latestRunning !== null) {
        if (runningCount > 1) {
          return latestRunning.targetLine.length > 0
            ? `并行执行 ${runningCount} 项 · ${latestRunning.targetLine}`
            : `并行执行 ${runningCount} 项 · ${latestRunning.title}`;
        }
        return ActivityTimeline.formatToolReelLine(latestRunning);
      }
    }
    if (detail !== null && detail.jobs.length > 0) {
      const jobCmd: string = CompanionStore.firstCompactLine(detail.jobs[0].command);
      if (jobCmd.length > 0) {
        return `执行命令 · ${jobCmd}`;
      }
    }
    if (ticket !== null && ticket.currentStep !== undefined && ticket.currentStep !== null) {
      const toolTitle: string = ActivityTimeline.resolveToolDisplayTitle(ticket.currentStep.tool);
      if (ticket.currentStep.command !== undefined && ticket.currentStep.command.trim().length > 0) {
        const line: string = CompanionStore.firstCompactLine(ticket.currentStep.command);
        if (line.length > 0) {
          return `${toolTitle} · ${line}`;
        }
      }
      return toolTitle;
    }
    const pending: string = this.getWorkerPendingToolLabel(ticketId);
    if (pending.length > 0) {
      return pending;
    }
    return '准备执行工具…';
  }

  /**
   * Atomically reconciles live worker state/text from a `GET /v1/state` snapshot.
   * Wipes zombie running entries and their streaming text, while preserving streaming
   * text for tickets that are still genuinely running on the server.
   */
  public applyStateSnapshot(activeTickets: Array<V1StateTicketSummary>): void {
    const runningIds: Set<string> = new Set<string>();
    for (let i: number = 0; i < activeTickets.length; i++) {
      const item: V1StateTicketSummary = activeTickets[i];
      if (item.sessionState === 'running') {
        runningIds.add(item.id);
      }
    }

    let stateChanged: boolean = false;
    let textChanged: boolean = false;

    const staleStateIds: Array<string> = [];
    this.workerStateMap.forEach((_value: string, key: string) => {
      if (!runningIds.has(key)) {
        staleStateIds.push(key);
      }
    });
    for (let i: number = 0; i < staleStateIds.length; i++) {
      this.workerStateMap.delete(staleStateIds[i]);
      stateChanged = true;
    }
    runningIds.forEach((ticketId: string) => {
      if (this.workerStateMap.get(ticketId) !== 'running') {
        this.workerStateMap.set(ticketId, 'running');
        stateChanged = true;
      }
    });

    const staleToolIds: Array<string> = [];
    this.workerPendingToolMap.forEach((_value: string, key: string) => {
      if (!runningIds.has(key)) {
        staleToolIds.push(key);
      }
    });
    for (let i: number = 0; i < staleToolIds.length; i++) {
      this.workerPendingToolMap.delete(staleToolIds[i]);
      stateChanged = true;
    }

    const staleTextIds: Array<string> = [];
    this.workerTextMap.forEach((_value: string, key: string) => {
      if (!runningIds.has(key)) {
        staleTextIds.push(key);
      }
    });
    for (let i: number = 0; i < staleTextIds.length; i++) {
      this.workerTextMap.delete(staleTextIds[i]);
      textChanged = true;
    }

    if (stateChanged) {
      this.workerStateSeq += 1;
    }
    if (textChanged) {
      this.flushWorkerTextImmediately();
    }

    const nextCount: number = activeTickets.length;
    if (this.activeTicketCount !== nextCount) {
      this.activeTicketCount = nextCount;
      if (this.onActiveWorkersChangeCb !== null) {
        this.onActiveWorkersChangeCb(nextCount);
      }
    }
  }

  public handleWorkerSessionState(ticketId: string, state: string): void {
    if (ticketId.length === 0) {
      return;
    }
    this.workerStateMap.set(ticketId, state);
    if (state !== 'running') {
      this.workerPendingToolMap.delete(ticketId);
      if (this.workerTextMap.has(ticketId)) {
        this.workerTextMap.delete(ticketId);
        this.flushWorkerTextImmediately();
      }
    }
    this.workerStateSeq += 1;
    if (this.activeTicketDetailId === ticketId) {
      this.scheduleTicketDetailRefresh(ticketId, 80);
    }
  }

  public handleWorkerPart(ticketId: string, part: WorkerStreamPart): void {
    if (ticketId.length === 0) {
      return;
    }
    const partKind: string = part.kind ?? '';
    if (partKind === 'text' || partKind === 'reasoning') {
      const delta: string = typeof part.delta === 'string' ? part.delta : '';
      if (delta.length > 0) {
        const prev: string = this.workerTextMap.get(ticketId) ?? '';
        let combined: string = prev + delta;
        if (combined.length > 4000) {
          combined = combined.substring(combined.length - 4000);
        }
        this.workerTextMap.set(ticketId, combined);
        this.scheduleWorkerTextFlush();
      }
      if (this.workerStateMap.get(ticketId) !== 'running') {
        this.workerStateMap.set(ticketId, 'running');
        this.workerStateSeq += 1;
      }
      return;
    }
    if (partKind === 'step-start') {
      this.workerTextMap.set(ticketId, '');
      this.workerPendingToolMap.delete(ticketId);
      this.flushWorkerTextImmediately();
      if (this.workerStateMap.get(ticketId) !== 'running') {
        this.workerStateMap.set(ticketId, 'running');
        this.workerStateSeq += 1;
      }
      this.scheduleTicketDetailRefresh(ticketId, 160);
      return;
    }
    if (partKind === 'tool-input-start') {
      const toolName: string = typeof part.tool === 'string' ? part.tool : '';
      if (toolName.length > 0) {
        this.workerPendingToolMap.set(ticketId, toolName);
      }
      this.workerStateMap.set(ticketId, 'running');
      this.workerStateSeq += 1;
      return;
    }
    if (partKind === 'tool-call' || partKind === 'tool-result') {
      if (this.workerPendingToolMap.has(ticketId)) {
        this.workerPendingToolMap.delete(ticketId);
        this.workerStateSeq += 1;
      }
      this.scheduleTicketsRefresh(80);
      this.scheduleTicketDetailRefresh(ticketId, 80);
      return;
    }
    if (partKind === 'error') {
      this.workerPendingToolMap.delete(ticketId);
      this.workerStateSeq += 1;
      this.scheduleTicketsRefresh(60);
      this.scheduleTicketDetailRefresh(ticketId, 60);
    }
  }

  public scheduleTicketsRefresh(delayMs: number = 140): void {
    if (this.ticketsRefreshTimer >= 0) {
      return;
    }
    this.ticketsRefreshTimer = setTimeout(() => {
      this.ticketsRefreshTimer = -1;
      this.refreshTickets().catch(() => {});
    }, Math.max(0, delayMs));
  }

  public scheduleTicketDetailRefresh(ticketId: string, delayMs: number = 140): void {
    if (ticketId.length === 0 || this.activeTicketDetailId !== ticketId) {
      return;
    }
    if (this.detailRefreshTimer >= 0) {
      return;
    }
    this.detailRefreshTimer = setTimeout(() => {
      this.detailRefreshTimer = -1;
      this.refreshActiveTicketDetail().catch(() => {});
    }, Math.max(0, delayMs));
  }

  public async refreshTickets(): Promise<void> {
    if (this.ticketsRefreshInFlight) {
      this.ticketsRefreshPending = true;
      return;
    }
    this.ticketsRefreshInFlight = true;
    const seq: number = ++this.ticketsRefreshSeq;
    try {
      const list: Array<TicketItem> = await this.client.fetchTickets();
      if (seq !== this.ticketsRefreshSeq) {
        return;
      }
      this.tickets = list;
      if (this.onTicketCredentialRequestsCb !== null) {
        for (let i: number = 0; i < list.length; i++) {
          const requests: Array<CredentialRequestView> | undefined = list[i].credentialRequests;
          if (requests !== undefined && requests.length > 0) {
            this.onTicketCredentialRequestsCb(list[i]);
          }
        }
      }
      let active: number = 0;
      let stateCleaned: boolean = false;
      let textCleaned: boolean = false;
      for (let i: number = 0; i < list.length; i++) {
        const item: TicketItem = list[i];
        const isDone: boolean = (item.ended !== null && item.ended !== undefined) || item.stage === 'ended';
        if (!isDone) {
          active += 1;
        } else {
          if (this.workerStateMap.has(item.id) || this.workerPendingToolMap.has(item.id)) {
            this.workerStateMap.delete(item.id);
            this.workerPendingToolMap.delete(item.id);
            stateCleaned = true;
          }
          if (this.workerTextMap.has(item.id)) {
            this.workerTextMap.delete(item.id);
            textCleaned = true;
          }
        }
      }
      if (stateCleaned) {
        this.workerStateSeq += 1;
      }
      if (textCleaned) {
        this.workerTextSeq += 1;
      }
      const prevActive: number = this.activeTicketCount;
      this.activeTicketCount = active;
      if (this.onActiveWorkersChangeCb !== null) {
        this.onActiveWorkersChangeCb(active);
      }
      if (prevActive > 0 && active === 0 && list.length > 0 && this.onTicketOutcomeCb !== null) {
        const latestStage: string = (list[0].stage || '').toLowerCase();
        if (latestStage.indexOf('error') >= 0 || latestStage.indexOf('fail') >= 0) {
          this.onTicketOutcomeCb('error');
        } else if (latestStage.indexOf('stop') < 0 && latestStage.indexOf('cancel') < 0) {
          this.onTicketOutcomeCb('success');
        }
      }
      if (this.activeTicketDetailId.length > 0) {
        this.scheduleTicketDetailRefresh(this.activeTicketDetailId, 60);
      }
    } finally {
      this.ticketsRefreshInFlight = false;
      if (this.ticketsRefreshPending) {
        this.ticketsRefreshPending = false;
        this.scheduleTicketsRefresh(100);
      }
    }
  }

  public getPrimaryRunningTicket(): TicketItem | null {
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      if ((item.ended === null || item.ended === undefined) && item.stage !== 'ended' && !item.stage.startsWith('ended/')) {
        return item;
      }
    }
    return null;
  }

  public getRunningTicketsForConversation(conversationId: string, mainConversationId: string = ''): Array<TicketItem> {
    const resolvedId: string = (conversationId === 'main' && mainConversationId.length > 0)
      ? mainConversationId
      : conversationId;
    const matched: Array<TicketItem> = [];
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      const isDone: boolean = (item.ended !== null && item.ended !== undefined) ||
        item.stage === 'ended' || item.stage.startsWith('ended/');
      if (isDone || item.id.startsWith('act_')) {
        continue;
      }
      const itemConv: string = item.conversationId ?? '';
      if (itemConv.length === 0) {
        continue;
      }
      if (itemConv === conversationId || (resolvedId.length > 0 && itemConv === resolvedId)) {
        matched.push(item);
      }
    }
    return matched;
  }

  public hasRunningTicketForConversation(conversationId: string, mainConversationId: string = ''): boolean {
    return this.getRunningTicketsForConversation(conversationId, mainConversationId).length > 0;
  }

  public getLatestCompletedTicket(): TicketItem | null {
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      if (item.ended !== null && item.ended !== undefined) {
        return item;
      }
    }
    return null;
  }

  public async loadTicketDetail(ticketId: string): Promise<TicketDetail | null> {
    this.activeTicketDetailId = ticketId;
    if (this.detailRefreshTimer >= 0) {
      clearTimeout(this.detailRefreshTimer);
      this.detailRefreshTimer = -1;
    }
    if (this.activeTicketDetail !== null && this.activeTicketDetail.ticket.id !== ticketId) {
      this.activeTicketDetail = null;
      this.activeTicketParsed = null;
      this.activeTicketSteps = [];
    }
    this.loadingTicketDetail = true;
    const seq: number = ++this.detailRefreshSeq;
    try {
      const detail: TicketDetail = await this.client.fetchTicketDetail(ticketId);
      if (this.activeTicketDetailId === ticketId && seq === this.detailRefreshSeq) {
        this.applyActiveTicketDetail(detail);
      }
      return detail;
    } finally {
      if (this.activeTicketDetailId === ticketId && seq === this.detailRefreshSeq) {
        this.loadingTicketDetail = false;
      }
    }
  }

  public async refreshActiveTicketDetail(): Promise<void> {
    const targetId: string = this.activeTicketDetailId;
    if (targetId.length === 0) {
      return;
    }
    if (this.detailRefreshInFlight) {
      this.detailRefreshPending = true;
      return;
    }
    this.detailRefreshInFlight = true;
    const seq: number = ++this.detailRefreshSeq;
    try {
      const detail: TicketDetail = await this.client.fetchTicketDetail(targetId);
      if (this.activeTicketDetailId === targetId && seq === this.detailRefreshSeq) {
        this.applyActiveTicketDetail(detail);
      }
    } catch (err) {
      // ignore transient refresh failure
    } finally {
      this.detailRefreshInFlight = false;
      if (this.detailRefreshPending && this.activeTicketDetailId === targetId) {
        this.detailRefreshPending = false;
        this.scheduleTicketDetailRefresh(targetId, 120);
      }
    }
  }

  private applyActiveTicketDetail(detail: TicketDetail): void {
    this.activeTicketDetail = detail;
    this.syncParsedActiveTicket(detail);
    if (this.onTicketCredentialRequestsCb !== null &&
      detail.ticket.credentialRequests !== undefined &&
      detail.ticket.credentialRequests.length > 0) {
      this.onTicketCredentialRequestsCb(detail.ticket);
    }
    const tid: string = detail.ticket.id;
    const ended: boolean = (detail.ticket.ended !== null && detail.ticket.ended !== undefined) ||
      detail.ticket.stage === 'ended';
    if (ended) {
      if (this.workerStateMap.has(tid) || this.workerPendingToolMap.has(tid)) {
        this.workerStateMap.delete(tid);
        this.workerPendingToolMap.delete(tid);
        this.workerStateSeq += 1;
      }
      if (this.workerTextMap.has(tid)) {
        this.workerTextMap.delete(tid);
        this.flushWorkerTextImmediately();
      }
    }
  }

  public clearActiveTicketDetail(): void {
    if (this.detailRefreshTimer >= 0) {
      clearTimeout(this.detailRefreshTimer);
      this.detailRefreshTimer = -1;
    }
    this.detailRefreshPending = false;
    this.detailRefreshSeq += 1;
    this.activeTicketDetailId = '';
    this.activeTicketDetail = null;
    this.activeTicketParsed = null;
    this.activeTicketSteps = [];
    this.loadingTicketDetail = false;
  }

  public async fetchTicketDetail(ticketId: string): Promise<TicketDetail> {
    return await this.client.fetchTicketDetail(ticketId);
  }

  public async stopTicket(ticketId: string): Promise<void> {
    await this.client.stopTicket(ticketId);
    await this.refreshTickets();
  }

  public async retryTicket(ticketId: string): Promise<void> {
    await this.client.retryTicket(ticketId);
    await this.refreshTickets();
  }

  // ── Gmail follow-up (`ticket.followup` capability) ─────────────────────────

  public async refreshFollowupSettings(): Promise<void> {
    this.followupSettingsResponse = await this.client.fetchFollowupSettings();
  }

  public async updateFollowupSettings(patch: FollowupSettingsPatch): Promise<ActionNotice> {
    this.followupSettingsBusy = true;
    try {
      this.followupSettingsResponse = await this.client.updateFollowupSettings(patch);
      await this.refreshTickets().catch(() => {});
      return { ok: true, conflict: false, message: '已更新跟进设置' };
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      return FollowupAttentionHelper.resolveActionFailure(status, raw);
    } finally {
      this.followupSettingsBusy = false;
    }
  }

  public async rescheduleFollowup(ticketId: string, version: number, input: FollowupDueInput): Promise<ActionNotice> {
    const payload: FollowupDueRequest = {
      version: version,
      dueAt: input.dueAt,
      dueLocal: input.dueLocal,
      timezone: input.timezone
    };
    return await this.runFollowupAction(ticketId, () => this.client.rescheduleFollowup(ticketId, payload));
  }

  public async cancelFollowup(ticketId: string, version: number): Promise<ActionNotice> {
    return await this.runFollowupAction(ticketId, () => this.client.cancelFollowup(ticketId, version));
  }

  public async handleFollowup(ticketId: string, version: number): Promise<ActionNotice> {
    return await this.runFollowupAction(ticketId, () => this.client.handleFollowup(ticketId, version));
  }

  public async redraftFollowup(ticketId: string, version: number): Promise<ActionNotice> {
    return await this.runFollowupAction(ticketId, () => this.client.redraftFollowup(ticketId, version));
  }

  public async restartFollowup(ticketId: string, version: number, input: FollowupDueInput): Promise<ActionNotice> {
    const payload: FollowupDueRequest = {
      version: version,
      dueAt: input.dueAt,
      dueLocal: input.dueLocal,
      timezone: input.timezone
    };
    return await this.runFollowupAction(ticketId, () => this.client.restartFollowup(ticketId, payload));
  }

  private async runFollowupAction(ticketId: string, run: () => Promise<FollowupActionResponse>): Promise<ActionNotice> {
    this.followupBusyTicketId = ticketId;
    this.followupNoticeTicketId = '';
    this.followupNotice = '';
    this.followupNoticeTone = 'neutral';
    try {
      const res: FollowupActionResponse = await run();
      this.applyFollowupResponse(ticketId, res);
      const notice: ActionNotice = { ok: true, conflict: false, message: '跟进已更新' };
      this.followupNoticeTicketId = ticketId;
      this.followupNotice = notice.message;
      this.followupNoticeTone = 'success';
      return notice;
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      const notice: ActionNotice = FollowupAttentionHelper.resolveActionFailure(status, raw);
      this.followupNoticeTicketId = ticketId;
      this.followupNotice = notice.message;
      this.followupNoticeTone = notice.conflict ? 'warning' : 'danger';
      if (notice.conflict) {
        // 409 version conflict: pull the latest follow-up/ticket snapshot so the next tap uses the new version.
        await this.refreshTickets().catch(() => {});
        if (this.activeTicketDetailId === ticketId) {
          await this.refreshActiveTicketDetail().catch(() => {});
        }
      }
      return notice;
    } finally {
      this.followupBusyTicketId = '';
    }
  }

  private applyFollowupResponse(ticketId: string, res: FollowupActionResponse): void {
    const nextTickets: Array<TicketItem> = [];
    let ticketChanged: boolean = false;
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      if (item.id !== ticketId) {
        nextTickets.push(item);
        continue;
      }
      ticketChanged = true;
      if (res.ticket !== undefined && res.ticket !== null) {
        nextTickets.push(res.ticket);
      } else {
        item.followup = res.followup;
        nextTickets.push(item);
      }
    }
    if (ticketChanged) {
      this.tickets = nextTickets;
    }
    const detail: TicketDetail | null = this.activeTicketDetail;
    if (detail !== null && detail.ticket.id === ticketId) {
      if (res.ticket !== undefined && res.ticket !== null) {
        detail.ticket = res.ticket;
      } else {
        detail.ticket.followup = res.followup;
      }
      this.activeTicketDetail = detail;
      this.syncParsedActiveTicket(detail);
    }
  }

  public clearFollowupNotice(): void {
    this.followupNoticeTicketId = '';
    this.followupNotice = '';
    this.followupNoticeTone = 'neutral';
  }

  // ── Attention / background pause / digest (`attention` capability) ─────────

  public async refreshAttention(): Promise<void> {
    const overview: AttentionOverview = await this.client.fetchAttention();
    this.attentionOverview = overview;
    this.attentionPreview = null;
  }

  public async previewPause(scopes: Array<PauseScope>): Promise<PauseImpact | null> {
    if (this.attentionBusy) {
      return null;
    }
    this.attentionBusy = true;
    this.attentionNotice = '';
    this.attentionNoticeTone = 'neutral';
    try {
      const payload: PausePreviewRequest = { scopes: scopes };
      const res = await this.client.previewAttention(payload);
      this.attentionPreview = res.pause;
      return res.pause;
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      const notice: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(status, raw);
      this.attentionNotice = notice.message;
      this.attentionNoticeTone = notice.conflict ? 'warning' : 'danger';
      if (notice.conflict) {
        await this.refreshAttention().catch(() => {});
      }
      return null;
    } finally {
      this.attentionBusy = false;
    }
  }

  public async pauseScopes(scopes: Array<PauseScope>): Promise<ActionNotice> {
    if (this.attentionBusy) {
      return { ok: false, conflict: false, message: '正在处理，请稍候' };
    }
    this.attentionBusy = true;
    this.attentionNotice = '';
    this.attentionNoticeTone = 'neutral';
    try {
      const res = await this.client.pauseBackground(scopes);
      this.attentionOverview = res.overview;
      this.attentionPreview = null;
      const notice: ActionNotice = { ok: true, conflict: false, message: '已暂停所选范围的后台检查。' };
      this.attentionNotice = notice.message;
      this.attentionNoticeTone = 'success';
      return notice;
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      const notice: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(status, raw);
      this.attentionNotice = notice.message;
      this.attentionNoticeTone = notice.conflict ? 'warning' : 'danger';
      await this.refreshAttention().catch(() => {});
      return notice;
    } finally {
      this.attentionBusy = false;
    }
  }

  public async resumeScopes(scopes?: Array<PauseScope>): Promise<ActionNotice> {
    if (this.attentionBusy) {
      return { ok: false, conflict: false, message: '正在处理，请稍候' };
    }
    this.attentionBusy = true;
    this.attentionNotice = '';
    this.attentionNoticeTone = 'neutral';
    try {
      const res: PauseResumeResponse = await this.client.resumeBackground(scopes);
      this.attentionOverview = res.overview;
      this.attentionPreview = null;
      const message: string = FollowupAttentionHelper.resolveResumeNotice(res.results ?? []);
      const hasWarning: boolean = message.indexOf('无法核实') >= 0 || message.indexOf('仍在暂停') >= 0 ||
        message.indexOf('状态未知') >= 0;
      const notice: ActionNotice = { ok: true, conflict: false, message: message };
      this.attentionNotice = notice.message;
      this.attentionNoticeTone = hasWarning ? 'warning' : 'success';
      return notice;
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      const notice: ActionNotice = FollowupAttentionHelper.resolvePauseActionNotice(status, raw);
      this.attentionNotice = notice.message;
      this.attentionNoticeTone = notice.conflict ? 'warning' : 'danger';
      await this.refreshAttention().catch(() => {});
      return notice;
    } finally {
      this.attentionBusy = false;
    }
  }

  public clearAttentionPreview(): void {
    this.attentionPreview = null;
  }

  public async refreshDigest(): Promise<void> {
    const env: DigestEnvelope = await this.client.fetchDigest();
    this.digestMatters = env.matters ?? [];
    this.digestCount = env.count !== undefined ? env.count : this.digestMatters.length;
  }

  public async consumeDigestNow(): Promise<ActionNotice> {
    if (this.digestBusy) {
      return { ok: false, conflict: false, message: '正在汇总，请稍候' };
    }
    this.digestBusy = true;
    this.digestNotice = '';
    this.digestNoticeTone = 'neutral';
    try {
      const res = await this.client.consumeDigest();
      const deliveredCount: number = res.delivered !== undefined && res.delivered !== null ? res.delivered.length : 0;
      const message: string = FollowupAttentionHelper.resolveDigestConsumeNotice(deliveredCount, res.bannerSuppressed === true);
      const notice: ActionNotice = { ok: true, conflict: false, message: message };
      this.digestNotice = notice.message;
      this.digestNoticeTone = 'success';
      await this.refreshDigest().catch(() => {});
      return notice;
    } catch (err) {
      const status: number = err instanceof NuonuoApiError ? err.status : 0;
      const raw: string = err instanceof Error ? err.message : '操作失败';
      const notice: ActionNotice = FollowupAttentionHelper.resolveActionFailure(status, raw);
      this.digestNotice = notice.message;
      this.digestNoticeTone = notice.conflict ? 'warning' : 'danger';
      if (notice.conflict) {
        await this.refreshDigest().catch(() => {});
      }
      return notice;
    } finally {
      this.digestBusy = false;
    }
  }

  public async refreshActivityEvents(): Promise<void> {
    const env: ActivityEnvelope = await this.client.fetchActivityEvents();
    this.proactiveModeLabel = env.proactive ?? 'off';
    this.activityEvents = env.events ?? [];
  }

  public async actTrigger(triggerId: string): Promise<void> {
    await this.client.actTrigger(triggerId);
    await this.refreshActivityEvents();
  }

  public async feedbackTrigger(triggerId: string, useful: boolean): Promise<void> {
    await this.client.feedbackTrigger(triggerId, useful);
    await this.refreshActivityEvents();
  }

  public async refreshBrowsers(): Promise<void> {
    const seq: number = ++this.browsersRefreshSeq;
    const next: BrowsersOverview = await this.client.fetchBrowsers();
    if (seq === this.browsersRefreshSeq) {
      this.browsers = next;
    }
  }

  public scheduleBrowsersRefresh(delayMs: number = 0): void {
    if (this.browsersRefreshInFlight) {
      this.browsersRefreshPending = true;
      return;
    }
    if (this.browsersRefreshTimer >= 0) {
      if (delayMs > 0) {
        return;
      }
      clearTimeout(this.browsersRefreshTimer);
      this.browsersRefreshTimer = -1;
    }
    const waitMs: number = Math.max(0, delayMs);
    this.browsersRefreshTimer = setTimeout(() => {
      this.browsersRefreshTimer = -1;
      this.runBackgroundBrowsersRefresh();
    }, waitMs);
  }

  private runBackgroundBrowsersRefresh(): void {
    if (this.browsersRefreshInFlight) {
      this.browsersRefreshPending = true;
      return;
    }
    this.browsersRefreshInFlight = true;
    const runId: number = ++this.browsersBgRunId;
    const seq: number = ++this.browsersRefreshSeq;
    this.client.fetchBrowsers()
      .then((next: BrowsersOverview) => {
        if (runId === this.browsersBgRunId && seq === this.browsersRefreshSeq) {
          this.browsers = next;
        }
      })
      .catch(() => {
        // Non-blocking background refresh must not overturn or delay confirmed POST mutations.
      })
      .finally(() => {
        if (runId !== this.browsersBgRunId) {
          return;
        }
        this.browsersRefreshInFlight = false;
        if (this.browsersRefreshPending) {
          this.browsersRefreshPending = false;
          this.scheduleBrowsersRefresh(60);
        }
      });
  }

  private cloneOpenPage(
    page: OpenPageItem,
    key: string,
    url: string,
    title: string,
    handoff: boolean,
    hasDesktop: boolean,
    computerId?: string
  ): OpenPageItem {
    return {
      key: key,
      kind: page.kind,
      computerId: computerId,
      browser: page.browser,
      tab: page.tab,
      title: title,
      url: url,
      handoff: handoff,
      hasDesktop: hasDesktop
    };
  }

  private applyBrowserPageOpened(res: BrowserOpenResult): void {
    this.browsersRefreshSeq += 1;
    const key: string = (res.key ?? '').trim();
    if (key.length === 0 || this.browsers === null) {
      return;
    }
    const cur: BrowsersOverview = this.browsers;
    const nextPages: Array<OpenPageItem> = [];
    let matched: boolean = false;
    for (let i: number = 0; i < cur.pages.length; i++) {
      const p: OpenPageItem = cur.pages[i];
      if (p.key === key) {
        matched = true;
        const nextUrl: string = (res.url !== undefined && res.url.length > 0) ? res.url : p.url;
        const nextHasDesktop: boolean = res.hasDesktop !== undefined ? res.hasDesktop : p.hasDesktop;
        const nextCompId: string | undefined = (res.computerId !== undefined && res.computerId.length > 0)
          ? res.computerId
          : p.computerId;
        nextPages.push(this.cloneOpenPage(p, p.key, nextUrl, p.title, p.handoff, nextHasDesktop, nextCompId));
      } else {
        nextPages.push(p);
      }
    }
    if (!matched) {
      const isCloud: boolean = BrowserHelper.isCloudKey(key);
      const parsedComp: string = BrowserHelper.parseCloudComputerId(key);
      const compId: string | undefined = (res.computerId !== undefined && res.computerId.length > 0)
        ? res.computerId
        : (parsedComp.length > 0 ? parsedComp : undefined);
      const colonIdx: number = key.lastIndexOf(':');
      const tabId: string = colonIdx >= 0 ? key.substring(colonIdx + 1) : key;
      nextPages.push({
        key: key,
        kind: isCloud ? 'cloud' : 'local',
        computerId: compId,
        browser: isCloud ? (key.split(':')[2] ?? '') : 'local',
        tab: tabId,
        title: '',
        url: res.url ?? '',
        handoff: false,
        hasDesktop: res.hasDesktop === true
      });
    }
    this.browsers = {
      available: cur.available,
      computer: cur.computer,
      pages: nextPages
    };
  }

  private applyBrowserPageHandoff(requestedKey: string, res: BrowserHandoffResult): void {
    this.browsersRefreshSeq += 1;
    if (!res.ok || this.browsers === null) {
      return;
    }
    const effectiveKey: string = (res.key !== undefined && res.key.trim().length > 0)
      ? res.key.trim()
      : requestedKey;
    const cur: BrowsersOverview = this.browsers;
    const nextPages: Array<OpenPageItem> = [];
    let matched: boolean = false;
    for (let i: number = 0; i < cur.pages.length; i++) {
      const p: OpenPageItem = cur.pages[i];
      if (p.key === requestedKey || p.key === effectiveKey) {
        matched = true;
        const nextUrl: string = res.url.length > 0 ? res.url : p.url;
        const nextTitle: string = res.title.length > 0 ? res.title : p.title;
        const nextHasDesktop: boolean = res.hasDesktop || p.hasDesktop;
        const nextCompId: string | undefined = (res.computerId !== undefined && res.computerId.length > 0)
          ? res.computerId
          : p.computerId;
        nextPages.push(this.cloneOpenPage(p, effectiveKey, nextUrl, nextTitle, true, nextHasDesktop, nextCompId));
      } else {
        nextPages.push(p);
      }
    }
    if (matched) {
      this.browsers = {
        available: cur.available,
        computer: cur.computer,
        pages: nextPages
      };
    }
  }

  private applyBrowserPageReturned(key: string): void {
    this.browsersRefreshSeq += 1;
    if (this.browsers === null) {
      return;
    }
    const cur: BrowsersOverview = this.browsers;
    const nextPages: Array<OpenPageItem> = [];
    let changed: boolean = false;
    for (let i: number = 0; i < cur.pages.length; i++) {
      const p: OpenPageItem = cur.pages[i];
      if (p.key === key && p.handoff) {
        changed = true;
        nextPages.push(this.cloneOpenPage(p, p.key, p.url, p.title, false, p.hasDesktop, p.computerId));
      } else {
        nextPages.push(p);
      }
    }
    if (changed) {
      this.browsers = {
        available: cur.available,
        computer: cur.computer,
        pages: nextPages
      };
    }
  }

  private applyBrowserPageClosed(key: string): void {
    this.browsersRefreshSeq += 1;
    if (this.browsers === null) {
      return;
    }
    const cur: BrowsersOverview = this.browsers;
    const nextPages: Array<OpenPageItem> = [];
    let removed: boolean = false;
    for (let i: number = 0; i < cur.pages.length; i++) {
      if (cur.pages[i].key === key) {
        removed = true;
      } else {
        nextPages.push(cur.pages[i]);
      }
    }
    if (removed) {
      this.browsers = {
        available: cur.available,
        computer: cur.computer,
        pages: nextPages
      };
    }
  }

  public async refreshComputers(): Promise<void> {
    this.computers = await this.client.fetchComputers();
  }

  private async browserSessionResult<T>(request: Promise<T>): Promise<T> {
    const generation: number = this.browserSessionGeneration;
    const result: T = await request;
    if (generation !== this.browserSessionGeneration) {
      throw new Error('浏览器操作所属会话已切换');
    }
    return result;
  }

  public async openBrowserPage(url?: string): Promise<BrowserOpenResult> {
    const res: BrowserOpenResult = await this.browserSessionResult(this.client.openBrowserPage(url));
    this.applyBrowserPageOpened(res);
    this.scheduleBrowsersRefresh(0);
    return res;
  }

  public async closeBrowserPage(key: string): Promise<void> {
    await this.browserSessionResult(this.client.closeBrowserPage(key));
    this.applyBrowserPageClosed(key);
    this.scheduleBrowsersRefresh(0);
  }

  public async handoffBrowserPage(key: string): Promise<BrowserHandoffResult> {
    const res: BrowserHandoffResult = await this.browserSessionResult(this.client.handoffBrowserPage(key));
    this.applyBrowserPageHandoff(key, res);
    this.scheduleBrowsersRefresh(0);
    return res;
  }

  public async returnBrowserPage(key: string, note?: string): Promise<void> {
    await this.browserSessionResult(this.client.returnBrowserPage(key, note));
    this.applyBrowserPageReturned(key);
    this.scheduleTicketsRefresh(80);
    this.scheduleBrowsersRefresh(0);
  }

  public async sendBrowserInput(
    key: string,
    action: BrowserInputAction,
    mode?: string
  ): Promise<BrowserInputResult> {
    return await this.client.sendBrowserInput(key, action, mode);
  }

  public async fetchBrowserScreenshot(key: string): Promise<ArrayBuffer> {
    return await this.client.fetchBrowserScreenshot(key);
  }

  public async requestCloudDesktop(
    computerId: string,
    viewOnly: boolean = false
  ): Promise<CloudDesktopStreamResult> {
    return await this.client.requestCloudDesktop(computerId, viewOnly);
  }

  public async resolveCloudDesktopStreamUrl(rawUrl: string | null | undefined): Promise<string> {
    return await this.client.resolveCloudDesktopStreamUrl(rawUrl);
  }

  public async fetchCloudDesktopScreenshot(computerId: string): Promise<ArrayBuffer> {
    return await this.client.fetchCloudDesktopScreenshot(computerId);
  }

  public async fetchTicketBrowserState(ticketId: string): Promise<TicketBrowserStateResponse> {
    return await this.client.fetchTicketBrowserState(ticketId);
  }

  public async fetchTicketBrowserScreenshot(ticketId: string): Promise<ArrayBuffer> {
    return await this.client.fetchTicketBrowserScreenshot(ticketId);
  }

  public async fetchTicketBrowserStepShot(ticketId: string, stepIndex: number): Promise<ArrayBuffer> {
    return await this.client.fetchTicketBrowserStepShot(ticketId, stepIndex);
  }

  public getHandoffTickets(conversationId: string = '', mainConversationId: string = ''): Array<TicketItem> {
    const resolvedId: string = (conversationId === 'main' && mainConversationId.length > 0)
      ? mainConversationId
      : conversationId;
    const matched: Array<TicketItem> = [];
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      const isDone: boolean = (item.ended !== null && item.ended !== undefined) ||
        item.stage === 'ended' || item.stage.startsWith('ended/');
      if (isDone) {
        continue;
      }
      if (item.attention === undefined || item.attention === null || item.attention.kind !== 'handoff') {
        continue;
      }
      if (conversationId.length === 0) {
        matched.push(item);
        continue;
      }
      const itemConv: string = item.conversationId ?? '';
      if (itemConv === conversationId || (resolvedId.length > 0 && itemConv === resolvedId)) {
        matched.push(item);
      }
    }
    return matched;
  }

  public async wakeComputer(computerId: string): Promise<void> {
    this.computers = await this.client.wakeComputer(computerId);
  }

  // ── Companion: Identity (它是谁 · 个性心境 · 记忆信任隔离 · 技能) ─────────

  public async refreshIdentity(): Promise<void> {
    await Promise.all([
      this.refreshPersona().catch(() => {}),
      this.refreshMood().catch(() => {}),
      this.refreshMemories().catch(() => {})
    ]);
  }

  public async refreshPersona(): Promise<void> {
    const next: PersonaInfo = await this.client.fetchPersona();
    this.persona = next;
    if (this.onPersonaUpdatedCb !== null) {
      this.onPersonaUpdatedCb(next);
    }
  }

  public async updatePersona(patch: Partial<PersonaInfo>): Promise<void> {
    const next: PersonaInfo = await this.client.updatePersona(patch);
    this.persona = next;
    if (this.onPersonaUpdatedCb !== null) {
      this.onPersonaUpdatedCb(next);
    }
  }

  public async refreshMood(): Promise<void> {
    this.mood = await this.client.fetchMood();
  }

  public async updateMood(payload: MoodUpdatePayload): Promise<void> {
    this.mood = await this.client.updateMood(payload);
  }

  public async resetMood(): Promise<void> {
    this.mood = await this.client.resetMood();
  }

  public async pinMoodDiary(entryId: string, pinned: boolean): Promise<void> {
    await this.client.pinMoodDiary(entryId, pinned);
    await this.refreshMood();
  }

  public async deleteMoodDiary(entryId: string): Promise<void> {
    await this.client.deleteMoodDiary(entryId);
    await this.refreshMood();
  }

  public async refreshInstructions(): Promise<void> {
    this.instructions = await this.client.fetchInstructions();
  }

  public async saveInstructions(body: string): Promise<void> {
    await this.client.updateInstructions(body);
    await this.refreshInstructions();
  }

  public async refreshMemories(): Promise<void> {
    const all: Array<MemoryItem> = await this.client.fetchMemories();
    this.memories = all;
    this.splitMemoryBuckets(all);
  }

  public async confirmPendingMemory(memoryId: string, editedText?: string): Promise<void> {
    if (editedText !== undefined && editedText.trim().length > 0) {
      await this.client.patchMemory(memoryId, 'edit', editedText.trim());
    }
    await this.client.patchMemory(memoryId, 'confirm');
    await this.refreshMemories();
  }

  public async rejectPendingMemory(memoryId: string): Promise<void> {
    await this.client.patchMemory(memoryId, 'reject');
    await this.refreshMemories();
  }

  public async addMemory(kind: string, textBody: string): Promise<void> {
    await this.client.addMemory(kind, textBody.trim());
    await this.refreshMemories();
  }

  public async deleteMemory(memoryId: string): Promise<void> {
    await this.client.deleteMemory(memoryId);
    await this.refreshMemories();
  }

  public async refreshSkills(): Promise<void> {
    this.skills = await this.client.fetchSkills();
  }

  public async createSkill(payload: CreateSkillPayload): Promise<void> {
    await this.client.createSkill(payload);
    await this.refreshSkills();
  }

  public async patchSkill(skillId: string, patch: PatchSkillPayload): Promise<void> {
    await this.client.patchSkill(skillId, patch);
    await this.refreshSkills();
  }

  public async deleteSkill(skillId: string): Promise<void> {
    await this.client.deleteSkill(skillId);
    await this.refreshSkills();
  }

  // ── Settings Data ──────────────────────────────────────────────────────────

  public async refreshSecuritySettings(): Promise<void> {
    await Promise.all([
      this.client.fetchReviewSettings().then((s: ReviewSettings) => { this.reviewSettings = s; }).catch(() => {}),
      this.client.fetchExecutionSettings().then((s: ExecutionSettings) => { this.executionSettings = s; }).catch(() => {}),
      this.client.fetchAccessSettings().then((s: AccessSettings) => { this.accessSettings = s; }).catch(() => {})
    ]);
  }

  public async saveReviewSettings(settings: ReviewSettings): Promise<void> {
    this.reviewSettings = await this.client.saveReviewSettings(settings);
  }

  public async saveExecutionSettings(settings: ExecutionSettings): Promise<void> {
    this.executionSettings = await this.client.saveExecutionSettings(settings);
  }

  public async refreshModelsAndUsage(days: number = 30): Promise<void> {
    await Promise.all([
      this.client.fetchCatalog().then((c: CatalogResponse) => {
        this.catalogRoles = c.roles;
        this.reasoningLevels = c.reasoningLevels;
      }).catch(() => {}),
      this.client.fetchProviders().then((p: Array<ProviderItem>) => { this.providers = p; }).catch(() => {}),
      this.client.fetchRoles().then((r: RolesResponse) => { this.rolesResponse = r; }).catch(() => {}),
      this.client.fetchUsage(days).then((u: Array<UsageRow>) => { this.usageRows = u; }).catch(() => {})
    ]);
  }

  public async saveRoleConfig(roleId: string, config: RoleConfig): Promise<void> {
    await this.client.saveRole(roleId, config);
    this.rolesResponse = await this.client.fetchRoles();
  }

  public async refreshSourcesAndRoutines(): Promise<void> {
    await Promise.all([
      this.client.fetchSources().then((s: Array<SourceInfo>) => { this.sources = s; }).catch(() => {}),
      this.client.fetchRoutines().then((r: Array<RoutineItem>) => { this.routines = r; }).catch(() => {})
    ]);
  }

  public async saveSource(sourceId: string, enabled: boolean, config: Record<string, Object>): Promise<void> {
    this.sources = await this.client.saveSource(sourceId, enabled, config);
  }

  public async pollSourceNow(sourceId: string): Promise<void> {
    this.sources = await this.client.pollSourceNow(sourceId);
  }

  public async toggleRoutine(routineId: string, enabled: boolean): Promise<void> {
    await this.client.toggleRoutine(routineId, enabled);
    this.routines = await this.client.fetchRoutines();
  }

  public async runRoutineNow(routineId: string): Promise<void> {
    await this.client.runRoutineNow(routineId);
  }

  public async refreshProactiveSettings(): Promise<void> {
    const env: ProactiveEnvelope = await this.client.fetchProactiveSettings();
    this.proactiveSettings = env.settings;
  }

  public async saveProactiveSettings(settings: ProactiveSettings): Promise<void> {
    this.proactiveSettings = await this.client.saveProactiveSettings(settings);
  }

  public async refreshNotifySettings(): Promise<void> {
    this.notifySettings = await this.client.fetchNotifySettings();
  }

  public async saveNotifySettings(patch: NotifyPatchPayload): Promise<void> {
    this.notifySettings = await this.client.saveNotifySettings(patch);
  }

  public async sendTestNotification(): Promise<void> {
    await this.client.testNotification();
  }

  public async refreshDevicesAndSessions(): Promise<void> {
    await Promise.all([
      this.client.fetchAuthStatus().then((a: AuthStatusSummary) => { this.authStatus = a; }).catch(() => {}),
      this.client.fetchDevices().then((d: Array<DeviceSummary>) => { this.devices = d; }).catch(() => {}),
      this.client.fetchSessions().then((s: Array<SessionSummary>) => { this.sessions = s; }).catch(() => {})
    ]);
  }

  public async revokeDevice(deviceId: string): Promise<void> {
    await this.client.revokeDevice(deviceId);
    await this.refreshDevicesAndSessions();
  }

  public async revokeSession(sessionId: string): Promise<void> {
    await this.client.revokeSession(sessionId);
    await this.refreshDevicesAndSessions();
  }

  public applySubmittedSurface(surfaceId: string, updatedSurface: NuonuoSurface): void {
    let changed: boolean = false;
    const next: Array<TicketItem> = [];
    for (let i: number = 0; i < this.tickets.length; i++) {
      const t: TicketItem = this.tickets[i];
      if (t.attention !== undefined && t.attention !== null &&
        t.attention.surface !== undefined && t.attention.surface !== null &&
        t.attention.surface.surfaceId === surfaceId) {
        t.attention.surface = updatedSurface;
        changed = true;
      }
      next.push(t);
    }
    if (changed) {
      this.tickets = next;
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  private replaceFeedItem(updated: FeedItem): void {
    const next: Array<FeedItem> = [];
    for (let i: number = 0; i < this.feedItems.length; i++) {
      if (this.feedItems[i].id === updated.id) {
        next.push(updated);
      } else {
        next.push(this.feedItems[i]);
      }
    }
    this.feedItems = next;
  }

  private splitMemoryBuckets(all: Array<MemoryItem>): void {
    const pending: Array<MemoryItem> = [];
    const active: Array<MemoryItem> = [];
    for (let i: number = 0; i < all.length; i++) {
      if (all[i].status === 'pending') {
        pending.push(all[i]);
      } else {
        active.push(all[i]);
      }
    }
    this.pendingMemories = pending;
    this.activeMemories = active;
  }
}
