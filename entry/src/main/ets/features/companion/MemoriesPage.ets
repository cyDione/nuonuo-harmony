import { HdsNavDestination } from '@kit.UIDesignKit';
import { MemoryItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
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

interface MemoryCategoryDef {
  key: string;
  label: string;
}

const MEMORY_CATEGORIES: Array<MemoryCategoryDef> = [
  { key: 'all', label: '全部' },
  { key: 'profile', label: '关于你' },
  { key: 'preference', label: '偏好' },
  { key: 'fact', label: '事实' },
  { key: 'rule', label: '边界' }
];

/**
 * Full-screen 4-category Memory Chronicles pushed from Companion -> "它是谁".
 * Preserves memory trust isolation: untrusted external pending memories stay quarantined
 * at the top for explicit edit/confirm/reject before entering active memory.
 */
@ComponentV2
export struct MemoriesPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private selectedKind: string = 'all';
  @Local private searchText: string = '';
  @Local private newMemoryKind: string = 'preference';
  @Local private newMemoryText: string = '';
  @Local private showAddForm: boolean = false;
  @Local private armedDeleteId: string = '';
  @Local private deletingMemoryId: string = '';
  private armedDeleteTimerId: number = -1;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshMemories().catch(() => {});
    }
  }

  aboutToDisappear(): void {
    this.clearArmedDelete();
  }

  private clearArmedDelete(): void {
    if (this.armedDeleteTimerId >= 0) {
      clearTimeout(this.armedDeleteTimerId);
      this.armedDeleteTimerId = -1;
    }
    if (this.armedDeleteId.length > 0) {
      this.armedDeleteId = '';
    }
  }

  private armDelete(memoryId: string): void {
    this.clearArmedDelete();
    this.armedDeleteId = memoryId;
    NuonuoMotion.haptic('warning', this.session.reduceMotion);
    this.armedDeleteTimerId = setTimeout(() => {
      this.armedDeleteTimerId = -1;
      if (this.armedDeleteId === memoryId) {
        this.armedDeleteId = '';
      }
    }, 3500);
  }

  private async confirmDeleteMemory(memoryId: string): Promise<void> {
    if (this.deletingMemoryId === memoryId) {
      return;
    }
    this.clearArmedDelete();
    this.deletingMemoryId = memoryId;
    try {
      await this.companion.deleteMemory(memoryId);
      this.session.showSnack('已删除记忆', 'neutral');
    } catch (err) {
      this.session.showSnack('删除记忆失败，请稍后重试', 'danger');
    } finally {
      if (this.deletingMemoryId === memoryId) {
        this.deletingMemoryId = '';
      }
    }
  }

  private getFilteredActive(): Array<MemoryItem> {
    const query: string = this.searchText.trim().toLowerCase();
    const out: Array<MemoryItem> = [];
    for (let i: number = 0; i < this.companion.activeMemories.length; i++) {
      const m: MemoryItem = this.companion.activeMemories[i];
      if (this.selectedKind !== 'all' && m.kind.toLowerCase() !== this.selectedKind) {
        continue;
      }
      if (query.length > 0 && m.text.toLowerCase().indexOf(query) < 0) {
        continue;
      }
      out.push(m);
    }
    return out;
  }

  private kindBadgeLabel(kind: string): string {
    const k: string = kind.toLowerCase();
    if (k === 'profile' || k === 'about') return '关于你';
    if (k === 'preference' || k === 'pref') return '偏好';
    if (k === 'rule' || k === 'boundary') return '边界';
    return '事实';
  }

  private async submitNewMemory(): Promise<void> {
    const body: string = this.newMemoryText.trim();
    if (body.length === 0) {
      return;
    }
    try {
      await this.companion.addMemory(this.newMemoryKind, body);
      this.newMemoryText = '';
      this.showAddForm = false;
      this.session.showSnack('已写入长期记忆', 'success');
    } catch (err) {
      this.session.showSnack('添加记忆失败', 'danger');
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          // Search + Add bar
          Row({ space: 8 }) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'search', iconSize: 16, tintColor: this.theme.textTertiary })
              TextInput({ text: this.searchText, placeholder: '搜索记忆关键词…' })
                .layoutWeight(1)
                .constraintSize({ minHeight: 42 })
                .padding({ left: 0, right: 4, top: 9, bottom: 9 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(Color.Transparent)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .responseRegion({ x: 0, y: -3, width: '100%', height: 48 })
                .onChange((v: string) => {
                  this.searchText = v;
                  this.clearArmedDelete();
                })
            }
            .layoutWeight(1)
            .constraintSize({ minHeight: 42 })
            .padding({ left: 12, right: 8 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.PILL)
            .border({ width: 0.65, color: this.theme.hairline })

            Button() {
              Stack({ alignContent: Alignment.Center }) {
                Text('记一条')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .maxLines(1)
                  .visibility(this.showAddForm ? Visibility.Hidden : Visibility.Visible)
                Text('收起')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .maxLines(1)
                  .visibility(this.showAddForm ? Visibility.Visible : Visibility.Hidden)
              }
            }
            .type(ButtonType.Capsule)
            .constraintSize({ minHeight: 42 })
            .padding({ left: 14, right: 14, top: 8, bottom: 8 })
            .backgroundColor(this.theme.brand)
            .responseRegion({ x: 0, y: -3, width: '100%', height: 48 })
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              NuonuoMotion.animateV2(
                this.getUIContext(),
                NuonuoMotion.snappySpring(this.session.reduceMotion),
                () => {
                  this.showAddForm = !this.showAddForm;
                }
              );
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.showAddForm) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                ForEach(MEMORY_CATEGORIES.slice(1), (cat: MemoryCategoryDef) => {
                  Stack({ alignContent: Alignment.Center }) {
                    Text(cat.label)
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(12))
                      .fontWeight(FontWeight.Medium)
                      .visibility(Visibility.Hidden)
                    Text(cat.label)
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(12))
                      .fontWeight(this.newMemoryKind === cat.key ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(this.newMemoryKind === cat.key ? this.theme.textPrimary : this.theme.textSecondary)
                  }
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                  .backgroundColor(this.newMemoryKind === cat.key ? this.theme.activeNeutralBg : this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .border({
                    width: 0.85,
                    color: this.newMemoryKind === cat.key ? this.theme.borderStrong : this.theme.hairline
                  })
                  .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
                  .responseRegion({ x: 0, y: -10, width: '100%', height: 48 })
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .onClick(() => {
                    this.newMemoryKind = cat.key;
                  })
                }, (cat: MemoryCategoryDef) => cat.key)
              }

              TextInput({ text: this.newMemoryText, placeholder: '例如：我不喝牛奶，咖啡只点燕麦拿铁' })
                .width('100%')
                .constraintSize({ minHeight: 46 })
                .padding({ left: 12, right: 12, top: 11, bottom: 11 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .borderRadius(NuonuoRadius.SM)
                .border({ width: 0.85, color: this.theme.hairline })
                .onChange((v: string) => {
                  this.newMemoryText = v;
                })

              Button('确认记住')
                .type(ButtonType.Capsule)
                .width('100%')
                .constraintSize({ minHeight: 42 })
                .padding({ left: 16, right: 16, top: 9, bottom: 9 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.newMemoryText.trim().length > 0 ? this.theme.onBrand : this.theme.textTertiary)
                .backgroundColor(this.newMemoryText.trim().length > 0 ? this.theme.brand : this.theme.subtle)
                .border({
                  width: this.newMemoryText.trim().length > 0 ? 0 : 0.85,
                  color: this.theme.hairline
                })
                .responseRegion({ x: 0, y: -3, width: '100%', height: 48 })
                .opacity(1)
                .stateStyles({
                  normal: { .opacity(1) },
                  disabled: { .opacity(1) }
                })
                .enabled(this.newMemoryText.trim().length > 0)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .onClick(() => {
                  this.submitNewMemory();
                })
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
            .transition(NuonuoMotion.drawerRevealTransition(this.session.reduceMotion))
          }

          // 4-category filter strip
          Scroll() {
            Row({ space: 8 }) {
              ForEach(MEMORY_CATEGORIES, (cat: MemoryCategoryDef) => {
                Stack({ alignContent: Alignment.Center }) {
                  Text(cat.label)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontWeight(FontWeight.Medium)
                    .visibility(Visibility.Hidden)
                  Text(cat.label)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontWeight(this.selectedKind === cat.key ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.selectedKind === cat.key ? this.theme.textPrimary : this.theme.textSecondary)
                }
                .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                .backgroundColor(this.selectedKind === cat.key ? this.theme.activeNeutralBg : this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
                .border({
                  width: 0.85,
                  color: this.selectedKind === cat.key ? this.theme.borderStrong : this.theme.hairline
                })
                .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
                .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
                .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                .onClick(() => {
                  this.selectedKind = cat.key;
                  this.clearArmedDelete();
                })
              }, (cat: MemoryCategoryDef) => cat.key)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')

          // Pending quarantined memories
          if (this.companion.pendingMemories.length > 0) {
            Column({ space: 8 }) {
              Text(`待你确认的外部记忆 (${this.companion.pendingMemories.length})`)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.warning)
                .fontFeature(NuonuoFont.TABULAR_NUMS)

              ForEach(this.companion.pendingMemories, (mem: MemoryItem) => {
                Column({ space: 8 }) {
                  Text(mem.text)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(21))
                  Row({ space: 10 }) {
                    Blank()
                    Button('丢弃')
                      .type(ButtonType.Capsule)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.textSecondary)
                      .backgroundColor(this.theme.subtle)
                      .responseRegion({ x: 0, y: -7, width: '100%', height: 48 })
                      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                      .onClick(() => {
                        this.companion.rejectPendingMemory(mem.id).catch(() => {});
                      })
                    Button('确认记住')
                      .type(ButtonType.Capsule)
                      .constraintSize({ minHeight: 34 })
                      .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                      .fontSize(this.theme.fs(12))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.theme.onBrand)
                      .backgroundColor(this.theme.brand)
                      .responseRegion({ x: 0, y: -7, width: '100%', height: 48 })
                      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                      .onClick(() => {
                        this.companion.confirmPendingMemory(mem.id).catch(() => {});
                      })
                  }
                  .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(NuonuoSpace.MD)
                .backgroundColor(this.theme.card)
                .borderRadius(NuonuoRadius.MD)
                .border({ width: 0.75, color: this.theme.warning })
              }, (mem: MemoryItem) => mem.id)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          // Active memories list
          if (this.getFilteredActive().length === 0) {
            Column({ space: 12 }) {
              LucideIcon({
                name: this.searchText.trim().length > 0 ? 'search' : 'book_open',
                iconSize: 26,
                tintColor: this.theme.textTertiary
              })
              if (this.searchText.trim().length > 0) {
                Text(`未找到匹配「${this.searchText.trim()}」的记忆`)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textSecondary)
                  .textAlign(TextAlign.Center)

                Button('清空搜索')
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
                    this.searchText = '';
                    this.clearArmedDelete();
                  })
              } else if (this.selectedKind !== 'all' && this.companion.activeMemories.length > 0) {
                Text(`「${this.kindBadgeLabel(this.selectedKind)}」分类暂无记忆`)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textSecondary)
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
                    this.selectedKind = 'all';
                    this.clearArmedDelete();
                  })
              } else {
                Text('暂无长期记忆')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textSecondary)
              }
            }
            .width('100%')
            .padding({ top: 56, bottom: 32 })
            .alignItems(HorizontalAlign.Center)
          } else {
            ForEach(this.getFilteredActive(), (mem: MemoryItem) => {
              Row({ space: 10 }) {
                Column({ space: 4 }) {
                  Text(this.kindBadgeLabel(mem.kind))
                    .fontSize(this.theme.fs(11))
                    .fontColor(this.theme.textSecondary)
                    .padding({ left: 8, right: 8, top: 2, bottom: 2 })
                    .backgroundColor(this.theme.subtle)
                    .borderRadius(NuonuoRadius.PILL)

                  Text(mem.text)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(21))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                if (this.armedDeleteId === mem.id) {
                  Button('删除记忆')
                    .type(ButtonType.Capsule)
                    .constraintSize({ minHeight: 36 })
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(12))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.danger)
                    .backgroundColor(this.theme.dangerSoft)
                    .border({ width: 0.85, color: this.theme.dangerBorder })
                    .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
                    .flexShrink(0)
                    .enabled(this.deletingMemoryId !== mem.id)
                    .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                    .accessibilityText('再次点击确认删除此条记忆')
                    .onClick(() => {
                      this.confirmDeleteMemory(mem.id).catch(() => {});
                    })
                } else {
                  Stack({ alignContent: Alignment.Center }) {
                    LucideIcon({ name: 'trash_2', iconSize: 16, tintColor: this.theme.textTertiary })
                  }
                  .width(36)
                  .height(36)
                  .borderRadius(18)
                  .backgroundColor(this.theme.subtle)
                  .responseRegion({ x: -6, y: -6, width: 48, height: 48 })
                  .flexShrink(0)
                  .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
                  .accessibilityText('删除此条记忆')
                  .onClick(() => {
                    this.armDelete(mem.id);
                  })
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
              .padding(NuonuoSpace.MD)
              .backgroundColor(this.theme.card)
              .borderRadius(NuonuoRadius.MD)
              .border({ width: 0.65, color: this.theme.hairline })
            }, (mem: MemoryItem) => mem.id)
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({
          left: NuonuoSpace.BASE,
          right: NuonuoSpace.BASE,
          top: 64 + WindowUtil.get().topSafeAreaVp,
          bottom: 40 + WindowUtil.get().bottomSafeAreaVp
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
      content: { title: { mainTitle: '长期记忆编年史' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      this.clearArmedDelete();
      AppRouter.get().syncState();
    })
  }
}
