import {
  ComponentActive,
  ComponentContent,
  ComponentInactive,
  LengthMetrics,
  TextModifier
} from '@kit.ArkUI';
import {
  DividerShowType,
  HdsListItemCard,
  HdsNavigation,
  HdsNavigationMenuContentOptions,
  HdsNavigationMenuItemOptions,
  HdsNavigationTitleMode,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { ActivityTimeline, TimelineStepItem } from '../../core/api/ActivityTimeline';
import { FollowupAttentionHelper } from '../../core/api/FollowupAttentionHelper';
import {
  ApprovalItem,
  CompanionSheetTab,
  MemoryItem,
  MochiStatus,
  TicketItem
} from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { BrowserHandoffCard } from '../../shared/components/BrowserHandoffCard';
import { LiveSemanticIcon, VerticalToolReel } from '../../shared/components/ActivityLivePrimitives';
import { LiveIndeterminateBar } from '../../shared/components/LiveIndeterminateBar';
import { LucideIcon, resolveLucideResource } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  buildHdsTitleBarStyle,
  resolveHdsMaterialLevel
} from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  resolveCompanionCanvasColor
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { ArtifactPreviewPage } from '../feed/ArtifactPreviewPage';
import { ActivityDetailPage, ActivityStepPage } from './ActivityDetailViews';
import { AttentionControlsCard, DigestPanelCard } from './FollowupAttentionViews';
import { BrowserPaneView, BrowserTakeoverLaunchSpec } from './BrowserPaneView';
import { BrowserTakeoverPage } from './BrowserTakeoverPage';
import {
  COMPANION_EDGE_PADDING_VP,
  normalizeCompanionTabIndex,
  resolveCompanionContentTopPadding
} from './CompanionHeaderLayout';
import {
  buildCompanionTitleBarHost,
  CompanionTitleBarState
} from './CompanionTitleBar';
import { MemoriesPage } from './MemoriesPage';
import { MoodDetailPage } from './MoodDetailPage';
import { MochiNodeBridge } from '../shell/MochiNodeBridge';

interface CompanionRouteParam {
  ticketId?: string;
  stepKey?: string;
  step?: TimelineStepItem;
  artifactId?: string;
  title?: string;
  browserSpec?: BrowserTakeoverLaunchSpec;
}

/**
 * Reactive L1 Activity Ticket Card subscribed directly to CompanionStore @Trace state by ticketId.
 * Keeps stable ForEach node identity across live step/status/workerText updates with zero recreate flicker.
 */
