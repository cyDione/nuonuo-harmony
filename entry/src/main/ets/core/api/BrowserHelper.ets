import { BrowsersOverview, OpenPageItem } from './Models';

export interface ViewportCoord {
  x: number;
  y: number;
}

export interface ViewportBoxSize {
  width: number;
  height: number;
}

export interface PanOffset {
  x: number;
  y: number;
}

export type BrowserErrorKind = 'none' | 'permission' | 'expired' | 'unsupported' | 'auth' | 'decode' | 'transient';

export interface BrowserErrorInfo {
  kind: BrowserErrorKind;
  retryable: boolean;
  title: string;
  detail: string;
  status: number;
}

export type BrowserImageFormat = 'png' | 'jpeg' | 'webp' | 'gif' | 'bmp' | '';

export interface ImagePayloadCheck {
  valid: boolean;
  format: BrowserImageFormat;
  ext: string;
  reason: string;
}

export type StreamUrlKind = 'empty' | 'absolute_http' | 'relative_v1' | 'relative_root' | 'unsupported';

export interface StreamUrlClassification {
  kind: StreamUrlKind;
  normalized: string;
}

export interface ScreenshotFallbackTarget {
  sourceKind: string;
  browserKey: string;
  computerId: string;
  ticketId: string;
}

/**
 * Pure ArkTS utilities for Nuonuo remote browser control, URL normalization,
 * handoff target key resolution, image payload validation, error classification,
 * stream URL resolution, fallback target planning, and zoomed/panned touch-to-viewport
 * coordinate mapping.
 * Zero UI dependencies — fully covered by Hypium unit tests.
 */
export class BrowserHelper {
  public static readonly DEFAULT_VIEWPORT_W: number = 1280;
  public static readonly DEFAULT_VIEWPORT_H: number = 800;

  public static normalizeUrl(raw: string): string {
    const s: string = (raw ?? '').trim();
    if (s.length === 0) {
      return '';
    }
    if (/^[a-zA-Z][a-zA-Z\d+\-.]*:\/\//.test(s) || s.startsWith('about:')) {
      return s;
    }
    if (/^(localhost|\d{1,3}(\.\d{1,3}){3})(:\d+)?(\/|$)/i.test(s)) {
      return `http://${s}`;
    }
    return `https://${s}`;
  }

