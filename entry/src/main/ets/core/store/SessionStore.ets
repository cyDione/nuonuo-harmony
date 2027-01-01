import { ConfigurationConstant, common } from '@kit.AbilityKit';
import {
  ClientPrefsInfo,
  ClientPrefsPatchPayload,
  CompanionSheetTab,
  HelloResponse,
  LocalUiPrefs,
  MochiStatus,
  RootTab,
  ServerProfile
} from '../api/Models';
import { NuonuoClient } from '../api/NuonuoClient';
import { CredentialProtocol } from '../api/CredentialProtocol';
import { ServerRegistry } from '../auth/ServerRegistry';
import { NuonuoPalette, NuonuoTheme } from '../../shared/theme/NuonuoTheme';
import { WindowUtil } from '../../shared/layout/WindowUtil';

export class MiniBarMode {
  public static readonly IDLE: string = 'idle';
  public static readonly WORKING: string = 'working';
  public static readonly RECORDING: string = 'recording';
  public static readonly TRANSCRIBING: string = 'transcribing';
  public static readonly TTS: string = 'tts';
  public static readonly APPROVAL: string = 'approval';
}

/**
 * Pure ArkUI V2 session, theme, capability, and Mochi miniBar state store.
 * Zero showcase/demo pollution: localPreviewMode defaults strictly to false.
 */
@ObservedV2
export class SessionStore {
  // Multi-server registry
  @Trace public servers: Array<ServerProfile> = [];
  @Trace public activeServerId: string = '';

  // Connection & auth
  @Trace public initialized: boolean = false;
  @Trace public authenticated: boolean = false;
  @Trace public online: boolean = false;
  @Trace public connecting: boolean = false;
  @Trace public authError: string = '';
  @Trace public hello: HelloResponse | null = null;
  @Trace public assistantName: string = '糯糯';

  // Navigation & Companion sheet
  @Trace public activeTab: RootTab = RootTab.CHAT;
  @Trace public companionSheetOpen: boolean = false;
  @Trace public companionSheetTab: CompanionSheetTab = CompanionSheetTab.ACTIVITY;

  // Appearance & synced client preferences
  @Trace public themeModeOverride: string = 'auto'; // 'auto' | 'light' | 'dark'
  @Trace public activeAccent: string = 'berry';
  @Trace public fontScaleStep: number = 1;
  @Trace public reduceMotion: boolean = false;
  @Trace public quietGuardEnabled: boolean = false;
  @Trace public quietGuardFrom: string = '23:00';
  @Trace public quietGuardTo: string = '08:00';
  @Trace public briefEnabled: boolean = true;
  @Trace public briefWeekdaysOnly: boolean = true;
  @Trace public localPreviewMode: boolean = false;
  @Trace public hdsMaterialTier: string = 'high'; // 'low' (SMOOTH) | 'medium' (GENTLE) | 'high' (EXQUISITE)
  @Trace public isDarkQuietMode: boolean = false;
  @Trace public palette: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  // Mochi & HdsTabs miniBar live state
  @Trace public mochiStatus: string = MochiStatus.IDLE;
  @Trace public miniBarMode: string = MiniBarMode.IDLE;
  @Trace public voiceRecording: boolean = false;
  @Trace public voiceTranscribing: boolean = false;
  @Trace public voiceCancelArmed: boolean = false;
  @Trace public voiceLevel: number = 0;
  @Trace public voiceElapsedMs: number = 0;
  @Trace public ttsPlayingMessageId: string = '';

  // Pairing deep-link & HdsSnackBar toast bridge
  @Trace public pendingPairUri: string = '';
  @Trace public snackMessage: string = '';
  @Trace public snackTone: string = 'neutral';
  @Trace public snackSeq: number = 0;