@ComponentV2
struct ActivityTicketCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticketId: string;
  @Event onOpenTicket: (ticketId: string) => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private nowMs: number = Date.now();
  @Local private uiRunning: boolean = false;
  @Local private uiStatusKind: string = 'running';
  @Local private uiBadgeLabel: string = '';
  @Local private uiCompletedSubtitle: string = '';
  @Local private uiShowRetry: boolean = false;

  private isCardActive: boolean = true;
  private tickTimerId: number = -1;
  private syncTimerId: number = -1;

  @Computed
  get ticket(): TicketItem | null {
    return this.companion.findTicket(this.ticketId);
  }

  @Computed
  get isRunning(): boolean {
    return this.companion.isTicketLiveRunning(this.ticket);
  }

  @Computed
  get runningReelLine(): string {
    return this.companion.resolveRunningToolReelLine(this.ticketId, this.ticket, null);
  }

  @Computed
  get liveIconName(): string {
    return this.companion.resolveTicketLiveIconName(this.ticketId, this.ticket);
  }

  @Computed
  get followupSummaryLine(): string {
    const t: TicketItem | null = this.ticket;
    if (t === null || t.followup === undefined || t.followup === null) {
      return '';
    }
    if (!this.session.hasFeature(FollowupAttentionHelper.FEATURE_FOLLOWUP)) {
      return '';
    }
    const f = t.followup;
    const target: string = FollowupAttentionHelper.followupTargetLabel(f);
    const phase: string = FollowupAttentionHelper.followupPhase(f);
    const pausedSuffix: string = f.paused === true ? ' · 已暂停后台检查' : '';
    if (phase === 'waiting') {
      const due: string = FollowupAttentionHelper.formatFollowupTime(f.dueAt, f.timezone);
      return due.length > 0
        ? `等 ${target} 回复 · ${due} 检查${pausedSuffix}`
        : `等 ${target} 回复${pausedSuffix}`;
    }
    if (phase === 'delivered') {
      return `给 ${target} 的草稿已备好${pausedSuffix}`;
    }
    return `${FollowupAttentionHelper.followupStatusLabel(f.status)} · ${target}${pausedSuffix}`;
  }

  aboutToAppear(): void {
    this.applyVisualSnapshot(false);
    this.syncLiveLoops();
  }

  aboutToDisappear(): void {
    this.isCardActive = false;
    this.stopTickTimer();
    if (this.syncTimerId >= 0) {
      clearTimeout(this.syncTimerId);
      this.syncTimerId = -1;
    }
  }

  @ComponentActive
  onCardActive(): void {
    this.isCardActive = true;
    this.applyVisualSnapshot(false);
    this.syncLiveLoops();
  }

  @ComponentInactive
  onCardInactive(): void {
    this.isCardActive = false;
    this.stopTickTimer();
  }

  @Monitor('companion.tickets', 'companion.workerStateSeq')
  onLiveSourceChanged(): void {
    this.syncLiveLoops();
    if (this.syncTimerId >= 0) {
      clearTimeout(this.syncTimerId);
    }
    // Defer out of @Monitor microtask so UIUtils.applySync inside animateV2 executes cleanly.
    this.syncTimerId = setTimeout(() => {
      this.syncTimerId = -1;
      if (this.isCardActive) {
        this.applyVisualSnapshot(true);
      }
    }, 0);
  }

  private applyVisualSnapshot(animated: boolean): void {
    const t: TicketItem | null = this.ticket;
    if (t === null) {
      return;
    }
    const nextRunning: boolean = this.isRunning;
    const nextKind: string = ActivityTimeline.resolveStatusKind(t);
    const nextBadge: string = this.resolveBadgeLabel(t, nextRunning, nextKind);
    const nextSub: string = nextRunning ? '' : this.resolveCompletedSubtitle(t);
    const nextRetry: boolean = !nextRunning && t.ended !== null && t.ended !== undefined &&
      t.ended.outcome !== 'completed';
    if (this.uiRunning === nextRunning &&
      this.uiStatusKind === nextKind &&
      this.uiBadgeLabel === nextBadge &&
      this.uiCompletedSubtitle === nextSub &&
      this.uiShowRetry === nextRetry) {
      return;
    }
    const commit = (): void => {
      this.uiRunning = nextRunning;
      this.uiStatusKind = nextKind;
      this.uiBadgeLabel = nextBadge;
      this.uiCompletedSubtitle = nextSub;
      this.uiShowRetry = nextRetry;
    };
    if (animated) {
      NuonuoMotion.animateV2(this.getUIContext(), NuonuoMotion.activityFlowCurve(this.session.reduceMotion), commit);
    } else {
      commit();
    }
  }

  private stopTickTimer(): void {
    if (this.tickTimerId >= 0) {
      clearInterval(this.tickTimerId);
      this.tickTimerId = -1;
    }
  }

  private syncLiveLoops(): void {
    const running: boolean = this.isCardActive && this.isRunning;
    if (running) {
      if (this.tickTimerId < 0) {
        this.nowMs = Date.now();
        this.tickTimerId = setInterval(() => {
          if (!this.isCardActive || !this.isRunning) {
            this.stopTickTimer();
            return;
          }
          this.nowMs = Date.now();
        }, 1000);
      }
    } else {
      this.stopTickTimer();
    }
  }

  private resolveStatusFgByKind(kind: string): string {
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

  private resolveStatusBgByKind(kind: string): string {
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

  private resolveStatusBorderByKind(kind: string): string {
    if (kind === 'done') {
      return this.theme.successBorder;
    }
    if (kind === 'failed') {
      return this.theme.dangerBorder;
    }
    if (kind === 'attention') {
      return this.theme.warningBorder;
    }
    return this.theme.brandBorder;
  }

  private resolveCompletedSubtitle(ticket: TicketItem): string {
    const serverSupported: boolean = this.session.hasFeature(ActivityTimeline.SERVER_TIMELINE_FEATURE);
    return ActivityTimeline.resolveCardSubtitle(ticket, serverSupported);
  }

  private resolveBadgeLabel(ticket: TicketItem, running: boolean, kind: string): string {
    if (running && kind === 'running') {
      const steps: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 0;
      return steps > 0 ? `第 ${steps} 步` : '进行中';
    }
    return ActivityTimeline.resolveStatusLabel(ticket);
  }

  private resolveMetaLine(ticket: TicketItem): string {
    const steps: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 0;
    if (this.uiRunning) {
      const elapsed: string = FormatUtil.formatElapsedMmSs(ticket.createdAt || this.nowMs, this.nowMs);
      const jobsSuffix: string = ticket.runningJobs !== undefined && ticket.runningJobs > 0
        ? ` · ${ticket.runningJobs} 个后台命令`
        : '';
      return `正在执行 · 已用时 ${elapsed}${jobsSuffix}`;
    }
    const timeLabel: string = FormatUtil.relativeTime(ticket.updatedAt || ticket.createdAt);
    if (steps > 0) {
      return `共 ${steps} 步 · ${timeLabel}`;
    }
    return timeLabel;
  }

  build() {
    if (this.ticket !== null) {
      Column({ space: 10 }) {
        Row({ space: 10 }) {
          // Fixed 34x34 icon well: smoothly morphs LiveSemanticIcon <-> completed/failed badge
          Stack({ alignContent: Alignment.Center }) {
            if (this.uiRunning && this.uiStatusKind === 'running') {
              LiveSemanticIcon({
                iconName: this.liveIconName,
                tintColor: this.theme.brand,
                wellColor: this.theme.brandSoft,
                wellSize: 34,
                iconSize: 17,
                reduceMotion: this.session.reduceMotion
              })
                .transition(NuonuoMotion.iconMorphTransition(this.session.reduceMotion))
            } else {
              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({
                  name: ActivityTimeline.resolveTicketIcon(this.ticket),
                  iconSize: 17,
                  tintColor: this.resolveStatusFgByKind(this.uiStatusKind)
                })
              }
              .width(34)
              .height(34)
              .borderRadius(17)
              .backgroundColor(this.resolveStatusBgByKind(this.uiStatusKind))
              .transition(NuonuoMotion.iconMorphTransition(this.session.reduceMotion))
            }
          }
          .width(34)
          .height(34)

          Text(this.ticket.title || this.ticket.name || '后台活动')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.BODY))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)

          Text(this.uiBadgeLabel.length > 0 ? this.uiBadgeLabel : ActivityTimeline.resolveStatusLabel(this.ticket))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.resolveStatusFgByKind(this.uiStatusKind))
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .padding({ left: 9, right: 9, top: 3, bottom: 3 })
            .backgroundColor(this.resolveStatusBgByKind(this.uiStatusKind))
            .borderRadius(NuonuoRadius.PILL)
            .border({ width: 0.75, color: this.resolveStatusBorderByKind(this.uiStatusKind) })
            .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

          LucideIcon({ name: 'chevron_right', iconSize: 15, tintColor: this.theme.textTertiary })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Running single-line vertical rolling tools reel (folds smoothly 20vp -> 0vp when finished)
        Column() {
          VerticalToolReel({
            text: this.runningReelLine,
            textColor: this.theme.textSecondary,
            fontSize: this.theme.fs(12),
            monospace: this.runningReelLine.indexOf(' · ') >= 0,
            reduceMotion: this.session.reduceMotion
          })
        }
        .width('100%')
        .height(this.uiRunning ? 20 : 0)
        .opacity(this.uiRunning ? 1 : 0)
        .padding({ left: 44 })
        .clip(true)

        if (!this.uiRunning && this.uiCompletedSubtitle.length > 0) {
          Text(this.uiCompletedSubtitle)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .lineHeight(this.theme.fs(20))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 44 })
            .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
        }

        if (this.followupSummaryLine.length > 0) {
          Row({ space: 6 }) {
            LucideIcon({ name: 'refresh_cw', iconSize: 12, tintColor: this.theme.textTertiary })
            Text(this.followupSummaryLine)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textSecondary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 44 })
          .alignItems(VerticalAlign.Center)
          .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
        }

        Row({ space: 8 }) {
          Text(this.resolveMetaLine(this.ticket))
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.uiRunning ? this.theme.brand : this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))

          Blank()

          if (this.uiRunning) {
            Button('停止')
              .type(ButtonType.Capsule)
              .height(28)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.danger)
              .backgroundColor(this.theme.dangerSoft)
              .border({ width: 0.75, color: this.theme.dangerBorder })
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .transition(NuonuoMotion.pillRevealTransition(this.session.reduceMotion))
              .onClick(() => {
                if (this.ticket !== null) {
                  this.companion.stopTicket(this.ticket.id).catch(() => {});
                }
              })
          } else if (this.uiShowRetry) {
            Button('重试')
              .type(ButtonType.Capsule)
              .height(28)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
              .backgroundColor(this.theme.brandSoft)
              .border({ width: 0.75, color: this.theme.brandBorder })
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .transition(NuonuoMotion.pillRevealTransition(this.session.reduceMotion))
              .onClick(() => {
                if (this.ticket !== null) {
                  this.companion.retryTicket(this.ticket.id).catch(() => {});
                }
              })
          }
        }
        .width('100%')
        .padding({ left: 44 })
        .alignItems(VerticalAlign.Center)

        // Smoothly collapsible 120fps GPU progress bar
        Column() {
          if (this.uiRunning) {
            LiveIndeterminateBar({
              barColor: this.theme.brand,
              trackColor: this.theme.brandSoft,
              barHeight: 3,
              reduceMotion: this.session.reduceMotion
            })
              .margin({ top: 2 })
          }
        }
        .width('100%')
        .height(this.uiRunning ? 5 : 0)
        .opacity(this.uiRunning ? 1 : 0)
        .padding({ left: 44 })
        .clip(true)
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(20)
      .border({
        width: this.uiRunning ? 1.1 : 0.85,
        color: this.uiRunning ? this.theme.brandBorder : this.theme.hairline
      })
      .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
      .shadow(this.theme.cardShadow())
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .onClick(() => {
        if (this.ticket !== null) {
          this.onOpenTicket(this.ticket.id);
        }
      })
    }
  }
}

