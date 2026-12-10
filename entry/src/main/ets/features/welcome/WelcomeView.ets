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
import { NuonuoMotion } from '../../shared/theme/NuonuoMotion';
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
  @Local private heroVisible: boolean = false;
  @Local private titleVisible: boolean = false;
  @Local private actionsVisible: boolean = false;
  private readonly welcomeStack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    if (this.session.pendingPairUri.length > 0) {
      this.welcomeStack.pushPathByName(WELCOME_CONNECT_ROUTE, null, false);
    }
    this.playEntranceChoreography();
  }

  private playEntranceChoreography(): void {
    try {
      if (this.session.reduceMotion) {
        this.getUIContext().animateTo(
          { duration: NuonuoMotion.DURATION_REDUCED_MS, curve: Curve.EaseOut },
          () => {
            this.heroVisible = true;
            this.titleVisible = true;
            this.actionsVisible = true;
          }
        );
        return;
      }
      this.getUIContext().animateTo(
        { curve: NuonuoMotion.gentleSpring(false).curve, delay: 0 },
        () => {
          this.heroVisible = true;
        }
      );
      this.getUIContext().animateTo(
        { curve: NuonuoMotion.gentleSpring(false).curve, delay: 70 },
        () => {
          this.titleVisible = true;
        }
      );
      this.getUIContext().animateTo(
        { curve: NuonuoMotion.gentleSpring(false).curve, delay: 130 },
        () => {
          this.actionsVisible = true;
        }
      );
    } catch (err) {
      this.heroVisible = true;
      this.titleVisible = true;
      this.actionsVisible = true;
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
      NuonuoMotion.haptic('success', this.session.reduceMotion);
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

        // Center hero: Figma v27 104x104 porcelain white medallion + official Mochi + 28fp serif greeting
        Column({ space: 28 }) {
          Stack({ alignContent: Alignment.Center }) {
            MochiMascot({
              status: this.scanning || this.session.connecting ? MochiStatus.WORKING : MochiStatus.IDLE,
              orbSize: 58,
              enableGlow: true,
              reduceMotion: this.session.reduceMotion
            })
          }
          .width(104)
          .height(104)
          .borderRadius(52)
          .backgroundColor(this.theme.topBarButtonBg)
          .border({ width: 0.85, color: this.theme.hairline })
          .shadow(this.theme.floatingShadow())
          .opacity(this.heroVisible ? 1 : 0)
          .scale(this.heroVisible || this.session.reduceMotion ? { x: 1, y: 1 } : { x: 0.92, y: 0.92 })
          .translate({ y: this.heroVisible || this.session.reduceMotion ? 0 : 10 })

          Column({ space: 10 }) {
            Text('你好，我是糯糯')
              .fontFamily(NuonuoFont.SERIF)
              .fontSize(this.theme.fs(28))
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme.textPrimary)
              .lineHeight(this.theme.fs(38))

            Text('连接你的糯糯服务')
              .fontFamily(NuonuoFont.SANS)
              .fontSize(this.theme.fs(14.5))
              .fontColor(this.theme.textSecondary)
              .textAlign(TextAlign.Center)
          }
          .alignItems(HorizontalAlign.Center)
          .opacity(this.titleVisible ? 1 : 0)
          .translate({ y: this.titleVisible || this.session.reduceMotion ? 0 : 8 })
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

        // Action deck (Figma 01_Welcome: 50vp primary coral pill + pure white bordered iconless secondary pill)
        Column({ space: NuonuoSpace.MD }) {
          Button() {
            Row({ space: NuonuoSpace.SM }) {
              LucideIcon({ name: 'scan_line', iconSize: 18, tintColor: this.theme.onBrand })
              Text(this.scanning || this.session.connecting ? '正在连接…' : '扫码配对')
                .fontFamily(NuonuoFont.SANS)
                .fontSize(this.theme.fs(15))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme.onBrand)
            }
            .alignItems(VerticalAlign.Center)
            .padding({ left: 16, right: 20, top: 12, bottom: 12 })
          }
          .type(ButtonType.Capsule)
          .width('100%')
          .constraintSize({ minHeight: 50 })
          .backgroundColor(this.theme.brand)
          .enabled(!this.scanning && !this.session.connecting)
          .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
          .onClick(() => {
            this.launchQrPairing();
          })

          Button('手动连接')
            .type(ButtonType.Capsule)
            .width('100%')
            .constraintSize({ minHeight: 50 })
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(14.5))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.textPrimary)
            .backgroundColor(this.theme.card)
            .border({ width: 0.85, color: this.theme.hairline })
            .shadow(this.theme.cardShadow())
            .clickEffect(NuonuoMotion.clickButton(this.session.reduceMotion))
            .onClick(() => {
              this.welcomeStack.pushPathByName(WELCOME_CONNECT_ROUTE, null, true);
            })

          // Subtle opt-in local visual preview entry (defaults strictly to false)
          Text('本地预览')
            .fontFamily(NuonuoFont.SANS)
            .fontSize(this.theme.fs(12.5))
            .fontColor(this.theme.textTertiary)
            .textAlign(TextAlign.Center)
            .align(Alignment.Center)
            .constraintSize({ minWidth: 48, minHeight: 48 })
            .padding({ top: 10, bottom: 10, left: 16, right: 16 })
            .clickEffect(NuonuoMotion.clickIcon(this.session.reduceMotion))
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
        .opacity(this.actionsVisible ? 1 : 0)
        .translate({ y: this.actionsVisible || this.session.reduceMotion ? 0 : 6 })
      }
      .width('100%')
      .height('100%')
      .padding({ top: WindowUtil.get().topSafeAreaVp })
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: this.theme.canvasGradientColors()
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
