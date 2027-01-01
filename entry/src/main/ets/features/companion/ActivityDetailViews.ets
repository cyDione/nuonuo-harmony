import { pasteboard } from '@kit.BasicServicesKit';
import {
  ComponentActive,
  ComponentInactive,
  SelectionContainer,
  SelectionContainerAttribute
} from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import {
  ParsedActivityDetail,
  TimelineStepItem
} from '../../core/api/ActivityTimeline';
import { TicketDetail, TicketFileRef, TicketItem } from '../../core/api/Models';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import {
  LiveSemanticIcon,
  SmoothCrossfadeText,
  VerticalToolReel
} from '../../shared/components/ActivityLivePrimitives';
import { BrowserHandoffCard } from '../../shared/components/BrowserHandoffCard';
import { LiveIndeterminateBar, LivePulseDot } from '../../shared/components/LiveIndeterminateBar';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { BrowserTakeoverLaunchSpec } from './BrowserPaneView';
import { BrowserWatchCard } from './BrowserWatchCard';
import { FollowupCardView } from './FollowupAttentionViews';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * UI-choreographed ArkUI V2 view-model for one chronological L2 tool step.
 * Mutated inside `NuonuoMotion.animateV2(...)` using critically-damped `Curve.FastOutSlowIn`
 * (zero pop, zero spring bounce):
 *  - Downward connector line extends smoothly from top (`centerY: '0%'`, `scaleY: 0 -> 1`)
 *  - New step slot opens smoothly (`entryHeightVp: 0 -> targetVp`) & softly glides in (`opacity 0 -> 1`, `offsetY -4 -> 0`)
 *  - Parallel concurrent tool calls flow down in order and simultaneously stay in calm running state
 *  - Completion dissolves the running icon into a green checkmark via pure opacity (zero layout jump)
 */
@ObservedV2
class AnimatedStepState {
  public readonly stableKey: string;
  @Trace public title: string;
  @Trace public targetLine: string;
  @Trace public iconName: string;
  @Trace public status: string; // 'running' | 'done' | 'failed'
  @Trace public durationLabel: string;
  @Trace public hasNext: boolean;
  @Trace public railScaleY: number;
  @Trace public railOpacity: number;
  @Trace public useEntryHeight: boolean;
  @Trace public entryHeightVp: number;
  @Trace public contentOpacity: number;
  @Trace public contentOffsetY: number;
  public snapshot: TimelineStepItem;

  public static resolveTargetSlotHeight(hasTargetLine: boolean, hasNext: boolean): number {
    if (hasTargetLine) {
      return hasNext ? 69 : 54;
    }
    return hasNext ? 53 : 34;
  }

  constructor(step: TimelineStepItem, hasNext: boolean, hiddenForEntry: boolean, resolvedTarget: string) {
    this.stableKey = CompanionStore.resolveStepStableKey(step);
    this.title = step.title;
    this.targetLine = resolvedTarget;
    this.iconName = step.iconName;
    this.status = step.status;
    this.durationLabel = step.durationLabel;
    this.hasNext = hasNext;
    this.railScaleY = hasNext ? 1 : 0;
    this.railOpacity = hasNext ? 1 : 0;
    this.useEntryHeight = hiddenForEntry;
    this.entryHeightVp = hiddenForEntry
      ? 0
      : AnimatedStepState.resolveTargetSlotHeight(resolvedTarget.length > 0, hasNext);
    this.contentOpacity = hiddenForEntry ? 0 : 1;
    this.contentOffsetY = hiddenForEntry ? -4 : 0;
    this.snapshot = step;
  }
}

/**
 * Chronological L2 Tool Step Row driven by `AnimatedStepState` (zero pop, zero scale bounce).
 * - Left 28vp track column pairs `[28x28 calm icon well]` directly with `[top-anchored downward rail]`
 * - Right column displays generic Chinese tool name (`执行命令` / `搜索` / `访问网页` / `读取文件` / `调用 xxx`)
 *   + clean single-line target/command caption that softly dims when completed (zero height jump)
 */
@ComponentV2
struct ActivityStepRow {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param state: AnimatedStepState;
  @Event onSelectStep: (step: TimelineStepItem) => void = () => {};

  @Local private session: SessionStore = StoreHub.get().session;

  private resolveRailHeight(): number {
    return this.state.targetLine.length > 0 ? 32 : 16;
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        // Left 28vp track column: calm icon well + top-anchored downward-extending hairline rail
        Column() {
          Stack({ alignContent: Alignment.Center }) {
            if (this.state.status === 'running') {
              LiveSemanticIcon({
                iconName: this.state.iconName,
                tintColor: this.theme.brand,
                wellColor: this.theme.brandSoft,
                wellSize: 28,
                iconSize: 15,
                reduceMotion: this.session.reduceMotion
              })
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            } else {
              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({
                  name: this.state.status === 'failed' ? 'shield_alert' : 'circle_check',
                  iconSize: 16,
                  tintColor: this.state.status === 'failed' ? this.theme.danger : this.theme.success
                })
              }
              .width(28)
              .height(28)
              .borderRadius(14)
              .backgroundColor(this.state.status === 'failed' ? this.theme.dangerSoft : this.theme.successSoft)
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }
          }
          .width(28)
          .height(28)
          .opacity(this.state.contentOpacity)
          .translate({ y: this.state.contentOffsetY })

          // Top-anchored downward hairline connector smoothly extending toward the next chronological step
          Column() {
            Row()
              .width(1.5)
              .height(this.resolveRailHeight())
              .borderRadius(1)
              .backgroundColor(this.theme.hairline)
              .margin({ top: 3, bottom: 3 })
              .opacity(this.state.railOpacity)
              .scale({
                x: 1,
                y: this.state.railScaleY,
                centerX: '50%',
                centerY: '0%'
              })
          }
          .height(this.state.hasNext ? this.resolveRailHeight() + 6 : 0)
          .clip(true)
          .alignItems(HorizontalAlign.Center)
        }
        .width(28)
        .alignItems(HorizontalAlign.Center)

