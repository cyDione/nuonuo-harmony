import { displaySync } from '@kit.ArkGraphics2D';
import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { hdsEffect } from '@kit.UIDesignKit';
import { MochiStatus } from '../../core/api/Models';
import { NUONUO_THEME_KEY, NuonuoPalette, NuonuoTheme } from '../theme/NuonuoTheme';

const VIEW_W: number = 36.0;
const VIEW_H: number = 26.0;
const COLOR_ALERT_DOT: string = '#F59E0B';

// 27-float unified cubic-bezier topology:
// M(0,1) C(2..7) C(8..13) C(14..19) C(20..25) H(26) Z
const PATH_IDLE_A: Array<number> = [
  9.94, 21.7, 5.91, 21.7, 4.67, 18.6, 4.67, 14.26,
  4.67, 7.75, 9.32, 4.34, 18.0, 4.34,
  26.68, 4.34, 31.33, 7.75, 31.33, 14.26,
  31.33, 18.6, 30.09, 21.7, 26.06, 21.7, 9.94
];

const PATH_IDLE_B: Array<number> = [
  9.2, 21.9, 5.2, 21.9, 4.0, 19.0, 4.0, 15.0,
  4.0, 8.8, 9.0, 5.4, 18.0, 5.4,
  27.0, 5.4, 32.0, 8.8, 32.0, 15.0,
  32.0, 19.0, 30.8, 21.9, 26.8, 21.9, 9.2
];

const PATH_LISTEN_A: Array<number> = [
  10.4, 21.4, 6.2, 21.4, 4.8, 18.2, 5.4, 13.4,
  6.2, 6.8, 10.6, 3.6, 19.2, 3.8,
  27.2, 4.0, 31.2, 7.8, 30.8, 14.2,
  30.4, 18.8, 29.2, 21.4, 25.4, 21.4, 10.4
];

const PATH_LISTEN_B: Array<number> = [
  9.8, 21.6, 5.6, 21.6, 4.4, 18.6, 4.8, 14.0,
  5.4, 7.6, 10.0, 4.4, 18.6, 4.4,
  26.8, 4.4, 31.0, 8.0, 30.6, 14.4,
  30.4, 18.8, 29.2, 21.6, 25.4, 21.6, 9.8
];

const PATH_THINK_A: Array<number> = [
  9.6, 21.6, 5.6, 21.6, 4.4, 18.4, 4.6, 13.8,
  4.8, 7.2, 9.8, 3.6, 18.4, 4.2,
  26.8, 4.8, 31.4, 8.0, 31.0, 14.6,
  30.8, 18.8, 29.6, 21.6, 25.8, 21.6, 9.6
];

const PATH_THINK_B: Array<number> = [
  10.2, 21.6, 6.4, 21.6, 5.0, 18.6, 5.0, 14.4,
  5.0, 8.2, 9.4, 4.6, 17.6, 4.0,
  26.2, 3.4, 31.4, 7.4, 31.2, 14.0,
  31.0, 18.6, 29.8, 21.6, 26.2, 21.6, 10.2
];

const PATH_WORK: Array<number> = [
  9.4, 21.8, 6.0, 21.8, 5.4, 18.8, 5.4, 13.2,
  5.4, 7.6, 6.2, 4.6, 18.0, 4.6,
  29.8, 4.6, 30.6, 7.6, 30.6, 13.2,
  30.6, 18.8, 30.0, 21.8, 26.6, 21.8, 9.4
];

const PATH_SPEAK_A: Array<number> = [
  9.2, 22.0, 5.2, 22.0, 3.9, 19.2, 3.9, 15.2,
  3.9, 9.2, 8.8, 5.8, 18.0, 5.8,
  27.2, 5.8, 32.1, 9.2, 32.1, 15.2,
  32.1, 19.2, 30.8, 22.0, 26.8, 22.0, 9.2
];

const PATH_SPEAK_B: Array<number> = [
  10.6, 21.1, 6.8, 21.1, 5.6, 17.8, 5.6, 13.4,
  5.6, 7.0, 9.8, 3.6, 18.0, 3.6,
  26.2, 3.6, 30.4, 7.0, 30.4, 13.4,
  30.4, 17.8, 29.2, 21.1, 25.4, 21.1, 10.6
];

const PATH_SQUASH: Array<number> = [
  8.2, 22.3, 4.4, 22.3, 3.2, 19.8, 3.2, 16.4,
  3.2, 11.4, 8.6, 8.2, 18.0, 8.2,
  27.4, 8.2, 32.8, 11.4, 32.8, 16.4,
  32.8, 19.8, 31.6, 22.3, 27.8, 22.3, 8.2
];

const PATH_STRETCH: Array<number> = [
  11.4, 20.6, 7.8, 20.6, 6.6, 17.0, 6.6, 12.6,
  6.6, 6.2, 10.6, 2.8, 18.0, 2.8,
  25.4, 2.8, 29.4, 6.2, 29.4, 12.6,
  29.4, 17.0, 28.2, 20.6, 24.6, 20.6, 11.4
];

const PATH_SLEEP_A: Array<number> = [
  6.5, 22.2, 3.6, 22.2, 2.8, 20.3, 2.8, 17.6,
  2.8, 13.6, 8.2, 11.2, 18.0, 11.2,
  27.8, 11.2, 33.2, 13.6, 33.2, 17.6,
  33.2, 20.3, 32.4, 22.2, 29.5, 22.2, 6.5
];

