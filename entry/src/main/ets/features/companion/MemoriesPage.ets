import { HdsNavDestination } from '@kit.UIDesignKit';
import { MemoryItem } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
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
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshMemories().catch(() => {});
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
                .height(42)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(Color.Transparent)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .onChange((v: string) => {
                  this.searchText = v;
                })
            }
            .layoutWeight(1)
            .padding({ left: 12, right: 8 })
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.PILL)
            .border({ width: 0.65, color: this.theme.hairline })

            Button(this.showAddForm ? '收起' : '记一条')
              .type(ButtonType.Capsule)
              .height(42)
              .padding({ left: 14, right: 14 })
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.theme.brand)
              .onClick(() => {
                this.showAddForm = !this.showAddForm;
              })
          }
          .width('100%')

          if (this.showAddForm) {
            Column({ space: 10 }) {
              Row({ space: 6 }) {
                ForEach(MEMORY_CATEGORIES.slice(1), (cat: MemoryCategoryDef) => {
                  Text(cat.label)
                    .fontSize(this.theme.fs(12))
                    .fontWeight(this.newMemoryKind === cat.key ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.newMemoryKind === cat.key ? this.theme.textPrimary : this.theme.textSecondary)
                    .padding({ left: 10, right: 10, top: 5, bottom: 5 })
                    .backgroundColor(this.newMemoryKind === cat.key ? this.theme.activeNeutralBg : this.theme.subtle)
                    .borderRadius(NuonuoRadius.PILL)
                    .border({
                      width: this.newMemoryKind === cat.key ? 1.2 : 0.85,
                      color: this.newMemoryKind === cat.key ? this.theme.borderStrong : this.theme.hairline
                    })
                    .onClick(() => {
                      this.newMemoryKind = cat.key;
                    })
                }, (cat: MemoryCategoryDef) => cat.key)
              }

              TextInput({ text: this.newMemoryText, placeholder: '例如：我不喝牛奶，咖啡只点燕麦拿铁' })
                .height(46)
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
                .height(42)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.newMemoryText.trim().length > 0 ? this.theme.onBrand : this.theme.textTertiary)
                .backgroundColor(this.newMemoryText.trim().length > 0 ? this.theme.brand : this.theme.subtle)
                .border({
                  width: this.newMemoryText.trim().length > 0 ? 0 : 0.85,
                  color: this.theme.hairline
                })
                .opacity(1)
                .stateStyles({
                  normal: { .opacity(1) },
                  disabled: { .opacity(1) }
                })
                .enabled(this.newMemoryText.trim().length > 0)
                .onClick(() => {
                  this.submitNewMemory();
                })
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }

          // 4-category filter strip
          Scroll() {
            Row({ space: 8 }) {
              ForEach(MEMORY_CATEGORIES, (cat: MemoryCategoryDef) => {
                Text(cat.label)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(this.selectedKind === cat.key ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.selectedKind === cat.key ? this.theme.textPrimary : this.theme.textSecondary)
                  .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                  .backgroundColor(this.selectedKind === cat.key ? this.theme.activeNeutralBg : this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .border({
                    width: this.selectedKind === cat.key ? 1.2 : 0.85,
                    color: this.selectedKind === cat.key ? this.theme.borderStrong : this.theme.hairline
                  })
                  .onClick(() => {
                    this.selectedKind = cat.key;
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

              ForEach(this.companion.pendingMemories, (mem: MemoryItem) => {
                Column({ space: 8 }) {
                  Text(mem.text)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(21))
                  Row({ space: 8 }) {
                    Blank()
                    Button('丢弃')
                      .type(ButtonType.Capsule)
                      .height(32)
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.textSecondary)
                      .backgroundColor(this.theme.subtle)
                      .onClick(() => {
                        this.companion.rejectPendingMemory(mem.id).catch(() => {});
                      })
                    Button('确认记住')
                      .type(ButtonType.Capsule)
                      .height(32)
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.onBrand)
                      .backgroundColor(this.theme.brand)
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
            Column({ space: 8 }) {
              LucideIcon({ name: 'book_open', iconSize: 26, tintColor: this.theme.textTertiary })
              Text('该分类暂无长期记忆')
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textSecondary)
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

                Stack({ alignContent: Alignment.Center }) {
                  LucideIcon({ name: 'trash_2', iconSize: 16, tintColor: this.theme.textTertiary })
                }
                .width(36)
                .height(36)
                .borderRadius(18)
                .backgroundColor(this.theme.subtle)
                .onClick(() => {
                  this.companion.deleteMemory(mem.id).then(() => {
                    this.session.showSnack('已移除该记忆', 'neutral');
                  }).catch(() => {});
                })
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
      AppRouter.get().syncState();
    })
  }
}