const ROUTE_ACTIVITY_DETAIL: string = 'companion_activity_detail';
const ROUTE_ACTIVITY_STEP: string = 'companion_activity_step';
const ROUTE_MOOD_DETAIL: string = 'companion_mood_detail';
const ROUTE_MEMORIES: string = 'companion_memories';
const ROUTE_ARTIFACT_PREVIEW: string = 'companion_artifact_preview';
const ROUTE_BROWSER_TAKEOVER: string = 'companion_browser_takeover';

/**
 * Full-Screen Companion Overlay launched via liquid spring morph from the Mochi pill/header.
 * - Real native HdsNavigation MINI titleBar (GRADIENT_BLUR + ADAPTIVE/IMMERSIVE systemMaterial +
 *   bindToScrollable([rootScroller])) hosting a persistent ComponentContent + native menu:
 *     - Left: 40x40vp HDS glass orb centering the 36x36vp '#nuonuo_companion_mochi_slot'
 *     - Center: Native API 26 TabSegmentButtonV2 (activity / globe / sparkles, zero text labels)
 *     - Right: Native HdsNavigation.titleBar.content.menu close item (Lucide 'x' + accessible label)
 * - Root Scroll flows underneath the native titleBar across all 3 tabs while reserving real safe area.
 * - Inner HdsNavigation stack keeps ALL sub-pages inside Companion so back always returns to
 *   the parent Companion tab instead of dropping out to main Chat:
 *     - L1 Activity List -> L2 Activity Timeline -> L3 Single Step Detail / Artifact Preview
 *     - "它是谁" -> 个性与心境 (MoodDetailPage) & 长期记忆编年史 (MemoriesPage)
 * - Root-level pull-down gesture smoothly scales & shrinks back into the origin Mochi anchor.
 * - Redline: NEVER place Permissions management inside Companion.
 */
