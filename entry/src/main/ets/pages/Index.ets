import { WithEnv } from '@kit.ArkUI';
import { LIGHTBOX_ROOT_ID, MediaLightboxStore } from '../core/store/MediaLightboxStore';
import { SessionStore } from '../core/store/SessionStore';
import { StoreHub } from '../core/store/StoreHub';
import { NuonuoShell } from '../features/shell/NuonuoShell';
import { WelcomeView } from '../features/welcome/WelcomeView';
import { MediaLightboxOverlay } from '../shared/components/MediaLightboxOverlay';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette
} from '../shared/theme/NuonuoTheme';

/**
 * Single root ArkUI V2 page mounting API 26 WithEnv(FONT_SCALE) + V2 @Provider theme.
 * Routes strictly to unpaired Porcelain White WelcomeView unless authenticated or localPreviewMode enabled.
 */
@Entry
@ComponentV2
struct Index {
  @Local private session: SessionStore = StoreHub.get().session;
  @Provider(NUONUO_THEME_KEY) theme: NuonuoPalette = StoreHub.get().session.palette;

  aboutToAppear(): void {
    NuonuoFont.ensureSerifLoaded();
  }

  @Monitor('session.palette')
  onPaletteChange(): void {
    this.theme = this.session.palette;
  }

  onBackPress(): boolean {
    if (MediaLightboxStore.get().handleBackPress()) {
      return true;
    }
    return this.session.handleCompanionBackPress();
  }

  build() {
    WithEnv() {
      Stack() {
        if (this.session.authenticated || this.session.localPreviewMode) {
          NuonuoShell()
        } else {
          WelcomeView()
        }
        MediaLightboxOverlay()
      }
      .id(LIGHTBOX_ROOT_ID)
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme.canvas)
    }
    .env(WritableEnvKey.FONT_SCALE, this.session.palette.fontScale)
  }
}
