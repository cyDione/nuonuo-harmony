import { ContainerReader, LengthMetrics, Size, TextModifier } from '@kit.ArkUI';
import {
  DividerShowType,
  HdsListItemCard,
  HdsNavDestination,
  HdsSideBar,
  PrefixCustomBuilder,
  SuffixArrow,
  SuffixCustomBuilder,
  SuffixTextAndArrow,
  TitleBarStyleOptions
} from '@kit.UIDesignKit';
import { SecondaryRoutes, ServerProfile } from '../../core/api/Models';
import { AppRouter } from '../../core/router/AppRouter';
import { ApprovalStore } from '../../core/store/ApprovalStore';
import { CompanionStore } from '../../core/store/CompanionStore';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import { buildHdsTitleBarStyle } from '../../shared/theme/HdsThemeHelper';
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
import {
  NUONUO_THEME_KEY,
  NuonuoFont,
  NuonuoPalette,
  NuonuoTheme,
  NuonuoTypeScale,
  findAccentPreset
} from '../../shared/theme/NuonuoTheme';
import { ConnectServerContent } from '../welcome/ConnectServerView';
import {
  AppearanceSettingsPage,
  DevicesSessionsPage,
  ModelRoutingPage,
  NotificationsSettingsPage,
  PermissionsSettingsPage,
  ProactiveSettingsPage,
  ProvidersUsagePage,
  SkillsSettingsPage,
  SourcesRoutinesPage
} from './SettingsDetailPages';

/**
 * Adaptive Settings Hub built on native HdsListItemCard rows + API 26 ContainerReader + HdsSideBar.
 * - Folded / compact (< 600vp): single-column master list pushing HdsNavDestination detail pages.
 * - Unfolded / wide (>= 600vp / WIDTH_MD+): native HdsSideBar (SideBarContainerType.Embed) master-detail
 *   split view with live active highlight on the left rail and embedded detail view on the right.
 * - Saved server chips support tap-to-switch and long-press context menu deletion.
 */
@ComponentV2
export struct SettingsHubPage {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private approvals: ApprovalStore = StoreHub.get().approvals;
  @Local private companion: CompanionStore = StoreHub.get().companion;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private advancedExpanded: boolean = false;
  @Local private showSideBar: boolean = true;
  @Local private containerSize: Size = {
    width: WindowUtil.get().windowWidthVp,
    height: WindowUtil.get().windowHeightVp
  };
  @Local private widthBp: WidthBreakpoint = WindowUtil.get().windowWidthVp >= 600
    ? WidthBreakpoint.WIDTH_MD
    : WidthBreakpoint.WIDTH_SM;
  @Local private selectedRoute: string = SecondaryRoutes.APPEARANCE;

  private readonly router: AppRouter = AppRouter.get();
  private readonly scroller: Scroller = new Scroller();
  private autoExpandedWideOnce: boolean = false;

  aboutToAppear(): void {
    if (!this.session.authenticated) {
      this.selectedRoute = SecondaryRoutes.CONNECT;
    }
    if (this.winUtil.isUnfolded) {
      this.advancedExpanded = true;
      this.autoExpandedWideOnce = true;
    }
  }

  private isWideSplitLayout(): boolean {
    return this.widthBp >= WidthBreakpoint.WIDTH_MD || this.containerSize.width >= 600;
  }

  private resolveHubTitleBarStyle(): TitleBarStyleOptions {
    const style: TitleBarStyleOptions = buildHdsTitleBarStyle(this.theme);
    if (this.isWideSplitLayout()) {
      style.scrollEffectOpts = { enableScrollEffect: false };
      style.scrollEffectStyle = style.originalStyle;
    }
    return style;
  }

  @Monitor('widthBp')
  onWidthBreakpointChanged(): void {
    if (this.isWideSplitLayout() && !this.autoExpandedWideOnce) {
      this.advancedExpanded = true;
      this.autoExpandedWideOnce = true;
    }
  }

  private isRowSelected(route: string, wide: boolean): boolean {
    return wide && this.selectedRoute === route;
  }

