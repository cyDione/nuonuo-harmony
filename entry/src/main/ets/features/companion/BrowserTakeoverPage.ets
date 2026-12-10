import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import {
  BrowserErrorInfo,
  BrowserErrorKind,
  BrowserHelper,
  PanOffset,
  ScreenshotFallbackTarget,
  ViewportBoxSize,
  ViewportCoord
} from '../../core/api/BrowserHelper';
import {
  BrowserHandoffResult,
  BrowserInputAction,
  BrowserInputResult,
  BrowsersOverview,
  CloudDesktopStreamResult,
  OpenPageItem
} from '../../core/api/Models';
import { NuonuoApiError } from '../../core/api/NuonuoClient';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { BrowserFrameSourceKind, LiveBrowserFrame } from '../../shared/components/LiveBrowserFrame';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';

const DOMAIN: number = 0x0000;
const TAG: string = 'BrowserTakeoverPage';
const STREAM_LOAD_TIMEOUT_MS: number = 8000;
const POST_ACTION_FOLLOWUP_KICK_MS: number = 260;

interface QuickRemoteKey {
  id: string;
  label: string;
  keyValue: string;
}

const QUICK_REMOTE_KEYS: Array<QuickRemoteKey> = [
  { id: 'enter', label: '回车', keyValue: 'Enter' },
  { id: 'backspace', label: '退格', keyValue: 'Backspace' },
  { id: 'tab', label: 'Tab', keyValue: 'Tab' },
  { id: 'esc', label: 'Esc', keyValue: 'Escape' },
  { id: 'up', label: '↑', keyValue: 'ArrowUp' },
  { id: 'down', label: '↓', keyValue: 'ArrowDown' },
  { id: 'left', label: '←', keyValue: 'ArrowLeft' },
  { id: 'right', label: '→', keyValue: 'ArrowRight' }
];

/**
 * Full-screen interactive remote browser takeover page (Figma Section 34 Board B, HarmonyOS API 26).
 * - First-frame priority dual rendering engine:
 *   1. Direct-manipulation live screenshot canvas (`LiveBrowserFrame` @ 800ms + instant action kick)
 *      renders immediately as the base layer so the first real remote frame appears without waiting
 *      for cloud desktop stream negotiation or handoff latency.
 *   2. The interactive cloud desktop stream (ArkWeb) replaces the screenshot on its first
 *      contentful paint. An empty HTTP 200 document leaves the screenshot visible. The stream falls back on
 *      HTTP >=400, SSL error (canceled, never bypassed), network error, render exit, expiry, or 8s timeout.
 * - Direct-manipulation canvas controls:
 *   - Single tap -> click, double tap -> double-click, long press (480ms) -> right-click
 *   - Single-finger swipe -> page scroll (default), drag mode (sliders/captchas), or zoomed canvas pan
 *   - Two-finger pinch-to-zoom (1x..3.5x) with exact inverse coordinate mapping back to remote pixels
 *   - Native HarmonyOS IME text input (`type`/`paste`), zero-permission `PasteButton`, and remote keys
 * - Lifecycle contract:
 *   - Ad-hoc takeover (empty `reason`) automatically releases handoff on dismiss/unmount.
 *   - Task-initiated NeedsYou takeover (non-empty `reason`) keeps handoff paused until explicit 「交还」.
 */
