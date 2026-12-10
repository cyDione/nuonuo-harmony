import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LocalUiPrefs, ServerProfile } from '../api/Models';

const DOMAIN: number = 0x0000;
const TAG: string = 'ServerRegistry';
const PREFS_NAME: string = 'nuonuo_server_registry';
const KEY_SERVERS: string = 'servers_json';
const KEY_ACTIVE_ID: string = 'active_server_id';
const KEY_UI_PREFS: string = 'local_ui_prefs_json';

export class ServerRegistry {
  private pref: preferences.Preferences | null = null;
  private hostContext: common.Context | null = null;
  private initPromise: Promise<void> | null = null;
  private uiSaveChain: Promise<void> = Promise.resolve();
  private pendingUiPrefsJson: string = '';

  public async init(context: common.Context): Promise<void> {
    try {
      this.hostContext = context.getApplicationContext ? context.getApplicationContext() : context;
    } catch {
      this.hostContext = context;
    }
    this.initPromise = this.ensurePref().then(() => {});
    await this.initPromise;
    if (this.pendingUiPrefsJson.length > 0 && this.pref !== null) {
      const queued: string = this.pendingUiPrefsJson;
      this.pendingUiPrefsJson = '';
      try {
        await this.pref.put(KEY_UI_PREFS, queued);
        await this.pref.flush();
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.error(DOMAIN, TAG, 'flush pendingUiPrefs failed: %{public}d', err.code);
      }
    }
  }

