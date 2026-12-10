import { curves, UIContext, UIUtils } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { vibrator } from '@kit.SensorServiceKit';

export type NuonuoHapticKind = 'soft' | 'confirm' | 'success' | 'warning';

/**
 * Unified HarmonyOS API 26 motion tokens, transition builders, and restrained haptic feedback.
 * - All TransitionEffect chains place `.animation(param)` on the FIRST effect so it propagates down
 *   through `.combine(...)` per Huawei ArkUI spec (`ts-transition-animation-component`).
 * - ArkUI V2 `animateTo` mutations use `UIUtils.applySync` inside `animateTo` so V2 asynchronous
 *   dirty-marking commits end frames synchronously into the animation transaction (`arkts-new-applysync`).
 * - Zero Curve.EaseIn on exits: exits are faster than enters and start immediately.
 * - 100% reduceMotion compliant: collapses movement & scale to a crisp 120ms opacity fade.
 */
export class NuonuoMotion {
  public static readonly DURATION_EXIT_MS: number = 110;
  public static readonly DURATION_ENTER_MS: number = 200;
  public static readonly DURATION_REDUCED_MS: number = 120;
  public static readonly DURATION_TAB_MS: number = 220;
  public static readonly DURATION_LIVE_MSG_MS: number = 180;
  public static readonly DURATION_ACTIVITY_RAIL_MS: number = 220;
  public static readonly DURATION_ACTIVITY_FADE_MS: number = 200;

  private static lastReplyDeliveredHapticMs: number = 0;
  private static lastReplyStreamHapticMs: number = 0;

  /**
   * Synchronously commits an ArkUI V2 state mutation (for pre-animation start frames)
   * with safe fallback if called outside an active UI context.
   */
  public static applySyncSafe(mutate: () => void): void {
    try {
      UIUtils.applySync(mutate);
    } catch (err) {
      mutate();
    }
  }

  /**
   * Executes an ArkUI V2 state mutation inside `UIContext.animateTo` with `UIUtils.applySync`
   * so `@Local` / `@Trace` updates are synchronously captured as the animation's end frame.
   * Never call from inside an already-running `UIUtils.applySync` callback.
   */
  public static animateV2(uiContext: UIContext, param: AnimateParam, mutate: () => void): void {
    try {
      uiContext.animateTo(param, () => {
        UIUtils.applySync(mutate);
      });
    } catch (err) {
      mutate();
    }
  }

  public static snappySpring(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { curve: curves.springMotion(0.26, 0.82) };
  }

  public static smoothSpring(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { curve: curves.springMotion(0.32, 0.86) };
  }

  public static gentleSpring(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { curve: curves.springMotion(0.38, 0.88) };
  }

  /** Calm, critically-damped flow curve (zero bounce, zero overshoot) for Activity step shifts & folds. */
  public static activityFlowCurve(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { duration: 260, curve: Curve.FastOutSlowIn };
  }

  /** Smooth downward hairline extension curve (`scaleY: 0 -> 1` anchored at top, zero bounce). */
  public static activityRailCurve(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { duration: NuonuoMotion.DURATION_ACTIVITY_RAIL_MS, curve: Curve.FastOutSlowIn };
  }

  /** Calm crossfade curve for Activity icon dissolve, step arrival, and status transitions (zero pop). */
  public static activityFadeCurve(reduceMotion: boolean = false): AnimateParam {
    return {
      duration: reduceMotion ? NuonuoMotion.DURATION_REDUCED_MS : 240,
      curve: Curve.FastOutSlowIn
    };
  }

  /** Backward-compatible alias mapping to calm non-bouncy Activity flow curve. */
  public static activityStageSpring(reduceMotion: boolean = false): AnimateParam {
    return NuonuoMotion.activityFlowCurve(reduceMotion);
  }

  /** Backward-compatible alias mapping to calm non-bouncy Activity fade curve. */
  public static activityPopSpring(reduceMotion: boolean = false): AnimateParam {
    return NuonuoMotion.activityFadeCurve(reduceMotion);
  }