        // Right column: generic Chinese tool title + subtle 1-line command/target caption
        Column({ space: 0 }) {
          Row({ space: 8 }) {
            Text(this.state.title)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.state.status === 'failed' ? this.theme.danger : this.theme.textPrimary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

            if (this.state.status !== 'running' && this.state.durationLabel.length > 0) {
              Text(this.state.durationLabel)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }

            LucideIcon({ name: 'chevron_right', iconSize: 15, tintColor: this.theme.textTertiary })
          }
          .width('100%')
          .constraintSize({ minHeight: 28 })
          .alignItems(VerticalAlign.Center)

          if (this.state.targetLine.length > 0) {
            Row() {
              Text(this.state.targetLine)
                .fontFamily('monospace')
                .fontSize(this.theme.fs(12))
                .fontColor(this.state.status === 'running' ? this.theme.textSecondary : this.theme.textTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
                .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
            }
            .width('100%')
            .height(20)
            .padding({ right: 18 })
            .alignItems(VerticalAlign.Center)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .opacity(this.state.contentOpacity)
        .translate({ y: this.state.contentOffsetY })
      }
      .width('100%')
      .padding({ top: 3, bottom: this.state.hasNext ? 0 : 3 })
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .height(this.state.useEntryHeight ? this.state.entryHeightVp : undefined)
    .clip(this.state.useEntryHeight)
    .alignItems(HorizontalAlign.Start)
    .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
    .transition(TransitionEffect.IDENTITY)
    .onClick(() => {
      this.onSelectStep(this.state.snapshot);
    })
  }
}

/**
 * L2 — Chronological Downward-Extending Activity Timeline Page inside Companion's inner HdsNavigation.
 * Focused strictly on TWO serene cards with zero bounce and zero hard cuts:
 *   1) Task Header Card (calm crossfading status pill + elapsed clock + title + artifacts + stop/retry + collapsible live bar)
 *   2) Execution Trace Card (chronological top-to-bottom tool list; downward connector extends smoothly
 *      to each new step; parallel concurrent tools flow down in order and all show live calm running icons)
 */
@ComponentV2
export struct ActivityDetailPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticketId: string;
  @Event onSelectStep: (ticketId: string, step: TimelineStepItem) => void = () => {};
  @Event onOpenArtifact: (artifactId: string, title: string) => void = () => {};
  @Event onOpenBrowser: (spec: BrowserTakeoverLaunchSpec) => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private errorText: string = '';
  @Local private refreshing: boolean = false;
  @Local private nowMs: number = Date.now();

  // UI-choreographed chronological state mutated exclusively inside NuonuoMotion.animateV2(...)
  @Local private uiSteps: Array<AnimatedStepState> = [];
  @Local private uiIsRunning: boolean = false;
  @Local private uiStatusKind: string = 'running';
  @Local private uiStatusLabel: string = '进行中';
  @Local private showPreparingRow: boolean = false;

  private readonly scroller: Scroller = new Scroller();
  private isPageActive: boolean = true;
  private hasInitialSnapshot: boolean = false;
  private tickTimerId: number = -1;
  private pollTimerId: number = -1;
  private choreoToken: number = 0;
  private choreoBusy: boolean = false;
  private choreoPending: boolean = false;
  private choreoTimers: Array<number> = [];

  @Computed
  get currentDetail(): TicketDetail | null {
    const d: TicketDetail | null = this.companion.activeTicketDetail;
    if (d !== null && d.ticket.id === this.ticketId) {
      return d;
    }
    return null;
  }

  @Computed
  get parsedDetail(): ParsedActivityDetail | null {
    if (this.currentDetail === null) {
      return null;
    }
    return this.companion.activeTicketParsed;
  }

  @Computed
  get isRunning(): boolean {
    const detail: TicketDetail | null = this.currentDetail;
    if (detail !== null) {
      if ((detail.ticket.ended !== null && detail.ticket.ended !== undefined) ||
        detail.ticket.stage === 'ended') {
        return false;
      }
      return true;
    }
    return this.companion.isTicketWorkerRunning(this.ticketId);
  }

  @Computed
  get preparingToolReelText(): string {
    return this.companion.resolveRunningToolReelLine(
      this.ticketId,
      this.currentDetail !== null ? this.currentDetail.ticket : this.companion.findTicket(this.ticketId),
      this.currentDetail
    );
  }

  @Computed
  get preparingIconName(): string {
    const ticket: TicketItem | null = this.currentDetail !== null
      ? this.currentDetail.ticket
      : this.companion.findTicket(this.ticketId);
    return this.companion.resolveTicketLiveIconName(this.ticketId, ticket);
  }

  aboutToAppear(): void {
    this.isPageActive = true;
    this.hasInitialSnapshot = false;
    this.loadDetail();
  }

  aboutToDisappear(): void {
    this.isPageActive = false;
    this.stopLiveLoops();
    this.cancelChoreography();
    if (this.companion.activeTicketDetailId === this.ticketId) {
      this.companion.clearActiveTicketDetail();
    }
  }

  @ComponentActive
  onPageActive(): void {
    this.isPageActive = true;
    if (this.session.authenticated && this.ticketId.length > 0) {
      this.companion.scheduleTicketDetailRefresh(this.ticketId, 60);
    }
    this.syncLiveLoops();
  }

  @ComponentInactive
  onPageInactive(): void {
    this.isPageActive = false;
    this.stopLiveLoops();
  }

  @Monitor('companion.activeTicketDetail', 'companion.activeTicketSteps', 'companion.workerStateSeq')
  onDetailStateChanged(): void {
    this.syncLiveLoops();
    this.scheduleChoreographyReconcile();
  }