@ComponentV2
export struct CompanionSheet {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param topSafeInsetVp: number = 0;
  @Param mochiBridge: MochiNodeBridge | null = null;
  @Event onClose: () => void = () => {};
  @Event onPullDownMove: (dyDownVp: number) => void = () => {};
  @Event onPullDownEnd: (dyDownVp: number, velocityDownVpSec: number) => void = () => {};

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private selectedTab: number = 0;
  @Local private tabSwitchDir: number = 1;
  @Local private editingMemoryId: string = '';
  @Local private editingMemoryDraft: string = '';
  @Local private busyMemoryId: string = '';
  @Local private innerStackDepth: number = 0;
  @Local private isSheetActive: boolean = true;

  private readonly innerStack: NavPathStack = new NavPathStack();
  private readonly rootScroller: Scroller = new Scroller();
  private readonly titleBarState: CompanionTitleBarState = new CompanionTitleBarState();
  private titleBarContent: ComponentContent<Object> | null = null;
  private pullDownActive: boolean = false;
  private pullDownStartOffsetY: number = 0;
  private lastPullDownDy: number = 0;
  private livePollTimerId: number = -1;

  aboutToAppear(): void {
    this.isSheetActive = true;
    this.selectedTab = normalizeCompanionTabIndex(this.session.companionSheetTab as number);
    this.initTitleBarBridge();
    const popInner = (): boolean => {
      return this.popInnerPage();
    };
    this.session.setCompanionBackHandler(() => {
      if (popInner()) {
        return true;
      }
      this.onClose();
      return true;
    }, popInner);
    if (this.session.authenticated) {
      this.companion.refreshTickets().catch(() => {});
      this.approvals.refreshApprovals().catch(() => {});
      if (this.session.isAdmin()) {
        this.companion.refreshBrowsers().catch(() => {});
      }
      this.companion.refreshIdentity().catch(() => {});
    }
    this.syncActivitySafetyPoll();
  }

  aboutToDisappear(): void {
    this.isSheetActive = false;
    this.stopActivitySafetyPoll();
    this.session.setCompanionBackHandler(null, null);
    if (this.titleBarContent !== null) {
      try {
        this.titleBarContent.dispose();
      } catch (err) {
        // ignore
      }
      this.titleBarContent = null;
    }
  }

  private initTitleBarBridge(): void {
    this.titleBarState.theme = this.theme;
    this.titleBarState.selectedTab = this.selectedTab;
    this.titleBarState.mochiBridge = this.mochiBridge;
    this.titleBarState.onSelectTab = (idx: number) => {
      this.handleSelectTab(idx);
    };
    try {
      this.titleBarContent = new ComponentContent<Object>(
        this.getUIContext(),
        wrapBuilder<[Object]>(buildCompanionTitleBarHost),
        this.titleBarState
      );
    } catch (err) {
      this.titleBarContent = null;
    }
  }

  @Monitor('theme')
  onThemeChanged(): void {
    this.titleBarState.theme = this.theme;
  }

  @Monitor('mochiBridge')
  onMochiBridgeChanged(): void {
    this.titleBarState.mochiBridge = this.mochiBridge;
  }

  @ComponentActive
  onSheetActive(): void {
    this.isSheetActive = true;
    if (this.session.authenticated && this.selectedTab === 0 && this.innerStackDepth === 0) {
      this.companion.scheduleTicketsRefresh(80);
    }
    this.syncActivitySafetyPoll();
  }

  @ComponentInactive
  onSheetInactive(): void {
    this.isSheetActive = false;
    this.stopActivitySafetyPoll();
  }

  @Monitor('session.companionSheetTab')
  onExternalTabChanged(): void {
    const nextTab: number = normalizeCompanionTabIndex(this.session.companionSheetTab as number);
    if (nextTab !== this.selectedTab) {
      this.tabSwitchDir = nextTab > this.selectedTab ? 1 : -1;
      this.selectedTab = nextTab;
      this.titleBarState.selectedTab = nextTab;
      this.resetRootScrollToTop();
    }
  }

  private resetRootScrollToTop(): void {
    try {
      this.rootScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    } catch (err) {
      // ignore if scroller is not attached yet
    }
  }

  private handleSelectTab(rawIdx: number): void {
    const idx: number = normalizeCompanionTabIndex(rawIdx);
    if (idx !== this.selectedTab) {
      this.tabSwitchDir = idx > this.selectedTab ? 1 : -1;
      this.selectedTab = idx;
      this.titleBarState.selectedTab = idx;
      this.session.companionSheetTab = idx as CompanionSheetTab;
      this.resetRootScrollToTop();
    }
    if (this.session.authenticated) {
      if (idx === 0) {
        this.companion.scheduleTicketsRefresh(40);
        this.approvals.refreshApprovals().catch(() => {});
      } else if (idx === 1) {
        if (this.session.isAdmin()) {
          this.companion.refreshBrowsers().catch(() => {});
        }
      } else if (idx === 2) {
        this.companion.refreshIdentity().catch(() => {});
      }
    }
  }

  private resolveRootTopContentPadding(): number {
    const safeTop: number = Math.max(this.winUtil.topSafeAreaVp, this.topSafeInsetVp);
    return resolveCompanionContentTopPadding(safeTop);
  }