  /** Backward-compatible alias for downward/vertical rail extension. */
  public static activityRailAnimation(reduceMotion: boolean = false): AnimateParam {
    return NuonuoMotion.activityRailCurve(reduceMotion);
  }

  /** Crisp crossfade curve for Activity text & status swaps. */
  public static activityCrossfade(reduceMotion: boolean = false): AnimateParam {
    return {
      duration: reduceMotion ? NuonuoMotion.DURATION_REDUCED_MS : NuonuoMotion.DURATION_ACTIVITY_FADE_MS,
      curve: Curve.FastOutSlowIn
    };
  }

  public static tabPageAnimation(reduceMotion: boolean = false): AnimateParam {
    if (reduceMotion) {
      return { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut };
    }
    return { duration: NuonuoMotion.DURATION_TAB_MS, curve: Curve.FastOutSlowIn };
  }

  public static colorAnimation(reduceMotion: boolean = false): AnimateParam {
    return {
      duration: reduceMotion ? 90 : 200,
      curve: Curve.FastOutSlowIn
    };
  }

  /**
   * Native API 18+ ClickEffect for static-size cards (subtle 0.975 scale, zero layout jitter).
   * Never attach to dynamically resizing containers or controls that already define scale stateStyles.
   */
  public static clickCard(reduceMotion: boolean = false): ClickEffect | null {
    if (reduceMotion) {
      return null;
    }
    return { level: ClickEffectLevel.LIGHT, scale: 0.975 };
  }

  /** Native ClickEffect for primary/secondary capsule buttons (0.95 scale). */
  public static clickButton(reduceMotion: boolean = false): ClickEffect | null {
    if (reduceMotion) {
      return null;
    }
    return { level: ClickEffectLevel.LIGHT, scale: 0.95 };
  }

  /** Native ClickEffect for compact circular icon buttons & pills (0.92 scale). */
  public static clickIcon(reduceMotion: boolean = false): ClickEffect | null {
    if (reduceMotion) {
      return null;
    }
    return { level: ClickEffectLevel.MIDDLE, scale: 0.92 };
  }