  private cancelChoreography(): void {
    this.choreoToken += 1;
    this.choreoBusy = false;
    this.choreoPending = false;
    for (let i: number = 0; i < this.choreoTimers.length; i++) {
      clearTimeout(this.choreoTimers[i]);
    }
    this.choreoTimers = [];
  }

  private scheduleChoreoTimer(delayMs: number, token: number, fn: () => void): void {
    const id: number = setTimeout(() => {
      const idx: number = this.choreoTimers.indexOf(id);
      if (idx >= 0) {
        this.choreoTimers.splice(idx, 1);
      }
      if (!this.isPageActive || token !== this.choreoToken) {
        return;
      }
      fn();
    }, delayMs);
    this.choreoTimers.push(id);
  }

  private scheduleChoreographyReconcile(): void {
    if (this.currentDetail === null || this.parsedDetail === null) {
      return;
    }
    if (this.choreoBusy) {
      this.choreoPending = true;
      return;
    }
    const token: number = this.choreoToken;
    this.scheduleChoreoTimer(0, token, () => {
      this.runChoreographyStep(token);
    });
  }

  private resolveStepTargetLine(step: TimelineStepItem): string {
    if (step.targetLine.length > 0) {
      return step.targetLine;
    }
    if (step.status === 'running' && (step.tool === 'report' || step.tool === 'finish' || step.tool === 'complete')) {
      return '正在整理回复…';
    }
    return '';
  }

  private finishChoreoBeat(token: number): void {
    if (token !== this.choreoToken) {
      return;
    }
    this.choreoBusy = false;
    if (this.choreoPending) {
      this.choreoPending = false;
      this.scheduleChoreographyReconcile();
    }
  }

  private runChoreographyStep(token: number): void {
    if (this.choreoBusy || !this.isPageActive || token !== this.choreoToken) {
      return;
    }
    const detail: TicketDetail | null = this.currentDetail;
    const parsed: ParsedActivityDetail | null = this.parsedDetail;
    if (detail === null || parsed === null) {
      return;
    }

    const targetSteps: Array<TimelineStepItem> = this.companion.activeTicketSteps;
    const targetRunning: boolean = this.isRunning;
    const targetStatusKind: string = parsed.statusKind;
    const targetStatusLabel: string = parsed.statusLabel;
    const reduce: boolean = this.session.reduceMotion;

    // 0. Initial baseline load: render settled historical timeline synchronously (zero fake replay).
    if (!this.hasInitialSnapshot) {
      const initial: Array<AnimatedStepState> = [];
      for (let i: number = 0; i < targetSteps.length; i++) {
        const s: TimelineStepItem = targetSteps[i];
        initial.push(new AnimatedStepState(s, i < targetSteps.length - 1, false, this.resolveStepTargetLine(s)));
      }
      NuonuoMotion.applySyncSafe(() => {
        this.uiSteps = initial;
        this.uiIsRunning = targetRunning;
        this.uiStatusKind = targetStatusKind;
        this.uiStatusLabel = targetStatusLabel;
        this.showPreparingRow = targetRunning && initial.length === 0;
        this.hasInitialSnapshot = true;
      });
      return;
    }

    const targetByKey: Map<string, TimelineStepItem> = new Map<string, TimelineStepItem>();
    for (let i: number = 0; i < targetSteps.length; i++) {
      targetByKey.set(CompanionStore.resolveStepStableKey(targetSteps[i]), targetSteps[i]);
    }

    // Handle full reset (e.g. retry cleared previous steps)
    let hasOrphan: boolean = false;
    for (let i: number = 0; i < this.uiSteps.length; i++) {
      if (!targetByKey.has(this.uiSteps[i].stableKey)) {
        hasOrphan = true;
        break;
      }
    }
    if (hasOrphan) {
      this.choreoBusy = true;
      const rebuilt: Array<AnimatedStepState> = [];
      for (let i: number = 0; i < targetSteps.length; i++) {
        const s: TimelineStepItem = targetSteps[i];
        rebuilt.push(new AnimatedStepState(s, i < targetSteps.length - 1, false, this.resolveStepTargetLine(s)));
      }
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(reduce), () => {
        this.uiSteps = rebuilt;
        this.uiIsRunning = targetRunning;
        this.uiStatusKind = targetStatusKind;
        this.uiStatusLabel = targetStatusLabel;
        this.showPreparingRow = targetRunning && rebuilt.length === 0;
      });
      this.scheduleChoreoTimer(reduce ? 130 : 270, token, () => {
        this.finishChoreoBeat(token);
      });
      return;
    }

    // Collect unseen steps in chronological order (earliest first)
    const displayedKeys: Set<string> = new Set<string>();
    for (let i: number = 0; i < this.uiSteps.length; i++) {
      displayedKeys.add(this.uiSteps[i].stableKey);
    }
    const unseenSteps: Array<TimelineStepItem> = [];
    for (let i: number = 0; i < targetSteps.length; i++) {
      const key: string = CompanionStore.resolveStepStableKey(targetSteps[i]);
      if (!displayedKeys.has(key)) {
        unseenSteps.push(targetSteps[i]);
      }
    }

