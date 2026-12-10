import { image } from '@kit.ImageKit';
import { ColorMetrics, curves, LengthMetrics } from '@kit.ArkUI';
import { ActionBarButton, ActionBarStyle, BlurStrategy, HdsActionBar, hdsEffect } from '@kit.UIDesignKit';
import { MediaProbeHelper, VideoMediaMeta } from '../../core/audio/MediaProbeHelper';
import {
  LightboxRectVp,
  MediaLightboxRequest,
  MediaLightboxStore
} from '../../core/store/MediaLightboxStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { AttachmentPickerHelper } from '../../features/chat/AttachmentPickerHelper';
import { WindowUtil } from '../layout/WindowUtil';
import {
  buildHdsInfoPanelMaterial,
  isNativeImmersiveMaterialSupported,
  resolveHdsActionBarBgColor,
  resolveHdsActionBarBlurStyle,
  resolveHdsOverlayBlurStyle,
  resolveHdsOverlayTint
} from '../theme/HdsThemeHelper';
import { NuonuoMotion } from '../theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoTheme,
  safeColorMetrics
} from '../theme/NuonuoTheme';
import { FormatUtil } from '../utils/FormatUtil';
import { resolveLucideResource } from './LucideIcon';

/**
 * Root-mounted in-place hero zoom lightbox for chat images & videos.
 * - Opens by morphing directly out of the tapped thumbnail's exact window rect (zero horizontal slide).
 * - Image mode: pinch-to-zoom (1x..4x), double-tap zoom, pan when zoomed, single-tap HUD toggle,
 *   and 1:1 finger-tracked pull-down to spring right back into the thumbnail.
 * - Video mode: expands smoothly from video poster to full-screen native Video playback with controls.
 * - Bottom frosted glass bar displays filename, format, resolution/duration, size, info popover, and Save.
 */
@ComponentV2
export struct MediaLightboxOverlay {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private store: MediaLightboxStore = MediaLightboxStore.get();
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();

  @Local private mounted: boolean = false;
  @Local private closing: boolean = false;
  @Local private settledFull: boolean = false;
  @Local private currentReq: MediaLightboxRequest | null = null;

  // Morph frame geometry (vp, relative to Index root Stack)
  @Local private stageW: number = 390;
  @Local private stageH: number = 844;
  @Local private boxX: number = 0;
  @Local private boxY: number = 0;
  @Local private boxW: number = 390;
  @Local private boxH: number = 390;
  @Local private boxRadius: number = 0;
  @Local private backdropOpacity: number = 0;
  @Local private chromeOpacity: number = 0;

  // Interactive zoom / pan / pull-down-to-dismiss
  @Local private imgScale: number = 1;
  @Local private imgBaseScale: number = 1;
  @Local private imgOffsetX: number = 0;
  @Local private imgOffsetY: number = 0;
  @Local private panStartX: number = 0;
  @Local private panStartY: number = 0;
  @Local private draggingDismiss: boolean = false;
  @Local private dragOffsetX: number = 0;
  @Local private dragOffsetY: number = 0;
  @Local private dragScale: number = 1;

  // Loaded media & metadata
  @Local private mediaUri: string = '';
  @Local private poster: image.PixelMap | null = null;
  @Local private naturalW: number = 0;
  @Local private naturalH: number = 0;
  @Local private durationMs: number = 0;
  @Local private fileSize: number = 0;
  @Local private loading: boolean = false;
  @Local private saving: boolean = false;
  @Local private chromeVisible: boolean = true;
  @Local private showInfoPanel: boolean = false;

