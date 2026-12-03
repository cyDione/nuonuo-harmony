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
  NuonuoTheme,
  NuonuoTypeScale,
  findAccentPreset
} from '../../shared/theme/NuonuoTheme';

/**
 * Clean two-tier Settings Hub built on grouped native HdsListItemCard rows.
 * Zero explainer subtitles or SDK jargon: only real live status values appear beside row titles.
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
      return `深色 · ${accentLabel}`;
    }
    if (this.session.themeModeOverride === 'light') {
      return `浅色 · ${accentLabel}`;
    }
    return `跟随系统 · ${accentLabel}`;
  }

  private resolveServerHost(): string {
    const active: ServerProfile | null = this.session.getActiveServer();
    if (active === null) {
      return '未连接';
    }
    return active.hostLabel || active.name;
  }

  private resolveServerChipLabel(srv: ServerProfile): string {
    const baseName: string = (srv.name || '').trim();
    const hostLabel: string = (srv.hostLabel || '').trim();
    if (baseName.length === 0) {
      return hostLabel;
    }
    let duplicateCount: number = 0;
    for (let i: number = 0; i < this.session.servers.length; i++) {
      if ((this.session.servers[i].name || '').trim() === baseName) {
        duplicateCount++;
      }
    }
    if (duplicateCount > 1 && hostLabel.length > 0) {
      return hostLabel;
    }
    return baseName;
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
  private renderInsetDivider(leftInset: number = 48) {
    Row()
      .width('100%')
      .height(0.65)
      .backgroundColor(this.theme.hairline)
      .margin({ left: leftInset, right: 16 })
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
        Column({ space: 14 }) {
          // Tier 1: Core mobile settings unified inside ONE 20vp porcelain card
          Column() {
            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('server');
              }),
              textItem: {
                primaryText: {
                  text: '服务连接',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                },
                secondaryText: {
                  text: this.resolveServerHost(),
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
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.router.openConnectServer('服务连接');
              }
            })

            this.renderInsetDivider(48);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('palette');
              }),
              textItem: {
                primaryText: {
                  text: '外观',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                }
              },
              suffixItem: new SuffixTextAndArrow(
                {
                  text: this.resolveThemeSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12.5))
                },
                { color: this.theme.textTertiary }
              ),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.router.push(SecondaryRoutes.APPEARANCE, { conversationId: '', title: '外观' });
              }
            })

            this.renderInsetDivider(48);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('bell');
              }),
              textItem: {
                primaryText: {
                  text: '通知',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                }
              },
              suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.router.push(SecondaryRoutes.NOTIFICATIONS, { conversationId: '', title: '通知' });
              }
            })

            this.renderInsetDivider(48);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('shield', this.approvals.pendingCount > 0 ? this.theme.danger : this.theme.textSecondary);
              }),
              textItem: {
                primaryText: {
                  text: '权限与安全',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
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
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.router.push(SecondaryRoutes.PERMISSIONS, { conversationId: '', title: '权限与安全' });
              }
            })

            this.renderInsetDivider(48);

            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('smartphone');
              }),
              textItem: {
                primaryText: {
                  text: '设备与会话',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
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
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.router.push(SecondaryRoutes.DEVICES_SESSIONS, { conversationId: '', title: '设备与会话' });
              }
            })
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)

          // Inline quick multi-server switcher when >= 2 servers saved
          if (this.session.servers.length > 1) {
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
              ForEach(this.session.servers, (srv: ServerProfile) => {
                Button(this.resolveServerChipLabel(srv))
                  .type(ButtonType.Capsule)
                  .stateEffect(true)
                  .height(32)
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(12))
                  .fontWeight(srv.id === this.session.activeServerId ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(srv.id === this.session.activeServerId ? this.theme.onBrand : this.theme.textSecondary)
                  .padding({ left: 12, right: 12 })
                  .margin({ right: 8, bottom: 4 })
                  .backgroundColor(srv.id === this.session.activeServerId ? this.theme.brand : this.theme.card)
                  .border({
                    width: srv.id === this.session.activeServerId ? 0 : 0.75,
                    color: this.theme.hairline
                  })
                  .onClick(() => {
                    if (srv.id !== this.session.activeServerId) {
                      const label: string = this.resolveServerChipLabel(srv);
                      StoreHub.get().switchServer(srv.id).then((ok: boolean) => {
                        this.session.showSnack(ok ? `已切换至 ${label}` : '切换服务器需要重新配对', ok ? 'success' : 'warning');
                      }).catch(() => {});
                    }
                  })
              }, (srv: ServerProfile) => srv.id)
            }
            .width('100%')
            .padding({ left: 2, right: 2 })
          }

          // Tier 2: Collapsible Server Configuration unified inside ONE porcelain card
          Column() {
            HdsListItemCard({
              prefixItem: new PrefixCustomBuilder(() => {
                this.renderBareIcon('sliders', this.theme.brand);
              }),
              textItem: {
                primaryText: {
                  text: '服务配置',
                  modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14.5))
                }
              },
              suffixItem: new SuffixCustomBuilder(() => {
                this.renderExpandChevron();
              }),
              cardBackgroundColor: Color.Transparent,
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.advancedExpanded = !this.advancedExpanded;
              }
            })

            if (this.advancedExpanded) {
              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '模型路由',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.router.push(SecondaryRoutes.MODEL_ROUTING, { conversationId: '', title: '模型路由' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '供应商与用量',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROVIDERS, { conversationId: '', title: '供应商与用量' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '来源与定时任务',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SOURCES_ROUTINES, { conversationId: '', title: '来源与定时任务' });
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
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.router.push(SecondaryRoutes.SKILLS, { conversationId: '', title: '技能与插件' });
                }
              })

              this.renderInsetDivider(16);

              HdsListItemCard({
                textItem: {
                  primaryText: {
                    text: '主动策略',
                    modifier: new TextModifier().fontColor(this.theme.textPrimary).fontSize(this.theme.fs(14))
                  }
                },
                suffixItem: new SuffixArrow({ color: this.theme.textTertiary }),
                cardBackgroundColor: Color.Transparent,
                cardBorderRadius: 16,
                hoverBorderRadius: 16,
                cardPrefixMargin: 4,
                cardSuffixMargin: 4,
                onClick: () => {
                  this.router.push(SecondaryRoutes.PROACTIVE, { conversationId: '', title: '主动策略' });
                }
              })
            }
          }
          .width('100%')
          .padding({ top: 4, bottom: 4 })
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .clip(true)

          // Local preview switch (clean single-line row matching 20vp card radius)
          Row({ space: 12 }) {
            LucideIcon({ name: 'eye', iconSize: 18, tintColor: this.theme.textTertiary })

            Text('本地预览模式')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(14.5))
              .fontWeight(FontWeight.Normal)
              .fontColor(this.theme.textPrimary)
              .layoutWeight(1)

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
          .padding({ left: 16, right: 16, top: 13, bottom: 13 })
          .backgroundColor(this.theme.card)
          .borderRadius(20)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.cardShadow())
          .alignItems(VerticalAlign.Center)

          if (this.session.authenticated) {
            Button('退出登录')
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
                  this.session.showSnack('已退出登录', 'neutral');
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
