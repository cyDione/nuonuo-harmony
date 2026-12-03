import { webview } from '@kit.ArkWeb';
import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { ArtifactItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MarkdownTextView } from '../../shared/components/MarkdownTextView';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';

/**
 * Sandboxed Artifact Preview destination.
 * Security redline: NEVER passes accessToken or refreshToken in URL queries.
 * Requests a 30-second single-path temporary ticket via POST /v1/auth/resource-ticket
 * before loading ArkWeb, or fetches text/markdown for SelectionContainer reading.
 */
@ComponentV2
export struct ArtifactPreviewPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param artifactId: string;
  @Param title: string = '成果预览';

  @Local private loading: boolean = true;
  @Local private errorText: string = '';
  @Local private ticketUrl: string = '';
  @Local private plainText: string = '';
  @Local private isTextDocument: boolean = false;

  private readonly companion: CompanionStore = StoreHub.get().companion;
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

  private shouldRenderAsPlainText(meta: ArtifactItem | null): boolean {
    if (meta === null) {
      return false;
    }
    const lower: string = meta.name.toLowerCase();
    if (lower.endsWith('.html') || lower.endsWith('.htm') || lower.endsWith('.svg')) {
      return false;
    }
    return meta.text || lower.endsWith('.md') || lower.endsWith('.txt') || lower.endsWith('.json') || lower.endsWith('.csv');
  }

  private async loadArtifact(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const meta: ArtifactItem | null = this.findArtifactMeta();
      if (this.shouldRenderAsPlainText(meta)) {
        this.isTextDocument = true;
        this.plainText = await this.companion.fetchArtifactText(this.artifactId);
      } else {
        this.isTextDocument = false;
        this.ticketUrl = await this.companion.requestArtifactPreviewUrl(this.artifactId);
      }
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : '无法加载成果预览，请确认连接正常';
    } finally {
      this.loading = false;
    }
  }

  build() {
    HdsNavDestination() {
      Column() {
        if (this.loading) {
          Column({ space: NuonuoSpace.MD }) {
            LoadingProgress()
              .width(36)
              .height(36)
              .color(this.theme.brand)
            Text('正在获取 30 秒安全预览票据…')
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
        } else if (this.isTextDocument) {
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
              bottom: 40 + WindowUtil.get().bottomSafeAreaVp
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
      .backgroundColor(this.theme.canvas)
    }
    .titleBar({
      content: {
        title: {
          mainTitle: this.title
        }
      },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
