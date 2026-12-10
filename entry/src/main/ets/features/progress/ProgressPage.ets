import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  TextModifier,
  uiMaterial
} from '@kit.ArkUI';
import {
  HdsListItemCard,
  PrefixCustomBuilder,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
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

/**
 * Tab 2 "计划" (Looking ahead) aligned with Figma v27 06_Plan_Goals_Ideas_Daylight:
 * - Native TabSegmentButtonV2 with live counts ("长期目标 · N" | "点子 · M").
 * - Featured Primary Goal Serif Card (first goal — clean progress bar, zero button clutter)
 *   + Unified 20vp grouped HdsListItemCard for remaining active goals (bare 18vp icon + % >).
 * - Soft bottom full-width capture capsule ("+ 随手记一条新目标，或直接和糯糯说").
 * - Persona & Mood live exclusively in Companion -> "它是谁" (never here).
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
  @Local private subTabDir: number = 1;
  @Local private refreshing: boolean = false;
  @Local private newGoalTitle: string = '';
  @Local private newGoalTarget: string = '10';
  @Local private newGoalUnit: string = '次';
  @Local private showAddGoal: boolean = false;
  @Local private savingGoal: boolean = false;
  @Local private suggestingGoalId: string = '';
  @Local private suggestedSteps: Array<GoalSuggestedStep> = [];
  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '长期目标' },
    { text: '点子' }
  ]);

  aboutToAppear(): void {
    this.syncSegmentLabels();
    if (this.session.authenticated) {
      this.companion.refreshGoals().catch(() => {});
      this.companion.refreshIdeas().catch(() => {});
    }
  }

  @Monitor('companion.goals.length', 'companion.ideaBatch')
  onCountsChanged(): void {
    this.syncSegmentLabels();
  }

  private getActiveIdeaCount(): number {
    if (this.companion.ideaBatch === null) {
      return 0;
    }
    let count: number = 0;
    for (let i: number = 0; i < this.companion.ideaBatch.cards.length; i++) {
      if (this.companion.ideaBatch.cards[i].dismissed !== true) {
        count++;
      }
    }
    return count;
  }

  private lastSegmentKey: string = '';

  private syncSegmentLabels(): void {
    const gCount: number = this.companion.goals.length;
    const iCount: number = this.getActiveIdeaCount();
    const label0: string = gCount > 0 ? `长期目标 · ${gCount}` : '长期目标';
    const label1: string = iCount > 0 ? `点子 · ${iCount}` : '点子';
    const nextKey: string = `${label0}|${label1}`;
    if (this.lastSegmentKey === nextKey) {
      return;
    }
    this.lastSegmentKey = nextKey;
    if (this.segmentItems.length > 0) {
      this.segmentItems[0].text = label0;
    }
    if (this.segmentItems.length > 1) {
      this.segmentItems[1].text = label1;
    }
  }

  private canSaveGoal(): boolean {
    return this.newGoalTitle.trim().length > 0 && !this.savingGoal;
  }

  private resolveCurrentIdeaCadence(): string {
    const raw: string = (this.companion.ideaSettings?.cadence ?? '').trim().toLowerCase();
    if (raw === 'daily' || raw === 'weekly' || raw === 'off') {
      return raw;
    }
    return 'daily';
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
    if (this.savingGoal) {
      return;
    }
    const title: string = this.newGoalTitle.trim();
    if (title.length === 0) {
      return;
    }
    const targetNum: number = Math.max(1, Number(this.newGoalTarget) || 1);
    this.savingGoal = true;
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
    } finally {
      this.savingGoal = false;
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

  private computeGoalPercent(goal: GoalItem): number {
    return Math.round(this.computeGoalRatio(goal) * 100);
  }

  @Builder
  private renderBareIcon(iconName: string) {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({ name: iconName, iconSize: 18, tintColor: this.theme.textSecondary })
    }
    .width(22)
    .height(22)
  }

  @Builder
  private renderGoalContextMenu(goal: GoalItem) {
    Menu() {
      MenuItem({ content: this.suggestingGoalId === goal.id ? '拆解中…' : 'AI 拆解下一步' })
        .onClick(() => {
          this.loadSuggestions(goal);
        })
      MenuItem({ content: goal.status === 'done' ? '重新开启' : '标为已完成' })
        .onClick(() => {
          this.companion.patchGoal(goal.id, {
            status: goal.status === 'done' ? 'active' : 'done'
          }).catch(() => {});
        })
    }
  }

  @Builder
  private renderFeaturedGoalCard(goal: GoalItem) {
    Column({ space: 10 }) {
      Row() {
        Text(goal.status === 'done'
          ? `已完成 · ${goal.current} / ${goal.target} ${goal.unit}`
          : `正在推进 · ${goal.current} / ${goal.target} ${goal.unit}`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontWeight(FontWeight.Medium)
          .fontColor(goal.status === 'done' ? this.theme.success : this.theme.brand)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
        Blank()
        Text(`${this.computeGoalPercent(goal)}%`)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(12))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textTertiary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')

      Text(goal.title)
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(19))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)
        .lineHeight(this.theme.fs(27))
        .width('100%')

      if (goal.note && goal.note.length > 0) {
        Text(goal.note)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13))
          .fontColor(this.theme.textSecondary)
          .lineHeight(this.theme.fs(20))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }

      Progress({
        value: this.computeGoalPercent(goal),
        total: 100,
        type: ProgressType.Linear
      })
        .color(goal.status === 'done' ? this.theme.success : this.theme.brand)
        .backgroundColor(this.theme.controlTrack)
        .width('100%')
        .height(6)
        .margin({ top: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 17, right: 17, top: 17, bottom: 17 })
    .backgroundColor(this.theme.card)
    .borderRadius(22)
    .border({ width: 0.85, color: this.theme.hairline })
    .shadow(this.theme.cardShadow())
    .bindContextMenu(this.renderGoalContextMenu(goal), ResponseType.LongPress)
  }

  @Builder
  private renderGoalsTab() {
    Column({ space: 14 }) {
      if (this.suggestedSteps.length > 0) {
        Column({ space: 8 }) {
          Text(`${this.session.getAssistantName()}为你拆解的下一步`)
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
                .constraintSize({ minHeight: 32 })
                .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                .fontSize(this.theme.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
                .backgroundColor(this.theme.brand)
                .responseRegion({ x: 0, y: -8, width: '100%', height: 48 })
                .flexShrink(0)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .onClick(() => {
                  this.adoptSuggestedStep(step);
                })
            }
            .width('100%')
            .padding(10)
            .backgroundColor(this.theme.canvas)
            .borderRadius(NuonuoRadius.SM)
          }, (step: GoalSuggestedStep) => step.title)
        }
        .width('100%')
        .padding(NuonuoSpace.MD)
        .backgroundColor(this.theme.card)
        .borderRadius(20)
        .border({ width: 0.85, color: this.theme.hairline })
        .shadow(this.theme.cardShadow())
      }

      if (this.companion.goals.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'circle_check', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无目标')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
        }
        .width('100%')
        .padding({ top: 72, bottom: 32 })
        .alignItems(HorizontalAlign.Center)
      } else {
        // Tier 1: Featured Primary Goal Card (Figma 06_Plan)
        this.renderFeaturedGoalCard(this.companion.goals[0]);

        // Tier 2: Other Active Goals unified inside ONE 20vp porcelain card
        if (this.companion.goals.length > 1) {
          Text('其他目标')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)
            .width('100%')
            .padding({ left: 2, top: 2 })

          Column() {
            ForEach(this.companion.goals.slice(1), (goal: GoalItem, idx: number) => {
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
                    this.renderBareIcon(idx % 2 === 0 ? 'circle_check' : 'book_open');
                  }),
                  textItem: {
                    primaryText: {
                      text: goal.title,
                      modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                    },
                    secondaryText: {
                      text: goal.note && goal.note.length > 0
                        ? goal.note
                        : `已完成 ${goal.current}/${goal.target} ${goal.unit}`,
                      modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(11.5))
                    }
                  },
                  suffixItem: new SuffixTextAndArrow(
                    {
                      text: `${this.computeGoalPercent(goal)}%`,
                      modifier: new TextModifier()
                        .fontColor(this.computeGoalPercent(goal) >= 60 ? this.theme.success : this.theme.textTertiary)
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
                    this.loadSuggestions(goal);
                  }
                })
              }
              .bindContextMenu(this.renderGoalContextMenu(goal), ResponseType.LongPress)
            }, (goal: GoalItem) => `${goal.id}_${goal.current}_${goal.status}`)
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)
        }
      }

      // Inline collapsible goal composer when user taps bottom quick-capture pill
      if (this.showAddGoal) {
        Column({ space: 10 }) {
          Column({ space: 4 }) {
            Text('目标名称')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textSecondary)

            TextInput({ text: this.newGoalTitle, placeholder: '例如：每周跑步 3 次 / 读完《设计心理学》' })
              .width('100%')
              .constraintSize({ minHeight: 44 })
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .backgroundColor(this.theme.canvas)
              .keyboardAppearance(this.theme.isDark
                ? KeyboardAppearance.DARK_IMMERSIVE
                : KeyboardAppearance.LIGHT_IMMERSIVE)
              .borderRadius(12)
              .border({ width: 0.85, color: this.theme.hairline })
              .onChange((v: string) => {
                this.newGoalTitle = v;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Text('目标数值')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textSecondary)

              TextInput({ text: this.newGoalTarget, placeholder: '例如：10' })
                .type(InputType.Number)
                .width('100%')
                .constraintSize({ minHeight: 42 })
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.canvas)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .borderRadius(12)
                .border({ width: 0.85, color: this.theme.hairline })
                .onChange((v: string) => {
                  this.newGoalTarget = v;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              Text('计量单位')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textSecondary)

              TextInput({ text: this.newGoalUnit, placeholder: '次 / 天 / 页' })
                .width('100%')
                .constraintSize({ minHeight: 42 })
                .padding({ left: 12, right: 12, top: 9, bottom: 9 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.canvas)
                .keyboardAppearance(this.theme.isDark
                  ? KeyboardAppearance.DARK_IMMERSIVE
                  : KeyboardAppearance.LIGHT_IMMERSIVE)
                .borderRadius(12)
                .border({ width: 0.85, color: this.theme.hairline })
                .onChange((v: string) => {
                  this.newGoalUnit = v;
                })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Button('保存')
              .type(ButtonType.Capsule)
              .constraintSize({ minHeight: 42 })
              .padding({ left: 18, right: 18, top: 9, bottom: 9 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.canSaveGoal() ? this.theme.onBrand : this.theme.textTertiary)
              .backgroundColor(this.canSaveGoal() ? this.theme.brand : this.theme.subtle)
              .border({
                width: this.canSaveGoal() ? 0 : 0.85,
                color: this.theme.hairline
              })
              .responseRegion({ x: 0, y: -3, width: '100%', height: 48 })
              .opacity(1)
              .stateStyles({
                normal: { .opacity(1) },
                disabled: { .opacity(1) }
              })
              .enabled(this.canSaveGoal())
              .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
              .onClick(() => {
                this.createGoal();
              })
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding(NuonuoSpace.MD)
        .backgroundColor(this.theme.card)
        .borderRadius(20)
        .border({ width: 0.85, color: this.theme.hairline })
        .shadow(this.theme.cardShadow())
        .transition(NuonuoMotion.drawerRevealTransition(this.session.reduceMotion))
      }

      // Clean soft full-width capture pill
      Row({ space: 6 }) {
        LucideIcon({
          name: this.showAddGoal ? 'x' : 'plus',
          iconSize: 16,
          tintColor: this.theme.isDark ? this.theme.textPrimary : this.theme.textSecondary
        })
        Text(this.showAddGoal ? '收起' : '新增目标')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(13.5))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.isDark ? this.theme.textPrimary : this.theme.textSecondary)
      }
      .width('100%')
      .constraintSize({ maxWidth: 680, minHeight: 46 })
      .padding({ left: 16, right: 19, top: 11, bottom: 11 })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor(this.theme.subtle)
      .borderRadius(23)
      .border({ width: 0.85, color: this.theme.isDark ? this.theme.borderStrong : this.theme.hairline })
      .responseRegion({ x: 0, y: -1, width: '100%', height: 48 })
      .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
      .onClick(() => {
        NuonuoMotion.animateV2(
          this.getUIContext(),
          NuonuoMotion.snappySpring(this.session.reduceMotion),
          () => {
            this.showAddGoal = !this.showAddGoal;
          }
        );
      })

      if (this.companion.goalLogs.length > 0) {
        Column({ space: 8 }) {
          Text('进展记录')
            .fontSize(this.theme.fs(12))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textTertiary)
            .padding({ left: 2 })

          Column() {
            ForEach(this.companion.goalLogs.slice(0, 6), (log: GoalLogEntry, idx: number) => {
              Column() {
                if (idx > 0) {
                  Row()
                    .width('100%')
                    .height(0.65)
                    .backgroundColor(this.theme.hairline)
                    .margin({ left: 16, right: 16 })
                }
                Row({ space: 8 }) {
                  Text(log.goal)
                    .fontSize(this.theme.fs(12.5))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                  Text(log.text)
                    .fontSize(this.theme.fs(12.5))
                    .fontColor(this.theme.textSecondary)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(FormatUtil.shortRelativeTime(log.at))
                    .fontSize(this.theme.fs(11))
                    .fontColor(this.theme.textTertiary)
                    .fontFeature(NuonuoFont.TABULAR_NUMS)
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 10, bottom: 10 })
              }
            }, (log: GoalLogEntry) => log.id)
          }
          .width('100%')
          .backgroundColor(this.theme.card)
          .borderRadius(18)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 680 })
  }

  @Builder
  private renderIdeasTab() {
    Column({ space: 14 }) {
      Row({ space: 8 }) {
        Text('灵感节奏')
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)

        ForEach(['daily', 'weekly', 'off'], (cadence: string) => {
          Stack({ alignContent: Alignment.Center }) {
            Text(cadence === 'daily' ? '每天' : (cadence === 'weekly' ? '每周' : '关闭'))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .visibility(Visibility.Hidden)
            Text(cadence === 'daily' ? '每天' : (cadence === 'weekly' ? '每周' : '关闭'))
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(this.resolveCurrentIdeaCadence() === cadence ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.resolveCurrentIdeaCadence() === cadence
                ? this.theme.textPrimary
                : this.theme.textSecondary)
          }
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.resolveCurrentIdeaCadence() === cadence
            ? this.theme.activeNeutralBg
            : this.theme.subtle)
          .borderRadius(NuonuoRadius.PILL)
          .border({
            width: 0.85,
            color: this.resolveCurrentIdeaCadence() === cadence ? this.theme.borderStrong : this.theme.hairline
          })
          .animation(NuonuoMotion.colorAnimation(this.session.reduceMotion))
          .responseRegion({ x: 0, y: -10, width: '100%', height: 48 })
          .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
          .onClick(() => {
            this.companion.updateIdeaCadence(cadence).catch(() => {});
          })
        }, (cadence: string) => cadence)

        Blank()

        Button() {
          Stack({ alignContent: Alignment.Center }) {
            Text('生成中…')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
              .maxLines(1)
              .visibility(this.companion.loadingSection === 'ideas' ? Visibility.Visible : Visibility.Hidden)
            Text('换一批')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(12))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .maxLines(1)
              .visibility(this.companion.loadingSection === 'ideas' ? Visibility.Hidden : Visibility.Visible)
          }
        }
        .type(ButtonType.Capsule)
        .constraintSize({ minHeight: 34 })
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .backgroundColor(this.theme.subtle)
        .border({ width: 0.85, color: this.theme.hairline })
        .responseRegion({ x: 0, y: -7, width: '100%', height: 48 })
        .opacity(1)
        .stateStyles({
          normal: { .opacity(1) },
          disabled: { .opacity(1) }
        })
        .enabled(this.companion.loadingSection !== 'ideas')
        .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
        .onClick(() => {
          this.companion.triggerRefreshIdeas().catch(() => {});
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.companion.ideaBatch === null || this.companion.ideaBatch.cards.length === 0) {
        Column({ space: 10 }) {
          LucideIcon({ name: 'sparkles', iconSize: 28, tintColor: this.theme.textTertiary })
          Text('暂无点子')
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
            .fontColor(this.theme.textPrimary)
        }
        .width('100%')
        .padding({ top: 88, bottom: 48 })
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
                .fontSize(this.theme.fs(14.5))
                .fontColor(this.theme.textPrimary)
                .lineHeight(this.theme.fs(22))

              Row({ space: 10 }) {
                Button(idea.action || '开侧聊推进')
                  .type(ButtonType.Capsule)
                  .constraintSize({ minHeight: 36 })
                  .padding({ left: 16, right: 16, top: 8, bottom: 8 })
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.onBrand)
                  .backgroundColor(this.theme.brand)
                  .responseRegion({ x: 0, y: -6, width: '100%', height: 48 })
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                  .onClick(() => {
                    this.openIdeaInSideChat(idea);
                  })

                Blank()

                Button('暂不考虑')
                  .type(ButtonType.Capsule)
                  .constraintSize({ minHeight: 34 })
                  .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.textSecondary)
                  .backgroundColor(this.theme.card)
                  .border({ width: 0.85, color: this.theme.hairline })
                  .responseRegion({ x: 0, y: -7, width: '100%', height: 48 })
                  .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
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
            .borderRadius(20)
            .border({ width: 0.85, color: this.theme.hairline })
            .shadow(this.theme.cardShadow())
            .transition(NuonuoMotion.cardPresenceTransition(this.session.reduceMotion))
          }
        }, (idea: IdeaItem) => idea.id)
      }
    }
    .width('100%')
    .constraintSize({ maxWidth: 680 })
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Scroll(this.scroller) {
        Column() {
          Column({ space: 14 }) {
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
                    this.companion.refreshIdeas().catch(() => {});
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

            Stack({ alignContent: Alignment.TopStart }) {
              if (this.subTab === 0) {
                Column() {
                  this.renderGoalsTab();
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
                .transition(NuonuoMotion.horizontalSwitchTransition(this.subTabDir, this.session.reduceMotion))
              } else {
                Column() {
                  this.renderIdeasTab();
                }
                .width('100%')
                .alignItems(HorizontalAlign.Center)
                .transition(NuonuoMotion.horizontalSwitchTransition(this.subTabDir, this.session.reduceMotion))
              }
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: 680 })
          .alignItems(HorizontalAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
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
}
