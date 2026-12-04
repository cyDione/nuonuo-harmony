import { ComponentActive, ComponentInactive } from '@kit.ArkUI';

/**
 * Self-contained 120fps GPU-composited indeterminate progress bar.
 * Isolated in its own @ComponentV2 so parent data refreshes (SSE events, 1s timers,
 * step list updates) NEVER restart or freeze its running PlayMode.Alternate glide.
 */
@ComponentV2
export struct LiveIndeterminateBar {
  @Param barColor: string = '#C83B4E';
  @Param trackColor: string = '#22C83B4E';
  @Param barHeight: number = 3;
  @Param reduceMotion: boolean = false;

  @Local private trackWidthVp: number = 220;
  @Local private offsetVp: number = 0;

  private isBarActive: boolean = true;
  private animRunning: boolean = false;
  private animToken: number = 0;
  private startTimerId: number = -1;

  aboutToAppear(): void {
    this.isBarActive = true;
    this.scheduleStart();
  }

  aboutToDisappear(): void {
    this.isBarActive = false;
    this.stopAnim(false);
  }

  @ComponentActive
  onBarActive(): void {
    this.isBarActive = true;
    this.scheduleStart();
  }

  @ComponentInactive
  onBarInactive(): void {
    this.isBarActive = false;
    this.stopAnim(true);
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopAnim(true);
    } else {
      this.scheduleStart();
    }
  }

  private clearStartTimer(): void {
    if (this.startTimerId >= 0) {
      clearTimeout(this.startTimerId);
      this.startTimerId = -1;
    }
  }

  private resolveIndicatorWidth(): number {
    return Math.max(48, Math.round(this.trackWidthVp * 0.36));
  }

  private resolveMaxShift(): number {
    return Math.max(24, this.trackWidthVp - this.resolveIndicatorWidth());
  }

  private stopAnim(resetVisual: boolean): void {
    this.clearStartTimer();
    this.animToken += 1;
    this.animRunning = false;
    if (resetVisual) {
      try {
        this.getUIContext().animateTo({ duration: 120, curve: Curve.EaseOut, iterations: 1 }, () => {
          this.offsetVp = this.reduceMotion ? Math.round(this.resolveMaxShift() * 0.45) : 0;
        });
      } catch (err) {
        this.offsetVp = 0;
      }
    }
  }

  private scheduleStart(): void {
    if (!this.isBarActive || this.reduceMotion) {
      this.stopAnim(true);
      return;
    }
    if (this.animRunning) {
      return;
    }
    this.clearStartTimer();
    const token: number = ++this.animToken;
    this.offsetVp = 0;
    // Defer 16ms so ArkUI commits the initial 0vp frame before launching the infinite GPU sweep.
    this.startTimerId = setTimeout(() => {
      this.startTimerId = -1;
      if (!this.isBarActive || this.reduceMotion || token !== this.animToken) {
        return;
      }
      this.animRunning = true;
      try {
        this.getUIContext().animateTo(
          {
            duration: 1150,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          },
          () => {
            if (token === this.animToken) {
              this.offsetVp = this.resolveMaxShift();
            }
          }
        );
      } catch (err) {
        this.animRunning = false;
      }
    }, 16);
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      Row()
        .width('100%')
        .height(this.barHeight)
        .borderRadius(this.barHeight / 2)
        .backgroundColor(this.trackColor)

      Row()
        .width(this.resolveIndicatorWidth())
        .height(this.barHeight)
        .borderRadius(this.barHeight / 2)
        .backgroundColor(this.barColor)
        .translate({
          x: this.reduceMotion ? Math.round(this.resolveMaxShift() * 0.45) : this.offsetVp
        })
    }
    .width('100%')
    .height(this.barHeight)
    .clip(true)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const nextWidth: number = Number(newVal.width);
      if (Number.isFinite(nextWidth) && nextWidth > 40 && Math.abs(nextWidth - this.trackWidthVp) > 8) {
        this.trackWidthVp = nextWidth;
        if (this.isBarActive && !this.reduceMotion) {
          this.animRunning = false;
          this.scheduleStart();
        }
      }
    })
  }
}

/**
 * Self-contained GPU pulsing live status dot (immune to parent state refreshes).
 */
@ComponentV2
export struct LivePulseDot {
  @Param dotColor: string = '#C83B4E';
  @Param dotSize: number = 6.5;
  @Param reduceMotion: boolean = false;

  @Local private pulseHigh: boolean = false;

  private isDotActive: boolean = true;
  private animRunning: boolean = false;
  private animToken: number = 0;
  private startTimerId: number = -1;

  aboutToAppear(): void {
    this.isDotActive = true;
    this.scheduleStart();
  }

  aboutToDisappear(): void {
    this.isDotActive = false;
    this.stopAnim();
  }

  @ComponentActive
  onDotActive(): void {
    this.isDotActive = true;
    this.scheduleStart();
  }

  @ComponentInactive
  onDotInactive(): void {
    this.isDotActive = false;
    this.stopAnim();
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopAnim();
    } else {
      this.scheduleStart();
    }
  }

  private stopAnim(): void {
    if (this.startTimerId >= 0) {
      clearTimeout(this.startTimerId);
      this.startTimerId = -1;
    }
    this.animToken += 1;
    this.animRunning = false;
    this.pulseHigh = false;
  }

  private scheduleStart(): void {
    if (!this.isDotActive || this.reduceMotion) {
      this.stopAnim();
      return;
    }
    if (this.animRunning) {
      return;
    }
    const token: number = ++this.animToken;
    this.pulseHigh = false;
    this.startTimerId = setTimeout(() => {
      this.startTimerId = -1;
      if (!this.isDotActive || this.reduceMotion || token !== this.animToken) {
        return;
      }
      this.animRunning = true;
      try {
        this.getUIContext().animateTo(
          {
            duration: 900,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          },
          () => {
            if (token === this.animToken) {
              this.pulseHigh = true;
            }
          }
        );
      } catch (err) {
        this.animRunning = false;
      }
    }, 16);
  }

  build() {
    Circle()
      .width(this.dotSize)
      .height(this.dotSize)
      .fill(this.dotColor)
      .opacity(this.reduceMotion ? 0.9 : (this.pulseHigh ? 1.0 : 0.32))
  }
}
