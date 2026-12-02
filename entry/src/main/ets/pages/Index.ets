import { WithEnv } from '@kit.ArkUI';
import { StoreHub } from '../core/store/StoreHub';
import { SessionStore } from '../core/store/SessionStore';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../shared/theme/NuonuoTheme';

/**
 * Minimal compilable root mounting API 26 WithEnv (FONT_SCALE) + ArkUI V2 @Provider/@Consumer theme.
 * Replaced by full WelcomeView + HdsNavigation/HdsTabs NuonuoShell in Child Task 3.
 */
@ComponentV2
struct BootstrapRootStub {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  private readonly session: SessionStore = StoreHub.get().session;

  build() {
    Column({ space: NuonuoSpace.BASE }) {
      Image($r('app.media.mochi_idle'))
        .width(88)
        .height(88)
        .objectFit(ImageFit.Contain)

      Text(this.session.getAssistantName())
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(NuonuoTypeScale.HERO_SERIF))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)

      Row({ space: NuonuoSpace.SM }) {
        Image($r('app.media.ic_lucide_sparkles'))
          .width(16)
          .height(16)
          .supportSvg2(false)
          .fillColor(this.theme.brand)

        Text(this.session.authenticated ? '已连接到糯糯服务端' : '糯糯已就绪，等待配对连接')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.theme.canvas)
  }
}

@Entry
@ComponentV2
struct Index {
  @Local session: SessionStore = StoreHub.get().session;
  @Provider(NUONUO_THEME_KEY) theme: NuonuoPalette = StoreHub.get().session.palette;

  @Monitor('session.palette')
  onPaletteChange(): void {
    this.theme = this.session.palette;
  }

  build() {
    WithEnv() {
      BootstrapRootStub()
    }
    .env(WritableEnvKey.FONT_SCALE, this.session.palette.fontScale)
  }
}
