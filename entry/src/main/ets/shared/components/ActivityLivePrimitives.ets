import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { NuonuoMotion } from '../theme/NuonuoMotion';
import { NuonuoFont } from '../theme/NuonuoTheme';
import { LucideIcon } from './LucideIcon';

/**
 * Calm, natural native GPU-animated semantic Lucide icon for active Activity steps & cards.
 * - Uses 100% single-file Lucide SVGs (zero Canvas hand-drawing).
 * - ZERO bouncing, ZERO vertical jumping, ZERO scale pumping:
 *     - `settings`  : slow continuous silky rotation (3600ms linear)
 *     - `search`    : gentle horizontal reading sweep (-1.3vp <-> +1.3vp) + soft luminance breath
 *     - `globe`     : gentle steady tilt drift (-6° <-> +6°) + soft luminance breath
 *     - `terminal` / `file_text` / `sparkles` / `book_open` / `activity` :
 *                     serene luminous opacity breathing (0.50 <-> 1.0, scale locked at 1.0)
 * - Icon-name changes dissolve smoothly via pure opacity (zero scale pop).
 * - Automatically pauses on @ComponentInactive and collapses to calm static icon on reduceMotion.
 */
@ComponentV2
export struct LiveSemanticIcon {
  @Param iconName: string = 'activity';
  @Param tintColor: string = '#C83B4E';
  @Param wellColor: string = '#20C83B4E';
  @Param wellSize: number = 28;
  @Param iconSize: number = 15;
  @Param reduceMotion: boolean = false;

  @Local private activeIconName: string = 'activity';
  @Local private glyphSwapOpacity: number = 1;
  @Local private phaseHigh: boolean = false;
  @Local private spinAngle: number = 0;

  private isIconActive: boolean = true;
  private animRunning: boolean = false;
  private animToken: number = 0;
  private startTimerId: number = -1;
  private swapTimerId: number = -1;

  aboutToAppear(): void {
    this.isIconActive = true;
    this.activeIconName = this.iconName;
    this.glyphSwapOpacity = 1;
    this.scheduleStart();
  }

  aboutToDisappear(): void {
    this.isIconActive = false;
    this.clearSwapTimer();
    this.stopAnim(false);
  }

  @ComponentActive
  onIconActive(): void {
    this.isIconActive = true;
    this.scheduleStart();
  }

  @ComponentInactive
  onIconInactive(): void {
    this.isIconActive = false;
    this.stopAnim(true);
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    this.stopAnim(true);
    this.scheduleStart();
  }

  @Monitor('iconName')
  onIconNameChanged(): void {
    const nextName: string = this.iconName;
    if (nextName === this.activeIconName) {
      return;
    }
    this.clearSwapTimer();
    const token: number = ++this.animToken;
    this.stopAnim(false);
    if (this.reduceMotion) {
      this.activeIconName = nextName;
      this.glyphSwapOpacity = 1;
      return;
    }
    // Calm pure-opacity dissolve between icons (zero scale pop).
    this.swapTimerId = setTimeout(() => {
      this.swapTimerId = -1;
      if (token !== this.animToken || !this.isIconActive) {
        return;
      }
      NuonuoMotion.animateV2(this.getUIContext(), { duration: 120, curve: Curve.FastOutSlowIn }, () => {
        this.glyphSwapOpacity = 0;
      });
      this.swapTimerId = setTimeout(() => {
        this.swapTimerId = -1;
        if (token !== this.animToken || !this.isIconActive) {
          return;
        }
        NuonuoMotion.applySyncSafe(() => {
          this.activeIconName = nextName;
          this.phaseHigh = false;
          this.spinAngle = 0;
        });
        NuonuoMotion.animateV2(this.getUIContext(), { duration: 180, curve: Curve.FastOutSlowIn }, () => {
          this.glyphSwapOpacity = 1;
        });
        this.scheduleStart();
      }, 125);
    }, 0);
  }

  private clearStartTimer(): void {
    if (this.startTimerId >= 0) {
      clearTimeout(this.startTimerId);
      this.startTimerId = -1;
    }
  }

  private clearSwapTimer(): void {
    if (this.swapTimerId >= 0) {
      clearTimeout(this.swapTimerId);
      this.swapTimerId = -1;
    }
  }

  private stopAnim(resetVisual: boolean): void {
    this.clearStartTimer();
    this.animToken += 1;
    this.animRunning = false;
    if (resetVisual) {
      this.startTimerId = setTimeout(() => {
        this.startTimerId = -1;
        NuonuoMotion.animateV2(this.getUIContext(), { duration: 160, curve: Curve.EaseOut, iterations: 1 }, () => {
          this.phaseHigh = false;
          this.spinAngle = 0;
        });
      }, 0);
    }
  }

