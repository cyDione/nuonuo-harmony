import {
  ContainerReader,
  LazyColumnLayout,
  LazyColumnLayoutAttribute,
  LazyVWaterFlowLayout,
  LazyVWaterFlowLayoutAttribute,
  LengthMetrics,
  SegmentButtonV2Items,
  Size,
  TabSegmentButtonV2,
  TextModifier,
  uiMaterial
} from '@kit.ArkUI';
import {
  HdsListItemCard,
  PrefixCustomBuilder,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { ArtifactItem, CompanionSheetTab, FeedItem, RootTab } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ChatStore } from '../../core/store/ChatStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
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
 * Tab 1 "动态与归档" (What happened) aligned with Figma v27 05_Feed_Artifacts_Daylight:
 * - Native TabSegmentButtonV2 with live artifact count ("动态流" | "成果归档 · N").
 * - 3-tier editorial reading cadence in Feed stream:
 *   1) Featured Serif Briefing Card (first item — calm porcelain card, zero button clutter).
 *   2) Unified 20vp grouped HdsListItemCard for secondary notices & pending external memories.
 *   3) Recent Delivered Artifacts 2-column compact porcelain preview grid.
 * - Full Artifacts Archive tab powered by API 26 LazyVWaterFlowLayout + ContainerReader.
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
  @Local private subTabDir: number = 1;
  @Local private selectedCategory: string = '全部';
  @Local private refreshing: boolean = false;
  @Local private containerSize: Size = { width: 390, height: 0 };
  @Local private widthBp: WidthBreakpoint = WidthBreakpoint.WIDTH_SM;
  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '动态流' },
    { text: '成果归档' }
  ]);

  aboutToAppear(): void {
    this.syncSegmentLabels();
    if (this.session.authenticated) {
      this.companion.refreshFeed().catch(() => {});
      this.companion.refreshArtifacts().catch(() => {});
    }
  }

  @Monitor('companion.artifacts.length')
  onArtifactsCountChange(): void {
    this.syncSegmentLabels();
  }

  private lastSegmentKey: string = '';

  private syncSegmentLabels(): void {
    const count: number = this.companion.artifacts.length;
    const label1: string = count > 0 ? `成果归档 · ${count}` : '成果归档';
    if (this.lastSegmentKey === label1) {
      return;
    }
    this.lastSegmentKey = label1;
    if (this.segmentItems.length > 1) {
      this.segmentItems[1].text = label1;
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

  private buildSubTabTransition(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({
        duration: this.session.reduceMotion ? 100 : 180,
        curve: Curve.FastOutSlowIn
      }),
      TransitionEffect.IDENTITY
    );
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

  private resolveArtifactTint(item: ArtifactItem): string {
    const cat: string = FormatUtil.artifactCategory(item.name, item.text);
    if (cat === '表格') return this.theme.success;
    if (cat === '网页') return this.theme.brand;
    return this.theme.brand;
  }

  private resolveArtifactMeta(item: ArtifactItem): string {
    const cat: string = FormatUtil.artifactCategory(item.name, item.text);
    const ext: string = FormatUtil.fileExtension(item.name);
    const label: string = ext.length > 0 ? `${ext} ${cat}` : cat;
    const when: string = FormatUtil.shortRelativeTime(item.createdAt);
    return when.length > 0 ? `${label} · ${when}` : label;
  }

  private resolveArtifactDisplayTitle(art: ArtifactItem): string {
    const trimmedTitle: string = (art.title ?? '').trim();
    if (trimmedTitle.length === 0) {
      return FormatUtil.middleTruncate(art.name, 26);
    }
    if (trimmedTitle === art.name.trim()) {
      return FormatUtil.middleTruncate(trimmedTitle, 26);
    }
    const dotIdx: number = trimmedTitle.lastIndexOf('.');
    if (dotIdx > 0 && dotIdx < trimmedTitle.length - 1) {
      const ext: string = trimmedTitle.substring(dotIdx + 1);
      if (ext.length >= 1 && ext.length <= 8 && /^[A-Za-z0-9]+$/.test(ext) && !/^\d+$/.test(ext)) {
        return FormatUtil.middleTruncate(trimmedTitle, 26);
      }
    }
    return trimmedTitle;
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
  private renderBareIcon(iconName: string, tint?: string) {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({
        name: iconName,
        iconSize: 18,
        tintColor: tint && tint.length > 0 ? tint : this.theme.textSecondary
      })
    }
    .width(22)
    .height(22)
  }

  @Builder
  private renderFeedContextMenu(item: FeedItem) {
    Menu() {
      if (item.action !== undefined && item.action !== null && item.action.label.length > 0) {
        MenuItem({ content: item.action.label })
          .onClick(() => {
            this.runFeedAction(item.action?.say ?? '');
          })
      }
      MenuItem({ content: item.saved ? '取消收藏' : '收藏' })
        .onClick(() => {
          this.companion.saveFeed(item.id, !item.saved).catch(() => {});
        })
      MenuItem({ content: '忽略此条' })
        .onClick(() => {
          this.companion.dismissFeed(item.id).catch(() => {});
        })
    }
  }

  @Builder
  private renderFeaturedBriefing(item: FeedItem) {
    Column({ space: 9 }) {
      Row({ space: 6 }) {
        Text(`${item.seen ? '已归档' : '最新简报'} · ${FormatUtil.relativeTime(item.at)}`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(11.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.brand)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
          .layoutWeight(1)

        if (item.saved) {
          Text('已收藏')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(11))
            .fontColor(this.theme.textTertiary)
        }
      }
      .width('100%')

      Text(item.title)
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(18.5))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)
        .lineHeight(this.theme.fs(26))
        .width('100%')

      Text(item.text)
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(13.5))
        .fontColor(this.theme.textSecondary)
        .lineHeight(this.theme.fs(21))
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      if (item.card !== undefined && item.card !== null) {
        Row({ space: NuonuoSpace.MD }) {
          Column({ space: 2 }) {
            if (item.card.label && item.card.label.length > 0) {
              Text(item.card.label)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
            }
            Text(`${FormatUtil.formatThousands(item.card.value)}${item.card.unit ?? ''}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(20))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .alignItems(HorizontalAlign.Start)

          Blank()

          if (item.card.note && item.card.note.length > 0) {
            Text(item.card.note)
              .fontSize(this.theme.fs(11.5))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .backgroundColor(this.theme.brandSoft)
              .borderRadius(NuonuoRadius.PILL)
              .border({ width: 0.75, color: this.theme.brandBorder })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
        .backgroundColor(this.theme.canvas)
        .borderRadius(12)
      }

      if (item.action !== undefined && item.action !== null && item.action.label.length > 0) {
        Row({ space: 4 }) {
          Text(item.action.label)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)
          LucideIcon({ name: 'chevron_right', iconSize: 13, tintColor: this.theme.brand })
        }
        .padding({ top: 2 })
        .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
        .onClick(() => {
          this.runFeedAction(item.action?.say ?? '');
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 17, right: 17, top: 16, bottom: 16 })
    .backgroundColor(this.theme.card)
    .borderRadius(20)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .bindContextMenu(this.renderFeedContextMenu(item), ResponseType.LongPress)
  }

  @Builder
  private renderCompactArtifactTile(art: ArtifactItem) {
    Column({ space: 7 }) {
      LucideIcon({
        name: this.resolveArtifactIcon(art),
        iconSize: 17,
        tintColor: this.resolveArtifactTint(art)
      })

      Text(this.resolveArtifactDisplayTitle(art))
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(14))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .lineHeight(this.theme.fs(20))

      Text(this.resolveArtifactMeta(art))
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(11.5))
        .fontColor(this.theme.textTertiary)
        .fontFeature(NuonuoFont.TABULAR_NUMS)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 15, right: 15, top: 14, bottom: 14 })
    .backgroundColor(this.theme.card)
    .borderRadius(18)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
    .onClick(() => {
      AppRouter.get().openArtifactPreview(art.id, art.title || art.name);
    })
  }

  @Builder
  private renderFeedList() {
    Column({ space: 14 }) {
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
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.PILL)
            .border({ width: 0.75, color: this.theme.hairline })
            .responseRegion({ x: 0, y: -11, width: '100%', height: 48 })
            .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
            .onClick(() => {
              this.companion.markFeedSeen().catch(() => {});
            })
        }
        .width('100%')
      }

      if (this.companion.feedItems.length === 0 &&
        this.companion.pendingMemories.length === 0 &&
        this.companion.artifacts.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'book_open', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无动态')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
        }
        .width('100%')
        .padding({ top: 96, bottom: 48 })
        .alignItems(HorizontalAlign.Center)
      } else {
        // Tier 1: Featured Serif Briefing Card (first item)
        if (this.companion.feedItems.length > 0) {
          this.renderFeaturedBriefing(this.companion.feedItems[0]);
        }

        // Tier 2: Grouped Compact Notices Card (remaining feed items + pending memory fast-review prompt)
        if (this.companion.feedItems.length > 1 || this.companion.pendingMemories.length > 0) {
          Column() {
            ForEach(this.companion.feedItems.slice(1), (item: FeedItem, idx: number) => {
              Column() {
                if (idx > 0) {
                  Row()
                    .width('100%')
                    .height(0.65)
                    .backgroundColor(this.theme.hairline)
                    .margin({ left: 48, right: 16 })
                }

                HdsListItemCard({
                  prefixItem: new PrefixCustomBuilder(() => {
                    this.renderBareIcon('activity');
                  }),
                  textItem: {
                    primaryText: {
                      text: item.title,
                      modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                    },
                    secondaryText: {
                      text: `${item.text.replace(/\s+/g, ' ').trim()} · ${FormatUtil.shortRelativeTime(item.at)}`,
                      modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(11.5))
                    }
                  },
                  suffixItem: new SuffixTextAndArrow(
                    {
                      text: item.seen ? '已读' : '查看',
                      modifier: new TextModifier()
                        .fontColor(item.seen ? this.theme.textTertiary : this.theme.success)
                        .fontSize(this.theme.fs(12))
                    },
                    { color: this.theme.textTertiary }
                  ),
                  cardBackgroundColor: Color.Transparent,
                  cardBorderRadius: 16,
                  hoverBorderRadius: 16,
                  cardPrefixMargin: 4,
                  cardSuffixMargin: 4,
                  onClick: () => {
                    if (item.action !== undefined && item.action !== null && item.action.say.length > 0) {
                      this.runFeedAction(item.action.say);
                    }
                  }
                })
              }
              .bindContextMenu(this.renderFeedContextMenu(item), ResponseType.LongPress)
            }, (item: FeedItem) => `${item.id}_${item.saved}_${item.seen}`)

            if (this.companion.pendingMemories.length > 0) {
              if (this.companion.feedItems.length > 1) {
                Row()
                  .width('100%')
                  .height(0.65)
                  .backgroundColor(this.theme.hairline)
                  .margin({ left: 48, right: 16 })
              }
              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderBareIcon('sparkles');
                }),
                textItem: {
                  primaryText: {
                    text: `${this.companion.pendingMemories.length} 条待确认记忆`,
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixTextAndArrow(
                  {
                    text: '去确认',
                    modifier: new TextModifier().fontColor(this.theme.warning).fontSize(this.theme.fs(12))
                  },
                  { color: this.theme.textTertiary }
                ),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.session.openCompanion(CompanionSheetTab.IDENTITY);
                }
              })
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)
        }

        // Tier 3: Recent Delivered Artifacts preview grid (Figma 05_Feed)
        if (this.companion.artifacts.length > 0) {
          Column({ space: 10 }) {
            Row() {
              Text('最近交付成果')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textTertiary)
              Blank()
              if (this.companion.artifacts.length > 2) {
                Text('全部归档 ›')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textSecondary)
                  .responseRegion({ x: 0, y: -15, width: '100%', height: 48 })
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .onClick(() => {
                    this.subTab = 1;
                  })
              }
            }
            .width('100%')
            .padding({ left: 2, right: 2 })

            Row({ space: 10 }) {
              ForEach(this.companion.artifacts.slice(0, 2), (art: ArtifactItem) => {
                Column() {
                  this.renderCompactArtifactTile(art);
                }
                .layoutWeight(1)
              }, (art: ArtifactItem) => art.id)

              if (this.companion.artifacts.length === 1) {
                Blank().layoutWeight(1)
              }
            }
            .width('100%')
            .alignItems(VerticalAlign.Top)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
    }
    .width('100%')
    .transition(this.buildSubTabTransition())
  }

  @Builder
  private renderArtifactFilters() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(ARTIFACT_CATEGORIES, (cat: string) => {
          Stack({ alignContent: Alignment.Center }) {
            Text(cat)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .visibility(Visibility.Hidden)
            Text(cat)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(this.selectedCategory === cat ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.selectedCategory === cat ? this.theme.textPrimary : this.theme.textSecondary)
          }
          .padding({ left: 14, right: 14, top: 7, bottom: 7 })
          .backgroundColor(this.selectedCategory === cat
            ? this.theme.activeNeutralBg
            : this.theme.subtle)
          .borderRadius(NuonuoRadius.PILL)
          .border({
            width: 0.85,
            color: this.selectedCategory === cat ? this.theme.borderStrong : this.theme.hairline
          })
          .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
          .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
          .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
          .onClick(() => {
            this.selectedCategory = cat;
          })
        }, (cat: string) => cat)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .transition(this.buildSubTabTransition())
  }

  @Builder
  private renderArtifactsEmpty() {
    Column({ space: 12 }) {
      LucideIcon({
        name: this.companion.artifacts.length > 0 && this.selectedCategory !== '全部' ? 'search' : 'file_text',
        iconSize: 28,
        tintColor: this.theme.textTertiary
      })
      if (this.companion.artifacts.length > 0 && this.selectedCategory !== '全部') {
        Text(`「${this.selectedCategory}」分类暂无成果`)
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontColor(this.theme.textPrimary)
          .textAlign(TextAlign.Center)

        Button('查看全部')
          .type(ButtonType.Capsule)
          .constraintSize({ minHeight: 40 })
          .padding({ left: 18, right: 18, top: 8, bottom: 8 })
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .backgroundColor(this.theme.card)
          .border({ width: 0.85, color: this.theme.hairline })
          .responseRegion({ x: 0, y: -4, width: '100%', height: 48 })
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.selectedCategory = '全部';
          })
      } else {
        Text('暂无归档')
          .fontFamily(NuonuoFont.SERIF)
          .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
          .fontColor(this.theme.textPrimary)
      }
    }
    .width('100%')
    .padding({ top: 88, bottom: 48 })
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
                    if (idx !== this.subTab) {
                      this.subTabDir = idx > this.subTab ? 1 : -1;
                    }
                    this.subTab = idx;
                    if (idx === 1 && this.session.authenticated) {
                      this.companion.refreshArtifacts().catch(() => {});
                    }
                  },
                  backgroundSystemMaterial: uiMaterial.Material.empty,
                  buttonBackgroundColor: safeColorMetrics(this.theme.segmentTrack),
                  itemSelectedBackgroundColor: safeColorMetrics(this.theme.segmentSelected),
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
                    this.renderCompactArtifactTile(art);
                  }, (art: ArtifactItem) => art.id)
                }
                .columnsTemplate(this.resolveWaterFlowTemplate())
                .columnsGap(LengthMetrics.vp(10))
                .rowsGap(LengthMetrics.vp(10))
                .width('100%')
                .transition(this.buildSubTabTransition())
              }
            }
          }
          .space(LengthMetrics.vp(14))
          .width('100%')
          .constraintSize({ maxWidth: 760 })
          .padding({
            left: 18,
            right: 18,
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
