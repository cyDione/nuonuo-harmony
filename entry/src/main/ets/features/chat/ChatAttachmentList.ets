import { image } from '@kit.ImageKit';
import { AttachmentItem } from '../../core/api/Models';
import { AudioAttachmentPlayer } from '../../core/audio/AudioAttachmentPlayer';
import { MediaProbeHelper, VideoMediaMeta } from '../../core/audio/MediaProbeHelper';
import { AppRouter } from '../../core/router/AppRouter';
import { LightboxRectVp, MediaLightboxStore } from '../../core/store/MediaLightboxStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import {
  AdaptiveMediaBoxSize,
  AudioCardWidthBounds,
  CHAT_ATTACHMENT_AUDIO_RADIUS_VP,
  CHAT_ATTACHMENT_CARD_RADIUS_VP,
  CHAT_ATTACHMENT_GRID_TILE_BORDER_WIDTH_VP,
  CHAT_ATTACHMENT_GRID_TILE_RADIUS_VP,
  CHAT_ATTACHMENT_MEDIA_RADIUS_VP,
  ChatAttachmentBoxStyle,
  ChatAttachmentRowMetrics,
  computeAdaptiveMediaSize,
  computeAudioCardBounds,
  computeFileCardLayout,
  computeInnerMediaRadius,
  computeMediaGridLayout,
  FileCardLayoutSpec,
  MediaGridLayoutSpec,
  resolveChatAttachmentBoxStyle
} from '../../shared/layout/ChatAttachmentStyle';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { AttachmentPickerHelper } from './AttachmentPickerHelper';

const IMAGE_RATIO_CACHE: Map<string, number> = new Map<string, number>();
const IMAGE_DIM_CACHE: Map<string, AdaptiveMediaBoxSize> = new Map<string, AdaptiveMediaBoxSize>();

