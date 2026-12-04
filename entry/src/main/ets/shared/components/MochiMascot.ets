import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { MochiStatus } from '../../core/api/Models';
import { NUONUO_THEME_KEY, NuonuoPalette, NuonuoTheme } from '../theme/NuonuoTheme';

/**
 * Official Nuonuo Figma Mochi Mascot with API 26 HDS PointLight halo and lifecycle-aware breath.
 * - IDLE / SLEEP mount ZERO glow nodes (pure stillness, OLED power-friendly).
 * - Night Quiet mode halves pointLight intensity; emitter strictly omits sourceType.
 */
@ComponentV2
export struct MochiMascot {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param status: string = MochiStatus.IDLE;
  @Param orbSize: number = 48;
  @Param fillContainer: boolean = false;
  @Param enableGlow: boolean = true;
  @Param reduceMotion: boolean = false;
  @Param themeOverride: NuonuoPalette | null = null;

  @Local private componentActive: boolean = true;
  @Local private breathUp: boolean = false;
  private breathTimerId: number = -1;

  aboutToAppear(): void {
    this.syncBreathLoop();
  }

  aboutToDisappear(): void {
    this.stopBreathLoop();
  }

  @ComponentActive
  onBecomeActive(): void {
    this.componentActive = true;
    this.syncBreathLoop();
  }

  @ComponentInactive
  onBecomeInactive(): void {
    this.componentActive = false;
    this.stopBreathLoop();
  }

  @Monitor('status', 'reduceMotion')
  onStatusChanged(): void {
    this.syncBreathLoop();
  }

  private isAnimatedStatus(): boolean {
    return this.status === MochiStatus.WORKING ||
      this.status === MochiStatus.THINKING ||
      this.status === MochiStatus.RECORDING ||
      this.status === MochiStatus.SPEAKING ||
      this.status === MochiStatus.ALERT ||
      this.status === MochiStatus.LISTENING;
  }

  private syncBreathLoop(): void {
    this.stopBreathLoop();
    if (!this.componentActive || this.reduceMotion || !this.isAnimatedStatus()) {
      this.breathUp = false;
      return;
    }
    const intervalMs: number = this.status === MochiStatus.RECORDING ? 520 : 1200;
    this.breathTimerId = setInterval(() => {
      this.breathUp = !this.breathUp;
    }, intervalMs);
  }

  private stopBreathLoop(): void {
    if (this.breathTimerId >= 0) {
      clearInterval(this.breathTimerId);
      this.breathTimerId = -1;
    }
  }

  private resolveMochiAsset(): Resource {
    if (this.status === MochiStatus.WORKING ||
      this.status === MochiStatus.THINKING ||
      this.status === MochiStatus.RECORDING ||
      this.status === MochiStatus.SPEAKING) {
      return $r('app.media.mochi_working');
    }
    if (this.status === MochiStatus.ALERT || this.status === MochiStatus.LISTENING) {
      return $r('app.media.mochi_waiting');
    }
    if (this.status === MochiStatus.SLEEP) {
      return $r('app.media.mochi_sleep');
    }
    return $r('app.media.mochi_idle');
  }

  private shouldMountGlow(): boolean {
    if (!this.enableGlow || !this.componentActive) {
      return false;
    }
    return this.isAnimatedStatus();
  }

  private activeTheme(): NuonuoPalette {
    return this.themeOverride !== null ? this.themeOverride : this.theme;
  }

  private resolveGlowColor(): string {
    const t: NuonuoPalette = this.activeTheme();
    if (this.status === MochiStatus.ALERT) {
      return t.danger;
    }
    if (this.status === MochiStatus.RECORDING) {
      return t.brand;
    }
    return t.mochiHalo;
  }

  private resolveGlowIntensity(): number {
    const base: number = this.status === MochiStatus.RECORDING || this.status === MochiStatus.ALERT
      ? 0.9
      : 0.65;
    return this.activeTheme().isDark ? base * 0.5 : base;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.shouldMountGlow()) {
        Column()
          .width(this.fillContainer ? '100%' : this.orbSize)
          .height(this.fillContainer ? '100%' : this.orbSize)
          .borderRadius(this.orbSize / 2)
          .visualEffect(new hdsEffect.HdsEffectBuilder()
            .pointLight({
              options: {
                color: this.resolveGlowColor(),
                intensity: this.resolveGlowIntensity(),
                height: Math.round(this.orbSize * 0.6),
                bloom: this.activeTheme().isDark ? 0.25 : 0.45
              }
            })
            .buildEffect())
      }

      Image(this.resolveMochiAsset())
        .width(this.fillContainer ? '100%' : this.orbSize)
        .height(this.fillContainer ? '100%' : this.orbSize)
        .objectFit(ImageFit.Contain)
        .syncLoad(true)
        .draggable(false)
        .scale({
          x: this.breathUp ? 1.05 : 1.0,
          y: this.breathUp ? 1.05 : 1.0
        })
        .animation({
          duration: this.status === MochiStatus.RECORDING ? 480 : 1050,
          curve: Curve.EaseInOut
        })
    }
    .width(this.fillContainer ? '100%' : this.orbSize)
    .height(this.fillContainer ? '100%' : this.orbSize)
  }
}
