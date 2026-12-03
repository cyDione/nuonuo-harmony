import { LengthMetrics, TextModifier } from '@kit.ArkUI';
import {
  DividerShowType,
  HdsListItemCard,
  HdsNavDestination,
  PrefixCustomBuilder,
  SuffixArrow,
  SuffixCustomBuilder,
  SuffixTextAndArrow
} from '@kit.UIDesignKit';
import { SecondaryRoutes, ServerProfile } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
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
  NuonuoTypeScale,
  findAccentPreset
} from '../../shared/theme/NuonuoTheme';

/**
 * Two-tier Settings Hub pushed from top-right HdsNavigation titleBar menu.
 * Aligned with Figma v27 07_Settings_Layered_HdsNavDestination:
 * - Tier 1: 5 mobile-frequent items unified inside ONE 20vp porcelain card with inset hairlines
 *   and bare 18vp monochrome Lucide icons (zero bulky gray icon boxes).
 * - Tier 2: Single expandable 20vp porcelain card ("服务端高级配置") with coral sliders anchor;
 *   expanding reveals clean text rows seamlessly inside the same card.
 * - Deep opt-in preview card with bare eye icon + subtle sign-out action.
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
    const accentLabel: string = findAccentPreset(this.theme.accentKey).label;
    if (this.session.themeModeOverride === 'dark') {
      return `夜间 OLED · ${accentLabel}`;
    }
    if (this.session.themeModeOverride === 'light') {
      return `瓷白日光 · ${accentLabel}`;
    }
    return `瓷白日光 / 夜间 OLED · ${accentLabel}`;
  }

  private resolveServerSummary(): string {
    const active: ServerProfile | null = this.session.getActiveServer();
    if (active === null) {
      return '未配对服务端';
    }
    const host: string = active.hostLabel || active.name;
    return this.session.online ? `${host} · 在线` : `${host} · 离线`;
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
  private renderExpandChevron() {
    LucideIcon({
      name: this.advancedExpanded ? 'chevron_down' : 'chevron_right',
      iconSize: 16,
      tintColor: this.theme.textTertiary
    })
  }

  @Builder
  private renderInsetDivider(leftInset: number = 50) {
    Row()
      .width('100%')
      .height(0.65)
      .backgroundColor(this.theme.hairline)
      .margin({ left: leftInset, right: 16 })
  }

  @Builder
  private renderSectionHeader(label: string) {
    Text(label)
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
      .fontWeight(FontWeight.Medium)
      .fontColor(this.theme.textTertiary)
      .width('100%')
      .textAlign(TextAlign.Start)
      .padding({ left: 4, top: 4, bottom: 2 })
  }

  @Builder
  private renderSettingsTitleStack() {
    Row() {
      Text('设置')
        .fontFamily(NuonuoFont.SERIF)
        .fontSize(this.theme.fs(22))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.textPrimary)
    }
    .width('100%')
    .height(56)
    .padding({ left: 68, right: 16 })
    .justifyContent(FlexAlign.Start)
    .alignItems(VerticalAlign.Center)
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: NuonuoSpace.MD }) {
          // Tier 1: Mobile-frequent 5 core items unified inside ONE porcelain card
          this.renderSectionHeader('常用设置');

          Column() {
            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('server');
              }),
              textItem: {
                primaryText: {
                  text: '连接服务与多服切换',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: this.resolveServerSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: this.session.online ? '在线' : (this.session.servers.length > 0 ? '离线' : '配对'),
                  modifier: new TextModifier()
                    .fontColor(this.session.online ? this.theme.success : this.theme.textTertiary)
                    .fontSize(this.theme.fs(12.5))
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.router.openConnectServer('连接与多服务端');
              }
            })

            this.renderInsetDivider(50);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('palette');
              }),
              textItem: {
                primaryText: {
                  text: '外观与交互',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: this.resolveThemeSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.router.push(SecondaryRoutes.APPEARANCE, { conversationId: '', title: '外观与交互' });
              }
            })

            this.renderInsetDivider(50);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('bell');
              }),
              textItem: {
                primaryText: {
                  text: '通知与静守',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: '系统通知半模态 · 夜间静守时段',
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.router.push(SecondaryRoutes.NOTIFICATIONS, { conversationId: '', title: '通知与静守' });
              }
            })

            this.renderInsetDivider(50);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('shield', this.approvals.pendingCount > 0 ? this.theme.danger : this.theme.textSecondary);
              }),
              textItem: {
                primaryText: {
                  text: '权限与安全执行',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: '高危审批边界 · 执行隔离',
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: this.approvals.pendingCount > 0
                ? new SuffixTextAndArrow(
                  {
                    text: `${this.approvals.pendingCount} 待审`,
                    modifier: new TextModifier().fontColor(this.theme.danger).fontSize(this.theme.fs(12.5))
                  },
                  { color: this.theme.textTertiary }
                )
                : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.router.push(SecondaryRoutes.PERMISSIONS, { conversationId: '', title: '权限与安全执行' });
              }
            })

            this.renderInsetDivider(50);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('smartphone');
              }),
              textItem: {
                primaryText: {
                  text: '设备与会话管理',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: 'AssetStoreKit 硬件加密',
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: this.session.servers.length > 0
                ? new SuffixTextAndArrow(
                  {
                    text: `${this.session.servers.length} 台`,
                    modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12.5))
                  },
                  { color: this.theme.textTertiary }
                )
                : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.router.push(SecondaryRoutes.DEVICES_SESSIONS, { conversationId: '', title: '设备与会话管理' });
              }
            })
          }
          .width('100%')
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)

          // Inline quick multi-server switcher when >= 2 servers saved
          if (this.session.servers.length > 1) {
            Row({ space: 8 }) {
              ForEach(this.session.servers, (srv: ServerProfile) => {
                Text(srv.name || srv.hostLabel)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(12))
                  .fontWeight(srv.id === this.session.activeServerId ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(srv.id === this.session.activeServerId ? this.theme.onBrand : this.theme.textSecondary)
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .backgroundColor(srv.id === this.session.activeServerId ? this.theme.brand : this.theme.card)
                  .borderRadius(NuonuoRadius.PILL)
                  .border({
                    width: srv.id === this.session.activeServerId ? 0 : 0.75,
                    color: this.theme.hairline
                  })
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
            .padding({ left: 2, right: 2 })
          }

          // Tier 2: Collapsible Server Advanced Settings unified in ONE porcelain card (Figma 07)
          this.renderSectionHeader('低频折叠（按需展开）');

          Column() {
            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('sliders', this.theme.brand);
              }),
              textItem: {
                primaryText: {
                  text: '服务端高级配置',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: '模型路由 · 供应商 · 渠道例行 · 技能 · 主动性',
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
                }
              },
              suffixItem: new SuffixCustomBuilder(() => {
                this.renderExpandChevron();
              }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 0,
              cardPrefixMargin: 16,
              cardSuffixMargin: 14,
              onClick: () => {
                this.advancedExpanded = !this.advancedExpanded;
              }
            })

            if (this.advancedExpanded) {
              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '12 层模型路由',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 0,
                cardPrefixMargin: 16,
                cardSuffixMargin: 14,
                onClick: () => {
                  this.router.push(SecondaryRoutes.MODEL_ROUTING, { conversationId: '', title: '12 层模型路由' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '模型供应商与用量账本',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 0,
                cardPrefixMargin: 16,
                cardSuffixMargin: 14,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROVIDERS, { conversationId: '', title: '供应商与用量账本' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '渠道来源与例行任务',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 0,
                cardPrefixMargin: 16,
                cardSuffixMargin: 14,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SOURCES_ROUTINES, { conversationId: '', title: '来源与例行任务' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '技能与插件',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 0,
                cardPrefixMargin: 16,
                cardSuffixMargin: 14,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SKILLS, { conversationId: '', title: '技能与插件' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '主动性策略',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 0,
                cardPrefixMargin: 16,
                cardSuffixMargin: 14,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROACTIVE, { conversationId: '', title: '主动性策略' });
                }
              })
            }
          }
          .width('100%')
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)

          // Local visual preview opt-in toggle card (with bare eye icon matching Figma 07)
          Row({ space: 12 }) {
            LucideIcon({ name: 'eye', iconSize: 18, tintColor: this.theme.textTertiary })

            Column({ space: 2 }) {
              Text('本地视觉预览模式')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(14))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Text('默认关闭 · 脱离服务端调试界面时开启')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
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
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .backgroundColor(this.theme.card)
          .borderRadius(18)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .alignItems(VerticalAlign.Center)

          if (this.session.authenticated) {
            Button('断开当前服务端并退出登录')
              .type(ButtonType.Capsule)
              .width('100%')
              .height(46)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.danger)
              .backgroundColor(this.theme.dangerSoft)
              .margin({ top: 4 })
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
          left: 18,
          right: 18,
          top: 64 + WindowUtil.get().topSafeAreaVp,
          bottom: 40 + WindowUtil.get().bottomSafeAreaVp
        })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.theme.canvasGradientColors()
      })
    }
    .bindToScrollable([this.scroller])
    .titleBar({
      avoidLayoutSafeArea: true,
      padding: {
        start: LengthMetrics.vp(16),
        end: LengthMetrics.vp(16)
      },
      content: {
        title: { mainTitle: '' },
        stackBuilder: () => {
          this.renderSettingsTitleStack();
        },
        divider: { showType: DividerShowType.OFF }
      },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      this.router.syncState();
    })
  }
}