  private async ensurePref(): Promise<preferences.Preferences | null> {
    if (this.pref !== null) {
      return this.pref;
    }
    if (this.hostContext === null) {
      return null;
    }
    try {
      const options: preferences.Options = { name: PREFS_NAME };
      this.pref = await preferences.getPreferences(this.hostContext, options);
      return this.pref;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'ensurePref failed: %{public}d', err.code);
      return null;
    }
  }

  public async loadServers(): Promise<Array<ServerProfile>> {
    const store: preferences.Preferences | null = await this.ensurePref();
    if (store === null) {
      return [];
    }
    try {
      const raw: preferences.ValueType = await store.get(KEY_SERVERS, '[]');
      const text: string = typeof raw === 'string' ? raw : '[]';
      const parsed: Array<ServerProfile> = JSON.parse(text) as Array<ServerProfile>;
      if (Array.isArray(parsed)) {
        return parsed;
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'Failed to parse persisted servers');
    }
    return [];
  }

  public async saveServers(servers: Array<ServerProfile>, activeId: string): Promise<void> {
    const store: preferences.Preferences | null = await this.ensurePref();
    if (store === null) {
      hilog.error(DOMAIN, TAG, 'saveServers skipped: preferences store unavailable');
      return;
    }
    try {
      await store.put(KEY_SERVERS, JSON.stringify(servers));
      await store.put(KEY_ACTIVE_ID, activeId);
      await store.flush();
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'saveServers failed: %{public}d', err.code);
    }
  }

  public async loadActiveServerId(): Promise<string> {
    const store: preferences.Preferences | null = await this.ensurePref();
    if (store === null) {
      return '';
    }
    try {
      const raw: preferences.ValueType = await store.get(KEY_ACTIVE_ID, '');
      return typeof raw === 'string' ? raw : '';
    } catch (error) {
      return '';
    }
  }

  private isValidAccent(acc: string): boolean {
    return acc === 'berry' || acc === 'ink' || acc === 'mint' ||
      acc === 'sea' || acc === 'grape' || acc === 'slate';
  }

  public async loadUiPrefs(): Promise<LocalUiPrefs> {
    const fallback: LocalUiPrefs = {
      themeModeOverride: 'auto',
      quietGuardEnabled: false,
      quietGuardFrom: '23:00',
      quietGuardTo: '08:00',
      handMode: 'auto',
      userSplitWidthVp: 320,
      fontScaleStep: 1,
      fontScaleV2: true,
      clientAccent: 'berry',
      reduceMotion: false,
      briefEnabled: true,
      briefWeekdaysOnly: true,
      localPreviewMode: false,
      hdsMaterialTier: 'high',
      dirtyClientPrefs: []
    };
    const store: preferences.Preferences | null = await this.ensurePref();
    if (store === null) {
      return fallback;
    }
    try {
      const raw: preferences.ValueType = await store.get(KEY_UI_PREFS, '');
      const text: string = typeof raw === 'string' ? raw : '';
      if (text.trim().length === 0) {
        return fallback;
      }
      const parsed: LocalUiPrefs = JSON.parse(text) as LocalUiPrefs;
      const mode: string = parsed.themeModeOverride === 'dark' || parsed.themeModeOverride === 'light'
        ? parsed.themeModeOverride
        : 'auto';
      const fromStr: string = typeof parsed.quietGuardFrom === 'string' && parsed.quietGuardFrom.length > 0
        ? parsed.quietGuardFrom
        : '23:00';
      const toStr: string = typeof parsed.quietGuardTo === 'string' && parsed.quietGuardTo.length > 0
        ? parsed.quietGuardTo
        : '08:00';
      const handStr: string = typeof parsed.handMode === 'string' && parsed.handMode.length > 0
        ? parsed.handMode
        : 'auto';
      const splitW: number = typeof parsed.userSplitWidthVp === 'number' && !Number.isNaN(parsed.userSplitWidthVp)
        ? Math.min(460, Math.max(240, Math.round(parsed.userSplitWidthVp)))
        : 320;
      let fontStep: number = 1;
      const rawStep: number = typeof parsed.fontScaleStep === 'number' && !Number.isNaN(parsed.fontScaleStep)
        ? Math.round(parsed.fontScaleStep)
        : -1;
      if (parsed.fontScaleV2 === true) {
        fontStep = rawStep >= 0 && rawStep <= 4 ? rawStep : 1;
      } else {
        // Normalize legacy 3-step scale (0=标准, 1=偏大, 2=特大) to 5-detent scale
        if (rawStep === 1) {
          fontStep = 3;
        } else if (rawStep === 2) {
          fontStep = 4;
        } else {
          fontStep = 1;
        }
      }
      const rawAccent: string = typeof parsed.clientAccent === 'string' ? parsed.clientAccent.trim() : '';
      const clientAccent: string = this.isValidAccent(rawAccent) ? rawAccent : 'berry';
      const reduceMotion: boolean = parsed.reduceMotion === true;
      const briefEnabled: boolean = parsed.briefEnabled !== false;
      const briefWeekdaysOnly: boolean = parsed.briefWeekdaysOnly !== false;
      const localPreviewMode: boolean = parsed.localPreviewMode === true;
      const rawHdsTier: string = typeof parsed.hdsMaterialTier === 'string' ? parsed.hdsMaterialTier.trim() : '';
      const hdsMaterialTier: string = (rawHdsTier === 'low' || rawHdsTier === 'medium' || rawHdsTier === 'high')
        ? rawHdsTier
        : 'high';
      const dirtyList: Array<string> = [];
      if (Array.isArray(parsed.dirtyClientPrefs)) {
        for (let i: number = 0; i < parsed.dirtyClientPrefs.length; i++) {
          const item: string = parsed.dirtyClientPrefs[i];
          if ((item === 'accent' || item === 'theme' || item === 'text' || item === 'reduceMotion') &&
            dirtyList.indexOf(item) < 0) {
            dirtyList.push(item);
          }
        }
      }
      const resolved: LocalUiPrefs = {
        themeModeOverride: mode,
        quietGuardEnabled: Boolean(parsed.quietGuardEnabled),
        quietGuardFrom: fromStr,
        quietGuardTo: toStr,
        handMode: handStr,
        userSplitWidthVp: splitW,
        fontScaleStep: fontStep,
        fontScaleV2: true,
        clientAccent: clientAccent,
        reduceMotion: reduceMotion,
        briefEnabled: briefEnabled,
        briefWeekdaysOnly: briefWeekdaysOnly,
        localPreviewMode: localPreviewMode,
        hdsMaterialTier: hdsMaterialTier,
        dirtyClientPrefs: dirtyList
      };
      if (parsed.fontScaleV2 !== true) {
        this.saveUiPrefs(resolved).catch(() => {});
      }
      return resolved;
    } catch {
      hilog.warn(DOMAIN, TAG, 'Failed to parse persisted UI prefs');
      return fallback;
    }
  }

  public saveUiPrefs(prefs: LocalUiPrefs): Promise<void> {
    const serialized: string = JSON.stringify(prefs);
    const task: Promise<void> = this.uiSaveChain.then(async () => {
      if (this.initPromise !== null) {
        await this.initPromise;
      }
      const store: preferences.Preferences | null = await this.ensurePref();
      if (store === null) {
        this.pendingUiPrefsJson = serialized;
        hilog.warn(DOMAIN, TAG, 'saveUiPrefs queued until preferences store is ready');
        return;
      }
      try {
        await store.put(KEY_UI_PREFS, serialized);
        await store.flush();
      } catch (error) {
        const err: BusinessError = error as BusinessError;
        hilog.error(DOMAIN, TAG, 'saveUiPrefs failed: %{public}d', err.code);
      }
    });
    this.uiSaveChain = task.catch(() => {});
    return task;
  }
}