function buildAudioWaveformBars(seedKey: string, count: number): Array<number> {
  let hash: number = 2166136261;
  for (let i: number = 0; i < seedKey.length; i++) {
    hash ^= seedKey.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const bars: Array<number> = [];
  for (let i: number = 0; i < count; i++) {
    hash = Math.imul(hash ^ (i * 31 + 17), 16777619);
    const norm: number = ((hash >>> 0) % 1000) / 1000.0;
    // Gentle organic speech/music envelope tapering slightly at edges
    const pos: number = (i + 0.5) / count;
    const envelope: number = 0.55 + 0.45 * Math.sin(pos * Math.PI);
    const h: number = Math.round((5 + norm * 16) * envelope);
    bars.push(Math.max(4, Math.min(20, h)));
  }
  return bars;
}

/**
 * Adaptive image attachment preview for chat messages.
 * - Standalone mode (gridTileSize <= 0): outer unclipped frame carries neutral surface, hairline border,
 *   and soft external drop shadow; inner clipped Stack masks rounded media so shadow is never clipped.
 * - Grid tile mode (gridTileSize > 0): clean clipped square tile with subtle hairline border and zero
 *   per-tile drop shadow (the outer album container supplies a single unified drop shadow).
 * - Tapping opens full-screen MediaLightboxOverlay with 1:1 thumbnail zoom, metadata, and actions.
 */
@ComponentV2
struct ChatImagePreviewTile {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;
  @Param mediaCount: number = 1; // 1 = standalone adaptive preview; >=2 = square multi-media grid tile
  @Param rowMetrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();

  @Local private cachedUri: string = '';
  @Local private loadFailed: boolean = false;
  @Local private loadedReady: boolean = false;
  @Local private natWidth: number = 0;
  @Local private natHeight: number = 0;
  @Local private lightbox: MediaLightboxStore = MediaLightboxStore.get();
  private readonly session: SessionStore = StoreHub.get().session;

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  aboutToAppear(): void {
    this.applyCachedRatio();
    this.syncImageCache();
  }

  @Monitor('item')
  onItemChanged(): void {
    this.applyCachedRatio();
    this.syncImageCache();
  }

  private applyCachedRatio(): void {
    const cachedDim: AdaptiveMediaBoxSize | undefined = IMAGE_DIM_CACHE.get(this.item.id);
    if (cachedDim !== undefined) {
      this.natWidth = cachedDim.width;
      this.natHeight = cachedDim.height;
    } else {
      this.natWidth = 0;
      this.natHeight = 0;
    }
  }

  private isGridTile(): boolean {
    return this.mediaCount >= 2;
  }

  private resolveGridTileSize(): number {
    if (!this.isGridTile()) {
      return 0;
    }
    return computeMediaGridLayout(this.mediaCount, this.rowMetrics.rowWidthVp).tileSize;
  }

  private resolveDisplaySize(): AdaptiveMediaBoxSize {
    if (this.isGridTile()) {
      const tileSz: number = this.resolveGridTileSize();
      return { width: tileSz, height: tileSz };
    }
    if (this.natWidth > 0 && this.natHeight > 0) {
      return computeAdaptiveMediaSize(this.natWidth, this.natHeight, this.rowMetrics.rowWidthVp);
    }
    const cachedRatio: number | undefined = IMAGE_RATIO_CACHE.get(this.item.id);
    if (cachedRatio !== undefined && cachedRatio > 0) {
      return computeAdaptiveMediaSize(cachedRatio * 1000, 1000, this.rowMetrics.rowWidthVp);
    }
    return computeAdaptiveMediaSize(0, 0, this.rowMetrics.rowWidthVp);
  }

  private syncImageCache(): void {
    const instant: string = AttachmentPickerHelper.getInstantCachedUri(this.item.id);
    if (instant.length > 0) {
      this.cachedUri = instant;
      this.loadFailed = false;
      return;
    }
    this.cachedUri = '';
    this.loadFailed = false;
    this.loadedReady = false;
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.ensureCachedFileUri(hostCtx, this.item.id, this.item.name)
      .then((uri: string) => {
        if (uri.length > 0) {
          this.cachedUri = uri;
        } else {
          this.loadFailed = true;
        }
      })
      .catch(() => {
        this.loadFailed = true;
      });
  }

  private resolveNodeId(): string {
    return `nuonuo_media_tile_${this.item.id}`;
  }

  private openFullScreen(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const nodeId: string = this.resolveNodeId();
    const rect: LightboxRectVp | null = MediaLightboxStore.measureSourceRect(
      this.getUIContext(),
      nodeId,
      this.resolveRadius()
    );
    MediaLightboxStore.get().open({
      attachmentId: this.item.id,
      name: this.item.name,
      mime: this.item.mime,
      size: this.item.size,
      mediaKind: 'image',
      cachedUri: this.cachedUri.length > 0 ? this.cachedUri : AttachmentPickerHelper.getInstantCachedUri(this.item.id),
      cachedPath: AttachmentPickerHelper.getInstantCachedPath(this.item.id),
      poster: null,
      naturalWidth: this.natWidth,
      naturalHeight: this.natHeight,
      durationMs: 0,
      sourceNodeId: nodeId,
      sourceRect: rect
    });
  }

  private resolveRadius(): number {
    return this.isGridTile() ? CHAT_ATTACHMENT_GRID_TILE_RADIUS_VP : CHAT_ATTACHMENT_MEDIA_RADIUS_VP;
  }

  private resolveFit(): ImageFit {
    if (FormatUtil.isSvgAttachment(this.item.mime, this.item.name)) {
      return ImageFit.Contain;
    }
    return ImageFit.Cover;
  }

  private resolveFallbackTextMaxWidth(): number {
    const availW: number = this.rowMetrics.rowWidthVp;
    const cardMax: number = availW > 0
      ? Math.max(140, Math.min(236, Math.floor(availW * 0.88)))
      : 220;
    return Math.max(96, cardMax - 56);
  }

  build() {
    if (this.isGridTile()) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.cachedUri.length > 0 && !this.loadFailed) {
          Image(this.cachedUri)
            .width('100%')
            .height('100%')
            .objectFit(this.resolveFit())
            .draggable(false)
            .onComplete((evt) => {
              this.loadedReady = true;
              if (evt !== undefined && evt.width > 0 && evt.height > 0) {
                this.natWidth = evt.width;
                this.natHeight = evt.height;
                IMAGE_DIM_CACHE.set(this.item.id, { width: evt.width, height: evt.height });
                IMAGE_RATIO_CACHE.set(this.item.id, evt.width / evt.height);
              }
            })
            .onError(() => {
              this.loadFailed = true;
            })
        } else if (this.loadFailed) {
          Column({ space: 4 }) {
            LucideIcon({ name: 'image', iconSize: 18, tintColor: this.boxStyle.accentIconColor })
            Text(this.item.name)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(10.5))
              .fontColor(this.boxStyle.subtitleColor)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 6, right: 6 })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        } else {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.boxStyle.subtitleColor)
        }
      }
      .id(this.resolveNodeId())
      .width(this.resolveGridTileSize())
      .height(this.resolveGridTileSize())
      .backgroundColor(this.loadedReady && !this.loadFailed
        ? this.boxStyle.surfaceBg
        : this.boxStyle.mediaPlaceholderBg)
      .borderRadius(this.resolveRadius())
      .border({
        width: CHAT_ATTACHMENT_GRID_TILE_BORDER_WIDTH_VP,
        color: this.boxStyle.gridTileBorderColor
      })
      .clip(true)
      .opacity(this.lightbox.hiddenSourceId === this.item.id ? 0 : 1)
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .accessibilityText(`查看图片 ${this.item.name}`)
      .onClick(() => {
        this.openFullScreen();
      })
    } else {
      // Standalone adaptive image card: outer unclipped frame holds border & external shadow;
      // inner clipped Stack masks rounded media corners without ever clipping the drop shadow.
      Stack({ alignContent: Alignment.Center }) {
        if (!this.loadFailed) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.cachedUri.length > 0) {
              Image(this.cachedUri)
                .width('100%')
                .height('100%')
                .objectFit(this.resolveFit())
                .draggable(false)
                .onComplete((evt) => {
                  this.loadedReady = true;
                  if (evt !== undefined && evt.width > 0 && evt.height > 0) {
                    this.natWidth = evt.width;
                    this.natHeight = evt.height;
                    IMAGE_DIM_CACHE.set(this.item.id, { width: evt.width, height: evt.height });
                    IMAGE_RATIO_CACHE.set(this.item.id, evt.width / evt.height);
                  }
                })
                .onError(() => {
                  this.loadFailed = true;
                })
            } else {
              LoadingProgress()
                .width(20)
                .height(20)
                .color(this.boxStyle.subtitleColor)
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor(this.loadedReady ? this.boxStyle.surfaceBg : this.boxStyle.mediaPlaceholderBg)
          .borderRadius(computeInnerMediaRadius(this.resolveRadius(), this.boxStyle.borderWidth))
          .clip(true)
        } else {
          Row({ space: 8 }) {
            LucideIcon({ name: 'image', iconSize: 16, tintColor: this.boxStyle.accentIconColor })
            Text(this.item.name)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.boxStyle.titleColor)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: this.resolveFallbackTextMaxWidth() })
          }
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .alignItems(VerticalAlign.Center)
        }
      }
      .id(this.resolveNodeId())
      .width(this.loadFailed ? undefined : this.resolveDisplaySize().width)
      .height(this.loadFailed ? undefined : this.resolveDisplaySize().height)
      .backgroundColor(this.boxStyle.surfaceBg)
      .borderRadius(this.resolveRadius())
      .border({ width: this.boxStyle.borderWidth, color: this.boxStyle.borderColor })
      .shadow(this.boxStyle.boxShadow)
      .opacity(this.lightbox.hiddenSourceId === this.item.id ? 0 : 1)
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .accessibilityText(`查看图片 ${this.item.name}`)
      .onClick(() => {
        this.openFullScreen();
      })
    }
  }
}

