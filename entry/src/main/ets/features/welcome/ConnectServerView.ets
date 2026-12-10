import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  uiMaterial
} from '@kit.ArkUI';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { AuthMethodsResponse, ServerProfile } from '../../core/api/Models';
import { PairUriParser, ParsedPairUri } from '../../core/auth/PairUriParser';
import { AppRouter } from '../../core/router/AppRouter';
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
  NuonuoRadius,
  NuonuoSpace,
  NuonuoTheme,
  NuonuoTypeScale,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';

/**
 * Shared manual server connection & pairing form.
 * Reused by both WelcomeView (cold-start) and NuonuoShell's SecondaryRoutes.CONNECT HdsNavDestination.
 */
@ComponentV2
export struct ConnectServerContent {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param initialServerUrl: string = '';
  @Param initialCode: string = '';
  @Param embedded: boolean = false;
  @Event onConnected: () => void = () => {};

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private serverUrl: string = '';
  @Local private pairCode: string = '';
  @Local private password: string = '';
  @Local private deviceName: string = '';
  @Local private authTabIndex: number = 0; // 0 = 配对码, 1 = Owner 密码
  @Local private probing: boolean = false;
  @Local private submitting: boolean = false;
  @Local private switchingServerId: string = '';
  @Local private probeInfo: AuthMethodsResponse | null = null;
  @Local private errorText: string = '';
  @Local private lastSubmitFailed: boolean = false;
  @Local private showDeviceNameField: boolean = false;

