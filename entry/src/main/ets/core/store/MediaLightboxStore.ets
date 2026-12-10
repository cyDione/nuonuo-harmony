import { componentUtils, FrameNode, UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';

export interface LightboxRectVp {
  x: number;
  y: number;
  width: number;
  height: number;
  radius: number;
}

export interface MediaLightboxRequest {
  attachmentId: string;
  name: string;
  mime: string;
  size: number;
  mediaKind: 'image' | 'video';
  cachedUri: string;
  cachedPath: string;
  poster: image.PixelMap | null;
  naturalWidth: number;
  naturalHeight: number;
  durationMs: number;
  sourceNodeId: string;
  sourceRect: LightboxRectVp | null;
}

export const LIGHTBOX_ROOT_ID: string = 'nuonuo_root_stage';

/**
 * Singleton ArkUI V2 coordinator for in-place full-screen image & video lightbox expansion.
 * Mounted once at root Index.ets so media expands directly out of its thumbnail position
 * from Main Chat, Side Chat, or any scrolled view with zero horizontal page push.
 */
@ObservedV2
export class MediaLightboxStore {
  private static instance: MediaLightboxStore | null = null;

  @Trace public active: MediaLightboxRequest | null = null;
  @Trace public openSeq: number = 0;
  @Trace public hiddenSourceId: string = '';

  private backDismissHandler: (() => boolean) | null = null;

  public static get(): MediaLightboxStore {
    if (MediaLightboxStore.instance === null) {
      MediaLightboxStore.instance = new MediaLightboxStore();
    }
    return MediaLightboxStore.instance;
  }

  public open(req: MediaLightboxRequest): void {
    this.active = req;
    this.hiddenSourceId = req.attachmentId;
    this.openSeq += 1;
  }

  public finishClose(): void {
    this.hiddenSourceId = '';
    this.active = null;
  }

  public setBackDismissHandler(handler: (() => boolean) | null): void {
    this.backDismissHandler = handler;
  }

  public handleBackPress(): boolean {
    if (this.active !== null && this.backDismissHandler !== null) {
      return this.backDismissHandler();
    }
    return false;
  }

  /**
   * Measures a media thumbnail's exact rect relative to Index's root Stack (`nuonuo_root_stage`),
   * cancelling status-bar & window offsets with 0px alignment error.
   */
  public static measureSourceRect(
    uiContext: UIContext,
    nodeId: string,
    radius: number
  ): LightboxRectVp | null {
    if (nodeId.length === 0) {
      return null;
    }
    try {
      const targetFrame: FrameNode | null = uiContext.getAttachedFrameNodeById(nodeId);
      const rootFrame: FrameNode | null = uiContext.getAttachedFrameNodeById(LIGHTBOX_ROOT_ID);
      if (targetFrame !== null) {
        const tPos = targetFrame.getPositionToWindowWithTransform();
        const tSizePx = targetFrame.getMeasuredSize();
        const wVp: number = uiContext.px2vp(tSizePx.width);
        const hVp: number = uiContext.px2vp(tSizePx.height);
        if (wVp >= 16 && hVp >= 16) {
          let rWinX: number = 0;
          let rWinY: number = 0;
          if (rootFrame !== null) {
            const rPos = rootFrame.getPositionToWindowWithTransform();
            rWinX = Number(rPos.x);
            rWinY = Number(rPos.y);
          }
          const xVp: number = Number(tPos.x) - rWinX;
          const yVp: number = Number(tPos.y) - rWinY;
          if (Number.isFinite(xVp) && Number.isFinite(yVp)) {
            return { x: xVp, y: yVp, width: wVp, height: hVp, radius: radius };
          }
        }
      }
    } catch (err) {
      // Fallback to ComponentUtils below
    }

    try {
      const utils = uiContext.getComponentUtils();
      const targetInfo: componentUtils.ComponentInfo = utils.getRectangleById(nodeId);
      const rootInfo: componentUtils.ComponentInfo = utils.getRectangleById(LIGHTBOX_ROOT_ID);
      if (!targetInfo || !rootInfo) {
        return null;
      }
      const wVp: number = uiContext.px2vp(targetInfo.size.width);
      const hVp: number = uiContext.px2vp(targetInfo.size.height);
      if (wVp < 16 || hVp < 16) {
        return null;
      }
      const xVp: number = uiContext.px2vp(targetInfo.windowOffset.x - rootInfo.windowOffset.x);
      const yVp: number = uiContext.px2vp(targetInfo.windowOffset.y - rootInfo.windowOffset.y);
      if (!Number.isFinite(xVp) || !Number.isFinite(yVp)) {
        return null;
      }
      return { x: xVp, y: yVp, width: wVp, height: hVp, radius: radius };
    } catch (err) {
      return null;
    }
  }
}
