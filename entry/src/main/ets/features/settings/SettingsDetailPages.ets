import { common } from '@kit.AbilityKit';
import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  uiMaterial
} from '@kit.ArkUI';
import { notificationManager } from '@kit.NotificationKit';
import { HdsNavDestination } from '@kit.UIDesignKit';
import {
  ApprovalItem,
  DeviceSummary,
  GrantItem,
  ProviderItem,
  RoleSpec,
  RoutineItem,
  SessionSummary,
  SkillItem,
  SourceInfo,
  UsageRow
} from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { PaymentTicketCard } from '../../shared/components/PaymentTicketCard';
import { FollowupSettingsCard } from '../companion/FollowupAttentionViews';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  ACCENT_PRESETS,
  AccentPresetSpec,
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

@ComponentV2
struct SettingsEmptyNoticeCard {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param icon: string = 'server';
  @Param title: string = '';
  @Param detail: string = '';

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.Center }) {
        LucideIcon({ name: this.icon, iconSize: 18, tintColor: this.theme.textSecondary })
      }
      .width(36)
      .height(36)
      .borderRadius(12)
      .backgroundColor(this.theme.subtle)
      .border({ width: 0.75, color: this.theme.hairline })

      Column({ space: 3 }) {
        Text(this.title)
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.textPrimary)
        if (this.detail.length > 0) {
          Text(this.detail)
            .fontFamily(NuonuoFont.SANS)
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
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.theme.card)
    .borderRadius(NuonuoRadius.LG)
    .border({ width: 0.65, color: this.theme.hairline })
  }
}

// ── 1. 外观与交互（清透瓷白 / Grok OLED + 6 组强调色双向同步 + 字号 + 减弱动效）────