/**
 * Adaptive video attachment preview for chat messages.
 * - Extracts first-frame poster & natural aspect ratio via MediaProbeHelper.
 * - Preserves natural poster colors, translucent frosted Play badge, and crisp duration badge.
 * - Standalone mode uses an outer unclipped elevation shell + inner clipped media layer so shadows never clip.
 * - Grid tile mode omits per-tile shadow so the album container carries a single clean shadow.
 */
@ComponentV2
struct ChatVideoPreviewTile {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;
  @Param mediaCount: number = 1;
  @Param rowMetrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();

  @Local private poster: image.PixelMap | null = null;
  @Local private durationMs: number = 0;
  @Local private natWidth: number = 0;
  @Local private natHeight: number = 0;
  @Local private loading: boolean = true;
  @Local private lightbox: MediaLightboxStore = MediaLightboxStore.get();
  private readonly session: SessionStore = StoreHub.get().session;

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  aboutToAppear(): void {
    this.syncVideoPreview();
  }

  @Monitor('item')
  onItemChanged(): void {
    this.syncVideoPreview();
  }

  private isGridTile(): boolean {
    return this.mediaCount >= 2;
  }

  private resolveGridTileSize(): number {
    if (!this.isGridTile()) {
      return 0;
    }
    return computeMediaGridLayout(this.mediaCount, this.rowMetrics.rowWidthVp).tileSize;
  }

  private resolveDisplaySize(): AdaptiveMediaBoxSize {
    if (this.isGridTile()) {
      const tileSz: number = this.resolveGridTileSize();
      return { width: tileSz, height: tileSz };
    }
    return computeAdaptiveMediaSize(this.natWidth, this.natHeight, this.rowMetrics.rowWidthVp, 216, 136);
  }