  private readonly registry: ServerRegistry;
  private readonly client: NuonuoClient;
  private appContext: common.ApplicationContext | null = null;
  private lastAppliedColorMode: number = -999;
  private syncingAppColorMode: boolean = false;
  private pendingRecomputeAfterColorSync: boolean = false;
  private dirtyClientPrefs: Array<string> = [];
  private handMode: string = 'auto';
  private userSplitWidthVp: number = 320;
  private pendingApprovalsCount: number = 0;
  private activeWorkersCount: number = 0;
  private assistantTyping: boolean = false;
  private assistantStreaming: boolean = false;
  private transientMochiStatus: string = '';
  private transientTimerId: number = -1;
  private idleSleepTimerId: number = -1;
  private idleSleeping: boolean = false;
  private static readonly IDLE_SLEEP_MS: number = 180000;
  private companionBackHandler: (() => boolean) | null = null;
  private companionInnerBackHandler: (() => boolean) | null = null;

  constructor(registry: ServerRegistry, client: NuonuoClient) {
    this.registry = registry;
    this.client = client;
  }

  public setAppContext(ctx: common.ApplicationContext | null): void {
    if (this.appContext === ctx) {
      return;
    }
    this.appContext = ctx;
    this.lastAppliedColorMode = -999;
    if (this.appContext !== null && this.initialized) {
      this.syncAppColorMode();
    }
  }

  public async loadPersistedState(context: common.Context): Promise<void> {
    try {
      this.setAppContext(context.getApplicationContext());
    } catch (err) {
      this.setAppContext(null);
    }
    await this.registry.init(context);
    const loadedServers: Array<ServerProfile> = await this.registry.loadServers();
    const loadedActiveId: string = await this.registry.loadActiveServerId();
    const prefs: LocalUiPrefs = await this.registry.loadUiPrefs();

    this.servers = loadedServers;
    this.activeServerId = loadedActiveId;
    if (this.activeServerId.length === 0 && loadedServers.length > 0) {
      this.activeServerId = loadedServers[0].id;
    }

    this.themeModeOverride = prefs.themeModeOverride;
    this.activeAccent = prefs.clientAccent && NuonuoTheme.isValidAccent(prefs.clientAccent)
      ? prefs.clientAccent
      : 'berry';
    this.fontScaleStep = prefs.fontScaleStep;
    this.reduceMotion = prefs.reduceMotion === true;
    this.quietGuardEnabled = prefs.quietGuardEnabled;
    this.quietGuardFrom = prefs.quietGuardFrom;
    this.quietGuardTo = prefs.quietGuardTo;
    this.handMode = prefs.handMode;
    this.userSplitWidthVp = prefs.userSplitWidthVp;
    this.briefEnabled = prefs.briefEnabled !== false;
    this.briefWeekdaysOnly = prefs.briefWeekdaysOnly !== false;
    this.localPreviewMode = prefs.localPreviewMode === true;
    this.hdsMaterialTier = (prefs.hdsMaterialTier === 'low' || prefs.hdsMaterialTier === 'medium' || prefs.hdsMaterialTier === 'high')
      ? prefs.hdsMaterialTier
      : 'high';
    this.dirtyClientPrefs = prefs.dirtyClientPrefs ? prefs.dirtyClientPrefs.slice() : [];

    this.recomputeAssistantName();
    this.recomputeTheme();
    this.initialized = true;
  }

