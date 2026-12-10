import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  BrowserErrorInfo,
  BrowserErrorKind,
  BrowserHelper,
  ImagePayloadCheck,
  ScreenshotFallbackTarget,
  ViewportBoxSize
} from '../../core/api/BrowserHelper';
import { NuonuoApiError } from '../../core/api/NuonuoClient';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { NuonuoMotion } from '../theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoTheme
} from '../theme/NuonuoTheme';
import { LucideIcon } from './LucideIcon';

export type BrowserFrameSourceKind = 'browser' | 'desktop' | 'ticket_live' | 'ticket_step';

const DOMAIN: number = 0x0000;
const TAG: string = 'LiveBrowserFrame';
const FRAME_CACHE_SUBDIR: string = 'nuonuo_browser_frames';

let nextFrameInstanceSeq: number = 1;

interface DecodedPixelMapOutcome {
  pixelMap: image.PixelMap | null;
  width: number;
  height: number;
  errorCode: number;
}

interface FetchedFrameOutcome {
  buffer: ArrayBuffer;
  target: ScreenshotFallbackTarget;
}

/**
 * Sequential preloaded live screenshot renderer for Nuonuo remote browser pages,
 * cloud desktops, and read-only task browser steps.
 * - Fetches binary PNG/JPEG/WebP via Bearer-authenticated NuonuoClient (zero token in URL).
 * - Validates image magic bytes and decodes in memory via ImageKit `AllocatorType.SHARE_MEMORY`
 *   (avoiding >512px DMA white-frame issues on emulators), keeping `PixelMap` unproxied outside `@Local`.
 * - Automatically falls back to alternating sandbox cache `file://` URIs if ImageKit decoding
 *   or `Image(PixelMap)` rendering fails on the host device.
 * - Supports ordered endpoint fallback (e.g. cloud page -> desktop screenshot, task page -> ticket screenshot).
 * - Preserves the last good frame on transient errors, applies capped backoff, degrades cleanly
 *   on permission/expired/unsupported errors, and provides an explicit Retry action.
 */
@ComponentV2
export struct LiveBrowserFrame {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param sourceKind: BrowserFrameSourceKind;
  @Param browserKey: string = '';
  @Param computerId: string = '';
  @Param ticketId: string = '';
  @Param stepIndex: number = 0;
  @Param intervalMs: number = 2000;
  @Param refreshSeq: number = 0;
  @Param paused: boolean = false;
  @Param objectFitMode: ImageFit = ImageFit.Cover;
  @Param emptyLabel: string = '';
  @Param showLoadingIndicator: boolean = false;
  @Param compactMode: boolean = false;
  @Event onFrameSize: (width: number, height: number) => void = () => {};
  @Event onFrameSource: (sourceKind: BrowserFrameSourceKind, target: ScreenshotFallbackTarget) => void = () => {};
  @Event onFirstFrame: () => void = () => {};
  @Event onFrameError: (info: BrowserErrorInfo) => void = () => {};
  @Event onFrameRecovered: () => void = () => {};

  // Reactive UI state — keep native image.PixelMap strictly outside @Local to avoid V2 proxy interference.
  @Local private renderMode: string = 'none'; // 'none' | 'pixelmap' | 'file_uri'
  @Local private frameSeq: number = 0;
  @Local private fileFrameUri: string = '';
  @Local private loadingInitial: boolean = true;
  @Local private errorKind: BrowserErrorKind = 'none';
  @Local private errorTitle: string = '';
  @Local private errorDetail: string = '';
  @Local private errorRetryable: boolean = true;
  @Local private consecutiveFailures: number = 0;