  public static displayUrl(rawUrl: string): string {
    const trimmed: string = (rawUrl ?? '').trim();
    if (trimmed.length === 0 || trimmed === 'about:blank') {
      return '';
    }
    return trimmed.replace(/^https?:\/\//i, '').replace(/\/$/, '');
  }

  public static domainOf(rawUrl: string): string {
    const trimmed: string = (rawUrl ?? '').trim();
    if (trimmed.length === 0 || trimmed === 'about:blank') {
      return '';
    }
    let rest: string = trimmed;
    const schemeIdx: number = rest.indexOf('://');
    if (schemeIdx >= 0) {
      rest = rest.substring(schemeIdx + 3);
    }
    const slashIdx: number = rest.indexOf('/');
    const queryIdx: number = rest.indexOf('?');
    const hashIdx: number = rest.indexOf('#');
    let endIdx: number = rest.length;
    if (slashIdx >= 0 && slashIdx < endIdx) {
      endIdx = slashIdx;
    }
    if (queryIdx >= 0 && queryIdx < endIdx) {
      endIdx = queryIdx;
    }
    if (hashIdx >= 0 && hashIdx < endIdx) {
      endIdx = hashIdx;
    }
    let authority: string = rest.substring(0, endIdx);
    const atIdx: number = authority.lastIndexOf('@');
    if (atIdx >= 0) {
      authority = authority.substring(atIdx + 1);
    }
    if (authority.startsWith('[')) {
      const closeBracket: number = authority.indexOf(']');
      if (closeBracket > 0) {
        authority = authority.substring(0, closeBracket + 1);
      }
    } else {
      const colonIdx: number = authority.indexOf(':');
      if (colonIdx >= 0) {
        authority = authority.substring(0, colonIdx);
      }
    }
    const cleanHost: string = authority.replace(/^www\./i, '').trim();
    return cleanHost.length > 0 ? cleanHost : trimmed;
  }

  public static cleanPageTitle(title: string, rawUrl: string): string {
    const t: string = (title ?? '').trim();
    if (t.length > 0) {
      return t;
    }
    const host: string = BrowserHelper.domainOf(rawUrl);
    if (host.length > 0) {
      return host;
    }
    return '新标签页';
  }

  public static isDesktopRootKey(key: string): boolean {
    return (key ?? '').endsWith(':desktop:root');
  }

  public static isCloudKey(key: string): boolean {
    return (key ?? '').startsWith('cloud:');
  }

  public static parseCloudComputerId(key: string): string {
    if (!BrowserHelper.isCloudKey(key)) {
      return '';
    }
    const parts: Array<string> = key.split(':');
    return parts.length >= 2 ? parts[1] : '';
  }

  public static buildCloudDesktopRootKey(computerId: string): string {
    return `cloud:${computerId}:desktop:root`;
  }

  /**
   * Selects `'paste'` for non-ASCII / multi-line text so CJK IME input works reliably
   * across both local Playwright (`keyboard.insertText`) and cloud X11 desktops (`xclip`).
   */
  public static resolveTextInputActionType(text: string): string {
    if (/[^\x20-\x7e]/.test(text)) {
      return 'paste';
    }
    return 'type';
  }

  /**
   * Resolves the target page key for a task-initiated NeedsYou browser handoff,
   * matching the public web client's task-to-page resolution order.
   */
  public static resolveHandoffTargetKey(ticketId: string, overview: BrowsersOverview | null): string {
    const pages: Array<OpenPageItem> = overview !== null && Array.isArray(overview.pages) ? overview.pages : [];
    const computer = overview !== null ? overview.computer : null;
    for (let i: number = 0; i < pages.length; i++) {
      const p: OpenPageItem = pages[i];
      if (p.kind === 'cloud' &&
        (p.tab === ticketId || p.key.endsWith(`:${ticketId}`) || p.browser === 'desktop')) {
        return p.key;
      }
    }
    for (let i: number = 0; i < pages.length; i++) {
      const p: OpenPageItem = pages[i];
      if (p.tab === ticketId || p.key === `local:${ticketId}` || p.key.endsWith(`:${ticketId}`)) {
        return p.key;
      }
    }
    if (computer !== null && computer.hasDesktop && computer.id.length > 0) {
      return `cloud:${computer.id}:desktop:browser`;
    }
    return `local:${ticketId}`;
  }

  /**
   * Detects raster image container format directly from leading magic bytes.
   */
  public static detectImageFormat(bytes: Uint8Array): BrowserImageFormat {
    const len: number = bytes.byteLength;
    if (len >= 8 &&
      bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47 &&
      bytes[4] === 0x0D && bytes[5] === 0x0A && bytes[6] === 0x1A && bytes[7] === 0x0A) {
      return 'png';
    }
    if (len >= 3 && bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) {
      return 'jpeg';
    }
    if (len >= 12 &&
      bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
      return 'webp';
    }
    if (len >= 6 &&
      bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x38 &&
      (bytes[4] === 0x37 || bytes[4] === 0x39) && bytes[5] === 0x61) {
      return 'gif';
    }
    if (len >= 2 && bytes[0] === 0x42 && bytes[1] === 0x4D) {
      return 'bmp';
    }
    return '';
  }

  /**
   * Validates that a downloaded screenshot ArrayBuffer contains a real supported raster image
   * rather than an empty body, JSON error envelope, or HTML fallback page.
   */
  public static validateImagePayload(buf: ArrayBuffer, contentType: string = ''): ImagePayloadCheck {
    if (buf.byteLength < 8) {
      return { valid: false, format: '', ext: '', reason: 'empty_payload' };
    }
    const bytes: Uint8Array = new Uint8Array(buf);
    const fmt: BrowserImageFormat = BrowserHelper.detectImageFormat(bytes);
    if (fmt.length > 0) {
      const ext: string = fmt === 'jpeg' ? 'jpg' : fmt;
      return { valid: true, format: fmt, ext: ext, reason: '' };
    }
    const ct: string = (contentType ?? '').trim().toLowerCase();
    if (ct.indexOf('application/json') >= 0 || ct.indexOf('text/') >= 0) {
      return { valid: false, format: '', ext: '', reason: 'non_image_payload' };
    }
    // Check leading non-whitespace ASCII byte for JSON (`{`/`[`) or HTML (`<`)
    let firstVisible: number = 0;
    const scanMax: number = Math.min(bytes.byteLength, 32);
    for (let i: number = 0; i < scanMax; i++) {
      const b: number = bytes[i];
      if (b !== 0x20 && b !== 0x09 && b !== 0x0A && b !== 0x0D) {
        firstVisible = b;
        break;
      }
    }
    if (firstVisible === 0x7B || firstVisible === 0x5B || firstVisible === 0x3C) {
      return { valid: false, format: '', ext: '', reason: 'non_image_payload' };
    }
    return { valid: false, format: '', ext: '', reason: 'unsupported_image_format' };
  }

  /**
   * Parses natural pixel dimensions directly from PNG/JPEG/WebP/GIF/BMP header bytes
   * so coordinate mapping always uses real captured frame dimensions even in file_uri mode.
   */
  public static readImageDimensions(buf: ArrayBuffer): ViewportBoxSize | null {
    const len: number = buf.byteLength;
    if (len < 10) {
      return null;
    }
    const bytes: Uint8Array = new Uint8Array(buf);
    const fmt: BrowserImageFormat = BrowserHelper.detectImageFormat(bytes);
    if (fmt === 'png') {
      if (len >= 24 && bytes[12] === 0x49 && bytes[13] === 0x48 && bytes[14] === 0x44 && bytes[15] === 0x52) {
        const w: number = bytes[16] * 16777216 + ((bytes[17] << 16) | (bytes[18] << 8) | bytes[19]);
        const h: number = bytes[20] * 16777216 + ((bytes[21] << 16) | (bytes[22] << 8) | bytes[23]);
        return (w > 0 && h > 0) ? { width: w, height: h } : null;
      }
      return null;
    }
    if (fmt === 'gif') {
      const w: number = bytes[6] | (bytes[7] << 8);
      const h: number = bytes[8] | (bytes[9] << 8);
      return (w > 0 && h > 0) ? { width: w, height: h } : null;
    }
    if (fmt === 'bmp') {
      if (len >= 26) {
        const w: number = Math.abs(bytes[18] | (bytes[19] << 8) | (bytes[20] << 16) | (bytes[21] << 24));
        const h: number = Math.abs(bytes[22] | (bytes[23] << 8) | (bytes[24] << 16) | (bytes[25] << 24));
        return (w > 0 && h > 0) ? { width: w, height: h } : null;
      }
      return null;
    }
    if (fmt === 'webp') {
      if (len >= 30 && bytes[12] === 0x56 && bytes[13] === 0x50 && bytes[14] === 0x38) {
        if (bytes[15] === 0x58) {
          // VP8X
          const w: number = 1 + (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16));
          const h: number = 1 + (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16));
          return (w > 0 && h > 0) ? { width: w, height: h } : null;
        }
        if (bytes[15] === 0x20 && bytes[23] === 0x9D && bytes[24] === 0x01 && bytes[25] === 0x2A) {
          // VP8 lossy
          const w: number = (bytes[26] | (bytes[27] << 8)) & 0x3FFF;
          const h: number = (bytes[28] | (bytes[29] << 8)) & 0x3FFF;
          return (w > 0 && h > 0) ? { width: w, height: h } : null;
        }
      }
      if (len >= 25 && bytes[12] === 0x56 && bytes[13] === 0x50 && bytes[14] === 0x38 && bytes[15] === 0x4C &&
        bytes[20] === 0x2F) {
        // VP8L lossless
        const b0: number = bytes[21];
        const b1: number = bytes[22];
        const b2: number = bytes[23];
        const b3: number = bytes[24];
        const w: number = 1 + (b0 | ((b1 & 0x3F) << 8));
        const h: number = 1 + (((b1 & 0xC0) >> 6) | (b2 << 2) | ((b3 & 0x0F) << 10));
        return (w > 0 && h > 0) ? { width: w, height: h } : null;
      }
      return null;
    }
    if (fmt === 'jpeg') {
      let pos: number = 2;
      while (pos + 1 < len) {
        if (bytes[pos] !== 0xFF) {
          pos += 1;
          continue;
        }
        while (pos < len && bytes[pos] === 0xFF) {
          pos += 1;
        }
        if (pos >= len) {
          break;
        }
        const marker: number = bytes[pos];
        pos += 1;
        if (marker === 0xD9 || marker === 0xDA) {
          break;
        }
        if (marker === 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
          continue;
        }
        if (pos + 1 >= len) {
          break;
        }
        const segLen: number = (bytes[pos] << 8) | bytes[pos + 1];
        if (segLen < 2 || pos + segLen > len) {
          break;
        }
        const isSof: boolean = (marker >= 0xC0 && marker <= 0xC3) ||
          (marker >= 0xC5 && marker <= 0xC7) ||
          (marker >= 0xC9 && marker <= 0xCB) ||
          (marker >= 0xCD && marker <= 0xCF);
        if (isSof && segLen >= 7) {
          const h: number = (bytes[pos + 3] << 8) | bytes[pos + 4];
          const w: number = (bytes[pos + 5] << 8) | bytes[pos + 6];
          return (w > 0 && h > 0) ? { width: w, height: h } : null;
        }
        pos += segLen;
      }
    }
    return null;
  }

  /**
   * Resolves the `/v1/browsers/input` mode that matches the actual displayed screenshot surface:
   * `'desktop'` when the frame comes from cloud desktop screenshot or a desktop root key,
   * `'page'` for regular browser page frames.
   */
  public static resolveInputMode(activeKey: string, frameSourceKind: string): string {
    if (frameSourceKind === 'desktop' || BrowserHelper.isDesktopRootKey(activeKey)) {
      return 'desktop';
    }
    return 'page';
  }

  /**
   * Verifies that the currently displayed screenshot frame source matches the control target `activeKey`:
   * - Historical `ticket_step` frames are strictly read-only.
   * - `browser` frames require exact `browserKey === activeKey`.
   * - `desktop` frames require a cloud `activeKey` targeting the same `computerId`.
   * - `ticket_live` fallback frames are controllable only when `activeKey === local:<ticketId>`;
   *   otherwise they stay read-only display fallbacks.
   */
  public static isCanvasFrameControllable(
    activeKey: string,
    frameSourceKind: string,
    frameBrowserKey: string,
    frameComputerId: string,
    frameTicketId: string
  ): boolean {
    const cleanKey: string = (activeKey ?? '').trim();
    if (cleanKey.length === 0) {
      return false;
    }
    if (frameSourceKind === 'browser') {
      return (frameBrowserKey ?? '').trim() === cleanKey;
    }
    if (frameSourceKind === 'desktop') {
      if (!BrowserHelper.isCloudKey(cleanKey)) {
        return false;
      }
      const keyComp: string = BrowserHelper.parseCloudComputerId(cleanKey);
      const frameComp: string = (frameComputerId ?? '').trim();
      return keyComp.length > 0 && keyComp === frameComp;
    }
    if (frameSourceKind === 'ticket_live') {
      const cleanTicket: string = (frameTicketId ?? '').trim();
      return cleanTicket.length > 0 && cleanKey === `local:${cleanTicket}`;
    }
    return false;
  }

  /**
   * Classifies HTTP / API / image decoding failures into user-actionable degradation states.
   */
  public static classifyBrowserError(status: number, code: string = '', message: string = ''): BrowserErrorInfo {
    const normCode: string = (code ?? '').trim().toLowerCase();
    const cleanMsg: string = (message ?? '').trim();

    if (status === 401 || normCode === 'missing_refresh' || normCode === 'unconfigured' || normCode === 'unauthorized') {
      return {
        kind: 'auth',
        retryable: false,
        title: '登录会话已失效',
        detail: cleanMsg.length > 0 ? cleanMsg : '请重新配对或登录服务端后再试',
        status: status
      };
    }
    if (status === 403 || normCode === 'forbidden' || normCode === 'scope_required' || normCode === 'admin_required') {
      return {
        kind: 'permission',
        retryable: false,
        title: '当前设备暂无浏览器控制权限',
        detail: '请使用管理员配对码（nuonuo pair --admin）重新连接后再接管浏览器',
        status: status
      };
    }
    if (status === 501 || normCode === 'not_supported' || normCode === 'unsupported' ||
      normCode === 'browser_unavailable' || normCode === 'unavailable') {
      return {
        kind: 'unsupported',
        retryable: false,
        title: '服务端暂不支持浏览器接管',
        detail: cleanMsg.length > 0 ? cleanMsg : '当前服务端未启用浏览器或云电脑能力',
        status: status
      };
    }
    if (status === 404 || status === 410 || normCode === 'not_found' || normCode === 'page_closed' ||
      normCode === 'expired' || normCode === 'gone') {
      return {
        kind: 'expired',
        retryable: true,
        title: '页面已关闭或会话已过期',
        detail: cleanMsg.length > 0 ? cleanMsg : '远端页面可能已关闭，可重试或重新打开页面',
        status: status
      };
    }
    if (normCode === 'decode_failed' || normCode === 'empty_payload' ||
      normCode === 'non_image_payload' || normCode === 'unsupported_image_format' ||
      normCode === 'render_error') {
      return {
        kind: 'decode',
        retryable: true,
        title: '画面数据暂时无法显示',
        detail: cleanMsg.length > 0 ? cleanMsg : '远端截图尚未就绪或解码受限，点击重试',
        status: status
      };
    }
    return {
      kind: 'transient',
      retryable: true,
      title: '无法加载远端画面',
      detail: cleanMsg.length > 0 ? cleanMsg : '连接中断或服务端响应超时，请点击重试',
      status: status
    };
  }

  /**
   * Classifies a cloud desktop stream URL returned by POST /v1/computers/:id/desktop
   * so relative `/v1/*` paths can safely acquire a short-lived resource ticket without
   * ever leaking long-lived tokens, while rejecting non-HTTP(S) schemes.
   */
  public static classifyStreamUrl(rawUrl: string | null | undefined): StreamUrlClassification {
    const s: string = (rawUrl ?? '').trim();
    if (s.length === 0) {
      return { kind: 'empty', normalized: '' };
    }
    if (/[\r\n\u0000-\u001f]/.test(s)) {
      return { kind: 'unsupported', normalized: '' };
    }
    if (/^https?:\/\/[^/\s]+/i.test(s)) {
      return { kind: 'absolute_http', normalized: s };
    }
    if (s.startsWith('/v1/')) {
      return { kind: 'relative_v1', normalized: s };
    }
    if (s.startsWith('/') && !s.startsWith('//')) {
      return { kind: 'relative_root', normalized: s };
    }
    return { kind: 'unsupported', normalized: '' };
  }

  /**
   * Checks whether a cloud desktop stream expiry timestamp (ISO string or numeric epoch)
   * has expired or is within `marginMs` of expiring.
   */
  public static isStreamExpired(
    expiresAt: string | undefined,
    nowMs: number = Date.now(),
    marginMs: number = 15000
  ): boolean {
    const raw: string = (expiresAt ?? '').trim();
    if (raw.length === 0) {
      return false;
    }
    let expMs: number = NaN;
    if (/^\d+$/.test(raw)) {
      const n: number = Number(raw);
      expMs = n < 100000000000 ? n * 1000 : n;
    } else {
      expMs = Date.parse(raw);
    }
    if (!Number.isFinite(expMs) || expMs <= 0) {
      return false;
    }
    return expMs - Math.max(0, marginMs) <= nowMs;
  }

  /**
   * Computes capped polling backoff delay after consecutive frame fetch/decode failures.
   */
  public static computeRetryDelayMs(baseIntervalMs: number, consecutiveFailures: number): number {
    const base: number = Math.max(400, baseIntervalMs);
    if (consecutiveFailures <= 0) {
      return base;
    }
    const factor: number = Math.pow(1.8, Math.min(5, consecutiveFailures));
    return Math.min(10000, Math.round(Math.max(base, 900) * factor));
  }

  /**
   * Builds an ordered list of screenshot endpoints to try when fetching a live frame:
   * - Cloud browser pages fall back to cloud desktop screenshot if `/v1/browsers/screenshot` fails.
   * - Task-initiated local pages fall back to `/v1/browser/:ticketId/screenshot` if key lookup fails.
   * - Cloud desktop root falls back to browser screenshot only when a non-root browserKey exists.
   */
  public static resolveScreenshotFallbackChain(
    primaryKind: string,
    browserKey: string,
    computerId: string,
    ticketId: string
  ): Array<ScreenshotFallbackTarget> {
    const chain: Array<ScreenshotFallbackTarget> = [];
    const cleanKey: string = (browserKey ?? '').trim();
    const cleanComp: string = (computerId ?? '').trim().length > 0
      ? (computerId ?? '').trim()
      : BrowserHelper.parseCloudComputerId(cleanKey);
    const cleanTicket: string = (ticketId ?? '').trim();

    if (primaryKind === 'desktop') {
      if (cleanComp.length > 0) {
        chain.push({
          sourceKind: 'desktop',
          browserKey: cleanKey,
          computerId: cleanComp,
          ticketId: cleanTicket
        });
      }
      if (cleanKey.length > 0 && !BrowserHelper.isDesktopRootKey(cleanKey)) {
        chain.push({
          sourceKind: 'browser',
          browserKey: cleanKey,
          computerId: cleanComp,
          ticketId: cleanTicket
        });
      }
      return chain;
    }

    if (primaryKind === 'ticket_live' || primaryKind === 'ticket_step') {
      if (cleanTicket.length > 0) {
        chain.push({
          sourceKind: primaryKind,
          browserKey: cleanKey,
          computerId: cleanComp,
          ticketId: cleanTicket
        });
      }
      return chain;
    }

    // Default: 'browser'
    if (cleanKey.length > 0) {
      chain.push({
        sourceKind: 'browser',
        browserKey: cleanKey,
        computerId: cleanComp,
        ticketId: cleanTicket
      });
    }
    if (BrowserHelper.isCloudKey(cleanKey) && cleanComp.length > 0) {
      chain.push({
        sourceKind: 'desktop',
        browserKey: cleanKey,
        computerId: cleanComp,
        ticketId: cleanTicket
      });
    }
    if (cleanTicket.length > 0) {
      chain.push({
        sourceKind: 'ticket_live',
        browserKey: cleanKey,
        computerId: cleanComp,
        ticketId: cleanTicket
      });
    }
    return chain;
  }

  /**
   * Computes the maximum contained aspect-preserving viewport size inside a stage rectangle.
   */
  public static computeContainedSize(
    stageW: number,
    stageH: number,
    viewportW: number = BrowserHelper.DEFAULT_VIEWPORT_W,
    viewportH: number = BrowserHelper.DEFAULT_VIEWPORT_H
  ): ViewportBoxSize {
    const sw: number = Math.max(1, stageW);
    const sh: number = Math.max(1, stageH);
    const vw: number = viewportW > 0 ? viewportW : BrowserHelper.DEFAULT_VIEWPORT_W;
    const vh: number = viewportH > 0 ? viewportH : BrowserHelper.DEFAULT_VIEWPORT_H;
    const aspect: number = vw / vh;
    let w: number = sw;
    let h: number = w / aspect;
    if (h > sh) {
      h = sh;
      w = h * aspect;
    }
    return { width: w, height: h };
  }

  /**
   * Clamps pan offsets so a zoomed viewport stays within reachable bounds of its stage.
   */
  public static clampPanOffset(
    offsetX: number,
    offsetY: number,
    stageW: number,
    stageH: number,
    baseW: number,
    baseH: number,
    scale: number
  ): PanOffset {
    const safeScale: number = Math.max(1, scale);
    const maxX: number = Math.max(0, (baseW * safeScale - stageW) / 2);
    const maxY: number = Math.max(0, (baseH * safeScale - stageH) / 2);
    return {
      x: Math.max(-maxX, Math.min(maxX, offsetX)),
      y: Math.max(-maxY, Math.min(maxY, offsetY))
    };
  }

  /**
   * Maps a touch coordinate `(localX, localY)` inside the stage container back to remote browser
   * pixel coordinates `[0..viewportW - 1, 0..viewportH - 1]`, accounting for letterbox centering,
   * pinch zoom (`scale`), and pan (`offsetX`, `offsetY`).
   */
  public static mapTouchToViewport(
    localX: number,
    localY: number,
    stageW: number,
    stageH: number,
    scale: number = 1,
    offsetX: number = 0,
    offsetY: number = 0,
    viewportW: number = BrowserHelper.DEFAULT_VIEWPORT_W,
    viewportH: number = BrowserHelper.DEFAULT_VIEWPORT_H
  ): ViewportCoord {
    const vw: number = viewportW > 0 ? Math.floor(viewportW) : BrowserHelper.DEFAULT_VIEWPORT_W;
    const vh: number = viewportH > 0 ? Math.floor(viewportH) : BrowserHelper.DEFAULT_VIEWPORT_H;
    const maxX: number = Math.max(0, vw - 1);
    const maxY: number = Math.max(0, vh - 1);
    const safeScale: number = Math.max(0.5, scale);
    const fitted: ViewportBoxSize = BrowserHelper.computeContainedSize(stageW, stageH, vw, vh);
    const imgW: number = Math.max(1, fitted.width * safeScale);
    const imgH: number = Math.max(1, fitted.height * safeScale);
    const imgLeft: number = stageW / 2 + offsetX - imgW / 2;
    const imgTop: number = stageH / 2 + offsetY - imgH / 2;
    const rawX: number = Math.round(((localX - imgLeft) / imgW) * vw);
    const rawY: number = Math.round(((localY - imgTop) / imgH) * vh);
    return {
      x: Math.max(0, Math.min(maxX, rawX)),
      y: Math.max(0, Math.min(maxY, rawY))
    };
  }

  /**
   * Maps a touch coordinate `(localX, localY)` to remote pixel coordinates `[0..vw - 1, 0..vh - 1]`
   * only when the point lands inside the rendered screenshot frame; returns `null` for clicks
   * inside the surrounding letterbox bars so they never mis-click remote viewport edges.
   */
  public static mapTouchToViewportHit(
    localX: number,
    localY: number,
    stageW: number,
    stageH: number,
    scale: number = 1,
    offsetX: number = 0,
    offsetY: number = 0,
    viewportW: number = BrowserHelper.DEFAULT_VIEWPORT_W,
    viewportH: number = BrowserHelper.DEFAULT_VIEWPORT_H
  ): ViewportCoord | null {
    if (!Number.isFinite(localX) || !Number.isFinite(localY) ||
      !Number.isFinite(stageW) || !Number.isFinite(stageH) ||
      stageW <= 0 || stageH <= 0) {
      return null;
    }
    const vw: number = viewportW > 0 ? Math.floor(viewportW) : BrowserHelper.DEFAULT_VIEWPORT_W;
    const vh: number = viewportH > 0 ? Math.floor(viewportH) : BrowserHelper.DEFAULT_VIEWPORT_H;
    const safeScale: number = Math.max(0.5, scale);
    const fitted: ViewportBoxSize = BrowserHelper.computeContainedSize(stageW, stageH, vw, vh);
    const imgW: number = Math.max(1, fitted.width * safeScale);
    const imgH: number = Math.max(1, fitted.height * safeScale);
    const imgLeft: number = stageW / 2 + offsetX - imgW / 2;
    const imgTop: number = stageH / 2 + offsetY - imgH / 2;
    if (localX < imgLeft || localX > imgLeft + imgW || localY < imgTop || localY > imgTop + imgH) {
      return null;
    }
    return BrowserHelper.mapTouchToViewport(localX, localY, stageW, stageH, scale, offsetX, offsetY, vw, vh);
  }
}
