import { describe, expect, it } from '@ohos/hypium';
import {
  BrowserErrorInfo,
  BrowserHelper,
  ImagePayloadCheck,
  PanOffset,
  ScreenshotFallbackTarget,
  StreamUrlClassification,
  ViewportBoxSize,
  ViewportCoord
} from '../../../main/ets/core/api/BrowserHelper';
import { BrowsersOverview } from '../../../main/ets/core/api/Models';

function bufferFromBytes(bytes: Array<number>): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(bytes.length);
  new Uint8Array(buffer).set(bytes);
  return buffer;
}

export default function browserHelperTest(): void {
  describe('BrowserHelper', () => {
    it('normalizes URLs for domains, localhost, IPv4, schemes, and blank pages', 0, () => {
      expect(BrowserHelper.normalizeUrl('')).assertEqual('');
      expect(BrowserHelper.normalizeUrl('   ')).assertEqual('');
      expect(BrowserHelper.normalizeUrl('about:blank')).assertEqual('about:blank');
      expect(BrowserHelper.normalizeUrl('https://github.com/cyDione')).assertEqual('https://github.com/cyDione');
      expect(BrowserHelper.normalizeUrl('http://10.0.0.1:8080/a')).assertEqual('http://10.0.0.1:8080/a');
      expect(BrowserHelper.normalizeUrl('localhost:7420')).assertEqual('http://localhost:7420');
      expect(BrowserHelper.normalizeUrl('192.168.1.10:3000/login')).assertEqual('http://192.168.1.10:3000/login');
      expect(BrowserHelper.normalizeUrl('example.org/dashboard')).assertEqual('https://example.org/dashboard');
    });

    it('extracts clean displayUrl, domainOf, and cleanPageTitle', 0, () => {
      expect(BrowserHelper.displayUrl('about:blank')).assertEqual('');
      expect(BrowserHelper.displayUrl('https://example.com/')).assertEqual('example.com');
      expect(BrowserHelper.displayUrl('http://localhost:3000/app/')).assertEqual('localhost:3000/app');

      expect(BrowserHelper.domainOf('https://www.github.com/cyDione/nuonuo?tab=1#top')).assertEqual('github.com');
      expect(BrowserHelper.domainOf('http://192.168.1.10:7420/v1')).assertEqual('192.168.1.10');
      expect(BrowserHelper.domainOf('about:blank')).assertEqual('');

      expect(BrowserHelper.cleanPageTitle('登录后台', 'https://example.com')).assertEqual('登录后台');
      expect(BrowserHelper.cleanPageTitle('  ', 'https://www.example.org/login')).assertEqual('example.org');
      expect(BrowserHelper.cleanPageTitle('', 'about:blank')).assertEqual('新标签页');
    });

    it('parses cloud keys and resolves task handoff target precedence', 0, () => {
      expect(BrowserHelper.isCloudKey('cloud:instabox:desktop:browser')).assertTrue();
      expect(BrowserHelper.isCloudKey('local:tkt_1')).assertFalse();
      expect(BrowserHelper.parseCloudComputerId('cloud:instabox:desktop:root')).assertEqual('instabox');
      expect(BrowserHelper.parseCloudComputerId('local:main')).assertEqual('');
      expect(BrowserHelper.isDesktopRootKey('cloud:instabox:desktop:root')).assertTrue();
      expect(BrowserHelper.isDesktopRootKey('cloud:instabox:desktop:browser')).assertFalse();
      expect(BrowserHelper.buildCloudDesktopRootKey('box1')).assertEqual('cloud:box1:desktop:root');

      const cloudOverview: BrowsersOverview = {
        available: true,
        computer: { id: 'instabox', title: 'Instabox', state: 'ready', hasDesktop: true },
        pages: [
          {
            key: 'local:tkt_42',
            kind: 'local',
            browser: 'local',
            tab: 'tkt_42',
            title: 'Local',
            url: 'https://local.test',
            handoff: false,
            hasDesktop: false
          },
          {
            key: 'cloud:instabox:desktop:browser',
            kind: 'cloud',
            computerId: 'instabox',
            browser: 'desktop',
            tab: 'browser',
            title: 'Cloud',
            url: 'https://cloud.test',
            handoff: false,
            hasDesktop: true
          }
        ]
      };
      // Cloud desktop browser takes precedence over local page
      expect(BrowserHelper.resolveHandoffTargetKey('tkt_42', cloudOverview))
        .assertEqual('cloud:instabox:desktop:browser');

      const emptyCloudOverview: BrowsersOverview = {
        available: true,
        computer: { id: 'instabox', title: 'Instabox', state: 'ready', hasDesktop: true },
        pages: []
      };
      expect(BrowserHelper.resolveHandoffTargetKey('tkt_99', emptyCloudOverview))
        .assertEqual('cloud:instabox:desktop:browser');

      expect(BrowserHelper.resolveHandoffTargetKey('tkt_99', null))
        .assertEqual('local:tkt_99');
    });

    it('maps letterboxed, zoomed, and panned touch coordinates accurately to remote pixels', 0, () => {
      // Portrait phone stage 360x640 holding 1280x800 (16:10) -> fitted 360x225 centered at y = 207.5..432.5
      const fitted: ViewportBoxSize = BrowserHelper.computeContainedSize(360, 640, 1280, 800);
      expect(fitted.width).assertEqual(360);
      expect(fitted.height).assertEqual(225);

      const center1x: ViewportCoord = BrowserHelper.mapTouchToViewport(180, 320, 360, 640, 1, 0, 0, 1280, 800);
      expect(center1x.x).assertEqual(640);
      expect(center1x.y).assertEqual(400);

      // Top-left of fitted box (0, 207.5) -> (0, 0)
      const topLeft: ViewportCoord = BrowserHelper.mapTouchToViewport(0, 207.5, 360, 640, 1, 0, 0, 1280, 800);
      expect(topLeft.x).assertEqual(0);
      expect(topLeft.y).assertEqual(0);

      // Bottom-right of fitted box (360, 432.5) -> clamped to [0..w-1, 0..h-1] = (1279, 799)
      const bottomRight: ViewportCoord = BrowserHelper.mapTouchToViewport(360, 432.5, 360, 640, 1, 0, 0, 1280, 800);
      expect(bottomRight.x).assertEqual(1279);
      expect(bottomRight.y).assertEqual(799);

      // Actual captured frame dimensions (e.g. 1920x1080) clamp to [0..1919, 0..1079]
      const hdBottomRight: ViewportCoord = BrowserHelper.mapTouchToViewport(500, 900, 360, 640, 1, 0, 0, 1920, 1080);
      expect(hdBottomRight.x).assertEqual(1919);
      expect(hdBottomRight.y).assertEqual(1079);

      // Letterbox clicks outside rendered frame return null instead of mis-clicking viewport edges
      expect(BrowserHelper.mapTouchToViewportHit(180, 100, 360, 640, 1, 0, 0, 1280, 800)).assertNull();
      expect(BrowserHelper.mapTouchToViewportHit(180, 500, 360, 640, 1, 0, 0, 1280, 800)).assertNull();
      expect(BrowserHelper.mapTouchToViewportHit(-5, 320, 360, 640, 1, 0, 0, 1280, 800)).assertNull();

      // Landscape stage 800x400 holding 1280x800 (16:10) -> fitted 640x400 centered at x = 80..720
      expect(BrowserHelper.mapTouchToViewportHit(40, 200, 800, 400, 1, 0, 0, 1280, 800)).assertNull();
      expect(BrowserHelper.mapTouchToViewportHit(760, 200, 800, 400, 1, 0, 0, 1280, 800)).assertNull();
      const insideLandscape: ViewportCoord | null = BrowserHelper.mapTouchToViewportHit(400, 200, 800, 400, 1, 0, 0, 1280, 800);
      expect(insideLandscape !== null).assertTrue();
      if (insideLandscape !== null) {
        expect(insideLandscape.x).assertEqual(640);
        expect(insideLandscape.y).assertEqual(400);
      }

      // 2x zoom panned right by +90vp: imgW = 720, imgLeft = 180 + 90 - 360 = -90 -> stage center x=180 maps to 270/720*1280 = 480
      const zoomed: ViewportCoord = BrowserHelper.mapTouchToViewport(180, 320, 360, 640, 2, 90, 0, 1280, 800);
      expect(zoomed.x).assertEqual(480);
      expect(zoomed.y).assertEqual(400);
      const zoomedHit: ViewportCoord | null = BrowserHelper.mapTouchToViewportHit(180, 320, 360, 640, 2, 90, 0, 1280, 800);
      expect(zoomedHit !== null).assertTrue();
      if (zoomedHit !== null) {
        expect(zoomedHit.x).assertEqual(480);
        expect(zoomedHit.y).assertEqual(400);
      }

      // Clamping pan offset keeps viewport reachable
      const clamped: PanOffset = BrowserHelper.clampPanOffset(999, -999, 360, 640, 360, 225, 2);
      expect(clamped.x).assertEqual(180);
      expect(clamped.y).assertEqual(0);
    });

    it('routes non-ASCII and multiline text through paste action for CJK compatibility', 0, () => {
      expect(BrowserHelper.resolveTextInputActionType('hello@example.com')).assertEqual('type');
      expect(BrowserHelper.resolveTextInputActionType('你好糯糯')).assertEqual('paste');
      expect(BrowserHelper.resolveTextInputActionType('line1\nline2')).assertEqual('paste');
    });

    it('keeps a task on its own page when a different local tab is in handoff', 0, () => {
      const activeHandoffOverview: BrowsersOverview = {
        available: true,
        computer: null,
        pages: [
          {
            key: 'local:idle_tab',
            kind: 'local',
            browser: 'local',
            tab: 'idle_tab',
            title: 'Idle',
            url: 'https://idle.test',
            handoff: false,
            hasDesktop: false
          },
          {
            key: 'local:session_live',
            kind: 'local',
            browser: 'local',
            tab: 'session_live',
            title: 'Login',
            url: 'https://login.test',
            handoff: true,
            hasDesktop: false
          }
        ]
      };
      expect(BrowserHelper.resolveHandoffTargetKey('tkt_other', activeHandoffOverview))
        .assertEqual('local:tkt_other');
      expect(BrowserHelper.resolveHandoffTargetKey('session_live', activeHandoffOverview))
        .assertEqual('local:session_live');
    });

    it('validates raster image magic bytes and rejects empty/JSON/HTML payloads', 0, () => {
      const pngBytes: ArrayBuffer = bufferFromBytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00]);
      const pngCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(pngBytes, 'image/png');
      expect(pngCheck.valid).assertTrue();
      expect(pngCheck.format).assertEqual('png');
      expect(pngCheck.ext).assertEqual('png');

      const jpegBytes: ArrayBuffer = bufferFromBytes([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46]);
      const jpegCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(jpegBytes, 'application/octet-stream');
      expect(jpegCheck.valid).assertTrue();
      expect(jpegCheck.format).assertEqual('jpeg');
      expect(jpegCheck.ext).assertEqual('jpg');

      const webpBytes: ArrayBuffer = bufferFromBytes([
        0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00, 0x57, 0x45, 0x42, 0x50
      ]);
      const webpCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(webpBytes, 'image/webp');
      expect(webpCheck.valid).assertTrue();
      expect(webpCheck.format).assertEqual('webp');
      expect(webpCheck.ext).assertEqual('webp');

      const emptyCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(new ArrayBuffer(0), 'image/png');
      expect(emptyCheck.valid).assertFalse();
      expect(emptyCheck.reason).assertEqual('empty_payload');

      const jsonBytes: ArrayBuffer = bufferFromBytes([
        0x7B, 0x22, 0x65, 0x72, 0x72, 0x6F, 0x72, 0x22, 0x3A, 0x7B, 0x7D, 0x7D
      ]);
      const jsonCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(jsonBytes, 'application/json');
      expect(jsonCheck.valid).assertFalse();
      expect(jsonCheck.reason).assertEqual('non_image_payload');

      const htmlBytes: ArrayBuffer = bufferFromBytes([
        0x3C, 0x21, 0x44, 0x4F, 0x43, 0x54, 0x59, 0x50, 0x45, 0x3E
      ]);
      const htmlCheck: ImagePayloadCheck = BrowserHelper.validateImagePayload(htmlBytes, '');
      expect(htmlCheck.valid).assertFalse();
      expect(htmlCheck.reason).assertEqual('non_image_payload');
    });

    it('classifies permission, auth, unsupported, expired, decode, and transient errors accurately', 0, () => {
      const perm: BrowserErrorInfo = BrowserHelper.classifyBrowserError(403, 'forbidden', '');
      expect(perm.kind).assertEqual('permission');
      expect(perm.retryable).assertFalse();

      const auth: BrowserErrorInfo = BrowserHelper.classifyBrowserError(401, 'unauthorized', '');
      expect(auth.kind).assertEqual('auth');
      expect(auth.retryable).assertFalse();

      const unsup: BrowserErrorInfo = BrowserHelper.classifyBrowserError(501, 'browser_unavailable', '');
      expect(unsup.kind).assertEqual('unsupported');
      expect(unsup.retryable).assertFalse();

      const expired: BrowserErrorInfo = BrowserHelper.classifyBrowserError(404, 'not_found', '');
      expect(expired.kind).assertEqual('expired');
      expect(expired.retryable).assertTrue();

      const decodeErr: BrowserErrorInfo = BrowserHelper.classifyBrowserError(200, 'non_image_payload', '');
      expect(decodeErr.kind).assertEqual('decode');
      expect(decodeErr.retryable).assertTrue();

      const netErr: BrowserErrorInfo = BrowserHelper.classifyBrowserError(0, 'network', '连接超时');
      expect(netErr.kind).assertEqual('transient');
      expect(netErr.retryable).assertTrue();
      expect(netErr.detail).assertEqual('连接超时');
    });

    it('classifies cloud desktop stream URLs and checks stream expiry safely', 0, () => {
      const abs: StreamUrlClassification = BrowserHelper.classifyStreamUrl('https://desktop.example.com/vnc?autoconnect=1');
      expect(abs.kind).assertEqual('absolute_http');
      expect(abs.normalized).assertEqual('https://desktop.example.com/vnc?autoconnect=1');

      const relV1: StreamUrlClassification = BrowserHelper.classifyStreamUrl('/v1/computers/box1/desktop/view');
      expect(relV1.kind).assertEqual('relative_v1');

      const relRoot: StreamUrlClassification = BrowserHelper.classifyStreamUrl('/vnc/index.html');
      expect(relRoot.kind).assertEqual('relative_root');

      const protoRel: StreamUrlClassification = BrowserHelper.classifyStreamUrl('//evil.example/vnc');
      expect(protoRel.kind).assertEqual('unsupported');

      const jsUrl: StreamUrlClassification = BrowserHelper.classifyStreamUrl('javascript:alert(1)');
      expect(jsUrl.kind).assertEqual('unsupported');

      const wsUrl: StreamUrlClassification = BrowserHelper.classifyStreamUrl('wss://desktop.example.com/ws');
      expect(wsUrl.kind).assertEqual('unsupported');

      const nowMs: number = 1700000000000;
      expect(BrowserHelper.isStreamExpired(undefined, nowMs)).assertFalse();
      expect(BrowserHelper.isStreamExpired(new Date(nowMs + 60000).toISOString(), nowMs, 15000)).assertFalse();
      expect(BrowserHelper.isStreamExpired(new Date(nowMs + 5000).toISOString(), nowMs, 15000)).assertTrue();
      expect(BrowserHelper.isStreamExpired(String(Math.floor((nowMs - 5000) / 1000)), nowMs, 15000)).assertTrue();
    });

    it('plans ordered screenshot fallback chains and capped retry backoff', 0, () => {
      const cloudChain: Array<ScreenshotFallbackTarget> = BrowserHelper.resolveScreenshotFallbackChain(
        'browser',
        'cloud:instabox:desktop:browser',
        '',
        'tkt_42'
      );
      expect(cloudChain.length).assertEqual(3);
      expect(cloudChain[0].sourceKind).assertEqual('browser');
      expect(cloudChain[1].sourceKind).assertEqual('desktop');
      expect(cloudChain[1].computerId).assertEqual('instabox');
      expect(cloudChain[2].sourceKind).assertEqual('ticket_live');
      expect(cloudChain[2].ticketId).assertEqual('tkt_42');

      const desktopRootChain: Array<ScreenshotFallbackTarget> = BrowserHelper.resolveScreenshotFallbackChain(
        'desktop',
        'cloud:instabox:desktop:root',
        'instabox',
        ''
      );
      expect(desktopRootChain.length).assertEqual(1);
      expect(desktopRootChain[0].sourceKind).assertEqual('desktop');

      const localChain: Array<ScreenshotFallbackTarget> = BrowserHelper.resolveScreenshotFallbackChain(
        'browser',
        'local:tkt_7',
        '',
        'tkt_7'
      );
      expect(localChain.length).assertEqual(2);
      expect(localChain[0].sourceKind).assertEqual('browser');
      expect(localChain[1].sourceKind).assertEqual('ticket_live');

      expect(BrowserHelper.computeRetryDelayMs(800, 0)).assertEqual(800);
      expect(BrowserHelper.computeRetryDelayMs(800, 1) > 800).assertTrue();
      expect(BrowserHelper.computeRetryDelayMs(800, 10)).assertEqual(10000);
    });

    it('resolves input mode and enforces target-consistent canvas controllability', 0, () => {
      // Desktop screenshot or desktop root uses mode=desktop; normal page uses mode=page
      expect(BrowserHelper.resolveInputMode('cloud:instabox:desktop:browser', 'desktop')).assertEqual('desktop');
      expect(BrowserHelper.resolveInputMode('cloud:instabox:desktop:root', 'browser')).assertEqual('desktop');
      expect(BrowserHelper.resolveInputMode('cloud:instabox:desktop:browser', 'browser')).assertEqual('page');
      expect(BrowserHelper.resolveInputMode('local:tkt_7', 'browser')).assertEqual('page');

      // Controllability checks target alignment and forbids historical step frames / mismatched fallbacks
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', 'browser', 'local:tkt_7', '', 'tkt_7')).assertTrue();
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', 'browser', 'local:other', '', 'tkt_7')).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable(
        'cloud:instabox:desktop:browser', 'desktop', 'cloud:instabox:desktop:browser', 'instabox', ''
      )).assertTrue();
      expect(BrowserHelper.isCanvasFrameControllable(
        'cloud:instabox:desktop:browser', 'desktop', 'cloud:instabox:desktop:browser', 'otherbox', ''
      )).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable('cloud:box:desktop:root', 'desktop', '', '', '')).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable('cloud::desktop:root', 'desktop', '', 'box', '')).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', 'desktop', 'local:tkt_7', 'instabox', 'tkt_7')).assertFalse();

      // ticket_live fallback is controllable only when activeKey matches the same local ticket page
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', 'ticket_live', 'local:tkt_7', '', 'tkt_7')).assertTrue();
      expect(BrowserHelper.isCanvasFrameControllable(
        'cloud:instabox:desktop:browser', 'ticket_live', 'cloud:instabox:desktop:browser', 'instabox', 'tkt_7'
      )).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable('local:other', 'ticket_live', 'local:other', '', 'tkt_7')).assertFalse();

      // ticket_step historical frames and empty states are strictly read-only
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', 'ticket_step', 'local:tkt_7', '', 'tkt_7')).assertFalse();
      expect(BrowserHelper.isCanvasFrameControllable('local:tkt_7', '', 'local:tkt_7', '', 'tkt_7')).assertFalse();
    });

    it('reads natural pixel dimensions from PNG, JPEG, GIF, BMP, and WebP headers', 0, () => {
      // PNG 1920x1080 (0x00000780 x 0x00000438)
      const png: ArrayBuffer = bufferFromBytes([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x07, 0x80, 0x00, 0x00, 0x04, 0x38
      ]);
      const pngDims: ViewportBoxSize | null = BrowserHelper.readImageDimensions(png);
      expect(pngDims !== null).assertTrue();
      if (pngDims !== null) {
        expect(pngDims.width).assertEqual(1920);
        expect(pngDims.height).assertEqual(1080);
      }

      // JPEG SOF0 1280x800 (0x0500 x 0x0320)
      const jpeg: ArrayBuffer = bufferFromBytes([
        0xFF, 0xD8,
        0xFF, 0xC0, 0x00, 0x0B, 0x08, 0x03, 0x20, 0x05, 0x00, 0x03, 0x01, 0x11, 0x00,
        0xFF, 0xD9
      ]);
      const jpegDims: ViewportBoxSize | null = BrowserHelper.readImageDimensions(jpeg);
      expect(jpegDims !== null).assertTrue();
      if (jpegDims !== null) {
        expect(jpegDims.width).assertEqual(1280);
        expect(jpegDims.height).assertEqual(800);
      }

      // GIF89a 800x600
      const gif: ArrayBuffer = bufferFromBytes([
        0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x20, 0x03, 0x58, 0x02
      ]);
      const gifDims: ViewportBoxSize | null = BrowserHelper.readImageDimensions(gif);
      expect(gifDims !== null).assertTrue();
      if (gifDims !== null) {
        expect(gifDims.width).assertEqual(800);
        expect(gifDims.height).assertEqual(600);
      }

      // WebP VP8X 1440x900 (stored as width-1 = 1439 = 0x00059F, height-1 = 899 = 0x000383)
      const webp: ArrayBuffer = bufferFromBytes([
        0x52, 0x49, 0x46, 0x46, 0x20, 0x00, 0x00, 0x00,
        0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x58,
        0x0A, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x9F, 0x05, 0x00, 0x83, 0x03, 0x00
      ]);
      const webpDims: ViewportBoxSize | null = BrowserHelper.readImageDimensions(webp);
      expect(webpDims !== null).assertTrue();
      if (webpDims !== null) {
        expect(webpDims.width).assertEqual(1440);
        expect(webpDims.height).assertEqual(900);
      }

      // Truncated / non-image buffers return null cleanly
      expect(BrowserHelper.readImageDimensions(new ArrayBuffer(4))).assertNull();
    });
  });
}
