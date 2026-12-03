import { LengthMetrics } from '@kit.ArkUI';
import {
  HdsNavigationTitleBarStyle,
  ScrollEffectType,
  TitleBarStyleOptions,
  hdsMaterial
} from '@kit.UIDesignKit';
import { NuonuoPalette } from './NuonuoTheme';

/**
 * Unified HDS titleBar style builder for HdsNavigation & HdsNavDestination.
 * Explicitly sets originalStyle & scrollEffectStyle content colors so titles, back buttons,
 * and Lucide menu icons keep high contrast across Porcelain White Daylight and Grok OLED Night Quiet
 * both before and after scrolling.
 */
export function buildHdsTitleBarStyle(
  theme: NuonuoPalette,
  materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE
): TitleBarStyleOptions {
  const originalStyle: HdsNavigationTitleBarStyle = {
    backgroundStyle: {
      backgroundColor: '#00000000'
    },
    contentStyle: {
      titleStyle: {
        mainTitleColor: theme.textPrimary,
        subTitleColor: theme.textSecondary
      },
      menuStyle: {
        backgroundColor: theme.topBarButtonBg,
        iconColor: theme.textPrimary
      },
      backIconStyle: {
        backgroundColor: theme.topBarButtonBg,
        iconColor: theme.textPrimary
      }
    }
  };
  const scrolledStyle: HdsNavigationTitleBarStyle = {
    backgroundStyle: {
      backgroundColor: theme.isDark ? '#E6000000' : '#E6FFFFFF'
    },
    contentStyle: {
      titleStyle: {
        mainTitleColor: theme.textPrimary,
        subTitleColor: theme.textSecondary
      },
      menuStyle: {
        backgroundColor: theme.topBarButtonBg,
        iconColor: theme.textPrimary
      },
      backIconStyle: {
        backgroundColor: theme.topBarButtonBg,
        iconColor: theme.textPrimary
      }
    }
  };
  return {
    scrollEffectOpts: {
      enableScrollEffect: true,
      scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
      blurEffectiveStartOffset: LengthMetrics.vp(0),
      blurEffectiveEndOffset: LengthMetrics.vp(20)
    },
    originalStyle: originalStyle,
    scrollEffectStyle: scrolledStyle,
    systemMaterialEffect: {
      materialType: hdsMaterial.MaterialType.ADAPTIVE,
      materialLevel: materialLevel
    }
  };
}