@ComponentV2
export struct AppearanceSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();
  private readonly fontLabels: Array<string> = ['紧凑', '标准', '适中', '偏大', '特大'];
  private readonly themeModeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '跟随系统' },
    { text: '浅色' },
    { text: '深色' }
  ]);
  private readonly themeModeValues: Array<string> = ['auto', 'light', 'dark'];
  private readonly hdsTierItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '低 · 流畅' },
    { text: '中 · 轻柔' },
    { text: '高 · 精美' }
  ]);
  private readonly hdsTierValues: Array<string> = ['low', 'medium', 'high'];

  private resolveThemeModeIndex(): number {
    const idx: number = this.themeModeValues.indexOf(this.session.themeModeOverride);
    return idx >= 0 ? idx : 0;
  }

  private resolveHdsTierIndex(): number {
    const idx: number = this.hdsTierValues.indexOf(this.session.hdsMaterialTier);
    return idx >= 0 ? idx : 2;
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.LG }) {
        // Theme mode selector (native TabSegmentButtonV2)
        Column({ space: NuonuoSpace.MD }) {
          Text('明暗外观')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          TabSegmentButtonV2({
            items: this.themeModeItems,
            selectedIndex: this.resolveThemeModeIndex(),
            $selectedIndex: (idx: number) => {
              const nextMode: string = this.themeModeValues[idx] ?? 'auto';
              if (nextMode !== this.session.themeModeOverride) {
                NuonuoMotion.haptic('soft', this.session.reduceMotion);
                this.session.setThemeMode(nextMode, true).catch(() => {});
              }
            },
            itemFontColor: safeColorMetrics(this.theme.textSecondary),
            itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
            itemFontWeight: FontWeight.Normal,
            itemSelectedFontWeight: FontWeight.Medium,
            buttonBackgroundColor: safeColorMetrics(this.theme.segmentTrack),
            itemSelectedBackgroundColor: safeColorMetrics(this.theme.segmentSelected),
            buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
            itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
            buttonMinHeight: LengthMetrics.vp(40),
            itemMinHeight: LengthMetrics.vp(34),
            backgroundSystemMaterial: uiMaterial.Material.empty
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // 6 WCAG AA Accent Presets (synced with /v1/settings/client-prefs)
        Column({ space: NuonuoSpace.MD }) {
          Text('强调色')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(ACCENT_PRESETS, (preset: AccentPresetSpec) => {
              Button({ type: ButtonType.Capsule, stateEffect: true }) {
                Row({ space: 8 }) {
                  Column()
                    .width(18)
                    .height(18)
                    .borderRadius(9)
                    .backgroundColor(this.theme.isDark ? preset.dark.brand : preset.light.brand)
                  Text(preset.label)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontWeight(this.session.activeAccent === preset.key ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.theme.textPrimary)
                  if (this.session.activeAccent === preset.key) {
                    LucideIcon({ name: 'check', iconSize: 13, tintColor: this.theme.textPrimary })
                  }
                }
                .padding({ left: 12, right: 14, top: 9, bottom: 9 })
              }
              .margin({ right: 8, bottom: 8 })
              .backgroundColor(this.session.activeAccent === preset.key ? this.theme.activeNeutralBg : this.theme.subtle)
              .border({
                width: this.session.activeAccent === preset.key ? 1.25 : 0.85,
                color: this.session.activeAccent === preset.key ? this.theme.borderStrong : this.theme.hairline
              })
              .onClick(() => {
                NuonuoMotion.haptic('soft', this.session.reduceMotion);
                this.session.setAccent(preset.key, true).catch(() => {});
              })
            }, (preset: AccentPresetSpec) => preset.key)
          }
          .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Native HDS Material Performance Tier (SMOOTH / GENTLE / EXQUISITE)
        Column({ space: NuonuoSpace.MD }) {
          Text('HDS 光感材质')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          TabSegmentButtonV2({
            items: this.hdsTierItems,
            selectedIndex: this.resolveHdsTierIndex(),
            $selectedIndex: (idx: number) => {
              const nextTier: string = this.hdsTierValues[idx] ?? 'high';
              if (nextTier !== this.session.hdsMaterialTier) {
                NuonuoMotion.haptic('soft', this.session.reduceMotion);
                this.session.setHdsMaterialTier(nextTier).catch(() => {});
              }
            },
            itemFontColor: safeColorMetrics(this.theme.textSecondary),
            itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
            itemFontWeight: FontWeight.Normal,
            itemSelectedFontWeight: FontWeight.Medium,
            buttonBackgroundColor: safeColorMetrics(this.theme.segmentTrack),
            itemSelectedBackgroundColor: safeColorMetrics(this.theme.segmentSelected),
            buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
            itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
            buttonMinHeight: LengthMetrics.vp(40),
            itemMinHeight: LengthMetrics.vp(34),
            backgroundSystemMaterial: uiMaterial.Material.empty
          })

          Text('调用系统原生 HDS 材质档位（SMOOTH / GENTLE / EXQUISITE），默认启用最高精美档位')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12))
            .fontColor(this.theme.textTertiary)
            .lineHeight(18)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Font scale & reduce motion
        Column({ space: NuonuoSpace.BASE }) {
          Row() {
            Text('阅读字号')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
            Blank()
            Text(this.fontLabels[this.session.fontScaleStep] ?? '标准')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
          }
          .width('100%')

          Slider({
            value: this.session.fontScaleStep,
            min: 0,
            max: 4,
            step: 1
          })
            .selectedColor(this.theme.brand)
            .trackColor(this.theme.controlTrack)
            .onChange((val: number) => {
              this.session.setFontScaleStep(Math.round(val), true).catch(() => {});
            })

          Row() {
            Text('减弱动效')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: this.session.reduceMotion })
              .selectedColor(this.theme.brand)
              .onChange((isOn: boolean) => {
                this.session.setReduceMotion(isOn, true).catch(() => {});
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '外观' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 2. 通知 ──

@ComponentV2
export struct NotificationsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private systemNotifySummary: string = '';
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshNotifySettings().catch(() => {});
    }
  }

  private async openHarmonyNotificationSheet(): Promise<void> {
    try {
      const abilityCtx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result: notificationManager.NotificationSetting =
        await notificationManager.openNotificationSettingsWithResult(abilityCtx);
      const soundLabel: string = result.soundEnabled ? '响铃开' : '静音';
      const vibLabel: string = result.vibrationEnabled ? '振动开' : '振动关';
      this.systemNotifySummary = `${soundLabel} · ${vibLabel}`;
      this.session.showSnack(`系统通知：${this.systemNotifySummary}`, 'success');
    } catch (err) {
      this.session.showSnack('无法打开系统通知设置', 'warning');
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        // System Notification Settings (clean secondary action row)
        Row({ space: NuonuoSpace.MD }) {
          LucideIcon({ name: 'bell', iconSize: 19, tintColor: this.theme.textSecondary })
          Column({ space: 2 }) {
            Text('系统通知')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
            if (this.systemNotifySummary.length > 0) {
              Text(this.systemNotifySummary)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Button('前往系统设置')
            .type(ButtonType.Capsule)
            .height(36)
            .padding({ left: 16, right: 16 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.subtle)
            .border({ width: 0.85, color: this.theme.hairline })
            .onClick(() => {
              this.openHarmonyNotificationSheet();
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Gmail follow-up trial / kill switch (owner-admin + `ticket.followup` capability only)
        FollowupSettingsCard()

        // Local Night Quiet Guard
        Row({ space: NuonuoSpace.MD }) {
          Column({ space: 2 }) {
            Text('夜间静守')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
            Text(`${this.session.quietGuardFrom} – ${this.session.quietGuardTo}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Toggle({ type: ToggleType.Switch, isOn: this.session.quietGuardEnabled })
            .selectedColor(this.theme.brand)
            .onChange((isOn: boolean) => {
              this.session.setQuietGuard(isOn).catch(() => {});
            })
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Server notification channels
        if (this.companion.notifySettings !== null) {
          Column({ space: 12 }) {
            Text('提醒类别')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            Row() {
              Text('新消息')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.companion.notifySettings.message })
                .selectedColor(this.theme.brand)
                .onChange((v: boolean) => {
                  this.companion.saveNotifySettings({ message: v }).catch(() => {});
                })
            }
            .width('100%')

            Row() {
              Text('动态简报')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.companion.notifySettings.feed })
                .selectedColor(this.theme.brand)
                .onChange((v: boolean) => {
                  this.companion.saveNotifySettings({ feed: v }).catch(() => {});
                })
            }
            .width('100%')

            Row() {
              Text('点子')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.companion.notifySettings.ideas })
                .selectedColor(this.theme.brand)
                .onChange((v: boolean) => {
                  this.companion.saveNotifySettings({ ideas: v }).catch(() => {});
                })
            }
            .width('100%')

            Row() {
              Blank()
              Button('测试通知')
                .type(ButtonType.Capsule)
                .height(36)
                .padding({ left: 16, right: 16 })
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.subtle)
                .border({ width: 0.85, color: this.theme.hairline })
                .onClick(() => {
                  this.companion.sendTestNotification().then(() => {
                    this.session.showSnack('已发送测试通知', 'success');
                  }).catch(() => {
                    this.session.showSnack('发送测试通知失败', 'warning');
                  });
                })
            }
            .width('100%')
            .padding({ top: 4 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '通知' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 3. 权限与安全执行（高危审批 + 常驻授权撤销 + 审查/沙箱策略）────────────────

@ComponentV2
export struct PermissionsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.approvals.refreshApprovals().catch(() => {});
      this.approvals.refreshGrants().catch(() => {});
      this.companion.refreshSecuritySettings().catch(() => {});
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        // Pending high-risk approvals via physically isolated hardcoded PaymentTicketCard
        if (this.approvals.approvals.length > 0) {
          Text(`待处理高危审批 (${this.approvals.approvals.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.danger)

          ForEach(this.approvals.approvals, (item: ApprovalItem) => {
            PaymentTicketCard({
              approval: item,
              isAdmin: this.session.isAdmin(),
              submitting: this.approvals.submittingId === item.id,
              onDecision: (approve: boolean, scope?: string) => {
                this.approvals.submitDecision(item.id, approve, scope, this.session.isAdmin()).then(() => {
                  this.session.showSnack(approve ? '已批准' : '已拒绝', approve ? 'success' : 'neutral');
                }).catch(() => {});
              }
            })
          }, (item: ApprovalItem) => item.id)
        }

        // Active standing grants
        Column({ space: 10 }) {
          Text(`已放行常驻授权 (${this.approvals.grants.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)

          if (this.approvals.grants.length === 0) {
            Text('暂无常驻授权')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
          } else {
            ForEach(this.approvals.grants, (grant: GrantItem) => {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(grant.title || grant.label)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                  Text(grant.standing ? '持久放行' : '本任务有效')
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(11.5))
                    .fontColor(this.theme.textTertiary)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('撤销')
                  .type(ButtonType.Capsule)
                  .height(32)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.danger)
                  .backgroundColor(this.theme.dangerSoft)
                  .border({ width: 0.75, color: this.theme.dangerBorder })
                  .onClick(() => {
                    this.approvals.revokeGrant(grant.id).then(() => {
                      this.session.showSnack('已撤销该放行授权', 'neutral');
                    }).catch(() => {});
                  })
              }
              .width('100%')
              .padding(10)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
            }, (grant: GrantItem) => grant.id)
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Review & Sandbox overview
        if (this.companion.reviewSettings !== null) {
          Column({ space: 8 }) {
            Text('执行策略')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            Text(`对外发送：${this.companion.reviewSettings.external} · 删除修改：${this.companion.reviewSettings.destructive} · 审核：${this.companion.reviewSettings.mode}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)

            if (this.companion.executionSettings !== null) {
              Text(`最大并发：${this.companion.executionSettings.maxWorkers} · 隔离：${this.companion.executionSettings.sandbox.mode}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '权限与安全' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 4. 设备与会话管理 ──────────────────────────────────────────────────────────

@ComponentV2
export struct DevicesSessionsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshDevicesAndSessions().catch(() => {});
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        if (!this.session.authenticated && this.companion.devices.length === 0 && this.companion.sessions.length === 0) {
          SettingsEmptyNoticeCard({
            icon: 'smartphone',
            title: '未连接到服务端',
            detail: '请先在「服务连接」完成配对，以查看并管理已配对设备与活跃会话'
          })
        } else {
          Text(`已配对设备 (${this.companion.devices.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)

          ForEach(this.companion.devices, (dev: DeviceSummary) => {
            Row({ space: 10 }) {
              LucideIcon({ name: 'smartphone', iconSize: 18, tintColor: this.theme.textSecondary })
              Column({ space: 2 }) {
                Text(dev.name)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(`${dev.platform ?? dev.kind} · 权限 ${dev.scopes.join(', ')}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (this.session.isAdmin() && dev.id !== this.session.hello?.device.id) {
                Button('吊销')
                  .type(ButtonType.Capsule)
                  .height(32)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.danger)
                  .backgroundColor(this.theme.dangerSoft)
                  .border({ width: 0.75, color: this.theme.dangerBorder })
                  .onClick(() => {
                    this.companion.revokeDevice(dev.id).then(() => {
                      this.session.showSnack(`已吊销设备 ${dev.name}`, 'neutral');
                    }).catch(() => {});
                  })
              }
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (dev: DeviceSummary) => dev.id)

          Text(`活跃会话 (${this.companion.sessions.length})`)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ top: 8 })

          ForEach(this.companion.sessions, (sess: SessionSummary) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(sess.id === this.session.hello?.sessionId ? '当前本机会话' : (sess.ip || sess.deviceId))
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(sess.createdAt ? `创建于 ${FormatUtil.relativeTime(sess.createdAt)}` : '活跃中')
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              if (this.session.isAdmin() && sess.id !== this.session.hello?.sessionId) {
                Button('踢下线')
                  .type(ButtonType.Capsule)
                  .height(32)
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.danger)
                  .backgroundColor(this.theme.dangerSoft)
                  .border({ width: 0.75, color: this.theme.dangerBorder })
                  .onClick(() => {
                    this.companion.revokeSession(sess.id).catch(() => {});
                  })
              }
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (sess: SessionSummary) => sess.id)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '设备与会话' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 5. 服务端高级配置：12 层模型路由 ───────────────────────────────────────────

@ComponentV2
export struct ModelRoutingPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshModelsAndUsage().catch(() => {});
    }
  }

  private resolveModelLabel(roleId: string): string {
    if (this.companion.rolesResponse === null) {
      return '默认继承';
    }
    const resolved = this.companion.rolesResponse.resolved[roleId];
    if (resolved !== undefined && resolved !== null) {
      return `${resolved.model.providerId} / ${resolved.model.model}`;
    }
    return '未配置';
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: 10 }) {
        if (this.companion.catalogRoles.length === 0) {
          SettingsEmptyNoticeCard({
            icon: 'sliders',
            title: this.session.authenticated ? '暂无模型路由配置' : '未连接到服务端',
            detail: this.session.authenticated
              ? '服务端尚未返回 12 层角色模型映射'
              : '请先在「服务连接」完成配对，以查看 12 层角色模型路由'
          })
        } else {
          ForEach(this.companion.catalogRoles, (role: RoleSpec) => {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(role.label || role.id)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .layoutWeight(1)
                Text(this.resolveModelLabel(role.id))
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
              .width('100%')

              Text(role.duty)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (role: RoleSpec) => role.id)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '模型路由' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 6. 服务端高级配置：供应商与用量账本 ────────────────────────────────────────

@ComponentV2
export struct ProvidersUsagePage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshModelsAndUsage(30).catch(() => {});
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        if (!this.session.authenticated && this.companion.providers.length === 0 && this.companion.usageRows.length === 0) {
          SettingsEmptyNoticeCard({
            icon: 'server',
            title: '未连接到服务端',
            detail: '请先在「服务连接」完成配对，以查看模型供应商状态与近 30 天用量账本'
          })
        } else {
          Text(`已接入供应商 (${this.companion.providers.length})`)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)

          ForEach(this.companion.providers, (p: ProviderItem) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(p.name)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(`${p.kind}${p.keyHint ? ` · ${p.keyHint}` : ''}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(p.hasKey ? '已就绪' : '缺 Key')
                .fontSize(this.theme.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(p.hasKey ? this.theme.success : this.theme.warning)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(p.hasKey ? this.theme.successSoft : this.theme.warningSoft)
                .borderRadius(NuonuoRadius.PILL)
                .border({ width: 0.75, color: p.hasKey ? this.theme.successBorder : this.theme.warningBorder })
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (p: ProviderItem) => p.id)

          Text(`近 30 天用量账本 (${this.companion.usageRows.length})`)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ top: 8 })

          ForEach(this.companion.usageRows, (row: UsageRow, idx: number) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(`${row.role} · ${row.model}`)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(`${row.calls} 次调用 · 输入 ${FormatUtil.formatTokens(row.inputTokens)} / 输出 ${FormatUtil.formatTokens(row.outputTokens)}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
                  .fontFeature(NuonuoFont.TABULAR_NUMS)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text(FormatUtil.usdLabel(row.costUsd))
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (row: UsageRow, idx: number) => `${idx}_${row.role}_${row.model}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '供应商与用量' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 7. 服务端高级配置：渠道来源与例行任务 ──────────────────────────────────────

@ComponentV2
export struct SourcesRoutinesPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshSourcesAndRoutines().catch(() => {});
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        if (!this.session.authenticated && this.companion.sources.length === 0 && this.companion.routines.length === 0) {
          SettingsEmptyNoticeCard({
            icon: 'activity',
            title: '未连接到服务端',
            detail: '请先在「服务连接」完成配对，以查看渠道来源与定时例行任务'
          })
        } else {
          Text(`渠道来源 (${this.companion.sources.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)

          ForEach(this.companion.sources, (src: SourceInfo) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(src.title || src.id)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(`${src.health.status}${src.health.detail ? ` · ${src.health.detail}` : ''}`)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Button('立即拉取')
                .type(ButtonType.Capsule)
                .height(32)
                .padding({ left: 12, right: 12 })
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
                .backgroundColor(this.theme.subtle)
                .border({ width: 0.85, color: this.theme.hairline })
                .onClick(() => {
                  this.companion.pollSourceNow(src.id).then(() => {
                    this.session.showSnack(`已触发 ${src.title} 同步`, 'success');
                  }).catch(() => {});
                })
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (src: SourceInfo) => src.id)

          Text(`例行任务 (${this.companion.routines.length})`)
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ top: 8 })

          ForEach(this.companion.routines, (rt: RoutineItem) => {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(rt.name)
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                  Text(FormatUtil.humanizeSchedule(rt.schedule, rt.next))
                    .fontFamily(NuonuoFont.SANS)
                    .fontSize(this.theme.fs(11.5))
                    .fontColor(this.theme.textSecondary)
                    .fontFeature(NuonuoFont.TABULAR_NUMS)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Toggle({ type: ToggleType.Switch, isOn: rt.enabled })
                  .selectedColor(this.theme.brand)
                  .onChange((isOn: boolean) => {
                    this.companion.toggleRoutine(rt.id, isOn).catch(() => {});
                  })
              }
              .width('100%')

              Row() {
                Blank()
                Button('立即运行一次')
                  .type(ButtonType.Capsule)
                  .height(30)
                  .padding({ left: 12, right: 12 })
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(12))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .backgroundColor(this.theme.subtle)
                  .border({ width: 0.85, color: this.theme.hairline })
                  .onClick(() => {
                    this.companion.runRoutineNow(rt.id).then(() => {
                      this.session.showSnack(`已触发「${rt.name}」`, 'success');
                    }).catch(() => {});
                  })
              }
              .width('100%')
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (rt: RoutineItem) => `${rt.id}_${rt.enabled}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '来源与定时任务' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 8. 服务端高级配置：技能与插件 ──────────────────────────────────────────────

@ComponentV2
export struct SkillsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshSkills().catch(() => {});
    }
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: 10 }) {
        if (this.companion.skills.length === 0) {
          SettingsEmptyNoticeCard({
            icon: 'sparkles',
            title: this.session.authenticated ? '暂无自定义技能' : '未连接到服务端',
            detail: this.session.authenticated
              ? '服务端尚未配置自定义技能与插件'
              : '请先在「服务连接」完成配对，以查看并管理技能与插件'
          })
        } else {
          ForEach(this.companion.skills, (skill: SkillItem) => {
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text(skill.name)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(skill.when)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Toggle({ type: ToggleType.Switch, isOn: skill.enabled })
                .selectedColor(this.theme.brand)
                .onChange((isOn: boolean) => {
                  this.companion.patchSkill(skill.id, { enabled: isOn }).catch(() => {});
                })
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.card)
            .borderRadius(NuonuoRadius.MD)
            .border({ width: 0.65, color: this.theme.hairline })
          }, (skill: SkillItem) => `${skill.id}_${skill.enabled}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '技能与插件' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}

// ── 9. 服务端高级配置：主动性策略 ──────────────────────────────────────────────

@ComponentV2
export struct ProactiveSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param embedded: boolean = false;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  private readonly scroller: Scroller = new Scroller();
  private readonly proactiveModeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '关闭' },
    { text: '仅观察记录' },
    { text: '自动响应' }
  ]);
  private readonly proactiveModeValues: Array<string> = ['off', 'observe', 'auto'];

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshProactiveSettings().catch(() => {});
    }
  }

  private resolveProactiveModeIndex(): number {
    const mode: string = this.companion.proactiveSettings?.mode ?? 'off';
    const idx: number = this.proactiveModeValues.indexOf(mode);
    return idx >= 0 ? idx : 0;
  }

  private updateMode(nextMode: string): void {
    const cur = this.companion.proactiveSettings;
    if (cur === null) {
      return;
    }
    this.companion.saveProactiveSettings({
      mode: nextMode,
      strategy: cur.strategy,
      sources: cur.sources,
      ignoreActors: cur.ignoreActors,
      budget: cur.budget,
      version: cur.version
    }).then(() => {
      this.session.showSnack('主动性策略已更新', 'success');
    }).catch(() => {});
  }

  @Builder
  private renderBody() {
    Scroll(this.scroller) {
      Column({ space: NuonuoSpace.MD }) {
        if (this.companion.proactiveSettings !== null) {
          Column({ space: NuonuoSpace.MD }) {
            Text('主动介入档位')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            TabSegmentButtonV2({
              items: this.proactiveModeItems,
              selectedIndex: this.resolveProactiveModeIndex(),
              $selectedIndex: (idx: number) => {
                const nextMode: string = this.proactiveModeValues[idx] ?? 'off';
                if (nextMode !== this.companion.proactiveSettings?.mode) {
                  NuonuoMotion.haptic('soft', this.session.reduceMotion);
                  this.updateMode(nextMode);
                }
              },
              itemFontColor: safeColorMetrics(this.theme.textSecondary),
              itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
              itemFontWeight: FontWeight.Normal,
              itemSelectedFontWeight: FontWeight.Medium,
              buttonBackgroundColor: safeColorMetrics(this.theme.segmentTrack),
              itemSelectedBackgroundColor: safeColorMetrics(this.theme.segmentSelected),
              buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
              itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
              buttonMinHeight: LengthMetrics.vp(40),
              itemMinHeight: LengthMetrics.vp(34),
              backgroundSystemMaterial: uiMaterial.Material.empty
            })

            Text(`每日并发上限 ${this.companion.proactiveSettings.budget.concurrent} · 每日次数上限 ${this.companion.proactiveSettings.budget.daily}`)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
              .fontFeature(NuonuoFont.TABULAR_NUMS)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        } else {
          SettingsEmptyNoticeCard({
            icon: 'sparkles',
            title: this.session.authenticated ? '暂未加载到主动策略' : '未连接到服务端',
            detail: this.session.authenticated
              ? '请稍后下拉或重新打开以同步服务端主动介入策略'
              : '请先在「服务连接」完成配对，以查看并调整主动介入档位'
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .constraintSize({ maxWidth: 680 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(this.theme.canvas)
  }

  build() {
    if (this.embedded) {
      this.renderBody();
    } else {
      HdsNavDestination() {
        this.renderBody();
      }
      .bindToScrollable([this.scroller])
      .titleBar({
        avoidLayoutSafeArea: true,
        content: { title: { mainTitle: '主动策略' } },
        style: buildHdsTitleBarStyle(this.theme)
      })
      .backgroundColor(this.theme.canvas)
      .onDisAppear(() => {
        AppRouter.get().syncState();
      })
    }
  }
}
