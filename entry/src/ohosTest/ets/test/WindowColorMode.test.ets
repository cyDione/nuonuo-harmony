import { describe, expect, it } from '@ohos/hypium';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { WindowUtil } from '../../../main/ets/shared/layout/WindowUtil';

function withRestoredSingletonColorMode(run: (win: WindowUtil) => void): void {
  const win: WindowUtil = WindowUtil.get();
  const savedIsSystemDark: boolean = win.isSystemDark;
  try {
    run(win);
  } finally {
    win.isSystemDark = savedIsSystemDark;
  }
}

export default function windowColorModeTest(): void {
  describe('WindowColorMode', () => {
    it('defaults isSystemDark to false and preserves default when receiving undefined or COLOR_MODE_NOT_SET', 0, () => {
      const freshWin: WindowUtil = new WindowUtil();
      expect(freshWin.isSystemDark).assertFalse();

      freshWin.updateColorMode(undefined);
      expect(freshWin.isSystemDark).assertFalse();

      freshWin.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      expect(freshWin.isSystemDark).assertFalse();
    });

    it('preserves dark mode across undefined and COLOR_MODE_NOT_SET updates and still switches back on explicit LIGHT', 0, () => {
      withRestoredSingletonColorMode((win: WindowUtil) => {
        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
        expect(win.isSystemDark).assertTrue();

        win.updateColorMode(undefined);
        expect(win.isSystemDark).assertTrue();

        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
        expect(win.isSystemDark).assertTrue();

        win.updateColorMode(undefined);
        expect(win.isSystemDark).assertTrue();

        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
        expect(win.isSystemDark).assertFalse();
      });
    });

    it('preserves light mode across undefined and COLOR_MODE_NOT_SET updates and switches on explicit DARK', 0, () => {
      withRestoredSingletonColorMode((win: WindowUtil) => {
        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
        expect(win.isSystemDark).assertFalse();

        win.updateColorMode(undefined);
        expect(win.isSystemDark).assertFalse();

        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
        expect(win.isSystemDark).assertFalse();

        win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
        expect(win.isSystemDark).assertTrue();
      });
    });

    it('restores WindowUtil singleton color mode state without leaking across tests', 0, () => {
      const singleton: WindowUtil = WindowUtil.get();
      const outerSaved: boolean = singleton.isSystemDark;
      try {
        singleton.isSystemDark = true;
        withRestoredSingletonColorMode((win: WindowUtil) => {
          win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
          expect(win.isSystemDark).assertFalse();
        });
        expect(singleton.isSystemDark).assertTrue();

        singleton.isSystemDark = false;
        withRestoredSingletonColorMode((win: WindowUtil) => {
          win.updateColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
          expect(win.isSystemDark).assertTrue();
        });
        expect(singleton.isSystemDark).assertFalse();
      } finally {
        singleton.isSystemDark = outerSaved;
      }
    });
  });
}
