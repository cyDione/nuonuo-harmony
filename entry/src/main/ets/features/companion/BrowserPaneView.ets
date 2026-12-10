import { ComponentActive, ComponentInactive } from '@kit.ArkUI';
import { BrowserErrorInfo, BrowserErrorKind, BrowserHelper } from '../../core/api/BrowserHelper';
import {
  BrowserComputerSummary,
  BrowserOpenResult,
  BrowsersOverview,
  OpenPageItem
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

export interface BrowserTakeoverLaunchSpec {
  targetKey: string;
  reason?: string;
  initialUrl?: string;
  initialHasDesktop?: boolean;
  initialComputerId?: string;
  ticketId?: string;
}

/**
 * Companion「浏览器」Tab (Figma Section 34 Board A0 / A0-Activating / A1 / A2):
 * - Idle state: 16:10 concentric porcelain/OLED browser card with one-tap activation,
 *   URL quick-open bar, and cloud desktop stream entry when available.
 * - Active state: live 16:10 sequential screenshot preview card (`LiveBrowserFrame` @ 2s),
 *   open pages switcher with close actions, URL quick-open bar, and one-tap interactive takeover.
 * - Polls `GET /v1/browsers` every 3s strictly while visible & active (zero background waste).
 */
@ComponentV2
export struct BrowserPaneView {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param isTabActive: boolean = true;
  @Event onOpenTakeover: (spec: BrowserTakeoverLaunchSpec) => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private selectedKey: string = '';
  @Local private urlInput: string = '';
  @Local private opening: boolean = false;
  @Local private closingKey: string = '';
  @Local private inlineError: string = '';
  // Reactive lifecycle flag so LiveBrowserFrame({ paused }) resumes reliably after background/foreground
  @Local private viewActive: boolean = true;
  @Local private overviewErrorKind: BrowserErrorKind = 'none';
  @Local private overviewErrorTitle: string = '';
  @Local private overviewErrorDetail: string = '';
  @Local private overviewErrorRetryable: boolean = true;
  @Local private refreshingOverview: boolean = false;

  private pollTimerId: number = -1;
  private overviewReqInFlight: boolean = false;

  @Computed
  get overview(): BrowsersOverview | null {
    return this.companion.browsers;
  }

  @Computed
  get pages(): Array<OpenPageItem> {
    return this.overview !== null ? this.overview.pages : [];
  }

  @Computed
  get computer(): BrowserComputerSummary | null {
    return this.overview !== null ? this.overview.computer : null;
  }

  @Computed
  get activePage(): OpenPageItem | null {
    const list: Array<OpenPageItem> = this.pages;
    if (list.length === 0) {
      return null;
    }
    if (this.selectedKey.length > 0) {
      for (let i: number = 0; i < list.length; i++) {
        if (list[i].key === this.selectedKey) {
          return list[i];
        }
      }
    }
    return list[0];
  }

  aboutToAppear(): void {
    this.viewActive = true;
    this.syncPolling();
  }

  aboutToDisappear(): void {
    this.viewActive = false;
    this.stopPolling();
  }

  @ComponentActive
  onPaneActive(): void {
    this.viewActive = true;
    this.syncPolling();
  }

  @ComponentInactive
  onPaneInactive(): void {
    this.viewActive = false;
    this.stopPolling();
  }

  @Monitor('isTabActive', 'session.authenticated')
  onVisibilityChanged(): void {
    if (this.session.authenticated && this.overviewErrorKind === 'auth') {
      this.overviewErrorKind = 'none';
      this.overviewErrorTitle = '';
      this.overviewErrorDetail = '';
      this.overviewErrorRetryable = true;
    }
    this.syncPolling();
  }

  private stopPolling(): void {
    if (this.pollTimerId >= 0) {
      clearInterval(this.pollTimerId);
      this.pollTimerId = -1;
    }
  }

  private classifyOverviewError(err: Object): BrowserErrorInfo {
    if (err instanceof NuonuoApiError) {
      return BrowserHelper.classifyBrowserError(err.status, err.code, err.message);
    }
    if (err instanceof Error) {
      return BrowserHelper.classifyBrowserError(0, 'transient', err.message);
    }
    return BrowserHelper.classifyBrowserError(0, 'transient', '获取浏览器状态失败');
  }

  private async pollBrowsersOnce(manual: boolean = false): Promise<void> {
    if (this.overviewReqInFlight) {
      return;
    }
    this.overviewReqInFlight = true;
    if (manual) {
      this.refreshingOverview = true;
    }
    try {
      await this.companion.refreshBrowsers();
      this.overviewErrorKind = 'none';
      this.overviewErrorTitle = '';
      this.overviewErrorDetail = '';
      this.overviewErrorRetryable = true;
    } catch (err) {
      const info: BrowserErrorInfo = this.classifyOverviewError(err as Object);
      if (this.companion.browsers === null || !info.retryable) {
        this.overviewErrorKind = info.kind;
        this.overviewErrorTitle = info.title;
        this.overviewErrorDetail = info.detail;
        this.overviewErrorRetryable = info.retryable;
      }
      if (!info.retryable) {
        this.stopPolling();
      }
    } finally {
      this.overviewReqInFlight = false;
      if (manual) {
        this.refreshingOverview = false;
      }
    }
  }

  private syncPolling(): void {
    const shouldPoll: boolean = this.viewActive &&
      this.isTabActive &&
      this.session.authenticated &&
      this.session.isAdmin() &&
      (this.overviewErrorKind === 'none' || this.overviewErrorRetryable);
    if (!shouldPoll) {
      this.stopPolling();
      return;
    }
    this.pollBrowsersOnce(false).catch(() => {});
    if (this.pollTimerId < 0) {
      this.pollTimerId = setInterval(() => {
        if (!this.viewActive || !this.isTabActive || !this.session.authenticated || !this.session.isAdmin()) {
          this.stopPolling();
          return;
        }
        this.pollBrowsersOnce(false).catch(() => {});
      }, 3000);
    }
  }

  private async triggerOpenBrowser(rawUrl: string): Promise<void> {
    if (this.opening) {
      return;
    }
    const normalized: string = rawUrl.trim().length > 0 ? BrowserHelper.normalizeUrl(rawUrl) : '';
    this.opening = true;
    this.inlineError = '';
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    try {
      const res: BrowserOpenResult = await this.companion.openBrowserPage(
        normalized.length > 0 ? normalized : undefined
      );
      if (res.key.length === 0) {
        this.inlineError = '服务端未返回浏览器页面标识，请重试';
        return;
      }
      this.urlInput = '';
      this.selectedKey = res.key;
      const spec: BrowserTakeoverLaunchSpec = {
        targetKey: res.key,
        initialUrl: res.url,
        initialHasDesktop: res.hasDesktop,
        initialComputerId: res.computerId
      };
      this.onOpenTakeover(spec);
    } catch (err) {
      const info: BrowserErrorInfo = this.classifyOverviewError(err as Object);
      this.inlineError = info.detail.length > 0 ? info.detail : info.title;
    } finally {
      this.opening = false;
    }
  }

  private handleSubmitUrl(): void {
    const normalized: string = BrowserHelper.normalizeUrl(this.urlInput);
    if (normalized.length === 0 || this.opening) {
      return;
    }
    this.triggerOpenBrowser(normalized).catch(() => {});
  }

  private openCloudDesktop(compId: string): void {
    if (this.opening || compId.length === 0) {
      return;
    }
    this.inlineError = '';
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const spec: BrowserTakeoverLaunchSpec = {
      targetKey: BrowserHelper.buildCloudDesktopRootKey(compId),
      initialHasDesktop: true,
      initialComputerId: compId
    };
    this.onOpenTakeover(spec);
  }

  private openActiveTakeover(page: OpenPageItem): void {
    NuonuoMotion.haptic('soft', this.session.reduceMotion);
    const spec: BrowserTakeoverLaunchSpec = {
      targetKey: page.key,
      initialUrl: page.url,
      initialHasDesktop: page.hasDesktop,
      initialComputerId: page.computerId
    };
    this.onOpenTakeover(spec);
  }

  private async closePage(key: string): Promise<void> {
    if (this.closingKey === key) {
      return;
    }
    this.closingKey = key;
    this.inlineError = '';
    try {
      await this.companion.closeBrowserPage(key);
      if (this.selectedKey === key) {
        this.selectedKey = '';
      }
    } catch (err) {
      this.inlineError = err instanceof Error ? err.message : '关闭页面失败';
    } finally {
      if (this.closingKey === key) {
        this.closingKey = '';
      }
    }
  }

  private resolveActiveDomain(page: OpenPageItem): string {
    const dom: string = BrowserHelper.domainOf(page.url);
    if (dom.length > 0) {
      return dom;
    }
    if (page.kind === 'cloud') {
      return (this.computer !== null && this.computer.title.length > 0) ? this.computer.title : '云电脑桌面';
    }
    return '已打开';
  }

  private resolveActiveComputerId(page: OpenPageItem): string {
    if (page.computerId !== undefined && page.computerId.trim().length > 0) {
      return page.computerId.trim();
    }
    const parsed: string = BrowserHelper.parseCloudComputerId(page.key);
    if (parsed.length > 0) {
      return parsed;
    }
    if (page.kind === 'cloud' && this.computer !== null && this.computer.id.length > 0) {
      return this.computer.id;
    }
    return '';
  }

  private isBrowserControlUnavailable(): boolean {
    return this.overview !== null &&
      !this.overview.available &&
      this.pages.length === 0 &&
      (this.computer === null || !this.computer.hasDesktop);
  }

  @Builder
  private renderUrlInputBar(placeholderText: string) {
    Row({ space: 8 }) {
      LucideIcon({ name: 'globe', iconSize: 15, tintColor: this.theme.textTertiary })

      TextInput({ text: this.urlInput, placeholder: placeholderText })
        .layoutWeight(1)
        .height(38)
        .padding({ left: 0, right: 0 })
        .backgroundColor(Color.Transparent)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(13))
        .fontColor(this.theme.textPrimary)
        .placeholderColor(this.theme.textTertiary)
        .enabled(!this.opening)
        .enterKeyType(EnterKeyType.Go)
        .keyboardAppearance(this.session.resolveKeyboardAppearance())
        .onChange((val: string) => {
          this.urlInput = val;
        })
        .onSubmit(() => {
          this.handleSubmitUrl();
        })

      if (this.opening) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(this.theme.textTertiary)
      } else if (this.urlInput.trim().length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          LucideIcon({ name: 'arrow_up', iconSize: 14, tintColor: this.theme.onBrand })
        }
        .width(26)
        .height(26)
        .borderRadius(13)
        .backgroundColor(this.theme.brand)
        .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
        .accessibilityText('打开网址')
        .onClick(() => {
          this.handleSubmitUrl();
        })
      } else {
        LucideIcon({ name: 'chevron_right', iconSize: 15, tintColor: this.theme.textTertiary })
      }
    }
    .width('100%')
    .height(42)
    .padding({ left: 12, right: 10 })
    .backgroundColor(this.theme.card)
    .borderRadius(14)
    .border({ width: 0.85, color: this.theme.hairline })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderIdleCard() {
    Column({ space: 10 }) {
      // Concentric outer card (borderRadius 20 = inner 12 + padding 8)
      Column({ space: 10 }) {
        // 16:10 quiet browser preview shell
        Column() {
          // Quiet minimal top chrome indicator bar
          Row({ space: 6 }) {
            Row()
              .width(72)
              .height(8)
              .borderRadius(4)
              .backgroundColor(this.theme.hairline)
          }
          .width('100%')
          .height(24)
          .padding({ left: 10, right: 10 })
          .backgroundColor(this.theme.subtle)
          .border({ width: { bottom: 0.65 }, color: this.theme.hairline })
          .alignItems(VerticalAlign.Center)

          // Center activation body
          Column({ space: 8 }) {
            if (this.opening) {
              LoadingProgress()
                .width(24)
                .height(24)
                .color(this.theme.brand)
              Text(this.computer !== null ? '正在唤醒云电脑并打开浏览器…' : '正在打开浏览器…')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .textAlign(TextAlign.Center)
              Text('就绪后直接进入实时交互画面并聚焦地址栏')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .textAlign(TextAlign.Center)
            } else {
              Stack({ alignContent: Alignment.Center }) {
                LucideIcon({ name: 'globe', iconSize: 18, tintColor: this.theme.textSecondary })
              }
              .width(38)
              .height(38)
              .borderRadius(12)
              .backgroundColor(this.theme.subtle)

              Text('点击激活浏览器')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)

              Text(this.computer !== null ? '在云电脑中打开，登录状态自动留存' : '在服务端打开，登录状态自动留存')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .textAlign(TextAlign.Center)
            }
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16 })
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .aspectRatio(1.6)
        .backgroundColor(this.theme.card)
        .borderRadius(12)
        .border({ width: 0.75, color: this.theme.hairline })
        .clip(true)
        .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
        .onClick(() => {
          this.triggerOpenBrowser('').catch(() => {});
        })

        // Concentric footer row
        Row({ space: 12 }) {
          Column({ space: 2 }) {
            Text('浏览器')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(13.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
            Text(this.opening ? '正在启动…' : '未激活 · 点击打开')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(11.5))
              .fontColor(this.theme.textSecondary)
              .maxLines(1)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button(this.opening ? '打开中…' : '打开')
            .type(ButtonType.Capsule)
            .height(34)
            .padding({ left: 16, right: 16 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.opening ? this.theme.textSecondary : this.theme.onBrand)
            .backgroundColor(this.opening ? this.theme.subtle : this.theme.brand)
            .enabled(!this.opening)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.triggerOpenBrowser('').catch(() => {});
            })
        }
        .width('100%')
        .padding({ left: 6, right: 4, bottom: 2 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding(8)
      .backgroundColor(this.theme.subtle)
      .borderRadius(20)
      .border({ width: 0.75, color: this.theme.hairline })

      this.renderUrlInputBar('输入网址直接打开…');

      if (this.inlineError.length > 0) {
        Text(this.inlineError)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.danger)
          .padding({ left: 4, right: 4 })
      }

      if (this.computer !== null && this.computer.hasDesktop) {
        Row({ space: 6 }) {
          LucideIcon({ name: 'server', iconSize: 14, tintColor: this.theme.textSecondary })
          Text('打开云电脑桌面')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textSecondary)
          LucideIcon({ name: 'chevron_right', iconSize: 13, tintColor: this.theme.textTertiary })
        }
        .padding({ left: 14, right: 12, top: 8, bottom: 8 })
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.PILL)
        .border({ width: 0.75, color: this.theme.hairline })
        .alignSelf(ItemAlign.Center)
        .margin({ top: 4 })
        .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
        .onClick(() => {
          if (this.computer !== null) {
            this.openCloudDesktop(this.computer.id);
          }
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private renderActiveBoard() {
    if (this.activePage !== null) {
      Column({ space: 14 }) {
        // Concentric 16:10 Live Preview Card
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            LiveBrowserFrame({
              sourceKind: (BrowserHelper.isDesktopRootKey(this.activePage.key) &&
                this.resolveActiveComputerId(this.activePage).length > 0) ? 'desktop' : 'browser',
              browserKey: this.activePage.key,
              computerId: this.resolveActiveComputerId(this.activePage),
              intervalMs: 2000,
              paused: !this.isTabActive || !this.viewActive,
              objectFitMode: ImageFit.Cover,
              emptyLabel: '正在获取实时画面…',
              showLoadingIndicator: true
            })
              .width('100%')
              .height('100%')

            if (this.activePage.handoff) {
              Text('待你接管')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.warning)
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.theme.warningSoft)
                .borderRadius(NuonuoRadius.PILL)
                .border({ width: 0.75, color: this.theme.warningBorder })
                .margin({ top: 8, right: 8 })
            }
          }
          .width('100%')
          .aspectRatio(1.6)
          .constraintSize({ minHeight: 140 })
          .borderRadius(12)
          .border({ width: 0.75, color: this.theme.hairline })
          .clip(true)
          .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
          .onClick(() => {
            if (this.activePage !== null) {
              this.openActiveTakeover(this.activePage);
            }
          })

          Row({ space: 10 }) {
            Column({ space: 2 }) {
              Text(BrowserHelper.cleanPageTitle(this.activePage.title, this.activePage.url))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(13.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.resolveActiveDomain(this.activePage))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textSecondary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('接管')
              .type(ButtonType.Capsule)
              .height(34)
              .padding({ left: 16, right: 16 })
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.theme.brand)
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onClick(() => {
                if (this.activePage !== null) {
                  this.openActiveTakeover(this.activePage);
                }
              })
          }
          .width('100%')
          .padding({ left: 6, right: 4, bottom: 2 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding(8)
        .backgroundColor(this.theme.subtle)
        .borderRadius(20)
        .border({ width: 0.75, color: this.theme.hairline })

        // Open Pages Switcher (shown whenever multiple tabs OR cloud desktop available)
        if (this.pages.length > 1 || (this.computer !== null && this.computer.hasDesktop)) {
          Column({ space: 8 }) {
            Row({ space: 6 }) {
              Text('打开的页面')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textSecondary)
              Text(`${this.pages.length}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
              Blank()
              if (this.computer !== null && this.computer.hasDesktop) {
                Text('打开桌面')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(12))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.brand)
                  .padding({ left: 8, right: 4, top: 2, bottom: 2 })
                  .onClick(() => {
                    if (this.computer !== null) {
                      this.openCloudDesktop(this.computer.id);
                    }
                  })
              }
            }
            .width('100%')
            .padding({ left: 2, right: 2 })

            Column({ space: 4 }) {
              ForEach(this.pages, (page: OpenPageItem) => {
                Row({ space: 8 }) {
                  Row({ space: 8 }) {
                    Circle()
                      .width(6)
                      .height(6)
                      .fill(this.activePage !== null && page.key === this.activePage.key
                        ? this.theme.brand
                        : Color.Transparent)
                    Text(BrowserHelper.cleanPageTitle(page.title, page.url))
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(13))
                      .fontWeight(this.activePage !== null && page.key === this.activePage.key
                        ? FontWeight.Medium
                        : FontWeight.Normal)
                      .fontColor(this.theme.textPrimary)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (BrowserHelper.domainOf(page.url).length > 0) {
                      Text(BrowserHelper.domainOf(page.url))
                        .fontFamily(NuonuoFont.SANS)
                        .fontSize(this.theme.fs(11.5))
                        .fontColor(this.theme.textTertiary)
                        .maxLines(1)
                        .constraintSize({ maxWidth: 110 })
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                  }
                  .layoutWeight(1)
                  .height(40)
                  .padding({ left: 10, right: 4 })
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.selectedKey = page.key;
                  })

                  Stack({ alignContent: Alignment.Center }) {
                    if (this.closingKey === page.key) {
                      LoadingProgress()
                        .width(14)
                        .height(14)
                        .color(this.theme.textTertiary)
                    } else {
                      LucideIcon({ name: 'x', iconSize: 14, tintColor: this.theme.textTertiary })
                    }
                  }
                  .width(34)
                  .height(34)
                  .borderRadius(17)
                  .accessibilityText('关闭页面')
                  .onClick(() => {
                    this.closePage(page.key).catch(() => {});
                  })
                }
                .width('100%')
                .padding({ right: 4 })
                .backgroundColor(this.activePage !== null && page.key === this.activePage.key
                  ? this.theme.card
                  : Color.Transparent)
                .borderRadius(12)
                .border({
                  width: this.activePage !== null && page.key === this.activePage.key ? 0.65 : 0,
                  color: this.theme.hairline
                })
                .alignItems(VerticalAlign.Center)
              }, (page: OpenPageItem) => `${page.key}_${page.title}_${page.url}_${page.handoff ? '1' : '0'}`)
            }
            .width('100%')
            .padding(6)
            .backgroundColor(this.theme.subtle)
            .borderRadius(16)
            .border({ width: 0.75, color: this.theme.hairline })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }

        // Quick URL open bar
        this.renderUrlInputBar('打开网页或提前登录账号…');

        if (this.inlineError.length > 0) {
          Text(this.inlineError)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.danger)
            .padding({ left: 4, right: 4 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
  }

  build() {
    Column({ space: NuonuoSpace.MD }) {
      if (!this.session.authenticated) {
        Column({ space: 8 }) {
          LucideIcon({ name: 'globe', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('连接服务端后可使用浏览器操作')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
        }
        .width('100%')
        .padding({ top: 96, bottom: 24, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .alignItems(HorizontalAlign.Center)
      } else if (!this.session.isAdmin()) {
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({ name: 'shield', iconSize: 22, tintColor: this.theme.textTertiary })
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor(this.theme.subtle)

          Text('当前设备暂无浏览器控制权限')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          Text('使用管理员配对码（nuonuo pair --admin）重新连接后，即可激活和接管服务端浏览器。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textSecondary)
            .textAlign(TextAlign.Center)
            .lineHeight(this.theme.fs(19))
        }
        .width('100%')
        .padding({ top: 48, bottom: 28, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .backgroundColor(this.theme.card)
        .borderRadius(20)
        .border({ width: 0.85, color: this.theme.hairline })
        .alignItems(HorizontalAlign.Center)
      } else if (this.overviewErrorKind !== 'none' && this.activePage === null) {
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({
              name: (this.overviewErrorKind === 'permission' || this.overviewErrorKind === 'auth') ? 'shield_alert' : 'globe',
              iconSize: 22,
              tintColor: (this.overviewErrorKind === 'permission' || this.overviewErrorKind === 'auth')
                ? this.theme.warning
                : this.theme.textTertiary
            })
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor(this.theme.subtle)

          Text(this.overviewErrorTitle.length > 0 ? this.overviewErrorTitle : '无法加载浏览器状态')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .textAlign(TextAlign.Center)

          if (this.overviewErrorDetail.length > 0) {
            Text(this.overviewErrorDetail)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12.5))
              .fontColor(this.theme.textSecondary)
              .textAlign(TextAlign.Center)
              .lineHeight(this.theme.fs(19))
          }

          if (this.overviewErrorRetryable) {
            Button(this.refreshingOverview ? '重试中…' : '重试')
              .type(ButtonType.Capsule)
              .height(34)
              .padding({ left: 18, right: 18 })
              .margin({ top: 2 })
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.theme.brand)
              .enabled(!this.refreshingOverview)
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onClick(() => {
                this.pollBrowsersOnce(true).then(() => {
                  this.syncPolling();
                }).catch(() => {});
              })
          }
        }
        .width('100%')
        .padding({ top: 44, bottom: 28, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .backgroundColor(this.theme.card)
        .borderRadius(20)
        .border({ width: 0.85, color: this.theme.hairline })
        .alignItems(HorizontalAlign.Center)
      } else if (this.isBrowserControlUnavailable()) {
        Column({ space: 10 }) {
          Stack({ alignContent: Alignment.Center }) {
            LucideIcon({ name: 'globe', iconSize: 22, tintColor: this.theme.textTertiary })
          }
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor(this.theme.subtle)

          Text('当前服务端暂未启用浏览器控制')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          Text('服务端开启内置浏览器或接入云电脑后，即可在这里查看实时画面并接管操作。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textSecondary)
            .textAlign(TextAlign.Center)
            .lineHeight(this.theme.fs(19))

          Button(this.refreshingOverview ? '检查中…' : '重新检查')
            .type(ButtonType.Capsule)
            .height(34)
            .padding({ left: 16, right: 16 })
            .margin({ top: 2 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.subtle)
            .border({ width: 0.75, color: this.theme.hairline })
            .enabled(!this.refreshingOverview)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.pollBrowsersOnce(true).catch(() => {});
            })
        }
        .width('100%')
        .padding({ top: 44, bottom: 28, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .backgroundColor(this.theme.card)
        .borderRadius(20)
        .border({ width: 0.85, color: this.theme.hairline })
        .alignItems(HorizontalAlign.Center)
      } else if (this.activePage === null) {
        this.renderIdleCard();
      } else {
        this.renderActiveBoard();
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
