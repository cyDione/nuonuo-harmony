import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { KeyboardAvoidMode, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { StoreHub } from '../core/store/StoreHub';
import { WindowUtil } from '../shared/layout/WindowUtil';

const DOMAIN: number = 0x0000;
const TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  public onCreate(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'setColorMode skipped');
    }
    WindowUtil.get().updateColorMode(this.context.config.colorMode);
    this.inspectIncomingWant(want);
  }

  public onNewWant(want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onNewWant');
    this.inspectIncomingWant(want);
  }

  public onConfigurationUpdate(newConfig: Configuration): void {
    WindowUtil.get().updateColorMode(newConfig.colorMode);
    StoreHub.get().session.recomputeTheme();
  }

  public onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageCreate');
    windowStage.getMainWindow()
      .then((mainWindow: window.Window) => {
        mainWindow.setWindowLayoutFullScreen(true).catch((err: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'setWindowLayoutFullScreen failed: %{public}d', err.code ?? -1);
        });
        WindowUtil.get().attachWindow(mainWindow);
        WindowUtil.get().syncSystemBarStyle(StoreHub.get().session.isDarkQuietMode);
      })
      .catch((err: BusinessError) => {
        hilog.warn(DOMAIN, TAG, 'getMainWindow failed: %{public}d', err.code ?? -1);
      });

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err && err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load pages/Index: %{public}d', err.code);
        return;
      }
      windowStage.getMainWindow()
        .then((mainWindow: window.Window) => {
          try {
            const uiCtx = mainWindow.getUIContext();
            uiCtx.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
            WindowUtil.get().captureUiContext(uiCtx);
          } catch (uiErr) {
            // ignore
          }
          StoreHub.get().session.recomputeTheme();
        })
        .catch(() => {});
      StoreHub.get().bootstrap(this.context).catch((bootErr: Object) => {
        hilog.warn(DOMAIN, TAG, 'StoreHub bootstrap completed with warning: %{public}s', String(bootErr));
      });
    });
  }

  public onWindowStageDestroy(): void {
    WindowUtil.get().detach();
  }

  public onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground');
    StoreHub.get().onForeground();
  }

  public onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground');
    StoreHub.get().onBackground();
  }

  private inspectIncomingWant(want: Want): void {
    if (want.uri && want.uri.length > 0) {
      StoreHub.get().handleIncomingPairUri(want.uri);
    }
  }
}
