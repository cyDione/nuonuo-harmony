import { TextModifier } from '@kit.ArkUI';
import {
  HdsListItemCard,
  HdsNavDestination,
  PrefixCustomBuilder,
  ScrollEffectType,
  SuffixArrow,
  SuffixTextAndArrow,
  hdsMaterial
} from '@kit.UIDesignKit';
import { SecondaryRoutes, ServerProfile } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale
} from '../../shared/theme/NuonuoTheme';

/**
 * Two-tier Settings Hub pushed from top-right HdsNavigation titleBar menu.
 * Built 100% on native HdsListItemCard (zero hand-rolled Row+Divider lists):
 * - Tier 1: 5 mobile-frequent settings (Connection/Multi-server, Appearance, Notifications, Permissions, Devices/Sessions)
 * - Tier 2: Collapsible "服务端高级配置" (collapsed by default to keep mobile clean)
 * - Deep opt-in toggle: Local Visual Preview Mode (strictly default false).
 */
@ComponentV2
export struct SettingsHubPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private advancedExpanded: boolean = false;
  private readonly router: AppRouter = AppRouter.get();
  private readonly scroller: Scroller = new Scroller();

  private resolveThemeSummary(): string {
    if (this.session.themeModeOverride === 'dark') {
      return 'Grok OLED 深色';
    }
    if (this.session.themeModeOverride === 'light') {
      return '清透瓷白';
    }
    return '跟随系统';
  }

  private resolveServerSummary(): string {
    const active: ServerProfile | null = this.session.getActiveServer();
    if (active === null) {
      return '未配对';
    }
    return this.session.online ? `${active.name} · 在线` : `${active.name} · 离线`;
  }

  @Builder
  private renderPrefixIcon(iconName: string, tint?: string) {
    Stack({ alignContent: Alignment.Center }) {
      LucideIcon({
        name: iconName,
        iconSize: 17,
        tintColor: tint && tint.length > 0 ? tint : this.theme.brand
      })
    }
    .width(34)
    .height(34)
    .borderRadius(10)
    .backgroundColor(this.theme.subtle)
  }

  @Builder
  private renderSectionHeader(label: string) {
    Text(label)
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.theme.textTertiary)
      .padding({ left: 6, top: 6 })
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          // Tier 1: Mobile-frequent 5 core items
          this.renderSectionHeader('常用设置');

          Column({ space: 8 }) {
            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderPrefixIcon('server', this.session.online ? this.theme.success : this.theme.brand);
              }),
              textItem: {
                primaryText: {
                  text: '连接与多服务端',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: this.resolveServerSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: this.session.servers.length > 1 ? `${this.session.servers.length} 台` : '配对',
                  modifier: new TextModifier().fontColor(this.theme.textTertiary)
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.router.openConnectServer('连接与多服务端');
              }
            })

            // Inline quick multi-server switcher when >= 2 servers saved
            if (this.session.servers.length > 1) {
              Row({ space: 8 }) {
                ForEach(this.session.servers, (srv: ServerProfile) => {
                  Text(srv.name || srv.hostLabel)
                    .fontSize(this.theme.fs(12))
                    .fontColor(srv.id === this.session.activeServerId ? this.theme.onBrand : this.theme.textSecondary)
                    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                    .backgroundColor(srv.id === this.session.activeServerId ? this.theme.brand : this.theme.subtle)
                    .borderRadius(NuonuoRadius.PILL)
                    .onClick(() => {
                      if (srv.id !== this.session.activeServerId) {
                        StoreHub.get().switchServer(srv.id).then((ok: boolean) => {
                          this.session.showSnack(ok ? `已切换至 ${srv.name}` : '切换服务器需要重新配对', ok ? 'success' : 'warning');
                        }).catch(() => {});
                      }
                    })
                }, (srv: ServerProfile) => srv.id)
              }
              .width('100%')
              .padding({ left: 4, right: 4 })
            }

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderPrefixIcon('palette');
              }),
              textItem: {
                primaryText: {
                  text: '外观与交互',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: '清透瓷白 / Grok OLED 夜间静守 · 6 组强调色 · 字号与减弱动效',
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: this.resolveThemeSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary)
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.router.push(SecondaryRoutes.APPEARANCE, { conversationId: '', title: '外观与交互' });
              }
            })

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderPrefixIcon('bell');
              }),
              textItem: {
                primaryText: {
                  text: '通知与静守',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: '鸿蒙系统通知半模态 · 夜间静守时段 · 测试通知',
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.router.push(SecondaryRoutes.NOTIFICATIONS, { conversationId: '', title: '通知与静守' });
              }
            })

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderPrefixIcon('shield', this.approvals.pendingCount > 0 ? this.theme.danger : this.theme.brand);
              }),
              textItem: {
                primaryText: {
                  text: '权限与安全执行',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: '高危审批、常驻授权撤销、审查策略与容器沙箱',
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: this.approvals.pendingCount > 0 ? `${this.approvals.pendingCount} 待审` : '安全',
                  modifier: new TextModifier().fontColor(
                    this.approvals.pendingCount > 0 ? this.theme.danger : this.theme.textTertiary
                  )
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.router.push(SecondaryRoutes.PERMISSIONS, { conversationId: '', title: '权限与安全执行' });
              }
            })

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderPrefixIcon('smartphone');
              }),
              textItem: {
                primaryText: {
                  text: '设备与会话管理',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary)
                },
                secondaryText: {
                  text: '查看已配对设备与活跃会话，支持一键踢下线',
                  modifier: new TextModifier().fontColor(this.theme.textSecondary)
                }
              },
              suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.theme.card,
              cardBorderRadius: NuonuoRadius.MD,
              onClick: () => {
                this.router.push(SecondaryRoutes.DEVICES_SESSIONS, { conversationId: '', title: '设备与会话管理' });
              }
            })
          }
          .width('100%')

          // Tier 2: Collapsible Server Advanced Settings (collapsed by default)
          Row({ space: NuonuoSpace.SM }) {
            Text('服务端高级配置')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textTertiary)
            Blank()
            Row({ space: 4 }) {
              Text(this.advancedExpanded ? '收起' : '展开 5 项')
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textSecondary)
              LucideIcon({
                name: this.advancedExpanded ? 'chevron_down' : 'chevron_right',
                iconSize: 15,
                tintColor: this.theme.textSecondary
              })
            }
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
          }
          .width('100%')
          .padding({ left: 6, right: 2, top: 10 })
          .onClick(() => {
            this.advancedExpanded = !this.advancedExpanded;
          })

          if (this.advancedExpanded) {
            Column({ space: 8 }) {
              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderPrefixIcon('sliders');
                }),
                textItem: {
                  primaryText: {
                    text: '12 层模型路由',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: '查看各角色当前路由模型与推理档位',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                onClick: () => {
                  this.router.push(SecondaryRoutes.MODEL_ROUTING, { conversationId: '', title: '12 层模型路由' });
                }
              })

              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderPrefixIcon('table');
                }),
                textItem: {
                  primaryText: {
                    text: '模型供应商与用量账本',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: '供应商 Key 状态与近 30 天 Token / 费用账单',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROVIDERS, { conversationId: '', title: '供应商与用量账本' });
                }
              })

              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderPrefixIcon('globe');
                }),
                textItem: {
                  primaryText: {
                    text: '渠道来源与例行任务',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: '外部消息来源健康状态与定时任务启停',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SOURCES_ROUTINES, { conversationId: '', title: '来源与例行任务' });
                }
              })

              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderPrefixIcon('sparkles');
                }),
                textItem: {
                  primaryText: {
                    text: '技能与插件',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: '启停已安装的技能工作流与插件能力',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SKILLS, { conversationId: '', title: '技能与插件' });
                }
              })

              HdsListItemCard({
                prefixItem: new PrefixCustomBuilder(() => {
                  this.renderPrefixIcon('activity');
                }),
                textItem: {
                  primaryText: {
                    text: '主动性策略',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary)
                  },
                  secondaryText: {
                    text: '控制糯糯何时主动介入外部事件与每日预算',
                    modifier: new TextModifier().fontColor(this.theme.textSecondary)
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: this.theme.card,
                cardBorderRadius: NuonuoRadius.MD,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROACTIVE, { conversationId: '', title: '主动性策略' });
                }
              })
            }
            .width('100%')
          }

          // Deep opt-in preview switch + Sign out
          this.renderSectionHeader('开发与会话');

          Row({ space: NuonuoSpace.MD }) {
            Column({ space: 2 }) {
              Text('本地视觉预览模式')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Text('默认关闭；仅在无服务端联调界面布局时启用')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)

            Toggle({ type: ToggleType.Switch, isOn: this.session.localPreviewMode })
              .selectedColor(this.theme.brand)
              .onChange((isOn: boolean) => {
                this.session.setLocalPreviewMode(isOn).then(() => {
                  if (!isOn && !this.session.authenticated) {
                    this.router.clear(false);
                  }
                }).catch(() => {});
              })
          }
          .width('100%')
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.MD)
          .border({ width: 0.65, color: this.theme.hairline })

          if (this.session.authenticated) {
            Button('断开当前服务端并退出登录')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(NuonuoSpace.TOUCH_MIN)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.danger)
              .backgroundColor(this.theme.dangerSoft)
              .onClick(() => {
                StoreHub.get().disconnectCurrentServer(false).then(() => {
                  this.router.clear(false);
                  this.session.showSnack('已安全退出当前会话', 'neutral');
                }).catch(() => {});
              })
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
      content: { title: { mainTitle: '设置' } },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      }
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      this.router.syncState();
    })
  }
}
