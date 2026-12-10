import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import {
  NUONUO_THEME_KEY,
  NuonuoPalette,
  NuonuoTheme
} from '../theme/NuonuoTheme';

/**
 * Minimal 58x30 three-dot wave typing pulse bubble for Chat & SideChat.
 * - Uses native GPU-composited PlayMode.Alternate waves (zero JS setInterval timers).
 * - Automatically pauses when backgrounded or off-tab via @ComponentActive / @ComponentInactive.
 * - Collapses to calm static dots when reduceMotion is enabled.
 */
@ComponentV2
export struct TypingPulseBubble {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param reduceMotion: boolean = false;

  @Local private componentActive: boolean = true;
  @Local private dot0Active: boolean = false;
  @Local private dot1Active: boolean = false;
  @Local private dot2Active: boolean = false;

  private waveToken: number = 0;

  aboutToAppear(): void {
    this.syncWave();
  }

  aboutToDisappear(): void {
    this.waveToken += 1;
  }

  @ComponentActive
  onBecomeActive(): void {
    this.componentActive = true;
    this.syncWave();
  }

  @ComponentInactive
  onBecomeInactive(): void {
    this.componentActive = false;
    this.stopWave();
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    this.syncWave();
  }

  private stopWave(): void {
    this.waveToken += 1;
    try {
      this.getUIContext().animateTo(
        { duration: 120, curve: Curve.EaseOut, iterations: 1 },
        () => {
          this.dot0Active = false;
          this.dot1Active = false;
          this.dot2Active = false;
        }
      );
    } catch (err) {
      this.dot0Active = false;
      this.dot1Active = false;
      this.dot2Active = false;
    }
  }

  private syncWave(): void {
    this.waveToken += 1;
    if (!this.componentActive || this.reduceMotion) {
      this.dot0Active = false;
      this.dot1Active = false;
      this.dot2Active = false;
      return;
    }
    const token: number = this.waveToken;
    this.startDotPulse(token, 0, 0);
    this.startDotPulse(token, 1, 140);
    this.startDotPulse(token, 2, 280);
  }

  private startDotPulse(token: number, idx: number, delayMs: number): void {
    try {
      this.getUIContext().animateTo(
        {
          duration: 540,
          delay: delayMs,
          curve: Curve.EaseInOut,
          iterations: -1,
          playMode: PlayMode.Alternate
        },
        () => {
          if (token !== this.waveToken) {
            return;
          }
          if (idx === 0) {
            this.dot0Active = true;
          } else if (idx === 1) {
            this.dot1Active = true;
          } else {
            this.dot2Active = true;
          }
        }
      );
    } catch (err) {
      // ignore if UIContext not yet ready
    }
  }

  private resolveDotOpacity(active: boolean, staticAlpha: number): number {
    if (this.reduceMotion) {
      return staticAlpha;
    }
    return active ? 0.92 : 0.30;
  }

  private resolveDotScale(active: boolean): number {
    if (this.reduceMotion) {
      return 1.0;
    }
    return active ? 1.16 : 0.86;
  }

  private resolveDotTranslateY(active: boolean): number {
    if (this.reduceMotion) {
      return 0;
    }
    return active ? -2.0 : 0.8;
  }

  build() {
    Row({ space: 5 }) {
      Circle()
        .width(6)
        .height(6)
        .fill(this.theme.textSecondary)
        .opacity(this.resolveDotOpacity(this.dot0Active, 0.45))
        .scale({ x: this.resolveDotScale(this.dot0Active), y: this.resolveDotScale(this.dot0Active) })
        .translate({ y: this.resolveDotTranslateY(this.dot0Active) })

      Circle()
        .width(6)
        .height(6)
        .fill(this.theme.textSecondary)
        .opacity(this.resolveDotOpacity(this.dot1Active, 0.85))
        .scale({ x: this.resolveDotScale(this.dot1Active), y: this.resolveDotScale(this.dot1Active) })
        .translate({ y: this.resolveDotTranslateY(this.dot1Active) })

      Circle()
        .width(6)
        .height(6)
        .fill(this.theme.textSecondary)
        .opacity(this.resolveDotOpacity(this.dot2Active, 0.45))
        .scale({ x: this.resolveDotScale(this.dot2Active), y: this.resolveDotScale(this.dot2Active) })
        .translate({ y: this.resolveDotTranslateY(this.dot2Active) })
    }
    .width(58)
    .height(30)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.theme.assistantBubble)
    .borderRadius({ topLeft: 15, topRight: 15, bottomRight: 15, bottomLeft: 5 })
    .border({ width: 0.85, color: this.theme.assistantBubbleBorder })
    .shadow(this.theme.cardShadow())
  }
}