  private readonly videoController: VideoController = new VideoController();
  private readonly closeActionBtn: ActionBarButton = new ActionBarButton({
    baseIcon: resolveLucideResource('x'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    shadowStyle: ShadowStyle.OUTER_DEFAULT_SM,
    accessibilityText: '关闭预览',
    onClick: () => {
      this.dismissToSource();
    }
  });
  private readonly closeActionBarStyle: ActionBarStyle = new ActionBarStyle({
    height: LengthMetrics.vp(40),
    margin: LengthMetrics.vp(0),
    backgroundBlurStyle: resolveHdsActionBarBlurStyle(this.session.hdsMaterialTier),
    backgroundColor: resolveHdsActionBarBgColor(this.theme, this.session.hdsMaterialTier)
  });
  private readonly infoActionBtn: ActionBarButton = new ActionBarButton({
    id: 'nuonuo_lightbox_info_btn',
    baseIcon: resolveLucideResource('info'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    accessibilityText: '文件信息',
    onClick: () => {
      NuonuoMotion.haptic('soft', this.session.reduceMotion);
      this.showInfoPanel = !this.showInfoPanel;
    }
  });
  private readonly saveActionBtn: ActionBarButton = new ActionBarButton({
    id: 'nuonuo_lightbox_save_btn',
    baseIcon: resolveLucideResource('arrow_down'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    accessibilityText: '保存到本地',
    onClick: () => {
      this.saveToDevice();
    }
  });
  private readonly bottomActionButtons: Array<ActionBarButton> = [
    this.infoActionBtn,
    this.saveActionBtn
  ];
  private readonly bottomActionBarStyle: ActionBarStyle = new ActionBarStyle({
    height: LengthMetrics.vp(48),
    margin: LengthMetrics.vp(0),
    backgroundBlurStyle: resolveHdsActionBarBlurStyle(this.session.hdsMaterialTier),
    backgroundColor: resolveHdsActionBarBgColor(this.theme, this.session.hdsMaterialTier),
    innerSpace: LengthMetrics.vp(8),
    startSpace: LengthMetrics.vp(6),
    endSpace: LengthMetrics.vp(6)
  });
  private animTimerId: number = -1;
  private settleTimerId: number = -1;
  private animToken: number = 0;

  private resolveEffectiveTheme(): NuonuoPalette {
    return (this.isDarkBackdrop() && !this.theme.isDark)
      ? NuonuoTheme.DEFAULT_DARK
      : this.theme;
  }

  private syncActionBarAppearance(): void {
    const dark: boolean = this.isDarkBackdrop();
    const effectiveTheme: NuonuoPalette = this.resolveEffectiveTheme();
    const tier: string = this.session.hdsMaterialTier;
    const barBlur: BlurStyle = resolveHdsActionBarBlurStyle(tier);
    const barBg: ColorMetrics = resolveHdsActionBarBgColor(effectiveTheme, tier);

    this.closeActionBtn.iconFillColor = safeColorMetrics(dark ? '#F4F4F5' : this.theme.textPrimary);
    this.closeActionBtn.backgroundColor = barBg;
    this.closeActionBarStyle.backgroundBlurStyle = barBlur;
    this.closeActionBarStyle.backgroundColor = barBg;

    this.infoActionBtn.iconFillColor = safeColorMetrics(this.showInfoPanel
      ? this.theme.brand
      : (dark ? '#F4F4F5' : this.theme.textPrimary));
    this.infoActionBtn.backgroundColor = safeColorMetrics(this.showInfoPanel
      ? this.theme.brandSoft
      : (dark ? '#26FFFFFF' : '#1214151A'));

    this.saveActionBtn.iconFillColor = safeColorMetrics(this.theme.onBrand);
    this.saveActionBtn.backgroundColor = safeColorMetrics(this.theme.brand);
    this.saveActionBtn.enabled = !this.saving;

    this.bottomActionBarStyle.backgroundBlurStyle = barBlur;
    this.bottomActionBarStyle.backgroundColor = barBg;
  }

  @Monitor('session.hdsMaterialTier', 'theme', 'showInfoPanel', 'saving')
  onActionBarStateChanged(): void {
    this.syncActionBarAppearance();
  }

  aboutToAppear(): void {
    this.stageW = Math.max(320, this.winUtil.windowWidthVp);
    this.stageH = Math.max(480, this.winUtil.windowHeightVp);
    this.syncActionBarAppearance();
    this.store.setBackDismissHandler(() => {
      if (this.mounted && !this.closing) {
        this.dismissToSource();
        return true;
      }
      return false;
    });
  }

  aboutToDisappear(): void {
    this.clearTimers();
    this.store.setBackDismissHandler(null);
  }

  private clearTimers(): void {
    if (this.animTimerId >= 0) {
      clearTimeout(this.animTimerId);
      this.animTimerId = -1;
    }
    if (this.settleTimerId >= 0) {
      clearTimeout(this.settleTimerId);
      this.settleTimerId = -1;
    }
  }

  @Monitor('store.openSeq')
  onOpenRequested(): void {
    const req: MediaLightboxRequest | null = this.store.active;
    if (req === null) {
      return;
    }
    this.beginOpen(req);
  }

  private resolveStageWidth(): number {
    return this.stageW > 100 ? this.stageW : Math.max(320, this.winUtil.windowWidthVp);
  }

  private resolveStageHeight(): number {
    return this.stageH > 100 ? this.stageH : Math.max(480, this.winUtil.windowHeightVp);
  }

  private computeTargetFullRect(natW: number, natH: number, fallbackRect: LightboxRectVp | null): LightboxRectVp {
    const sw: number = this.resolveStageWidth();
    const sh: number = this.resolveStageHeight();
    let ratio: number = 0;
    if (natW > 0 && natH > 0) {
      ratio = natW / natH;
    } else if (fallbackRect !== null && fallbackRect.width > 0 && fallbackRect.height > 0) {
      ratio = fallbackRect.width / fallbackRect.height;
    } else {
      ratio = 1;
    }
    let tw: number = sw;
    let th: number = tw / ratio;
    if (th > sh) {
      th = sh;
      tw = th * ratio;
    }
    return {
      x: (sw - tw) / 2,
      y: (sh - th) / 2,
      width: tw,
      height: th,
      radius: 0
    };
  }

  private computeVideoStageRect(): LightboxRectVp {
    const sw: number = this.resolveStageWidth();
    const sh: number = this.resolveStageHeight();
    const topY: number = 56 + this.winUtil.topSafeAreaVp;
    const stageH: number = Math.max(200, sh - (146 + this.winUtil.topSafeAreaVp + this.winUtil.bottomSafeAreaVp));
    return {
      x: 0,
      y: topY,
      width: sw,
      height: stageH,
      radius: 0
    };
  }

  private beginOpen(req: MediaLightboxRequest): void {
    this.clearTimers();
    const token: number = this.animToken + 1;
    this.animToken = token;

    const sw: number = this.resolveStageWidth();
    const sh: number = this.resolveStageHeight();
    const startRect: LightboxRectVp = req.sourceRect !== null
      ? req.sourceRect
      : { x: sw * 0.25, y: sh * 0.35, width: sw * 0.5, height: sw * 0.5, radius: 14 };

    NuonuoMotion.applySyncSafe(() => {
      this.currentReq = req;
      this.closing = false;
      this.settledFull = false;
      this.mediaUri = req.cachedUri;
      this.poster = req.poster;
      this.naturalW = req.naturalWidth;
      this.naturalH = req.naturalHeight;
      this.durationMs = req.durationMs;
      this.fileSize = req.size > 0 ? req.size : AttachmentPickerHelper.getCachedFileSize(req.attachmentId);
      this.loading = req.cachedUri.length === 0;
      this.saving = false;
      this.chromeVisible = true;
      this.showInfoPanel = false;
      this.imgScale = 1;
      this.imgBaseScale = 1;
      this.imgOffsetX = 0;
      this.imgOffsetY = 0;
      this.draggingDismiss = false;
      this.dragOffsetX = 0;
      this.dragOffsetY = 0;
      this.dragScale = 1;

      this.boxX = startRect.x;
      this.boxY = startRect.y;
      this.boxW = startRect.width;
      this.boxH = startRect.height;
      this.boxRadius = startRect.radius;
      this.backdropOpacity = 0;
      this.chromeOpacity = 0;
      this.mounted = true;
    });
    this.syncActionBarAppearance();

    this.ensureMediaLoaded(req, token);

    this.animTimerId = setTimeout(() => {
      this.animTimerId = -1;
      if (this.animToken !== token) {
        return;
      }
      const liveTarget: LightboxRectVp = req.mediaKind === 'video'
        ? this.computeVideoStageRect()
        : this.computeTargetFullRect(
            this.naturalW > 0 ? this.naturalW : req.naturalWidth,
            this.naturalH > 0 ? this.naturalH : req.naturalHeight,
            req.sourceRect
          );
      const param: AnimateParam = this.session.reduceMotion
        ? { duration: 150, curve: Curve.EaseOut }
        : { curve: curves.springMotion(0.32, 0.88) };
      NuonuoMotion.animateV2(this.getUIContext(), param, () => {
        this.boxX = liveTarget.x;
        this.boxY = liveTarget.y;
        this.boxW = liveTarget.width;
        this.boxH = liveTarget.height;
        this.boxRadius = 0;
        this.backdropOpacity = 1;
        this.chromeOpacity = 1;
      });
      this.settleTimerId = setTimeout(() => {
        this.settleTimerId = -1;
        if (this.animToken === token && !this.closing) {
          this.settledFull = true;
        }
      }, this.session.reduceMotion ? 160 : 280);
    }, 16);
  }

  private ensureMediaLoaded(req: MediaLightboxRequest, token: number): void {
    const hostCtx = this.getUIContext().getHostContext();
    if (req.cachedUri.length === 0) {
      this.loading = true;
      AttachmentPickerHelper.ensureCachedFileUri(hostCtx, req.attachmentId, req.name)
        .then((uri: string) => {
          if (this.animToken !== token) {
            return;
          }
          this.mediaUri = uri;
          const sz: number = AttachmentPickerHelper.getCachedFileSize(req.attachmentId);
          if (sz > 0 && this.fileSize <= 0) {
            this.fileSize = sz;
          }
          if (req.mediaKind === 'video') {
            const p: string = AttachmentPickerHelper.getInstantCachedPath(req.attachmentId);
            if (p.length > 0) {
              this.probeVideoMetadata(req.attachmentId, p, token);
            }
          }
        })
        .catch(() => {})
        .finally(() => {
          if (this.animToken === token) {
            this.loading = false;
          }
        });
    } else if (req.mediaKind === 'video') {
      const p: string = req.cachedPath.length > 0
        ? req.cachedPath
        : AttachmentPickerHelper.getInstantCachedPath(req.attachmentId);
      if (p.length > 0 && (this.naturalW <= 0 || this.durationMs <= 0)) {
        this.probeVideoMetadata(req.attachmentId, p, token);
      }
    }
  }

  private probeVideoMetadata(attachmentId: string, localPath: string, token: number): void {
    MediaProbeHelper.probeVideoMeta(attachmentId, localPath).then((vm: VideoMediaMeta) => {
      if (this.animToken !== token) {
        return;
      }
      if (vm.poster !== null && this.poster === null) {
        this.poster = vm.poster;
      }
      if (vm.width > 0 && vm.height > 0) {
        this.naturalW = vm.width;
        this.naturalH = vm.height;
      }
      if (vm.durationMs > 0) {
        this.durationMs = vm.durationMs;
      }
    }).catch(() => {});
  }

  public dismissToSource(): void {
    if (!this.mounted || this.closing || this.currentReq === null) {
      return;
    }
    this.clearTimers();
    const token: number = this.animToken + 1;
    this.animToken = token;
    const req: MediaLightboxRequest = this.currentReq;

    try {
      this.videoController.pause();
    } catch (err) {
      // ignore
    }

    // Re-measure source tile in case layout scrolled or changed
    const liveRect: LightboxRectVp | null = MediaLightboxStore.measureSourceRect(
      this.getUIContext(),
      req.sourceNodeId,
      req.sourceRect !== null ? req.sourceRect.radius : 14
    );
    const destRect: LightboxRectVp | null = liveRect !== null ? liveRect : req.sourceRect;

    // Anchor current visual position (including any active pull-down drag offset/scale) before morphing back
    const curCenterX: number = this.boxX + this.boxW / 2 + this.dragOffsetX;
    const curCenterY: number = this.boxY + this.boxH / 2 + this.dragOffsetY;
    const curW: number = this.boxW * this.dragScale;
    const curH: number = this.boxH * this.dragScale;

    NuonuoMotion.applySyncSafe(() => {
      this.closing = true;
      this.settledFull = false;
      this.showInfoPanel = false;
      this.draggingDismiss = false;
      this.imgScale = 1;
      this.imgBaseScale = 1;
      this.imgOffsetX = 0;
      this.imgOffsetY = 0;
      this.dragOffsetX = 0;
      this.dragOffsetY = 0;
      this.dragScale = 1;
      this.boxW = curW;
      this.boxH = curH;
      this.boxX = curCenterX - curW / 2;
      this.boxY = curCenterY - curH / 2;
    });

    const sw: number = this.resolveStageWidth();
    const sh: number = this.resolveStageHeight();
    const fallbackRect: LightboxRectVp = {
      x: sw * 0.35,
      y: sh * 0.45,
      width: sw * 0.3,
      height: sw * 0.3,
      radius: 14
    };
    const finalDest: LightboxRectVp = destRect !== null ? destRect : fallbackRect;

    const param: AnimateParam = this.session.reduceMotion
      ? { duration: 120, curve: Curve.EaseOut }
      : { curve: curves.springMotion(0.28, 0.88) };

    NuonuoMotion.animateV2(this.getUIContext(), param, () => {
      this.boxX = finalDest.x;
      this.boxY = finalDest.y;
      this.boxW = finalDest.width;
      this.boxH = finalDest.height;
      this.boxRadius = finalDest.radius;
      this.backdropOpacity = 0;
      this.chromeOpacity = 0;
    });

    this.animTimerId = setTimeout(() => {
      this.animTimerId = -1;
      if (this.animToken !== token) {
        return;
      }
      this.mounted = false;
      this.closing = false;
      this.currentReq = null;
      this.mediaUri = '';
      this.poster = null;
      this.store.finishClose();
    }, this.session.reduceMotion ? 130 : 255);
  }

  private toggleChromeVisibility(): void {
    if (!this.settledFull || this.closing) {
      return;
    }
    NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFadeCurve(this.session.reduceMotion), () => {
      this.chromeVisible = !this.chromeVisible;
      this.chromeOpacity = this.chromeVisible ? 1 : 0;
      if (!this.chromeVisible) {
        this.showInfoPanel = false;
      }
    });
  }

  private handlePullDownUpdate(evt: GestureEvent): void {
    this.draggingDismiss = true;
    const dy: number = Math.max(0, evt.offsetY);
    this.dragOffsetX = evt.offsetX * 0.85;
    this.dragOffsetY = evt.offsetY;
    this.dragScale = Math.max(0.56, 1 - dy / 700);
    this.backdropOpacity = Math.max(0.14, 1 - dy / 360);
    this.chromeOpacity = Math.max(0, 1 - dy / 90);
    if (this.showInfoPanel) {
      this.showInfoPanel = false;
    }
  }

  private handlePullDownEnd(evt: GestureEvent): void {
    if (!this.draggingDismiss) {
      return;
    }
    const shouldDismiss: boolean = evt.offsetY > 88 || evt.velocityY > 600;
    if (shouldDismiss) {
      this.dismissToSource();
    } else {
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.snappySpring(this.session.reduceMotion), () => {
        this.draggingDismiss = false;
        this.dragOffsetX = 0;
        this.dragOffsetY = 0;
        this.dragScale = 1;
        this.backdropOpacity = 1;
        this.chromeOpacity = this.chromeVisible ? 1 : 0;
      });
    }
  }

  private toggleDoubleTapZoom(): void {
    if (this.closing || !this.settledFull) {
      return;
    }
    NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.snappySpring(this.session.reduceMotion), () => {
      if (this.imgScale > 1.15) {
        this.imgScale = 1;
        this.imgBaseScale = 1;
        this.imgOffsetX = 0;
        this.imgOffsetY = 0;
      } else {
        this.imgScale = 2.2;
        this.imgBaseScale = 2.2;
        this.imgOffsetX = 0;
        this.imgOffsetY = 0;
      }
    });
  }

