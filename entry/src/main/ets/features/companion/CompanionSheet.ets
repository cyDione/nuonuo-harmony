import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  TextModifier
} from '@kit.ArkUI';
import {
  HdsListItemCard,
  HdsNavigation,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { ActivityTimeline, TimelineStepItem } from '../../core/api/ActivityTimeline';
import {
  ApprovalItem,
  CompanionSheetTab,
  MemoryItem,
  MochiStatus,
  OpenPageItem,
  TicketItem
} from '../../core/api/Models';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';
import { ArtifactPreviewPage } from '../feed/ArtifactPreviewPage';
import { ActivityDetailPage, ActivityStepPage } from './ActivityDetailViews';
import { MemoriesPage } from './MemoriesPage';
import { MoodDetailPage } from './MoodDetailPage';
import { MochiNodeBridge } from '../shell/MochiNodeBridge';

interface CompanionRouteParam {
  ticketId?: string;
  step?: TimelineStepItem;
  artifactId?: string;
  title?: string;
}

const ROUTE_ACTIVITY_DETAIL: string = 'companion_activity_detail';
const ROUTE_ACTIVITY_STEP: string = 'companion_activity_step';
const ROUTE_MOOD_DETAIL: string = 'companion_mood_detail';
const ROUTE_MEMORIES: string = 'companion_memories';
const ROUTE_ARTIFACT_PREVIEW: string = 'companion_artifact_preview';

/**
 * Full-Screen Companion Overlay launched via liquid spring morph from the Mochi miniBar pill.
 * - Top bar: Mini Mochi (with tiny amber offline dot when disconnected) + pure-icon 3-tab
 *   TabSegmentButtonV2 (activity / globe / sparkles, zero text labels) + circular close button.
 * - Inner HdsNavigation stack keeps ALL sub-pages inside Companion so back always returns to
 *   the parent Companion tab instead of dropping out to main Chat:
 *     - L1 Activity List -> L2 Activity Timeline -> L3 Single Step Detail / Artifact Preview
 *     - "它是谁" -> 个性与心境 (MoodDetailPage) & 长期记忆编年史 (MemoriesPage)
 * - Root-level pull-down gesture smoothly scales & shrinks back into the bottom Mochi pill.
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
  @Local private editingMemoryId: string = '';
  @Local private editingMemoryDraft: string = '';
  @Local private busyMemoryId: string = '';
  @Local private innerStackDepth: number = 0;

  private readonly innerStack: NavPathStack = new NavPathStack();
  private readonly rootScroller: Scroller = new Scroller();
  private pullDownActive: boolean = false;
  private pullDownStartOffsetY: number = 0;
  private lastPullDownDy: number = 0;

  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { icon: $r('app.media.ic_lucide_activity'), accessibilityText: '活动' },
    { icon: $r('app.media.ic_lucide_globe'), accessibilityText: '浏览器' },
    { icon: $r('app.media.ic_lucide_sparkles'), accessibilityText: '它是谁' }
  ]);

  aboutToAppear(): void {
    this.selectedTab = this.session.companionSheetTab as number;
    const popInner = (): boolean => {
      if (this.innerStack.size() > 0) {
        this.innerStack.pop(true);
        this.syncInnerDepth();
        return true;
      }
      return false;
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
      this.companion.refreshBrowsers().catch(() => {});
      this.companion.refreshIdentity().catch(() => {});
    }
  }

  aboutToDisappear(): void {
    this.session.setCompanionBackHandler(null, null);
  }

  private hasActiveBrowsers(): boolean {
    return this.companion.browsers !== null && this.companion.browsers.pages.length > 0;
  }

  private pushActivityDetail(ticketId: string): void {
    const param: CompanionRouteParam = { ticketId: ticketId };
    this.innerStack.pushPath({ name: ROUTE_ACTIVITY_DETAIL, param: param }, true);
    this.syncInnerDepth();
  }

  private pushActivityStep(step: TimelineStepItem): void {
    const param: CompanionRouteParam = { step: step };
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

  private ticketStatusFg(ticket: TicketItem): string {
    const kind: string = ActivityTimeline.resolveStatusKind(ticket);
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

  private ticketStatusBg(ticket: TicketItem): string {
    const kind: string = ActivityTimeline.resolveStatusKind(ticket);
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

  private buildTicketMetaLine(ticket: TicketItem): string {
    const steps: number = ticket.stepCount !== undefined && ticket.stepCount > 0 ? ticket.stepCount : 0;
    const isRunning: boolean = ticket.ended === null || ticket.ended === undefined;
    if (isRunning) {
      return steps > 0 ? `正在执行 · 第 ${steps} 步` : '正在执行';
    }
    const timeLabel: string = FormatUtil.relativeTime(ticket.updatedAt || ticket.createdAt);
    if (steps > 0) {
      return `共 ${steps} 步 · ${timeLabel}`;
    }
    return timeLabel;
  }

  private isRootScrollAtTop(): boolean {
    try {
      return this.rootScroller.currentOffset().yOffset <= 2;
    } catch (err) {
      return true;
    }
  }

  @Builder
  private renderTopBar() {
    Row({ space: NuonuoSpace.MD }) {
      // Left: Single migrated Mochi NodeContainer (zero duplicate Mochi during one-shot morph)
      Stack({ alignContent: Alignment.Center }) {
        Stack({ alignContent: Alignment.Center }) {
          if (this.mochiBridge !== null) {
            NodeContainer(this.mochiBridge.companion)
              .width(34)
              .height(34)
          } else {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 34,
              enableGlow: false,
              reduceMotion: this.session.reduceMotion
            })
          }
        }
        .id('nuonuo_companion_mochi_slot')
        .width(34)
        .height(34)
        if (this.session.authenticated && !this.session.online) {
          Circle()
            .width(8)
            .height(8)
            .fill(this.theme.warning)
            .stroke(this.theme.canvas)
            .strokeWidth(1.5)
            .position({ x: 28, y: 28 })
        }
      }
      .width(38)
      .height(38)

      // Center: Pure-icon 3-tab TabSegmentButtonV2 (activity / globe / sparkles, zero text)
      Column() {
        TabSegmentButtonV2({
          items: this.segmentItems,
          selectedIndex: this.selectedTab,
          $selectedIndex: (idx: number) => {
            this.selectedTab = idx;
            this.session.companionSheetTab = idx as CompanionSheetTab;
          },
          itemIconSize: { width: LengthMetrics.vp(20), height: LengthMetrics.vp(20) },
          itemIconFillColor: safeColorMetrics(this.theme.textTertiary),
          itemSelectedIconFillColor: safeColorMetrics(this.theme.textPrimary),
          buttonBackgroundColor: safeColorMetrics(this.theme.subtle),
          itemSelectedBackgroundColor: safeColorMetrics(this.theme.card),
          buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
          itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL)
        })
      }
      .layoutWeight(1)
      .constraintSize({ maxWidth: 248 })

      // Right: Subtle circular close button -> shrinks back to bottom pill via geometryTransition
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({ name: 'x', iconSize: 18, tintColor: this.theme.textPrimary })
      }
      .width(38)
      .height(38)
      .borderRadius(19)
      .backgroundColor(this.theme.subtle)
      .accessibilityText('关闭糯糯伴随页')
      .onClick(() => {
        this.onClose();
      })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .padding({
      left: NuonuoSpace.BASE,
      right: NuonuoSpace.BASE,
      top: Math.max(12, Math.max(this.winUtil.topSafeAreaVp, this.topSafeInsetVp) + 8),
      bottom: NuonuoSpace.SM
    })
  }

  @Builder
  private renderActivityCard(ticket: TicketItem) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        // Dynamic task-type Lucide icon badge (from server iconKind)
        Stack({ alignContent: Alignment.Center }) {
          LucideIcon({
            name: ActivityTimeline.resolveTicketIcon(ticket),
            iconSize: 17,
            tintColor: this.ticketStatusFg(ticket)
          })
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(this.ticketStatusBg(ticket))

        Text(ticket.title || ticket.name || '后台活动')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.BODY))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)

        Text(ActivityTimeline.resolveStatusLabel(ticket))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.ticketStatusFg(ticket))
          .padding({ left: 9, right: 9, top: 3, bottom: 3 })
          .backgroundColor(this.ticketStatusBg(ticket))
          .borderRadius(NuonuoRadius.PILL)

        LucideIcon({ name: 'chevron_right', iconSize: 15, tintColor: this.theme.textTertiary })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // Clean noise-free single sentence (server `cardSummary` first, graceful fallback for legacy daemons)
      if (ActivityTimeline.resolveCardSubtitle(
        ticket,
        this.session.hasFeature(ActivityTimeline.SERVER_TIMELINE_FEATURE)
      ).length > 0) {
        Text(ActivityTimeline.resolveCardSubtitle(
          ticket,
          this.session.hasFeature(ActivityTimeline.SERVER_TIMELINE_FEATURE)
        ))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
          .lineHeight(this.theme.fs(20))
          .padding({ left: 44 })
      }

      // Clean tabular metadata row + quick stop/retry when relevant
      Row({ space: 8 }) {
        Text(this.buildTicketMetaLine(ticket))
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)

        Blank()

        if (ticket.ended === null || ticket.ended === undefined) {
          Button('停止')
            .type(ButtonType.Capsule)
            .height(28)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.danger)
            .backgroundColor(this.theme.dangerSoft)
            .onClick(() => {
              this.companion.stopTicket(ticket.id).catch(() => {});
            })
        } else if (ticket.ended.outcome !== 'completed') {
          Button('重试')
            .type(ButtonType.Capsule)
            .height(28)
            .fontSize(this.theme.fs(11.5))
            .fontColor(this.theme.brand)
            .backgroundColor(this.theme.brandSoft)
            .onClick(() => {
              this.companion.retryTicket(ticket.id).catch(() => {});
            })
        }
      }
      .width('100%')
      .padding({ left: 44 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(NuonuoSpace.BASE)
    .backgroundColor(this.theme.card)
    .borderRadius(20)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .onClick(() => {
      this.pushActivityDetail(ticket.id);
    })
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
          PaymentTicketCard({
            approval: item,
            isAdmin: this.session.isAdmin(),
            submitting: this.approvals.submittingId === item.id,
            onDecision: (approve: boolean, scope?: string) => {
              this.handleApprovalDecision(item, approve, scope);
            }
          })
        }, (item: ApprovalItem) => item.id)
      }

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
          this.renderActivityCard(ticket);
        }, (ticket: TicketItem) => `${ticket.id}_${ticket.updatedAt}_${ticket.stepCount ?? 0}_${ticket.stage}`)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderBrowserTab() {
    Column({ space: NuonuoSpace.MD }) {
      if (!this.hasActiveBrowsers()) {
        Column({ space: 8 }) {
          LucideIcon({ name: 'globe', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无浏览器会话')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
        }
        .width('100%')
        .padding({ top: 96, bottom: 24, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.browsers?.pages ?? [], (page: OpenPageItem) => {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'globe', iconSize: 16, tintColor: this.theme.brand })
              Text(page.title || page.url)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (page.handoff) {
                Text('待你接管')
                  .fontSize(this.theme.fs(11))
                  .fontColor(this.theme.warning)
                  .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                  .backgroundColor(this.theme.warningSoft)
                  .borderRadius(NuonuoRadius.PILL)
              }
            }
            .width('100%')

            Text(page.url)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textTertiary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            Row({ space: 10 }) {
              if (page.handoff) {
                Button('交还给糯糯')
                  .type(ButtonType.Capsule)
                  .height(34)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .onClick(() => {
                    this.companion.returnBrowserPage(page.key).then(() => {
                      this.session.showSnack('已交还浏览器控制权', 'success');
                    }).catch(() => {});
                  })
              } else {
                Button('接管操作')
                  .type(ButtonType.Capsule)
                  .height(34)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.brand)
                  .backgroundColor(this.theme.brandSoft)
                  .onClick(() => {
                    this.companion.handoffBrowserPage(page.key).catch(() => {});
                  })
              }

              Button('关闭标签')
                .type(ButtonType.Capsule)
                .height(34)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .backgroundColor(this.theme.subtle)
                .onClick(() => {
                  this.companion.closeBrowserPage(page.key).catch(() => {});
                })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.MD)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.MD)
          .border({ width: 0.65, color: this.theme.hairline })
        }, (page: OpenPageItem) => page.key)
      }
    }
    .width('100%')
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
          Text('个性与心境')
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

              TextInput({ text: this.resolveMemoryDraft(mem) })
                .width('100%')
                .height(42)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.canvas)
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
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .enabled(this.busyMemoryId !== mem.id)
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
        onSelectStep: (step: TimelineStepItem) => {
          this.pushActivityStep(step);
        },
        onOpenArtifact: (artifactId: string, title: string) => {
          this.pushArtifactPreview(artifactId, title);
        }
      })
    } else if (name === ROUTE_ACTIVITY_STEP && (param as CompanionRouteParam)?.step !== undefined) {
      ActivityStepPage({
        step: (param as CompanionRouteParam).step as TimelineStepItem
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
    }
  }

  build() {
    Column() {
      HdsNavigation(this.innerStack) {
        Column({ space: NuonuoSpace.SM }) {
          this.renderTopBar();

          Scroll(this.rootScroller) {
            Column() {
              if (this.selectedTab === 0) {
                this.renderActivityTab();
              } else if (this.selectedTab === 1) {
                this.renderBrowserTab();
              } else {
                this.renderIdentityTab();
              }
            }
            .width('100%')
            .constraintSize({ maxWidth: 680 })
            .padding({
              left: 18,
              right: 18,
              top: NuonuoSpace.XS,
              bottom: 40 + this.winUtil.bottomSafeAreaVp
            })
          }
          .align(Alignment.Top)
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        }
        .width('100%')
        .height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: this.theme.canvasGradientColors()
        })
      }
      .mode(NavigationMode.Stack)
      .hideTitleBar(true)
      .hideBackButton(true)
      .hideToolBar(true)
      .navDestination(this.innerDestinationBuilder)
      .onNavBarStateChange(() => {
        this.syncInnerDepth();
      })
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme.canvas)
    }
    .id('nuonuo_companion_target')
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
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
