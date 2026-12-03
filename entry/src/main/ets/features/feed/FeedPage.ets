import {
  ContainerReader,
  LazyColumnLayout,
  LazyColumnLayoutAttribute,
  LazyVWaterFlowLayout,
  LazyVWaterFlowLayoutAttribute,
  LengthMetrics,
  SegmentButtonV2Items,
  Size,
  TabSegmentButtonV2
} from '@kit.ArkUI';
import { ArtifactItem, FeedItem, RootTab } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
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

const ARTIFACT_CATEGORIES: Array<string> = ['全部', '网页', '文档', '表格', '图片'];

/**
 * Tab 1 "动态" (What happened):
 * - Native TabSegmentButtonV2 switches between Feed stream & Artifacts Archive.
 * - Artifacts Archive uses API 26 LazyVWaterFlowLayout + ContainerReader (2-col phone / 3-col unfolded).
 */
@ComponentV2
export struct FeedPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param scroller: Scroller;
  @Param topContentPadding: number = 96;
  @Param bottomDockClearance: number = 96;
  @Event onSwitchToChat: () => void = () => {};

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private subTab: number = 0; // 0 = 动态流, 1 = 成果归档
  @Local private selectedCategory: string = '全部';
  @Local private refreshing: boolean = false;
  @Local private containerSize: Size = { width: 390, height: 0 };
  @Local private widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;

  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '动态流' },
    { text: '成果归档' }
  ]);

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshFeed().catch(() => {});
      this.companion.refreshArtifacts().catch(() => {});
    }
  }

  private async handleRefresh(): Promise<void> {
    this.refreshing = true;
    try {
      if (this.session.authenticated) {
        await Promise.all([
          this.companion.refreshFeed().catch(() => {}),
          this.companion.refreshArtifacts().catch(() => {})
        ]);
      }
    } finally {
      this.refreshing = false;
    }
  }

  private getFilteredArtifacts(): Array<ArtifactItem> {
    if (this.selectedCategory === '全部') {
      return this.companion.artifacts;
    }
    const out: Array<ArtifactItem> = [];
    for (let i: number = 0; i < this.companion.artifacts.length; i++) {
      const item: ArtifactItem = this.companion.artifacts[i];
      if (FormatUtil.artifactCategory(item.name, item.text) === this.selectedCategory) {
        out.push(item);
      }
    }
    return out;
  }

  private resolveWaterFlowTemplate(): string {
    return this.widthBp >= WidthBreakpoint.WIDTH_MD || this.containerSize.width >= 600
      ? '1fr 1fr 1fr'
      : '1fr 1fr';
  }

  private resolveArtifactIcon(item: ArtifactItem): string {
    const cat: string = FormatUtil.artifactCategory(item.name, item.text);
    if (cat === '网页') return 'globe';
    if (cat === '表格') return 'table';
    if (cat === '图片') return 'eye';
    return 'file_text';
  }

  private runFeedAction(sayText: string): void {
    if (!this.session.authenticated || sayText.trim().length === 0) {
      return;
    }
    const mainId: string = this.chat.activeConversationId.length > 0
      ? this.chat.activeConversationId
      : this.session.getMainConversationId();
    this.chat.sendMessage(mainId, sayText.trim()).then(() => {
      this.session.activeTab = RootTab.CHAT;
      this.onSwitchToChat();
    }).catch(() => {
      this.session.showSnack('发送指令失败', 'danger');
    });
  }

  @Builder
  private renderFeedList() {
    Column({ space: NuonuoSpace.MD }) {
      if (this.companion.feedUnseen > 0) {
        Row({ space: NuonuoSpace.SM }) {
          Text(`${this.companion.feedUnseen} 条未读动态`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)
            .fontFeature(NuonuoFont.TABULAR_NUMS)
          Blank()
          Text('全部标已读')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textSecondary)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.companion.markFeedSeen().catch(() => {});
            })
        }
        .width('100%')
      }

      if (this.companion.feedItems.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'book_open', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无新的简报与动态')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
          Text('糯糯完成定时汇总、网页追踪或后台交付后，会在这里为你留下一张清爽摘要。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 290 })
            .lineHeight(this.theme.fs(21))
        }
        .width('100%')
        .padding({ top: 72, bottom: 48 })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.feedItems, (item: FeedItem) => {
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              if (!item.seen) {
                Column()
                  .width(7)
                  .height(7)
                  .borderRadius(4)
                  .backgroundColor(this.theme.brand)
              }
              Text(item.title)
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .layoutWeight(1)
              Text(FormatUtil.relativeTime(item.at))
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
            .width('100%')

            Text(item.text)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.BODY))
              .fontColor(this.theme.textSecondary)
              .lineHeight(this.theme.fs(NuonuoTypeScale.BODY_LINE_HEIGHT))

            if (item.card !== undefined && item.card !== null) {
              Row({ space: NuonuoSpace.MD }) {
                Column({ space: 2 }) {
                  if (item.card.label && item.card.label.length > 0) {
                    Text(item.card.label)
                      .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                      .fontColor(this.theme.textTertiary)
                  }
                  Text(`${FormatUtil.formatThousands(item.card.value)}${item.card.unit ?? ''}`)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(22))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                    .fontFeature(NuonuoFont.TABULAR_NUMS)
                }
                .alignItems(HorizontalAlign.Start)

                Blank()

                if (item.card.note && item.card.note.length > 0) {
                  Text(item.card.note)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontColor(this.theme.brand)
                    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                    .backgroundColor(this.theme.brandSoft)
                    .borderRadius(NuonuoRadius.PILL)
                }
              }
              .width('100%')
              .padding(NuonuoSpace.MD)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
            }

            Row({ space: 10 }) {
              if (item.action !== undefined && item.action !== null && item.action.label.length > 0) {
                Button(item.action.label)
                  .type(ButtonType.Capsule)
                  .height(34)
                  .padding({ left: 14, right: 14 })
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .onClick(() => {
                    this.runFeedAction(item.action?.say ?? '');
                  })
              }

              Blank()

              Button(item.saved ? '已收藏' : '收藏')
                .type(ButtonType.Capsule)
                .height(32)
                .fontSize(this.theme.fs(12))
                .fontColor(item.saved ? this.theme.brand : this.theme.textSecondary)
                .backgroundColor(item.saved ? this.theme.brandSoft : this.theme.subtle)
                .onClick(() => {
                  this.companion.saveFeed(item.id, !item.saved).catch(() => {});
                })

              Button('忽略')
                .type(ButtonType.Capsule)
                .height(32)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .onClick(() => {
                  this.companion.dismissFeed(item.id).catch(() => {});
                })
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }, (item: FeedItem) => `${item.id}_${item.saved}_${item.seen}`)
      }
    }
    .width('100%')
  }

  @Builder
  private renderArtifactFilters() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(ARTIFACT_CATEGORIES, (cat: string) => {
          Text(cat)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(this.selectedCategory === cat ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedCategory === cat ? this.theme.onBrand : this.theme.textSecondary)
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .backgroundColor(this.selectedCategory === cat ? this.theme.brand : this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.selectedCategory = cat;
            })
        }, (cat: string) => cat)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }

  @Builder
  private renderArtifactsEmpty() {
    Column({ space: 10 }) {
      LucideIcon({ name: 'file_text', iconSize: 28, tintColor: this.theme.textTertiary })
      Text('暂无已归档成果')
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
        .fontColor(this.theme.textPrimary)
      Text('糯糯生成的报告网页、表格或文档会自动沉淀到这里，支持 30 秒安全临时票据预览。')
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
        .fontColor(this.theme.textSecondary)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 290 })
    }
    .width('100%')
    .padding({ top: 64, bottom: 48 })
    .alignItems(HorizontalAlign.Center)
  }

  build() {
    ContainerReader({
      size: this.containerSize!!,
      widthBreakpoint: this.widthBp!!
    }) {
      Refresh({ refreshing: $$this.refreshing }) {
        // Scroll -> direct LazyColumnLayout -> nested LazyVWaterFlowLayout (strict API 26 rule: never under Column)
        Scroll(this.scroller) {
          LazyColumnLayout() {
            Row() {
              Column() {
                TabSegmentButtonV2({
                  items: this.segmentItems,
                  selectedIndex: this.subTab,
                  $selectedIndex: (idx: number) => {
                    this.subTab = idx;
                    if (idx === 1 && this.session.authenticated) {
                      this.companion.refreshArtifacts().catch(() => {});
                    }
                  },
                  buttonBackgroundColor: safeColorMetrics(this.theme.subtle),
                  itemSelectedBackgroundColor: safeColorMetrics(this.theme.card),
                  itemFontColor: safeColorMetrics(this.theme.textSecondary),
                  itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
                  buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
                  itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL)
                })
              }
              .width('100%')
              .constraintSize({ maxWidth: 400 })
            }
            .width('100%')
            .justifyContent(FlexAlign.Center)

            if (this.subTab === 0) {
              this.renderFeedList();
            } else {
              this.renderArtifactFilters();
              if (this.getFilteredArtifacts().length === 0) {
                this.renderArtifactsEmpty();
              } else {
                LazyVWaterFlowLayout() {
                  ForEach(this.getFilteredArtifacts(), (art: ArtifactItem) => {
                    Column({ space: 10 }) {
                      Row({ space: 8 }) {
                        Stack({ alignContent: Alignment.Center }) {
                          LucideIcon({
                            name: this.resolveArtifactIcon(art),
                            iconSize: 16,
                            tintColor: this.theme.brand
                          })
                        }
                        .width(32)
                        .height(32)
                        .borderRadius(10)
                        .backgroundColor(this.theme.brandSoft)

                        Blank()

                        Text(FormatUtil.fileExtension(art.name))
                          .fontFamily(NuonuoFont.SANS)
                          .fontSize(this.theme.fs(10.5))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.theme.textSecondary)
                          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                          .backgroundColor(this.theme.subtle)
                          .borderRadius(6)
                      }
                      .width('100%')

                      Text(art.title || art.name)
                        .fontFamily(NuonuoFont.SANS)
                        .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.theme.textPrimary)
                        .maxLines(3)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .lineHeight(this.theme.fs(20))

                      Text(art.name)
                        .fontFamily(NuonuoFont.SANS)
                        .fontSize(this.theme.fs(11.5))
                        .fontColor(this.theme.textTertiary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })

                      Row() {
                        Text(FormatUtil.fileSize(art.size))
                          .fontSize(this.theme.fs(11))
                          .fontColor(this.theme.textTertiary)
                          .fontFeature(NuonuoFont.TABULAR_NUMS)
                        Blank()
                        Text(FormatUtil.relativeTime(art.createdAt))
                          .fontSize(this.theme.fs(11))
                          .fontColor(this.theme.textTertiary)
                          .fontFeature(NuonuoFont.TABULAR_NUMS)
                      }
                      .width('100%')
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                    .padding(NuonuoSpace.MD)
                    .backgroundColor(this.theme.card)
                    .borderRadius(NuonuoRadius.MD)
                    .border({ width: 0.65, color: this.theme.hairline })
                    .onClick(() => {
                      AppRouter.get().openArtifactPreview(art.id, art.title || art.name);
                    })
                  }, (art: ArtifactItem) => art.id)
                }
                .columnsTemplate(this.resolveWaterFlowTemplate())
                .columnsGap(LengthMetrics.vp(10))
                .rowsGap(LengthMetrics.vp(10))
                .width('100%')
              }
            }
          }
          .space(LengthMetrics.vp(NuonuoSpace.BASE))
          .width('100%')
          .constraintSize({ maxWidth: 820 })
          .padding({
            left: NuonuoSpace.BASE,
            right: NuonuoSpace.BASE,
            top: this.topContentPadding,
            bottom: this.bottomDockClearance + 24
          })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .onRefreshing(() => {
        this.handleRefresh();
      })
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}