    // STEP 1: Smoothly update status / duration / targetLine on any existing step (e.g. running -> done dissolve)
    let existingChanged: boolean = false;
    for (let i: number = 0; i < this.uiSteps.length; i++) {
      const existing: AnimatedStepState = this.uiSteps[i];
      const next: TimelineStepItem | undefined = targetByKey.get(existing.stableKey);
      if (next !== undefined) {
        const nextTarget: string = this.resolveStepTargetLine(next);
        if (existing.status !== next.status ||
          existing.durationLabel !== next.durationLabel ||
          existing.targetLine !== nextTarget) {
          existingChanged = true;
          break;
        }
        existing.snapshot = next;
      }
    }
    if (existingChanged) {
      this.choreoBusy = true;
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(reduce), () => {
        for (let i: number = 0; i < this.uiSteps.length; i++) {
          const existing: AnimatedStepState = this.uiSteps[i];
          const next: TimelineStepItem | undefined = targetByKey.get(existing.stableKey);
          if (next !== undefined) {
            existing.status = next.status;
            existing.title = next.title;
            existing.iconName = next.iconName;
            existing.durationLabel = next.durationLabel;
            existing.targetLine = this.resolveStepTargetLine(next);
            existing.snapshot = next;
          }
        }
      });
      if (unseenSteps.length > 0 || this.uiIsRunning !== targetRunning || this.uiStatusKind !== targetStatusKind) {
        this.choreoPending = true;
      }
      // Subtle 110ms overlap lets the eye read the gentle icon dissolve before extending downward
      this.scheduleChoreoTimer(reduce ? 80 : 110, token, () => {
        this.finishChoreoBeat(token);
      });
      return;
    }

    // STEP 2: Extend downward chronologically for the next new tool step (sequential or parallel!)
    //   Frame 0 (t=0ms)   : append new step at height 0vp synchronously (zero jump)
    //   Beat A  (t=16ms)  : extend previous step's downward rail (scaleY 0 -> 1 anchored at top) + open slot 0 -> targetVp
    //   Beat B  (t=105ms) : softly fade & glide new step into place (opacity 0 -> 1, offsetY -4 -> 0, ZERO scale pop)
    //   Parallel flow     : when multiple parallel tools arrive together, release next extension at 130ms so all flow smoothly
    if (unseenSteps.length > 0) {
      this.choreoBusy = true;
      const nextStep: TimelineStepItem = unseenSteps[0];
      const prevStep: AnimatedStepState | null = this.uiSteps.length > 0
        ? this.uiSteps[this.uiSteps.length - 1]
        : null;
      const resolvedTarget: string = this.resolveStepTargetLine(nextStep);
      const newState: AnimatedStepState = new AnimatedStepState(nextStep, false, !reduce, resolvedTarget);
      const targetSlotH: number = AnimatedStepState.resolveTargetSlotHeight(resolvedTarget.length > 0, false);

      if (reduce) {
        NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(true), () => {
          this.showPreparingRow = false;
          if (prevStep !== null) {
            prevStep.hasNext = true;
            prevStep.railScaleY = 1;
            prevStep.railOpacity = 1;
          }
          this.uiSteps.push(newState);
        });
        if (unseenSteps.length > 1 || this.uiIsRunning !== targetRunning || this.uiStatusKind !== targetStatusKind) {
          this.choreoPending = true;
        }
        this.scheduleChoreoTimer(110, token, () => {
          this.finishChoreoBeat(token);
        });
        return;
      }

      // Frame 0: commit 0-height slot synchronously at bottom (and prep prevStep rail at scaleY=0)
      NuonuoMotion.applySyncSafe(() => {
        if (prevStep !== null) {
          prevStep.railScaleY = 0;
          prevStep.railOpacity = 0.2;
        }
        this.uiSteps.push(newState);
      });

      // Beat A (t=16ms): extend downward rail smoothly & open new slot height calmly
      this.scheduleChoreoTimer(16, token, () => {
        NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(false), () => {
          this.showPreparingRow = false;
          if (prevStep !== null) {
            prevStep.hasNext = true;
            prevStep.railScaleY = 1;
            prevStep.railOpacity = 1;
          }
          newState.entryHeightVp = targetSlotH;
        });
      });

      // Beat B (t=100ms for subsequent steps, t=30ms for first step): calm soft fade-in & gentle glide
      const fadeDelayMs: number = prevStep !== null ? 100 : 30;
      this.scheduleChoreoTimer(fadeDelayMs, token, () => {
        NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFadeCurve(false), () => {
          newState.contentOpacity = 1;
          newState.contentOffsetY = 0;
        });
      });

      // Release fixed height lock independently once slot animation settles cleanly
      this.scheduleChoreoTimer(310, token, () => {
        NuonuoMotion.applySyncSafe(() => {
          newState.useEntryHeight = false;
        });
      });

      const hasMoreParallel: boolean = unseenSteps.length > 1;
      if (hasMoreParallel || this.uiIsRunning !== targetRunning || this.uiStatusKind !== targetStatusKind) {
        this.choreoPending = true;
      }
      // Pace parallel tool arrivals at 125ms so concurrent tools flow down seamlessly together
      const nextBeatMs: number = hasMoreParallel ? 125 : (prevStep !== null ? 240 : 180);
      this.scheduleChoreoTimer(nextBeatMs, token, () => {
        this.finishChoreoBeat(token);
      });
      return;
    }

    // STEP 3: Calmly transition header status pill, stop/retry button, progress bar fold & preparing row
    const wantPreparing: boolean = targetRunning && this.uiSteps.length === 0;
    if (this.uiIsRunning !== targetRunning ||
      this.uiStatusKind !== targetStatusKind ||
      this.uiStatusLabel !== targetStatusLabel ||
      this.showPreparingRow !== wantPreparing) {
      this.choreoBusy = true;
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(reduce), () => {
        this.uiIsRunning = targetRunning;
        this.uiStatusKind = targetStatusKind;
        this.uiStatusLabel = targetStatusLabel;
        this.showPreparingRow = wantPreparing;
      });
      this.scheduleChoreoTimer(reduce ? 130 : 260, token, () => {
        this.finishChoreoBeat(token);
      });
    }
  }

  private loadDetail(): void {
    this.errorText = '';
    this.companion.loadTicketDetail(this.ticketId).then(() => {
      this.syncLiveLoops();
      this.scheduleChoreographyReconcile();
    }).catch((err: Object) => {
      this.errorText = err instanceof Error ? err.message : '加载活动详情失败';
    });
  }

  private handleManualRefresh(): void {
    this.refreshing = true;
    this.errorText = '';
    Promise.all([
      this.companion.refreshActiveTicketDetail(),
      this.companion.refreshTickets()
    ]).catch(() => {
      // keep existing snapshot on transient pull-to-refresh error
    }).finally(() => {
      this.refreshing = false;
    });
  }

  private stopLiveLoops(): void {
    if (this.tickTimerId >= 0) {
      clearInterval(this.tickTimerId);
      this.tickTimerId = -1;
    }
    if (this.pollTimerId >= 0) {
      clearInterval(this.pollTimerId);
      this.pollTimerId = -1;
    }
  }

  private syncLiveLoops(): void {
    const activeRunning: boolean = this.isPageActive && this.isRunning;
    if (!activeRunning) {
      this.stopLiveLoops();
      return;
    }
    if (this.tickTimerId < 0) {
      this.nowMs = Date.now();
      this.tickTimerId = setInterval(() => {
        if (!this.isPageActive || !this.isRunning) {
          this.stopLiveLoops();
          return;
        }
        this.nowMs = Date.now();
      }, 1000);
    }
    if (this.pollTimerId < 0) {
      this.pollTimerId = setInterval(() => {
        if (!this.isPageActive || !this.isRunning) {
          this.stopLiveLoops();
          return;
        }
        this.companion.scheduleTicketDetailRefresh(this.ticketId, 0);
      }, 1200);
    }
  }

  private badgeFg(kind: string): string {
    if (kind === 'done') {
      return this.theme.success;
    }
    if (kind === 'failed') {
      return this.theme.danger;
    }
    if (kind === 'attention') {
      return this.theme.warning;
    }
    return this.theme.brand;
  }

  private badgeBg(kind: string): string {
    if (kind === 'done') {
      return this.theme.successSoft;
    }
    if (kind === 'failed') {
      return this.theme.dangerSoft;
    }
    if (kind === 'attention') {
      return this.theme.warningSoft;
    }
    return this.theme.brandSoft;
  }

  private resolveRunningStatusText(): string {
    const detail: TicketDetail | null = this.currentDetail;
    const stepCount: number = this.uiSteps.length > 0
      ? this.uiSteps.length
      : (detail?.ticket.stepCount ?? 0);
    const elapsed: string = detail !== null
      ? FormatUtil.formatElapsedMmSs(detail.ticket.createdAt || this.nowMs, this.nowMs)
      : '00:00';
    if (stepCount > 0) {
      return `正在执行 · 第 ${stepCount} 步 · ${elapsed}`;
    }
    return `正在执行 · ${elapsed}`;
  }

  private resolveMetaLeftText(): string {
    const detail: TicketDetail | null = this.currentDetail;
    if (this.uiIsRunning) {
      return '实时同步中';
    }
    if (detail !== null) {
      return FormatUtil.relativeTime(detail.ticket.updatedAt || detail.ticket.createdAt);
    }
    return '';
  }

  private resolveSummaryHeadline(): string {
    const parsed: ParsedActivityDetail | null = this.parsedDetail;
    if (parsed === null) {
      return '';
    }
    const headline: string = (parsed.headline ?? '').trim();
    if (headline.length > 0) {
      return headline;
    }
    return (parsed.fullSummary ?? '').trim();
  }

  private resolveSummaryBody(): string {
    const parsed: ParsedActivityDetail | null = this.parsedDetail;
    if (parsed === null) {
      return '';
    }
    const full: string = (parsed.fullSummary ?? '').trim();
    const headline: string = (parsed.headline ?? '').trim();
    if (full.length === 0 || full === headline) {
      return '';
    }
    return full;
  }

  private resolveThoughts(): Array<string> {
    const parsed: ParsedActivityDetail | null = this.parsedDetail;
    if (parsed === null) {
      return [];
    }
    return parsed.thoughts ?? [];
  }

  @Builder
  private renderDetailBody() {
    if (this.currentDetail !== null && this.parsedDetail !== null) {
      Column({ space: NuonuoSpace.BASE }) {
        // 1. Minimalist Task Header Card (calm pure-opacity state dissolves, zero bounce)
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Stack({ alignContent: Alignment.Start }) {
              if (this.uiIsRunning && this.uiStatusKind === 'running') {
                Row({ space: 6 }) {
                  LivePulseDot({
                    dotColor: this.theme.brand,
                    dotSize: 6.5,
                    reduceMotion: this.session.reduceMotion
                  })
                  Text(this.resolveRunningStatusText())
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(11.5))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.brand)
                    .fontFeature(NuonuoFont.TABULAR_NUMS)
                }
                .alignItems(VerticalAlign.Center)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(this.theme.brandSoft)
                .borderRadius(NuonuoRadius.PILL)
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
              } else {
                Text(this.uiStatusLabel)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11.5))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.badgeFg(this.uiStatusKind))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.badgeBg(this.uiStatusKind))
                  .borderRadius(NuonuoRadius.PILL)
                  .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
              }
            }

            Blank()

            if (this.uiIsRunning) {
              Button('停止')
                .type(ButtonType.Capsule)
                .height(30)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.danger)
                .backgroundColor(this.theme.dangerSoft)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                .onClick(() => {
                  const id: string = this.currentDetail?.ticket.id ?? this.ticketId;
                  this.companion.stopTicket(id).then(() => {
                    this.loadDetail();
                  }).catch(() => {});
                })
            } else if (this.uiStatusKind === 'failed') {
              Button('重试')
                .type(ButtonType.Capsule)
                .height(30)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.brand)
                .backgroundColor(this.theme.brandSoft)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                .onClick(() => {
                  const id: string = this.currentDetail?.ticket.id ?? this.ticketId;
                  this.companion.retryTicket(id).then(() => {
                    this.loadDetail();
                  }).catch(() => {});
                })
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 30 })

          Text(this.currentDetail.ticket.title || this.currentDetail.ticket.name || '后台活动')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(21))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .lineHeight(this.theme.fs(28))

          Row({ space: 10 }) {
            Text(this.resolveMetaLeftText())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontColor(this.uiIsRunning ? this.theme.brand : this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

            if (this.uiSteps.length > 0) {
              Text(`·  共 ${this.uiSteps.length} 步`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
            }
          }

          if (this.currentDetail.files !== undefined && this.currentDetail.files.length > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.currentDetail.files, (file: TicketFileRef) => {
                Row({ space: 6 }) {
                  LucideIcon({ name: 'file_text', iconSize: 13, tintColor: this.theme.brand })
                  Text(file.name)
                    .fontSize(this.theme.fs(12))
                    .fontColor(this.theme.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: 180 })
                }
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
                .margin({ right: 8, top: 6 })
                .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                .onClick(() => {
                  this.onOpenArtifact(file.id, file.name);
                })
              }, (file: TicketFileRef) => file.id)
            }
            .width('100%')
          }

          // Smoothly collapsible 120fps indeterminate progress bar (folds 7vp -> 0vp with calm ease)
          Column() {
            if (this.uiIsRunning) {
              LiveIndeterminateBar({
                barColor: this.theme.brand,
                trackColor: this.theme.brandSoft,
                barHeight: 3,
                reduceMotion: this.session.reduceMotion
              })
                .margin({ top: 4 })
            }
          }
          .width('100%')
          .height(this.uiIsRunning ? 7 : 0)
          .opacity(this.uiIsRunning ? 1 : 0)
          .clip(true)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({
          width: this.uiIsRunning ? 1.1 : 0.75,
          color: this.uiIsRunning ? this.theme.brandBorder : this.theme.hairline
        })
        .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

        // Gmail follow-up summary + version-fenced owner actions (`ticket.followup` capability)
        FollowupCardView({
          ticketId: this.ticketId
        })
          .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))

        // Server-structured result summary (`tickets.timeline`: summaryHeadline / fullSummary)
        if (this.resolveSummaryHeadline().length > 0) {
          Column({ space: 8 }) {
            Text('结果摘要')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
              .width('100%')

            Text(this.resolveSummaryHeadline())
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .lineHeight(this.theme.fs(22))
              .width('100%')

            if (this.resolveSummaryBody().length > 0) {
              Text(this.resolveSummaryBody())
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
                .lineHeight(this.theme.fs(21))
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }

        // Server-extracted reasoning / text thoughts (`tickets.timeline`: thoughts[])
        if (this.resolveThoughts().length > 0) {
          Column({ space: NuonuoSpace.MD }) {
            Text(`思考过程 (${this.resolveThoughts().length})`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .width('100%')

            ForEach(this.resolveThoughts(), (thought: string, idx: number) => {
              Text(thought)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
                .lineHeight(this.theme.fs(21))
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
                .padding({ left: 10, top: 8, right: 10, bottom: 8 })
                .backgroundColor(this.theme.subtle)
                .borderRadius(10)
            }, (thought: string, idx: number) => `${idx}_${thought.length}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }

        // Task-initiated Browser Handoff Banner ("需要你在浏览器里操作一下")
        if (this.currentDetail.ticket.attention !== undefined &&
          this.currentDetail.ticket.attention !== null &&
          this.currentDetail.ticket.attention.kind === 'handoff') {
          BrowserHandoffCard({
            ticket: this.currentDetail.ticket,
            onOpenBrowser: (t: TicketItem) => {
              this.onOpenBrowser({
                targetKey: '',
                ticketId: t.id,
                reason: t.attention !== undefined && t.attention !== null ? t.attention.question : ''
              });
            }
          })
            .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
        }

        // Read-only Task Browser Watch ("看它的浏览器")
        if (this.currentDetail.browser || this.uiIsRunning) {
          BrowserWatchCard({
            ticketId: this.ticketId,
            ticketRunning: this.uiIsRunning,
            onTakeover: () => {
              const reason: string = this.currentDetail?.ticket.attention?.kind === 'handoff'
                ? (this.currentDetail.ticket.attention.question ?? '')
                : '';
              this.onOpenBrowser({
                targetKey: '',
                ticketId: this.ticketId,
                reason: reason
              });
            }
          })
        }

        // 2. Chronological Downward-Extending Execution Trace Card
        Column({ space: NuonuoSpace.MD }) {
          Row({ space: 8 }) {
            Text(`执行轨迹 (${this.uiSteps.length})`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          // Live preparing row calmly dissolves when the first tool step starts
          if (this.showPreparingRow) {
            Row({ space: 12 }) {
              LiveSemanticIcon({
                iconName: this.preparingIconName,
                tintColor: this.theme.brand,
                wellColor: this.theme.brandSoft,
                wellSize: 28,
                iconSize: 15,
                reduceMotion: this.session.reduceMotion
              })
              Column({ space: 0 }) {
                Row() {
                  Text('准备执行')
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .width('100%')
                .constraintSize({ minHeight: 28 })
                .alignItems(VerticalAlign.Center)

                VerticalToolReel({
                  text: this.preparingToolReelText,
                  textColor: this.theme.textSecondary,
                  fontSize: this.theme.fs(12),
                  monospace: this.preparingToolReelText.indexOf(' · ') >= 0,
                  reduceMotion: this.session.reduceMotion
                })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
            .padding({ top: 3, bottom: 3 })
            .alignItems(VerticalAlign.Top)
            .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
          }

          if (!this.showPreparingRow && this.uiSteps.length === 0 && !this.uiIsRunning) {
            Text('本次活动没有额外的执行轨迹')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textSecondary)
              .padding({ top: 4, bottom: 4 })
              .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
          }

          if (this.uiSteps.length > 0) {
            Column() {
              ForEach(this.uiSteps, (stepState: AnimatedStepState) => {
                ActivityStepRow({
                  state: stepState,
                  onSelectStep: (liveStep: TimelineStepItem) => {
                    this.onSelectStep(this.ticketId, liveStep);
                  }
                })
              }, (stepState: AnimatedStepState) => stepState.stableKey)
            }
            .width('100%')
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
      }
      .width('100%')
    }
  }

  build() {
    HdsNavDestination() {
      Refresh({ refreshing: $$this.refreshing }) {
        Scroll(this.scroller) {
          Column({ space: NuonuoSpace.BASE }) {
            if (this.errorText.length > 0) {
              Column({ space: 10 }) {
                LucideIcon({ name: 'shield_alert', iconSize: 26, tintColor: this.theme.danger })
                Text(this.errorText)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textSecondary)
                Button('重新加载')
                  .type(ButtonType.Capsule)
                  .height(34)
                  .fontSize(this.theme.fs(12.5))
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.loadDetail();
                  })
              }
              .width('100%')
              .padding({ top: 64 })
              .alignItems(HorizontalAlign.Center)
            } else if (this.currentDetail === null || this.parsedDetail === null) {
              Column({ space: 10 }) {
                LoadingProgress()
                  .width(32)
                  .height(32)
                  .color(this.theme.brand)
                Text('正在加载活动轨迹…')
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textTertiary)
              }
              .width('100%')
              .padding({ top: 80 })
              .alignItems(HorizontalAlign.Center)
            } else {
              this.renderDetailBody();
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: 680 })
          .padding({
            left: NuonuoSpace.BASE,
            right: NuonuoSpace.BASE,
            top: 64 + this.winUtil.topSafeAreaVp,
            bottom: 40 + this.winUtil.bottomSafeAreaVp
          })
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .scrollBar(BarState.Off)
        .backgroundColor(this.theme.canvas)
      }
      .width('100%')
      .height('100%')
      .onRefreshing(() => {
        this.handleManualRefresh();
      })
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: { title: { mainTitle: '活动详情' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}

/**
 * L3 — Single Tool Step Internal Detail Page pushed from L2 timeline.
 * Subscribes reactively to CompanionStore.activeTicketSteps by stable stepKey so opening
 * a running tool shows its full command/input & live-arriving output with calm transitions.
 */
@ComponentV2
export struct ActivityStepPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param ticketId: string = '';
  @Param stepKey: string = '';
  @Require @Param initialStep: TimelineStepItem;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private expanded: boolean = false;
  private readonly scroller: Scroller = new Scroller();
  private isPageActive: boolean = true;
  private pollTimerId: number = -1;

  @Computed
  get step(): TimelineStepItem {
    const lookupKey: string = this.stepKey.length > 0
      ? this.stepKey
      : CompanionStore.resolveStepStableKey(this.initialStep);
    const live: TimelineStepItem | null = this.companion.findActiveTicketStep(lookupKey);
    return live !== null ? live : this.initialStep;
  }

  aboutToAppear(): void {
    this.isPageActive = true;
    this.syncRunningPoll();
  }

  aboutToDisappear(): void {
    this.isPageActive = false;
    this.stopRunningPoll();
  }

  @ComponentActive
  onStepActive(): void {
    this.isPageActive = true;
    if (this.step.status === 'running' && this.ticketId.length > 0) {
      this.companion.scheduleTicketDetailRefresh(this.ticketId, 60);
    }
    this.syncRunningPoll();
  }

  @ComponentInactive
  onStepInactive(): void {
    this.isPageActive = false;
    this.stopRunningPoll();
  }

  @Monitor('companion.activeTicketSteps', 'companion.workerStateSeq')
  onActiveStepsChanged(): void {
    this.syncRunningPoll();
  }

  private stopRunningPoll(): void {
    if (this.pollTimerId >= 0) {
      clearInterval(this.pollTimerId);
      this.pollTimerId = -1;
    }
  }

  private syncRunningPoll(): void {
    const shouldPoll: boolean = this.isPageActive &&
      this.ticketId.length > 0 &&
      this.step.status === 'running';
    if (!shouldPoll) {
      this.stopRunningPoll();
      return;
    }
    if (this.pollTimerId < 0) {
      this.pollTimerId = setInterval(() => {
        if (!this.isPageActive || this.step.status !== 'running') {
          this.stopRunningPoll();
          return;
        }
        this.companion.scheduleTicketDetailRefresh(this.ticketId, 0);
      }, 1200);
    }
  }

  private copyPlainText(text: string, label: string): void {
    const body: string = text.trim();
    if (body.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, body);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.session.showSnack(`已复制${label}`, 'neutral');
      }).catch(() => {});
    } catch (err) {
      // ignore clipboard errors
    }
  }

  private statusLabel(status: string): string {
    if (status === 'failed') {
      return '执行失败';
    }
    if (status === 'running') {
      return '运行中';
    }
    return '执行完成';
  }

  private statusFg(status: string): string {
    if (status === 'failed') {
      return this.theme.danger;
    }
    if (status === 'running') {
      return this.theme.brand;
    }
    return this.theme.success;
  }

  private statusBg(status: string): string {
    if (status === 'failed') {
      return this.theme.dangerSoft;
    }
    if (status === 'running') {
      return this.theme.brandSoft;
    }
    return this.theme.successSoft;
  }

  private displayOutput(): string {
    const full: string = this.step.outputText;
    if (this.expanded || full.length <= 2000) {
      return full;
    }
    return full.substring(0, 2000);
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.BASE }) {
          // Tool Step Header Card
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              Stack({ alignContent: Alignment.Center }) {
                if (this.step.status === 'running') {
                  LiveSemanticIcon({
                    iconName: this.step.iconName,
                    tintColor: this.theme.brand,
                    wellColor: this.theme.brandSoft,
                    wellSize: 30,
                    iconSize: 16,
                    reduceMotion: this.session.reduceMotion
                  })
                    .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                } else {
                  Stack({ alignContent: Alignment.Center }) {
                    LucideIcon({
                      name: this.step.status === 'failed' ? 'shield_alert' : 'circle_check',
                      iconSize: 16,
                      tintColor: this.statusFg(this.step.status)
                    })
                  }
                  .width(30)
                  .height(30)
                  .borderRadius(15)
                  .backgroundColor(this.statusBg(this.step.status))
                  .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                }
              }
              .width(30)
              .height(30)

              Column() {
                SmoothCrossfadeText({
                  text: this.step.title,
                  fontColor: this.theme.textPrimary,
                  fontSize: this.theme.fs(18),
                  fontWeight: FontWeight.Medium,
                  fontFamily: NuonuoFont.SANS,
                  reduceMotion: this.session.reduceMotion
                })
              }
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Flex({ wrap: FlexWrap.Wrap }) {
              Text(this.statusLabel(this.step.status))
                .fontSize(this.theme.fs(11.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.statusFg(this.step.status))
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(this.statusBg(this.step.status))
                .borderRadius(NuonuoRadius.PILL)
                .margin({ right: 8, bottom: 4 })
                .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

              Row({ space: 5 }) {
                LucideIcon({ name: this.step.iconName, iconSize: 13, tintColor: this.theme.textSecondary })
                Text(this.step.tool)
                  .fontFamily('monospace')
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textPrimary)
              }
              .padding({ left: 9, right: 9, top: 4, bottom: 4 })
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.PILL)
              .margin({ right: 8, bottom: 4 })

              if (this.step.durationLabel.length > 0) {
                Text(`耗时 ${this.step.durationLabel}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textTertiary)
                  .fontFeature(NuonuoFont.TABULAR_NUMS)
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .margin({ right: 8, bottom: 4 })
                  .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
              }
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Command / Input & Output Detail Card
          Column({ space: NuonuoSpace.MD }) {
            if (this.step.commandOrInput.length > 0) {
              Column({ space: 8 }) {
                Row() {
                  Text('执行指令与参数')
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textTertiary)
                  Blank()
                  Row({ space: 4 }) {
                    LucideIcon({ name: 'copy', iconSize: 13, tintColor: this.theme.textSecondary })
                    Text('复制')
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.textSecondary)
                  }
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .onClick(() => {
                    this.copyPlainText(this.step.commandOrInput, '命令参数');
                  })
                }
                .width('100%')

                Column() {
                  SelectionContainer() {
                    Text(this.step.commandOrInput)
                      .fontFamily('monospace')
                      .fontSize(this.theme.fs(13))
                      .fontColor(this.theme.textPrimary)
                      .lineHeight(this.theme.fs(20))
                      .width('100%')
                  }
                  .copyOption(CopyOptions.LocalDevice)
                  .caretColor(this.theme.brand)
                  .selectedBackgroundColor(this.theme.brandSoft)
                  .width('100%')
                }
                .width('100%')
                .padding(NuonuoSpace.MD)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
            }

            Column({ space: 8 }) {
              Row() {
                Text('执行输出')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textTertiary)
                Blank()
                if (this.step.outputText.length > 0) {
                  Row({ space: 4 }) {
                    LucideIcon({ name: 'copy', iconSize: 13, tintColor: this.theme.textSecondary })
                    Text('复制')
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.textSecondary)
                  }
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .backgroundColor(this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
                  .onClick(() => {
                    this.copyPlainText(this.step.outputText, '执行输出');
                  })
                }
              }
              .width('100%')

              if (this.step.outputText.length === 0) {
                Row({ space: 8 }) {
                  if (this.step.status === 'running' && !this.session.reduceMotion) {
                    LivePulseDot({
                      dotColor: this.theme.brand,
                      dotSize: 6.5,
                      reduceMotion: this.session.reduceMotion
                    })
                  }
                  Text(this.step.status === 'running' ? '正在执行中，等待返回结果…' : '该步骤未返回文本输出')
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontColor(this.theme.textSecondary)
                }
                .alignItems(VerticalAlign.Center)
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
              } else {
                Column() {
                  SelectionContainer() {
                    Text(this.displayOutput())
                      .fontFamily('monospace')
                      .fontSize(this.theme.fs(12.5))
                      .fontColor(this.theme.textPrimary)
                      .lineHeight(this.theme.fs(20))
                      .width('100%')
                  }
                  .copyOption(CopyOptions.LocalDevice)
                  .caretColor(this.theme.brand)
                  .selectedBackgroundColor(this.theme.brandSoft)
                  .width('100%')
                }
                .width('100%')
                .padding(NuonuoSpace.MD)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))

                if (!this.expanded && this.step.outputText.length > 2000) {
                  Button(`展开全部输出（共 ${this.step.outputText.length} 字）`)
                    .type(ButtonType.Capsule)
                    .height(34)
                    .fontSize(this.theme.fs(12))
                    .fontColor(this.theme.brand)
                    .backgroundColor(this.theme.brandSoft)
                    .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                    .onClick(() => {
                      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(this.session.reduceMotion), () => {
                        this.expanded = true;
                      });
                    })
                }
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({
          left: NuonuoSpace.BASE,
          right: NuonuoSpace.BASE,
          top: 64 + this.winUtil.topSafeAreaVp,
          bottom: 40 + this.winUtil.bottomSafeAreaVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      content: { title: { mainTitle: '步骤详情' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}