  private readonly companion: CompanionStore = StoreHub.get().companion;
  private readonly session: SessionStore = StoreHub.get().session;
  private readonly instanceId: number = nextFrameInstanceSeq++;
  private currentPixelMap: image.PixelMap | null = null;
  private pendingReleaseMaps: Array<image.PixelMap> = [];
  private pendingReleaseTimerId: number = -1;
  private lastRawBuffer: ArrayBuffer | null = null;
  private lastRawExt: string = 'png';
  private preferFileUriMode: boolean = false;
  private fileSlotToggle: number = 0;
  private activeFilePaths: Array<string> = [];

  private active: boolean = true;
  private busy: boolean = false;
  private wantImmediate: boolean = false;
  private loadGen: number = 0;
  private timerId: number = -1;
  private reportedFirstFrame: boolean = false;
  private lastNatW: number = 0;
  private lastNatH: number = 0;
  private lastReportedSourceKey: string = '';
  private loggedFallbackOnce: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    this.restartLoop(true);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.loadGen += 1;
    this.stopTimer();
    this.clearPendingReleaseTimer();
    this.flushPendingReleasesImmediate();
    this.releasePixelMapImmediate(this.currentPixelMap);
    this.currentPixelMap = null;
    this.lastRawBuffer = null;
    this.cleanupTempFiles();
  }

  @ComponentActive
  onFrameActive(): void {
    this.active = true;
    if (!this.paused && this.canAutoRetry()) {
      this.kickNow();
    }
  }

  @ComponentInactive
  onFrameInactive(): void {
    this.active = false;
    this.stopTimer();
  }

  @Monitor('sourceKind', 'browserKey', 'computerId', 'ticketId', 'stepIndex', 'intervalMs')
  onSourceChanged(): void {
    this.restartLoop(true);
  }

  @Monitor('paused')
  onPausedChanged(): void {
    if (this.paused) {
      this.stopTimer();
    } else if (this.active && this.canAutoRetry()) {
      this.kickNow();
    }
  }

  @Monitor('refreshSeq')
  onRefreshKick(): void {
    if (this.refreshSeq > 0 && this.active && !this.paused) {
      this.consecutiveFailures = 0;
      if (this.errorKind !== 'none' && this.errorRetryable) {
        this.clearErrorState();
      }
      this.kickNow();
    }
  }

  private resolveCurrentPixelMap(): image.PixelMap | string {
    // Touch @Local frameSeq so ArkUI V2 re-evaluates Image() on every new decoded frame
    // while passing the raw unproxied native PixelMap instance to C++ Image.
    if (this.frameSeq <= 0 || this.currentPixelMap === null) {
      return '';
    }
    return this.currentPixelMap;
  }

  private canAutoRetry(): boolean {
    if (this.errorKind === 'permission' || this.errorKind === 'auth' || this.errorKind === 'unsupported') {
      return false;
    }
    if (this.errorKind === 'expired' && this.renderMode === 'none') {
      return false;
    }
    return true;
  }

  private stopTimer(): void {
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
  }

  private clearPendingReleaseTimer(): void {
    if (this.pendingReleaseTimerId >= 0) {
      clearTimeout(this.pendingReleaseTimerId);
      this.pendingReleaseTimerId = -1;
    }
  }

  private releasePixelMapImmediate(pm: image.PixelMap | null): void {
    if (pm === null) {
      return;
    }
    try {
      pm.release().catch(() => {});
    } catch (err) {
      // ignore release errors
    }
  }

  private flushPendingReleasesImmediate(): void {
    this.clearPendingReleaseTimer();
    for (let i: number = 0; i < this.pendingReleaseMaps.length; i++) {
      this.releasePixelMapImmediate(this.pendingReleaseMaps[i]);
    }
    this.pendingReleaseMaps = [];
  }

  private queueSupersededPixelMap(pm: image.PixelMap | null): void {
    if (pm === null) {
      return;
    }
    this.pendingReleaseMaps.push(pm);
    // Keep at most 2 pending PixelMaps in queue to bound RAM usage tightly
    while (this.pendingReleaseMaps.length > 2) {
      const oldest: image.PixelMap | undefined = this.pendingReleaseMaps.shift();
      if (oldest !== undefined) {
        this.releasePixelMapImmediate(oldest);
      }
    }
    // Safety net timer in case Image.onComplete does not fire (e.g. offscreen transition)
    this.clearPendingReleaseTimer();
    this.pendingReleaseTimerId = setTimeout(() => {
      this.pendingReleaseTimerId = -1;
      this.flushPendingReleasesImmediate();
    }, 650);
  }

  private cleanupTempFiles(): void {
    for (let i: number = 0; i < this.activeFilePaths.length; i++) {
      const p: string = this.activeFilePaths[i];
      if (p.length > 0) {
        try {
          if (fileIo.accessSync(p)) {
            fileIo.unlinkSync(p);
          }
        } catch (err) {
          // ignore cleanup failure
        }
      }
    }
    this.activeFilePaths = [];
  }

  private clearErrorState(): void {
    this.errorKind = 'none';
    this.errorTitle = '';
    this.errorDetail = '';
    this.errorRetryable = true;
  }

  private getTargetChain(): Array<ScreenshotFallbackTarget> {
    return BrowserHelper.resolveScreenshotFallbackChain(
      this.sourceKind,
      this.browserKey,
      this.computerId,
      this.ticketId
    );
  }

  private hasValidTarget(): boolean {
    return this.getTargetChain().length > 0;
  }

  private restartLoop(clearExisting: boolean): void {
    this.loadGen += 1;
    this.stopTimer();
    this.busy = false;
    this.wantImmediate = false;
    this.reportedFirstFrame = false;
    this.consecutiveFailures = 0;
    this.loggedFallbackOnce = false;
    this.clearErrorState();
    if (clearExisting) {
      const oldPm: image.PixelMap | null = this.currentPixelMap;
      this.currentPixelMap = null;
      this.renderMode = 'none';
      this.fileFrameUri = '';
      this.lastRawBuffer = null;
      this.lastNatW = 0;
      this.lastNatH = 0;
      this.lastReportedSourceKey = '';
      this.queueSupersededPixelMap(oldPm);
      this.loadingInitial = true;
    }
    if (this.active && !this.paused && this.hasValidTarget()) {
      this.loadNext(this.loadGen);
    } else if (!this.hasValidTarget()) {
      this.loadingInitial = false;
    }
  }

  private kickNow(): void {
    if (!this.active || this.paused || !this.hasValidTarget()) {
      return;
    }
    this.stopTimer();
    if (this.busy) {
      this.wantImmediate = true;
    } else {
      this.loadNext(this.loadGen);
    }
  }

  private triggerManualRetry(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    this.consecutiveFailures = 0;
    this.clearErrorState();
    if (this.renderMode === 'none') {
      this.loadingInitial = true;
    }
    this.stopTimer();
    if (this.busy) {
      this.wantImmediate = true;
    } else {
      this.loadNext(this.loadGen);
    }
  }

  private async fetchTargetBytes(target: ScreenshotFallbackTarget): Promise<ArrayBuffer> {
    if (target.sourceKind === 'desktop') {
      return await this.companion.fetchCloudDesktopScreenshot(target.computerId);
    }
    if (target.sourceKind === 'ticket_live') {
      return await this.companion.fetchTicketBrowserScreenshot(target.ticketId);
    }
    if (target.sourceKind === 'ticket_step') {
      return await this.companion.fetchTicketBrowserStepShot(target.ticketId, this.stepIndex);
    }
    return await this.companion.fetchBrowserScreenshot(target.browserKey);
  }

  private async fetchWithFallback(): Promise<FetchedFrameOutcome> {
    const chain: Array<ScreenshotFallbackTarget> = this.getTargetChain();
    if (chain.length === 0) {
      throw new NuonuoApiError(400, 'invalid_target', '缺少远端画面标识');
    }
    let lastError: Object | null = null;
    for (let i: number = 0; i < chain.length; i++) {
      const target: ScreenshotFallbackTarget = chain[i];
      try {
        const buf: ArrayBuffer = await this.fetchTargetBytes(target);
        if (i > 0 && !this.loggedFallbackOnce) {
          this.loggedFallbackOnce = true;
          hilog.info(
            DOMAIN,
            TAG,
            'Screenshot fallback succeeded primary=%{public}s active=%{public}s bytes=%{public}d',
            this.sourceKind,
            target.sourceKind,
            buf.byteLength
          );
        }
        return { buffer: buf, target: target };
      } catch (err) {
        lastError = err as Object;
        // Never bypass auth/permission failures with fallback endpoints
        if (err instanceof NuonuoApiError && (err.status === 401 || err.status === 403)) {
          throw err;
        }
        hilog.warn(
          DOMAIN,
          TAG,
          'Screenshot fetch attempt %{public}d/%{public}d kind=%{public}s failed: %{public}s',
          i + 1,
          chain.length,
          target.sourceKind,
          err instanceof NuonuoApiError ? `status=${err.status} code=${err.code}` : 'error'
        );
      }
    }
    if (lastError instanceof Error) {
      throw lastError;
    }
    throw new NuonuoApiError(0, 'network', '无法获取远端画面');
  }

  private async decodeBufferToPixelMap(buf: ArrayBuffer): Promise<DecodedPixelMapOutcome> {
    let src: image.ImageSource | null = null;
    let width: number = 0;
    let height: number = 0;
    let lastErrCode: number = 0;
    try {
      const cleanBuf: ArrayBuffer = buf.slice(0);
      src = image.createImageSource(cleanBuf);
      if (src === undefined || src === null) {
        return { pixelMap: null, width: 0, height: 0, errorCode: -1 };
      }
      try {
        const meta: image.ImageInfo = await src.getImageInfo();
        if (meta.size.width > 0 && meta.size.height > 0) {
          width = meta.size.width;
          height = meta.size.height;
        }
      } catch (metaErr) {
        // Proceed to decode; dimensions can still be read from PixelMap or Image.onComplete
      }
      const decodeOpts: image.DecodingOptions = {
        editable: false,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      };
      // Prefer SHARE_MEMORY allocator to avoid DMA >512px white-frame / 7700201 issues on emulators.
      try {
        const pmShare: image.PixelMap = await src.createPixelMapUsingAllocator(
          decodeOpts,
          image.AllocatorType.SHARE_MEMORY
        );
        return { pixelMap: pmShare, width: width, height: height, errorCode: 0 };
      } catch (allocErr) {
        const beAlloc: BusinessError = allocErr as BusinessError;
        lastErrCode = beAlloc.code ?? -2;
        hilog.warn(
          DOMAIN,
          TAG,
          'createPixelMapUsingAllocator(SHARE_MEMORY) fallback code=%{public}d',
          lastErrCode
        );
      }
      const pmDefault: image.PixelMap = await src.createPixelMap(decodeOpts);
      return { pixelMap: pmDefault, width: width, height: height, errorCode: 0 };
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      lastErrCode = be.code ?? lastErrCode;
      hilog.warn(DOMAIN, TAG, 'ImageKit decode failed code=%{public}d bytes=%{public}d', lastErrCode, buf.byteLength);
      return { pixelMap: null, width: width, height: height, errorCode: lastErrCode };
    } finally {
      if (src !== null) {
        try {
          await src.release();
        } catch (e) {
          // ignore
        }
      }
    }
  }

  private writeFrameToCacheUri(buf: ArrayBuffer, ext: string): string {
    try {
      const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
      if (hostCtx === undefined || !hostCtx.cacheDir) {
        return '';
      }
      const dirPath: string = `${hostCtx.cacheDir}/${FRAME_CACHE_SUBDIR}`;
      try {
        if (!fileIo.accessSync(dirPath)) {
          fileIo.mkdirSync(dirPath);
        }
      } catch (mkdirCheckErr) {
        try {
          fileIo.mkdirSync(dirPath);
        } catch (mkdirErr) {
          // ignore if created concurrently
        }
      }
      this.fileSlotToggle = (this.fileSlotToggle + 1) % 2;
      const safeExt: string = ext.length > 0 ? ext : 'png';
      const slotName: string = this.fileSlotToggle === 0 ? 'a' : 'b';
      const filePath: string = `${dirPath}/frame_${this.instanceId}_${slotName}_${this.frameSeq + 1}.${safeExt}`;
      let outFd: number = -1;
      try {
        const file: fileIo.File = fileIo.openSync(
          filePath,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
        );
        outFd = file.fd;
        fileIo.writeSync(outFd, buf);
      } finally {
        if (outFd >= 0) {
          try {
            fileIo.closeSync(outFd);
          } catch (closeErr) {
            // ignore
          }
        }
      }
      this.activeFilePaths.push(filePath);
      while (this.activeFilePaths.length > 2) {
        const stalePath: string | undefined = this.activeFilePaths.shift();
        if (stalePath !== undefined && stalePath !== filePath) {
          try {
            if (fileIo.accessSync(stalePath)) {
              fileIo.unlinkSync(stalePath);
            }
          } catch (unlinkErr) {
            // ignore
          }
        }
      }
      return fileUri.getUriFromPath(filePath);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Sandbox cache fallback write failed');
      return '';
    }
  }

  private static normalizeSourceKind(raw: string): BrowserFrameSourceKind {
    if (raw === 'desktop') {
      return 'desktop';
    }
    if (raw === 'ticket_live') {
      return 'ticket_live';
    }
    if (raw === 'ticket_step') {
      return 'ticket_step';
    }
    return 'browser';
  }

  private reportDimensionsIfChanged(w: number, h: number): void {
    if (w > 0 && h > 0 && (w !== this.lastNatW || h !== this.lastNatH)) {
      this.lastNatW = w;
      this.lastNatH = h;
      this.onFrameSize(w, h);
    }
  }

  private reportFrameSourceIfChanged(target: ScreenshotFallbackTarget): void {
    const sig: string = `${target.sourceKind}|${target.browserKey}|${target.computerId}|${target.ticketId}`;
    if (sig !== this.lastReportedSourceKey) {
      this.lastReportedSourceKey = sig;
      this.onFrameSource(LiveBrowserFrame.normalizeSourceKind(target.sourceKind), target);
    }
  }

  private markFrameSuccess(): void {
    const hadError: boolean = this.errorKind !== 'none' || this.consecutiveFailures > 0;
    this.loadingInitial = false;
    this.consecutiveFailures = 0;
    this.clearErrorState();
    if (!this.reportedFirstFrame) {
      this.reportedFirstFrame = true;
      this.onFirstFrame();
    }
    if (hadError) {
      this.onFrameRecovered();
    }
  }

  private handleImageComplete(width: number, height: number, loadingStatus: number): void {
    this.reportDimensionsIfChanged(width, height);
    // In HarmonyOS Image.onComplete, loadingStatus === 0 means header/data loaded and 1 means decode complete.
    // Only schedule superseded PixelMap release after decode complete (650ms safety net covers any missed callback).
    if (loadingStatus === 1 && this.pendingReleaseMaps.length > 0) {
      this.clearPendingReleaseTimer();
      this.pendingReleaseTimerId = setTimeout(() => {
        this.pendingReleaseTimerId = -1;
        this.flushPendingReleasesImmediate();
      }, 140);
    }
  }

  private handleImageRenderError(mode: string, msg: string): void {
    hilog.warn(DOMAIN, TAG, 'Image component render error mode=%{public}s msg=%{public}s', mode, msg);
    if (mode === 'pixelmap' && !this.preferFileUriMode) {
      this.preferFileUriMode = true;
      if (this.lastRawBuffer !== null && this.lastRawBuffer.byteLength >= 8) {
        const uri: string = this.writeFrameToCacheUri(this.lastRawBuffer, this.lastRawExt);
        if (uri.length > 0) {
          const oldPm: image.PixelMap | null = this.currentPixelMap;
          this.currentPixelMap = null;
          this.queueSupersededPixelMap(oldPm);
          this.fileFrameUri = uri;
          this.renderMode = 'file_uri';
          this.frameSeq += 1;
          return;
        }
      }
      this.kickNow();
      return;
    }
    const errInfo: BrowserErrorInfo = BrowserHelper.classifyBrowserError(0, 'render_error', '画面渲染失败，请点击重试');
    this.applyErrorState(errInfo);
  }

  private applyErrorState(info: BrowserErrorInfo): void {
    this.consecutiveFailures += 1;
    this.errorKind = info.kind;
    this.errorTitle = info.title;
    this.errorDetail = info.detail;
    this.errorRetryable = info.retryable;
    if (!info.retryable || info.kind === 'expired' || this.intervalMs <= 0 || this.consecutiveFailures >= 2) {
      this.loadingInitial = false;
    }
    this.onFrameError(info);
  }

  private classifyUnknownError(err: Object): BrowserErrorInfo {
    if (err instanceof NuonuoApiError) {
      return BrowserHelper.classifyBrowserError(err.status, err.code, err.message);
    }
    if (err instanceof Error) {
      return BrowserHelper.classifyBrowserError(0, 'transient', err.message);
    }
    return BrowserHelper.classifyBrowserError(0, 'transient', '');
  }

  private async commitFrameBuffer(outcome: FetchedFrameOutcome, expectedGen: number): Promise<void> {
    const buf: ArrayBuffer = outcome.buffer;
    const target: ScreenshotFallbackTarget = outcome.target;
    const check: ImagePayloadCheck = BrowserHelper.validateImagePayload(buf);
    if (!check.valid) {
      throw new NuonuoApiError(200, check.reason, '远端画面数据不完整或格式不受支持');
    }
    this.lastRawBuffer = buf;
    this.lastRawExt = check.ext.length > 0 ? check.ext : 'png';
    const headerDims: ViewportBoxSize | null = BrowserHelper.readImageDimensions(buf);
    let fallbackW: number = headerDims !== null ? headerDims.width : 0;
    let fallbackH: number = headerDims !== null ? headerDims.height : 0;

    if (!this.preferFileUriMode) {
      const decoded: DecodedPixelMapOutcome = await this.decodeBufferToPixelMap(buf);
      if (!this.active || expectedGen !== this.loadGen) {
        this.releasePixelMapImmediate(decoded.pixelMap);
        return;
      }
      if (decoded.width > 0 && decoded.height > 0) {
        fallbackW = decoded.width;
        fallbackH = decoded.height;
      }
      if (decoded.pixelMap !== null) {
        let w: number = decoded.width;
        let h: number = decoded.height;
        if (w <= 0 || h <= 0) {
          try {
            const info: image.ImageInfo = await decoded.pixelMap.getImageInfo();
            w = info.size.width;
            h = info.size.height;
          } catch (infoErr) {
            // keep fallback dimensions
          }
        }
        if (w <= 0 || h <= 0) {
          w = fallbackW;
          h = fallbackH;
        }
        if (!this.active || expectedGen !== this.loadGen) {
          this.releasePixelMapImmediate(decoded.pixelMap);
          return;
        }
        this.reportDimensionsIfChanged(w, h);
        this.reportFrameSourceIfChanged(target);
        const prevPm: image.PixelMap | null = this.currentPixelMap;
        this.currentPixelMap = decoded.pixelMap;
        this.renderMode = 'pixelmap';
        this.frameSeq += 1;
        this.queueSupersededPixelMap(prevPm);
        this.markFrameSuccess();
        return;
      }
      // PixelMap decode failed — switch to sandbox file:// URI rendering path
      this.preferFileUriMode = true;
      hilog.warn(
        DOMAIN,
        TAG,
        'Switching LiveBrowserFrame to sandbox file URI fallback code=%{public}d',
        decoded.errorCode
      );
    }

    const uri: string = this.writeFrameToCacheUri(buf, this.lastRawExt);
    if (!this.active || expectedGen !== this.loadGen) {
      return;
    }
    if (uri.length === 0) {
      throw new NuonuoApiError(0, 'decode_failed', '画面解码失败，请点击重试');
    }
    this.reportDimensionsIfChanged(fallbackW, fallbackH);
    this.reportFrameSourceIfChanged(target);
    const oldPm: image.PixelMap | null = this.currentPixelMap;
    this.currentPixelMap = null;
    this.queueSupersededPixelMap(oldPm);
    this.fileFrameUri = uri;
    this.renderMode = 'file_uri';
    this.frameSeq += 1;
    this.markFrameSuccess();
  }

  private loadNext(expectedGen: number): void {
    if (!this.active || this.paused || expectedGen !== this.loadGen || !this.hasValidTarget()) {
      return;
    }
    if (this.busy) {
      this.wantImmediate = true;
      return;
    }
    this.busy = true;
    this.wantImmediate = false;

    this.fetchWithFallback()
      .then((outcome: FetchedFrameOutcome) => {
        if (!this.active || expectedGen !== this.loadGen) {
          return Promise.resolve();
        }
        return this.commitFrameBuffer(outcome, expectedGen);
      })
      .catch((err: Object) => {
        if (!this.active || expectedGen !== this.loadGen) {
          return;
        }
        const info: BrowserErrorInfo = this.classifyUnknownError(err);
        this.applyErrorState(info);
      })
      .finally(() => {
        if (expectedGen !== this.loadGen) {
          return;
        }
        this.busy = false;
        if (!this.active || this.paused) {
          return;
        }
        if (!this.canAutoRetry()) {
          this.stopTimer();
          return;
        }
        if (this.intervalMs > 0) {
          this.stopTimer();
          const delay: number = this.wantImmediate
            ? 0
            : BrowserHelper.computeRetryDelayMs(this.intervalMs, this.consecutiveFailures);
          this.wantImmediate = false;
          this.timerId = setTimeout(() => {
            this.timerId = -1;
            this.loadNext(expectedGen);
          }, delay);
        } else if (this.wantImmediate) {
          this.wantImmediate = false;
          this.loadNext(expectedGen);
        }
      });
  }

  private hasRenderedFrame(): boolean {
    return (this.renderMode === 'pixelmap' && this.frameSeq > 0 && this.currentPixelMap !== null) ||
      (this.renderMode === 'file_uri' && this.fileFrameUri.length > 0);
  }

  private resolveErrorIconName(): string {
    if (this.errorKind === 'permission' || this.errorKind === 'auth') {
      return 'shield_alert';
    }
    return 'globe';
  }

  @Builder
  private renderEmptyOrErrorBody() {
    Column({ space: this.compactMode ? 4 : 8 }) {
      if (this.loadingInitial && (this.showLoadingIndicator || this.errorKind === 'none')) {
        if (this.showLoadingIndicator) {
          LoadingProgress()
            .width(this.compactMode ? 16 : 22)
            .height(this.compactMode ? 16 : 22)
            .color(this.theme.brand)
        } else {
          LucideIcon({ name: 'globe', iconSize: this.compactMode ? 14 : 20, tintColor: this.theme.textTertiary })
            .opacity(0.55)
        }
        if (!this.compactMode && this.emptyLabel.length > 0) {
          Text(this.emptyLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .textAlign(TextAlign.Center)
        }
      } else if (this.errorKind !== 'none') {
        LucideIcon({
          name: this.resolveErrorIconName(),
          iconSize: this.compactMode ? 14 : 20,
          tintColor: (this.errorKind === 'permission' || this.errorKind === 'auth')
            ? this.theme.warning
            : this.theme.textTertiary
        })
          .opacity(0.85)
        if (!this.compactMode) {
          Text(this.errorTitle.length > 0 ? this.errorTitle : '无法加载远端画面')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .textAlign(TextAlign.Center)
            .maxLines(2)
          if (this.errorDetail.length > 0) {
            Text(this.errorDetail)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textTertiary)
              .textAlign(TextAlign.Center)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.errorRetryable) {
            Button('重试')
              .type(ButtonType.Capsule)
              .height(30)
              .padding({ left: 16, right: 16 })
              .margin({ top: 2 })
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
              .backgroundColor(this.theme.brandSoft)
              .border({ width: 0.75, color: this.theme.brandBorder })
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onTouch((evt: TouchEvent) => {
                evt.stopPropagation();
              })
              .onClick(() => {
                this.triggerManualRetry();
              })
          }
        }
      } else {
        LucideIcon({ name: 'globe', iconSize: this.compactMode ? 14 : 20, tintColor: this.theme.textTertiary })
          .opacity(0.55)
        if (!this.compactMode && this.emptyLabel.length > 0) {
          Text(this.emptyLabel)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .textAlign(TextAlign.Center)
        }
      }
    }
    .padding(this.compactMode ? 4 : 16)
    .alignItems(HorizontalAlign.Center)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.renderMode === 'pixelmap' && this.frameSeq > 0 && this.currentPixelMap !== null) {
        Image(this.resolveCurrentPixelMap())
          .width('100%')
          .height('100%')
          .objectFit(this.objectFitMode)
          .syncLoad(true)
          .draggable(false)
          .onComplete((evt) => {
            this.handleImageComplete(
              evt !== undefined ? evt.width : 0,
              evt !== undefined ? evt.height : 0,
              evt !== undefined ? evt.loadingStatus : 1
            );
          })
          .onError((err: ImageError) => {
            this.handleImageRenderError('pixelmap', err.message ?? '');
          })
      } else if (this.renderMode === 'file_uri' && this.fileFrameUri.length > 0) {
        Image(this.fileFrameUri)
          .width('100%')
          .height('100%')
          .objectFit(this.objectFitMode)
          .syncLoad(false)
          .draggable(false)
          .onComplete((evt) => {
            this.handleImageComplete(
              evt !== undefined ? evt.width : 0,
              evt !== undefined ? evt.height : 0,
              evt !== undefined ? evt.loadingStatus : 1
            );
          })
          .onError((err: ImageError) => {
            this.handleImageRenderError('file_uri', err.message ?? '');
          })
      } else {
        this.renderEmptyOrErrorBody();
      }

      // Non-blocking reconnect pill when last good frame is visible but polling hit consecutive failures
      if (this.hasRenderedFrame() && !this.compactMode && this.errorKind !== 'none' && this.consecutiveFailures >= 2) {
        Stack({ alignContent: Alignment.Bottom }) {
          Row({ space: 8 }) {
            LucideIcon({
              name: this.resolveErrorIconName(),
              iconSize: 13,
              tintColor: this.theme.warning
            })
            Text(this.errorTitle.length > 0 ? this.errorTitle : '画面更新中断')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 160 })
            if (this.errorRetryable) {
              Text('重试')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.brand)
                .padding({ left: 6, right: 2, top: 2, bottom: 2 })
                .onClick(() => {
                  this.triggerManualRetry();
                })
            }
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .margin({ bottom: 10 })
          .backgroundColor(this.theme.topBarButtonBg)
          .borderRadius(NuonuoRadius.PILL)
          .border({ width: 0.75, color: this.theme.hairline })
          .alignItems(VerticalAlign.Center)
          .onTouch((evt: TouchEvent) => {
            evt.stopPropagation();
          })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.subtle)
  }
}