  private readonly authModeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '配对码' },
    { text: 'Owner 密码' }
  ]);

  aboutToAppear(): void {
    if (this.deviceName.trim().length > 0) {
      this.showDeviceNameField = true;
    }
    const pendingUri: string = this.session.consumePendingPairUri();
    if (pendingUri.length > 0) {
      const parsed: ParsedPairUri | null = PairUriParser.parse(pendingUri);
      if (parsed !== null) {
        this.serverUrl = parsed.serverUrl;
        this.pairCode = parsed.code;
        this.authTabIndex = 0;
        return;
      }
    }
    if (this.initialServerUrl.length > 0) {
      this.serverUrl = this.initialServerUrl;
    } else {
      const active = this.session.getActiveServer();
      if (active !== null) {
        this.serverUrl = active.baseUrl;
      }
    }
    if (this.initialCode.length > 0) {
      this.pairCode = PairUriParser.formatPairingCode(this.initialCode);
    }
  }

  private async runScan(): Promise<void> {
    this.errorText = '';
    this.lastSubmitFailed = false;
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE],
      enableMultiMode: false,
      enableAlbum: true
    };
    try {
      const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
      if (hostCtx === undefined) {
        this.errorText = '无法获取扫码上下文，请手动输入配对码';
        return;
      }
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(hostCtx, options);
      const parsed: ParsedPairUri | null = PairUriParser.parse(result.originalValue ?? '');
      if (parsed === null) {
        this.errorText = '未识别到有效的 nuonuo://pair 配对二维码';
        return;
      }
      this.serverUrl = parsed.serverUrl;
      this.pairCode = parsed.code;
      this.authTabIndex = 0;
      await this.submit();
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      if (be.code !== 1000500002) {
        this.errorText = '扫码未能完成，请重试或手动输入配对码';
      }
    }
  }

  private async probeServer(): Promise<void> {
    const normalized: string = PairUriParser.normalizeBaseUrl(this.serverUrl);
    if (!PairUriParser.isValidServerUrl(normalized)) {
      this.errorText = '请输入有效的服务端地址（如 http://192.168.1.10:7420）';
      return;
    }
    this.serverUrl = normalized;
    this.errorText = '';
    this.probing = true;
    try {
      const info: AuthMethodsResponse = await StoreHub.get().probeServer(normalized);
      this.probeInfo = info;
      if (!info.methods.pairing && info.methods.password) {
        this.authTabIndex = 1;
      }
    } catch (err) {
      this.probeInfo = null;
      this.errorText = err instanceof Error ? err.message : '无法探测服务端，请检查地址与网络';
    } finally {
      this.probing = false;
    }
  }

  private async submit(): Promise<void> {
    this.errorText = '';
    this.submitting = true;
    try {
      if (this.authTabIndex === 0) {
        await StoreHub.get().pairWithCode(this.serverUrl, this.pairCode, this.deviceName);
      } else {
        await StoreHub.get().loginWithPassword(this.serverUrl, this.password, this.deviceName);
      }
      this.lastSubmitFailed = false;
      this.session.showSnack('已成功连接到糯糯服务端', 'success');
      this.onConnected();
    } catch (err) {
      this.lastSubmitFailed = true;
      this.errorText = err instanceof Error ? err.message : '连接失败，请核对地址与凭证';
    } finally {
      this.submitting = false;
    }
  }

  private async selectSavedServer(srv: ServerProfile): Promise<void> {
    this.errorText = '';
    this.lastSubmitFailed = false;
    this.serverUrl = srv.baseUrl;
    if (srv.id === this.session.activeServerId && this.session.authenticated && this.session.online) {
      this.session.showSnack('当前已连接此服务端', 'neutral');
      return;
    }
    if (this.switchingServerId.length > 0) {
      return;
    }
    this.switchingServerId = srv.id;
    try {
      const ok: boolean = await StoreHub.get().switchServer(srv.id);
      if (ok) {
        NuonuoMotion.haptic('success', this.session.reduceMotion);
        this.session.showSnack(`已切换至 ${srv.name || srv.hostLabel}`, 'success');
        this.onConnected();
      } else {
        this.session.showSnack('已填入地址，请输入配对码或密码连接', 'neutral');
      }
    } catch (err) {
      this.session.showSnack('已填入地址，请重新配对连接', 'neutral');
    } finally {
      this.switchingServerId = '';
    }
  }

  private async deleteSavedServer(srv: ServerProfile): Promise<void> {
    NuonuoMotion.haptic('warning', this.session.reduceMotion);
    const wasMatchingUrl: boolean = this.serverUrl.trim() === srv.baseUrl.trim();
    const wasActive: boolean = await StoreHub.get().deleteServerRecord(srv.id);
    if (wasMatchingUrl) {
      const nextActive: ServerProfile | null = this.session.getActiveServer();
      this.serverUrl = nextActive !== null ? nextActive.baseUrl : '';
    }
    if (wasActive && !this.session.authenticated && !this.session.localPreviewMode) {
      AppRouter.get().clear(false);
    }
  }

  private isServerActive(srv: ServerProfile): boolean {
    return srv.id === this.session.activeServerId;
  }

  private isServerConnected(srv: ServerProfile): boolean {
    return srv.id === this.session.activeServerId && this.session.authenticated && this.session.online;
  }

  private resolveServerStatusIcon(srv: ServerProfile): string {
    if (this.isServerConnected(srv)) {
      return 'circle_check';
    }
    if (this.isServerActive(srv) && !this.session.online) {
      return 'shield_alert';
    }
    return 'server';
  }

  private resolveServerStatusColor(srv: ServerProfile): string {
    if (this.isServerConnected(srv)) {
      return this.theme.success;
    }
    if (this.isServerActive(srv) && !this.session.online) {
      return this.theme.warning;
    }
    return this.theme.textTertiary;
  }

  private resolveServerBadgeLabel(srv: ServerProfile): string {
    if (!this.isServerActive(srv)) {
      return '';
    }
    if (this.session.authenticated && this.session.online) {
      return '已连接';
    }
    if (this.session.authenticated && !this.session.online) {
      return '离线';
    }
    return '上次使用';
  }

  private resolveServerBadgeColor(srv: ServerProfile): string {
    if (this.isServerConnected(srv)) {
      return this.theme.success;
    }
    if (this.isServerActive(srv) && this.session.authenticated && !this.session.online) {
      return this.theme.textSecondary;
    }
    return this.theme.textTertiary;
  }

  private resolveServerBadgeBg(srv: ServerProfile): string {
    if (this.isServerConnected(srv)) {
      return this.theme.successSoft;
    }
    return this.theme.subtle;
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
  private renderServerHistoryMenu(srv: ServerProfile) {
    Menu() {
      MenuItem(this.renderDeleteServerMenuRow())
        .onClick(() => {
          this.deleteSavedServer(srv).catch(() => {});
        })
    }
  }

  build() {
    Scroll() {
      Column({ space: NuonuoSpace.LG }) {
        // Saved server connection history (tap to switch/fill, long-press to delete)
        if (this.session.servers.length > 0) {
          Column({ space: NuonuoSpace.SM }) {
            Row() {
              Text('历史连接记录')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
              Blank()
              Text('长按删除')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(11.5))
                .fontColor(this.theme.textTertiary)
            }
            .width('100%')

            Column({ space: 6 }) {
              ForEach(this.session.servers, (srv: ServerProfile) => {
                Row({ space: 10 }) {
                  LucideIcon({
                    name: this.resolveServerStatusIcon(srv),
                    iconSize: 15,
                    tintColor: this.resolveServerStatusColor(srv)
                  })

                  Column({ space: 2 }) {
                    Row({ space: 6 }) {
                      Text((srv.name || srv.hostLabel || '糯糯服务').trim())
                        .fontFamily(NuonuoFont.SANS)
                        .fontSize(this.theme.fs(14))
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.theme.textPrimary)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .constraintSize({ minWidth: 0 })
                        .flexShrink(1)
                      if (this.isServerActive(srv)) {
                        Text(this.resolveServerBadgeLabel(srv))
                          .fontFamily(NuonuoFont.SANS)
                          .fontSize(this.theme.fs(10.5))
                          .fontWeight(FontWeight.Medium)
                          .fontColor(this.resolveServerBadgeColor(srv))
                          .padding({ left: 7, right: 7, top: 2, bottom: 2 })
                          .backgroundColor(this.resolveServerBadgeBg(srv))
                          .borderRadius(NuonuoRadius.PILL)
                          .flexShrink(0)
                      }
                    }
                    .width('100%')
                    .alignItems(VerticalAlign.Center)

                    Text(srv.baseUrl)
                      .fontFamily(NuonuoFont.SANS)
                      .fontSize(this.theme.fs(12))
                      .fontColor(this.theme.textSecondary)
                      .fontFeature(NuonuoFont.TABULAR_NUMS)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)

                  if (this.switchingServerId === srv.id) {
                    LoadingProgress()
                      .width(16)
                      .height(16)
                      .color(this.theme.textSecondary)
                      .flexShrink(0)
                  } else {
                    LucideIcon({ name: 'chevron_right', iconSize: 15, tintColor: this.theme.textTertiary })
                  }
                }
                .id(`nuonuo_server_history_${srv.id}`)
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 12, right: 12, top: 10, bottom: 10 })
                .backgroundColor(this.isServerActive(srv) ? this.theme.activeNeutralBg : this.theme.subtle)
                .borderRadius(NuonuoRadius.MD)
                .border({
                  width: 0.85,
                  color: this.isServerActive(srv) ? this.theme.activeNeutralBorder : this.theme.hairline
                })
                .alignItems(VerticalAlign.Center)
                .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
                .onClick(() => {
                  this.selectSavedServer(srv).catch(() => {});
                })
                .bindContextMenu(this.renderServerHistoryMenu(srv), ResponseType.LongPress)
              }, (srv: ServerProfile) => `${srv.id}_${srv.baseUrl}_${srv.id === this.session.activeServerId}_${this.session.authenticated}_${this.session.online}`)
            }
            .width('100%')
          }
          .width('100%')
          .padding(NuonuoSpace.BASE)
          .backgroundColor(this.theme.card)
          .borderRadius(NuonuoRadius.LG)
          .border({ width: 0.65, color: this.theme.hairline })
        }

        // Server URL card
        Column({ space: NuonuoSpace.MD }) {
          Row({ space: NuonuoSpace.SM }) {
            Text('服务端地址')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
            Blank()
            Row({ space: 4 }) {
              LucideIcon({ name: 'scan_line', iconSize: 15, tintColor: this.theme.textSecondary })
              Text('扫一扫填充')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 9, right: 12, top: 6, bottom: 6 })
            .backgroundColor(this.theme.subtle)
            .borderRadius(NuonuoRadius.PILL)
            .border({ width: 0.85, color: this.theme.hairline })
            .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
            .accessibilityText('扫码填充服务端地址与配对码')
            .responseRegion({ x: -4, y: -10, width: '108%', height: 48 })
            .onClick(() => {
              this.runScan();
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Row({ space: NuonuoSpace.SM }) {
            TextInput({
              text: this.serverUrl,
              placeholder: 'http://192.168.1.10:7420 或 https://...'
            })
              .layoutWeight(1)
              .constraintSize({ minHeight: 48 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
              .border({ width: 0.85, color: this.theme.hairline })
              .keyboardAppearance(this.theme.isDark ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE)
              .onChange((val: string) => {
                if (val !== this.serverUrl) {
                  this.serverUrl = val;
                  this.lastSubmitFailed = false;
                }
              })

            Button() {
              Stack({ alignContent: Alignment.Center }) {
                Text('探测中')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .visibility(this.probing ? Visibility.Visible : Visibility.Hidden)
                Text('探测')
                  .fontFamily(NuonuoFont.SANS)
                  .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme.textPrimary)
                  .visibility(this.probing ? Visibility.Hidden : Visibility.Visible)
              }
              .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            }
            .type(ButtonType.Capsule)
            .constraintSize({ minHeight: 48 })
            .flexShrink(0)
            .backgroundColor(this.theme.subtle)
            .border({ width: 0.85, color: this.theme.borderStrong })
            .enabled(!this.probing && this.serverUrl.trim().length > 0)
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.probeServer();
            })
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          if (this.probeInfo !== null) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'check', iconSize: 15, tintColor: this.theme.success })
              Text(`已连通 ${this.probeInfo.server.name}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.success)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.theme.successSoft)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.85, color: this.theme.successBorder })
          }
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        // Auth method card
        Column({ space: NuonuoSpace.BASE }) {
          TabSegmentButtonV2({
            items: this.authModeItems,
            selectedIndex: this.authTabIndex,
            $selectedIndex: (idx: number) => {
              this.authTabIndex = idx;
              this.errorText = '';
              this.lastSubmitFailed = false;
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

          if (this.authTabIndex === 0) {
            Column({ space: 6 }) {
              Text('配对码')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
              TextInput({
                text: this.pairCode,
                placeholder: 'XXXX-XXXX'
              })
                .constraintSize({ minHeight: 48 })
                .fontSize(this.theme.fs(16))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .border({ width: 0.85, color: this.theme.hairline })
                .keyboardAppearance(this.theme.isDark ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE)
                .onChange((val: string) => {
                  const formatted: string = PairUriParser.formatPairingCode(val);
                  if (formatted !== this.pairCode) {
                    this.pairCode = formatted;
                    this.lastSubmitFailed = false;
                  }
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          } else {
            Column({ space: 6 }) {
              Text('密码')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
              TextInput({
                text: this.password,
                placeholder: '输入服务端密码'
              })
                .type(InputType.Password)
                .constraintSize({ minHeight: 48 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .border({ width: 0.85, color: this.theme.hairline })
                .keyboardAppearance(this.theme.isDark ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE)
                .onChange((val: string) => {
                  if (val !== this.password) {
                    this.password = val;
                    this.lastSubmitFailed = false;
                  }
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          Column({ space: 6 }) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'smartphone', iconSize: 15, tintColor: this.theme.textSecondary })
              Text('自定义设备名称（可选）')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textSecondary)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              LucideIcon({
                name: this.showDeviceNameField ? 'chevron_up' : 'chevron_down',
                iconSize: 14,
                tintColor: this.theme.textTertiary
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 44 })
            .padding({ left: 2, right: 2, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .responseRegion({ x: 0, y: -2, width: '100%', height: 48 })
            .accessibilityText(this.showDeviceNameField ? '收起自定义设备名称' : '展开自定义设备名称')
            .clickEffect(NuonuoMotion.clickCard(this.session.reduceMotion))
            .onClick(() => {
              NuonuoMotion.animateV2(
                this.getUIContext(),
                NuonuoMotion.snappySpring(this.session.reduceMotion),
                () => {
                  this.showDeviceNameField = !this.showDeviceNameField;
                }
              );
            })

            if (this.showDeviceNameField) {
              TextInput({
                text: this.deviceName,
                placeholder: '默认使用本机型号'
              })
                .constraintSize({ minHeight: 46 })
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .border({ width: 0.85, color: this.theme.hairline })
                .keyboardAppearance(this.theme.isDark ? KeyboardAppearance.DARK_IMMERSIVE : KeyboardAppearance.LIGHT_IMMERSIVE)
                .transition(NuonuoMotion.drawerRevealTransition(this.session.reduceMotion))
                .onChange((val: string) => {
                  this.deviceName = val;
                })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          if (this.errorText.length > 0) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'shield_alert', iconSize: 16, tintColor: this.theme.danger })
              Text(this.errorText)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.danger)
                .layoutWeight(1)
            }
            .width('100%')
            .padding(NuonuoSpace.MD)
            .backgroundColor(this.theme.dangerSoft)
            .borderRadius(NuonuoRadius.SM)
            .border({ width: 0.85, color: this.theme.dangerBorder })
          }

          Button() {
            Stack({ alignContent: Alignment.Center }) {
              Text('连接中…')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
                .visibility(this.submitting ? Visibility.Visible : Visibility.Hidden)
              Text('重试连接')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
                .visibility(!this.submitting && this.lastSubmitFailed ? Visibility.Visible : Visibility.Hidden)
              Text('连接')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
                .visibility(!this.submitting && !this.lastSubmitFailed ? Visibility.Visible : Visibility.Hidden)
            }
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
          }
          .type(ButtonType.Capsule)
          .width('100%')
          .constraintSize({ minHeight: 50 })
          .backgroundColor(this.theme.brand)
          .enabled(!this.submitting && this.serverUrl.trim().length > 0)
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.submit();
          })
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })
      }
      .width('100%')
      .constraintSize({ maxWidth: this.embedded ? 680 : 560 })
      .padding({
        left: this.embedded ? 28 : NuonuoSpace.BASE,
        right: this.embedded ? 28 : NuonuoSpace.BASE,
        top: this.embedded ? NuonuoSpace.BASE : (64 + this.winUtil.topSafeAreaVp),
        bottom: 40 + this.winUtil.bottomSafeAreaVp
      })
    }
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .clip(true)
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.canvas)
  }
}

/**
 * Secondary HdsNavDestination page wrapper for ConnectServerContent.
 */
@ComponentV2
export struct ConnectServerDestination {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Param title: string = '连接服务端';
  @Event onFinish: () => void = () => {
    AppRouter.get().pop();
  };

  build() {
    HdsNavDestination() {
      ConnectServerContent({
        onConnected: () => {
          this.onFinish();
        }
      })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      content: {
        title: {
          mainTitle: this.title
        }
      },
      style: buildHdsTitleBarStyle(this.theme)
    })
    .backgroundColor(this.theme.canvas)
  }
}