  /** Pure calm opacity dissolve (zero scale pop, zero bounce) for icon state swaps and pills. */
  public static calmFadeTransition(reduceMotion: boolean = false): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({
        duration: reduceMotion ? NuonuoMotion.DURATION_REDUCED_MS : 240,
        curve: Curve.FastOutSlowIn
      }),
      TransitionEffect.OPACITY.animation({
        duration: reduceMotion ? NuonuoMotion.DURATION_REDUCED_MS : 180,
        curve: Curve.FastOutSlowIn
      })
    );
  }

  /** Smooth fade-in on typing start, instant clean handoff (zero overlap) when streaming/reply arrives. */
  public static typingSlotTransition(reduceMotion: boolean = false): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({
        duration: reduceMotion ? NuonuoMotion.DURATION_REDUCED_MS : 180,
        curve: Curve.FastOutSlowIn
      }),
      TransitionEffect.IDENTITY
    );
  }

  /** Smooth pure-opacity dissolve inside fixed circular icon wells (zero bounce / scale pop). */
  public static iconMorphTransition(reduceMotion: boolean = false): TransitionEffect {
    return NuonuoMotion.calmFadeTransition(reduceMotion);
  }

  /** Smooth pure-opacity reveal for status pills, durations, and action buttons (zero scale pop). */
  public static pillRevealTransition(reduceMotion: boolean = false): TransitionEffect {
    return NuonuoMotion.calmFadeTransition(reduceMotion);
  }

  /** Directional horizontal crossfade for titles, Companion 3-tabs, and Feed/Progress segments. */
  public static horizontalSwitchTransition(direction: number, reduceMotion: boolean = false): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    const dir: number = direction >= 0 ? 1 : -1;
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_ENTER_MS, delay: 24, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ x: dir * 12 })),
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_EXIT_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ x: -dir * 8 }))
    );
  }

  /** Asymmetric micro-scale crossfade for miniBar row mode transitions (zero Curve.EaseIn). */
  public static rowCrossfadeTransition(reduceMotion: boolean = false): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_ENTER_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 })),
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_EXIT_MS, curve: Curve.FastOutSlowIn })
    );
  }

  /** Smooth expandable section / drawer reveal (never scale(0)). */
  public static drawerRevealTransition(reduceMotion: boolean = false): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_ENTER_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: -6 }))
        .combine(TransitionEffect.scale({ x: 0.985, y: 0.985 })),
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_EXIT_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: -4 }))
    );
  }

  /** Floating action button / badge reveal (scroll-to-bottom ↓, voice cancel hint, send/Mochi swap). */
  public static floatingButtonTransition(reduceMotion: boolean = false, translateY: number = 6): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ curve: curves.springMotion(0.26, 0.82) })
        .combine(TransitionEffect.scale({ x: 0.86, y: 0.86 }))
        .combine(TransitionEffect.translate({ y: translateY })),
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_EXIT_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.90, y: 0.90 }))
        .combine(TransitionEffect.translate({ y: translateY }))
    );
  }

  /**
   * Subtle entrance for a single newly sent or newly received live chat bubble (<= 180ms).
   * Strictly skipped for history loads, conversation switches, and recycled rows.
   */
  public static liveMessageTransition(isUser: boolean, reduceMotion: boolean = false): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_LIVE_MSG_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.translate({ y: 6 }))
        .combine(TransitionEffect.scale({
          x: 0.98,
          y: 0.98,
          centerX: isUser ? '100%' : '0%',
          centerY: '100%'
        })),
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_EXIT_MS, curve: Curve.FastOutSlowIn })
    );
  }

  /** Smooth card insert/dismiss transition (pending approval ticket, dismissed idea card). */
  public static cardPresenceTransition(reduceMotion: boolean = false): TransitionEffect {
    if (reduceMotion) {
      return TransitionEffect.OPACITY.animation({
        duration: NuonuoMotion.DURATION_REDUCED_MS,
        curve: Curve.EaseOut
      });
    }
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY
        .animation({ duration: NuonuoMotion.DURATION_ENTER_MS, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.97, y: 0.97 }))
        .combine(TransitionEffect.translate({ y: 8 })),
      TransitionEffect.OPACITY
        .animation({ duration: 140, curve: Curve.FastOutSlowIn })
        .combine(TransitionEffect.scale({ x: 0.96, y: 0.96 }))
    );
  }

  /** Resolves the system preset haptic effectId for a semantic feedback kind. */
  public static resolveHapticEffectId(kind: NuonuoHapticKind): string {
    if (kind === 'confirm') {
      return vibrator.HapticFeedback.EFFECT_HARD;
    }
    if (kind === 'success') {
      return vibrator.HapticFeedback.EFFECT_NOTICE_SUCCESS;
    }
    if (kind === 'warning') {
      return vibrator.HapticFeedback.EFFECT_NOTICE_WARNING;
    }
    return vibrator.HapticFeedback.EFFECT_SOFT;
  }

  /**
   * Restrained system haptic feedback for high-value actions only (voice start/cancel, approval, send, pair).
   * Checks hardware support via isSupportEffectSync and respects system touch-feedback toggle via usage: 'touch'.
   */
  public static haptic(kind: NuonuoHapticKind, reduceMotion: boolean = false): void {
    if (reduceMotion) {
      return;
    }
    try {
      const effectId: string = NuonuoMotion.resolveHapticEffectId(kind);
      if (!vibrator.isSupportEffectSync(effectId)) {
        return;
      }
      vibrator.startVibration(
        {
          type: 'preset',
          effectId: effectId,
          count: 1,
          intensity: kind === 'soft' ? 60 : 85
        },
        {
          id: 0,
          usage: 'touch'
        }
      ).catch(() => {});
    } catch (err) {
      // Silently ignore on emulators or devices without linear motor support
    }
  }

  private static isHdHapticAvailable(): boolean {
    try {
      return vibrator.isHdHapticSupported();
    } catch (err) {
      return false;
    }
  }

  private static triggerReplyPresetFallback(): void {
    try {
      const successId: string = vibrator.HapticFeedback.EFFECT_NOTICE_SUCCESS;
      if (vibrator.isSupportEffectSync(successId)) {
        vibrator.startVibration(
          { type: 'preset', effectId: successId, count: 1, intensity: 82 },
          { id: 0, usage: 'communication' }
        ).catch(() => {});
        return;
      }
      const softId: string = vibrator.HapticFeedback.EFFECT_SOFT;
      if (vibrator.isSupportEffectSync(softId)) {
        vibrator.startVibration(
          { type: 'preset', effectId: softId, count: 1, intensity: 65 },
          { id: 0, usage: 'touch' }
        ).catch(() => {});
      }
    } catch (err) {
      // Silently ignore on emulators or devices without linear motor support
    }
  }

  /**
   * HarmonyOS API 26 3D / HD tactile vibration for assistant reply delivery.
   * Uses VibratorPatternBuilder with a 4-point sculpted frequency/intensity continuous swell
   * followed by a crisp harmonic transient bounce (`usage: 'simulateReality'`), gracefully
   * falling back to system preset haptics on non-HD motors.
   */
  public static replyDelivered3dHaptic(reduceMotion: boolean = false): void {
    if (reduceMotion) {
      return;
    }
    const now: number = Date.now();
    if (now - NuonuoMotion.lastReplyDeliveredHapticMs < 180) {
      return;
    }
    NuonuoMotion.lastReplyDeliveredHapticMs = now;
    const hdSupported: boolean = NuonuoMotion.isHdHapticAvailable();
    hilog.info(0x0000, 'NuonuoHaptic', 'replyDelivered3d hdSupported=%{public}s', hdSupported ? 'true' : 'false');
    if (hdSupported) {
      try {
        const points: Array<vibrator.VibratorCurvePoint> = [
          { time: 0, intensity: 0.16, frequency: -12 },
          { time: 16, intensity: 0.78, frequency: 4 },
          { time: 34, intensity: 0.96, frequency: 12 },
          { time: 48, intensity: 0.22, frequency: -6 }
        ];
        const builder: vibrator.VibratorPatternBuilder = new vibrator.VibratorPatternBuilder();
        builder.addContinuousEvent(0, 48, {
          intensity: 48,
          frequency: 48,
          points: points,
          index: 0
        });
        builder.addTransientEvent(60, {
          intensity: 76,
          frequency: 74,
          index: 0
        });
        const pattern: vibrator.VibratorPattern = builder.build();
        vibrator.startVibration(
          {
            type: 'pattern',
            pattern: pattern
          },
          {
            id: 0,
            usage: 'simulateReality'
          }
        ).catch(() => {
          NuonuoMotion.triggerReplyPresetFallback();
        });
        return;
      } catch (err) {
        // Fall through to preset haptic fallback
      }
    }
    NuonuoMotion.triggerReplyPresetFallback();
  }

  /**
   * Subtle throttled 3D HD transient micro-tap during live assistant reply streaming (`reply.delta`).
   */
  public static replyStreamHaptic(reduceMotion: boolean = false): void {
    if (reduceMotion) {
      return;
    }
    const now: number = Date.now();
    if (now - NuonuoMotion.lastReplyStreamHapticMs < 130) {
      return;
    }
    NuonuoMotion.lastReplyStreamHapticMs = now;
    if (NuonuoMotion.isHdHapticAvailable()) {
      try {
        const builder: vibrator.VibratorPatternBuilder = new vibrator.VibratorPatternBuilder();
        builder.addTransientEvent(0, {
          intensity: 28,
          frequency: 66,
          index: 0
        });
        const pattern: vibrator.VibratorPattern = builder.build();
        vibrator.startVibration(
          {
            type: 'pattern',
            pattern: pattern
          },
          {
            id: 0,
            usage: 'simulateReality'
          }
        ).catch(() => {});
        return;
      } catch (err) {
        // Fall through to preset micro-tap
      }
    }
    try {
      const softId: string = vibrator.HapticFeedback.EFFECT_SOFT;
      if (vibrator.isSupportEffectSync(softId)) {
        vibrator.startVibration(
          { type: 'preset', effectId: softId, count: 1, intensity: 30 },
          { id: 0, usage: 'touch' }
        ).catch(() => {});
      }
    } catch (err) {
      // Silently ignore on emulators or unsupported devices
    }
  }
}
