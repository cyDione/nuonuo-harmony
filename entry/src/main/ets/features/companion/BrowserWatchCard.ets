import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { BrowserHelper } from '../../core/api/BrowserHelper';
import {
  BrowserStepItem,
  TicketBrowserPageState,
  TicketBrowserStateResponse
} from '../../core/api/Models';
import { NuonuoApiError } from '../../core/api/NuonuoClient';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LiveBrowserFrame } from '../../shared/components/LiveBrowserFrame';
import { LucideIcon } from '../../shared/components/LucideIcon';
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

/**
 * Read-only task browser viewer ("看它的浏览器", mirrors `apps/web/src/watch.tsx`):
 * - Polls `GET /v1/browser/:ticketId/state` while active and displays the agent's current URL,
 *   toggleable non-disruptive live preview ("看一眼（只看，不会打断它）"), and recent browser steps
 *   with expandable screenshots.
 * - Requires only `tasks:read` scope; also offers a quick "接管" action when `isAdmin()`.
 */
@ComponentV2
export struct BrowserWatchCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param ticketId: string;
  @Param ticketRunning: boolean = false;
  @Event onTakeover: () => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private pageState: TicketBrowserPageState | null = null;
  @Local private steps: Array<BrowserStepItem> = [];
  @Local private looking: boolean = false;
  @Local private previewStep: BrowserStepItem | null = null;
  @Local private previewSheetOpen: boolean = false;
  // Reactive lifecycle flag so LiveBrowserFrame({ paused: !this.active }) resumes cleanly
  @Local private active: boolean = true;

  private pollTimerId: number = -1;
  private loading: boolean = false;
  private unsupported: boolean = false;

  @Computed
  get hasContent(): boolean {
    return this.pageState !== null || this.steps.length > 0;
  }

  @Computed
  get recentSteps(): Array<BrowserStepItem> {
    if (this.steps.length <= 6) {
      return this.steps;
    }
    return this.steps.slice(this.steps.length - 6);
  }

  @Computed
  get latestShotStep(): BrowserStepItem | null {
    for (let i: number = this.steps.length - 1; i >= 0; i--) {
      if (this.steps[i].shot) {
        return this.steps[i];
      }
    }
    return null;
  }

  aboutToAppear(): void {
    this.active = true;
    this.fetchState().catch(() => {});
    this.syncPolling();
  }

  aboutToDisappear(): void {
    this.active = false;
    this.stopPolling();
  }

  @ComponentActive
  onWatchActive(): void {
    this.active = true;
    this.fetchState().catch(() => {});
    this.syncPolling();
  }

  @ComponentInactive
  onWatchInactive(): void {
    this.active = false;
    this.stopPolling();
  }

  @Monitor('ticketId', 'ticketRunning')
  onTicketChanged(): void {
    this.fetchState().catch(() => {});
    this.syncPolling();
  }

  private stopPolling(): void {
    if (this.pollTimerId >= 0) {
      clearInterval(this.pollTimerId);
      this.pollTimerId = -1;
    }
  }

  private syncPolling(): void {
    const shouldPoll: boolean = this.active &&
      !this.unsupported &&
      this.ticketRunning &&
      this.session.authenticated &&
      this.ticketId.length > 0;
    if (!shouldPoll) {
      this.stopPolling();
      return;
    }
    if (this.pollTimerId < 0) {
      this.pollTimerId = setInterval(() => {
        if (!this.active || this.unsupported || !this.ticketRunning || !this.session.authenticated) {
          this.stopPolling();
          return;
        }
        this.fetchState().catch(() => {});
      }, 4000);
    }
  }

  private async fetchState(): Promise<void> {
    if (this.loading || this.unsupported || this.ticketId.length === 0 || !this.session.authenticated) {
      return;
    }
    this.loading = true;
    try {
      const res: TicketBrowserStateResponse = await this.companion.fetchTicketBrowserState(this.ticketId);
      if (!this.active) {
        return;
      }
      this.pageState = res.state;
      this.steps = res.steps;
      if (res.state === null && this.looking) {
        this.looking = false;
      }
    } catch (err) {
      if (err instanceof NuonuoApiError && (err.status === 401 || err.status === 403 || err.status === 501)) {
        this.unsupported = true;
        this.stopPolling();
      }
      // Gracefully ignore when task has no local browser state
    } finally {
      this.loading = false;
    }
  }

  @Builder
  private renderStepPreviewSheet() {
    Column({ space: 14 }) {
      if (this.previewStep !== null) {
        Stack({ alignContent: Alignment.Center }) {
          LiveBrowserFrame({
            sourceKind: 'ticket_step',
            ticketId: this.ticketId,
            stepIndex: this.previewStep.n,
            intervalMs: 0,
            objectFitMode: ImageFit.Contain,
            emptyLabel: '正在加载步骤截图…',
            showLoadingIndicator: true
          })
            .width('100%')
            .height('100%')
        }
        .width('100%')
        .aspectRatio(1.6)
        .constraintSize({ minHeight: 140 })
        .borderRadius(14)
        .border({ width: 0.75, color: this.theme.hairline })
        .clip(true)

        Column({ space: 4 }) {
          Text(this.previewStep.action)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
          Text(`${BrowserHelper.domainOf(this.previewStep.url)}${this.previewStep.title.length > 0 ? ' · ' + this.previewStep.title : ''}`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textSecondary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .padding({ left: NuonuoSpace.BASE, right: NuonuoSpace.BASE, top: NuonuoSpace.SM, bottom: NuonuoSpace.XL })
  }

  build() {
    if (this.hasContent) {
      Column({ space: 12 }) {
        // Card Header
        Row({ space: 8 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({ name: 'globe', iconSize: 15, tintColor: this.theme.brand })
          }
          .width(28)
          .height(28)
          .borderRadius(9)
          .backgroundColor(this.theme.brandSoft)

          Text('它的浏览器')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL + 0.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          if (this.looking && this.pageState !== null) {
            Text('实时')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(10.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
              .padding({ left: 7, right: 7, top: 2, bottom: 2 })
              .backgroundColor(this.theme.brand)
              .borderRadius(NuonuoRadius.PILL)
          }

          Blank()

          if (this.pageState !== null && this.session.isAdmin()) {
            Button('接管')
              .type(ButtonType.Capsule)
              .height(28)
              .padding({ left: 12, right: 12 })
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
              .backgroundColor(this.theme.brandSoft)
              .border({ width: 0.75, color: this.theme.brandBorder })
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onClick(() => {
                this.onTakeover();
              })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        // Active URL + Live / Latest Screenshot Frame
        if (this.pageState !== null) {
          Column() {
            Row({ space: 6 }) {
              LucideIcon({ name: 'globe', iconSize: 12, tintColor: this.theme.textTertiary })
              Text(this.pageState.url || 'about:blank')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .backgroundColor(this.theme.subtle)
            .alignItems(VerticalAlign.Center)

            if (this.looking) {
              Stack({ alignContent: Alignment.Center }) {
                LiveBrowserFrame({
                  sourceKind: 'ticket_live',
                  ticketId: this.ticketId,
                  intervalMs: 2000,
                  paused: !this.active,
                  objectFitMode: ImageFit.Cover,
                  emptyLabel: '正在获取画面…',
                  showLoadingIndicator: true
                })
                  .width('100%')
                  .height('100%')
              }
              .width('100%')
              .aspectRatio(1.6)
              .constraintSize({ minHeight: 140 })
              .clip(true)
            } else if (this.latestShotStep !== null) {
              Stack({ alignContent: Alignment.Center }) {
                LiveBrowserFrame({
                  sourceKind: 'ticket_step',
                  ticketId: this.ticketId,
                  stepIndex: this.latestShotStep.n,
                  intervalMs: 0,
                  objectFitMode: ImageFit.Cover
                })
                  .width('100%')
                  .height('100%')
              }
              .width('100%')
              .aspectRatio(1.6)
              .constraintSize({ minHeight: 140 })
              .clip(true)
            }
          }
          .width('100%')
          .borderRadius(14)
          .border({ width: 0.75, color: this.theme.hairline })
          .clip(true)

          // Read-only watch toggle button
          Row({ space: 6 }) {
            LucideIcon({
              name: 'eye',
              iconSize: 14,
              tintColor: this.looking ? this.theme.brand : this.theme.textPrimary
            })
            Text(this.looking ? '不看了' : '看一眼（只看，不会打断它）')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.looking ? this.theme.brand : this.theme.textPrimary)
          }
          .width('100%')
          .height(38)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.looking ? this.theme.brandSoft : this.theme.subtle)
          .borderRadius(12)
          .border({
            width: 0.75,
            color: this.looking ? this.theme.brandBorder : this.theme.hairline
          })
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.looking = !this.looking;
          })
        }

        // Recent Browser Steps with Tappable Thumbnails
        if (this.recentSteps.length > 0) {
          Column({ space: 8 }) {
            Text(`做过的步骤 (${this.steps.length})`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)

            ForEach(this.recentSteps, (step: BrowserStepItem) => {
              Row({ space: 10 }) {
                LucideIcon({ name: 'check', iconSize: 14, tintColor: this.theme.success })

                Column({ space: 2 }) {
                  Text(step.action)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(12.5))
                    .fontColor(this.theme.textPrimary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${BrowserHelper.domainOf(step.url)}${step.title.length > 0 ? ' · ' + step.title : ''}`)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(11))
                    .fontColor(this.theme.textTertiary)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (step.shot) {
                  Column() {
                    LiveBrowserFrame({
                      sourceKind: 'ticket_step',
                      ticketId: this.ticketId,
                      stepIndex: step.n,
                      intervalMs: 0,
                      objectFitMode: ImageFit.Cover,
                      compactMode: true
                    })
                      .width('100%')
                      .height('100%')
                  }
                  .width(64)
                  .height(40)
                  .borderRadius(8)
                  .border({ width: 0.75, color: this.theme.hairline })
                  .clip(true)
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .onClick(() => {
                    this.previewStep = step;
                    this.previewSheetOpen = true;
                  })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Center)
            }, (step: BrowserStepItem) => `${this.ticketId}_bstep_${step.n}_${step.shot ? '1' : '0'}`)

            Text('点步骤右边的小图，能放大看那一刻的截图。')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11))
              .fontColor(this.theme.textTertiary)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(NuonuoSpace.BASE)
      .backgroundColor(this.theme.card)
      .borderRadius(NuonuoRadius.LG)
      .border({ width: 0.65, color: this.theme.hairline })
      .bindSheet(this.previewSheetOpen!!, this.renderStepPreviewSheet(), {
        detents: [SheetSize.MEDIUM],
        showClose: true,
        title: { title: '步骤截图' },
        backgroundColor: this.theme.canvas
      })
    }
  }
}
