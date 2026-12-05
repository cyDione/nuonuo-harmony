import { webview } from '@kit.ArkWeb';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { ArtifactItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MarkdownTextView } from '../../shared/components/MarkdownTextView';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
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
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { AttachmentPickerHelper } from '../chat/AttachmentPickerHelper';

/**
 * Sandboxed Artifact & Chat Attachment Preview destination.
 * Security redline: NEVER passes accessToken or refreshToken in URL queries.
 * - Images (`.png`, `.jpg`, `.webp`, `.gif`, `.svg`): rendered natively from Bearer-authenticated sandbox cache.
 * - Markdown / text / JSON / CSV: rendered natively via SelectionContainer-enabled MarkdownTextView.
 * - HTML / PDF: loaded inside sandboxed ArkWeb via a 30-second single-path temporary ticket (`POST /v1/auth/resource-ticket`).
 * - Includes 1-tap system DocumentViewPicker save-to-device button.
 */
@ComponentV2
export struct ArtifactPreviewPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param artifactId: string;
  @Param title: string = '成果预览';

  @Local private loading: boolean = true;
  @Local private saving: boolean = false;
  @Local private errorText: string = '';
  @Local private cachedImageUri: string = '';
  @Local private ticketUrl: string = '';
  @Local private plainText: string = '';
  @Local private previewMode: string = 'web'; // 'image' | 'text' | 'web'

  private readonly companion: CompanionStore = StoreHub.get().companion;
  private readonly session: SessionStore = StoreHub.get().session;
  private readonly webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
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

  private resolvePreviewMode(meta: ArtifactItem | null, fileName: string): string {
    if (FormatUtil.isImageAttachment('', fileName)) {
      return 'image';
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
    try {
      const meta: ArtifactItem | null = this.findArtifactMeta();
      const fileName: string = this.resolveEffectiveName(meta);
      const mode: string = this.resolvePreviewMode(meta, fileName);
      this.previewMode = mode;

      if (mode === 'image') {
        const hostCtx = this.getUIContext().getHostContext();
        const uri: string = await AttachmentPickerHelper.ensureCachedFileUri(hostCtx, this.artifactId, fileName);
        if (uri.length === 0) {
          throw new Error('无法加载图片预览');
        }
        this.cachedImageUri = uri;
      } else if (mode === 'text') {
        this.plainText = await this.companion.fetchArtifactText(this.artifactId);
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
    const meta: ArtifactItem | null = this.findArtifactMeta();
    const fileName: string = this.resolveEffectiveName(meta);
    const hostCtx = this.getUIContext().getHostContext();
    AttachmentPickerHelper.saveAttachmentToDevice(hostCtx, this.artifactId, fileName)
      .finally(() => {
        this.saving = false;
      });
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          if (this.loading) {
            Column({ space: NuonuoSpace.MD }) {
              LoadingProgress()
                .width(36)
                .height(36)
                .color(this.theme.brand)
              Text('正在加载…')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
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
                .fontColor(this.theme.textSecondary)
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
          } else if (this.previewMode === 'image' && this.cachedImageUri.length > 0) {
            Scroll() {
              Column() {
                Image(this.cachedImageUri)
                  .width('100%')
                  .constraintSize({ maxWidth: 680, maxHeight: 680 })
                  .objectFit(ImageFit.Contain)
                  .padding(NuonuoSpace.MD)
                  .backgroundColor(this.theme.card)
                  .borderRadius(NuonuoRadius.LG)
                  .border({ width: 0.85, color: this.theme.hairline })
              }
              .width('100%')
              .padding({
                left: NuonuoSpace.BASE,
                right: NuonuoSpace.BASE,
                top: 72 + WindowUtil.get().topSafeAreaVp,
                bottom: 96 + WindowUtil.get().bottomSafeAreaVp
              })
              .alignItems(HorizontalAlign.Center)
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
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
                bottom: 96 + WindowUtil.get().bottomSafeAreaVp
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
            .padding({ top: 56 + WindowUtil.get().topSafeAreaVp })
          }
        }
        .width('100%')
        .height('100%')

        // Floating porcelain Save pill at bottom
        Row({ space: 8 }) {
          LucideIcon({ name: 'arrow_down', iconSize: 16, tintColor: this.theme.onBrand })
          Text(this.saving ? '正在保存…' : '保存到本地')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
        }
        .height(42)
        .padding({ left: 20, right: 20 })
        .margin({ bottom: 20 + WindowUtil.get().bottomSafeAreaVp })
        .backgroundColor(this.theme.brand)
        .borderRadius(NuonuoRadius.PILL)
        .shadow(this.theme.cardShadow())
        .enabled(!this.saving)
        .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
        .onClick(() => {
          this.saveToDevice();
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme.canvas)
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.title
        }
      },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