  private saveToDevice(): void {
    if (this.saving || this.currentReq === null) {
      return;
    }
    this.saving = true;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.saveAttachmentToDevice(hostCtx, this.currentReq.attachmentId, this.currentReq.name)
      .finally(() => {
        this.saving = false;
      });
  }

  private isDarkBackdrop(): boolean {
    if (this.currentReq !== null && this.currentReq.mediaKind === 'video') {
      return true;
    }
    return this.theme.isDark;
  }

  private resolveFit(): ImageFit {
    if (this.currentReq !== null && FormatUtil.isSvgAttachment(this.currentReq.mime, this.currentReq.name)) {
      return ImageFit.Contain;
    }
    return this.settledFull ? ImageFit.Contain : ImageFit.Cover;
  }

  private buildMetaLine(): string {
    if (this.currentReq === null) {
      return '';
    }
    const parts: Array<string> = [];
    const ext: string = FormatUtil.fileExtension(this.currentReq.name);
    if (ext.length > 0) {
      parts.push(ext);
    }
    if (this.naturalW > 0 && this.naturalH > 0) {
      parts.push(`${this.naturalW}×${this.naturalH}`);
    }
    if (this.durationMs > 0) {
      parts.push(FormatUtil.formatDurationMs(this.durationMs));
    }
    if (this.fileSize > 0) {
      parts.push(FormatUtil.fileSize(this.fileSize));
    }
    return parts.join(' · ');
  }

