import {
  AccessSettings,
  ActivityEnvelope,
  ActivityEvent,
  ArtifactItem,
  AuthStatusSummary,
  BrowserHandoffResult,
  BrowserInputAction,
  BrowserInputResult,
  BrowserOpenResult,
  BrowsersOverview,
  CatalogResponse,
  ComputerView,
  CreateGoalStepRequest,
  DeviceSummary,
  ExecutionSettings,
  FeedEnvelope,
  FeedItem,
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
  PatchGoalRequest,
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
  TicketDetail,
  TicketItem,
  UsageRow
} from '../api/Models';
import {
  CreateSkillPayload,
  MoodUpdatePayload,
  NotifyPatchPayload,
  NuonuoClient,
  PatchSkillPayload
} from '../api/NuonuoClient';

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
  @Trace public loadingTicketDetail: boolean = false;
  @Trace public activityEvents: Array<ActivityEvent> = [];
  @Trace public proactiveModeLabel: string = 'off';
  @Trace public browsers: BrowsersOverview | null = null;
  @Trace public computers: Array<ComputerView> = [];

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

  constructor(client: NuonuoClient) {
    this.client = client;
  }

  public setOnActiveWorkersChange(cb: (count: number) => void): void {
    this.onActiveWorkersChangeCb = cb;
  }

  public clear(): void {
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
    this.loadingTicketDetail = false;
    this.activityEvents = [];
    this.proactiveModeLabel = 'off';
    this.browsers = null;
    this.computers = [];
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
   * Never attaches accessToken or refreshToken to URLs.
   */
  public async requestArtifactPreviewUrl(artifactId: string): Promise<string> {
    const path: string = `/v1/artifacts/${encodeURIComponent(artifactId)}`;
    return await this.client.createResourceTicket(path, 4);
  }

  public async fetchArtifactText(artifactId: string): Promise<string> {
    return await this.client.fetchArtifactText(artifactId);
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

  public async refreshTickets(): Promise<void> {
    const list: Array<TicketItem> = await this.client.fetchTickets();
    this.tickets = list;
    let active: number = 0;
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].ended === null || list[i].ended === undefined) {
        active += 1;
      }
    }
    this.activeTicketCount = active;
    if (this.onActiveWorkersChangeCb !== null) {
      this.onActiveWorkersChangeCb(active);
    }
    if (this.activeTicketDetailId.length > 0) {
      this.refreshActiveTicketDetail().catch(() => {});
    }
  }

  public getPrimaryRunningTicket(): TicketItem | null {
    for (let i: number = 0; i < this.tickets.length; i++) {
      const item: TicketItem = this.tickets[i];
      if (item.ended === null || item.ended === undefined) {
        return item;
      }
    }
    return null;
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
    if (this.activeTicketDetail !== null && this.activeTicketDetail.ticket.id !== ticketId) {
      this.activeTicketDetail = null;
    }
    this.loadingTicketDetail = true;
    try {
      const detail: TicketDetail = await this.client.fetchTicketDetail(ticketId);
      if (this.activeTicketDetailId === ticketId) {
        this.activeTicketDetail = detail;
      }
      return detail;
    } finally {
      if (this.activeTicketDetailId === ticketId) {
        this.loadingTicketDetail = false;
      }
    }
  }

  public async refreshActiveTicketDetail(): Promise<void> {
    const targetId: string = this.activeTicketDetailId;
    if (targetId.length === 0) {
      return;
    }
    try {
      const detail: TicketDetail = await this.client.fetchTicketDetail(targetId);
      if (this.activeTicketDetailId === targetId) {
        this.activeTicketDetail = detail;
      }
    } catch (err) {
      // ignore transient refresh failure
    }
  }

  public clearActiveTicketDetail(): void {
    this.activeTicketDetailId = '';
    this.activeTicketDetail = null;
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
    this.browsers = await this.client.fetchBrowsers();
  }

  public async refreshComputers(): Promise<void> {
    this.computers = await this.client.fetchComputers();
  }

  public async openBrowserPage(url?: string): Promise<BrowserOpenResult> {
    const res: BrowserOpenResult = await this.client.openBrowserPage(url);
    await this.refreshBrowsers();
    return res;
  }

  public async closeBrowserPage(key: string): Promise<void> {
    await this.client.closeBrowserPage(key);
    await this.refreshBrowsers();
  }

  public async handoffBrowserPage(key: string): Promise<BrowserHandoffResult> {
    const res: BrowserHandoffResult = await this.client.handoffBrowserPage(key);
    await this.refreshBrowsers();
    return res;
  }

  public async returnBrowserPage(key: string, note?: string): Promise<void> {
    await this.client.returnBrowserPage(key, note);
    await this.refreshBrowsers();
  }

  public async sendBrowserInput(key: string, action: BrowserInputAction): Promise<BrowserInputResult> {
    return await this.client.sendBrowserInput(key, action);
  }

  public async fetchBrowserScreenshot(key: string): Promise<ArrayBuffer> {
    return await this.client.fetchBrowserScreenshot(key);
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
    this.persona = await this.client.fetchPersona();
  }

  public async updatePersona(patch: Partial<PersonaInfo>): Promise<void> {
    this.persona = await this.client.updatePersona(patch);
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
