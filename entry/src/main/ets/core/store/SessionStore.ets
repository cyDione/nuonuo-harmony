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
  private dirtyClientPrefs: Array<string> = [];
  private handMode: string = 'auto';
  private userSplitWidthVp: number = 320;
  private pendingApprovalsCount: number = 0;
  private activeWorkersCount: number = 0;
  private assistantTyping: boolean = false;
  private companionBackHandler: (() => boolean) | null = null;
  private companionInnerBackHandler: (() => boolean) | null = null;

  constructor(registry: ServerRegistry, client: NuonuoClient) {
    this.registry = registry;
    this.client = client;
  }

  public async loadPersistedState(context: common.Context): Promise<void> {
    try {
      this.appContext = context.getApplicationContext();
    } catch (err) {
      this.appContext = null;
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
    this.dirtyClientPrefs = prefs.dirtyClientPrefs ? prefs.dirtyClientPrefs.slice() : [];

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

  public getAssistantName(): string {
    if (this.hello !== null && this.hello.assistant.name.trim().length > 0) {
      return this.hello.assistant.name.trim();
    }
    const active: ServerProfile | null = this.getActiveServer();
    if (active !== null && active.assistantName.trim().length > 0) {
      return active.assistantName.trim();
    }
    return '糯糯';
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
    await this.registry.saveServers(this.servers, this.activeServerId);
  }

  public async selectActiveServerId(serverId: string): Promise<void> {
    this.activeServerId = serverId;
    await this.registry.saveServers(this.servers, this.activeServerId);
  }

  public applyHello(hello: HelloResponse): void {
    this.hello = hello;
    this.authenticated = true;
    this.online = true;
    this.authError = '';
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
    this.recomputeMochiState();
  }

  public recomputeTheme(): void {
    let dark: boolean = false;
    if (this.themeModeOverride === 'dark') {
      dark = true;
    } else if (this.themeModeOverride === 'light') {
      dark = false;
    } else {
      dark = WindowUtil.get().isSystemDark || this.isInsideQuietGuardWindow();
    }
    this.isDarkQuietMode = dark;
    this.palette = NuonuoTheme.resolve(dark, this.activeAccent, this.fontScaleStep);
    WindowUtil.get().syncSystemBarStyle(dark);
    if (this.appContext !== null) {
      let targetMode: ConfigurationConstant.ColorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      if (this.themeModeOverride === 'dark' || (this.themeModeOverride === 'auto' && this.isInsideQuietGuardWindow())) {
        targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      } else if (this.themeModeOverride === 'light') {
        targetMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      }
      if (this.lastAppliedColorMode !== (targetMode as number)) {
        this.lastAppliedColorMode = targetMode as number;
        try {
          this.appContext.setColorMode(targetMode);
        } catch (err) {
          // ignore if colorMode unavailable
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

  public updateSignalCounts(pendingApprovals: number, activeWorkers: number, typing: boolean): void {
    this.pendingApprovalsCount = pendingApprovals;
    this.activeWorkersCount = activeWorkers;
    this.assistantTyping = typing;
    this.recomputeMochiState();
  }

  public setVoiceState(recording: boolean, transcribing: boolean, level: number, elapsedMs: number, cancelArmed: boolean): void {
    this.voiceRecording = recording;
    this.voiceTranscribing = transcribing;
    this.voiceLevel = level;
    this.voiceElapsedMs = elapsedMs;
    this.voiceCancelArmed = cancelArmed;
    this.recomputeMochiState();
  }

  public setTtsPlayingMessageId(messageId: string): void {
    this.ttsPlayingMessageId = messageId;
    this.recomputeMochiState();
  }

  public recomputeMochiState(): void {
    // Voice input lives in Chat input bar; Mochi pill stays focused on tasks, approvals, and companion status.
    if (this.ttsPlayingMessageId.length > 0) {
      this.mochiStatus = MochiStatus.SPEAKING;
      this.miniBarMode = MiniBarMode.TTS;
      return;
    }
    if (this.pendingApprovalsCount > 0) {
      this.mochiStatus = MochiStatus.ALERT;
      this.miniBarMode = MiniBarMode.APPROVAL;
      return;
    }
    if (this.activeWorkersCount > 0) {
      this.mochiStatus = MochiStatus.WORKING;
      this.miniBarMode = MiniBarMode.WORKING;
      return;
    }
    this.miniBarMode = MiniBarMode.IDLE;
    if (this.voiceRecording) {
      this.mochiStatus = MochiStatus.RECORDING;
      return;
    }
    if (this.voiceTranscribing || this.assistantTyping) {
      this.mochiStatus = MochiStatus.WORKING;
      return;
    }
    if (!this.online && this.authenticated) {
      this.mochiStatus = MochiStatus.SLEEP;
      return;
    }
    if (this.isDarkQuietMode && this.quietGuardEnabled) {
      this.mochiStatus = MochiStatus.SLEEP;
      return;
    }
    this.mochiStatus = MochiStatus.IDLE;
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
