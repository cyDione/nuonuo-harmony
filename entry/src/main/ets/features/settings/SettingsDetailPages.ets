import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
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
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  ACCENT_PRESETS,
  AccentPresetSpec,
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';
import { FormatUtil } from '../../shared/utils/FormatUtil';

// ── 1. 外观与交互（清透瓷白 / Grok OLED + 6 组强调色双向同步 + 字号 + 减弱动效）────

@ComponentV2
export struct AppearanceSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  private readonly scroller: Scroller = new Scroller();
  private readonly fontLabels: Array<string> = ['紧凑', '标准', '适中', '偏大', '特大'];

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.LG }) {
          // Theme mode selector
          Column({ space: NuonuoSpace.MD }) {
            Text('明暗外观')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            Row({ space: 8 }) {
              ForEach(['auto', 'light', 'dark'], (mode: string) => {
                Button(mode === 'auto' ? '跟随系统' : (mode === 'light' ? '清透瓷白' : 'Grok OLED 黑'))
                  .type(ButtonType.Capsule)
                  .height(42)
                  .layoutWeight(1)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.session.themeModeOverride === mode ? this.theme.onBrand : this.theme.textSecondary)
                  .backgroundColor(this.session.themeModeOverride === mode ? this.theme.brand : this.theme.subtle)
                  .onClick(() => {
                    this.session.setThemeMode(mode, true).catch(() => {});
                  })
              }, (mode: string) => mode)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // 6 WCAG AA Accent Presets (synced with /v1/settings/client-prefs)
          Column({ space: NuonuoSpace.MD }) {
            Text('强调色（跨端同步）')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
              ForEach(ACCENT_PRESETS, (preset: AccentPresetSpec) => {
                Row({ space: 8 }) {
                  Column()
                    .width(18)
                    .height(18)
                    .borderRadius(9)
                    .backgroundColor(this.theme.isDark ? preset.dark.brand : preset.light.brand)
                  Text(preset.label)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontWeight(this.session.activeAccent === preset.key ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.theme.textPrimary)
                }
                .padding({ left: 12, right: 14, top: 9, bottom: 9 })
                .margin({ right: 8, bottom: 8 })
                .backgroundColor(this.session.activeAccent === preset.key ? this.theme.brandSoft : this.theme.subtle)
                .borderRadius(NuonuoRadius.PILL)
                .border({
                  width: this.session.activeAccent === preset.key ? 1.25 : 0.65,
                  color: this.session.activeAccent === preset.key ? this.theme.brand : this.theme.hairline
                })
                .onClick(() => {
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

          // Font scale & reduce motion
          Column({ space: NuonuoSpace.BASE }) {
            Row() {
              Text('阅读字号')
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Blank()
              Text(this.fontLabels[this.session.fontScaleStep] ?? '标准')
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.brand)
            }
            .width('100%')

            Slider({
              value: this.session.fontScaleStep,
              min: 0,
              max: 4,
              step: 1
            })
              .selectedColor(this.theme.brand)
              .trackColor(this.theme.subtle)
              .onChange((val: number) => {
                this.session.setFontScaleStep(Math.round(val), true).catch(() => {});
              })

            Row() {
              Column({ space: 2 }) {
                Text('减弱动效')
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text('关闭糯糯呼吸放大与辅助过渡动画')
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '外观与交互' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 2. 通知与静守（接入 API 26 notificationManager.openNotificationSettingsWithResult）──

@ComponentV2
export struct NotificationsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private systemNotifySummary: string = '点击拉起鸿蒙系统通知半模态';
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
      this.systemNotifySummary = `系统设置已同步：${soundLabel} · ${vibLabel}`;
      this.session.showSnack(this.systemNotifySummary, 'success');
    } catch (err) {
      this.session.showSnack('无法拉起系统通知设置面板', 'warning');
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          // HarmonyOS API 26 Native Notification Settings Half-Sheet
          Column({ space: 10 }) {
            Row({ space: NuonuoSpace.MD }) {
              LucideIcon({ name: 'bell', iconSize: 20, tintColor: this.theme.brand })
              Column({ space: 2 }) {
                Text('系统通知权限与铃声')
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(this.systemNotifySummary)
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')

            Button('打开系统通知半模态')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(46)
              .fontColor(this.theme.onBrand)
              .backgroundColor(this.theme.brand)
              .onClick(() => {
                this.openHarmonyNotificationSheet();
              })
          }
          .width('100%')
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })

          // Local Night Quiet Guard
          Row({ space: NuonuoSpace.MD }) {
            Column({ space: 2 }) {
              Text('夜间静守（自动切 Grok OLED 纯黑）')
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Text(`${this.session.quietGuardFrom} – ${this.session.quietGuardTo} 期间自动静守降光`)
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
              Text('服务端提醒类别')
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)

              Row() {
                Text('聊天新消息提醒')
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
                Text('动态与每日简报提醒')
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
                Text('灵感点子提醒')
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

              Button('发送一条测试通知')
                .type(ButtonType.Capsule)
                .width('100%')
                .height(44)
                .fontColor(this.theme.brand)
                .backgroundColor(this.theme.brandSoft)
                .onClick(() => {
                  this.companion.sendTestNotification().then(() => {
                    this.session.showSnack('已触发服务端测试通知', 'success');
                  }).catch(() => {
                    this.session.showSnack('触发测试通知失败', 'warning');
                  });
                })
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '通知与静守' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 3. 权限与安全执行（高危审批 + 常驻授权撤销 + 审查/沙箱策略）────────────────

@ComponentV2
export struct PermissionsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.approvals.refreshApprovals().catch(() => {});
      this.approvals.refreshGrants().catch(() => {});
      this.companion.refreshSecuritySettings().catch(() => {});
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          // Pending high-risk approvals via physically isolated hardcoded PaymentTicketCard
          if (this.approvals.approvals.length > 0) {
            Text(`待处理高危审批 (${this.approvals.approvals.length})`)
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
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)

            if (this.approvals.grants.length === 0) {
              Text('当前没有任何常驻放行规则，所有高危操作都会先向你确认。')
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
            } else {
              ForEach(this.approvals.grants, (grant: GrantItem) => {
                Row({ space: 10 }) {
                  Column({ space: 2 }) {
                    Text(grant.title || grant.label)
                      .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.theme.textPrimary)
                    Text(grant.standing ? '持久放行' : '本任务有效')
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
              Text('安全门禁与沙箱策略')
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)

              Text(`对外发送：${this.companion.reviewSettings.external} · 不可逆删改：${this.companion.reviewSettings.destructive} · 审核模式：${this.companion.reviewSettings.mode}`)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)

              if (this.companion.executionSettings !== null) {
                Text(`最大并发 Worker：${this.companion.executionSettings.maxWorkers} · 沙箱隔离：${this.companion.executionSettings.sandbox.mode}`)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '权限与安全执行' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 4. 设备与会话管理 ──────────────────────────────────────────────────────────

@ComponentV2
export struct DevicesSessionsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshDevicesAndSessions().catch(() => {});
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          Text(`已配对设备 (${this.companion.devices.length})`)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)

          ForEach(this.companion.devices, (dev: DeviceSummary) => {
            Row({ space: 10 }) {
              LucideIcon({ name: 'smartphone', iconSize: 18, tintColor: this.theme.brand })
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '设备与会话管理' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 5. 服务端高级配置：12 层模型路由 ───────────────────────────────────────────

@ComponentV2
export struct ModelRoutingPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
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

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 10 }) {
          ForEach(this.companion.catalogRoles, (role: RoleSpec) => {
            Column({ space: 4 }) {
              Row({ space: 8 }) {
                Text(role.label || role.id)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .layoutWeight(1)
                Text(this.resolveModelLabel(role.id))
                  .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                  .fontColor(this.theme.brand)
              }
              .width('100%')

              Text(role.duty)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '12 层模型路由' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 6. 服务端高级配置：供应商与用量账本 ────────────────────────────────────────

@ComponentV2
export struct ProvidersUsagePage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshModelsAndUsage(30).catch(() => {});
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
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
                .fontColor(p.hasKey ? this.theme.success : this.theme.warning)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .backgroundColor(p.hasKey ? this.theme.successSoft : this.theme.warningSoft)
                .borderRadius(NuonuoRadius.PILL)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '供应商与用量账本' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 7. 服务端高级配置：渠道来源与例行任务 ──────────────────────────────────────

@ComponentV2
export struct SourcesRoutinesPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshSourcesAndRoutines().catch(() => {});
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          Text(`渠道来源 (${this.companion.sources.length})`)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)

          ForEach(this.companion.sources, (src: SourceInfo) => {
            Row({ space: 10 }) {
              Column({ space: 2 }) {
                Text(src.title || src.id)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                Text(`${src.health.status}${src.health.detail ? ` · ${src.health.detail}` : ''}`)
                  .fontSize(this.theme.fs(11.5))
                  .fontColor(this.theme.textSecondary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Button('立即拉取')
                .type(ButtonType.Capsule)
                .height(32)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.brand)
                .backgroundColor(this.theme.brandSoft)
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
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ top: 8 })

          ForEach(this.companion.routines, (rt: RoutineItem) => {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(rt.name)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                  Text(FormatUtil.humanizeSchedule(rt.schedule, rt.next))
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
                  .fontSize(this.theme.fs(12))
                  .fontColor(this.theme.brand)
                  .backgroundColor(this.theme.brandSoft)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '来源与例行任务' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 8. 服务端高级配置：技能与插件 ──────────────────────────────────────────────

@ComponentV2
export struct SkillsSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshSkills().catch(() => {});
    }
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 10 }) {
          if (this.companion.skills.length === 0) {
            Text('服务端尚未配置自定义技能。')
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textSecondary)
              .padding({ top: 48 })
          } else {
            ForEach(this.companion.skills, (skill: SkillItem) => {
              Row({ space: 10 }) {
                Column({ space: 3 }) {
                  Text(skill.name)
                    .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.textPrimary)
                  Text(skill.when)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '技能与插件' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}

// ── 9. 服务端高级配置：主动性策略 ──────────────────────────────────────────────

@ComponentV2
export struct ProactiveSettingsPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  private readonly scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.session.authenticated) {
      this.companion.refreshProactiveSettings().catch(() => {});
    }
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

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          if (this.companion.proactiveSettings !== null) {
            Column({ space: NuonuoSpace.MD }) {
              Text('主动介入档位')
                .fontFamily(NuonuoFont.SERIF)
                .fontSize(this.theme.fs(NuonuoTypeScale.CARD_SERIF))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)

              Row({ space: 8 }) {
                ForEach(['off', 'observe', 'auto'], (mode: string) => {
                  Button(mode === 'off' ? '关闭' : (mode === 'observe' ? '仅观察记录' : '自动响应'))
                    .type(ButtonType.Capsule)
                    .height(42)
                    .layoutWeight(1)
                    .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                    .fontColor(this.companion.proactiveSettings?.mode === mode ? this.theme.onBrand : this.theme.textSecondary)
                    .backgroundColor(this.companion.proactiveSettings?.mode === mode ? this.theme.brand : this.theme.subtle)
                    .onClick(() => {
                      this.updateMode(mode);
                    })
                }, (mode: string) => mode)
              }
              .width('100%')

              Text(`每日并发上限 ${this.companion.proactiveSettings.budget.concurrent} · 每日次数上限 ${this.companion.proactiveSettings.budget.daily}`)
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
      .scrollBar(BarState.Off)
      .backgroundColor(this.theme.canvas)
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      content: { title: { mainTitle: '主动性策略' } },
      style: {
        scrollEffectOpts: { enableScrollEffect: true, scrollEffectType: ScrollEffectType.GRADIENT_BLUR },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      AppRouter.get().syncState();
    })
  }
}
