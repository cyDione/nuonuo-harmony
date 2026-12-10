import { window } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'WindowUtil';
const UNFOLDED_BREAKPOINT_VP: number = 600;

/**
 * Pure window-size breakpoint, safe-area, and keyboard observer for HarmonyOS API 26.
 * Strictly avoids deviceType / isFoldable() hardcoding; adapts cleanly to >= 600vp unfolded layout.
 */
@ObservedV2
export class WindowUtil {
  private static instance: WindowUtil | null = null;

  @Trace public windowWidthVp: number = 390;
  @Trace public windowHeightVp: number = 844;
  @Trace public isUnfolded: boolean = false;
  @Trace public topSafeAreaVp: number = 44;
  @Trace public bottomSafeAreaVp: number = 28;
  @Trace public keyboardHeightVp: number = 0;
  @Trace public keyboardDurationMs: number = 220;
  @Trace public isKeyboardOpen: boolean = false;
  @Trace public isSystemDark: boolean = false;
  @Trace public chatSideBarWidthVp: number = 256;

  private mainWindow: window.Window | null = null;
  private uiContext: UIContext | null = null;

  public static get(): WindowUtil {
    if (WindowUtil.instance === null) {
      WindowUtil.instance = new WindowUtil();
    }
    return WindowUtil.instance;
  }

  public updateColorMode(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK) {
      this.isSystemDark = true;
    } else if (colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
      this.isSystemDark = false;
    }
  }

  public setChatSideBarWidth(widthVp: number): void {
    if (!Number.isFinite(widthVp) || widthVp < 200 || widthVp > 480) {
      return;
    }
    const rounded: number = Math.round(widthVp * 10) / 10;
    if (Math.abs(this.chatSideBarWidthVp - rounded) >= 0.5) {
      this.chatSideBarWidthVp = rounded;
    }
  }

  public attachWindow(win: window.Window): void {
    this.detach();
    this.mainWindow = win;
    try {
      this.uiContext = win.getUIContext();
    } catch (err) {
      this.uiContext = null;
    }

    try {
      const props: window.WindowProperties = win.getWindowProperties();
      this.applyWindowSizePx(props.windowRect.width, props.windowRect.height);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Initial getWindowProperties failed');
    }

    this.refreshAvoidAreas(win);

    try {
      win.on('windowSizeChange', (size: window.Size) => {
        this.applyWindowSizePx(size.width, size.height);
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to bind windowSizeChange');
    }

    try {
      win.on('avoidAreaChange', (data: window.AvoidAreaOptions) => {
        this.applyAvoidArea(data.type, data.area);
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to bind avoidAreaChange');
    }

    try {
      win.on('keyboardHeightChange', (heightPx: number) => {
        const vp: number = this.toVp(heightPx);
        this.keyboardHeightVp = Math.max(0, vp);
        this.isKeyboardOpen = this.keyboardHeightVp > 24;
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'Failed to bind keyboardHeightChange');
    }

    try {
      win.on('keyboardWillShow', (info: window.KeyboardInfo) => {
        const cfgDur: number | undefined = info.config !== undefined ? info.config.duration : undefined;
        const dur: number = cfgDur !== undefined && cfgDur > 0 ? cfgDur : 220;
        this.keyboardDurationMs = dur;
        const vp: number = this.toVp(info.endRect.height);
        if (vp > 0) {
          this.keyboardHeightVp = vp;
          this.isKeyboardOpen = true;
        }
      });
      win.on('keyboardWillHide', (info: window.KeyboardInfo) => {
        const cfgDur: number | undefined = info.config !== undefined ? info.config.duration : undefined;
        const dur: number = cfgDur !== undefined && cfgDur > 0 ? cfgDur : 200;
        this.keyboardDurationMs = dur;
        this.keyboardHeightVp = 0;
        this.isKeyboardOpen = false;
      });
    } catch (err) {
      // Optional on devices returning 801; keyboardHeightChange covers all devices
    }
  }

  public captureUiContext(ctx: UIContext): void {
    this.uiContext = ctx;
    if (this.mainWindow !== null) {
      try {
        const props: window.WindowProperties = this.mainWindow.getWindowProperties();
        this.applyWindowSizePx(props.windowRect.width, props.windowRect.height);
      } catch (err) {
        // ignore
      }
      this.refreshAvoidAreas(this.mainWindow);
    }
  }

  public syncSystemBarStyle(isDark: boolean): void {
    if (this.mainWindow === null) {
      return;
    }
    const barProps: window.SystemBarProperties = {
      statusBarColor: '#00000000',
      navigationBarColor: '#00000000',
      statusBarContentColor: isDark ? '#F4F4F5' : '#14151A',
      navigationBarContentColor: isDark ? '#F4F4F5' : '#14151A'
    };
    this.mainWindow.setWindowSystemBarProperties(barProps).catch((err: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}d', err.code ?? -1);
    });
  }

  public detach(): void {
    if (this.mainWindow === null) {
      return;
    }
    const win: window.Window = this.mainWindow;
    this.mainWindow = null;
    try {
      win.off('windowSizeChange');
      win.off('avoidAreaChange');
      win.off('keyboardHeightChange');
      win.off('keyboardWillShow');
      win.off('keyboardWillHide');
    } catch (err) {
      // ignore cleanup errors
    }
  }

  private refreshAvoidAreas(win: window.Window): void {
    try {
      const sysArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      this.applyAvoidArea(window.AvoidAreaType.TYPE_SYSTEM, sysArea);
    } catch (err) {
      // ignore
    }
    try {
      const navArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.applyAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR, navArea);
    } catch (err) {
      // ignore
    }
  }

  private applyAvoidArea(areaType: window.AvoidAreaType, area: window.AvoidArea): void {
    if (areaType === window.AvoidAreaType.TYPE_SYSTEM) {
      this.topSafeAreaVp = Math.max(0, this.toVp(area.topRect.height));
    } else if (areaType === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
      this.bottomSafeAreaVp = Math.max(0, this.toVp(area.bottomRect.height));
    }
  }

  private applyWindowSizePx(widthPx: number, heightPx: number): void {
    if (widthPx <= 0 || heightPx <= 0) {
      return;
    }
    const wVp: number = this.toVp(widthPx);
    const hVp: number = this.toVp(heightPx);
    if (wVp > 0) {
      this.windowWidthVp = wVp;
      this.isUnfolded = wVp >= UNFOLDED_BREAKPOINT_VP;
    }
    if (hVp > 0) {
      this.windowHeightVp = hVp;
    }
  }

  private toVp(px: number): number {
    if (px <= 0) {
      return 0;
    }
    if (this.uiContext !== null) {
      return Math.round(this.uiContext.px2vp(px) * 10) / 10;
    }
    return Math.round((px / 3.0) * 10) / 10;
  }
}