  private applyVideoMeta(meta: VideoMediaMeta): void {
    this.poster = meta.poster;
    this.durationMs = meta.durationMs;
    this.natWidth = meta.width;
    this.natHeight = meta.height;
  }

  private syncVideoPreview(): void {
    const cached: VideoMediaMeta | null = MediaProbeHelper.getCachedVideoMeta(this.item.id);
    if (cached !== null) {
      this.applyVideoMeta(cached);
      this.loading = false;
      return;
    }
    this.poster = null;
    this.durationMs = 0;
    this.natWidth = 0;
    this.natHeight = 0;
    this.loading = true;
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.ensureCachedFilePath(hostCtx, this.item.id, this.item.name)
      .then((localPath: string) => {
        if (localPath.length === 0) {
          this.loading = false;
          return;
        }
        MediaProbeHelper.probeVideoMeta(this.item.id, localPath)
          .then((meta: VideoMediaMeta) => {
            this.applyVideoMeta(meta);
          })
          .finally(() => {
            this.loading = false;
          });
      })
      .catch(() => {
        this.loading = false;
      });
  }

  private resolveNodeId(): string {
    return `nuonuo_media_tile_${this.item.id}`;
  }

  private openFullScreen(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const nodeId: string = this.resolveNodeId();
    const rect: LightboxRectVp | null = MediaLightboxStore.measureSourceRect(
      this.getUIContext(),
      nodeId,
      this.resolveRadius()
    );
    MediaLightboxStore.get().open({
      attachmentId: this.item.id,
      name: this.item.name,
      mime: this.item.mime,
      size: this.item.size,
      mediaKind: 'video',
      cachedUri: AttachmentPickerHelper.getInstantCachedUri(this.item.id),
      cachedPath: AttachmentPickerHelper.getInstantCachedPath(this.item.id),
      poster: this.poster,
      naturalWidth: this.natWidth,
      naturalHeight: this.natHeight,
      durationMs: this.durationMs,
      sourceNodeId: nodeId,
      sourceRect: rect
    });
  }

  private resolveRadius(): number {
    return this.isGridTile() ? CHAT_ATTACHMENT_GRID_TILE_RADIUS_VP : CHAT_ATTACHMENT_MEDIA_RADIUS_VP;
  }

  @Builder
  private renderVideoMediaContent() {
    if (this.poster !== null) {
      Image(this.poster)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .draggable(false)
    } else {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.boxStyle.videoFallbackBg)
    }

    // Subtle scrim for crisp play glyph & duration badge legibility
    Column()
      .width('100%')
      .height('100%')
      .backgroundColor('#28000000')

    // Centered translucent circular Play badge
    Stack({ alignContent: Alignment.Center }) {
      if (this.loading && this.poster === null) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color('#FFFFFF')
      } else {
        LucideIcon({
          name: 'play',
          iconSize: this.isGridTile() && this.resolveGridTileSize() <= 96 ? 15 : 18,
          tintColor: '#FFFFFF'
        })
      }
    }
    .width(this.isGridTile() && this.resolveGridTileSize() <= 96 ? 34 : 44)
    .height(this.isGridTile() && this.resolveGridTileSize() <= 96 ? 34 : 44)
    .borderRadius(this.isGridTile() && this.resolveGridTileSize() <= 96 ? 17 : 22)
    .backgroundColor('#88000000')
    .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)

    // Compact duration badge bottom-right
    if (this.durationMs > 0) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Text(FormatUtil.formatDurationMs(this.durationMs))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(10.5)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .fontFeature(NuonuoFont.TABULAR_NUMS)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor('#8C000000')
          .borderRadius(6)
          .margin({ right: 7, bottom: 7 })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
    }
  }

  build() {
    if (this.isGridTile()) {
      Stack({ alignContent: Alignment.Center }) {
        this.renderVideoMediaContent();
      }
      .id(this.resolveNodeId())
      .width(this.resolveGridTileSize())
      .height(this.resolveGridTileSize())
      .borderRadius(this.resolveRadius())
      .border({
        width: CHAT_ATTACHMENT_GRID_TILE_BORDER_WIDTH_VP,
        color: this.boxStyle.gridTileBorderColor
      })
      .clip(true)
      .opacity(this.lightbox.hiddenSourceId === this.item.id ? 0 : 1)
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .accessibilityText(`播放视频 ${this.item.name}`)
      .onClick(() => {
        this.openFullScreen();
      })
    } else {
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.Center }) {
          this.renderVideoMediaContent();
        }
        .width('100%')
        .height('100%')
        .borderRadius(computeInnerMediaRadius(this.resolveRadius(), this.boxStyle.borderWidth))
        .clip(true)
      }
      .id(this.resolveNodeId())
      .width(this.resolveDisplaySize().width)
      .height(this.resolveDisplaySize().height)
      .backgroundColor(this.boxStyle.surfaceBg)
      .borderRadius(this.resolveRadius())
      .border({ width: this.boxStyle.borderWidth, color: this.boxStyle.borderColor })
      .shadow(this.boxStyle.boxShadow)
      .opacity(this.lightbox.hiddenSourceId === this.item.id ? 0 : 1)
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .accessibilityText(`播放视频 ${this.item.name}`)
      .onClick(() => {
        this.openFullScreen();
      })
    }
  }
}

