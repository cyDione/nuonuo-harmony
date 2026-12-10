import { HdsNavDestination } from '@kit.UIDesignKit';
import { MoodDiaryEntry, MochiStatus } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { MochiMascot } from '../../shared/components/MochiMascot';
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
import { FormatUtil } from '../../shared/utils/FormatUtil';

/**
 * Full-screen Persona, Mood, Diary & SOUL.md editor pushed from Companion -> "它是谁".
 */
@ComponentV2
export struct MoodDetailPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private nameDraft: string = '';
  @Local private personalityDraft: string = '';
  @Local private roleDraft: string = 'all';
  @Local private soulDraft: string = '';
  @Local private moodVal: number = 0.7;
  @Local private energyVal: number = 0.7;
  @Local private patienceVal: number = 0.7;
  @Local private trustVal: number = 0.8;
  @Local private saving: boolean = false;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.hydrateFromStore();
    if (this.session.authenticated) {
      Promise.all([
        this.companion.refreshPersona().catch(() => {}),
        this.companion.refreshMood().catch(() => {}),
        this.companion.refreshInstructions().catch(() => {})
      ]).then(() => {
        this.hydrateFromStore();
      });
    }
  }

  private hydrateFromStore(): void {
    if (this.companion.persona !== null) {
      this.nameDraft = this.companion.persona.name;
      this.personalityDraft = this.companion.persona.personality;
      this.roleDraft = this.companion.persona.role || 'all';
    }
    if (this.companion.mood !== null) {
      this.moodVal = this.companion.mood.mood;
      this.energyVal = this.companion.mood.energy;
      this.patienceVal = this.companion.mood.patience;
      this.trustVal = this.companion.mood.trust;
    }
    if (this.companion.instructions !== null) {
      this.soulDraft = this.companion.instructions.current.body;
    }
  }

  private async savePersona(): Promise<void> {
    this.saving = true;
    try {
      const nextName: string = this.nameDraft.trim() || '糯糯';
      await this.companion.updatePersona({
        name: nextName,
        personality: this.personalityDraft.trim(),
        role: this.roleDraft
      });
      this.nameDraft = this.companion.persona !== null ? this.companion.persona.name : nextName;
      this.session.showSnack('已保存人设与风格', 'success');
    } catch (err) {
      this.session.showSnack('保存人设失败', 'danger');
    } finally {
      this.saving = false;
    }
  }

  private async saveMoodValues(): Promise<void> {
    this.saving = true;
    try {
      await this.companion.updateMood({
        values: {
          mood: Math.round(this.moodVal * 100) / 100,
          energy: Math.round(this.energyVal * 100) / 100,
          patience: Math.round(this.patienceVal * 100) / 100,
          trust: Math.round(this.trustVal * 100) / 100
        }
      });
      this.session.showSnack('心境状态已更新', 'success');
    } catch (err) {
      this.session.showSnack('更新心境失败', 'danger');
    } finally {
      this.saving = false;
    }
  }

  private async saveSoulInstructions(): Promise<void> {
    this.saving = true;
    try {
      await this.companion.saveInstructions(this.soulDraft);
      this.session.showSnack('长期准则已更新', 'success');
    } catch (err) {
      this.session.showSnack('保存长期准则失败', 'danger');
    } finally {
      this.saving = false;
    }
  }

  private canSave(): boolean {
    return !this.saving && this.session.authenticated;
  }

  private roleLabel(code: string): string {
    if (code === 'life') return '生活陪伴';
    if (code === 'work') return '工作协理';
    if (code === 'study') return '学习搭档';
    return '全能伴侣';
  }

  @Builder
  private renderMoodSlider(label: string, val: number, onChange: (v: number) => void) {
    Column({ space: 4 }) {
      Row() {
        Text(label)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontColor(this.theme.textSecondary)
        Blank()
        Text(`${Math.round(val * 100)}%`)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
          .fontFeature(NuonuoFont.TABULAR_NUMS)
      }
      .width('100%')

      Slider({
        value: Math.round(val * 100),
        min: 0,
        max: 100,
        step: 5
      })
        .selectedColor(this.theme.brand)
        .trackColor(this.theme.controlTrack)
        .onChange((raw: number) => {
          onChange(raw / 100);
        })
    }
    .width('100%')
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.LG }) {
          // Hero summary
          Row({ space: NuonuoSpace.BASE }) {
            MochiMascot({
              status: this.session.mochiStatus,
              orbSize: 64,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
            Column({ space: 4 }) {
              Text(this.companion.mood?.stance.name || '平静陪伴')
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              if (this.companion.mood !== null && this.companion.mood.summary.trim().length > 0) {
                Text(this.companion.mood.summary)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
                  .lineHeight(this.theme.fs(19))
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Persona settings
          Column({ space: NuonuoSpace.MD }) {
            Text('身份与性格')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.SECTION_TITLE))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            TextInput({ text: this.nameDraft, placeholder: '称呼（默认：糯糯）' })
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
                this.nameDraft = v;
              })

            Row({ space: 8 }) {
              ForEach(['all', 'life', 'work', 'study'], (roleCode: string) => {
                Text(this.roleLabel(roleCode))
                  .fontSize(this.theme.fs(12))
                  .fontWeight(this.roleDraft === roleCode ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.roleDraft === roleCode ? this.theme.textPrimary : this.theme.textSecondary)
                  .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                  .backgroundColor(this.roleDraft === roleCode ? this.theme.activeNeutralBg : this.theme.subtle)
                  .borderRadius(NuonuoRadius.PILL)
                  .border({
                    width: this.roleDraft === roleCode ? 1.2 : 0.85,
                    color: this.roleDraft === roleCode ? this.theme.borderStrong : this.theme.hairline
                  })
                  .onClick(() => {
                    this.roleDraft = roleCode;
                  })
              }, (roleCode: string) => roleCode)
            }
            .width('100%')

            TextArea({
              text: this.personalityDraft,
              placeholder: `描述你希望${this.nameDraft.trim() || this.session.getAssistantName()}说话的语气与习惯…`
            })
              .height(88)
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
                this.personalityDraft = v;
              })

            Button('保存身份设置')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(46)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.canSave() ? this.theme.onBrand : this.theme.textTertiary)
              .backgroundColor(this.canSave() ? this.theme.brand : this.theme.subtle)
              .border({
                width: this.canSave() ? 0 : 0.85,
                color: this.theme.hairline
              })
              .opacity(1)
              .stateStyles({
                normal: { .opacity(1) },
                disabled: { .opacity(1) }
              })
              .enabled(this.canSave())
              .onClick(() => {
                this.savePersona();
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Mood 4-dimension sliders
          Column({ space: NuonuoSpace.MD }) {
            Row() {
              Text('心境维度')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.SECTION_TITLE))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Blank()
              Button('恢复基线')
                .type(ButtonType.Capsule)
                .height(30)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textSecondary)
                .backgroundColor(this.theme.subtle)
                .onClick(() => {
                  this.companion.resetMood().then(() => {
                    this.hydrateFromStore();
                    this.session.showSnack('心境已恢复默认基线', 'neutral');
                  }).catch(() => {});
                })
            }
            .width('100%')

            this.renderMoodSlider('心情', this.moodVal, (v: number) => { this.moodVal = v; });
            this.renderMoodSlider('精力', this.energyVal, (v: number) => { this.energyVal = v; });
            this.renderMoodSlider('耐心', this.patienceVal, (v: number) => { this.patienceVal = v; });
            this.renderMoodSlider('信任', this.trustVal, (v: number) => { this.trustVal = v; });

            Button('应用心境微调')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(46)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.canSave() ? this.theme.onBrand : this.theme.textTertiary)
              .backgroundColor(this.canSave() ? this.theme.brand : this.theme.subtle)
              .border({
                width: this.canSave() ? 0 : 0.85,
                color: this.theme.hairline
              })
              .opacity(1)
              .stateStyles({
                normal: { .opacity(1) },
                disabled: { .opacity(1) }
              })
              .enabled(this.canSave())
              .onClick(() => {
                this.saveMoodValues();
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Mood Diary
          if (this.companion.mood !== null && this.companion.mood.diary.length > 0) {
            Column({ space: NuonuoSpace.SM }) {
              Text('心境日记')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.SECTION_TITLE))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)

              ForEach(this.companion.mood.diary, (entry: MoodDiaryEntry) => {
                Column({ space: 6 }) {
                  Text(entry.text)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontColor(this.theme.textPrimary)
                    .lineHeight(this.theme.fs(21))
                  Row({ space: 10 }) {
                    Text(FormatUtil.relativeTime(entry.at))
                      .fontSize(this.theme.fs(11))
                      .fontColor(this.theme.textTertiary)
                      .fontFeature(NuonuoFont.TABULAR_NUMS)
                    Blank()
                    Text(entry.pinned ? '已置顶' : '置顶')
                      .fontSize(this.theme.fs(12))
                      .fontColor(entry.pinned ? this.theme.brand : this.theme.textSecondary)
                      .onClick(() => {
                        this.companion.pinMoodDiary(entry.id, !entry.pinned).catch(() => {});
                      })
                    Text('删除')
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.danger)
                      .onClick(() => {
                        this.companion.deleteMoodDiary(entry.id).catch(() => {});
                      })
                  }
                  .width('100%')
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(NuonuoSpace.MD)
                .backgroundColor(this.theme.card)
                .borderRadius(NuonuoRadius.MD)
                .border({ width: 0.65, color: this.theme.hairline })
              }, (entry: MoodDiaryEntry) => `${entry.id}_${entry.pinned}`)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          // Long-term guidelines
          Column({ space: NuonuoSpace.MD }) {
            Text('长期准则')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.SECTION_TITLE))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            TextArea({ text: this.soulDraft, placeholder: '个人习惯、边界与约定…' })
              .height(140)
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
                this.soulDraft = v;
              })

            Button('保存准则')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(46)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.canSave() ? this.theme.onBrand : this.theme.textTertiary)
              .backgroundColor(this.canSave() ? this.theme.brand : this.theme.subtle)
              .border({
                width: this.canSave() ? 0 : 0.85,
                color: this.theme.hairline
              })
              .opacity(1)
              .stateStyles({
                normal: { .opacity(1) },
                disabled: { .opacity(1) }
              })
              .enabled(this.canSave())
              .onClick(() => {
                this.saveSoulInstructions();
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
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
      content: { title: { mainTitle: '个性与心境' } },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