  private scheduleStart(): void {
    if (!this.isIconActive || this.reduceMotion) {
      this.stopAnim(true);
      return;
    }
    if (this.animRunning) {
      return;
    }
    this.clearStartTimer();
    const token: number = ++this.animToken;
    this.startTimerId = setTimeout(() => {
      this.startTimerId = -1;
      if (!this.isIconActive || this.reduceMotion || token !== this.animToken) {
        return;
      }
      NuonuoMotion.applySyncSafe(() => {
        this.phaseHigh = false;
        this.spinAngle = 0;
      });
      this.animRunning = true;
      const targetName: string = this.activeIconName;
      if (targetName === 'settings') {
        NuonuoMotion.animateV2(
          this.getUIContext(),
          {
            duration: 3600,
            curve: Curve.Linear,
            iterations: -1,
            playMode: PlayMode.Normal
          },
          () => {
            if (token === this.animToken) {
              this.spinAngle = 360;
            }
          }
        );
      } else {
        const durationMs: number = targetName === 'globe' ? 1600 : (targetName === 'search' ? 1400 : 1250);
        NuonuoMotion.animateV2(
          this.getUIContext(),
          {
            duration: durationMs,
            curve: Curve.EaseInOut,
            iterations: -1,
            playMode: PlayMode.Alternate
          },
          () => {
            if (token === this.animToken) {
              this.phaseHigh = true;
            }
          }
        );
      }
    }, 16);
  }

  private resolveIconTranslateX(): number {
    if (this.reduceMotion || this.activeIconName !== 'search') {
      return 0;
    }
    return this.phaseHigh ? 1.3 : -1.3;
  }

  private resolveIconRotate(): number {
    if (this.reduceMotion) {
      return 0;
    }
    if (this.activeIconName === 'settings') {
      return this.spinAngle;
    }
    if (this.activeIconName === 'globe') {
      return this.phaseHigh ? 6 : -6;
    }
    return 0;
  }

  private resolveIconBreathOpacity(): number {
    if (this.reduceMotion || this.activeIconName === 'settings') {
      return 1.0;
    }
    if (this.activeIconName === 'search' || this.activeIconName === 'globe') {
      return this.phaseHigh ? 1.0 : 0.68;
    }
    return this.phaseHigh ? 1.0 : 0.50;
  }

  private resolveHaloOpacity(): number {
    if (this.reduceMotion) {
      return 0.85;
    }
    return this.phaseHigh ? 0.92 : 0.50;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Circle()
        .width(this.wellSize)
        .height(this.wellSize)
        .fill(this.wellColor)
        .opacity(this.resolveHaloOpacity())

      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({
          name: this.activeIconName,
          iconSize: this.iconSize,
          tintColor: this.tintColor
        })
      }
      .opacity(this.resolveIconBreathOpacity() * this.glyphSwapOpacity)
      .translate({ x: this.resolveIconTranslateX(), y: 0 })
      .rotate({ angle: this.resolveIconRotate() })
    }
    .width(this.wellSize)
    .height(this.wellSize)
    .renderGroup(true)
  }
}

/**
 * Calm vertical rolling ticker for live internal tools (L1 card & L2 preparing row).
 * Uses critically-damped `Curve.FastOutSlowIn` (zero spring overshoot/bounce) with `UIUtils.applySync`.
 */
@ComponentV2
export struct VerticalToolReel {
  @Param text: string = '';
  @Param textColor: string = '#8E8E93';
  @Param fontSize: number = 12;
  @Param monospace: boolean = true;
  @Param reduceMotion: boolean = false;

  @Local private currentText: string = '';
  @Local private previousText: string = '';
  @Local private showPrevious: boolean = false;
  @Local private currentOffsetY: number = 0;
  @Local private currentOpacity: number = 1;
  @Local private prevOffsetY: number = 0;
  @Local private prevOpacity: number = 0;

  private rollToken: number = 0;
  private startTimerId: number = -1;
  private cleanupTimerId: number = -1;

  aboutToAppear(): void {
    this.currentText = this.text;
    this.currentOffsetY = 0;
    this.currentOpacity = 1;
  }

  aboutToDisappear(): void {
    this.clearTimers();
    this.rollToken += 1;
  }

  @Monitor('text')
  onTextChanged(): void {
    const incoming: string = this.text.trim();
    if (incoming.length === 0 || incoming === this.currentText) {
      return;
    }
    this.clearTimers();
    const token: number = ++this.rollToken;

    if (this.currentText.length === 0 || this.reduceMotion) {
      this.showPrevious = false;
      this.previousText = '';
      this.currentText = incoming;
      this.currentOffsetY = 0;
      this.currentOpacity = 1;
      return;
    }

    const outgoing: string = this.currentText;
    this.startTimerId = setTimeout(() => {
      this.startTimerId = -1;
      if (token !== this.rollToken) {
        return;
      }
      NuonuoMotion.applySyncSafe(() => {
        this.previousText = outgoing;
        this.showPrevious = true;
        this.prevOffsetY = 0;
        this.prevOpacity = 1;
        this.currentText = incoming;
        this.currentOffsetY = 12;
        this.currentOpacity = 0;
      });
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFadeCurve(false), () => {
        if (token === this.rollToken) {
          this.prevOffsetY = -12;
          this.prevOpacity = 0;
          this.currentOffsetY = 0;
          this.currentOpacity = 1;
        }
      });
    }, 0);

