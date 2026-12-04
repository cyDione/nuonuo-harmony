import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { MochiStatus } from '../../core/api/Models';
import { NUONUO_THEME_KEY, NuonuoPalette, NuonuoTheme } from '../theme/NuonuoTheme';

/**
 * Official Nuonuo Figma Mochi Mascot with API 26 HDS PointLight halo and native GPU breathing.
 * - IDLE / SLEEP mount ZERO glow nodes (pure stillness, OLED power-friendly).
 * - Night Quiet mode halves pointLight intensity; emitter strictly omits sourceType.
 * - Uses native PlayMode.Alternate breathing (zero JS setInterval timers) with subtle squash-and-stretch.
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
  @Local private breathPhase: boolean = false;
  private breathToken: number = 0;

  aboutToAppear(): void {
    this.syncBreathLoop();
  }

  aboutToDisappear(): void {
    this.breathToken += 1;
    this.breathPhase = false;
  }

  @ComponentActive
  onBecomeActive(): void {
    this.componentActive = true;
    this.syncBreathLoop();
  }

  @ComponentInactive
  onBecomeInactive(): void {
    this.componentActive = false;
    this.resetBreathSmoothly();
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

  private resetBreathSmoothly(): void {
    this.breathToken += 1;
    try {
      this.getUIContext().animateTo(
        { duration: 180, curve: Curve.EaseOut, iterations: 1 },
        () => {
          this.breathPhase = false;
        }
      );
    } catch (err) {
      this.breathPhase = false;
    }
  }

  private syncBreathLoop(): void {
    if (!this.componentActive || this.reduceMotion || !this.isAnimatedStatus()) {
      this.resetBreathSmoothly();
      return;
    }
    const token: number = ++this.breathToken;
    const durationMs: number = this.status === MochiStatus.RECORDING ? 480 : 1080;
    this.breathPhase = false;
    try {
      this.getUIContext().animateTo(
        {
          duration: durationMs,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        },
        () => {
          if (token !== this.breathToken) {
            return;
          }
          this.breathPhase = true;
        }
      );
    } catch (err) {
      // ignore if UIContext not yet ready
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

  private resolveScaleX(): number {
    if (!this.breathPhase) {
      return 1.0;
    }
    return this.status === MochiStatus.RECORDING ? 1.06 : 1.035;
  }

  private resolveScaleY(): number {
    if (!this.breathPhase) {
      return 1.0;
    }
    return this.status === MochiStatus.RECORDING ? 1.04 : 0.985;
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
          x: this.resolveScaleX(),
          y: this.resolveScaleY()
        })
    }
    .width(this.fillContainer ? '100%' : this.orbSize)
    .height(this.fillContainer ? '100%' : this.orbSize)
  }
}