  private buildTitleBarMenus(): HdsNavigationMenuContentOptions {
    const items: Array<HdsNavigationMenuItemOptions> = [
      {
        content: {
          label: `关闭${this.session.getAssistantName()}伴随页`,
          icon: resolveLucideResource('x'),
          componentId: 'nuonuo_companion_close_btn',
          isEnabled: true,
          action: () => {
            this.onClose();
          }
        }
      }
    ];
    return { value: items };
  }

  @Monitor('companion.activeTicketCount', 'selectedTab', 'innerStackDepth')
  onActivityVisibilityChanged(): void {
    this.syncActivitySafetyPoll();
  }

  private stopActivitySafetyPoll(): void {
    if (this.livePollTimerId >= 0) {
      clearInterval(this.livePollTimerId);
      this.livePollTimerId = -1;
    }
  }

  /**
   * Running-only safety-net sync (zero polling when idle): keeps L1 Activity cards live
   * even across transient network jitter or long-running shell commands.
   */
  private syncActivitySafetyPoll(): void {
    const shouldPoll: boolean = this.isSheetActive &&
      this.session.authenticated &&
      this.selectedTab === 0 &&
      this.innerStackDepth === 0 &&
      this.companion.activeTicketCount > 0;
    if (!shouldPoll) {
      this.stopActivitySafetyPoll();
      return;
    }
    if (this.livePollTimerId < 0) {
      this.livePollTimerId = setInterval(() => {
        if (!this.isSheetActive || this.selectedTab !== 0 || this.innerStackDepth !== 0 ||
          this.companion.activeTicketCount <= 0) {
          this.stopActivitySafetyPoll();
          return;
        }
        this.companion.scheduleTicketsRefresh(0);
      }, 3000);
    }
  }

  private popInnerPage(): boolean {
    if (this.innerStack.size() > 0) {
      this.innerStack.pop(true);
      this.syncInnerDepth();
      if (this.innerStack.size() === 0 && this.session.authenticated) {
        if (this.selectedTab === 0) {
          this.companion.scheduleTicketsRefresh(60);
        } else if (this.selectedTab === 1 && this.session.isAdmin()) {
          this.companion.refreshBrowsers().catch(() => {});
        }
      }
      return true;
    }
    return false;
  }

  private pushBrowserTakeover(spec: BrowserTakeoverLaunchSpec): void {
    const param: CompanionRouteParam = { browserSpec: spec };
    this.innerStack.pushPath({ name: ROUTE_BROWSER_TAKEOVER, param: param }, true);
    this.syncInnerDepth();
  }

  private openTicketBrowserHandoff(ticket: TicketItem): void {
    const question: string = ticket.attention !== undefined && ticket.attention !== null
      ? ticket.attention.question
      : '';
    this.pushBrowserTakeover({
      targetKey: '',
      ticketId: ticket.id,
      reason: question
    });
  }

  private pushActivityDetail(ticketId: string): void {
    const param: CompanionRouteParam = { ticketId: ticketId };
    this.innerStack.pushPath({ name: ROUTE_ACTIVITY_DETAIL, param: param }, true);
    this.syncInnerDepth();
  }

  private pushActivityStep(ticketId: string, step: TimelineStepItem): void {
    const param: CompanionRouteParam = {
      ticketId: ticketId,
      stepKey: CompanionStore.resolveStepStableKey(step),
      step: step
    };
    this.innerStack.pushPath({ name: ROUTE_ACTIVITY_STEP, param: param }, true);
    this.syncInnerDepth();
  }

  private pushMoodDetail(): void {
    this.innerStack.pushPath({ name: ROUTE_MOOD_DETAIL }, true);
    this.syncInnerDepth();
  }

  private pushMemories(): void {
    this.innerStack.pushPath({ name: ROUTE_MEMORIES }, true);
    this.syncInnerDepth();
  }

  private pushArtifactPreview(artifactId: string, title: string): void {
    const param: CompanionRouteParam = { artifactId: artifactId, title: title };
    this.innerStack.pushPath({ name: ROUTE_ARTIFACT_PREVIEW, param: param }, true);
    this.syncInnerDepth();
  }

  private syncInnerDepth(): void {
    this.innerStackDepth = this.innerStack.size();
  }

  private handleApprovalDecision(item: ApprovalItem, approve: boolean, scope?: string): void {
    this.approvals.submitDecision(item.id, approve, scope, this.session.isAdmin()).then(() => {
      this.session.showSnack(approve ? '已确认执行' : '已拒绝该操作', approve ? 'success' : 'neutral');
    }).catch((err: Object) => {
      const msg: string = err instanceof Error ? err.message : '操作失败';
      this.session.showSnack(msg, 'danger');
    });
  }

  private async confirmMemory(mem: MemoryItem): Promise<void> {
    if (this.busyMemoryId === mem.id) {
      return;
    }
    this.busyMemoryId = mem.id;
    try {
      const edited: string | undefined = this.editingMemoryId === mem.id ? this.editingMemoryDraft : undefined;
      await this.companion.confirmPendingMemory(mem.id, edited);
      this.editingMemoryId = '';
      this.editingMemoryDraft = '';
      this.session.showSnack('已写入长期记忆', 'success');
    } catch (err) {
      this.session.showSnack('确认记忆失败', 'danger');
    } finally {
      this.busyMemoryId = '';
    }
  }