    this.cleanupTimerId = setTimeout(() => {
      this.cleanupTimerId = -1;
      if (token === this.rollToken) {
        this.showPrevious = false;
        this.previousText = '';
      }
    }, 280);
  }

  private clearTimers(): void {
    if (this.startTimerId >= 0) {
      clearTimeout(this.startTimerId);
      this.startTimerId = -1;
    }
    if (this.cleanupTimerId >= 0) {
      clearTimeout(this.cleanupTimerId);
      this.cleanupTimerId = -1;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Start }) {
      if (this.showPrevious && this.previousText.length > 0) {
        Text(this.previousText)
          .fontFamily(this.monospace ? 'monospace' : NuonuoFont.SANS)
          .fontSize(this.fontSize)
          .fontColor(this.textColor)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .translate({ y: this.prevOffsetY })
          .opacity(this.prevOpacity)
      }

      Text(this.currentText)
        .fontFamily(this.monospace ? 'monospace' : NuonuoFont.SANS)
        .fontSize(this.fontSize)
        .fontColor(this.textColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .translate({ y: this.currentOffsetY })
        .opacity(this.currentOpacity)
    }
    .width('100%')
    .height(20)
    .clip(true)
  }
}

/**
 * Pure sequential fade text component (out -> swap -> in, zero translate bounce & zero CJK glyph overlap).
 */
@ComponentV2
export struct SmoothCrossfadeText {
  @Param text: string = '';
  @Param fontColor: string = '#1C1C1E';
  @Param fontSize: number = 14;
  @Param fontWeight: FontWeight = FontWeight.Medium;
  @Param fontFamily: string = NuonuoFont.SANS;
  @Param tabularNums: boolean = false;
  @Param reduceMotion: boolean = false;

  @Local private displayText: string = '';
  @Local private textOpacity: number = 1;

  private swapToken: number = 0;
  private outTimerId: number = -1;
  private inTimerId: number = -1;

  aboutToAppear(): void {
    this.displayText = this.text;
    this.textOpacity = 1;
  }

  aboutToDisappear(): void {
    this.clearTimers();
    this.swapToken += 1;
  }

  @Monitor('text')
  onTextChanged(): void {
    const incoming: string = this.text;
    if (incoming === this.displayText) {
      return;
    }
    this.clearTimers();
    const token: number = ++this.swapToken;
    if (this.displayText.length === 0) {
      this.displayText = incoming;
      this.textOpacity = 1;
      return;
    }

    const outMs: number = this.reduceMotion ? 60 : 90;
    const inMs: number = this.reduceMotion ? 90 : 150;

    this.outTimerId = setTimeout(() => {
      this.outTimerId = -1;
      if (token !== this.swapToken) {
        return;
      }
      NuonuoMotion.animateV2(this.getUIContext(), { duration: outMs, curve: Curve.FastOutSlowIn }, () => {
        if (token === this.swapToken) {
          this.textOpacity = 0;
        }
      });
      this.inTimerId = setTimeout(() => {
        this.inTimerId = -1;
        if (token !== this.swapToken) {
          return;
        }
        NuonuoMotion.applySyncSafe(() => {
          this.displayText = incoming;
          this.textOpacity = 0;
        });
        NuonuoMotion.animateV2(this.getUIContext(), { duration: inMs, curve: Curve.FastOutSlowIn }, () => {
          if (token === this.swapToken) {
            this.textOpacity = 1;
          }
        });
      }, outMs);
    }, 0);
  }

  private clearTimers(): void {
    if (this.outTimerId >= 0) {
      clearTimeout(this.outTimerId);
      this.outTimerId = -1;
    }
    if (this.inTimerId >= 0) {
      clearTimeout(this.inTimerId);
      this.inTimerId = -1;
    }
  }

  build() {
    Text(this.displayText)
      .fontFamily(this.fontFamily)
      .fontSize(this.fontSize)
      .fontWeight(this.fontWeight)
      .fontColor(this.fontColor)
      .fontFeature(this.tabularNums ? NuonuoFont.TABULAR_NUMS : '')
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
      .opacity(this.textOpacity)
      .animation(NuonuoMotion.colorAnimation(this.reduceMotion))
  }
}