/**
 * Dedicated inline Audio Player UI Card for chat audio attachments (`.mp3`, `.wav`, `.m4a`, etc.).
 * - Plays inline via shared AudioAttachmentPlayer (@kit.MediaKit AVPlayer).
 * - Interactive 24-bar waveform scrubber (tap/drag to seek), live elapsed / total time.
 * - Uses identical neutral container surface, thin border, and soft outer shadow for both senders,
 *   reserving brand accent for play control, active waveform progress, and live playing timer.
 */
@ComponentV2
struct ChatAudioAttachmentCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;
  @Param rowMetrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();

  @Local private player: AudioAttachmentPlayer = AudioAttachmentPlayer.get();
  @Local private probedDurationMs: number = 0;
  @Local private preparingFile: boolean = false;
  @Local private waveWidthVp: number = 176;
  private readonly session: SessionStore = StoreHub.get().session;
  private waveBars: Array<number> = [];

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  @Computed
  get widthBounds(): AudioCardWidthBounds {
    return computeAudioCardBounds(this.rowMetrics.rowWidthVp);
  }

  aboutToAppear(): void {
    this.waveBars = buildAudioWaveformBars(this.item.id || this.item.name, 24);
    this.syncAudioMeta();
  }

  @Monitor('item')
  onItemChanged(): void {
    this.waveBars = buildAudioWaveformBars(this.item.id || this.item.name, 24);
    this.syncAudioMeta();
  }

  private syncAudioMeta(): void {
    const cachedDur: number = MediaProbeHelper.getCachedAudioDurationMs(this.item.id);
    if (cachedDur > 0) {
      this.probedDurationMs = cachedDur;
      return;
    }
    this.probedDurationMs = 0;
    const existingPath: string = AttachmentPickerHelper.getInstantCachedPath(this.item.id);
    if (existingPath.length > 0) {
      MediaProbeHelper.probeAudioDurationMs(this.item.id, existingPath).then((dur: number) => {
        if (dur > 0) {
          this.probedDurationMs = dur;
        }
      }).catch(() => {});
      return;
    }
    // Prefetch compact audio files in background to reveal real duration immediately
    if (this.item.size <= 8 * 1024 * 1024) {
      const hostCtx = this.getUIContext().getHostContext();
      AttachmentPickerHelper.ensureCachedFilePath(hostCtx, this.item.id, this.item.name)
        .then((localPath: string) => {
          if (localPath.length > 0) {
            return MediaProbeHelper.probeAudioDurationMs(this.item.id, localPath);
          }
          return 0;
        })
        .then((dur: number) => {
          if (dur > 0) {
            this.probedDurationMs = dur;
          }
        })
        .catch(() => {});
    }
  }

  private isThisActive(): boolean {
    return this.player.isActive(this.item.id);
  }

  private isThisPlaying(): boolean {
    return this.isThisActive() && this.player.isPlaying;
  }

  private isThisLoading(): boolean {
    return this.preparingFile || (this.isThisActive() && this.player.isLoading);
  }

  private resolveProgress(): number {
    return this.player.progressFraction(this.item.id);
  }

  private resolveTimeLabel(): string {
    const activeDur: number = this.isThisActive() && this.player.durationMs > 0
      ? this.player.durationMs
      : this.probedDurationMs;
    if (this.isThisActive() && (this.player.isPlaying || this.player.currentTimeMs > 0)) {
      const curStr: string = FormatUtil.formatDurationMs(this.player.currentTimeMs);
      if (activeDur > 0) {
        return `${curStr} / ${FormatUtil.formatDurationMs(activeDur)}`;
      }
      return curStr;
    }
    if (activeDur > 0) {
      return FormatUtil.formatDurationMs(activeDur);
    }
    return FormatUtil.fileSize(this.item.size);
  }

  private async handleTogglePlay(): Promise<void> {
    if (this.preparingFile) {
      return;
    }
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    let localPath: string = AttachmentPickerHelper.getInstantCachedPath(this.item.id);
    if (localPath.length === 0) {
      this.preparingFile = true;
      try {
        const hostCtx = this.getUIContext().getHostContext();
        localPath = await AttachmentPickerHelper.ensureCachedFilePath(hostCtx, this.item.id, this.item.name);
      } catch (err) {
        localPath = '';
      } finally {
        this.preparingFile = false;
      }
    }
    if (localPath.length === 0) {
      this.session.showSnack('音频加载失败，请重试', 'warning');
      return;
    }
    await this.player.togglePlay(this.item.id, localPath);
  }

  private handleWaveSeek(localX: number): void {
    if (this.waveWidthVp <= 0 || !this.isThisActive()) {
      return;
    }
    const frac: number = Math.max(0, Math.min(1, localX / this.waveWidthVp));
    this.player.seekToFraction(this.item.id, frac);
  }

  build() {
    Row({ space: 11 }) {
      // Circular Play / Pause button (brand interactive accent)
      Stack({ alignContent: Alignment.Center }) {
        if (this.isThisLoading()) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.boxStyle.accentOnBrand)
        } else {
          LucideIcon({
            name: this.isThisPlaying() ? 'pause' : 'play',
            iconSize: 16,
            tintColor: this.boxStyle.accentOnBrand
          })
            .translate({ x: this.isThisPlaying() ? 0 : 1.5 })
        }
      }
      .width(38)
      .height(38)
      .borderRadius(19)
      .backgroundColor(this.boxStyle.accentIconColor)
      .responseRegion({ x: -5, y: -5, width: 48, height: 48 })
      .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
      .accessibilityText(this.isThisPlaying() ? `暂停音频 ${this.item.name}` : `播放音频 ${this.item.name}`)
      .onClick(() => {
        this.handleTogglePlay().catch(() => {});
      })

      // Interactive waveform + title & duration
      Column({ space: 5 }) {
        Row({ space: 3 }) {
          ForEach(this.waveBars, (barH: number, idx: number) => {
            Column()
              .layoutWeight(1)
              .height(barH)
              .borderRadius(1.5)
              .backgroundColor(((idx + 0.5) / this.waveBars.length) <= this.resolveProgress()
                ? this.boxStyle.accentIconColor
                : this.boxStyle.waveInactiveColor)
              .opacity(((idx + 0.5) / this.waveBars.length) <= this.resolveProgress()
                ? 1.0
                : this.boxStyle.waveInactiveOpacity)
          }, (_h: number, idx: number) => `ab_${this.item.id}_${idx}`)
        }
        .width('100%')
        .height(22)
        .alignItems(VerticalAlign.Center)
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const w: number = Number(newVal.width);
          if (Number.isFinite(w) && w > 20) {
            this.waveWidthVp = w;
          }
        })
        .onClick((evt: ClickEvent) => {
          if (this.isThisActive()) {
            this.handleWaveSeek(evt.x);
          } else {
            this.handleTogglePlay().catch(() => {});
          }
        })

        Row({ space: 8 }) {
          Text(this.item.name)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.boxStyle.titleColor)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(this.resolveTimeLabel())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.isThisPlaying() ? this.boxStyle.accentIconColor : this.boxStyle.subtitleColor)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .maxLines(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.handleTogglePlay().catch(() => {});
        })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .id(`nuonuo_audio_att_card_${this.item.id}`)
    .width('100%')
    .constraintSize({ minWidth: this.widthBounds.minWidth, maxWidth: this.widthBounds.maxWidth })
    .padding({ left: 10, right: 14, top: 10, bottom: 10 })
    .backgroundColor(this.boxStyle.surfaceBg)
    .borderRadius(CHAT_ATTACHMENT_AUDIO_RADIUS_VP)
    .border({ width: this.boxStyle.borderWidth, color: this.boxStyle.borderColor })
    .shadow(this.boxStyle.boxShadow)
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * Standalone document/file preview card for non-media chat attachments.
 * - Shares unified neutral surface, hairline border, and visible soft external shadow for both senders.
 * - Supports 2-line wrapping filenames cleanly on narrow & wide screens without clipping shadows.
 * - Tapping opens full-screen ArtifactPreviewPage with preview, file details, and actions.
 */