@ComponentV2
export struct BrowserTakeoverPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param targetKey: string = '';
  @Param reason: string = '';
  @Param initialUrl: string = '';
  @Param initialHasDesktop: boolean = false;
  @Param initialComputerId: string = '';
  @Param ticketId: string = '';
  @Param useCustomClose: boolean = false;
  @Event onRequestClose: () => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();

  // Reactive lifecycle flag so LiveBrowserFrame({ paused: !this.pageActive || this.streamPainted || ... }) always resumes
  @Local private pageActive: boolean = true;

  @Local private activeKey: string = '';
  @Local private currentUrl: string = '';
  @Local private urlDraft: string = '';
  @Local private urlFocused: boolean = false;
  @Local private draftDirty: boolean = false;

  @Local private hasDesktop: boolean = false;
  @Local private computerId: string = '';
  @Local private desktopStreamUrl: string = '';
  @Local private desktopStreamExpiresAt: string = '';
  @Local private desktopStreamResolved: boolean = true;
  @Local private forceCanvasMode: boolean = false;
  @Local private webLoading: boolean = false;
  @Local private webReady: boolean = false;
  @Local private streamAttemptSeq: number = 0;

  @Local private handoffState: string = 'idle'; // 'idle' | 'acquiring' | 'acquired' | 'failed'
  @Local private desktopViewerWithoutTabLock: boolean = false;
  @Local private hasCanvasFrame: boolean = false;
  @Local private hasFrameDimensions: boolean = false;
  @Local private activeFrameSourceKind: string = '';
  @Local private activeFrameBrowserKey: string = '';
  @Local private activeFrameComputerId: string = '';
  @Local private activeFrameTicketId: string = '';
  @Local private stageMeasured: boolean = false;
  @Local private hasFailedAction: boolean = false;
  @Local private reloading: boolean = false;
  @Local private returning: boolean = false;
  @Local private returned: boolean = false;
  @Local private sendingText: boolean = false;
  @Local private errorText: string = '';
  @Local private refreshSeq: number = 0;

  // Non-recoverable or access-gated degradation state (auth / permission / unsupported)
  @Local private blockingKind: BrowserErrorKind = 'none';
  @Local private blockingTitle: string = '';
  @Local private blockingDetail: string = '';
  @Local private blockingRetryable: boolean = false;

  // Direct-manipulation canvas viewport & gesture state
  @Local private stageW: number = 360;
  @Local private stageH: number = 480;
  @Local private naturalW: number = BrowserHelper.DEFAULT_VIEWPORT_W;
  @Local private naturalH: number = BrowserHelper.DEFAULT_VIEWPORT_H;
  @Local private zoomScale: number = 1;
  @Local private panOffsetX: number = 0;
  @Local private panOffsetY: number = 0;
  @Local private touchMode: string = 'scroll'; // 'scroll' | 'drag' | 'pan'
  @Local private typeDraft: string = '';

  // Visual tap ripple feedback on screenshot canvas
  @Local private tapRippleVisible: boolean = false;
  @Local private tapRippleX: number = 0;
  @Local private tapRippleY: number = 0;
  @Local private tapRippleRightClick: boolean = false;

  private webController: webview.WebviewController = new webview.WebviewController();
  private disposed: boolean = false;
  private owningServerId: string = '';
  private handoffGen: number = 0;
  private preExistingHandoff: boolean = false;
  private acquiredKey: string = '';
  private handoffPromise: Promise<void> | null = null;
  private releaseRequested: boolean = false;
  private releaseInFlight: Promise<void> | null = null;
  private lastFailedAction: BrowserInputAction | null = null;
  private streamRequestedForComp: string = '';
  private streamLoadTimerId: number = -1;
  private streamExpiryTimerId: number = -1;
  private postActionKickTimerId: number = -1;

  // Single-finger touch tracking
  private pinchBaseScale: number = 1;
  private pinching: boolean = false;
  private touchActive: boolean = false;
  private touchStartInside: boolean = false;
  private touchPointerId: number = -1;
  private touchStartX: number = 0;
  private touchStartY: number = 0;
  private touchLastX: number = 0;
  private touchLastY: number = 0;
  private touchMoved: boolean = false;
  private touchLongPressed: boolean = false;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private lastTapTimeMs: number = 0;
  private lastTapX: number = 0;
  private lastTapY: number = 0;
  private longPressTimerId: number = -1;
  private rippleTimerId: number = -1;
  private scrollTimerId: number = -1;
  private scrollPendingDx: number = 0;
  private scrollPendingDy: number = 0;
  private lastScrollSentMs: number = 0;

  @Computed
  get isDesktopRoot(): boolean {
    return BrowserHelper.isDesktopRootKey(this.activeKey);
  }

  @Computed
  get isSessionInteractive(): boolean {
    return this.blockingKind === 'none' &&
      this.owningServerId === this.session.activeServerId &&
      !this.returning &&
      !this.returned &&
      this.session.authenticated &&
      this.session.isAdmin() &&
      this.activeKey.length > 0;
  }

  @Computed
  get controlAcquired(): boolean {
    return this.handoffState === 'acquired';
  }

  @Computed
  get useStreamWebView(): boolean {
    return this.hasDesktop && this.desktopStreamUrl.length > 0 && !this.forceCanvasMode && this.blockingKind === 'none';
  }

  @Computed
  get streamPainted(): boolean {
    return this.useStreamWebView && this.webReady && !this.webLoading;
  }

  @Computed
  get streamInteractiveActive(): boolean {
    // Older providers may grant an interactive viewer for a desktop without a tab lock.
    // That grant is scoped to the viewer and never authorizes screenshot input.
    return this.streamPainted && this.isSessionInteractive &&
      (this.controlAcquired || (this.isDesktopRoot && this.desktopViewerWithoutTabLock));
  }

  @Computed
  get isActiveFrameControllable(): boolean {
    return this.hasCanvasFrame && BrowserHelper.isCanvasFrameControllable(
      this.activeKey,
      this.activeFrameSourceKind,
      this.activeFrameBrowserKey,
      this.activeFrameComputerId,
      this.activeFrameTicketId
    );
  }

  @Computed
  get canSendCanvasPointerInput(): boolean {
    return this.isSessionInteractive &&
      this.controlAcquired &&
      !this.streamPainted &&
      this.isActiveFrameControllable &&
      this.hasFrameDimensions &&
      this.stageMeasured;
  }

  @Computed
  get canSendCanvasKeyboardInput(): boolean {
    return this.isSessionInteractive &&
      this.controlAcquired &&
      !this.streamPainted &&
      (!this.hasCanvasFrame || this.isActiveFrameControllable);
  }

  @Computed
  get canSendAddressInput(): boolean {
    return this.isSessionInteractive && this.controlAcquired;
  }

  @Computed
  get connectingStream(): boolean {
    return this.hasDesktop && !this.desktopStreamResolved && !this.forceCanvasMode && this.blockingKind === 'none';
  }

  @Computed
  get fittedViewport(): ViewportBoxSize {
    return BrowserHelper.computeContainedSize(this.stageW, this.stageH, this.naturalW, this.naturalH);
  }

  aboutToAppear(): void {
    this.owningServerId = this.session.activeServerId;
    this.pageActive = true;
    this.disposed = false;
    this.returned = false;
    if (this.winUtil.windowWidthVp > 100) {
      this.stageW = this.winUtil.windowWidthVp;
    }
    if (this.winUtil.windowHeightVp > 260) {
      this.stageH = Math.max(240, this.winUtil.windowHeightVp - 220);
    }
    this.bootstrapTakeover();
  }

  aboutToDisappear(): void {
    this.pageActive = false;
    this.disposed = true;
    this.handoffGen += 1;
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
    this.clearStreamTimers();
    this.releaseAdHocIfNeeded();
  }

  @ComponentActive
  onPageActive(): void {
    this.pageActive = true;
    if (!this.session.authenticated && this.blockingKind === 'none') {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(401, 'unauthorized', '登录会话已失效，请重新连接服务端'));
      return;
    }
    if (this.useStreamWebView && BrowserHelper.isStreamExpired(this.desktopStreamExpiresAt)) {
      this.fallbackStreamToCanvas('实时流凭证已过期，已切换至截图画布模式');
    }
  }

  @ComponentInactive
  onPageInactive(): void {
    this.pageActive = false;
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
  }

  @Monitor('session.authenticated')
  onAuthStateChanged(): void {
    if (!this.session.authenticated && this.blockingKind === 'none') {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(401, 'unauthorized', '登录会话已失效，请重新连接服务端'));
    }
  }

  private clearStreamTimers(): void {
    if (this.streamLoadTimerId >= 0) {
      clearTimeout(this.streamLoadTimerId);
      this.streamLoadTimerId = -1;
    }
    if (this.streamExpiryTimerId >= 0) {
      clearTimeout(this.streamExpiryTimerId);
      this.streamExpiryTimerId = -1;
    }
  }

  private clearPostActionKickTimer(): void {
    if (this.postActionKickTimerId >= 0) {
      clearTimeout(this.postActionKickTimerId);
      this.postActionKickTimerId = -1;
    }
  }

  private schedulePostActionFollowUpKick(): void {
    this.clearPostActionKickTimer();
    if (this.disposed || !this.pageActive || this.streamPainted || this.returning || this.returned ||
      this.blockingKind !== 'none') {
      return;
    }
    const expectedGen: number = this.handoffGen;
    this.postActionKickTimerId = setTimeout(() => {
      this.postActionKickTimerId = -1;
      if (this.disposed || !this.pageActive || expectedGen !== this.handoffGen ||
        this.streamPainted || this.returning || this.returned || this.blockingKind !== 'none') {
        return;
      }
      this.refreshSeq += 1;
    }, POST_ACTION_FOLLOWUP_KICK_MS);
  }

  private clearInteractionTimers(): void {
    if (this.longPressTimerId >= 0) {
      clearTimeout(this.longPressTimerId);
      this.longPressTimerId = -1;
    }
    if (this.rippleTimerId >= 0) {
      clearTimeout(this.rippleTimerId);
      this.rippleTimerId = -1;
    }
    if (this.scrollTimerId >= 0) {
      clearTimeout(this.scrollTimerId);
      this.scrollTimerId = -1;
    }
    this.scrollPendingDx = 0;
    this.scrollPendingDy = 0;
  }

  private cancelCanvasInteraction(): void {
    this.clearInteractionTimers();
    this.touchActive = false;
    this.touchStartInside = false;
    this.touchMoved = false;
    this.touchLongPressed = false;
    this.pinching = false;
    this.tapRippleVisible = false;
  }

  private resetCanvasFrameState(): void {
    this.hasCanvasFrame = false;
    this.hasFrameDimensions = false;
    this.activeFrameSourceKind = '';
    this.activeFrameBrowserKey = '';
    this.activeFrameComputerId = '';
    this.activeFrameTicketId = '';
  }

  private clampCurrentPanOffset(): void {
    const fitted: ViewportBoxSize = this.fittedViewport;
    const clamped: PanOffset = BrowserHelper.clampPanOffset(
      this.panOffsetX,
      this.panOffsetY,
      this.stageW,
      this.stageH,
      fitted.width,
      fitted.height,
      this.zoomScale
    );
    this.panOffsetX = clamped.x;
    this.panOffsetY = clamped.y;
  }

  private isTaskHeldLock(): boolean {
    return this.ticketId.trim().length > 0 || this.reason.trim().length > 0 || this.preExistingHandoff;
  }

  private needsServerReturnOnExplicitAction(): boolean {
    if (!this.isDesktopRoot) {
      return true;
    }
    return this.isTaskHeldLock() || this.handoffState === 'acquired' || this.handoffState === 'acquiring';
  }

  private triggerSingleFlightRelease(keyToRelease: string): Promise<void> {
    if (this.owningServerId !== this.session.activeServerId) {
      return Promise.reject(new Error('服务端已切换，请在原会话中交还控制权'));
    }
    if (this.returned) {
      return Promise.resolve();
    }
    if (this.releaseInFlight !== null) {
      return this.releaseInFlight;
    }
    const cleanKey: string = keyToRelease.trim();
    if (cleanKey.length === 0) {
      return Promise.resolve();
    }
    const req: Promise<void> = this.companion.returnBrowserPage(cleanKey)
      .then(() => {
        this.returned = true;
        this.handoffState = 'idle';
        this.acquiredKey = '';
      })
      .finally(() => {
        if (this.releaseInFlight === req) {
          this.releaseInFlight = null;
        }
      });
    this.releaseInFlight = req;
    return req;
  }

  private releaseAdHocIfNeeded(): void {
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
    if (this.returned || this.returning || this.releaseInFlight !== null) {
      return;
    }
    if (this.isTaskHeldLock()) {
      return;
    }
    if (this.blockingKind !== 'none' || !this.session.authenticated || !this.session.isAdmin()) {
      return;
    }
    this.releaseRequested = true;
    // If handoff POST is still in flight, let its completion handler release the canonical key in order.
    if (this.handoffState === 'acquiring') {
      return;
    }
    if (this.handoffState === 'acquired' && this.acquiredKey.length > 0) {
      this.triggerSingleFlightRelease(this.acquiredKey).catch(() => {});
    }
  }

  private findCachedPage(key: string): OpenPageItem | null {
    const overview: BrowsersOverview | null = this.companion.browsers;
    if (overview === null || !Array.isArray(overview.pages)) {
      return null;
    }
    for (let i: number = 0; i < overview.pages.length; i++) {
      if (overview.pages[i].key === key) {
        return overview.pages[i];
      }
    }
    return null;
  }

  private setBlockingState(info: BrowserErrorInfo): void {
    this.blockingKind = info.kind;
    this.blockingTitle = info.title;
    this.blockingDetail = info.detail;
    this.blockingRetryable = info.retryable;
  }

  private revokeControlAndBlock(info: BrowserErrorInfo): void {
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
    this.clearStreamTimers();
    this.desktopStreamUrl = '';
    this.desktopStreamExpiresAt = '';
    this.desktopStreamResolved = true;
    this.webLoading = false;
    this.webReady = false;
    this.desktopViewerWithoutTabLock = false;
    this.handoffState = 'idle';
    this.lastFailedAction = null;
    this.hasFailedAction = false;
    this.setBlockingState(info);
  }

  private clearBlockingState(): void {
    this.blockingKind = 'none';
    this.blockingTitle = '';
    this.blockingDetail = '';
    this.blockingRetryable = false;
  }

  private classifyError(err: Object): BrowserErrorInfo {
    if (err instanceof NuonuoApiError) {
      return BrowserHelper.classifyBrowserError(err.status, err.code, err.message);
    }
    if (err instanceof Error) {
      return BrowserHelper.classifyBrowserError(0, 'transient', err.message);
    }
    return BrowserHelper.classifyBrowserError(0, 'transient', '接管浏览器失败');
  }

  private async bootstrapTakeover(): Promise<void> {
    const myGen: number = ++this.handoffGen;
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
    this.clearStreamTimers();
    this.clearBlockingState();
    this.resetCanvasFrameState();
    this.streamRequestedForComp = '';
    this.desktopStreamUrl = '';
    this.desktopStreamExpiresAt = '';
    this.desktopStreamResolved = true;
    this.forceCanvasMode = false;
    this.webLoading = false;
    this.webReady = false;
    this.handoffState = 'idle';
    this.desktopViewerWithoutTabLock = false;
    this.preExistingHandoff = false;
    this.acquiredKey = '';
    this.handoffPromise = null;
    this.releaseRequested = false;
    this.releaseInFlight = null;
    this.returning = false;
    this.returned = false;
    this.lastFailedAction = null;
    this.hasFailedAction = false;
    this.errorText = '';

    // Gate on auth & admin scope before sending control requests
    if (!this.session.authenticated) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(401, 'unauthorized', '请先连接服务端后再接管浏览器'));
      return;
    }
    if (!this.session.isAdmin()) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(403, 'admin_required', ''));
      return;
    }

    let resolvedKey: string = this.targetKey.trim();
    // Never block first frame / handoff / desktop stream on a cold GET /v1/browsers when targetKey is already known.
    // Only ticketId-only launches (empty targetKey) must query the list first to resolve the target page key.
    if (resolvedKey.length === 0) {
      try {
        await this.companion.refreshBrowsers();
      } catch (err) {
        if (this.disposed || myGen !== this.handoffGen) {
          return;
        }
        const errInfo: BrowserErrorInfo = this.classifyError(err as Object);
        if (!errInfo.retryable) {
          this.revokeControlAndBlock(errInfo);
          return;
        }
        // Transient overview failure: continue if we have a ticketId to try directly
      }
      if (this.disposed || myGen !== this.handoffGen) {
        return;
      }
    }

    if (resolvedKey.length === 0 &&
      this.companion.browsers !== null &&
      !this.companion.browsers.available &&
      this.companion.browsers.pages.length === 0 &&
      (this.companion.browsers.computer === null || !this.companion.browsers.computer.hasDesktop)) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(501, 'browser_unavailable', ''));
      return;
    }

    if (resolvedKey.length === 0 && this.ticketId.trim().length > 0) {
      resolvedKey = BrowserHelper.resolveHandoffTargetKey(this.ticketId.trim(), this.companion.browsers);
    }
    if (resolvedKey.length === 0) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(404, 'not_found', '缺少浏览器页面标识，请返回重新打开'));
      return;
    }

    const cachedPage: OpenPageItem | null = this.findCachedPage(resolvedKey);
    this.preExistingHandoff = cachedPage !== null && cachedPage.handoff;
    const isCloud: boolean = BrowserHelper.isCloudKey(resolvedKey);
    const parsedCompId: string = BrowserHelper.parseCloudComputerId(resolvedKey);
    const startUrl: string = this.initialUrl.trim().length > 0
      ? this.initialUrl.trim()
      : (cachedPage !== null ? cachedPage.url : '');
    const startHasDesktop: boolean = this.initialHasDesktop ||
      (cachedPage !== null && cachedPage.hasDesktop) ||
      (isCloud && this.companion.browsers !== null && this.companion.browsers.computer !== null &&
        this.companion.browsers.computer.hasDesktop) ||
      BrowserHelper.isDesktopRootKey(resolvedKey);
    const startCompId: string = this.initialComputerId.trim().length > 0
      ? this.initialComputerId.trim()
      : (cachedPage !== null && cachedPage.computerId !== undefined && cachedPage.computerId.length > 0
        ? cachedPage.computerId
        : (parsedCompId.length > 0
          ? parsedCompId
          : (isCloud && this.companion.browsers !== null && this.companion.browsers.computer !== null
            ? this.companion.browsers.computer.id
            : '')));

    this.activeKey = resolvedKey;
    this.currentUrl = startUrl;
    this.urlDraft = startUrl === 'about:blank' ? '' : startUrl;
    this.draftDirty = false;
    this.hasDesktop = startHasDesktop;
    this.computerId = startCompId;
    // Only mark stream unresolved when we actually have a computerId to query
    this.desktopStreamResolved = !(startHasDesktop && startCompId.length > 0);

    // An unknown URL may already be an active task or desktop. Leave its keyboard closed.
    if (startUrl === 'about:blank' && !BrowserHelper.isDesktopRootKey(resolvedKey)) {
      setTimeout(() => {
        if (!this.disposed && this.currentUrl === 'about:blank' && !this.urlFocused &&
          !this.returning && !this.returned && this.blockingKind === 'none') {
          try {
            this.getUIContext().getFocusController().requestFocus('nuonuo_browser_url_input');
          } catch (err) {
            // ignore focus errors
          }
        }
      }, 220);
    }

    // Kick handoff + cloud desktop stream URL request in parallel while screenshot canvas fetches first frame immediately
    this.startHandoff(resolvedKey, myGen);
    if (startHasDesktop && startCompId.length > 0) {
      this.requestDesktopStream(startCompId, myGen);
    }
  }

  private startHandoff(key: string, myGen: number): void {
    this.handoffState = 'acquiring';
    this.desktopViewerWithoutTabLock = false;
    if (this.errorText.length > 0 && !this.hasFailedAction) {
      this.errorText = '';
    }
    const reqPromise: Promise<void> = this.companion.handoffBrowserPage(key)
      .then((res: BrowserHandoffResult) => {
        if (!res.ok) {
          if (!this.disposed && !this.returning && !this.returned && myGen === this.handoffGen) {
            this.handoffState = 'failed';
            this.errorText = '未能取得浏览器控制权，请点击重试';
          }
          return;
        }
        const effectiveKey: string = (res.key !== undefined && res.key.trim().length > 0)
          ? res.key.trim()
          : key;

        // If ad-hoc dismiss occurred before handoff settled, release the exact canonical key now in order.
        if (this.releaseRequested && !this.isTaskHeldLock() && !this.returning && !this.returned) {
          this.acquiredKey = effectiveKey;
          this.handoffState = 'acquired';
          this.triggerSingleFlightRelease(effectiveKey).catch(() => {});
          return;
        }
        if (this.returning || this.returned) {
          if (myGen === this.handoffGen) {
            this.acquiredKey = effectiveKey;
            this.handoffState = 'acquired';
          }
          return;
        }
        if (this.disposed || myGen !== this.handoffGen) {
          return;
        }
        this.acquiredKey = effectiveKey;
        if (effectiveKey !== this.activeKey) {
          this.activeKey = effectiveKey;
          this.resetCanvasFrameState();
        }
        if (res.url !== undefined && res.url.length > 0) {
          this.currentUrl = res.url;
          if (!this.urlFocused && !this.draftDirty) {
            this.urlDraft = res.url === 'about:blank' ? '' : res.url;
          }
        }
        const nextHasDesktop: boolean = res.hasDesktop || this.hasDesktop || BrowserHelper.isDesktopRootKey(this.activeKey);
        const nextCompId: string = (res.computerId !== undefined && res.computerId.length > 0)
          ? res.computerId
          : (this.computerId.length > 0 ? this.computerId : BrowserHelper.parseCloudComputerId(this.activeKey));
        this.hasDesktop = nextHasDesktop;
        this.computerId = nextCompId;
        if (nextHasDesktop && nextCompId.length > 0 &&
          this.streamRequestedForComp !== nextCompId &&
          !this.forceCanvasMode) {
          this.requestDesktopStream(nextCompId, myGen);
        } else if (!nextHasDesktop || nextCompId.length === 0) {
          this.desktopStreamResolved = true;
        }
        this.handoffState = 'acquired';
        if (!this.hasFailedAction) {
          this.errorText = '';
        }
        if (!this.streamPainted) {
          this.refreshSeq += 1;
        }
      })
      .catch((err: Object) => {
        const info: BrowserErrorInfo = this.classifyError(err);
        if (!this.disposed && (info.kind === 'auth' || info.kind === 'permission') && myGen === this.handoffGen) {
          this.revokeControlAndBlock(info);
          return;
        }
        if (this.disposed || this.returning || this.returned || myGen !== this.handoffGen) {
          if (this.handoffState === 'acquiring') {
            this.handoffState = 'failed';
          }
          return;
        }
        hilog.warn(DOMAIN, TAG, 'Handoff failed kind=%{public}s status=%{public}d', info.kind, info.status);
        if (!info.retryable) {
          this.revokeControlAndBlock(info);
          return;
        }
        if (BrowserHelper.isDesktopRootKey(key) && info.status === 404) {
          // Desktop root may have no tab lock on the server; keep desktop stream/canvas ready
          // without creating a fake tab lock that would fail on /v1/browsers/return.
          this.handoffState = 'idle';
          this.desktopViewerWithoutTabLock = true;
          return;
        }
        this.handoffState = 'failed';
        this.errorText = info.title;
        if (!this.desktopStreamResolved && this.desktopStreamUrl.length === 0) {
          this.desktopStreamResolved = true;
        }
      })
      .finally(() => {
        if (this.handoffPromise === reqPromise) {
          this.handoffPromise = null;
        }
      });
    this.handoffPromise = reqPromise;
  }

  private armStreamLoadWatchdog(expectedAttempt: number): void {
    if (this.streamLoadTimerId >= 0) {
      clearTimeout(this.streamLoadTimerId);
      this.streamLoadTimerId = -1;
    }
    this.streamLoadTimerId = setTimeout(() => {
      this.streamLoadTimerId = -1;
      if (this.disposed || expectedAttempt !== this.streamAttemptSeq) {
        return;
      }
      if (this.useStreamWebView && !this.webReady) {
        hilog.warn(DOMAIN, TAG, 'Cloud desktop Web stream load timed out after %{public}dms', STREAM_LOAD_TIMEOUT_MS);
        this.fallbackStreamToCanvas('实时流加载超时，已自动切换至截图画布模式');
      }
    }, STREAM_LOAD_TIMEOUT_MS);
  }

  private armStreamExpiryWatcher(expiresAt: string, expectedAttempt: number): void {
    if (this.streamExpiryTimerId >= 0) {
      clearTimeout(this.streamExpiryTimerId);
      this.streamExpiryTimerId = -1;
    }
    const clean: string = expiresAt.trim();
    if (clean.length === 0) {
      return;
    }
    const expMs: number = /^\d+$/.test(clean)
      ? (Number(clean) < 100000000000 ? Number(clean) * 1000 : Number(clean))
      : Date.parse(clean);
    if (!Number.isFinite(expMs) || expMs <= 0) {
      return;
    }
    const remainingMs: number = expMs - Date.now() - 15000;
    if (remainingMs <= 0) {
      this.fallbackStreamToCanvas('实时流凭证已过期，已切换至截图画布模式');
      return;
    }
    // Cap timer to avoid 32-bit timer overflow on long TTLs
    const waitMs: number = Math.min(remainingMs, 30 * 60 * 1000);
    this.streamExpiryTimerId = setTimeout(() => {
      this.streamExpiryTimerId = -1;
      if (this.disposed || expectedAttempt !== this.streamAttemptSeq) {
        return;
      }
      if (this.useStreamWebView && BrowserHelper.isStreamExpired(this.desktopStreamExpiresAt)) {
        this.fallbackStreamToCanvas('实时流凭证已过期，已切换至截图画布模式');
      }
    }, waitMs);
  }

  private markWebStreamReady(): void {
    if (this.streamLoadTimerId >= 0) {
      clearTimeout(this.streamLoadTimerId);
      this.streamLoadTimerId = -1;
    }
    if (!this.forceCanvasMode && this.useStreamWebView && !this.returning && !this.returned &&
      this.blockingKind === 'none') {
      // Cancel any in-progress canvas gesture or pending scroll/long-press timer before Web takes the viewport.
      this.cancelCanvasInteraction();
      this.clearPostActionKickTimer();
      this.webLoading = false;
      this.webReady = true;
      if (this.handoffState !== 'failed' && !this.hasFailedAction) {
        this.errorText = '';
      }
    }
  }

  private fallbackStreamToCanvas(notice: string): void {
    this.clearStreamTimers();
    this.webLoading = false;
    this.webReady = false;
    this.forceCanvasMode = true;
    this.desktopStreamResolved = true;
    if (notice.length > 0) {
      this.errorText = notice;
    } else if (this.handoffState !== 'failed' && !this.hasFailedAction) {
      this.errorText = '';
    }
    this.refreshSeq += 1;
  }

  private requestDesktopStream(compId: string, myGen: number): void {
    if (compId.length === 0) {
      this.desktopStreamResolved = true;
      return;
    }
    this.streamRequestedForComp = compId;
    this.desktopStreamUrl = '';
    this.desktopStreamExpiresAt = '';
    this.desktopStreamResolved = false;
    this.webLoading = false;
    this.webReady = false;
    const attemptSeq: number = ++this.streamAttemptSeq;

    this.companion.requestCloudDesktop(compId, false)
      .then(async (res: CloudDesktopStreamResult) => {
        if (this.disposed || this.returning || this.returned || myGen !== this.handoffGen ||
          attemptSeq !== this.streamAttemptSeq) {
          return;
        }
        if (!res.ok || res.url === null || res.url.trim().length === 0) {
          this.desktopStreamUrl = '';
          this.desktopStreamExpiresAt = '';
          this.desktopStreamResolved = true;
          return;
        }
        if (BrowserHelper.isStreamExpired(res.expiresAt)) {
          this.desktopStreamUrl = '';
          this.desktopStreamExpiresAt = '';
          this.desktopStreamResolved = true;
          return;
        }
        const resolvedUrl: string = await this.companion.resolveCloudDesktopStreamUrl(res.url);
        if (this.disposed || this.returning || this.returned || myGen !== this.handoffGen ||
          attemptSeq !== this.streamAttemptSeq) {
          return;
        }
        if (resolvedUrl.length === 0) {
          this.desktopStreamUrl = '';
          this.desktopStreamExpiresAt = '';
          this.desktopStreamResolved = true;
          return;
        }
        this.webController = new webview.WebviewController();
        this.desktopStreamUrl = resolvedUrl;
        this.desktopStreamExpiresAt = res.expiresAt ?? '';
        this.desktopStreamResolved = true;
        this.webLoading = true;
        this.webReady = false;
        this.armStreamLoadWatchdog(attemptSeq);
        if (this.desktopStreamExpiresAt.length > 0) {
          this.armStreamExpiryWatcher(this.desktopStreamExpiresAt, attemptSeq);
        }
        this.companion.refreshComputers().catch(() => {});
      })
      .catch((err: Object) => {
        if (this.disposed || myGen !== this.handoffGen || attemptSeq !== this.streamAttemptSeq) {
          return;
        }
        const info: BrowserErrorInfo = this.classifyError(err);
        if (info.kind === 'auth' || info.kind === 'permission') {
          this.revokeControlAndBlock(info);
          return;
        }
        hilog.warn(
          DOMAIN,
          TAG,
          'Cloud desktop stream unavailable, staying on screenshot canvas: %{public}s',
          err instanceof NuonuoApiError ? `status=${err.status}` : 'error'
        );
        this.desktopStreamUrl = '';
        this.desktopStreamExpiresAt = '';
        this.desktopStreamResolved = true;
        this.webLoading = false;
        this.webReady = false;
      });
  }

  private retryStreamOrCanvas(): void {
    if (this.returning) {
      return;
    }
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    this.errorText = '';
    if (this.blockingKind !== 'none' || this.activeKey.length === 0) {
      this.bootstrapTakeover().catch(() => {});
      return;
    }
    if (this.handoffState === 'failed') {
      this.startHandoff(this.activeKey, this.handoffGen);
      this.refreshSeq += 1;
      return;
    }
    if (this.lastFailedAction !== null) {
      const retryAction: BrowserInputAction = this.lastFailedAction;
      const isCanvasScoped: boolean = retryAction.type !== 'goto' && retryAction.type !== 'reload';
      this.retryFailedAction(retryAction, isCanvasScoped).catch(() => {});
      return;
    }
    this.refreshSeq += 1;
  }

  private async retryFailedAction(action: BrowserInputAction, requireCanvasFrame: boolean): Promise<void> {
    const isTextDraftMatch: boolean = (action.type === 'type' || action.type === 'paste') &&
      action.text !== undefined && action.text === this.typeDraft;
    if (isTextDraftMatch) {
      if (this.sendingText) {
        return;
      }
      this.sendingText = true;
      try {
        const ok: boolean = await this.sendAction(action, requireCanvasFrame);
        if (ok && this.typeDraft === action.text) {
          this.typeDraft = '';
        }
      } finally {
        this.sendingText = false;
      }
      return;
    }
    await this.sendAction(action, requireCanvasFrame);
  }

  private switchToStreamMode(): void {
    if (!this.hasDesktop || this.computerId.length === 0 || this.returning || this.returned) {
      return;
    }
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    this.errorText = '';
    this.forceCanvasMode = false;
    if (this.desktopStreamUrl.length === 0 || BrowserHelper.isStreamExpired(this.desktopStreamExpiresAt)) {
      this.streamRequestedForComp = '';
      this.desktopStreamUrl = '';
      this.requestDesktopStream(this.computerId, this.handoffGen);
    } else {
      const attemptSeq: number = ++this.streamAttemptSeq;
      this.webController = new webview.WebviewController();
      this.webLoading = true;
      this.webReady = false;
      this.armStreamLoadWatchdog(attemptSeq);
    }
  }

  private closePage(): void {
    if (this.useCustomClose) {
      this.onRequestClose();
    } else {
      AppRouter.get().pop();
    }
  }

  private handleDismiss(): void {
    this.releaseAdHocIfNeeded();
    this.closePage();
  }

  private async handleReturn(): Promise<void> {
    if (this.returning || this.returned || this.activeKey.length === 0) {
      return;
    }
    if (!this.session.authenticated) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(401, 'unauthorized', '登录会话已失效，请重新连接服务端'));
      return;
    }
    if (!this.session.isAdmin()) {
      this.revokeControlAndBlock(BrowserHelper.classifyBrowserError(403, 'admin_required', ''));
      return;
    }
    // Pure desktop root with no server tab handoff lock closes directly instead of firing a failing return.
    if (!this.needsServerReturnOnExplicitAction()) {
      this.handleDismiss();
      return;
    }

    this.returning = true;
    this.errorText = '';
    this.cancelCanvasInteraction();
    this.clearPostActionKickTimer();
    NuonuoMotion.haptic('confirm', this.session.reduceMotion);

    try {
      // Wait for an in-flight acquisition POST before sending return so /return never overtakes /handoff.
      if (this.handoffPromise !== null && this.handoffState === 'acquiring') {
        await this.handoffPromise;
      }
      if (this.blockingKind !== 'none') {
        this.returning = false;
        return;
      }
      if (this.isDesktopRoot && !this.isTaskHeldLock() && this.acquiredKey.length === 0) {
        this.returned = true;
        this.returning = false;
        if (!this.disposed) {
          this.closePage();
        }
        return;
      }
      const keyToReturn: string = this.acquiredKey.length > 0 ? this.acquiredKey : this.activeKey;
      await this.triggerSingleFlightRelease(keyToReturn);
      this.handoffGen += 1;
      this.returning = false;
      this.session.showSnack(`已交还给${this.session.getAssistantName()}`, 'success');
      if (!this.disposed) {
        this.closePage();
      }
    } catch (err) {
      this.returning = false;
      if (!this.disposed) {
        const info: BrowserErrorInfo = this.classifyError(err as Object);
        if (info.kind === 'auth' || info.kind === 'permission') {
          this.revokeControlAndBlock(info);
        } else {
          this.errorText = info.detail.length > 0 ? info.detail : '交还控制权失败，请重试';
        }
      }
    }
  }

  private resolveActionBlockedHint(): string {
    if (this.returning) {
      return '正在交还控制权…';
    }
    if (this.handoffState === 'acquiring') {
      return '正在确认接管控制权，请稍候…';
    }
    if (this.handoffState === 'failed') {
      return '尚未取得控制权，请点击重试';
    }
    if (this.hasCanvasFrame && !this.isActiveFrameControllable) {
      return '当前为只读任务画面兜底，暂不可直接操控';
    }
    return '当前页面暂不可操控';
  }

  private resolveActionFailureMessage(action: BrowserInputAction, serverDetail: string): string {
    if (serverDetail.length > 0) {
      return serverDetail;
    }
    if (action.type === 'type' || action.type === 'paste') {
      return '文字发送失败，草稿已保留，点击重试';
    }
    if (action.type === 'drag') {
      return '拖拽未送达，点击重试';
    }
    if (action.type === 'click') {
      return '点击未送达，点击重试';
    }
    if (action.type === 'goto') {
      return '页面跳转失败，点击重试';
    }
    return '发送浏览器操作失败，点击重试';
  }

  private async sendAction(action: BrowserInputAction, requireCanvasFrame: boolean = true): Promise<boolean> {
    if (!this.isSessionInteractive || !this.controlAcquired || (requireCanvasFrame && this.streamPainted)) {
      if (!this.disposed && this.blockingKind === 'none' && !this.returning && !this.returned) {
        this.errorText = this.resolveActionBlockedHint();
      }
      return false;
    }
    const needsLiveCoordinateFrame: boolean = action.type === 'click' || action.type === 'drag';
    if (needsLiveCoordinateFrame && !this.isActiveFrameControllable) {
      if (!this.disposed) {
        this.errorText = this.hasCanvasFrame
          ? '当前为只读任务画面兜底，暂不可直接操控'
          : '远端画面尚未就绪，请稍候再试';
      }
      return false;
    }
    if (requireCanvasFrame && this.hasCanvasFrame && !this.isActiveFrameControllable) {
      if (!this.disposed) {
        this.errorText = '当前为只读任务画面兜底，暂不可直接操控';
      }
      return false;
    }
    const sendKey: string = this.activeKey;
    const sendGen: number = this.handoffGen;
    const inputMode: string = BrowserHelper.resolveInputMode(sendKey, this.activeFrameSourceKind);
    try {
      this.errorText = '';
      const res: BrowserInputResult = await this.companion.sendBrowserInput(sendKey, action, inputMode);
      if (this.disposed || this.returning || this.returned || sendGen !== this.handoffGen ||
        this.activeKey !== sendKey || this.session.activeServerId !== this.owningServerId) {
        return false;
      }
      if (res.ok !== true) {
        this.lastFailedAction = action;
        this.hasFailedAction = true;
        this.errorText = this.resolveActionFailureMessage(action, '');
        return false;
      }
      this.lastFailedAction = null;
      this.hasFailedAction = false;
      if (res.key !== undefined && res.key.trim().length > 0 && res.key.trim() !== this.activeKey) {
        const canonicalKey: string = res.key.trim();
        this.activeKey = canonicalKey;
        if (this.handoffState === 'acquired') {
          this.acquiredKey = canonicalKey;
        }
        this.draftDirty = false;
        this.resetCanvasFrameState();
      }
      if (res.url !== undefined && res.url.length > 0) {
        this.currentUrl = res.url;
        if (!this.urlFocused && !this.draftDirty) {
          this.urlDraft = res.url === 'about:blank' ? '' : res.url;
        }
      }
      if (!this.streamPainted) {
        this.refreshSeq += 1;
        this.schedulePostActionFollowUpKick();
      }
      if (action.type === 'goto' || action.type === 'reload') {
        this.companion.scheduleBrowsersRefresh(150);
      }
      return true;
    } catch (err) {
      if (!this.disposed && !this.returning && !this.returned && sendGen === this.handoffGen) {
        const info: BrowserErrorInfo = this.classifyError(err as Object);
        if (!info.retryable) {
          this.revokeControlAndBlock(info);
        } else {
          this.lastFailedAction = action;
          this.hasFailedAction = true;
          this.errorText = this.resolveActionFailureMessage(action, info.detail);
        }
      }
      return false;
    }
  }

  private async handleReload(): Promise<void> {
    if (this.reloading || this.returning || this.returned) {
      return;
    }
    if (this.blockingKind !== 'none') {
      if (this.blockingRetryable) {
        this.bootstrapTakeover().catch(() => {});
      }
      return;
    }
    if (this.isDesktopRoot) {
      if (this.streamPainted) {
        try {
          this.webController.refresh();
        } catch (err) {
          // ignore
        }
      } else {
        this.refreshSeq += 1;
      }
      return;
    }
    if (!this.controlAcquired) {
      this.retryStreamOrCanvas();
      return;
    }
    this.reloading = true;
    await this.sendAction({ type: 'reload' }, false);
    this.reloading = false;
  }

  private handleGoto(): void {
    const next: string = BrowserHelper.normalizeUrl(this.urlDraft);
    if (next.length === 0 || this.returning || this.returned) {
      return;
    }
    this.urlDraft = next;
    this.draftDirty = true;
    this.urlFocused = false;
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (err) {
      // ignore
    }
    this.sendAction({ type: 'goto', url: next }, false).then((ok: boolean) => {
      if (ok && !this.disposed) {
        if (this.currentUrl.length === 0 || this.currentUrl === 'about:blank') {
          this.currentUrl = next;
        }
        if (this.urlDraft === next) {
          this.draftDirty = false;
        }
      }
    }).catch(() => {});
  }

  private async sendTypedText(): Promise<void> {
    const body: string = this.typeDraft;
    if (body.length === 0 || this.sendingText || this.returning || this.returned) {
      return;
    }
    if (!this.canSendCanvasKeyboardInput) {
      this.errorText = this.resolveActionBlockedHint();
      return;
    }
    this.sendingText = true;
    try {
      const actionType: string = BrowserHelper.resolveTextInputActionType(body);
      const ok: boolean = await this.sendAction({ type: actionType, text: body }, true);
      // Preserve draft on failure so CJK/IME input can be edited or retried without re-typing.
      if (ok && !this.disposed && this.typeDraft === body) {
        this.typeDraft = '';
      }
    } finally {
      this.sendingText = false;
    }
  }

  private handlePasteButtonClick(result: PasteButtonOnClickResult, error?: BusinessError<void>): void {
    if (this.returning || this.returned || !this.canSendCanvasKeyboardInput) {
      this.errorText = this.resolveActionBlockedHint();
      return;
    }
    if (result !== PasteButtonOnClickResult.SUCCESS) {
      const codeMsg: string = error !== undefined ? ` (${error.code})` : '';
      this.session.showSnack(`无法读取剪贴板${codeMsg}`, 'warning');
      return;
    }
    try {
      const pb: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      pb.getData().then(async (data: pasteboard.PasteData) => {
        if (this.disposed || this.returning || this.returned) {
          return;
        }
        const text: string = data.getPrimaryText();
        if (text && text.length > 0) {
          NuonuoMotion.haptic('soft', this.session.reduceMotion);
          const ok: boolean = await this.sendAction({ type: 'paste', text: text }, true);
          if (ok && !this.disposed) {
            this.session.showSnack('已粘贴到网页', 'neutral');
          } else if (!this.disposed && this.typeDraft.length === 0) {
            this.typeDraft = text;
          }
        } else {
          this.session.showSnack('剪贴板中没有文本', 'neutral');
        }
      }).catch(() => {
        this.session.showSnack('读取剪贴板失败', 'warning');
      });
    } catch (err) {
      this.session.showSnack('读取剪贴板失败', 'warning');
    }
  }

  private sendSelectAllKey(): void {
    const chord: string = 'Control+a';
    this.sendAction({ type: 'key', key: chord }, true).catch(() => {});
  }

  private resetZoom(): void {
    NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.snappySpring(this.session.reduceMotion), () => {
      this.zoomScale = 1;
      this.pinchBaseScale = 1;
      this.panOffsetX = 0;
      this.panOffsetY = 0;
      if (this.touchMode === 'pan') {
        this.touchMode = 'scroll';
      }
    });
  }

  private showTapRipple(stageX: number, stageY: number, isRightClick: boolean): void {
    if (this.rippleTimerId >= 0) {
      clearTimeout(this.rippleTimerId);
      this.rippleTimerId = -1;
    }
    this.tapRippleX = stageX;
    this.tapRippleY = stageY;
    this.tapRippleRightClick = isRightClick;
    this.tapRippleVisible = true;
    this.rippleTimerId = setTimeout(() => {
      this.rippleTimerId = -1;
      this.tapRippleVisible = false;
    }, 360);
  }

  private mapStagePointToViewportHit(stageX: number, stageY: number): ViewportCoord | null {
    if (!this.stageMeasured || !this.hasFrameDimensions) {
      return null;
    }
    return BrowserHelper.mapTouchToViewportHit(
      stageX,
      stageY,
      this.stageW,
      this.stageH,
      this.zoomScale,
      this.panOffsetX,
      this.panOffsetY,
      this.naturalW,
      this.naturalH
    );
  }

  private flushPendingScroll(): void {
    if (this.scrollTimerId >= 0) {
      clearTimeout(this.scrollTimerId);
      this.scrollTimerId = -1;
    }
    const dy: number = Math.round(this.scrollPendingDy);
    const dx: number = Math.round(this.scrollPendingDx);
    this.scrollPendingDx = 0;
    this.scrollPendingDy = 0;
    this.lastScrollSentMs = Date.now();
    if (!this.canSendCanvasPointerInput) {
      return;
    }
    if (dy !== 0 || dx !== 0) {
      const action: BrowserInputAction = dx !== 0
        ? { type: 'scroll', dy: dy, dx: dx }
        : { type: 'scroll', dy: dy };
      this.sendAction(action, true).catch(() => {});
    }
  }

  private queueScrollDelta(dx: number, dy: number): void {
    if (!this.canSendCanvasPointerInput) {
      return;
    }
    this.scrollPendingDx += dx;
    this.scrollPendingDy += dy;
    const elapsed: number = Date.now() - this.lastScrollSentMs;
    if (elapsed >= 130 && this.scrollTimerId < 0) {
      this.flushPendingScroll();
    } else if (this.scrollTimerId < 0) {
      const waitMs: number = Math.max(20, 130 - elapsed);
      this.scrollTimerId = setTimeout(() => {
        this.scrollTimerId = -1;
        this.flushPendingScroll();
      }, waitMs);
    }
  }

  private cancelLongPressTimer(): void {
    if (this.longPressTimerId >= 0) {
      clearTimeout(this.longPressTimerId);
      this.longPressTimerId = -1;
    }
  }

  private handleCanvasTouch(event: TouchEvent): void {
    if (this.streamPainted || !this.hasCanvasFrame || this.returning || this.returned ||
      this.blockingKind !== 'none') {
      return;
    }
    if (event.touches.length > 1 || this.pinching) {
      this.touchActive = false;
      this.touchStartInside = false;
      this.cancelLongPressTimer();
      return;
    }
    const changed: Array<TouchObject> = event.changedTouches;
    if (changed.length === 0) {
      return;
    }
    const pt: TouchObject = changed[0];

    if (event.type === TouchType.Down) {
      this.touchActive = true;
      this.touchPointerId = pt.id;
      this.touchStartX = pt.x;
      this.touchStartY = pt.y;
      this.touchLastX = pt.x;
      this.touchLastY = pt.y;
      this.touchMoved = false;
      this.touchLongPressed = false;
      this.panStartX = this.panOffsetX;
      this.panStartY = this.panOffsetY;
      this.touchStartInside = this.mapStagePointToViewportHit(pt.x, pt.y) !== null;
      this.cancelLongPressTimer();
      if (this.touchMode !== 'pan' && this.touchStartInside && this.canSendCanvasPointerInput) {
        const downX: number = pt.x;
        const downY: number = pt.y;
        this.longPressTimerId = setTimeout(() => {
          this.longPressTimerId = -1;
          if (this.disposed || !this.touchActive || this.touchMoved || this.pinching ||
            !this.canSendCanvasPointerInput) {
            return;
          }
          const coord: ViewportCoord | null = this.mapStagePointToViewportHit(downX, downY);
          if (coord === null) {
            return;
          }
          this.touchLongPressed = true;
          NuonuoMotion.haptic('soft', this.session.reduceMotion);
          this.showTapRipple(downX, downY, true);
          this.sendAction({ type: 'click', x: coord.x, y: coord.y, button: 'right' }, true).catch(() => {});
        }, 480);
      }
      return;
    }

    if (!this.touchActive || pt.id !== this.touchPointerId) {
      return;
    }

    if (event.type === TouchType.Move) {
      const totalDx: number = pt.x - this.touchStartX;
      const totalDy: number = pt.y - this.touchStartY;
      const stepDx: number = pt.x - this.touchLastX;
      const stepDy: number = pt.y - this.touchLastY;
      this.touchLastX = pt.x;
      this.touchLastY = pt.y;

      if (!this.touchMoved && Math.hypot(totalDx, totalDy) > 10) {
        this.touchMoved = true;
        this.cancelLongPressTimer();
      }
      if (!this.touchMoved || this.touchLongPressed) {
        return;
      }

      if (this.touchMode === 'pan') {
        const fitted: ViewportBoxSize = this.fittedViewport;
        const clamped: PanOffset = BrowserHelper.clampPanOffset(
          this.panStartX + totalDx,
          this.panStartY + totalDy,
          this.stageW,
          this.stageH,
          fitted.width,
          fitted.height,
          this.zoomScale
        );
        this.panOffsetX = clamped.x;
        this.panOffsetY = clamped.y;
      } else if (this.touchMode === 'scroll' && this.touchStartInside && this.canSendCanvasPointerInput) {
        // Natural touch scroll: dragging finger up scrolls webpage down (+dy)
        this.queueScrollDelta(-stepDx * 1.6, -stepDy * 2.2);
      }
      return;
    }

    if (event.type === TouchType.Up) {
      this.cancelLongPressTimer();
      this.touchActive = false;
      const startedInside: boolean = this.touchStartInside;
      this.touchStartInside = false;
      if (this.touchLongPressed) {
        return;
      }
      if (!this.touchMoved) {
        const coord: ViewportCoord | null = this.mapStagePointToViewportHit(pt.x, pt.y);
        if (!startedInside || coord === null) {
          // Both ends of a tap must fall on the rendered screenshot.
          return;
        }
        if (!this.canSendCanvasPointerInput) {
          this.errorText = this.resolveActionBlockedHint();
          return;
        }
        const now: number = Date.now();
        const isDouble: boolean = (now - this.lastTapTimeMs) <= 280 &&
          Math.hypot(pt.x - this.lastTapX, pt.y - this.lastTapY) <= 18;
        if (isDouble) {
          this.lastTapTimeMs = 0;
        } else {
          this.lastTapTimeMs = now;
          this.lastTapX = pt.x;
          this.lastTapY = pt.y;
        }
        this.showTapRipple(pt.x, pt.y, false);
        const clickAction: BrowserInputAction = isDouble
          ? { type: 'click', x: coord.x, y: coord.y, button: 'left', double: true }
          : { type: 'click', x: coord.x, y: coord.y, button: 'left' };
        this.sendAction(clickAction, true).catch(() => {});
      } else if (this.touchMode === 'drag') {
        if (!startedInside) {
          return;
        }
        if (!this.canSendCanvasPointerInput) {
          this.errorText = this.resolveActionBlockedHint();
          return;
        }
        const fromPt: ViewportCoord | null = this.mapStagePointToViewportHit(this.touchStartX, this.touchStartY);
        if (fromPt === null) {
          return;
        }
        const toPt: ViewportCoord = BrowserHelper.mapTouchToViewport(
          pt.x,
          pt.y,
          this.stageW,
          this.stageH,
          this.zoomScale,
          this.panOffsetX,
          this.panOffsetY,
          this.naturalW,
          this.naturalH
        );
        this.sendAction({
          type: 'drag',
          fromX: fromPt.x,
          fromY: fromPt.y,
          toX: toPt.x,
          toY: toPt.y
        }, true).catch(() => {});
      } else if (this.touchMode === 'scroll') {
        this.flushPendingScroll();
      }
      return;
    }

    if (event.type === TouchType.Cancel) {
      this.cancelLongPressTimer();
      this.touchActive = false;
      this.touchStartInside = false;
    }
  }

  private resolveStatusLine(): string {
    if (this.returning) {
      return '正在交还控制权…';
    }
    if (this.handoffState === 'acquiring') {
      if (this.streamPainted) {
        return '已加载云端画面 · 正在确认接管控制权…';
      }
      if (this.hasCanvasFrame) {
        return '已显示画面 · 正在确认接管控制权…';
      }
      return '正在接管浏览器控制权…';
    }
    if (this.handoffState === 'failed') {
      return '接管未完成，请点击重试';
    }
    if (this.activeKey.length === 0 && this.ticketId.trim().length > 0) {
      return '正在定位任务标签页 · 等待接管';
    }
    if (this.hasCanvasFrame && !this.streamPainted && !this.isActiveFrameControllable) {
      return '任务画面只读 · 等待可操作的浏览器画面';
    }
    const taskReason: string = this.reason.trim();
    if (this.streamInteractiveActive) {
      return taskReason.length > 0 ? `云桌面实时流 · ${taskReason}` : '云桌面实时流 · 直接在画面内操作';
    }
    if (this.connectingStream || (this.useStreamWebView && this.webLoading)) {
      return '正在连接云端实时流 · 已先显示实时截图画布';
    }
    if (!this.controlAcquired) {
      return '正在准备远端浏览器…';
    }
    return taskReason.length > 0 ? `截图模式 · ${taskReason}` : '截图模式 · 操作由糯糯服务端转发，可双指缩放';
  }

  @Builder
  private renderTopBar() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        // Back / Close
        Stack({ alignContent: Alignment.Center }) {
          LucideIcon({ name: 'chevron_left', iconSize: 20, tintColor: this.theme.textPrimary })
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.theme.subtle)
        .border({ width: 0.75, color: this.theme.hairline })
        .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
        .accessibilityText('关闭浏览器')
        .onClick(() => {
          this.handleDismiss();
        })

        // Reload
        Stack({ alignContent: Alignment.Center }) {
          if (this.reloading) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(this.theme.textSecondary)
          } else {
            LucideIcon({ name: 'refresh_cw', iconSize: 16, tintColor: this.theme.textSecondary })
          }
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.theme.subtle)
        .border({ width: 0.75, color: this.theme.hairline })
        .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
        .accessibilityText('刷新页面')
        .onClick(() => {
          this.handleReload().catch(() => {});
        })

        // Unified Editable Address Bar
        Row({ space: 6 }) {
          LucideIcon({
            name: (this.currentUrl.startsWith('https://') && !this.urlFocused && !this.draftDirty) ? 'shield' : 'globe',
            iconSize: 14,
            tintColor: this.theme.textTertiary
          })

          TextInput({
            text: (this.urlFocused || this.draftDirty) ? this.urlDraft : BrowserHelper.displayUrl(this.currentUrl),
            placeholder: this.isDesktopRoot ? '输入网址在云电脑打开…' : '输入网址回车打开…'
          })
            .id('nuonuo_browser_url_input')
            .layoutWeight(1)
            .height(36)
            .padding({ left: 0, right: 0 })
            .backgroundColor(Color.Transparent)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
            .enabled(this.blockingKind === 'none' && !this.returning && !this.returned)
            .enterKeyType(EnterKeyType.Go)
            .keyboardAppearance(this.session.resolveKeyboardAppearance())
            .onFocus(() => {
              if (!this.draftDirty) {
                this.urlDraft = this.currentUrl === 'about:blank' ? '' : this.currentUrl;
              }
              this.urlFocused = true;
            })
            .onBlur(() => {
              this.urlFocused = false;
            })
            .onChange((val: string) => {
              if (this.urlFocused) {
                this.draftDirty = true;
                this.urlDraft = val;
              }
            })
            .onSubmit(() => {
              this.handleGoto();
            })
        }
        .layoutWeight(1)
        .height(36)
        .padding({ left: 10, right: 10 })
        .backgroundColor(this.urlFocused ? this.theme.card : this.theme.subtle)
        .borderRadius(NuonuoRadius.PILL)
        .border({
          width: this.urlFocused ? 1 : 0.75,
          color: this.urlFocused ? this.theme.borderStrong : this.theme.hairline
        })
        .alignItems(VerticalAlign.Center)

        // Primary Return CTA ("交还" / "完成")
        if (this.blockingKind === 'none') {
          Button(this.returning ? '交还中…' : (this.needsServerReturnOnExplicitAction() ? '交还' : '完成'))
            .type(ButtonType.Capsule)
            .height(34)
            .padding({ left: 13, right: 13 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.theme.brand)
            .enabled(!this.returning && !this.returned && this.activeKey.length > 0)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.handleReturn().catch(() => {});
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.reason.trim().length > 0 && this.blockingKind === 'none') {
        Row({ space: 8 }) {
          LucideIcon({ name: 'info', iconSize: 14, tintColor: this.theme.brand })
          Text(this.reason.trim())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textPrimary)
            .lineHeight(this.theme.fs(17))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .backgroundColor(this.theme.brandSoft)
        .borderRadius(12)
        .border({ width: 0.75, color: this.theme.brandBorder })
      }
    }
    .width('100%')
    .padding({
      left: NuonuoSpace.MD,
      right: NuonuoSpace.MD,
      top: Math.max(10, this.winUtil.topSafeAreaVp + 6),
      bottom: NuonuoSpace.SM
    })
    .backgroundColor(this.theme.card)
    .border({ width: { bottom: 0.65 }, color: this.theme.hairline })
  }

  @Builder
  private renderBlockingState() {
    Column({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({
          name: (this.blockingKind === 'permission' || this.blockingKind === 'auth') ? 'shield_alert' : 'globe',
          iconSize: 24,
          tintColor: (this.blockingKind === 'permission' || this.blockingKind === 'auth')
            ? this.theme.warning
            : this.theme.textTertiary
        })
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor(this.theme.subtle)

      Text(this.blockingTitle.length > 0 ? this.blockingTitle : '暂无法接管浏览器')
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(15))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)
        .textAlign(TextAlign.Center)

      if (this.blockingDetail.length > 0) {
        Text(this.blockingDetail)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12.5))
          .fontColor(this.theme.textSecondary)
          .textAlign(TextAlign.Center)
          .lineHeight(this.theme.fs(19))
          .constraintSize({ maxWidth: 300 })
      }

      Row({ space: 10 }) {
        if (this.blockingRetryable) {
          Button('重试')
            .type(ButtonType.Capsule)
            .height(36)
            .padding({ left: 20, right: 20 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(13))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.theme.brand)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.retryStreamOrCanvas();
            })
        }
        Button('返回')
          .type(ButtonType.Capsule)
          .height(36)
          .padding({ left: 20, right: 20 })
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .backgroundColor(this.theme.card)
          .border({ width: 0.75, color: this.theme.hairline })
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.handleDismiss();
          })
      }
      .margin({ top: 4 })
    }
    .width('100%')
    .layoutWeight(1)
    .padding(NuonuoSpace.LG)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.theme.isDark ? '#0B0B0D' : '#EAEDF3')
  }

  @Builder
  private renderStageContent() {
    // Outer stage container only handles layout/clip and isolates touches from ancestor sheet gestures.
    // Screenshot gestures live strictly on Sibling 1 (never wrapping Sibling 2 Web) so ArkWeb receives
    // pure single-tap, multi-touch pinch, scroll, and IME input when the cloud desktop stream is active.
    Stack({ alignContent: Alignment.Center }) {
      // Sibling 1: Dedicated full-stage screenshot canvas + native touch/pinch gesture layer.
      Stack({ alignContent: Alignment.Center }) {
        if (this.activeKey.length > 0 ||
          (this.ticketId.trim().length > 0 && this.session.hasScope('tasks:read'))) {
          // Wrapper translates by (panOffsetX, panOffsetY) around stage center;
          // inner box scales around its own center -> exact 1:1 match with BrowserHelper.mapTouchToViewport.
          Stack({ alignContent: Alignment.Center }) {
            Stack({ alignContent: Alignment.Center }) {
              LiveBrowserFrame({
                sourceKind: this.activeKey.length === 0 ? 'ticket_live' :
                  ((this.isDesktopRoot && this.computerId.length > 0) ? 'desktop' : 'browser'),
                browserKey: this.activeKey,
                computerId: this.computerId,
                ticketId: this.ticketId,
                intervalMs: this.activeKey.length > 0 ? 800 : 0,
                refreshSeq: this.refreshSeq,
                paused: !this.pageActive || this.streamPainted || this.returning || this.returned ||
                  this.blockingKind !== 'none',
                objectFitMode: ImageFit.Fill,
                emptyLabel: this.isDesktopRoot ? '正在获取云电脑画面…' : '正在获取浏览器画面…',
                showLoadingIndicator: true,
                onFrameSize: (w: number, h: number) => {
                  if (w > 0 && h > 0) {
                    this.naturalW = w;
                    this.naturalH = h;
                    this.hasFrameDimensions = true;
                    this.clampCurrentPanOffset();
                  }
                },
                onFrameSource: (sourceKind: BrowserFrameSourceKind, target: ScreenshotFallbackTarget) => {
                  this.activeFrameSourceKind = sourceKind;
                  this.activeFrameBrowserKey = target.browserKey;
                  this.activeFrameComputerId = target.computerId;
                  this.activeFrameTicketId = target.ticketId;
                },
                onFirstFrame: () => {
                  this.hasCanvasFrame = true;
                },
                onFrameError: (info: BrowserErrorInfo) => {
                  // Ticket previews are optional. The authoritative page lookup and handoff handle their own errors.
                  if (this.activeKey.length === 0) {
                    return;
                  }
                  if (info.kind === 'auth' || info.kind === 'permission') {
                    this.revokeControlAndBlock(info);
                  } else if (!info.retryable && !this.hasCanvasFrame && !this.streamPainted) {
                    this.revokeControlAndBlock(info);
                  } else if (!this.streamPainted && this.errorText.length === 0) {
                    this.errorText = info.title;
                  }
                },
                onFrameRecovered: () => {
                  if (this.handoffState !== 'failed' && !this.hasFailedAction) {
                    this.errorText = '';
                  }
                }
              })
                .width('100%')
                .height('100%')
            }
            .width(this.fittedViewport.width)
            .height(this.fittedViewport.height)
            .borderRadius(this.zoomScale > 1.02 ? 0 : 8)
            .clip(true)
            .scale({ x: this.zoomScale, y: this.zoomScale })
          }
          .translate({ x: this.panOffsetX, y: this.panOffsetY })
        } else {
          Column({ space: 8 }) {
            LoadingProgress()
              .width(24)
              .height(24)
              .color(this.theme.brand)
            Text('正在解析浏览器页面…')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12.5))
              .fontColor(this.theme.textSecondary)
          }
          .padding(NuonuoSpace.BASE)
          .alignItems(HorizontalAlign.Center)
        }

        // Tap visual ripple indicator
        if (this.tapRippleVisible && !this.streamPainted) {
          Circle()
            .width(26)
            .height(26)
            .fill(this.tapRippleRightClick ? this.theme.warningSoft : this.theme.brandSoft)
            .stroke(this.tapRippleRightClick ? this.theme.warning : this.theme.brand)
            .strokeWidth(2)
            .position({ x: this.tapRippleX - 13, y: this.tapRippleY - 13 })
            .hitTestBehavior(HitTestMode.None)
        }

        // Zoom reset pill when zoomed in
        if (this.zoomScale > 1.05 && !this.streamPainted) {
          Row({ space: 4 }) {
            Text(`${this.zoomScale.toFixed(1)}× · 重置`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor(this.theme.topBarButtonBg)
          .borderRadius(NuonuoRadius.PILL)
          .border({ width: 0.75, color: this.theme.hairline })
          .position({ x: Math.max(12, this.stageW - 96), y: 12 })
          .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
          .onTouch((evt: TouchEvent) => {
            evt.stopPropagation();
          })
          .onClick(() => {
            this.resetZoom();
          })
        }
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(this.streamPainted ? HitTestMode.BLOCK_DESCENDANTS : HitTestMode.Default)
      .monopolizeEvents(!this.streamPainted && this.blockingKind === 'none' && !this.returning && !this.returned)
      .onAreaChange((_oldArea: Area, newArea: Area) => {
        const w: number = Number(newArea.width);
        const h: number = Number(newArea.height);
        if (Number.isFinite(w) && w > 20 && Number.isFinite(h) && h > 20) {
          this.stageW = w;
          this.stageH = h;
          this.stageMeasured = true;
          this.clampCurrentPanOffset();
        }
      })
      .onTouch((event: TouchEvent) => {
        this.handleCanvasTouch(event);
      })
      .parallelGesture(
        PinchGesture({ fingers: 2 })
          .onActionStart(() => {
            if (this.streamPainted || !this.hasCanvasFrame || this.returning || this.returned ||
              this.blockingKind !== 'none') {
              return;
            }
            this.pinching = true;
            this.touchActive = false;
            this.touchStartInside = false;
            this.cancelLongPressTimer();
            this.pinchBaseScale = this.zoomScale;
          })
          .onActionUpdate((evt: GestureEvent) => {
            if (this.streamPainted || !this.pinching || this.returning || this.returned) {
              return;
            }
            const nextScale: number = Math.max(1.0, Math.min(3.5, this.pinchBaseScale * evt.scale));
            this.zoomScale = nextScale;
            const fitted: ViewportBoxSize = this.fittedViewport;
            const clamped: PanOffset = BrowserHelper.clampPanOffset(
              this.panOffsetX,
              this.panOffsetY,
              this.stageW,
              this.stageH,
              fitted.width,
              fitted.height,
              nextScale
            );
            this.panOffsetX = clamped.x;
            this.panOffsetY = clamped.y;
            if (nextScale > 1.15 && this.touchMode === 'scroll') {
              this.touchMode = 'pan';
            }
          })
          .onActionEnd(() => {
            if (!this.pinching) {
              return;
            }
            this.pinching = false;
            if (this.zoomScale < 1.05) {
              this.resetZoom();
            } else {
              this.pinchBaseScale = this.zoomScale;
            }
          })
          .onActionCancel(() => {
            this.pinching = false;
          })
      )

      // Sibling 2: 60fps ArkWeb cloud desktop stream when available (zero native touch/pinch wrappers above it).
      // Keep the screenshot visible while ArkWeb has only an empty document, and gate stream interactivity on real control.
      if (this.useStreamWebView) {
        Web({ src: this.desktopStreamUrl, controller: this.webController })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .databaseAccess(true)
          .onlineImageAccess(true)
          .imageAccess(true)
          .zoomAccess(true)
          .overviewModeAccess(true)
          .mixedMode(MixedMode.All)
          .fileAccess(false)
          .width('100%')
          .height('100%')
          .opacity(this.streamPainted ? 1 : 0)
          .hitTestBehavior(this.streamInteractiveActive ? HitTestMode.Default : HitTestMode.None)
          .monopolizeEvents(this.streamInteractiveActive)
          .backgroundColor(Color.Transparent)
          .onFirstContentfulPaint(() => {
            this.markWebStreamReady();
          })
          .onErrorReceive((evt) => {
            if (evt !== undefined && evt.request.isMainFrame()) {
              hilog.warn(DOMAIN, TAG, 'Web stream main frame error code=%{public}d', evt.error.getErrorCode());
              this.fallbackStreamToCanvas('实时流连接受限，已自动切换至截图画布模式');
            }
          })
          .onHttpErrorReceive((evt) => {
            if (evt !== undefined && evt.request.isMainFrame() && evt.response.getResponseCode() >= 400) {
              hilog.warn(
                DOMAIN,
                TAG,
                'Web stream HTTP error status=%{public}d',
                evt.response.getResponseCode()
              );
              this.fallbackStreamToCanvas('实时流响应异常，已自动切换至截图画布模式');
            }
          })
          .onSslErrorEvent((evt) => {
            if (evt !== undefined) {
              // Security redline: never blindly bypass certificate errors; cancel and fall back to authenticated canvas.
              evt.handler.handleCancel();
              if (evt.isMainFrame) {
                hilog.warn(DOMAIN, TAG, 'Web stream main frame SSL error, falling back to canvas');
                this.fallbackStreamToCanvas('实时流证书校验未通过，已自动切换至截图画布模式');
              }
            }
          })
          .onRenderExited(() => {
            hilog.warn(DOMAIN, TAG, 'Web stream render process exited, falling back to canvas');
            this.fallbackStreamToCanvas('实时流渲染中断，已自动切换至截图画布模式');
          })
      }

      // Sibling 3: Subtle top connecting pill while cloud stream negotiates/loads (never blocks screenshot underneath)
      if ((this.connectingStream || (this.useStreamWebView && this.webLoading && !this.webReady)) &&
        !this.forceCanvasMode && !this.returning) {
        Stack({ alignContent: Alignment.Top }) {
          Row({ space: 8 }) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color(this.theme.brand)
            Text('正在连接实时流…')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textPrimary)
            Text('保持画布')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
              .onClick(() => {
                this.fallbackStreamToCanvas('');
              })
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .margin({ top: 10 })
          .backgroundColor(this.theme.topBarButtonBg)
          .borderRadius(NuonuoRadius.PILL)
          .border({ width: 0.75, color: this.theme.hairline })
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
    .layoutWeight(1)
    .clip(true)
    .hitTestBehavior(HitTestMode.BLOCK_HIERARCHY)
    .backgroundColor(this.theme.isDark ? '#0B0B0D' : '#EAEDF3')
  }

  @Builder
  private renderBottomDock() {
    Column({ space: 8 }) {
      if (!this.streamPainted && this.blockingKind === 'none') {
        // Row 1: Touch gesture mode selector + quick remote keys strip
        Scroll() {
          Row({ space: 6 }) {
            // Mode pills: 滚动 / 拖拽 / 平移
            Button('滚动')
              .type(ButtonType.Capsule)
              .height(28)
              .padding({ left: 10, right: 10 })
              .fontSize(this.theme.fs(11.5))
              .fontWeight(this.touchMode === 'scroll' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.touchMode === 'scroll' ? this.theme.brand : this.theme.textSecondary)
              .backgroundColor(this.touchMode === 'scroll' ? this.theme.brandSoft : this.theme.subtle)
              .border({
                width: 0.75,
                color: this.touchMode === 'scroll' ? this.theme.brandBorder : this.theme.hairline
              })
              .onClick(() => {
                this.touchMode = 'scroll';
              })

            Button('拖拽')
              .type(ButtonType.Capsule)
              .height(28)
              .padding({ left: 10, right: 10 })
              .fontSize(this.theme.fs(11.5))
              .fontWeight(this.touchMode === 'drag' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.touchMode === 'drag' ? this.theme.brand : this.theme.textSecondary)
              .backgroundColor(this.touchMode === 'drag' ? this.theme.brandSoft : this.theme.subtle)
              .border({
                width: 0.75,
                color: this.touchMode === 'drag' ? this.theme.brandBorder : this.theme.hairline
              })
              .onClick(() => {
                this.touchMode = 'drag';
              })

            Button('平移')
              .type(ButtonType.Capsule)
              .height(28)
              .padding({ left: 10, right: 10 })
              .fontSize(this.theme.fs(11.5))
              .fontWeight(this.touchMode === 'pan' ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.touchMode === 'pan' ? this.theme.brand : this.theme.textSecondary)
              .backgroundColor(this.touchMode === 'pan' ? this.theme.brandSoft : this.theme.subtle)
              .border({
                width: 0.75,
                color: this.touchMode === 'pan' ? this.theme.brandBorder : this.theme.hairline
              })
              .onClick(() => {
                this.touchMode = 'pan';
              })

            Row()
              .width(1)
              .height(16)
              .backgroundColor(this.theme.hairline)
              .margin({ left: 2, right: 2 })

            ForEach(QUICK_REMOTE_KEYS, (rk: QuickRemoteKey) => {
              Button(rk.label)
                .type(ButtonType.Capsule)
                .height(28)
                .padding({ left: 10, right: 10 })
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.subtle)
                .border({ width: 0.75, color: this.theme.hairline })
                .enabled(this.canSendCanvasKeyboardInput)
                .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                .onClick(() => {
                  this.sendAction({ type: 'key', key: rk.keyValue }, true).catch(() => {});
                })
            }, (rk: QuickRemoteKey) => rk.id)

            Button('全选')
              .type(ButtonType.Capsule)
              .height(28)
              .padding({ left: 10, right: 10 })
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .border({ width: 0.75, color: this.theme.hairline })
              .enabled(this.canSendCanvasKeyboardInput)
              .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
              .onClick(() => {
                this.sendSelectAllKey();
              })

            if (this.hasDesktop && this.computerId.length > 0 && this.forceCanvasMode) {
              Button(this.desktopStreamUrl.length > 0 && !BrowserHelper.isStreamExpired(this.desktopStreamExpiresAt)
                ? '实时流'
                : '重试实时流')
                .type(ButtonType.Capsule)
                .height(28)
                .padding({ left: 10, right: 10 })
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.brand)
                .backgroundColor(this.theme.brandSoft)
                .border({ width: 0.75, color: this.theme.brandBorder })
                .enabled(!this.returning && !this.returned)
                .onClick(() => {
                  this.switchToStreamMode();
                })
            }
          }
          .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')

        // Row 2: IME text composer + Native HarmonyOS zero-permission PasteButton
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            TextInput({ text: this.typeDraft, placeholder: '输入文字发送到网页…' })
              .layoutWeight(1)
              .height(36)
              .padding({ left: 0, right: 0 })
              .backgroundColor(Color.Transparent)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(13))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .enabled(!this.returning && !this.returned && this.blockingKind === 'none')
              .enterKeyType(EnterKeyType.Send)
              .keyboardAppearance(this.session.resolveKeyboardAppearance())
              .onChange((val: string) => {
                this.typeDraft = val;
              })
              .onSubmit(() => {
                this.sendTypedText().catch(() => {});
              })

            if (this.typeDraft.length > 0) {
              Stack({ alignContent: Alignment.Center }) {
                if (this.sendingText) {
                  LoadingProgress()
                    .width(14)
                    .height(14)
                    .color(this.theme.onBrand)
                } else {
                  LucideIcon({ name: 'arrow_up', iconSize: 15, tintColor: this.theme.onBrand })
                }
              }
              .width(28)
              .height(28)
              .borderRadius(14)
              .backgroundColor(this.canSendCanvasKeyboardInput ? this.theme.brand : this.theme.textTertiary)
              .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
              .accessibilityText('发送文字到网页')
              .onClick(() => {
                this.sendTypedText().catch(() => {});
              })
            }
          }
          .layoutWeight(1)
          .height(38)
          .padding({ left: 12, right: 6 })
          .backgroundColor(this.theme.subtle)
          .borderRadius(NuonuoRadius.PILL)
          .border({ width: 0.75, color: this.theme.hairline })
          .alignItems(VerticalAlign.Center)

          // Native HarmonyOS Security Component PasteButton (zero ACL clipboard permission prompts)
          PasteButton({
            icon: PasteIconStyle.LINES,
            text: PasteDescription.PASTE,
            buttonType: ButtonType.Capsule
          })
            .height(36)
            .fontSize(12)
            .iconSize(14)
            .fontColor(this.theme.isDark ? '#F4F4F5' : '#14151A')
            .iconColor(this.theme.isDark ? '#F4F4F5' : '#14151A')
            .backgroundColor(this.theme.isDark ? '#FF2C2D32' : '#FFE4E7EE')
            .padding({ left: 10, right: 12, top: 6, bottom: 6 })
            .onClick((_event: ClickEvent, result: PasteButtonOnClickResult, error?: BusinessError<void>) => {
              this.handlePasteButtonClick(result, error);
            })
        }
        .width('100%')
        .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD })
        .alignItems(VerticalAlign.Center)
      }

      // Row 3: Quiet status footer + retry / mode switch
      Row({ space: 8 }) {
        Circle()
          .width(6)
          .height(6)
          .fill((this.errorText.length > 0 || this.handoffState === 'failed')
            ? this.theme.warning
            : ((!this.returning && this.controlAcquired &&
              (this.streamPainted || this.isActiveFrameControllable))
              ? this.theme.success
              : this.theme.textTertiary))

        Text(this.errorText.length > 0 ? this.errorText : this.resolveStatusLine())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontColor(this.errorText.length > 0 ? this.theme.danger : this.theme.textTertiary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        if ((this.errorText.length > 0 || this.handoffState === 'failed' || this.hasFailedAction) &&
          this.blockingKind === 'none' && !this.returning) {
          Text('重试')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(this.theme.brandSoft)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.retryStreamOrCanvas();
            })
        }

        if (this.streamPainted && !this.returning) {
          Text('画布模式')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textSecondary)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.fallbackStreamToCanvas('');
            })
        }
      }
      .width('100%')
      .padding({ left: NuonuoSpace.MD, right: NuonuoSpace.MD })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({
      top: 8,
      bottom: this.winUtil.isKeyboardOpen ? 8 : Math.max(10, this.winUtil.bottomSafeAreaVp + 6)
    })
    .backgroundColor(this.theme.card)
    .border({ width: { top: 0.65 }, color: this.theme.hairline })
  }

  build() {
    HdsNavDestination() {
      Column() {
        this.renderTopBar();

        if (this.blockingKind !== 'none') {
          this.renderBlockingState();
        } else {
          this.renderStageContent();
        }

        if (this.blockingKind === 'none') {
          this.renderBottomDock();
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme.canvas)
    }
    .width('100%')
    .height('100%')
    .hideTitleBar(true)
    .backgroundColor(this.theme.canvas)
    .onShown(() => {
      this.pageActive = true;
    })
    .onHidden(() => {
      this.pageActive = false;
      this.cancelCanvasInteraction();
      this.clearPostActionKickTimer();
    })
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