  private async rejectMemory(mem: MemoryItem): Promise<void> {
    if (this.busyMemoryId === mem.id) {
      return;
    }
    this.busyMemoryId = mem.id;
    try {
      await this.companion.rejectPendingMemory(mem.id);
      if (this.editingMemoryId === mem.id) {
        this.editingMemoryId = '';
        this.editingMemoryDraft = '';
      }
      this.session.showSnack('已丢弃待确认记忆', 'neutral');
    } catch (err) {
      this.session.showSnack('丢弃记忆失败', 'danger');
    } finally {
      this.busyMemoryId = '';
    }
  }

  private isRootScrollAtTop(): boolean {
    try {
      return this.rootScroller.currentOffset().yOffset <= 2;
    } catch (err) {
      return true;
    }
  }

  @Builder
  private renderActivityTab() {
    Column({ space: NuonuoSpace.MD }) {
      if (this.approvals.approvals.length > 0) {
        Text(`待确认操作 (${this.approvals.approvals.length})`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.danger)
          .fontFeature(NuonuoFont.TABULAR_NUMS)

        ForEach(this.approvals.approvals, (item: ApprovalItem) => {
          Column() {
            PaymentTicketCard({
              approval: item,
              isAdmin: this.session.isAdmin(),
              submitting: this.approvals.submittingId === item.id,
              reduceMotion: this.session.reduceMotion,
              onDecision: (approve: boolean, scope?: string) => {
                this.handleApprovalDecision(item, approve, scope);
              }
            })
          }
          .width('100%')
          .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
        }, (item: ApprovalItem) => item.id)
      }

      if (this.companion.getHandoffTickets().length > 0) {
        ForEach(this.companion.getHandoffTickets(), (handoffTicket: TicketItem) => {
          Column() {
            BrowserHandoffCard({
              ticket: handoffTicket,
              onOpenBrowser: (t: TicketItem) => {
                this.openTicketBrowserHandoff(t);
              }
            })
          }
          .width('100%')
          .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
        }, (handoffTicket: TicketItem) => `handoff_${handoffTicket.id}`)
      }

      // Background pause controls + pending digest summary (`attention` capability)
      AttentionControlsCard()
        .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))