const PATH_SLEEP_B: Array<number> = [
  5.6, 22.4, 2.8, 22.4, 2.0, 20.8, 2.0, 18.4,
  2.0, 14.8, 7.8, 12.6, 18.0, 12.6,
  28.2, 12.6, 34.0, 14.8, 34.0, 18.4,
  34.0, 20.8, 33.2, 22.4, 30.4, 22.4, 5.6
];

function lerpInto(out: Array<number>, a: Array<number>, b: Array<number>, t: number): void {
  for (let i: number = 0; i < 27; i++) {
    out[i] = a[i] + (b[i] - a[i]) * t;
  }
}

function copyInto(out: Array<number>, src: Array<number>): void {
  for (let i: number = 0; i < src.length; i++) {
    out[i] = src[i];
  }
}

function stepSpringVec(
  pos: Array<number>,
  vel: Array<number>,
  target: Array<number>,
  stiffness: number,
  damping: number,
  dt: number
): void {
  for (let i: number = 0; i < pos.length; i++) {
    const acc: number = (target[i] - pos[i]) * stiffness - vel[i] * damping;
    vel[i] += acc * dt;
    pos[i] += vel[i] * dt;
  }
}

function clamp01(v: number): number {
  if (v <= 0) {
    return 0;
  }
  if (v >= 1) {
    return 1;
  }
  return v;
}

/**
 * 8-State Dynamic Mochi Mascot powered by velocity-preserving spring physics + API 26 DisplaySync:
 * - States: idle · listening · thinking · working · speaking · success · error · sleeping
 * - Zero per-frame heap/string allocations: renders 36×26 vector paths directly via CanvasRenderingContext2D.
 * - Strictly respects visibility (onVisibleAreaChange + @ComponentActive/@ComponentInactive) and reduceMotion.
 * - Preserves HDS PointLight halo on active states (zero halo on idle/sleeping for OLED stillness).
 */
@ComponentV2
export struct MochiMascot {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param status: string = MochiStatus.IDLE;
  @Param orbSize: number = 48;
  @Param fillContainer: boolean = false;
  @Param enableGlow: boolean = true;
  @Param reduceMotion: boolean = false;
  @Param voiceLevel: number = 0;
  @Param themeOverride: NuonuoPalette | null = null;
  @Param attachSeq: number = 0;

  @Local private componentActive: boolean = true;

