import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  TextModifier
} from '@kit.ArkUI';
import {
  HdsListItemCard,
  PrefixCustomBuilder,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import {
  ApprovalItem,
  CompanionSheetTab,
  MemoryItem,
  MochiStatus,
  OpenPageItem,
  TicketItem
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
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

/**
 * Companion Half-Sheet hosted by the Mochi miniBar orb (single-tap).
 * Strictly fixed 3 tabs via native TabSegmentButtonV2:
 *   0: 活动 (background workers, tool steps, pending approvals)
 *   1: 浏览器 (active browser / cloud desktop handoff; folded clean empty state when idle)
 *   2: 它是谁 (light-peek persona/mood summary -> push MOOD_DETAIL + inline fast-review of pending memories + push MEMORIES)
 * Redline: NEVER place Permissions management inside CompanionSheet.
 */
@ComponentV2
export struct CompanionSheet {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Event onClose: () => void = () => {};

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private selectedTab: number = 0;
  @Local private editingMemoryId: string = '';
  @Local private editingMemoryDraft: string = '';
  @Local private busyMemoryId: string = '';

  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '活动' },
    { text: '浏览器' },
    { text: '它是谁' }
  ]);

  aboutToAppear(): void {
    this.selectedTab = this.session.companionSheetTab as number;
    if (this.session.authenticated) {
      this.companion.refreshTickets().catch(() => {});
      this.companion.refreshBrowsers().catch(() => {});
      this.companion.refreshIdentity().catch(() => {});
    }
  }

  private hasActiveBrowsers(): boolean {
    return this.companion.browsers !== null && this.companion.browsers.pages.length > 0;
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
          Text('当前没有运行中的后台任务')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
          Text('糯糯在后台执行搜索、命令或自动化步骤时，过程细节会收纳在这里，不打扰主聊。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 36, bottom: 24, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.tickets, (ticket: TicketItem) => {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              LucideIcon({
                name: 'activity',
                iconSize: 16,
                tintColor: ticket.ended === null || ticket.ended === undefined ? this.theme.brand : this.theme.textTertiary
              })
              Text(ticket.title || ticket.name || '后台任务')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text(ticket.stageLabel || ticket.stage)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(ticket.ended === null || ticket.ended === undefined ? this.theme.brand : this.theme.textTertiary)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .backgroundColor(ticket.ended === null || ticket.ended === undefined ? this.theme.brandSoft : this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
            }
            .width('100%')

            if (ticket.ended !== null && ticket.ended !== undefined &&
              ticket.latestReport !== undefined && ticket.latestReport !== null &&
              ticket.latestReport.summary.length > 0) {
              Text(ticket.latestReport.summary)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            } else if (ticket.currentStep !== undefined && ticket.currentStep !== null) {
              Text(`${ticket.ended !== null && ticket.ended !== undefined ? '最后步骤：' : '当前步骤：'}${ticket.currentStep.label || ticket.currentStep.tool}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            } else if (ticket.latestReport !== undefined && ticket.latestReport !== null &&
              ticket.latestReport.summary.length > 0) {
              Text(ticket.latestReport.summary)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }

            Row({ space: 8 }) {
              Text(FormatUtil.relativeTime(ticket.updatedAt))
                .fontSize(this.theme.fs(11))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
              Blank()
              if (ticket.ended === null || ticket.ended === undefined) {
                Button('停止')
                  .type(ButtonType.Capsule)
                  .height(30)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.danger)
                  .backgroundColor(this.theme.dangerSoft)
                  .onClick(() => {
                    this.companion.stopTicket(ticket.id).catch(() => {});
                  })
              } else if (ticket.ended.outcome === 'failed') {
                Button('重试')
                  .type(ButtonType.Capsule)
                  .height(30)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.brand)
                  .backgroundColor(this.theme.brandSoft)
                  .onClick(() => {
                    this.companion.retryTicket(ticket.id).catch(() => {});
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.MD)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.MD)
          .border({ width: 0.65, color: this.theme.hairline })
        }, (ticket: TicketItem) => `${ticket.id}_${ticket.updatedAt}`)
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
          Text('当前无活跃浏览器接管任务')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
          Text('当糯糯需要你协助扫码登录或验证网页时，这里会展示可一键接管的浏览器画面。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ top: 36, bottom: 24, left: NuonuoSpace.LG, right: NuonuoSpace.LG })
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

  @Builder
  private renderMemoryIcon() {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({ name: 'book_open', iconSize: 16, tintColor: this.theme.brand })
    }
    .width(34)
    .height(34)
    .borderRadius(17)
    .backgroundColor(this.theme.brandSoft)
  }

  @Builder
  private renderIdentityTab() {
    Column({ space: NuonuoSpace.MD }) {
      // Top: Persona & Mood light-peek summary card (pushes full-screen MOOD_DETAIL)
      Column() {
        Column({ space: 10 }) {
          Row({ space: NuonuoSpace.MD }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 48,
              enableGlow: false,
              reduceMotion: this.session.reduceMotion
            })

            Column({ space: 3 }) {
              Row({ space: 8 }) {
                Text(this.companion.persona?.name || this.session.getAssistantName())
                  .fontFamily(NuonuoFont.SERIF)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)

                if (this.companion.mood !== null && this.companion.mood.stance.name.length > 0) {
                  Text(this.companion.mood.stance.name)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(11.5))
                    .fontColor(this.theme.brand)
                    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                    .backgroundColor(this.theme.brandSoft)
                    .borderRadius(NuonuoRadius.PILL)
                }
              }

              Text(this.companion.mood?.summary || this.companion.persona?.personality || '点击查看与调整糯糯的个性、语气与心境状态')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            LucideIcon({ name: 'chevron_right', iconSize: 18, tintColor: this.theme.textTertiary })
          }
          .width('100%')
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
        .onClick(() => {
          this.onClose();
          AppRouter.get().openMoodDetail();
        })
      }
      .width('100%')
      .padding({ left: 12, right: 12 })

      // Middle: Inline fast-review for pending untrusted external memories (memory trust isolation)
      if (this.companion.pendingMemories.length > 0) {
        Column({ space: 10 }) {
          Row({ space: 6 }) {
            LucideIcon({ name: 'sparkles', iconSize: 15, tintColor: this.theme.warning })
            Text(`外部待确认记忆 (${this.companion.pendingMemories.length})`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.warning)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }

          ForEach(this.companion.pendingMemories, (mem: MemoryItem) => {
            Column({ space: 8 }) {
              if (this.editingMemoryId === mem.id) {
                TextInput({ text: this.editingMemoryDraft })
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textPrimary)
                  .backgroundColor(this.theme.subtle)
                  .borderRadius(NuonuoRadius.SM)
                  .height(42)
                  .onChange((val: string) => {
                    this.editingMemoryDraft = val;
                  })
              } else {
                Text(mem.text)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontColor(this.theme.textPrimary)
                  .lineHeight(this.theme.fs(21))
                  .onClick(() => {
                    this.editingMemoryId = mem.id;
                    this.editingMemoryDraft = mem.text;
                  })
              }

              Row({ space: 8 }) {
                Text(mem.createdBy ? `来源：${mem.createdBy} · 点正文可改字` : '外部来源 · 点正文可改字')
                  .fontSize(this.theme.fs(11))
                  .fontColor(this.theme.textTertiary)
                  .layoutWeight(1)

                Button('丢弃')
                  .type(ButtonType.Capsule)
                  .height(32)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textSecondary)
                  .backgroundColor(this.theme.subtle)
                  .enabled(this.busyMemoryId !== mem.id)
                  .onClick(() => {
                    this.rejectMemory(mem);
                  })

                Button('确认记住')
                  .type(ButtonType.Capsule)
                  .height(32)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .enabled(this.busyMemoryId !== mem.id)
                  .onClick(() => {
                    this.confirmMemory(mem);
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

      // Bottom: Active memory peek + native HdsListItemCard pushing full 4-category Chronicles
      if (this.companion.activeMemories.length > 0) {
        Column({ space: 6 }) {
          Text('关于你的近期印象')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ left: 4 })

          ForEach(this.companion.activeMemories.slice(0, 3), (mem: MemoryItem) => {
            Row({ space: 8 }) {
              Text('·')
                .fontSize(this.theme.fs(14))
                .fontColor(this.theme.brand)
              Text(mem.text)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (mem: MemoryItem) => mem.id)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }

      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.renderMemoryIcon();
        }),
        textItem: {
          primaryText: {
            text: '长期记忆编年史',
            modifier: new TextModifier().fontColor(this.theme.textPrimary)
          },
          secondaryText: {
            text: '按 4 大分类管理糯糯记住的事实、偏好与边界',
            modifier: new TextModifier().fontColor(this.theme.textSecondary)
          }
        },
        suffixItem: new SuffixTextAndArrow(
          {
            text: `${this.companion.activeMemories.length} 条`,
            modifier: new TextModifier().fontColor(this.theme.textTertiary)
          },
          { color: this.theme.textTertiary }
        ),
        cardBackgroundColor: this.theme.card,
        cardBorderRadius: NuonuoRadius.LG,
        onClick: () => {
          this.onClose();
          AppRouter.get().openMemories();
        }
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: NuonuoSpace.BASE }) {
      // Fixed 3-tab native TabSegmentButtonV2 header
      TabSegmentButtonV2({
        items: this.segmentItems,
        selectedIndex: this.selectedTab,
        $selectedIndex: (idx: number) => {
          this.selectedTab = idx;
          this.session.companionSheetTab = idx as CompanionSheetTab;
        },
        buttonBackgroundColor: safeColorMetrics(this.theme.subtle),
        itemSelectedBackgroundColor: safeColorMetrics(this.theme.card),
        itemFontColor: safeColorMetrics(this.theme.textSecondary),
        itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
        buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
        itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL)
      })
      .padding({ left: NuonuoSpace.BASE, right: NuonuoSpace.BASE, top: NuonuoSpace.SM })

      Scroll() {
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
        .padding({
          left: this.selectedTab === 2 ? 4 : NuonuoSpace.BASE,
          right: this.selectedTab === 2 ? 4 : NuonuoSpace.BASE,
          bottom: 36
        })
      }
      .align(Alignment.TopStart)
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
  }
}