  @Builder
  private renderInfoRow(label: string, value: string) {
    Row({ space: 12 }) {
      Text(label)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(12))
        .fontColor(this.resolveEffectiveTheme().textTertiary)
        .width(56)
      Text(value)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(12.5))
        .fontColor(this.resolveEffectiveTheme().textPrimary)
        .fontFeature(NuonuoFont.TABULAR_NUMS)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private renderInfoPanelBody() {
    Column({ space: 8 }) {
      Text('文件信息')
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(15))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isDarkBackdrop() ? '#F4F4F5' : this.theme.textPrimary)
      if (this.currentReq !== null) {
        this.renderInfoRow('名称', this.currentReq.name);
        this.renderInfoRow('格式', `${FormatUtil.fileExtension(this.currentReq.name)} (${this.currentReq.mime || FormatUtil.guessMime(this.currentReq.name)})`);
      }
      if (this.naturalW > 0 && this.naturalH > 0) {
        this.renderInfoRow('分辨率', `${this.naturalW} × ${this.naturalH} px`);
      }
      if (this.durationMs > 0) {
        this.renderInfoRow('时长', FormatUtil.formatDurationMs(this.durationMs));
      }
      if (this.fileSize > 0) {
        this.renderInfoRow('大小', FormatUtil.fileSize(this.fileSize));
      }
    }
    .id('nuonuo_lightbox_info_panel')
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
  }

  private buildInfoPopupOptions(): CustomPopupOptions {
    const dark: boolean = this.isDarkBackdrop();
    if (isNativeImmersiveMaterialSupported()) {
      return {
        builder: () => {
          this.renderInfoPanelBody();
        },
        placement: Placement.TopRight,
        enableArrow: false,
        targetSpace: 12,
        width: 300,
        radius: 20,
        autoCancel: true,
        mask: false,
        systemMaterial: buildHdsInfoPanelMaterial(this.session.hdsMaterialTier, dark),
        onStateChange: (evt) => {
          if (!evt.isVisible) {
            this.showInfoPanel = false;
          }
        }
      };
    }
    return {
      builder: () => {
        this.renderInfoPanelBody();
      },
      placement: Placement.TopRight,
      enableArrow: false,
      targetSpace: 12,
      width: 300,
      radius: 20,
      autoCancel: true,
      mask: false,
      popupColor: resolveHdsOverlayTint(this.resolveEffectiveTheme(), this.session.hdsMaterialTier),
      backgroundBlurStyle: resolveHdsOverlayBlurStyle(this.session.hdsMaterialTier),
      onStateChange: (evt) => {
        if (!evt.isVisible) {
          this.showInfoPanel = false;
        }
      }
    };
  }

  @Builder
  private renderSummaryPillBody() {
    Column({ space: 2 }) {
      if (this.currentReq !== null) {
        Text(this.currentReq.name)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isDarkBackdrop() ? '#F4F4F5' : this.theme.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (this.buildMetaLine().length > 0) {
        Text(this.buildMetaLine())
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontColor(this.resolveEffectiveTheme().textSecondary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 16, right: 16, top: 7, bottom: 7 })
  }

  build() {
    if (this.mounted && this.currentReq !== null) {
      Stack({ alignContent: Alignment.Bottom }) {
        // 1. Full-screen cinema backdrop + non-transforming gesture stage
        // Hosting gestures here (instead of on the scaling/translating media box) keeps
        // 1:1 pull-down coordinates rock-solid and lets users drag/pinch/tap anywhere on screen.
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.isDarkBackdrop() ? '#000000' : this.theme.canvas)
          .opacity(this.backdropOpacity)
          .onClick(() => {
            if (this.currentReq !== null && this.currentReq.mediaKind === 'video') {
              this.toggleChromeVisibility();
            }
          })

        // 2. Morphing media container (in-place expansion directly from source thumbnail rect!)
        Stack({ alignContent: Alignment.Center }) {
          if (this.currentReq.mediaKind === 'video' && this.settledFull && !this.closing && this.mediaUri.length > 0) {
            Video({
              src: this.mediaUri,
              controller: this.videoController
            })
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .autoPlay(true)
              .controls(true)
              .onPrepared((evt) => {
                if (evt !== undefined && evt.duration > 0) {
                  this.durationMs = Math.round(evt.duration * 1000);
                }
              })
          } else if (this.currentReq.mediaKind === 'video') {
            if (this.poster !== null) {
              Image(this.poster)
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .draggable(false)
            } else {
              Column()
                .width('100%')
                .height('100%')
                .backgroundColor('#141416')
            }
          } else if (this.mediaUri.length > 0) {
            Image(this.mediaUri)
              .width('100%')
              .height('100%')
              .objectFit(this.resolveFit())
              .draggable(false)
              .onComplete((evt) => {
                if (evt !== undefined && evt.width > 0 && evt.height > 0) {
                  const wasMissing: boolean = this.naturalW <= 0 || this.naturalH <= 0;
                  this.naturalW = evt.width;
                  this.naturalH = evt.height;
                  if (wasMissing && !this.closing && this.animTimerId < 0) {
                    const nextTarget: LightboxRectVp = this.computeTargetFullRect(
                      evt.width,
                      evt.height,
                      this.currentReq !== null ? this.currentReq.sourceRect : null
                    );
                    NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.snappySpring(this.session.reduceMotion), () => {
                      this.boxX = nextTarget.x;
                      this.boxY = nextTarget.y;
                      this.boxW = nextTarget.width;
                      this.boxH = nextTarget.height;
                    });
                  }
                }
              })
          } else if (this.loading) {
            LoadingProgress()
              .width(32)
              .height(32)
              .color(this.theme.brand)
          }
        }
        .position({
          x: this.boxX,
          y: this.boxY
        })
        .width(this.boxW)
        .height(this.boxH)
        .borderRadius(this.boxRadius)
        .clip(this.boxRadius > 0.5)
        .scale(this.draggingDismiss
          ? { x: this.dragScale, y: this.dragScale }
          : { x: this.imgScale, y: this.imgScale })
        .translate(this.draggingDismiss
          ? { x: this.dragOffsetX, y: this.dragOffsetY }
          : { x: this.imgOffsetX, y: this.imgOffsetY })
        .hitTestBehavior(this.currentReq.mediaKind === 'video' ? HitTestMode.Default : HitTestMode.None)
        .parallelGesture(
          TapGesture({ count: 1 })
            .onAction((evt: GestureEvent) => {
              if (this.currentReq === null || this.currentReq.mediaKind !== 'video' || !this.settledFull || this.closing) {
                return;
              }
              const tapY: number = evt.fingerList.length > 0 ? evt.fingerList[0].localY : -1;
              if (tapY >= 0 && tapY > this.boxH - 72) {
                return;
              }
              this.toggleChromeVisibility();
            })
        )

        // 2b. Full-screen non-transforming gesture overlay for image zoom / pan / pull-down-to-dismiss
        if (this.currentReq.mediaKind === 'image') {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor(Color.Transparent)
            .gesture(
              GestureGroup(GestureMode.Exclusive,
                PinchGesture({ fingers: 2 })
                  .onActionStart(() => {
                    this.imgBaseScale = this.imgScale;
                  })
                  .onActionUpdate((evt: GestureEvent) => {
                    if (this.closing) {
                      return;
                    }
                    this.imgScale = Math.max(0.9, Math.min(4.0, this.imgBaseScale * evt.scale));
                  })
                  .onActionEnd(() => {
                    if (this.imgScale < 1.02) {
                      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.snappySpring(this.session.reduceMotion), () => {
                        this.imgScale = 1;
                        this.imgBaseScale = 1;
                        this.imgOffsetX = 0;
                        this.imgOffsetY = 0;
                      });
                    } else {
                      this.imgBaseScale = this.imgScale;
                    }
                  }),
                PanGesture({ fingers: 1, distance: 5 })
                  .onActionStart(() => {
                    this.panStartX = this.imgOffsetX;
                    this.panStartY = this.imgOffsetY;
                  })
                  .onActionUpdate((evt: GestureEvent) => {
                    if (this.closing || !this.settledFull) {
                      return;
                    }
                    if (this.imgScale > 1.05) {
                      const limit: number = 220 * this.imgScale;
                      this.imgOffsetX = Math.max(-limit, Math.min(limit, this.panStartX + evt.offsetX));
                      this.imgOffsetY = Math.max(-limit, Math.min(limit, this.panStartY + evt.offsetY));
                    } else if (evt.offsetY > 4 || this.draggingDismiss) {
                      this.handlePullDownUpdate(evt);
                    }
                  })
                  .onActionEnd((evt: GestureEvent) => {
                    this.handlePullDownEnd(evt);
                  }),
                TapGesture({ count: 2 })
                  .onAction(() => {
                    this.toggleDoubleTapZoom();
                  }),
                TapGesture({ count: 1 })
                  .onAction(() => {
                    this.toggleChromeVisibility();
                  })
              )
            )
        }

        // 3. Top-left circular HdsActionBar Close button
        if (this.chromeOpacity > 0.02) {
          Column() {
            HdsActionBar({
              primaryButton: this.closeActionBtn,
              actionBarStyle: this.closeActionBarStyle,
              blurStrategy: BlurStrategy.ADAPTIVE
            })
          }
          .id('nuonuo_lightbox_close_btn')
          .opacity(this.chromeOpacity)
          .position({ x: 16, y: Math.max(12, this.winUtil.topSafeAreaVp + 8) })
        }

        // 4. Bottom floating file summary pill + native HdsActionBar (Info + Save) + native ImmersiveMaterial File Info popup
        if (this.chromeOpacity > 0.02) {
          Row({ space: 10 }) {
            Column() {
              this.renderSummaryPillBody();
            }
            .layoutWeight(1)
            .constraintSize({ minHeight: 48 })
            .justifyContent(FlexAlign.Center)
            .borderRadius(24)
            .backgroundColor(resolveHdsOverlayTint(this.resolveEffectiveTheme(), this.session.hdsMaterialTier))
            .backgroundBlurStyle(resolveHdsOverlayBlurStyle(this.session.hdsMaterialTier))
            .border({ width: 0.75, color: this.resolveEffectiveTheme().activeNeutralBorder })
            .shadow(this.theme.floatingShadow())
            .visualEffect(new hdsEffect.HdsEffectBuilder()
              .pointLight({ illuminatedType: hdsEffect.PointLightIlluminatedType.BORDER })
              .buildEffect())

            // Native HdsActionBar with stable ObservedV2 ActionBarButton instances (zero order swap on toggle)
            Column() {
              HdsActionBar({
                startButtons: this.bottomActionButtons,
                actionBarStyle: this.bottomActionBarStyle,
                blurStrategy: BlurStrategy.ADAPTIVE
              })
            }
            .id('nuonuo_lightbox_action_bar')
            .bindPopup(this.showInfoPanel, this.buildInfoPopupOptions())
          }
          .width('100%')
          .constraintSize({ maxWidth: 640 })
          .alignItems(VerticalAlign.Center)
          .opacity(this.chromeOpacity)
          .padding({
            left: 16,
            right: 16,
            bottom: Math.max(16, this.winUtil.bottomSafeAreaVp + 10)
          })
        }
      }
      .width('100%')
      .height('100%')
      .parallelGesture(
        PanGesture({ fingers: 1, direction: PanDirection.Down, distance: 12 })
          .onActionUpdate((evt: GestureEvent) => {
            if (this.currentReq === null || this.currentReq.mediaKind !== 'video' || this.closing || !this.settledFull) {
              return;
            }
            if (evt.offsetY > 4 || this.draggingDismiss) {
              this.handlePullDownUpdate(evt);
            }
          })
          .onActionEnd((evt: GestureEvent) => {
            if (this.currentReq !== null && this.currentReq.mediaKind === 'video') {
              this.handlePullDownEnd(evt);
            }
          })
      )
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        const w: number = Number(newVal.width);
        const h: number = Number(newVal.height);
        if (Number.isFinite(w) && w > 100 && Number.isFinite(h) && h > 100) {
          this.stageW = w;
          this.stageH = h;
          if (this.mounted && !this.closing && this.settledFull && this.currentReq !== null) {
            const resizedRect: LightboxRectVp = this.currentReq.mediaKind === 'video'
              ? this.computeVideoStageRect()
              : this.computeTargetFullRect(this.naturalW, this.naturalH, this.currentReq.sourceRect);
            this.boxX = resizedRect.x;
            this.boxY = resizedRect.y;
            this.boxW = resizedRect.width;
            this.boxH = resizedRect.height;
          }
        }
      })
    }
  }
}