  private rowCardBg(route: string, wide: boolean): ResourceColor {
    if (!this.isRowSelected(route, wide)) {
      return Color.Transparent;
    }
    return this.theme.isDark ? this.theme.activeNeutralBg : this.theme.subtle;
  }

  private rowIconTint(route: string, wide: boolean): string {
    return this.isRowSelected(route, wide) ? this.theme.textPrimary : this.theme.textSecondary;
  }

  private isServerConnected(): boolean {
    return this.session.authenticated && this.session.online;
  }

  private resolveActiveRouteTitle(): string {
    if (this.selectedRoute === SecondaryRoutes.CONNECT) {
      return '服务连接';
    }
    if (this.selectedRoute === SecondaryRoutes.NOTIFICATIONS) {
      return '通知';
    }
    if (this.selectedRoute === SecondaryRoutes.PERMISSIONS) {
      return '权限与安全';
    }
    if (this.selectedRoute === SecondaryRoutes.DEVICES_SESSIONS) {
      return '设备与会话';
    }
    if (this.selectedRoute === SecondaryRoutes.MODEL_ROUTING) {
      return '模型路由';
    }
    if (this.selectedRoute === SecondaryRoutes.PROVIDERS) {
      return '供应商与用量';
    }
    if (this.selectedRoute === SecondaryRoutes.SOURCES_ROUTINES) {
      return '来源与定时任务';
    }
    if (this.selectedRoute === SecondaryRoutes.SKILLS) {
      return '技能与插件';
    }
    if (this.selectedRoute === SecondaryRoutes.PROACTIVE) {
      return '主动策略';
    }
    return '外观';
  }

  private openDetailRoute(route: string, title: string): void {
    if (this.isWideSplitLayout()) {
      if (this.selectedRoute !== route) {
        NuonuoMotion.haptic('soft', this.session.reduceMotion);
        this.selectedRoute = route;
      }
      return;
    }
    if (route === SecondaryRoutes.CONNECT) {
      this.router.openConnectServer(title);
    } else {
      this.router.push(route, { conversationId: '', title: title });
    }
  }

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

  private async handleDeleteServer(srv: ServerProfile): Promise<void> {
    NuonuoMotion.haptic('warning', this.session.reduceMotion);
    const wasActive: boolean = await StoreHub.get().deleteServerRecord(srv.id);
    if (wasActive && !this.session.authenticated && !this.session.localPreviewMode) {
      this.router.clear(false);
    }
  }