  private readonly renderSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private readonly canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.renderSettings);
  private vsync: displaySync.DisplaySync | null = null;
  private vsyncRunning: boolean = false;
  private appliedExpectedFps: number = 0;
  private canvasReady: boolean = false;
  private visibleRatio: number = 1.0;
  private measuredWidthVp: number = 0;
  private measuredHeightVp: number = 0;

  private activeMode: string = 'idle';
  private stateEnteredAtSec: number = 0;
  private lastFrameSec: number = -1;
  private clockBaseMs: number = Date.now();

  // Persistent spring vectors (survive rapid mid-animation state interrupts with continuous velocity)
  private readonly bodyPos: Array<number> = PATH_IDLE_A.slice();
  private readonly bodyVel: Array<number> = new Array<number>(27).fill(0);
  private readonly bodyTarget: Array<number> = PATH_IDLE_A.slice();

  // b1, b2, b3: [cx, cy, w, h, rx, op] * 3 = 18
  private readonly blobPos: Array<number> = [
    16.45, 12.71, 2.84, 2.84, 1.42, 1.0,
    19.55, 12.71, 0.0, 0.0, 0.0, 0.0,
    22.65, 12.71, 2.84, 2.84, 1.42, 1.0
  ];
  private readonly blobVel: Array<number> = new Array<number>(18).fill(0);
  private readonly blobTarget: Array<number> = [
    16.45, 12.71, 2.84, 2.84, 1.42, 1.0,
    19.55, 12.71, 0.2, 0.2, 0.1, 0.0,
    22.65, 12.71, 2.84, 2.84, 1.42, 1.0
  ];

  // [tx, ty, rotDeg, succOp, errOp, slpOp, ringOp, arcsOp, sparksOp, bangOp, zzzOp] = 11
  private readonly extraPos: Array<number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  private readonly extraVel: Array<number> = new Array<number>(11).fill(0);
  private readonly extraTarget: Array<number> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

  private readonly onVsyncFrame: (info: displaySync.IntervalInfo) => void = (info: displaySync.IntervalInfo) => {
    const nowSec: number = info.timestamp > 0
      ? info.timestamp / 1_000_000_000.0
      : (Date.now() - this.clockBaseMs) / 1000.0;
    this.stepAndRender(nowSec);
  };

  aboutToAppear(): void {
    this.activeMode = MochiMascot.normalizeMode(this.status);
    this.clockBaseMs = Date.now();
    this.lastFrameSec = -1;
    this.stateEnteredAtSec = 0;
    this.snapToModePose(this.activeMode);
    this.initDisplaySync();
    this.syncDisplaySync();
  }

  aboutToDisappear(): void {
    this.teardownDisplaySync();
  }

  @ComponentActive
  onBecomeActive(): void {
    this.componentActive = true;
    this.lastFrameSec = -1;
    this.syncDisplaySync();
    if (this.canvasReady && this.reduceMotion) {
      this.snapToModePose(this.activeMode);
      this.renderVector(0);
    }
  }

  @ComponentInactive
  onBecomeInactive(): void {
    this.componentActive = false;
    this.stopDisplaySync();
  }

  @Monitor('status')
  onStatusChanged(): void {
    const nextMode: string = MochiMascot.normalizeMode(this.status);
    if (nextMode !== this.activeMode) {
      this.activeMode = nextMode;
      if (this.lastFrameSec >= 0) {
        this.stateEnteredAtSec = this.lastFrameSec;
      } else {
        this.stateEnteredAtSec = 0;
      }
    }
    if (this.reduceMotion) {
      this.snapToModePose(this.activeMode);
      if (this.canvasReady) {
        this.renderVector(0);
      }
    } else {
      this.syncDisplaySync();
    }
  }

  @Monitor('reduceMotion')
  onReduceMotionChanged(): void {
    if (this.reduceMotion) {
      this.stopDisplaySync();
      this.snapToModePose(this.activeMode);
      if (this.canvasReady) {
        this.renderVector(0);
      }
    } else {
      this.lastFrameSec = -1;
      this.syncDisplaySync();
    }
  }

  @Monitor('attachSeq')
  onAttachSeqChanged(): void {
    this.visibleRatio = 1.0;
    this.componentActive = true;
    this.lastFrameSec = -1;
    if (this.canvasReady) {
      if (this.reduceMotion) {
        this.snapToModePose(this.activeMode);
        this.renderVector(0);
      } else {
        this.renderVector((Date.now() - this.clockBaseMs) / 1000.0);
        this.syncDisplaySync();
      }
    }
  }

  @Monitor('theme', 'themeOverride')
  onThemeChanged(): void {
    this.renderFrame();
  }

  private renderFrame(): void {
    if (!this.canvasReady) {
      return;
    }
    this.renderVector(this.reduceMotion ? 0 : (Date.now() - this.clockBaseMs) / 1000.0);
  }

  private static normalizeMode(raw: string): string {
    if (raw === MochiStatus.LISTENING || raw === MochiStatus.RECORDING) {
      return 'listening';
    }
    if (raw === MochiStatus.THINKING) {
      return 'thinking';
    }
    if (raw === MochiStatus.WORKING) {
      return 'working';
    }
    if (raw === MochiStatus.SPEAKING) {
      return 'speaking';
    }
    if (raw === MochiStatus.SUCCESS || raw === MochiStatus.HAPPY) {
      return 'success';
    }
    if (raw === MochiStatus.ERROR || raw === MochiStatus.ALERT) {
      return 'error';
    }
    if (raw === MochiStatus.SLEEPING || raw === MochiStatus.SLEEP) {
      return 'sleeping';
    }
    return 'idle';
  }

  private isHighTempoMode(): boolean {
    return this.activeMode !== 'idle' && this.activeMode !== 'sleeping';
  }

  private shouldMountGlow(): boolean {
    if (!this.enableGlow || !this.componentActive) {
      return false;
    }
    return this.isHighTempoMode();
  }

  private activeTheme(): NuonuoPalette {
    return this.themeOverride !== null ? this.themeOverride : this.theme;
  }

  private resolveGlowColor(): string {
    const t: NuonuoPalette = this.activeTheme();
    if (this.activeMode === 'error') {
      return t.danger;
    }
    if (this.activeMode === 'listening' || this.activeMode === 'success') {
      return t.brand;
    }
    return t.mochiHalo;
  }

  private resolveGlowIntensity(): number {
    const base: number = this.activeMode === 'listening' || this.activeMode === 'error'
      ? 0.9
      : 0.65;
    return this.activeTheme().isDark ? base * 0.5 : base;
  }

  private initDisplaySync(): void {
    if (this.vsync !== null) {
      return;
    }
    try {
      const ds: displaySync.DisplaySync = displaySync.create();
      ds.on('frame', this.onVsyncFrame);
      this.vsync = ds;
      this.appliedExpectedFps = 0;
    } catch (err) {
      this.vsync = null;
    }
  }

  private teardownDisplaySync(): void {
    this.stopDisplaySync();
    if (this.vsync !== null) {
      try {
        this.vsync.off('frame', this.onVsyncFrame);
      } catch (err) {
        // ignore teardown error
      }
      this.vsync = null;
    }
  }

  private updateFrameRateTier(settling: boolean): void {
    if (this.vsync === null) {
      return;
    }
    const desiredFps: number = (this.isHighTempoMode() || settling) ? 60 : 30;
    if (this.appliedExpectedFps === desiredFps) {
      return;
    }
    this.appliedExpectedFps = desiredFps;
    try {
      this.vsync.setExpectedFrameRateRange({
        expected: desiredFps,
        min: desiredFps === 60 ? 30 : 24,
        max: desiredFps === 60 ? 120 : 60
      });
    } catch (err) {
      // ignore if device rejects dynamic range
    }
  }

  private syncDisplaySync(): void {
    const shouldRun: boolean = this.canvasReady &&
      this.componentActive &&
      this.visibleRatio > 0.0 &&
      !this.reduceMotion;
    if (!shouldRun) {
      this.stopDisplaySync();
      return;
    }
    this.initDisplaySync();
    if (this.vsync === null) {
      return;
    }
    this.updateFrameRateTier(true);
    if (!this.vsyncRunning) {
      try {
        this.vsync.start();
        this.vsyncRunning = true;
      } catch (err) {
        this.vsyncRunning = false;
      }
    }
  }

  private stopDisplaySync(): void {
    if (this.vsync !== null && this.vsyncRunning) {
      try {
        this.vsync.stop();
      } catch (err) {
        // ignore stop error
      }
    }
    this.vsyncRunning = false;
    this.lastFrameSec = -1;
  }

  private setBlobTarget(
    c1x: number, c1y: number, w1: number, h1: number, r1: number, op1: number,
    c2x: number, c2y: number, w2: number, h2: number, r2: number, op2: number,
    c3x: number, c3y: number, w3: number, h3: number, r3: number, op3: number
  ): void {
    const bt: Array<number> = this.blobTarget;
    bt[0] = c1x; bt[1] = c1y; bt[2] = w1; bt[3] = h1; bt[4] = r1; bt[5] = op1;
    bt[6] = c2x; bt[7] = c2y; bt[8] = w2; bt[9] = h2; bt[10] = r2; bt[11] = op2;
    bt[12] = c3x; bt[13] = c3y; bt[14] = w3; bt[15] = h3; bt[16] = r3; bt[17] = op3;
  }

  private resetExtraTarget(): void {
    for (let i: number = 0; i < 11; i++) {
      this.extraTarget[i] = 0;
    }
  }

  private snapToModePose(mode: string): void {
    this.computeTargets(0.45, 0.45, mode, true);
    copyInto(this.bodyPos, this.bodyTarget);
    copyInto(this.blobPos, this.blobTarget);
    copyInto(this.extraPos, this.extraTarget);
    this.bodyVel.fill(0);
    this.blobVel.fill(0);
    this.extraVel.fill(0);
  }

  private computeTargets(g: number, t: number, mode: string, staticPose: boolean): void {
    this.resetExtraTarget();

    if (mode === 'idle') {
      const br: number = staticPose ? 0 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 3.6));
      lerpInto(this.bodyTarget, PATH_IDLE_A, PATH_IDLE_B, br);
      let gx: number = 0;
      let gy: number = 0;
      let blink: number = 1.0;
      if (!staticPose) {
        const cyc: number = (g % 5.2) / 5.2;
        if (cyc > 0.32 && cyc < 0.52) {
          gx = -1.25;
          gy = -0.2;
        } else if (cyc >= 0.56 && cyc < 0.76) {
          gx = 0.9;
          gy = -0.1;
        }
        if (Math.abs(cyc - 0.20) < 0.022 || Math.abs(cyc - 0.66) < 0.022) {
          blink = 0.12;
        }
      }
      this.setBlobTarget(
        16.45 + gx, 12.71 + gy, 2.84, 2.84 * blink, 1.42, 1.0,
        19.55 + gx, 12.71 + gy, 0.2, 0.2, 0.1, 0.0,
        22.65 + gx, 12.71 + gy, 2.84, 2.84 * blink, 1.42, 1.0
      );
      return;
    }

    if (mode === 'listening') {
      const br: number = staticPose ? 0 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 1.6));
      lerpInto(this.bodyTarget, PATH_LISTEN_A, PATH_LISTEN_B, br);
      const micBoost: number = 1.0 + Math.min(0.35, Math.max(0.0, this.voiceLevel) * 0.35);
      const h1: number = staticPose ? 5.8 : 5.8 * (0.88 + 0.38 * Math.sin(g * 12.0)) * micBoost;
      const h2: number = staticPose ? 7.4 : 7.4 * (0.82 + 0.38 * Math.sin(g * 13.6 + 1.4)) * micBoost;
      const h3: number = staticPose ? 5.8 : 5.8 * (0.88 + 0.38 * Math.sin(g * 10.8 + 2.6)) * micBoost;
      this.setBlobTarget(
        15.2, 12.7, 2.2, h1, 1.1, 1.0,
        19.2, 12.7, 2.2, h2, 1.1, 1.0,
        23.2, 12.7, 2.2, h3, 1.1, 1.0
      );
      this.extraTarget[6] = staticPose ? 0.5 : 1.0;
      return;
    }

    if (mode === 'thinking') {
      const wv: number = staticPose ? 0 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 2.4));
      lerpInto(this.bodyTarget, PATH_THINK_A, PATH_THINK_B, wv);
      const d1: number = staticPose ? 0 : Math.max(0, Math.sin(g * 5.2)) * -2.5;
      const d2: number = staticPose ? -1.4 : Math.max(0, Math.sin(g * 5.2 - 0.9)) * -2.5;
      const d3: number = staticPose ? 0 : Math.max(0, Math.sin(g * 5.2 - 1.8)) * -2.5;
      this.setBlobTarget(
        14.2, 13.2 + d1, 2.9, 2.9, 1.45, 1.0,
        19.2, 13.2 + d2, 2.9, 2.9, 1.45, 1.0,
        24.2, 13.2 + d3, 2.9, 2.9, 1.45, 1.0
      );
      return;
    }

    if (mode === 'working') {
      copyInto(this.bodyTarget, PATH_WORK);
      this.extraTarget[2] = staticPose ? 0 : Math.sin((g * Math.PI * 2.0) / 0.9) * 2.2;
      const a: number = staticPose ? -Math.PI * 0.5 : (g * Math.PI * 2.0) / 1.1;
      const r: number = 3.8;
      this.setBlobTarget(
        18.0 + Math.cos(a) * r, 13.0 + Math.sin(a) * r, 2.8, 2.8, 1.4, 1.0,
        18.0 + Math.cos(a + 2.094) * r, 13.0 + Math.sin(a + 2.094) * r, 2.6, 2.6, 1.3, 0.82,
        18.0 + Math.cos(a + 4.188) * r, 13.0 + Math.sin(a + 4.188) * r, 2.3, 2.3, 1.15, 0.58
      );
      return;
    }

    if (mode === 'speaking') {
      const sp: number = staticPose ? 0.5 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 0.72));
      lerpInto(this.bodyTarget, PATH_SPEAK_A, PATH_SPEAK_B, sp);
      const ey: number = staticPose ? 0 : (0.5 - sp) * 1.4;
      const eh: number = 2.84 * (0.9 + sp * 0.15);
      this.setBlobTarget(
        16.45, 12.71 + ey, 2.84, eh, 1.42, 1.0,
        19.55, 12.71 + ey, 0.2, 0.2, 0.1, 0.0,
        22.65, 12.71 + ey, 2.84, eh, 1.42, 1.0
      );
      this.extraTarget[7] = 1.0;
      return;
    }

    if (mode === 'success') {
      let ey: number = 0;
      if (staticPose) {
        copyInto(this.bodyTarget, PATH_STRETCH);
        ey = -1.2;
      } else {
        const cyc: number = (t % 1.7) / 1.7;
        if (cyc < 0.2) {
          const p: number = cyc / 0.2;
          lerpInto(this.bodyTarget, PATH_IDLE_A, PATH_SQUASH, p);
          ey = 1.4 * p;
        } else if (cyc < 0.5) {
          const p: number = (cyc - 0.2) / 0.3;
          lerpInto(this.bodyTarget, PATH_SQUASH, PATH_STRETCH, p);
          ey = 1.4 - 3.4 * p;
        } else {
          const p: number = (cyc - 0.5) / 0.5;
          lerpInto(this.bodyTarget, PATH_STRETCH, PATH_IDLE_A, p);
          ey = -2.0 * (1.0 - p);
        }
      }
      this.setBlobTarget(
        16.35, 12.7 + ey, 1.4, 1.4, 0.7, 0.0,
        19.55, 12.7 + ey, 0.1, 0.1, 0.05, 0.0,
        22.75, 12.7 + ey, 1.4, 1.4, 0.7, 0.0
      );
      this.extraTarget[1] = ey;
      this.extraTarget[3] = 1.0;
      this.extraTarget[8] = 1.0;
      return;
    }

    if (mode === 'error') {
      if (staticPose) {
        copyInto(this.bodyTarget, PATH_SQUASH);
      } else {
        const cyc: number = (t % 2.2) / 2.2;
        if (cyc < 0.42) {
          const damp: number = 1.0 - cyc / 0.42;
          this.extraTarget[0] = Math.sin(cyc * 55.0) * 2.2 * damp;
          this.extraTarget[2] = Math.sin(cyc * 55.0) * 4.2 * damp;
          lerpInto(this.bodyTarget, PATH_IDLE_A, PATH_SQUASH, damp * 0.85);
        } else {
          copyInto(this.bodyTarget, PATH_IDLE_A);
        }
      }
      this.setBlobTarget(
        16.4, 12.7, 1.4, 1.4, 0.7, 0.0,
        19.5, 12.7, 0.1, 0.1, 0.05, 0.0,
        22.6, 12.7, 1.4, 1.4, 0.7, 0.0
      );
      this.extraTarget[4] = 1.0;
      this.extraTarget[9] = 1.0;
      return;
    }

    // 'sleeping'
    const br: number = staticPose ? 0 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 3.8));
    lerpInto(this.bodyTarget, PATH_SLEEP_A, PATH_SLEEP_B, br);
    const sy: number = 3.4 + br * 0.8;
    this.setBlobTarget(
      16.4, 13.5 + sy, 1.4, 0.6, 0.3, 0.0,
      19.5, 13.5 + sy, 0.1, 0.1, 0.05, 0.0,
      22.7, 13.5 + sy, 1.4, 0.6, 0.3, 0.0
    );
    this.extraTarget[5] = 1.0;
    this.extraTarget[10] = 1.0;
  }

  private stepAndRender(nowSec: number): void {
    if (!this.canvasReady || !this.componentActive || this.visibleRatio <= 0.0) {
      return;
    }
    if (this.lastFrameSec < 0) {
      this.lastFrameSec = nowSec;
      if (this.stateEnteredAtSec <= 0) {
        this.stateEnteredAtSec = nowSec;
      }
    }
    const rawDt: number = nowSec - this.lastFrameSec;
    const dt: number = Math.min(0.032, Math.max(0.004, rawDt > 0 ? rawDt : 0.016));
    this.lastFrameSec = nowSec;

    const elapsedInState: number = Math.max(0, nowSec - this.stateEnteredAtSec);
    this.updateFrameRateTier(elapsedInState < 0.65);

    this.computeTargets(nowSec, elapsedInState, this.activeMode, false);
    stepSpringVec(this.bodyPos, this.bodyVel, this.bodyTarget, 230.0, 21.0, dt);
    stepSpringVec(this.blobPos, this.blobVel, this.blobTarget, 260.0, 22.0, dt);
    stepSpringVec(this.extraPos, this.extraVel, this.extraTarget, 240.0, 22.0, dt);

    this.renderVector(nowSec);
  }

  private drawMochiBodyPath(ctx: CanvasRenderingContext2D, n: Array<number>): void {
    ctx.beginPath();
    ctx.moveTo(n[0], n[1]);
    ctx.bezierCurveTo(n[2], n[3], n[4], n[5], n[6], n[7]);
    ctx.bezierCurveTo(n[8], n[9], n[10], n[11], n[12], n[13]);
    ctx.bezierCurveTo(n[14], n[15], n[16], n[17], n[18], n[19]);
    ctx.bezierCurveTo(n[20], n[21], n[22], n[23], n[24], n[25]);
    ctx.lineTo(n[26], n[25]);
    ctx.closePath();
  }

  private fillPill(
    ctx: CanvasRenderingContext2D,
    cx: number,
    cy: number,
    w: number,
    h: number,
    rx: number
  ): void {
    if (w <= 0.04 || h <= 0.04) {
      return;
    }
    const x: number = cx - w * 0.5;
    const y: number = cy - h * 0.5;
    const r: number = Math.max(0, Math.min(rx, w * 0.5, h * 0.5));
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + w - r, y);
    ctx.arcTo(x + w, y, x + w, y + r, r);
    ctx.lineTo(x + w, y + h - r);
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r);
    ctx.lineTo(x + r, y + h);
    ctx.arcTo(x, y + h, x, y + h - r, r);
    ctx.lineTo(x, y + r);
    ctx.arcTo(x, y, x + r, y, r);
    ctx.closePath();
    ctx.fill();
  }

  private drawStar4(ctx: CanvasRenderingContext2D, cx: number, topY: number): void {
    // Matches M5.5 2.8 L6.0 4.4 L7.6 4.9 L6.0 5.4 L5.5 7.0 L5.0 5.4 L3.4 4.9 L5.0 4.4 Z
    const midY: number = topY + 2.1;
    const botY: number = topY + 4.2;
    ctx.beginPath();
    ctx.moveTo(cx, topY);
    ctx.lineTo(cx + 0.5, midY - 0.5);
    ctx.lineTo(cx + 2.1, midY);
    ctx.lineTo(cx + 0.5, midY + 0.5);
    ctx.lineTo(cx, botY);
    ctx.lineTo(cx - 0.5, midY + 0.5);
    ctx.lineTo(cx - 2.1, midY);
    ctx.lineTo(cx - 0.5, midY - 0.5);
    ctx.closePath();
    ctx.fill();
  }

  private renderVector(g: number): void {
    const ctx: CanvasRenderingContext2D = this.canvasCtx;
    const cw: number = ctx.width > 0 ? ctx.width : (this.measuredWidthVp > 0 ? this.measuredWidthVp : this.orbSize);
    const ch: number = ctx.height > 0 ? ctx.height : (this.measuredHeightVp > 0 ? this.measuredHeightVp : this.orbSize);
    if (cw <= 0 || ch <= 0) {
      return;
    }

    const activePalette: NuonuoPalette = this.activeTheme();
    const bodyColor: string = activePalette.brand;
    const eyeColor: string = (activePalette.isDark && activePalette.accentKey === 'ink') ? '#14151A' : '#FFFFFF';

    ctx.clearRect(0, 0, cw, ch);

    const scale: number = Math.min(cw / VIEW_W, ch / VIEW_H);
    const offsetX: number = (cw - VIEW_W * scale) * 0.5;
    const offsetY: number = (ch - VIEW_H * scale) * 0.5;

    const wrapTx: number = this.extraPos[0];
    const wrapTy: number = this.extraPos[1];
    const wrapRotDeg: number = this.extraPos[2];
    const succOp: number = clamp01(this.extraPos[3]);
    const errOp: number = clamp01(this.extraPos[4]);
    const slpOp: number = clamp01(this.extraPos[5]);
    const ringOp: number = clamp01(this.extraPos[6]);
    const arcsOp: number = clamp01(this.extraPos[7]);
    const sparksOp: number = clamp01(this.extraPos[8]);
    const bangOp: number = clamp01(this.extraPos[9]);
    const zzzOp: number = clamp01(this.extraPos[10]);

    ctx.save();
    ctx.translate(offsetX, offsetY);
    ctx.scale(scale, scale);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    // 1. Listening expanding acoustic ring (behind body)
    if (ringOp > 0.01) {
      const ringP: number = this.reduceMotion ? 0.35 : ((g % 1.6) / 1.6);
      const ringAlpha: number = ringOp * (1.0 - ringP) * 0.55;
      if (ringAlpha > 0.01) {
        const rs: number = 0.95 + ringP * 0.21;
        ctx.save();
        ctx.globalAlpha = ringAlpha;
        ctx.strokeStyle = bodyColor;
        ctx.lineWidth = 1.2;
        ctx.translate(18.0, 13.0);
        ctx.scale(rs, rs);
        ctx.translate(-18.0, -13.0);
        this.drawMochiBodyPath(ctx, PATH_LISTEN_A);
        ctx.stroke();
        ctx.restore();
      }
    }

    // 2. Main Mochi body + facial features inside m-wrap (translate + rotate around 18, 18)
    ctx.save();
    ctx.translate(wrapTx, wrapTy);
    if (Math.abs(wrapRotDeg) > 0.01) {
      ctx.translate(18.0, 18.0);
      ctx.rotate((wrapRotDeg * Math.PI) / 180.0);
      ctx.translate(-18.0, -18.0);
    }

    // Mochi body
    ctx.globalAlpha = 1.0;
    ctx.fillStyle = bodyColor;
    this.drawMochiBodyPath(ctx, this.bodyPos);
    ctx.fill();

    // 3 spring-morphed eye/bar/dot blobs
    ctx.fillStyle = eyeColor;
    for (let k: number = 0; k < 3; k++) {
      const o: number = k * 6;
      const op: number = clamp01(this.blobPos[o + 5]);
      if (op > 0.01) {
        ctx.globalAlpha = op;
        this.fillPill(
          ctx,
          this.blobPos[o],
          this.blobPos[o + 1],
          Math.max(0, this.blobPos[o + 2]),
          Math.max(0, this.blobPos[o + 3]),
          Math.max(0, this.blobPos[o + 4])
        );
      }
    }

    // Success curved smile eyes (^ ^)
    if (succOp > 0.01) {
      const sc: number = 0.75 + 0.25 * succOp;
      ctx.save();
      ctx.globalAlpha = succOp;
      ctx.strokeStyle = eyeColor;
      ctx.lineWidth = 1.5;
      ctx.translate(19.55, 12.7);
      ctx.scale(sc, sc);
      ctx.translate(-19.55, -12.7);
      ctx.beginPath();
      ctx.moveTo(14.7, 13.4);
      ctx.bezierCurveTo(15.2, 11.7, 17.5, 11.7, 18.0, 13.4);
      ctx.moveTo(21.1, 13.4);
      ctx.bezierCurveTo(21.6, 11.7, 23.9, 11.7, 24.4, 13.4);
      ctx.stroke();
      ctx.restore();
    }

    // Error startled eyes (× ×)
    if (errOp > 0.01) {
      const sc: number = 0.75 + 0.25 * errOp;
      ctx.save();
      ctx.globalAlpha = errOp;
      ctx.strokeStyle = eyeColor;
      ctx.lineWidth = 1.45;
      ctx.translate(19.5, 12.7);
      ctx.scale(sc, sc);
      ctx.translate(-19.5, -12.7);
      ctx.beginPath();
      ctx.moveTo(15.1, 11.4);
      ctx.lineTo(17.7, 14.0);
      ctx.moveTo(17.7, 11.4);
      ctx.lineTo(15.1, 14.0);
      ctx.moveTo(21.3, 11.4);
      ctx.lineTo(23.9, 14.0);
      ctx.moveTo(23.9, 11.4);
      ctx.lineTo(21.3, 14.0);
      ctx.stroke();
      ctx.restore();
    }

    // Sleeping sunken closed eyes
    if (slpOp > 0.01) {
      const sleepBr: number = this.reduceMotion ? 0 : (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 3.8));
      const sleepEyeY: number = 3.4 + sleepBr * 0.8;
      ctx.save();
      ctx.globalAlpha = slpOp;
      ctx.strokeStyle = eyeColor;
      ctx.lineWidth = 1.4;
      ctx.translate(0, sleepEyeY);
      ctx.beginPath();
      ctx.moveTo(14.8, 13.3);
      ctx.bezierCurveTo(15.5, 14.1, 17.3, 14.1, 18.0, 13.3);
      ctx.moveTo(21.1, 13.3);
      ctx.bezierCurveTo(21.8, 14.1, 23.6, 14.1, 24.3, 13.3);
      ctx.stroke();
      ctx.restore();
    }

    ctx.restore(); // end m-wrap

    // 3. Speaking radiating acoustic arcs on the right
    if (arcsOp > 0.01) {
      const arc1P: number = this.reduceMotion ? 0.45 : ((g % 1.1) / 1.1);
      const arc2P: number = this.reduceMotion ? 0.80 : (((g + 0.55) % 1.1) / 1.1);
      ctx.strokeStyle = bodyColor;
      ctx.lineWidth = 1.35;

      const a1Op: number = arcsOp * Math.sin(arc1P * Math.PI) * 0.9;
      if (a1Op > 0.01) {
        const sc1: number = 0.85 + arc1P * 0.25;
        ctx.save();
        ctx.globalAlpha = a1Op;
        ctx.translate(32.0 + (-1.5 + arc1P * 3.3), 13.0);
        ctx.scale(sc1, sc1);
        ctx.translate(-32.0, -13.0);
        ctx.beginPath();
        ctx.moveTo(32.4, 10.2);
        ctx.bezierCurveTo(33.6, 11.7, 33.6, 14.3, 32.4, 15.8);
        ctx.stroke();
        ctx.restore();
      }

      const a2Op: number = arcsOp * Math.sin(arc2P * Math.PI) * 0.7;
      if (a2Op > 0.01) {
        const sc2: number = 0.85 + arc2P * 0.3;
        ctx.save();
        ctx.globalAlpha = a2Op;
        ctx.translate(32.0 + (-1.5 + arc2P * 3.7), 13.0);
        ctx.scale(sc2, sc2);
        ctx.translate(-32.0, -13.0);
        ctx.beginPath();
        ctx.moveTo(32.4, 10.2);
        ctx.bezierCurveTo(33.6, 11.7, 33.6, 14.3, 32.4, 15.8);
        ctx.stroke();
        ctx.restore();
      }
    }

    // 4. Success twin 4-point sparkles
    if (sparksOp > 0.01) {
      const sparkP: number = this.reduceMotion
        ? 1.0
        : (0.6 + 0.55 * (0.5 - 0.5 * Math.cos((g * Math.PI * 2.0) / 1.7)));
      ctx.fillStyle = bodyColor;
      ctx.globalAlpha = sparksOp;

      ctx.save();
      ctx.translate(5.5, 5.0);
      ctx.scale(sparkP, sparkP);
      ctx.translate(-5.5, -5.0);
      this.drawStar4(ctx, 5.5, 2.8);
      ctx.restore();

      ctx.save();
      ctx.translate(30.5, 5.0);
      ctx.scale(sparkP, sparkP);
      ctx.translate(-30.5, -5.0);
      this.drawStar4(ctx, 30.5, 2.8);
      ctx.restore();
    }

    // 5. Error amber alert dot
    if (bangOp > 0.01) {
      const bangP: number = this.reduceMotion
        ? 1.0
        : (0.9 + 0.25 * (0.5 - 0.5 * Math.cos(g * Math.PI * 2.0)));
      ctx.save();
      ctx.globalAlpha = bangOp;
      ctx.fillStyle = COLOR_ALERT_DOT;
      ctx.beginPath();
      ctx.arc(31.5, 4.5, 2.1 * bangP, 0, Math.PI * 2.0);
      ctx.fill();
      ctx.restore();
    }

    // 6. Sleeping floating Zzz
    if (zzzOp > 0.01) {
      const z1P: number = this.reduceMotion ? 0.35 : ((g % 2.8) / 2.8);
      const z2P: number = this.reduceMotion ? 0.72 : (((g + 1.4) % 2.8) / 2.8);
      ctx.strokeStyle = bodyColor;

      const z1Op: number = zzzOp * Math.sin(z1P * Math.PI) * 0.9;
      if (z1Op > 0.01) {
        const z1s: number = 0.6 + z1P * 0.4;
        ctx.save();
        ctx.globalAlpha = z1Op;
        ctx.lineWidth = 1.15;
        ctx.translate(28.7 + z1P * 2.5, 6.6 + (2.0 - z1P * 6.5));
        ctx.scale(z1s, z1s);
        ctx.translate(-28.7, -6.6);
        ctx.beginPath();
        ctx.moveTo(27.4, 5.4);
        ctx.lineTo(30.0, 5.4);
        ctx.lineTo(27.4, 7.8);
        ctx.lineTo(30.0, 7.8);
        ctx.stroke();
        ctx.restore();
      }

      const z2Op: number = zzzOp * Math.sin(z2P * Math.PI) * 0.75;
      if (z2Op > 0.01) {
        const z2s: number = 0.6 + z2P * 0.45;
        ctx.save();
        ctx.globalAlpha = z2Op;
        ctx.lineWidth = 1.05;
        ctx.translate(32.0 + z2P * 2.4, 3.95 + (2.0 - z2P * 6.2));
        ctx.scale(z2s, z2s);
        ctx.translate(-32.0, -3.95);
        ctx.beginPath();
        ctx.moveTo(31.0, 3.0);
        ctx.lineTo(33.0, 3.0);
        ctx.lineTo(31.0, 4.9);
        ctx.lineTo(33.0, 4.9);
        ctx.stroke();
        ctx.restore();
      }
    }

    ctx.restore();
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

      Canvas(this.canvasCtx)
        .width(this.fillContainer ? '100%' : this.orbSize)
        .height(this.fillContainer ? '100%' : this.orbSize)
        .onReady(() => {
          this.canvasReady = true;
          if (this.reduceMotion) {
            this.snapToModePose(this.activeMode);
            this.renderVector(0);
          } else {
            this.renderVector((Date.now() - this.clockBaseMs) / 1000.0);
            this.syncDisplaySync();
          }
        })
        .onAreaChange((_oldVal: Area, newVal: Area) => {
          const w: number = Number(newVal.width);
          const h: number = Number(newVal.height);
          if (Number.isFinite(w) && w > 0 && Number.isFinite(h) && h > 0) {
            this.measuredWidthVp = w;
            this.measuredHeightVp = h;
            if (this.canvasReady) {
              this.renderVector(this.reduceMotion ? 0 : (Date.now() - this.clockBaseMs) / 1000.0);
            }
          }
        })
        .onVisibleAreaChange([0.0, 1.0], (_isExpanding: boolean, ratio: number) => {
          this.visibleRatio = ratio;
          this.syncDisplaySync();
        })
        .hitTestBehavior(HitTestMode.None)
    }
    .width(this.fillContainer ? '100%' : this.orbSize)
    .height(this.fillContainer ? '100%' : this.orbSize)
  }
}
