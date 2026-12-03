import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2
} from '@kit.ArkUI';
import {
  GoalItem,
  GoalLogEntry,
  GoalSuggestedStep,
  IdeaItem
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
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

/**
 * Tab 2 "计划" (Looking ahead):
 * Strictly scoped to Long-term Goals + Ideas via native TabSegmentButtonV2.
 * Persona & Mood live exclusively in Companion -> "它是谁" (never here).
 */
@ComponentV2
export struct ProgressPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param scroller: Scroller;
  @Param topContentPadding: number = 96;
  @Param bottomDockClearance: number = 96;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private subTab: number = 0; // 0 = 长期目标, 1 = 点子
  @Local private refreshing: boolean = false;
  @Local private newGoalTitle: string = '';
  @Local private newGoalTarget: string = '10';
  @Local private newGoalUnit: string = '次';
  @Local private showAddGoal: boolean = false;
  @Local private suggestingGoalId: string = '';
  @Local private suggestedSteps: Array<GoalSuggestedStep> = [];

  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '长期目标' },
    { text: '点子' }
  ]);

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshGoals().catch(() => {});
      this.companion.refreshIdeas().catch(() => {});
    }
  }

  private async handleRefresh(): Promise<void> {
    this.refreshing = true;
    try {
      if (this.session.authenticated) {
        await Promise.all([
          this.companion.refreshGoals().catch(() => {}),
          this.companion.refreshIdeas().catch(() => {})
        ]);
      }
    } finally {
      this.refreshing = false;
    }
  }

  private async createGoal(): Promise<void> {
    const title: string = this.newGoalTitle.trim();
    if (title.length === 0) {
      return;
    }
    const targetNum: number = Math.max(1, Number(this.newGoalTarget) || 1);
    try {
      await this.companion.createGoalStep({
        title: title,
        target: targetNum,
        unit: this.newGoalUnit.trim().length > 0 ? this.newGoalUnit.trim() : '次',
        style: 'amount'
      });
      this.newGoalTitle = '';
      this.showAddGoal = false;
      this.session.showSnack('已添加新目标', 'success');
    } catch (err) {
      this.session.showSnack('添加目标失败', 'danger');
    }
  }

  private async loadSuggestions(goal: GoalItem): Promise<void> {
    this.suggestingGoalId = goal.id;
    try {
      this.suggestedSteps = await this.companion.suggestGoalSteps(goal.id);
      if (this.suggestedSteps.length === 0) {
        this.session.showSnack('当前暂无额外拆解建议', 'neutral');
      }
    } catch (err) {
      this.session.showSnack('获取拆解建议失败', 'warning');
    } finally {
      this.suggestingGoalId = '';
    }
  }

  private async adoptSuggestedStep(step: GoalSuggestedStep): Promise<void> {
    try {
      await this.companion.createGoalStep({
        title: step.title,
        target: Math.max(1, step.target || 1),
        unit: step.unit || '次',
        style: step.style || 'amount'
      });
      const rest: Array<GoalSuggestedStep> = [];
      for (let i: number = 0; i < this.suggestedSteps.length; i++) {
        if (this.suggestedSteps[i].title !== step.title) {
          rest.push(this.suggestedSteps[i]);
        }
      }
      this.suggestedSteps = rest;
      this.session.showSnack('已采纳为目标步骤', 'success');
    } catch (err) {
      this.session.showSnack('采纳失败', 'danger');
    }
  }

  private async openIdeaInSideChat(idea: IdeaItem): Promise<void> {
    try {
      const convId: string = await this.companion.goIdea(idea.id);
      if (convId.length > 0) {
        AppRouter.get().openSideChat(convId, idea.label || idea.text.slice(0, 14));
      }
    } catch (err) {
      this.session.showSnack('发起话题失败', 'danger');
    }
  }

  private computeGoalRatio(goal: GoalItem): number {
    if (goal.target <= 0) {
      return 0;
    }
    return Math.min(1, Math.max(0, goal.current / goal.target));
  }

  @Builder
  private renderGoalsTab() {
    Column({ space: NuonuoSpace.MD }) {
      // Header + Add button
      Row() {
        Text(`进行中 (${this.companion.goals.length})`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
        Blank()
        Button() {
          Row({ space: 4 }) {
            LucideIcon({ name: this.showAddGoal ? 'x' : 'plus', iconSize: 14, tintColor: this.theme.brand })
            Text(this.showAddGoal ? '收起' : '新增目标')
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.brand)
          }
        }
        .type(ButtonType.Capsule)
        .height(32)
        .padding({ left: 12, right: 12 })
        .backgroundColor(this.theme.brandSoft)
        .onClick(() => {
          this.showAddGoal = !this.showAddGoal;
        })
      }
      .width('100%')

      if (this.showAddGoal) {
        Column({ space: 10 }) {
          TextInput({ text: this.newGoalTitle, placeholder: '例如：每周跑步 3 次 / 读完《设计心理学》' })
            .height(44)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textPrimary)
            .placeholderColor(this.theme.textTertiary)
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.SM)
            .onChange((v: string) => {
              this.newGoalTitle = v;
            })

          Row({ space: 8 }) {
            TextInput({ text: this.newGoalTarget, placeholder: '目标值' })
              .type(InputType.Number)
              .height(42)
              .layoutWeight(1)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
              .onChange((v: string) => {
                this.newGoalTarget = v;
              })

            TextInput({ text: this.newGoalUnit, placeholder: '单位（次/天/页）' })
              .height(42)
              .layoutWeight(1)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
              .onChange((v: string) => {
                this.newGoalUnit = v;
              })

            Button('保存')
              .type(ButtonType.Capsule)
              .height(42)
              .padding({ left: 18, right: 18 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.theme.brand)
              .enabled(this.newGoalTitle.trim().length > 0)
              .onClick(() => {
                this.createGoal();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(NuonuoSpace.MD)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.MD)
        .border({ width: 0.65, color: this.theme.hairline })
      }

      if (this.suggestedSteps.length > 0) {
        Column({ space: 8 }) {
          Text('糯糯为你拆解的下一步')
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.brand)
          ForEach(this.suggestedSteps, (step: GoalSuggestedStep) => {
            Row({ space: 10 }) {
              Text(`${step.title}（${step.target}${step.unit ?? ''}）`)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .layoutWeight(1)
              Button('采纳')
                .type(ButtonType.Capsule)
                .height(30)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.onBrand)
                .backgroundColor(this.theme.brand)
                .onClick(() => {
                  this.adoptSuggestedStep(step);
                })
            }
            .width('100%')
            .padding(10)
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.SM)
          }, (step: GoalSuggestedStep) => step.title)
        }
        .width('100%')
        .padding(NuonuoSpace.MD)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.MD)
        .border({ width: 0.65, color: this.theme.brand })
      }

      if (this.companion.goals.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'circle_check', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('还没有设定长期目标')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
          Text('在聊天里告诉糯糯想坚持的事，或点右上角「新增目标」，糯糯会自动帮你追踪进度。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 290 })
        }
        .width('100%')
        .padding({ top: 64, bottom: 48 })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.goals, (goal: GoalItem) => {
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text(goal.title)
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .layoutWeight(1)

              Text(`${goal.current} / ${goal.target} ${goal.unit}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(goal.status === 'done' ? this.theme.success : this.theme.brand)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
            .width('100%')

            // Clean progress bar
            Progress({
              value: Math.round(this.computeGoalRatio(goal) * 100),
              total: 100,
              type: ProgressType.Linear
            })
              .color(goal.status === 'done' ? this.theme.success : this.theme.brand)
              .backgroundColor(this.theme.subtle)
              .width('100%')
              .height(6)

            if (goal.note && goal.note.length > 0) {
              Text(goal.note)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
            }

            Row({ space: 8 }) {
              Button(this.suggestingGoalId === goal.id ? '拆解中…' : 'AI 拆解步骤')
                .type(ButtonType.Capsule)
                .height(32)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.brand)
                .backgroundColor(this.theme.brandSoft)
                .enabled(this.suggestingGoalId !== goal.id)
                .onClick(() => {
                  this.loadSuggestions(goal);
                })

              Blank()

              Button(goal.status === 'done' ? '重新开启' : '标为完成')
                .type(ButtonType.Capsule)
                .height(32)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textSecondary)
                .backgroundColor(this.theme.subtle)
                .onClick(() => {
                  this.companion.patchGoal(goal.id, {
                    status: goal.status === 'done' ? 'active' : 'done'
                  }).catch(() => {});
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
        }, (goal: GoalItem) => `${goal.id}_${goal.current}_${goal.status}`)
      }

      if (this.companion.goalLogs.length > 0) {
        Column({ space: 8 }) {
          Text('本周进展记录')
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
          ForEach(this.companion.goalLogs.slice(0, 6), (log: GoalLogEntry) => {
            Row({ space: 8 }) {
              Text(log.goal)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Text(log.text)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(FormatUtil.relativeTime(log.at))
                .fontSize(this.theme.fs(11))
                .fontColor(this.theme.textTertiary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (log: GoalLogEntry) => log.id)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
  }

  @Builder
  private renderIdeasTab() {
    Column({ space: NuonuoSpace.MD }) {
      Row({ space: 8 }) {
        Text('灵感节奏')
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)

        ForEach(['daily', 'weekly', 'off'], (cadence: string) => {
          Text(cadence === 'daily' ? '每天' : (cadence === 'weekly' ? '每周' : '关闭'))
            .fontSize(this.theme.fs(12))
            .fontColor(this.companion.ideaSettings?.cadence === cadence ? this.theme.onBrand : this.theme.textSecondary)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.companion.ideaSettings?.cadence === cadence ? this.theme.brand : this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.companion.updateIdeaCadence(cadence).catch(() => {});
            })
        }, (cadence: string) => cadence)

        Blank()

        Button(this.companion.loadingSection === 'ideas' ? '生成中…' : '换一批')
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(this.theme.fs(12))
          .fontColor(this.theme.brand)
          .backgroundColor(this.theme.brandSoft)
          .enabled(this.companion.loadingSection !== 'ideas')
          .onClick(() => {
            this.companion.triggerRefreshIdeas().catch(() => {});
          })
      }
      .width('100%')

      if (this.companion.ideaBatch === null || this.companion.ideaBatch.cards.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'sparkles', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无新的灵感点子')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
          Text('点右上角「换一批」，让糯糯结合你的长期目标与记忆提出可立刻推进的小点子。')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontColor(this.theme.textSecondary)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 290 })
        }
        .width('100%')
        .padding({ top: 64, bottom: 48 })
        .alignItems(HorizontalAlign.Center)
      } else {
        ForEach(this.companion.ideaBatch.cards, (idea: IdeaItem) => {
          if (idea.dismissed !== true) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                Text(idea.label || '点子')
                  .fontSize(this.theme.fs(11.5))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.brand)
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.theme.brandSoft)
                  .borderRadius(NuonuoRadius.PILL)
                Blank()
              }
              .width('100%')

              Text(idea.text)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.BODY))
                .fontColor(this.theme.textPrimary)
                .lineHeight(this.theme.fs(NuonuoTypeScale.BODY_LINE_HEIGHT))

              Row({ space: 10 }) {
                Button(idea.action || '开侧聊推进')
                  .type(ButtonType.Capsule)
                  .height(36)
                  .padding({ left: 16, right: 16 })
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .onClick(() => {
                    this.openIdeaInSideChat(idea);
                  })

                Blank()

                Button('暂不考虑')
                  .type(ButtonType.Capsule)
                  .height(34)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textTertiary)
                  .backgroundColor(this.theme.subtle)
                  .onClick(() => {
                    this.companion.dismissIdea(idea.id).catch(() => {});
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
          }
        }, (idea: IdeaItem) => idea.id)
      }
    }
    .width('100%')
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.BASE }) {
          Column() {
            TabSegmentButtonV2({
              items: this.segmentItems,
              selectedIndex: this.subTab,
              $selectedIndex: (idx: number) => {
                this.subTab = idx;
                if (idx === 1 && this.session.authenticated) {
                  this.companion.refreshIdeas().catch(() => {});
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

          if (this.subTab === 0) {
            this.renderGoalsTab();
          } else {
            this.renderIdeasTab();
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 760 })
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
}