  @Builder
  private renderDeleteServerMenuRow() {
    Row({ space: 10 }) {
      LucideIcon({ name: 'trash_2', iconSize: 17, tintColor: this.theme.danger })
      Text('删除此记录')
        .fontFamily(NuonuoFont.SANS)
        .fontSize(this.theme.fs(15))
        .fontColor(this.theme.danger)
    }
    .padding({ left: 12, right: 18, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private renderServerChipMenu(srv: ServerProfile) {
    Menu() {
      MenuItem(this.renderDeleteServerMenuRow())
        .onClick(() => {
          this.handleDeleteServer(srv).catch(() => {});
        })
    }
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
  private renderSuffixLabel(label: string, color: string) {
    Text(label)
      .fontFamily(NuonuoFont.SANS)
      .fontSize(this.theme.fs(12))
      .fontColor(color)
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

  @Builder
  private renderMasterScroll(wide: boolean) {
    Scroll(this.scroller) {
      Column({ space: 14 }) {
        // Tier 1: Core mobile settings unified inside ONE 20vp porcelain card
        Column() {
          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon('server', this.rowIconTint(SecondaryRoutes.CONNECT, wide));
            }),
            textItem: {
              primaryText: {
                text: '服务连接',
                modifier: new TextModifier()
                  .fontColor(this.theme.textPrimary)
                  .fontWeight(this.isRowSelected(SecondaryRoutes.CONNECT, wide) ? FontWeight.Medium : FontWeight.Normal)
                  .fontSize(this.theme.fs(14.5))
              },
              secondaryText: {
                text: this.resolveServerHost(),
                modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12))
              }
            },
            suffixItem: wide
              ? new SuffixCustomBuilder(() => {
                this.renderSuffixLabel(
                  this.isServerConnected() ? '在线' : (this.session.servers.length > 0 ? '离线' : '配对'),
                  this.isServerConnected() ? this.theme.success : this.theme.textTertiary
                );
              })
              : new SuffixTextAndArrow(
                {
                  text: this.isServerConnected() ? '在线' : (this.session.servers.length > 0 ? '离线' : '配对'),
                  modifier: new TextModifier()
                    .fontColor(this.isServerConnected() ? this.theme.success : this.theme.textTertiary)
                    .fontSize(this.theme.fs(12.5))
                },
                { color: this.theme.textTertiary }
              ),
            cardBackgroundColor: this.rowCardBg(SecondaryRoutes.CONNECT, wide),
            cardBorderRadius: 16,
            hoverBorderRadius: 16,
            cardPrefixMargin: 4,
            cardSuffixMargin: 4,
            onClick: () => {
              this.openDetailRoute(SecondaryRoutes.CONNECT, '服务连接');
            }
          })

          this.renderInsetDivider(48);

          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon('palette', this.rowIconTint(SecondaryRoutes.APPEARANCE, wide));
            }),
            textItem: {
              primaryText: {
                text: '外观',
                modifier: new TextModifier()
                  .fontColor(this.theme.textPrimary)
                  .fontWeight(this.isRowSelected(SecondaryRoutes.APPEARANCE, wide) ? FontWeight.Medium : FontWeight.Normal)
                  .fontSize(this.theme.fs(14.5))
              }
            },
            suffixItem: wide
              ? new SuffixCustomBuilder(() => {
                this.renderSuffixLabel(
                  findAccentPreset(this.theme.accentKey).label,
                  this.theme.textTertiary
                );
              })
              : new SuffixTextAndArrow(
                {
                  text: this.resolveThemeSummary(),
                  modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12.5))
                },
                { color: this.theme.textTertiary }
              ),
            cardBackgroundColor: this.rowCardBg(SecondaryRoutes.APPEARANCE, wide),
            cardBorderRadius: 16,
            hoverBorderRadius: 16,
            cardPrefixMargin: 4,
            cardSuffixMargin: 4,
            onClick: () => {
              this.openDetailRoute(SecondaryRoutes.APPEARANCE, '外观');
            }
          })

          this.renderInsetDivider(48);

          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon('bell', this.rowIconTint(SecondaryRoutes.NOTIFICATIONS, wide));
            }),
            textItem: {
              primaryText: {
                text: '通知',
                modifier: new TextModifier()
                  .fontColor(this.theme.textPrimary)
                  .fontWeight(this.isRowSelected(SecondaryRoutes.NOTIFICATIONS, wide) ? FontWeight.Medium : FontWeight.Normal)
                  .fontSize(this.theme.fs(14.5))
              }
            },
            suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
            cardBackgroundColor: this.rowCardBg(SecondaryRoutes.NOTIFICATIONS, wide),
            cardBorderRadius: 16,
            hoverBorderRadius: 16,
            cardPrefixMargin: 4,
            cardSuffixMargin: 4,
            onClick: () => {
              this.openDetailRoute(SecondaryRoutes.NOTIFICATIONS, '通知');
            }
          })

          this.renderInsetDivider(48);

          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon(
                'shield',
                this.approvals.pendingCount > 0
                  ? this.theme.danger
                  : this.rowIconTint(SecondaryRoutes.PERMISSIONS, wide)
              );
            }),
            textItem: {
              primaryText: {
                text: '权限与安全',
                modifier: new TextModifier()
                  .fontColor(this.theme.textPrimary)
                  .fontWeight(this.isRowSelected(SecondaryRoutes.PERMISSIONS, wide) ? FontWeight.Medium : FontWeight.Normal)
                  .fontSize(this.theme.fs(14.5))
              }
            },
            suffixItem: this.approvals.pendingCount > 0
              ? (wide
                ? new SuffixCustomBuilder(() => {
                  this.renderSuffixLabel(`${this.approvals.pendingCount} 待审`, this.theme.danger);
                })
                : new SuffixTextAndArrow(
                  {
                    text: `${this.approvals.pendingCount} 待审`,
                    modifier: new TextModifier().fontColor(this.theme.danger).fontSize(this.theme.fs(12.5))
                  },
                  { color: this.theme.textTertiary }
                ))
              : (wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary })),
            cardBackgroundColor: this.rowCardBg(SecondaryRoutes.PERMISSIONS, wide),
            cardBorderRadius: 16,
            hoverBorderRadius: 16,
            cardPrefixMargin: 4,
            cardSuffixMargin: 4,
            onClick: () => {
              this.openDetailRoute(SecondaryRoutes.PERMISSIONS, '权限与安全');
            }
          })

          this.renderInsetDivider(48);

          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon('smartphone', this.rowIconTint(SecondaryRoutes.DEVICES_SESSIONS, wide));
            }),
            textItem: {
              primaryText: {
                text: '设备与会话',
                modifier: new TextModifier()
                  .fontColor(this.theme.textPrimary)
                  .fontWeight(this.isRowSelected(SecondaryRoutes.DEVICES_SESSIONS, wide) ? FontWeight.Medium : FontWeight.Normal)
                  .fontSize(this.theme.fs(14.5))
              }
            },
            suffixItem: this.companion.devices.length > 0
              ? (wide
                ? new SuffixCustomBuilder(() => {
                  this.renderSuffixLabel(`${this.companion.devices.length} 台`, this.theme.textTertiary);
                })
                : new SuffixTextAndArrow(
                  {
                    text: `${this.companion.devices.length} 台`,
                    modifier: new TextModifier().fontColor(this.theme.textTertiary).fontSize(this.theme.fs(12.5))
                  },
                  { color: this.theme.textTertiary }
                ))
              : (wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary })),
            cardBackgroundColor: this.rowCardBg(SecondaryRoutes.DEVICES_SESSIONS, wide),
            cardBorderRadius: 16,
            hoverBorderRadius: 16,
            cardPrefixMargin: 4,
            cardSuffixMargin: 4,
            onClick: () => {
              this.openDetailRoute(SecondaryRoutes.DEVICES_SESSIONS, '设备与会话');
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

        // Saved servers quick switcher in compact/folded mode only
        // (wide split mode already displays full server history in the right-pane ConnectServerContent)
        if (!wide && this.session.servers.length > 0) {
          Column({ space: 8 }) {
            Row() {
              Text('已保存服务器')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(12))
                .fontColor(this.theme.textTertiary)
              Blank()
              Text('长按删除')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
            }
            .width('100%')
            .padding({ left: 4, right: 4 })

            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
              ForEach(this.session.servers, (srv: ServerProfile) => {
                Button({ type: ButtonType.Capsule, stateEffect: true }) {
                  Row({ space: 6 }) {
                    if (srv.id === this.session.activeServerId && this.isServerConnected()) {
                      Circle()
                        .width(6)
                        .height(6)
                        .fill(this.theme.onlineDot)
                    }
                    Text(this.resolveServerChipLabel(srv))
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(12))
                      .fontWeight(srv.id === this.session.activeServerId ? FontWeight.Medium : FontWeight.Normal)
                      .fontColor(this.theme.textPrimary)
                      .maxLines(1)
                  }
                  .padding({ left: 12, right: 12 })
                  .alignItems(VerticalAlign.Center)
                }
                .id(`nuonuo_settings_server_chip_${srv.id}`)
                .height(32)
                .margin({ right: 8, bottom: 4 })
                .backgroundColor(srv.id === this.session.activeServerId
                  ? this.theme.activeNeutralBg
                  : this.theme.subtle)
                .border({
                  width: srv.id === this.session.activeServerId ? 1.0 : 0.85,
                  color: srv.id === this.session.activeServerId
                    ? this.theme.activeNeutralBorder
                    : this.theme.hairline
                })
                .onClick(() => {
                  if (srv.id !== this.session.activeServerId) {
                    const label: string = this.resolveServerChipLabel(srv);
                    StoreHub.get().switchServer(srv.id).then((ok: boolean) => {
                      this.session.showSnack(ok ? `已切换至 ${label}` : '切换服务器需要重新配对', ok ? 'success' : 'warning');
                    }).catch(() => {});
                  }
                })
                .bindContextMenu(this.renderServerChipMenu(srv), ResponseType.LongPress)
              }, (srv: ServerProfile) => `${srv.id}_${srv.name}_${srv.id === this.session.activeServerId}`)
            }
            .width('100%')
            .padding({ left: 2, right: 2 })
          }
          .width('100%')
        }

        // Tier 2: Collapsible Server Configuration unified inside ONE porcelain card
        Column() {
          HdsListItemCard({
            prefixItem: new PrefixCustomBuilder(() => {
              this.renderBareIcon('sliders', this.theme.textSecondary);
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
                  modifier: new TextModifier()
                    .fontColor(this.theme.textPrimary)
                    .fontWeight(this.isRowSelected(SecondaryRoutes.MODEL_ROUTING, wide) ? FontWeight.Medium : FontWeight.Normal)
                    .fontSize(this.theme.fs(14))
                }
              },
              suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.rowCardBg(SecondaryRoutes.MODEL_ROUTING, wide),
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.openDetailRoute(SecondaryRoutes.MODEL_ROUTING, '模型路由');
              }
            })

            this.renderInsetDivider(16);

            HdsListItemCard({
              textItem: {
                primaryText: {
                  text: '供应商与用量',
                  modifier: new TextModifier()
                    .fontColor(this.theme.textPrimary)
                    .fontWeight(this.isRowSelected(SecondaryRoutes.PROVIDERS, wide) ? FontWeight.Medium : FontWeight.Normal)
                    .fontSize(this.theme.fs(14))
                }
              },
              suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.rowCardBg(SecondaryRoutes.PROVIDERS, wide),
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.openDetailRoute(SecondaryRoutes.PROVIDERS, '供应商与用量');
              }
            })

            this.renderInsetDivider(16);

            HdsListItemCard({
              textItem: {
                primaryText: {
                  text: '来源与定时任务',
                  modifier: new TextModifier()
                    .fontColor(this.theme.textPrimary)
                    .fontWeight(this.isRowSelected(SecondaryRoutes.SOURCES_ROUTINES, wide) ? FontWeight.Medium : FontWeight.Normal)
                    .fontSize(this.theme.fs(14))
                }
              },
              suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.rowCardBg(SecondaryRoutes.SOURCES_ROUTINES, wide),
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.openDetailRoute(SecondaryRoutes.SOURCES_ROUTINES, '来源与定时任务');
              }
            })

            this.renderInsetDivider(16);

            HdsListItemCard({
              textItem: {
                primaryText: {
                  text: '技能与插件',
                  modifier: new TextModifier()
                    .fontColor(this.theme.textPrimary)
                    .fontWeight(this.isRowSelected(SecondaryRoutes.SKILLS, wide) ? FontWeight.Medium : FontWeight.Normal)
                    .fontSize(this.theme.fs(14))
                }
              },
              suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.rowCardBg(SecondaryRoutes.SKILLS, wide),
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.openDetailRoute(SecondaryRoutes.SKILLS, '技能与插件');
              }
            })

            this.renderInsetDivider(16);

            HdsListItemCard({
              textItem: {
                primaryText: {
                  text: '主动策略',
                  modifier: new TextModifier()
                    .fontColor(this.theme.textPrimary)
                    .fontWeight(this.isRowSelected(SecondaryRoutes.PROACTIVE, wide) ? FontWeight.Medium : FontWeight.Normal)
                    .fontSize(this.theme.fs(14))
                }
              },
              suffixItem: wide ? undefined : new SuffixArrow({ color: this.theme.textTertiary }),
              cardBackgroundColor: this.rowCardBg(SecondaryRoutes.PROACTIVE, wide),
              cardBorderRadius: 16,
              hoverBorderRadius: 16,
              cardPrefixMargin: 4,
              cardSuffixMargin: 4,
              onClick: () => {
                this.openDetailRoute(SecondaryRoutes.PROACTIVE, '主动策略');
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
      .constraintSize({ maxWidth: wide ? 360 : 680 })
      .padding({
        left: wide ? 14 : 18,
        right: wide ? 14 : 18,
        top: wide ? 14 : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .backgroundColor(Color.Transparent)
  }

  @Builder
  private renderWideMasterPane() {
    Column() {
      // Fixed top header safe-area band matching HdsNavDestination titleBar (topSafeAreaVp + 56vp)
      // so scrolled left-rail rows NEVER bleed behind `< 设置` or the status bar clock.
      Column()
        .width('100%')
        .height(56 + this.winUtil.topSafeAreaVp)

      Row()
        .width('100%')
        .height(0.65)
        .backgroundColor(this.theme.hairline)

      Column() {
        this.renderMasterScroll(true);
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: this.theme.canvasGradientColors()
    })
    .border({ width: { right: 0.75 }, color: this.theme.hairline })
  }

  @Builder
  private renderWideDetailPane() {
    Column() {
      // Sticky right-pane header aligned with `< 设置` (topSafeAreaVp + 56vp),
      // keeping all detail scroll content strictly clipped below the status bar and title.
      Column() {
        Row() {
          Text(this.resolveActiveRouteTitle())
            .fontFamily(NuonuoFont.SERIF)
            .fontSize(this.theme.fs(22))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .height(56)
        .padding({ left: 28, right: 28 })
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ top: this.winUtil.topSafeAreaVp })
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.theme.canvas)

      Row()
        .width('100%')
        .height(0.65)
        .backgroundColor(this.theme.hairline)

      Column() {
        if (this.selectedRoute === SecondaryRoutes.CONNECT) {
          ConnectServerContent({
            embedded: true,
            onConnected: () => {
              this.selectedRoute = SecondaryRoutes.APPEARANCE;
            }
          })
        } else if (this.selectedRoute === SecondaryRoutes.NOTIFICATIONS) {
          NotificationsSettingsPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.PERMISSIONS) {
          PermissionsSettingsPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.DEVICES_SESSIONS) {
          DevicesSessionsPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.MODEL_ROUTING) {
          ModelRoutingPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.PROVIDERS) {
          ProvidersUsagePage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.SOURCES_ROUTINES) {
          SourcesRoutinesPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.SKILLS) {
          SkillsSettingsPage({ embedded: true })
        } else if (this.selectedRoute === SecondaryRoutes.PROACTIVE) {
          ProactiveSettingsPage({ embedded: true })
        } else {
          AppearanceSettingsPage({ embedded: true })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
  }

  build() {
    HdsNavDestination() {
      ContainerReader({
        size: this.containerSize!!,
        widthBreakpoint: this.widthBp!!
      }) {
        if (this.isWideSplitLayout()) {
          HdsSideBar({
            sideBarPanelBuilder: () => {
              this.renderWideMasterPane();
            },
            contentPanelBuilder: () => {
              this.renderWideDetailPane();
            },
            sideBarContainerType: SideBarContainerType.Embed,
            sideBarWidth: 300,
            minSideBarWidth: 260,
            maxSideBarWidth: 360,
            minContentWidth: 340,
            autoHide: false,
            isSideBarBlur: false,
            contentAreaMask: false,
            isShowSideBar: this.showSideBar,
            $isShowSideBar: (val: boolean) => {
              this.showSideBar = val;
            }
          })
        } else {
          Column() {
            this.renderMasterScroll(false);
          }
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: this.theme.canvasGradientColors()
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .bindToScrollable(this.isWideSplitLayout() ? [] : [this.scroller])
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
      style: this.resolveHubTitleBarStyle()
    })
    .backgroundColor(this.theme.canvas)
    .onDisAppear(() => {
      this.router.syncState();
    })
  }
}
