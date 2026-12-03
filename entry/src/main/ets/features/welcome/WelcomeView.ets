import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { MochiStatus } from '../../core/api/Models';
import { PairUriParser, ParsedPairUri } from '../../core/auth/PairUriParser';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { LucideIcon } from '../../shared/components/LucideIcon';
import { MochiMascot } from '../../shared/components/MochiMascot';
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
import { ConnectServerDestination } from './ConnectServerView';

const WELCOME_CONNECT_ROUTE: string = 'welcome_connect';

/**
 * Unpaired cold-start welcome screen.
 * Crisp Porcelain White daylight (#FFFFFF -> #F6F7FA) / Grok OLED (#000000) quiet aesthetic.
 * Zero demo data pollution: primary path leads strictly to ScanKit pairing or manual server connection.
 */
@ComponentV2
export struct WelcomeView {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private scanning: boolean = false;
  @Local private inlineError: string = '';
  private readonly welcomeStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    if (this.session.pendingPairUri.length > 0) {
      this.welcomeStack.pushPathByName(WELCOME_CONNECT_ROUTE, null, false);
    }
  }

  @Monitor('session.pendingPairUri')
  onPendingPairUri(): void {
    if (this.session.pendingPairUri.length > 0 && this.welcomeStack.size() === 0) {
      this.welcomeStack.pushPathByName(WELCOME_CONNECT_ROUTE, null, true);
    }
  }

  private async launchQrPairing(): Promise<void> {
    if (this.scanning) {
      return;
    }
    this.inlineError = '';
    this.scanning = true;
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE],
      enableMultiMode: false,
      enableAlbum: true
    };
    try {
      const hostCtx: common.Context | undefined = this.getUIContext().getHostContext();
      if (hostCtx === undefined) {
        this.inlineError = '无法获取当前页面上下文，请改用手动连接';
        return;
      }
      const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(hostCtx, options);
      const parsed: ParsedPairUri | null = PairUriParser.parse(result.originalValue ?? '');
      if (parsed === null) {
        this.inlineError = '二维码不是有效的糯糯配对链接，请改用手动连接';
        return;
      }
      await StoreHub.get().pairWithCode(parsed.serverUrl, parsed.code);
      this.session.showSnack('扫码配对成功', 'success');
    } catch (err) {
      const be: BusinessError = err as BusinessError;
      if (be.code !== 1000500002) {
        this.inlineError = err instanceof Error ? err.message : '扫码配对未完成，可尝试手动输入地址';
      }
    } finally {
      this.scanning = false;
    }
  }

  @Builder
  private welcomeRouteBuilder(name: string) {
    if (name === WELCOME_CONNECT_ROUTE) {
      ConnectServerDestination({
        title: '手动连接服务端',
        onFinish: () => {
          this.welcomeStack.clear(false);
        }
      })
    }
  }

  build() {
    HdsNavigation(this.welcomeStack) {
      Column() {
        Blank()

        // Center hero: official Mochi + serif greeting
        Column({ space: NuonuoSpace.LG }) {
          MochiMascot({
            status: this.scanning || this.session.connecting ? MochiStatus.WORKING : MochiStatus.IDLE,
            orbSize: 108,
            enableGlow: true,
            reduceMotion: this.session.reduceMotion
          })

          Column({ space: 10 }) {
            Text('你好，我是糯糯')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(NuonuoTypeScale.HERO_SERIF))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .lineHeight(this.theme.fs(NuonuoTypeScale.HERO_LINE_HEIGHT))

            Text('随身连接的自托管个人 AI 伴侣\n对话、审批与日常进度尽在掌心')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.LABEL))
              .fontColor(this.theme.textSecondary)
              .lineHeight(this.theme.fs(22))
              .textAlign(TextAlign.Center)
          }
          .alignItems(HorizontalAlign.Center)
        }
        .alignItems(HorizontalAlign.Center)
        .padding({ left: NuonuoSpace.XL, right: NuonuoSpace.XL })

        if (this.inlineError.length > 0 || this.session.authError.length > 0) {
          Row({ space: 8 }) {
            LucideIcon({ name: 'shield_alert', iconSize: 16, tintColor: this.theme.danger })
            Text(this.inlineError.length > 0 ? this.inlineError : this.session.authError)
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
              .fontColor(this.theme.danger)
              .layoutWeight(1)
          }
          .width('100%')
          .constraintSize({ maxWidth: 360 })
          .margin({ top: NuonuoSpace.LG })
          .padding(NuonuoSpace.MD)
          .backgroundColor(this.theme.dangerSoft)
          .borderRadius(NuonuoRadius.MD)
        }

        Blank()

        // Action deck
        Column({ space: NuonuoSpace.MD }) {
          Button() {
            Row({ space: NuonuoSpace.SM }) {
              LucideIcon({ name: 'scan_line', iconSize: 18, tintColor: this.theme.onBrand })
              Text(this.scanning || this.session.connecting ? '正在配对连接…' : '扫码配对')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15.5))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
            }
          }
          .type(ButtonType.Capsule)
          .width('100%')
          .height(52)
          .backgroundColor(this.theme.brand)
          .enabled(!this.scanning && !this.session.connecting)
          .onClick(() => {
            this.launchQrPairing();
          })

          Button() {
            Row({ space: NuonuoSpace.SM }) {
              LucideIcon({ name: 'server', iconSize: 18, tintColor: this.theme.textPrimary })
              Text('手动输入地址或密码')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.textPrimary)
            }
          }
          .type(ButtonType.Capsule)
          .width('100%')
          .height(50)
          .backgroundColor(this.theme.subtle)
          .border({ width: 0.65, color: this.theme.hairline })
          .onClick(() => {
            this.welcomeStack.pushPathByName(WELCOME_CONNECT_ROUTE, null, true);
          })

          // Subtle opt-in local visual preview entry (defaults strictly to false)
          Text('先本地预览界面')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(NuonuoTypeScale.CAPTION))
            .fontColor(this.theme.textTertiary)
            .padding({ top: 10, bottom: 8, left: 16, right: 16 })
            .onClick(() => {
              this.session.setLocalPreviewMode(true);
            })
        }
        .width('100%')
        .constraintSize({ maxWidth: 380 })
        .padding({
          left: NuonuoSpace.XL,
          right: NuonuoSpace.XL,
          bottom: 24 + WindowUtil.get().bottomSafeAreaVp
        })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .padding({ top: WindowUtil.get().topSafeAreaVp })
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [
          [this.theme.canvasGlow, 0.0],
          [this.theme.canvas, 1.0]
        ]
      })
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideTitleBar(true)
    .hideToolBar(true)
    .navDestination(this.welcomeRouteBuilder)
    .width('100%')
    .height('100%')
  }
}
