import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import {
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2
} from '@kit.ArkUI';
import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { AuthMethodsResponse } from '../../core/api/Models';
import { PairUriParser, ParsedPairUri } from '../../core/auth/PairUriParser';
import { AppRouter } from '../../core/router/AppRouter';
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
  @Event onConnected: () => void = () => {};

  @Local private serverUrl: string = '';
  @Local private pairCode: string = '';
  @Local private password: string = '';
  @Local private deviceName: string = '';
  @Local private authTabIndex: number = 0; // 0 = 配对码, 1 = Owner 密码
  @Local private probing: boolean = false;
  @Local private submitting: boolean = false;
  @Local private probeInfo: AuthMethodsResponse | null = null;
  @Local private errorText: string = '';

  private readonly session: SessionStore = StoreHub.get().session;
  private readonly authModeItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '配对码' },
    { text: 'Owner 密码' }
  ]);

  aboutToAppear(): void {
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
      this.session.showSnack('已成功连接到糯糯服务端', 'success');
      this.onConnected();
    } catch (err) {
      this.errorText = err instanceof Error ? err.message : '连接失败，请核对地址与凭证';
    } finally {
      this.submitting = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: NuonuoSpace.LG }) {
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
              LucideIcon({ name: 'scan_line', iconSize: 15, tintColor: this.theme.brand })
              Text('扫一扫填充')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.brand)
            }
            .padding({ left: 10, right: 10, top: 6, bottom: 6 })
            .backgroundColor(this.theme.brandSoft)
            .borderRadius(NuonuoRadius.PILL)
            .onClick(() => {
              this.runScan();
            })
          }
          .width('100%')

          Row({ space: NuonuoSpace.SM }) {
            TextInput({
              text: this.serverUrl,
              placeholder: 'http://192.168.1.10:7420 或 https://...'
            })
              .layoutWeight(1)
              .height(48)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
              .onChange((val: string) => {
                this.serverUrl = val;
              })

            Button(this.probing ? '探测中' : '探测')
              .type(ButtonType.Capsule)
              .height(48)
              .padding({ left: 16, right: 16 })
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .backgroundColor(this.theme.subtle)
              .enabled(!this.probing && this.serverUrl.trim().length > 0)
              .onClick(() => {
                this.probeServer();
              })
          }
          .width('100%')

          if (this.probeInfo !== null) {
            Row({ space: 8 }) {
              LucideIcon({ name: 'check', iconSize: 15, tintColor: this.theme.success })
              Text(`已连通 ${this.probeInfo.server.name} v${this.probeInfo.server.version} · Protocol ${this.probeInfo.protocol}`)
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.success)
                .fontFeature(NuonuoFont.TABULAR_NUMS)
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(this.theme.successSoft)
            .borderRadius(NuonuoRadius.SM)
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
            },
            buttonBackgroundColor: safeColorMetrics(this.theme.subtle),
            itemSelectedBackgroundColor: safeColorMetrics(this.theme.card),
            itemFontColor: safeColorMetrics(this.theme.textSecondary),
            itemSelectedFontColor: safeColorMetrics(this.theme.textPrimary),
            buttonBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL),
            itemBorderRadius: LengthMetrics.vp(NuonuoRadius.PILL)
          })

          if (this.authTabIndex === 0) {
            Column({ space: 6 }) {
              Text('一次性配对码')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
              TextInput({
                text: this.pairCode,
                placeholder: 'XXXX-XXXX（在服务端执行 nuonuo pair 获取）'
              })
                .height(48)
                .fontSize(this.theme.fs(16))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .onChange((val: string) => {
                  this.pairCode = PairUriParser.formatPairingCode(val);
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          } else {
            Column({ space: 6 }) {
              Text('Owner 密码')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
                .fontColor(this.theme.textSecondary)
              TextInput({
                text: this.password,
                placeholder: '输入服务端设置的 Owner 密码'
              })
                .type(InputType.Password)
                .height(48)
                .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
                .fontColor(this.theme.textPrimary)
                .placeholderColor(this.theme.textTertiary)
                .backgroundColor(this.theme.subtle)
                .borderRadius(NuonuoRadius.SM)
                .onChange((val: string) => {
                  this.password = val;
                })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }

          Column({ space: 6 }) {
            Text('本机设备名称（可选）')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.textSecondary)
            TextInput({
              text: this.deviceName,
              placeholder: '留空自动使用系统机型名称'
            })
              .height(46)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textPrimary)
              .placeholderColor(this.theme.textTertiary)
              .backgroundColor(this.theme.subtle)
              .borderRadius(NuonuoRadius.SM)
              .onChange((val: string) => {
                this.deviceName = val;
              })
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
          }

          Button(this.submitting ? '正在建立安全会话…' : '立即连接')
            .type(ButtonType.Capsule)
            .width('100%')
            .height(50)
            .fontSize(this.theme.fs(15))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.onBrand)
            .backgroundColor(this.theme.brand)
            .enabled(!this.submitting && this.serverUrl.trim().length > 0)
            .onClick(() => {
              this.submit();
            })
        }
        .width('100%')
        .padding(NuonuoSpace.BASE)
        .backgroundColor(this.theme.card)
        .borderRadius(NuonuoRadius.LG)
        .border({ width: 0.65, color: this.theme.hairline })

        Text('刷新令牌由鸿蒙 Asset Store 硬件隔离加密保存，短期访问令牌仅驻留内存。')
          .fontFamily(NuonuoFont.SANS)
          .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
          .fontColor(this.theme.textTertiary)
          .textAlign(TextAlign.Center)
          .width('100%')
      }
      .width('100%')
      .constraintSize({ maxWidth: 560 })
      .padding({
        left: NuonuoSpace.BASE,
        right: NuonuoSpace.BASE,
        top: 64 + WindowUtil.get().topSafeAreaVp,
        bottom: 40 + WindowUtil.get().bottomSafeAreaVp
      })
    }
    .scrollBar(BarState.Off)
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
      content: {
        title: {
          mainTitle: this.title
        }
      },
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
  }
}