  public getActiveServer(): ServerProfile | null {
    for (let i: number = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === this.activeServerId) {
        return this.servers[i];
      }
    }
    return null;
  }

  public recomputeAssistantName(): void {
    if (this.hello !== null && this.hello.assistant.name.trim().length > 0) {
      this.assistantName = this.hello.assistant.name.trim();
      return;
    }
    const active: ServerProfile | null = this.getActiveServer();
    if (active !== null && active.assistantName.trim().length > 0) {
      this.assistantName = active.assistantName.trim();
      return;
    }
    this.assistantName = '糯糯';
  }

  public syncAssistantName(name: string, color?: string): void {
    const trimmed: string = name.trim();
    if (trimmed.length === 0) {
      return;
    }
    this.assistantName = trimmed;
    if (this.hello !== null) {
      const cur: HelloResponse = this.hello;
      this.hello = {
        protocol: cur.protocol,
        server: cur.server,
        assistant: {
          name: trimmed,
          avatar: cur.assistant.avatar,
          color: color && color.length > 0 ? color : cur.assistant.color,
          language: cur.assistant.language
        },
        device: cur.device,
        sessionId: cur.sessionId,
        mainConversationId: cur.mainConversationId,
        features: cur.features,
        limits: cur.limits
      };
    }
    const active: ServerProfile | null = this.getActiveServer();
    if (active !== null) {
      const nextColor: string = color && color.length > 0 ? color : active.assistantColor;
      if (active.assistantName !== trimmed || active.assistantColor !== nextColor) {
        const updated: ServerProfile = {
          id: active.id,
          name: active.name,
          hostLabel: active.hostLabel,
          baseUrl: active.baseUrl,
          version: active.version,
          assistantName: trimmed,
          assistantColor: nextColor
        };
        this.upsertServer(updated, true).catch(() => {});
      }
    }
  }

  public getAssistantName(): string {
    return this.assistantName.trim().length > 0 ? this.assistantName.trim() : '糯糯';
  }

  public getMainConversationId(): string {
    if (this.hello !== null && this.hello.mainConversationId.trim().length > 0) {
      return this.hello.mainConversationId.trim();
    }
    return 'main';
  }

  public hasFeature(featureName: string): boolean {
    if (this.hello === null || !Array.isArray(this.hello.features)) {
      return false;
    }
    return this.hello.features.indexOf(featureName) >= 0;
  }

  /** Capability negotiation for secure credential input cards; older servers without `credentials.v1` degrade gracefully. */
  public hasCredentialsV1(): boolean {
    if (this.hello === null) {
      return false;
    }
    return CredentialProtocol.hasCredentialFeature(this.hello.features);
  }

  public hasScope(scope: string): boolean {
    if (this.hello === null || !Array.isArray(this.hello.device.scopes)) {
      return false;
    }
    const scopes: Array<string> = this.hello.device.scopes;
    return scopes.indexOf('admin') >= 0 || scopes.indexOf(scope) >= 0;
  }

  public isAdmin(): boolean {
    if (this.hello === null || !Array.isArray(this.hello.device.scopes)) {
      return false;
    }
    return this.hello.device.scopes.indexOf('admin') >= 0;
  }

  public async upsertServer(profile: ServerProfile, setActive: boolean = true): Promise<void> {
    const next: Array<ServerProfile> = [];
    let replaced: boolean = false;
    for (let i: number = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === profile.id) {
        next.push(profile);
        replaced = true;
      } else {
        next.push(this.servers[i]);
      }
    }
    if (!replaced) {
      next.push(profile);
    }
    this.servers = next;
    if (setActive) {
      this.activeServerId = profile.id;
    }
    this.recomputeAssistantName();
    await this.registry.saveServers(this.servers, this.activeServerId);
  }

  public async removeServer(serverId: string): Promise<void> {
    const next: Array<ServerProfile> = [];
    for (let i: number = 0; i < this.servers.length; i++) {
      if (this.servers[i].id !== serverId) {
        next.push(this.servers[i]);
      }
    }
    this.servers = next;
    if (this.activeServerId === serverId) {
      this.activeServerId = next.length > 0 ? next[0].id : '';
    }
    this.recomputeAssistantName();
    await this.registry.saveServers(this.servers, this.activeServerId);
  }

  public async selectActiveServerId(serverId: string): Promise<void> {
    this.activeServerId = serverId;
    this.recomputeAssistantName();
    await this.registry.saveServers(this.servers, this.activeServerId);
  }

  public applyHello(hello: HelloResponse): void {
    this.hello = hello;
    this.authenticated = true;
    this.online = true;
    this.authError = '';
    this.recomputeAssistantName();
    if (this.localPreviewMode) {
      this.setLocalPreviewMode(false).catch(() => {});
    }
    const active: ServerProfile | null = this.getActiveServer();
    if (active !== null) {
      const updated: ServerProfile = {
        id: active.id,
        name: hello.server.name.length > 0 ? hello.server.name : active.name,
        hostLabel: active.hostLabel,
        baseUrl: active.baseUrl,
        version: hello.server.version,
        assistantName: hello.assistant.name,
        assistantColor: hello.assistant.color
      };
      this.upsertServer(updated, true).catch(() => {});
    }
    this.recomputeMochiState();
  }

  public markAuthLost(message: string = ''): void {
    this.authenticated = false;
    this.online = false;
    this.hello = null;
    this.authError = message;
    this.recomputeAssistantName();
    this.recomputeMochiState();
  }

  public resolveKeyboardAppearance(): KeyboardAppearance {
    return this.isDarkQuietMode ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE;
  }

  private resolveEffectiveDark(): boolean {
    if (this.themeModeOverride === 'dark') {
      return true;
    }
    if (this.themeModeOverride === 'light') {
      return false;
    }
    return WindowUtil.get().isSystemDark || this.isInsideQuietGuardWindow();
  }

  public recomputeTheme(): void {
    if (this.syncingAppColorMode) {
      this.pendingRecomputeAfterColorSync = true;
      return;
    }
    const dark: boolean = this.resolveEffectiveDark();
    this.isDarkQuietMode = dark;
    this.palette = NuonuoTheme.resolve(dark, this.activeAccent, this.fontScaleStep);
    WindowUtil.get().syncSystemBarStyle(dark);
    this.syncAppColorMode();
  }

  private syncAppColorMode(): void {
    if (this.appContext === null || this.syncingAppColorMode) {
      return;
    }
    let targetMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (this.themeModeOverride === 'dark' || (this.themeModeOverride === 'auto' && this.isInsideQuietGuardWindow())) {
      targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } else if (this.themeModeOverride === 'light') {
      targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    const targetValue: number = targetMode as number;
    if (this.lastAppliedColorMode !== targetValue) {
      const prevMode: number = this.lastAppliedColorMode;
      this.lastAppliedColorMode = targetValue;
      this.syncingAppColorMode = true;
      this.pendingRecomputeAfterColorSync = false;
      try {
        this.appContext.setColorMode(targetMode);
      } catch (err) {
        this.lastAppliedColorMode = prevMode;
      } finally {
        this.syncingAppColorMode = false;
      }
      if (this.pendingRecomputeAfterColorSync) {
        this.pendingRecomputeAfterColorSync = false;
        if (this.resolveEffectiveDark() !== this.isDarkQuietMode) {
          this.recomputeTheme();
        }
      }
    }
  }

  public async setThemeMode(mode: string, syncServer: boolean = true): Promise<void> {
    const normalized: string = mode === 'dark' || mode === 'light' ? mode : 'auto';
    this.themeModeOverride = normalized;
    this.recomputeTheme();
    this.markPrefDirty('theme');
    await this.persistUiPrefs();
    if (syncServer && this.authenticated) {
      const serverTheme: string = normalized === 'auto' ? 'system' : normalized;
      await this.pushClientPrefs({ theme: serverTheme, broadcast: true }, 'theme');
    }
  }

  public async setAccent(accentKey: string, syncServer: boolean = true): Promise<void> {
    if (!NuonuoTheme.isValidAccent(accentKey)) {
      return;
    }
    this.activeAccent = accentKey;
    this.recomputeTheme();
    this.markPrefDirty('accent');
    await this.persistUiPrefs();
    if (syncServer && this.authenticated) {
      await this.pushClientPrefs({ accent: accentKey, broadcast: true }, 'accent');
    }
  }

  public async setFontScaleStep(step: number, syncServer: boolean = true): Promise<void> {
    const clamped: number = Math.min(4, Math.max(0, Math.round(step)));
    this.fontScaleStep = clamped;
    this.recomputeTheme();
    this.markPrefDirty('text');
    await this.persistUiPrefs();
    if (syncServer && this.authenticated) {
      const textBucket: string = clamped <= 0 ? 'small' : (clamped >= 3 ? 'large' : 'normal');
      await this.pushClientPrefs({ text: textBucket, broadcast: true }, 'text');
    }
  }

  public async setReduceMotion(enabled: boolean, syncServer: boolean = true): Promise<void> {
    this.reduceMotion = enabled;
    this.markPrefDirty('reduceMotion');
    await this.persistUiPrefs();
    if (syncServer && this.authenticated) {
      await this.pushClientPrefs({ reduceMotion: enabled, broadcast: true }, 'reduceMotion');
    }
  }

  public async setQuietGuard(enabled: boolean, fromTime?: string, toTime?: string): Promise<void> {
    this.quietGuardEnabled = enabled;
    if (fromTime !== undefined && fromTime.length > 0) {
      this.quietGuardFrom = fromTime;
    }
    if (toTime !== undefined && toTime.length > 0) {
      this.quietGuardTo = toTime;
    }
    this.recomputeTheme();
    await this.persistUiPrefs();
  }

  public async setLocalPreviewMode(enabled: boolean): Promise<void> {
    this.localPreviewMode = enabled;
    await this.persistUiPrefs();
  }

  public async setHdsMaterialTier(tier: string): Promise<void> {
    const normalized: string = (tier === 'low' || tier === 'medium' || tier === 'high') ? tier : 'high';
    if (this.hdsMaterialTier === normalized) {
      return;
    }
    this.hdsMaterialTier = normalized;
    await this.persistUiPrefs();
  }

  public async syncServerClientPrefs(): Promise<void> {
    if (!this.authenticated) {
      return;
    }
    try {
      // Flush locally modified prefs first so user's offline changes win.
      if (this.dirtyClientPrefs.length > 0) {
        const patch: ClientPrefsPatchPayload = { broadcast: true };
        if (this.dirtyClientPrefs.indexOf('accent') >= 0) {
          patch.accent = this.activeAccent;
        }
        if (this.dirtyClientPrefs.indexOf('theme') >= 0) {
          patch.theme = this.themeModeOverride === 'auto' ? 'system' : this.themeModeOverride;
        }
        if (this.dirtyClientPrefs.indexOf('text') >= 0) {
          patch.text = this.fontScaleStep <= 0 ? 'small' : (this.fontScaleStep >= 3 ? 'large' : 'normal');
        }
        if (this.dirtyClientPrefs.indexOf('reduceMotion') >= 0) {
          patch.reduceMotion = this.reduceMotion;
        }
        await this.client.updateClientPrefs(patch);
        this.dirtyClientPrefs = [];
        await this.persistUiPrefs();
      }
      const remote: ClientPrefsInfo = await this.client.fetchClientPrefs();
      await this.applyRemoteClientPrefs(remote);
    } catch (err) {
      // Optional sync: tolerate older servers or transient offline states
    }
  }

  public async applyRemoteClientPrefs(remote: ClientPrefsInfo): Promise<void> {
    let changed: boolean = false;
    if (typeof remote.accent === 'string' && NuonuoTheme.isValidAccent(remote.accent) &&
      this.dirtyClientPrefs.indexOf('accent') < 0 && remote.accent !== this.activeAccent) {
      this.activeAccent = remote.accent;
      changed = true;
    }
    if (typeof remote.theme === 'string' && this.dirtyClientPrefs.indexOf('theme') < 0) {
      const mapped: string = remote.theme === 'dark' ? 'dark' : (remote.theme === 'light' ? 'light' : 'auto');
      if (mapped !== this.themeModeOverride) {
        this.themeModeOverride = mapped;
        changed = true;
      }
    }
    if (typeof remote.reduceMotion === 'boolean' && this.dirtyClientPrefs.indexOf('reduceMotion') < 0 &&
      remote.reduceMotion !== this.reduceMotion) {
      this.reduceMotion = remote.reduceMotion;
      changed = true;
    }
    if (changed) {
      this.recomputeTheme();
      await this.persistUiPrefs();
    }
  }

  public updateSignalCounts(
    pendingApprovals: number,
    activeWorkers: number,
    typing: boolean,
    streaming: boolean = false
  ): void {
    this.pendingApprovalsCount = pendingApprovals;
    this.activeWorkersCount = activeWorkers;
    this.assistantTyping = typing;
    this.assistantStreaming = streaming;
    if (pendingApprovals > 0 || activeWorkers > 0 || typing || streaming) {
      this.idleSleeping = false;
      if (this.transientMochiStatus === MochiStatus.SUCCESS) {
        this.clearTransientTimer();
        this.transientMochiStatus = '';
      }
    }
    this.recomputeMochiState();
  }

  public triggerTransientMochiStatus(status: string, durationMs: number = 1800): void {
    this.clearTransientTimer();
    this.idleSleeping = false;
    this.transientMochiStatus = status;
    this.recomputeMochiState();
    this.transientTimerId = setTimeout(() => {
      this.transientTimerId = -1;
      this.transientMochiStatus = '';
      this.recomputeMochiState();
    }, durationMs);
  }

  public noteUserActivity(): void {
    if (this.idleSleeping) {
      this.idleSleeping = false;
      this.recomputeMochiState();
      return;
    }
    if (this.mochiStatus === MochiStatus.IDLE) {
      this.armIdleSleepTimer();
    }
  }

  private clearTransientTimer(): void {
    if (this.transientTimerId >= 0) {
      clearTimeout(this.transientTimerId);
      this.transientTimerId = -1;
    }
  }

  private clearIdleSleepTimer(): void {
    if (this.idleSleepTimerId >= 0) {
      clearTimeout(this.idleSleepTimerId);
      this.idleSleepTimerId = -1;
    }
  }

  private armIdleSleepTimer(): void {
    this.clearIdleSleepTimer();
    if (!this.authenticated || !this.online) {
      return;
    }
    this.idleSleepTimerId = setTimeout(() => {
      this.idleSleepTimerId = -1;
      if (this.mochiStatus === MochiStatus.IDLE) {
        this.idleSleeping = true;
        this.recomputeMochiState();
      }
    }, SessionStore.IDLE_SLEEP_MS);
  }

  public setVoiceState(recording: boolean, transcribing: boolean, level: number, elapsedMs: number, cancelArmed: boolean): void {
    this.voiceRecording = recording;
    this.voiceTranscribing = transcribing;
    this.voiceLevel = level;
    this.voiceElapsedMs = elapsedMs;
    this.voiceCancelArmed = cancelArmed;
    if (recording || transcribing) {
      this.idleSleeping = false;
    }
    this.recomputeMochiState();
  }

  public setTtsPlayingMessageId(messageId: string): void {
    this.ttsPlayingMessageId = messageId;
    if (messageId.length > 0) {
      this.idleSleeping = false;
    }
    this.recomputeMochiState();
  }

  public recomputeMochiState(): void {
    if (this.ttsPlayingMessageId.length > 0) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.SPEAKING;
      this.miniBarMode = MiniBarMode.TTS;
      return;
    }
    if (this.pendingApprovalsCount > 0) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.ERROR;
      this.miniBarMode = MiniBarMode.APPROVAL;
      return;
    }
    if (this.voiceRecording) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.LISTENING;
      this.miniBarMode = MiniBarMode.IDLE;
      return;
    }
    if (this.assistantStreaming) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.SPEAKING;
      this.miniBarMode = this.activeWorkersCount > 0 ? MiniBarMode.WORKING : MiniBarMode.IDLE;
      return;
    }
    if (this.activeWorkersCount > 0) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.WORKING;
      this.miniBarMode = MiniBarMode.WORKING;
      return;
    }
    this.miniBarMode = MiniBarMode.IDLE;
    if (this.voiceTranscribing || this.assistantTyping) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.THINKING;
      return;
    }
    if (this.transientMochiStatus.length > 0) {
      this.clearIdleSleepTimer();
      this.mochiStatus = this.transientMochiStatus;
      return;
    }
    if (!this.online && this.authenticated) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.SLEEPING;
      return;
    }
    if ((this.isDarkQuietMode && this.quietGuardEnabled) || this.idleSleeping) {
      this.clearIdleSleepTimer();
      this.mochiStatus = MochiStatus.SLEEPING;
      return;
    }
    this.mochiStatus = MochiStatus.IDLE;
    this.armIdleSleepTimer();
  }

  public setCompanionBackHandler(handler: (() => boolean) | null, innerOnly?: (() => boolean) | null): void {
    this.companionBackHandler = handler;
    this.companionInnerBackHandler = innerOnly !== undefined ? innerOnly : null;
  }

  public handleCompanionBackPress(): boolean {
    if (this.companionSheetOpen && this.companionBackHandler !== null) {
      return this.companionBackHandler();
    }
    return false;
  }

  public handleCompanionInnerBackOnly(): boolean {
    if (this.companionSheetOpen && this.companionInnerBackHandler !== null) {
      return this.companionInnerBackHandler();
    }
    return false;
  }

  public openCompanion(tab: CompanionSheetTab = CompanionSheetTab.ACTIVITY): void {
    this.companionSheetTab = tab;
    this.companionSheetOpen = true;
  }

  public closeCompanion(): void {
    this.companionSheetOpen = false;
  }

  public showSnack(message: string, tone: string = 'neutral'): void {
    if (message.trim().length === 0) {
      return;
    }
    this.snackMessage = message.trim();
    this.snackTone = tone;
    this.snackSeq += 1;
  }

  public consumePendingPairUri(): string {
    const uri: string = this.pendingPairUri;
    this.pendingPairUri = '';
    return uri;
  }

  private markPrefDirty(key: string): void {
    if (this.dirtyClientPrefs.indexOf(key) < 0) {
      this.dirtyClientPrefs.push(key);
    }
  }

  private async pushClientPrefs(patch: ClientPrefsPatchPayload, key: string): Promise<void> {
    try {
      await this.client.updateClientPrefs(patch);
      const idx: number = this.dirtyClientPrefs.indexOf(key);
      if (idx >= 0) {
        this.dirtyClientPrefs.splice(idx, 1);
        await this.persistUiPrefs();
      }
    } catch (err) {
      // Keep dirty flag for next reconnect sync
    }
  }

  private async persistUiPrefs(): Promise<void> {
    const prefs: LocalUiPrefs = {
      themeModeOverride: this.themeModeOverride,
      quietGuardEnabled: this.quietGuardEnabled,
      quietGuardFrom: this.quietGuardFrom,
      quietGuardTo: this.quietGuardTo,
      handMode: this.handMode,
      userSplitWidthVp: this.userSplitWidthVp,
      fontScaleStep: this.fontScaleStep,
      fontScaleV2: true,
      clientAccent: this.activeAccent,
      reduceMotion: this.reduceMotion,
      briefEnabled: this.briefEnabled,
      briefWeekdaysOnly: this.briefWeekdaysOnly,
      localPreviewMode: this.localPreviewMode,
      hdsMaterialTier: this.hdsMaterialTier,
      dirtyClientPrefs: this.dirtyClientPrefs.slice()
    };
    await this.registry.saveUiPrefs(prefs);
  }

  private isInsideQuietGuardWindow(): boolean {
    if (!this.quietGuardEnabled) {
      return false;
    }
    const now: Date = new Date();
    const curMin: number = now.getHours() * 60 + now.getMinutes();
    const fromMin: number = SessionStore.parseMinutes(this.quietGuardFrom, 23 * 60);
    const toMin: number = SessionStore.parseMinutes(this.quietGuardTo, 8 * 60);
    if (fromMin === toMin) {
      return false;
    }
    if (fromMin < toMin) {
      return curMin >= fromMin && curMin < toMin;
    }
    return curMin >= fromMin || curMin < toMin;
  }

  private static parseMinutes(hhmm: string, fallback: number): number {
    const parts: Array<string> = hhmm.split(':');
    if (parts.length !== 2) {
      return fallback;
    }
    const h: number = parseInt(parts[0], 10);
    const m: number = parseInt(parts[1], 10);
    if (Number.isNaN(h) || Number.isNaN(m) || h < 0 || h > 23 || m < 0 || m > 59) {
      return fallback;
    }
    return h * 60 + m;
  }
}
