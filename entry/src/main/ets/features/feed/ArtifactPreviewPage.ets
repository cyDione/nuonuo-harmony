import { pasteboard } from '@kit.BasicServicesKit';
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import {
  ActionBarButton,
  ActionBarStyle,
  BlurStrategy,
  HdsActionBar,
  HdsNavDestination,
  hdsEffect
} from '@kit.UIDesignKit';
import { ArtifactItem } from '../../core/api/Models';
import { AudioAttachmentPlayer } from '../../core/audio/AudioAttachmentPlayer';
import { MediaProbeHelper, VideoMediaMeta } from '../../core/audio/MediaProbeHelper';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon, resolveLucideResource } from '../../shared/components/LucideIcon';
import { MarkdownTextView } from '../../shared/components/MarkdownTextView';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  buildHdsInfoPanelMaterial,
  buildHdsTitleBarStyle,
  isNativeImmersiveMaterialSupported,
  resolveHdsActionBarBgColor,
  resolveHdsActionBarBlurStyle,
  resolveHdsOverlayBlurStyle,
  resolveHdsOverlayTint
} from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { AttachmentPickerHelper } from '../chat/AttachmentPickerHelper';

function buildFullWaveBars(seedKey: string, count: number): Array<number> {
  let hash: number = 2166136261;
  for (let i: number = 0; i < seedKey.length; i++) {
    hash ^= seedKey.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const bars: Array<number> = [];
  for (let i: number = 0; i < count; i++) {
    hash = Math.imul(hash ^ (i * 37 + 13), 16777619);
    const norm: number = ((hash >>> 0) % 1000) / 1000.0;
    const pos: number = (i + 0.5) / count;
    const envelope: number = 0.48 + 0.52 * Math.sin(pos * Math.PI);
    bars.push(Math.max(6, Math.min(34, Math.round((8 + norm * 26) * envelope))));
  }
  return bars;
}

/**
 * Full-screen immersive preview destination for images, videos, audio, documents, and sandboxed web/PDF artifacts.
 * - Image: full-bleed pinch-to-zoom + double-tap zoom + tap-to-toggle HDS HUD (no box/border around photo).
 * - Video: full-bleed native Video player with controls, natural resolution/duration probing.
 * - Audio: studio inline playback stage with interactive waveform scrubbing.
 * - All modes: floating native HDS bottom bar showing file info (format, resolution/duration, size) + Save / Info / Copy actions.
 * - Security redline: media fetched via Bearer header to sandbox cache; ArkWeb uses 30-second single-path temporary ticket.
 */
@ComponentV2
export struct ArtifactPreviewPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param artifactId: string;
  @Param title: string = '成果预览';
  @Param fileSize: number = 0;
  @Param mime: string = '';

  @Local private loading: boolean = true;
  @Local private saving: boolean = false;
  @Local private errorText: string = '';
  @Local private cachedMediaUri: string = '';
  @Local private cachedMediaPath: string = '';
  @Local private ticketUrl: string = '';
  @Local private plainText: string = '';
  @Local private previewMode: string = 'web'; // 'image' | 'video' | 'audio' | 'text' | 'web'

  // File info & HUD state
  @Local private resolvedName: string = '';
  @Local private resolvedMime: string = '';
  @Local private resolvedSize: number = 0;
  @Local private mediaWidth: number = 0;
  @Local private mediaHeight: number = 0;
  @Local private mediaDurationMs: number = 0;
  @Local private showInfoPanel: boolean = false;
  @Local private chromeVisible: boolean = true;

  // Interactive image zoom/pan
  @Local private imgScale: number = 1;
  @Local private imgBaseScale: number = 1;
  @Local private imgOffsetX: number = 0;
  @Local private imgOffsetY: number = 0;
  @Local private panStartX: number = 0;
  @Local private panStartY: number = 0;

  // Audio playback state
  @Local private audioPlayer: AudioAttachmentPlayer = AudioAttachmentPlayer.get();
  @Local private audioWaveWidthVp: number = 240;

  private readonly companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  private readonly webController: webview.WebviewController = new webview.WebviewController();
  private readonly videoController: VideoController = new VideoController();
  private readonly infoActionBtn: ActionBarButton = new ActionBarButton({
    id: 'nuonuo_preview_info_btn',
    baseIcon: resolveLucideResource('info'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    accessibilityText: '文件信息',
    onClick: () => {
      NuonuoMotion.haptic('soft', this.session.reduceMotion);
      this.showInfoPanel = !this.showInfoPanel;
    }
  });
  private readonly copyActionBtn: ActionBarButton = new ActionBarButton({
    baseIcon: resolveLucideResource('copy'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(17),
    accessibilityText: '复制全文',
    onClick: () => {
      this.copyPlainText();
    }
  });
  private readonly saveActionBtn: ActionBarButton = new ActionBarButton({
    id: 'nuonuo_preview_save_btn',
    baseIcon: resolveLucideResource('arrow_down'),
    width: LengthMetrics.vp(40),
    iconSize: LengthMetrics.vp(18),
    accessibilityText: '保存到本地',
    onClick: () => {
      this.saveToDevice();
    }
  });
  private readonly standardActionButtons: Array<ActionBarButton> = [
    this.infoActionBtn,
    this.saveActionBtn
  ];
  private readonly textActionButtons: Array<ActionBarButton> = [
    this.infoActionBtn,
    this.copyActionBtn,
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
  private audioWaveBars: Array<number> = [];

  private resolveEffectiveTheme(): NuonuoPalette {
    return (this.isCinemaDark() && !this.theme.isDark)
      ? NuonuoTheme.DEFAULT_DARK
      : this.theme;
  }

  private syncActionBarAppearance(): void {
    const dark: boolean = this.isCinemaDark();
    const effectiveTheme: NuonuoPalette = this.resolveEffectiveTheme();
    const tier: string = this.session.hdsMaterialTier;
    const barBlur: BlurStyle = resolveHdsActionBarBlurStyle(tier);
    const barBg: ColorMetrics = resolveHdsActionBarBgColor(effectiveTheme, tier);

    this.infoActionBtn.iconFillColor = safeColorMetrics(this.showInfoPanel
      ? this.theme.brand
      : (dark ? '#F4F4F5' : this.theme.textPrimary));
    this.infoActionBtn.backgroundColor = safeColorMetrics(this.showInfoPanel
      ? this.theme.brandSoft
      : (dark ? '#26FFFFFF' : '#1214151A'));
    this.copyActionBtn.iconFillColor = safeColorMetrics(dark ? '#F4F4F5' : this.theme.textPrimary);
    this.copyActionBtn.backgroundColor = safeColorMetrics(dark ? '#26FFFFFF' : '#1214151A');
    this.saveActionBtn.iconFillColor = safeColorMetrics(this.theme.onBrand);
    this.saveActionBtn.backgroundColor = safeColorMetrics(this.theme.brand);
    this.saveActionBtn.enabled = !this.saving;
    this.bottomActionBarStyle.backgroundBlurStyle = barBlur;
    this.bottomActionBarStyle.backgroundColor = barBg;
  }

  @Monitor('session.hdsMaterialTier', 'theme', 'showInfoPanel', 'saving', 'previewMode')
  onActionBarStateChanged(): void {
    this.syncActionBarAppearance();
  }

  aboutToAppear(): void {
    this.audioWaveBars = buildFullWaveBars(this.artifactId || this.title, 32);
    this.syncActionBarAppearance();
    this.loadArtifact();
  }

  private findArtifactMeta(): ArtifactItem | null {
    for (let i: number = 0; i < this.companion.artifacts.length; i++) {
      if (this.companion.artifacts[i].id === this.artifactId) {
        return this.companion.artifacts[i];
      }
    }
    return null;
  }

  private resolveEffectiveName(meta: ArtifactItem | null): string {
    if (meta !== null && meta.name.trim().length > 0) {
      return meta.name.trim();
    }
    return this.title.trim().length > 0 ? this.title.trim() : 'attachment';
  }

  private resolvePreviewMode(meta: ArtifactItem | null, fileName: string, effectiveMime: string): string {
    if (FormatUtil.isImageAttachment(effectiveMime, fileName)) {
      return 'image';
    }
    if (FormatUtil.isVideoAttachment(effectiveMime, fileName)) {
      return 'video';
    }
    if (FormatUtil.isAudioAttachment(effectiveMime, fileName)) {
      return 'audio';
    }
    const lower: string = fileName.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm') || lower.endsWith('.pdf')) {
      return 'web';
    }
    if ((meta !== null && meta.text) ||
      lower.endsWith('.md') || lower.endsWith('.markdown') ||
      lower.endsWith('.txt') || lower.endsWith('.log') ||
      lower.endsWith('.json') || lower.endsWith('.csv') || lower.endsWith('.tsv')) {
      return 'text';
    }
    return 'web';
  }

  private async loadArtifact(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    this.imgScale = 1;
    this.imgBaseScale = 1;
    this.imgOffsetX = 0;
    this.imgOffsetY = 0;
    try {
      const meta: ArtifactItem | null = this.findArtifactMeta();
      const fileName: string = this.resolveEffectiveName(meta);
      const effectiveMime: string = this.mime.trim().length > 0
        ? this.mime.trim()
        : FormatUtil.guessMime(fileName);
      this.resolvedName = fileName;
      this.resolvedMime = effectiveMime;
      if (this.fileSize > 0) {
        this.resolvedSize = this.fileSize;
      } else if (meta !== null && meta.size > 0) {
        this.resolvedSize = meta.size;
      }

      const mode: string = this.resolvePreviewMode(meta, fileName, effectiveMime);
      this.previewMode = mode;

      if (mode === 'image' || mode === 'video' || mode === 'audio') {
        const hostCtx = this.getUIContext().getHostContext();
        const uri: string = await AttachmentPickerHelper.ensureCachedFileUri(hostCtx, this.artifactId, fileName);
        if (uri.length === 0) {
          throw new Error(mode === 'image' ? '无法加载图片预览' : (mode === 'video' ? '无法加载视频文件' : '无法加载音频文件'));
        }
        this.cachedMediaUri = uri;
        this.cachedMediaPath = AttachmentPickerHelper.getInstantCachedPath(this.artifactId);
        const cachedSize: number = AttachmentPickerHelper.getCachedFileSize(this.artifactId);
        if (cachedSize > 0 && this.resolvedSize <= 0) {
          this.resolvedSize = cachedSize;
        }
        if (mode === 'video' && this.cachedMediaPath.length > 0) {
          MediaProbeHelper.probeVideoMeta(this.artifactId, this.cachedMediaPath).then((vm: VideoMediaMeta) => {
            if (vm.width > 0 && vm.height > 0) {
              this.mediaWidth = vm.width;
              this.mediaHeight = vm.height;
            }
            if (vm.durationMs > 0) {
              this.mediaDurationMs = vm.durationMs;
            }
          }).catch(() => {});
        } else if (mode === 'audio' && this.cachedMediaPath.length > 0) {
          MediaProbeHelper.probeAudioDurationMs(this.artifactId, this.cachedMediaPath).then((dur: number) => {
            if (dur > 0) {
              this.mediaDurationMs = dur;
            }
          }).catch(() => {});
        }
      } else if (mode === 'text') {
        this.plainText = await this.companion.fetchArtifactText(this.artifactId);
        if (this.resolvedSize <= 0 && this.plainText.length > 0) {
          this.resolvedSize = this.plainText.length;
        }
      } else {
        this.ticketUrl = await this.companion.requestArtifactPreviewUrl(this.artifactId);
      }
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : '无法加载预览，请确认连接正常';
    } finally {
      this.loading = false;
    }
  }

  private saveToDevice(): void {
    if (this.saving) {
      return;
    }
    this.saving = true;
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const fileName: string = this.resolvedName.length > 0 ? this.resolvedName : this.title;
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.saveAttachmentToDevice(hostCtx, this.artifactId, fileName)
      .finally(() => {
        this.saving = false;
      });
  }

  private copyPlainText(): void {
    const body: string = this.plainText.trim();
    if (body.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        NuonuoMotion.haptic('soft', this.session.reduceMotion);
        this.session.showSnack('已复制全部内容', 'neutral');
      }).catch(() => {});
    } catch (err) {
      // ignore clipboard errors
    }
  }

  private buildCompactMetaLine(): string {
    const parts: Array<string> = [];
    const ext: string = FormatUtil.fileExtension(this.resolvedName || this.title);
    if (ext.length > 0) {
      parts.push(ext);
    }
    if (this.mediaWidth > 0 && this.mediaHeight > 0) {
      parts.push(`${this.mediaWidth}×${this.mediaHeight}`);
    }
    const dur: number = this.previewMode === 'audio' && this.audioPlayer.isActive(this.artifactId) && this.audioPlayer.durationMs > 0
      ? this.audioPlayer.durationMs
      : this.mediaDurationMs;
    if (dur > 0) {
      parts.push(FormatUtil.formatDurationMs(dur));
    }
    if (this.resolvedSize > 0) {
      parts.push(FormatUtil.fileSize(this.resolvedSize));
    }
    return parts.join(' · ');
  }

  private isCinemaDark(): boolean {
    return this.previewMode === 'video' || this.theme.isDark;
  }

  private toggleDoubleTapZoom(): void {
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
        .fontColor(this.isCinemaDark() ? '#F4F4F5' : this.theme.textPrimary)
      this.renderInfoRow('名称', this.resolvedName.length > 0 ? this.resolvedName : this.title);
      this.renderInfoRow('格式', `${FormatUtil.fileExtension(this.resolvedName || this.title)} (${this.resolvedMime})`);
      if (this.mediaWidth > 0 && this.mediaHeight > 0) {
        this.renderInfoRow('分辨率', `${this.mediaWidth} × ${this.mediaHeight} px`);
      }
      if (this.mediaDurationMs > 0) {
        this.renderInfoRow('时长', FormatUtil.formatDurationMs(this.mediaDurationMs));
      }
      if (this.resolvedSize > 0) {
        this.renderInfoRow('大小', FormatUtil.fileSize(this.resolvedSize));
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
  }

  @Builder
  private renderSummaryPillBody() {
    Column({ space: 2 }) {
      Text(this.resolvedName.length > 0 ? this.resolvedName : this.title)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(13))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.isCinemaDark() ? '#F4F4F5' : this.theme.textPrimary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.buildCompactMetaLine().length > 0) {
        Text(this.buildCompactMetaLine())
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
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
  }

  private buildInfoPopupOptions(): CustomPopupOptions {
    const dark: boolean = this.isCinemaDark();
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

  private resolveActionButtons(): Array<ActionBarButton> {
    if (this.previewMode === 'text' && this.plainText.trim().length > 0) {
      return this.textActionButtons;
    }
    return this.standardActionButtons;
  }

  @Builder
  private renderBottomBarRow() {
    Row({ space: 10 }) {
      // Frosted file summary pill with HDS border light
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

      // Official HdsActionBar with stable ObservedV2 ActionBarButton instances (zero order swap)
      Column() {
        HdsActionBar({
          startButtons: this.resolveActionButtons(),
          actionBarStyle: this.bottomActionBarStyle,
          blurStrategy: BlurStrategy.ADAPTIVE
        })
      }
      .bindPopup(this.showInfoPanel, this.buildInfoPopupOptions())
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderAudioStage() {
    Column({ space: 20 }) {
      // Disc badge
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({ name: 'music', iconSize: 36, tintColor: this.theme.brand })
      }
      .width(84)
      .height(84)
      .borderRadius(42)
      .backgroundColor(this.theme.brandSoft)

      Column({ space: 4 }) {
        Text(this.resolvedName.length > 0 ? this.resolvedName : this.title)
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(18))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .textAlign(TextAlign.Center)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.buildCompactMetaLine().length > 0) {
          Text(this.buildCompactMetaLine())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
        }
      }
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 24, right: 24 })

      // Interactive 32-bar waveform scrubber
      Column({ space: 8 }) {
        Row({ space: 3 }) {
          ForEach(this.audioWaveBars, (barH: number, idx: number) => {
            Column()
              .layoutWeight(1)
              .height(barH)
              .borderRadius(2)
              .backgroundColor(((idx + 0.5) / this.audioWaveBars.length) <= this.audioPlayer.progressFraction(this.artifactId)
                ? this.theme.brand
                : this.theme.textTertiary)
              .opacity(((idx + 0.5) / this.audioWaveBars.length) <= this.audioPlayer.progressFraction(this.artifactId) ? 1.0 : 0.26)
          }, (_h: number, idx: number) => `fwave_${this.artifactId}_${idx}`)
        }
        .width('100%')
        .height(38)
        .alignItems(VerticalAlign.Center)
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const w: number = Number(newVal.width);
          if (Number.isFinite(w) && w > 20) {
            this.audioWaveWidthVp = w;
          }
        })
        .onClick((evt: ClickEvent) => {
          if (this.audioPlayer.isActive(this.artifactId) && this.audioWaveWidthVp > 0) {
            this.audioPlayer.seekToFraction(this.artifactId, evt.x / this.audioWaveWidthVp);
          } else if (this.cachedMediaPath.length > 0) {
            this.audioPlayer.togglePlay(this.artifactId, this.cachedMediaPath).catch(() => {});
          }
        })

        Row() {
          Text(FormatUtil.formatDurationMs(
            this.audioPlayer.isActive(this.artifactId) ? this.audioPlayer.currentTimeMs : 0
          ))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textSecondary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
          Blank()
          Text(FormatUtil.formatDurationMs(
            this.audioPlayer.isActive(this.artifactId) && this.audioPlayer.durationMs > 0
              ? this.audioPlayer.durationMs
              : this.mediaDurationMs
          ))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
        }
        .width('100%')
      }
      .width('100%')
      .constraintSize({ maxWidth: 340 })
      .padding({ left: 20, right: 20 })

      // Large Play / Pause circle button
      Stack({ alignContent: Alignment.Center }) {
        if (this.audioPlayer.isActive(this.artifactId) && this.audioPlayer.isLoading) {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(this.theme.onBrand)
        } else {
          LucideIcon({
            name: (this.audioPlayer.isActive(this.artifactId) && this.audioPlayer.isPlaying) ? 'pause' : 'play',
            iconSize: 24,
            tintColor: this.theme.onBrand
          })
        }
      }
      .width(60)
      .height(60)
      .borderRadius(30)
      .backgroundColor(this.theme.brand)
      .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
      .onClick(() => {
        if (this.cachedMediaPath.length > 0) {
          NuonuoMotion.haptic('soft', this.session.reduceMotion);
          this.audioPlayer.togglePlay(this.artifactId, this.cachedMediaPath).catch(() => {});
        }
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ bottom: 80 })
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        // Full-bleed preview content
        Column() {
          if (this.loading) {
            Column({ space: NuonuoSpace.MD }) {
              LoadingProgress()
                .width(34)
                .height(34)
                .color(this.theme.brand)
              Text('正在加载…')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.resolveEffectiveTheme().textSecondary)
            }
            .width('100%')
            .height('100%')
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          } else if (this.errorText.length > 0) {
            Column({ space: NuonuoSpace.MD }) {
              LucideIcon({ name: 'shield_alert', iconSize: 28, tintColor: this.theme.danger })
              Text(this.errorText)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.resolveEffectiveTheme().textSecondary)
                .textAlign(TextAlign.Center)
              Button('重新加载')
                .type(ButtonType.Capsule)
                .height(44)
                .padding({ left: 24, right: 24 })
                .fontColor(this.theme.onBrand)
                .backgroundColor(this.theme.brand)
                .onClick(() => {
                  this.loadArtifact();
                })
            }
            .width('100%')
            .height('100%')
            .padding(NuonuoSpace.XL)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          } else if (this.previewMode === 'image' && this.cachedMediaUri.length > 0) {
            // Full-screen borderless pinch-zoomable image stage
            Stack({ alignContent: Alignment.Center }) {
              Image(this.cachedMediaUri)
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .scale({ x: this.imgScale, y: this.imgScale })
                .translate({ x: this.imgOffsetX, y: this.imgOffsetY })
                .draggable(false)
                .onComplete((evt) => {
                  if (evt !== undefined && evt.width > 0 && evt.height > 0) {
                    this.mediaWidth = evt.width;
                    this.mediaHeight = evt.height;
                  }
                })
            }
            .width('100%')
            .height('100%')
            .clip(true)
            .gesture(
              GestureGroup(GestureMode.Parallel,
                TapGesture({ count: 2 })
                  .onAction(() => {
                    this.toggleDoubleTapZoom();
                  }),
                TapGesture({ count: 1 })
                  .onAction(() => {
                    NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFadeCurve(this.session.reduceMotion), () => {
                      this.chromeVisible = !this.chromeVisible;
                      if (!this.chromeVisible) {
                        this.showInfoPanel = false;
                      }
                    });
                  }),
                PinchGesture()
                  .onActionStart(() => {
                    this.imgBaseScale = this.imgScale;
                  })
                  .onActionUpdate((evt: GestureEvent) => {
                    const next: number = Math.max(0.9, Math.min(4.0, this.imgBaseScale * evt.scale));
                    this.imgScale = next;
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
                PanGesture()
                  .onActionStart(() => {
                    this.panStartX = this.imgOffsetX;
                    this.panStartY = this.imgOffsetY;
                  })
                  .onActionUpdate((evt: GestureEvent) => {
                    if (this.imgScale > 1.05) {
                      const limit: number = 220 * this.imgScale;
                      this.imgOffsetX = Math.max(-limit, Math.min(limit, this.panStartX + evt.offsetX));
                      this.imgOffsetY = Math.max(-limit, Math.min(limit, this.panStartY + evt.offsetY));
                    }
                  })
              )
            )
          } else if (this.previewMode === 'video' && this.cachedMediaUri.length > 0) {
            // Full-screen native Video playback stage
            Stack({ alignContent: Alignment.Center }) {
              Video({
                src: this.cachedMediaUri,
                controller: this.videoController
              })
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .autoPlay(true)
                .controls(true)
                .onPrepared((evt) => {
                  if (evt !== undefined && evt.duration > 0) {
                    this.mediaDurationMs = Math.round(evt.duration * 1000);
                  }
                })
            }
            .width('100%')
            .height('100%')
            .padding({
              top: 56 + WindowUtil.get().topSafeAreaVp,
              bottom: 84 + WindowUtil.get().bottomSafeAreaVp
            })
          } else if (this.previewMode === 'audio') {
            this.renderAudioStage();
          } else if (this.previewMode === 'text') {
            Scroll() {
              Column() {
                MarkdownTextView({
                  content: this.plainText,
                  useSerifHeadings: true
                })
              }
              .width('100%')
              .constraintSize({ maxWidth: 720 })
              .padding({
                left: NuonuoSpace.BASE,
                right: NuonuoSpace.BASE,
                top: 64 + WindowUtil.get().topSafeAreaVp,
                bottom: 108 + WindowUtil.get().bottomSafeAreaVp
              })
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
            .align(Alignment.Top)
          } else if (this.ticketUrl.length > 0) {
            Column() {
              Web({ src: this.ticketUrl, controller: this.webController })
                .javaScriptAccess(true)
                .domStorageAccess(false)
                .fileAccess(false)
                .width('100%')
                .layoutWeight(1)
                .backgroundColor(this.theme.card)
            }
            .width('100%')
            .height('100%')
            .padding({
              top: 56 + WindowUtil.get().topSafeAreaVp,
              bottom: 78 + WindowUtil.get().bottomSafeAreaVp
            })
          }
        }
        .width('100%')
        .height('100%')

        // Floating HdsActionBar Info & Actions dock (with native ImmersiveMaterial File Info bindPopup)
        if (!this.loading && this.errorText.length === 0 && (this.chromeVisible || this.previewMode !== 'image')) {
          Column() {
            this.renderBottomBarRow();
          }
          .width('100%')
          .constraintSize({ maxWidth: 640 })
          .padding({
            left: 16,
            right: 16,
            bottom: Math.max(16, WindowUtil.get().bottomSafeAreaVp + 10)
          })
          .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.previewMode === 'video' ? '#000000' : this.theme.canvas)
    }
    .hideTitleBar(!this.chromeVisible && this.previewMode === 'image')
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.previewMode === 'image' ? '' : (this.resolvedName.length > 0 ? this.resolvedName : this.title)
        }
      },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.previewMode === 'video' ? '#000000' : this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