      DigestPanelCard()
        .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))

      if (this.companion.tickets.length === 0) {
        Column({ space: 8 }) {
          MochiMascot({
            status: MochiStatus.IDLE,
            orbSize: 52,
            enableGlow: false,
            reduceMotion: this.session.reduceMotion
          })
          Text('暂无后台活动')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
        }
        .width('100%')
        .padding({ top: 96, bottom: 24, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.tickets, (ticket: TicketItem) => {
          ActivityTicketCard({
            ticketId: ticket.id,
            onOpenTicket: (id: string) => {
              this.pushActivityDetail(id);
            }
          })
            .transition(NuonuoMotion.calmFadeTransition(this.session.reduceMotion))
        }, (ticket: TicketItem) => ticket.id)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderBrowserTab() {
    BrowserPaneView({
      isTabActive: this.isSheetActive && this.selectedTab === 1 && this.innerStackDepth === 0,
      onOpenTakeover: (spec: BrowserTakeoverLaunchSpec) => {
        this.pushBrowserTakeover(spec);
      }
    })
  }

  private resolvePersonaQuote(): string {
    const raw: string = (this.companion.persona?.personality || this.companion.mood?.summary || '').trim();
    const cleaned: string = raw.replace(/^[“"「]+|[”"」]+$/g, '').trim();
    if (cleaned.length > 0) {
      return `“${cleaned}”`;
    }
    return '“直率克制，先说结论，记住你在意的小事。”';
  }

  private resolveIdentityFooterLine(): string {
    const stance: string = this.companion.mood !== null && this.companion.mood.stance.name.length > 0
      ? this.companion.mood.stance.name
      : '';
    const summary: string = this.companion.mood !== null ? this.companion.mood.summary.trim() : '';
    if (stance.length > 0 && summary.length > 0 &&
      this.companion.persona?.personality && this.companion.persona.personality.trim().length > 0) {
      return `${stance} · ${summary}`;
    }
    return stance;
  }

  private resolveMemoryDraft(mem: MemoryItem): string {
    return this.editingMemoryId === mem.id ? this.editingMemoryDraft : mem.text;
  }

  @Builder
  private renderIdentityTab() {
    Column({ space: 14 }) {
      // Top: Figma 04_CompanionSheet editorial Serif quote card ("个性与心境 · 细调 >")
      Column({ space: 10 }) {
        Row() {
          Text(`${this.session.getAssistantName()} · 个性与心境`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)

          Blank()

          Row({ space: 2 }) {
            Text('细调')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontColor(this.theme.textTertiary)
            LucideIcon({ name: 'chevron_right', iconSize: 13, tintColor: this.theme.textTertiary })
          }
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')

        Text(this.resolvePersonaQuote())
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(17.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .lineHeight(this.theme.fs(26))
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.resolveIdentityFooterLine().length > 0) {
          Text(this.resolveIdentityFooterLine())
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 17, right: 17, top: 15, bottom: 16 })
      .backgroundColor(this.theme.card)
      .borderRadius(20)
      .border({ width: 0.85, color: this.theme.hairline })
      .shadow(this.theme.cardShadow())
      .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
      .onClick(() => {
        this.pushMoodDetail();
      })

      // Middle: Inline fast-review for pending untrusted external memories
      if (this.companion.pendingMemories.length > 0) {
        Column({ space: 10 }) {
          Text(`待确认记忆 (${this.companion.pendingMemories.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
            .padding({ left: 2 })

          ForEach(this.companion.pendingMemories, (mem: MemoryItem) => {
            Column({ space: 10 }) {
              Text(mem.createdBy ? `来自 ${mem.createdBy}` : '来自外部')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.warning)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(this.theme.warningSoft)
                .borderRadius(NuonuoRadius.PILL)
                .border({ width: 0.75, color: this.theme.warningBorder })

              TextInput({ text: this.resolveMemoryDraft(mem) })
                .width('100%')
                .height(42)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.canvas)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .borderRadius(12)
                .border({ width: 0.85, color: this.theme.hairline })
                .padding({ left: 12, right: 12 })
                .onChange((val: string) => {
                  this.editingMemoryId = mem.id;
                  this.editingMemoryDraft = val;
                })

              Row({ space: 10 }) {
                Button('确认记住')
                  .type(ButtonType.Capsule)
                  .height(38)
                  .layoutWeight(1.85)
                  .fontSize(this.theme.fs(13))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.busyMemoryId === mem.id ? this.theme.textTertiary : this.theme.onBrand)
                  .backgroundColor(this.busyMemoryId === mem.id ? this.theme.subtle : this.theme.brand)
                  .opacity(1)
                  .stateStyles({
                    normal: { .opacity(1) },
                    disabled: { .opacity(1) }
                  })
                  .enabled(this.busyMemoryId !== mem.id)
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.confirmMemory(mem);
                  })

                Button('丢弃')
                  .type(ButtonType.Capsule)
                  .height(38)
                  .layoutWeight(1)
                  .fontSize(this.theme.fs(13))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .backgroundColor(this.theme.card)
                  .border({ width: 0.85, color: this.theme.hairline })
                  .enabled(this.busyMemoryId !== mem.id)
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.rejectMemory(mem);
                  })
              }
              .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(15)
            .backgroundColor(this.theme.card)
            .borderRadius(20)
            .border({ width: 0.85, color: this.theme.hairline })
            .shadow(this.theme.cardShadow())
            .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
          }, (mem: MemoryItem) => mem.id)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      // Active memory peek (grouped crisp porcelain card when memories exist)
      if (this.companion.activeMemories.length > 0) {
        Column({ space: 8 }) {
          Text('近期印象')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)
            .padding({ left: 2 })

          Column() {
            ForEach(this.companion.activeMemories.slice(0, 3), (mem: MemoryItem, idx: number) => {
              Column() {
                if (idx > 0) {
                  Row()
                    .width('100%')
                    .height(0.65)
                    .backgroundColor(this.theme.hairline)
                    .margin({ left: 16, right: 16 })
                }
                Row({ space: 8 }) {
                  Circle()
                    .width(5)
                    .height(5)
                    .fill(this.theme.brand)
                    .margin({ top: 7 })
                  Text(mem.text)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(13.5))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(20))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                }
                .width('100%')
                .alignItems(VerticalAlign.Top)
                .padding({ left: 16, right: 16, top: 11, bottom: 11 })
              }
            }, (mem: MemoryItem) => mem.id)
          }
          .width('100%')
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      // Bottom: Clean single-line "长期记忆" entry (zero redundant category explainer)
      Column() {
        HdsListItemCard({
          textItem: {
            primaryText: {
              text: '长期记忆',
              modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
            }
          },
          suffixItem: new SuffixTextAndArrow(
            {
              text: `${this.companion.activeMemories.length} 条`,
              modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12.5))
            },
            { color: this.theme.textTertiary }
          ),
          cardBackgroundColor: Color.Transparent,
          cardBorderRadius: 16,
          hoverBorderRadius: 16,
          cardPrefixMargin: 4,
          cardSuffixMargin: 4,
          onClick: () => {
            this.pushMemories();
          }
        })
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      .backgroundColor(this.theme.card)
      .borderRadius(20)
      .border({ width: 0.85, color: this.theme.hairline })
      .shadow(this.theme.cardShadow())
      .clip(true)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private innerDestinationBuilder(name: string, param: Object) {
    if (name === ROUTE_ACTIVITY_DETAIL) {
      ActivityDetailPage({
        ticketId: (param as CompanionRouteParam)?.ticketId ?? '',
        onSelectStep: (ticketId: string, step: TimelineStepItem) => {
          this.pushActivityStep(ticketId, step);
        },
        onOpenArtifact: (artifactId: string, title: string) => {
          this.pushArtifactPreview(artifactId, title);
        },
        onOpenBrowser: (spec: BrowserTakeoverLaunchSpec) => {
          this.pushBrowserTakeover(spec);
        }
      })
    } else if (name === ROUTE_ACTIVITY_STEP && (param as CompanionRouteParam)?.step !== undefined) {
      ActivityStepPage({
        ticketId: (param as CompanionRouteParam)?.ticketId ?? '',
        stepKey: (param as CompanionRouteParam)?.stepKey ?? CompanionStore.resolveStepStableKey((param as CompanionRouteParam).step as TimelineStepItem),
        initialStep: (param as CompanionRouteParam).step as TimelineStepItem
      })
    } else if (name === ROUTE_MOOD_DETAIL) {
      MoodDetailPage()
    } else if (name === ROUTE_MEMORIES) {
      MemoriesPage()
    } else if (name === ROUTE_ARTIFACT_PREVIEW) {
      ArtifactPreviewPage({
        artifactId: (param as CompanionRouteParam)?.artifactId ?? '',
        title: (param as CompanionRouteParam)?.title ?? '成果预览'
      })
    } else if (name === ROUTE_BROWSER_TAKEOVER) {
      BrowserTakeoverPage({
        targetKey: (param as CompanionRouteParam)?.browserSpec?.targetKey ?? '',
        reason: (param as CompanionRouteParam)?.browserSpec?.reason ?? '',
        initialUrl: (param as CompanionRouteParam)?.browserSpec?.initialUrl ?? '',
        initialHasDesktop: (param as CompanionRouteParam)?.browserSpec?.initialHasDesktop === true,
        initialComputerId: (param as CompanionRouteParam)?.browserSpec?.initialComputerId ?? '',
        ticketId: (param as CompanionRouteParam)?.browserSpec?.ticketId ?? '',
        useCustomClose: true,
        onRequestClose: () => {
          this.popInnerPage();
        }
      })
    }
  }

  private resolveCompanionCanvasBg(): string {
    return resolveCompanionCanvasColor(this.theme);
  }

  build() {
    Column() {
      HdsNavigation(this.innerStack) {
        Scroll(this.rootScroller) {
          Stack({ alignContent: Alignment.TopStart }) {
            if (this.selectedTab === 0) {
              Column() {
                this.renderActivityTab();
              }
              .id('nuonuo_companion_tab_activity')
              .width('100%')
              .transition(NuonuoMotion.horizontalSwitchTransition(this.tabSwitchDir, this.session.reduceMotion))
            } else if (this.selectedTab === 1) {
              Column() {
                this.renderBrowserTab();
              }
              .id('nuonuo_companion_tab_browser')
              .width('100%')
              .transition(NuonuoMotion.horizontalSwitchTransition(this.tabSwitchDir, this.session.reduceMotion))
            } else {
              Column() {
                this.renderIdentityTab();
              }
              .id('nuonuo_companion_tab_identity')
              .width('100%')
              .transition(NuonuoMotion.horizontalSwitchTransition(this.tabSwitchDir, this.session.reduceMotion))
            }
          }
          .id('nuonuo_companion_root_content')
          .width('100%')
          .constraintSize({ maxWidth: 680 })
          .padding({
            left: 18,
            right: 18,
            top: this.resolveRootTopContentPadding(),
            bottom: 40 + this.winUtil.bottomSafeAreaVp
          })
        }
        .id('nuonuo_companion_root_scroll')
        .align(Alignment.Top)
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .backgroundColor(this.resolveCompanionCanvasBg())
      }
      .id('nuonuo_companion_nav')
      .mode(NavigationMode.Stack)
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideTitleBar(false)
      .hideBackButton(true)
      .hideToolBar(true)
      .bindToScrollable([this.rootScroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        padding: {
          start: LengthMetrics.vp(0),
          end: LengthMetrics.vp(COMPANION_EDGE_PADDING_VP)
        },
        content: {
          title: {
            mainTitle: ''
          },
          stackBuilderComponent: this.titleBarContent ?? undefined,
          menu: this.buildTitleBarMenus(),
          divider: { showType: DividerShowType.OFF }
        },
        style: buildHdsTitleBarStyle(
          this.theme,
          resolveHdsMaterialLevel(this.session.hdsMaterialTier),
          '#E6F6F7FA'
        )
      })
      .navDestination(this.innerDestinationBuilder)
      .onNavBarStateChange((isVisible: boolean) => {
        this.syncInnerDepth();
        if (isVisible && this.session.authenticated) {
          if (this.selectedTab === 0) {
            this.companion.scheduleTicketsRefresh(60);
          } else if (this.selectedTab === 1 && this.session.isAdmin()) {
            this.companion.refreshBrowsers().catch(() => {});
          }
        }
      })
      .width('100%')
      .height('100%')
      .backgroundColor(this.resolveCompanionCanvasBg())
    }
    .id('nuonuo_companion_target')
    .width('100%')
    .height('100%')
    .backgroundColor(this.resolveCompanionCanvasBg())
    .parallelGesture(
      PanGesture({ direction: PanDirection.Down, distance: 8 })
        .onActionStart((event: GestureEvent) => {
          if (this.innerStack.size() === 0 && this.isRootScrollAtTop()) {
            this.pullDownActive = true;
            this.pullDownStartOffsetY = Math.max(0, event.offsetY);
            this.lastPullDownDy = 0;
          } else {
            this.pullDownActive = false;
          }
        })
        .onActionUpdate((event: GestureEvent) => {
          if (!this.pullDownActive) {
            if (this.innerStack.size() === 0 && this.isRootScrollAtTop() && event.offsetY > 4) {
              this.pullDownActive = true;
              this.pullDownStartOffsetY = event.offsetY;
              this.lastPullDownDy = 0;
            } else {
              return;
            }
          }
          const dy: number = Math.max(0, event.offsetY - this.pullDownStartOffsetY);
          this.lastPullDownDy = dy;
          this.onPullDownMove(dy);
        })
        .onActionEnd((event: GestureEvent) => {
          if (!this.pullDownActive) {
            return;
          }
          const dy: number = Math.max(0, event.offsetY - this.pullDownStartOffsetY);
          const vy: number = Math.max(0, event.velocityY);
          this.pullDownActive = false;
          this.pullDownStartOffsetY = 0;
          this.lastPullDownDy = 0;
          this.onPullDownEnd(dy, vy);
        })
        .onActionCancel(() => {
          if (!this.pullDownActive) {
            return;
          }
          const dy: number = this.lastPullDownDy;
          this.pullDownActive = false;
          this.pullDownStartOffsetY = 0;
          this.lastPullDownDy = 0;
          this.onPullDownEnd(dy, 0);
        })
    )
  }
}