@ComponentV2
struct ChatFilePreviewCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param item: AttachmentItem;
  @Param rowMetrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();

  private readonly session: SessionStore = StoreHub.get().session;

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  @Computed
  get cardLayout(): FileCardLayoutSpec {
    return computeFileCardLayout(this.rowMetrics.rowWidthVp);
  }

  private openFullScreen(): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    AppRouter.get().openArtifactPreview(this.item.id, this.item.name, this.item.size, this.item.mime);
  }

  build() {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({
          name: FormatUtil.fileIconName(this.item.mime, this.item.name),
          iconSize: 18,
          tintColor: this.boxStyle.accentIconColor
        })
      }
      .width(36)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.boxStyle.accentBadgeBg)

      Column({ space: 2 }) {
        Text(FormatUtil.middleTruncate(this.item.name, 26))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.boxStyle.titleColor)
          .lineHeight(this.theme.fs(17))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${FormatUtil.fileExtension(this.item.name)} · ${FormatUtil.fileSize(this.item.size)}`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontColor(this.boxStyle.subtitleColor)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .constraintSize({ maxWidth: this.cardLayout.textMaxWidth })
      .alignItems(HorizontalAlign.Start)
    }
    .id(`nuonuo_file_att_card_${this.item.id}`)
    .constraintSize({ maxWidth: this.cardLayout.cardMaxWidth })
    .padding({ left: 10, right: 14, top: 10, bottom: 10 })
    .backgroundColor(this.boxStyle.surfaceBg)
    .borderRadius(CHAT_ATTACHMENT_CARD_RADIUS_VP)
    .border({ width: this.boxStyle.borderWidth, color: this.boxStyle.borderColor })
    .shadow(this.boxStyle.boxShadow)
    .alignItems(VerticalAlign.Center)
    .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
    .accessibilityText(`预览文件 ${this.item.name}`)
    .onClick(() => {
      this.openFullScreen();
    })
  }
}

/**
 * Unified chat message attachment renderer aligned with Nuonuo Porcelain Daylight & Grok OLED chat surfaces:
 * - Single image/video: adaptive unclipped elevation frame + clipped inner media layer.
 * - Multi-media albums (2+): single unified bordered & shadowed album card with crisp shadow-free inner tiles
 *   so grid gutters never accumulate dirty stacked shadows.
 * - Audio files: inline Audio Player UI Card with interactive waveform & direct playback.
 * - Documents/other files: compact multi-line-safe preview card with unified surface, border, and shadow.
 * - Both user and assistant attachments use the exact same neutral container surface & shadow.
 */
@ComponentV2
export struct ChatAttachmentList {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param items: Array<AttachmentItem>;
  @Param alignEnd: boolean = false;

  @Local private measuredRowWidthVp: number = 0;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly rowMetrics: ChatAttachmentRowMetrics = new ChatAttachmentRowMetrics();

  aboutToAppear(): void {
    this.syncRowMetrics();
  }

  @Monitor('winUtil.windowWidthVp')
  onWindowWidthChanged(): void {
    this.syncRowMetrics();
  }

  private syncRowMetrics(): void {
    this.rowMetrics.updateRowWidth(this.resolveAvailableWidthVp());
  }

  @Computed
  get boxStyle(): ChatAttachmentBoxStyle {
    return resolveChatAttachmentBoxStyle(this.theme);
  }

  private resolveAvailableWidthVp(): number {
    if (this.measuredRowWidthVp > 0) {
      return this.measuredRowWidthVp;
    }
    return Math.max(200, Math.min(608, this.winUtil.windowWidthVp - 32));
  }

  private getMediaItems(): Array<AttachmentItem> {
    const out: Array<AttachmentItem> = [];
    for (let i: number = 0; i < this.items.length; i++) {
      const it: AttachmentItem = this.items[i];
      if (FormatUtil.isImageAttachment(it.mime, it.name) || FormatUtil.isVideoAttachment(it.mime, it.name)) {
        out.push(it);
      }
    }
    return out;
  }

  private getAudioItems(): Array<AttachmentItem> {
    const out: Array<AttachmentItem> = [];
    for (let i: number = 0; i < this.items.length; i++) {
      const it: AttachmentItem = this.items[i];
      if (FormatUtil.isAudioAttachment(it.mime, it.name)) {
        out.push(it);
      }
    }
    return out;
  }

  private getOtherFileItems(): Array<AttachmentItem> {
    const out: Array<AttachmentItem> = [];
    for (let i: number = 0; i < this.items.length; i++) {
      const it: AttachmentItem = this.items[i];
      if (!FormatUtil.isImageAttachment(it.mime, it.name) &&
        !FormatUtil.isVideoAttachment(it.mime, it.name) &&
        !FormatUtil.isAudioAttachment(it.mime, it.name)) {
        out.push(it);
      }
    }
    return out;
  }

  private resolveGridLayout(mediaCount: number): MediaGridLayoutSpec {
    return computeMediaGridLayout(mediaCount, this.resolveAvailableWidthVp());
  }

  private chunkMediaRows(mediaList: Array<AttachmentItem>, cols: number): Array<Array<AttachmentItem>> {
    const rows: Array<Array<AttachmentItem>> = [];
    for (let i: number = 0; i < mediaList.length; i += cols) {
      const row: Array<AttachmentItem> = [];
      for (let j: number = i; j < Math.min(i + cols, mediaList.length); j++) {
        row.push(mediaList[j]);
      }
      rows.push(row);
    }
    return rows;
  }

  private resolveGridContainerId(mediaList: Array<AttachmentItem>): string {
    const firstId: string = mediaList.length > 0 ? mediaList[0].id : 'empty';
    return `nuonuo_media_grid_${firstId}`;
  }

  build() {
    if (this.items.length > 0) {
      Column({ space: 8 }) {
        // 1. Images & videos: standalone adaptive frame OR unified multi-tile album card (single outer shadow)
        if (this.getMediaItems().length === 1) {
          if (FormatUtil.isVideoAttachment(this.getMediaItems()[0].mime, this.getMediaItems()[0].name)) {
            ChatVideoPreviewTile({
              item: this.getMediaItems()[0],
              mediaCount: 1,
              rowMetrics: this.rowMetrics
            })
          } else {
            ChatImagePreviewTile({
              item: this.getMediaItems()[0],
              mediaCount: 1,
              rowMetrics: this.rowMetrics
            })
          }
        } else if (this.getMediaItems().length >= 2) {
          Column({ space: this.resolveGridLayout(this.getMediaItems().length).gap }) {
            ForEach(
              this.chunkMediaRows(
                this.getMediaItems(),
                this.resolveGridLayout(this.getMediaItems().length).columns
              ),
              (rowItems: Array<AttachmentItem>, _rIdx: number) => {
                Row({ space: this.resolveGridLayout(this.getMediaItems().length).gap }) {
                  ForEach(rowItems, (att: AttachmentItem) => {
                    if (FormatUtil.isVideoAttachment(att.mime, att.name)) {
                      ChatVideoPreviewTile({
                        item: att,
                        mediaCount: this.getMediaItems().length,
                        rowMetrics: this.rowMetrics
                      })
                    } else {
                      ChatImagePreviewTile({
                        item: att,
                        mediaCount: this.getMediaItems().length,
                        rowMetrics: this.rowMetrics
                      })
                    }
                  }, (att: AttachmentItem) => att.id)
                }
                .justifyContent(FlexAlign.Start)
              },
              (rowItems: Array<AttachmentItem>, rIdx: number) =>
                `mrow_${rIdx}_${rowItems.length}_${this.getMediaItems().length}_${rowItems.length > 0 ? rowItems[0].id : ''}`
            )
          }
          .id(this.resolveGridContainerId(this.getMediaItems()))
          .padding(this.resolveGridLayout(this.getMediaItems().length).padding)
          .constraintSize({ maxWidth: this.resolveGridLayout(this.getMediaItems().length).albumMaxWidth })
          .backgroundColor(this.boxStyle.surfaceBg)
          .borderRadius(this.resolveGridLayout(this.getMediaItems().length).outerRadius)
          .border({ width: this.boxStyle.borderWidth, color: this.boxStyle.borderColor })
          .shadow(this.boxStyle.boxShadow)
          .alignItems(HorizontalAlign.Start)
        }

        // 2. Inline audio player UI cards
        ForEach(this.getAudioItems(), (att: AttachmentItem) => {
          ChatAudioAttachmentCard({
            item: att,
            rowMetrics: this.rowMetrics
          })
        }, (att: AttachmentItem) => `aud_${att.id}`)

        // 3. Standalone document / file preview cards
        ForEach(this.getOtherFileItems(), (att: AttachmentItem) => {
          ChatFilePreviewCard({
            item: att,
            rowMetrics: this.rowMetrics
          })
        }, (att: AttachmentItem) => `doc_${att.id}`)
      }
      .width('100%')
      .padding({ top: 1, bottom: 3 })
      .alignItems(this.alignEnd ? HorizontalAlign.End : HorizontalAlign.Start)
      .onAreaChange((_oldVal: Area, newVal: Area) => {
        const nextW: number = Number(newVal.width);
        if (Number.isFinite(nextW) && nextW > 0 && Math.abs(this.measuredRowWidthVp - nextW) >= 0.5) {
          this.measuredRowWidthVp = Math.floor(nextW * 10) / 10;
          this.rowMetrics.updateRowWidth(this.measuredRowWidthVp);
        }
      })
    }
  }
}
