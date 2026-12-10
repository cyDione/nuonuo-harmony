import { SizeT } from '@ohos.arkui.node';
import {
  ColorMetrics,
  LengthMetrics,
  SegmentButtonV2Items,
  TabSegmentButtonV2,
  uiMaterial
} from '@kit.ArkUI';
import { SessionStore } from '../../core/store/SessionStore';
import { StoreHub } from '../../core/store/StoreHub';
import { MochiMascot } from '../../shared/components/MochiMascot';
import { WindowUtil } from '../../shared/layout/WindowUtil';
import {
  buildHdsOrbMaterial,
  buildHdsSegmentMaterial,
  isNativeImmersiveMaterialSupported
} from '../../shared/theme/HdsThemeHelper';
import {
  NuonuoPalette,
  NuonuoTheme,
  safeColorMetrics
} from '../../shared/theme/NuonuoTheme';
import { MochiNodeBridge } from '../shell/MochiNodeBridge';
import {
  COMPANION_MOCHI_SLOT_SIZE_VP,
  COMPANION_SEGMENT_HEIGHT_VP,
  COMPANION_SEGMENT_ICON_SIZE_VP,
  COMPANION_SEGMENT_ITEM_HEIGHT_VP,
  COMPANION_SEGMENT_ITEM_PAD_H_VP,
  COMPANION_SEGMENT_ITEM_PAD_V_VP,
  COMPANION_SEGMENT_ITEM_RADIUS_VP,
  COMPANION_SEGMENT_PADDING_VP,
  COMPANION_SEGMENT_RADIUS_VP,
  COMPANION_SEGMENT_TOUCH_HEIGHT_VP,
  COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP,
  COMPANION_SIDE_ORB_SIZE_VP,
  COMPANION_STATUS_DOT_OFFSET_VP,
  COMPANION_STATUS_DOT_SIZE_VP,
  COMPANION_TITLE_BAR_HEIGHT_VP,
  CompanionHeaderMetrics,
  normalizeCompanionTabIndex,
  resolveCompanionHeaderMetrics
} from './CompanionHeaderLayout';

interface SegmentThemeAppearance {
  iconFill: ColorMetrics;
  selectedIconFill: ColorMetrics;
  trackBg: ColorMetrics;
  selectedBg: ColorMetrics;
  segmentMaterial: uiMaterial.Material;
  leftOrbMaterial: uiMaterial.ImmersiveMaterial;
}

const SEGMENT_ICON_SIZE: SizeT<LengthMetrics> = {
  width: LengthMetrics.vp(COMPANION_SEGMENT_ICON_SIZE_VP),
  height: LengthMetrics.vp(COMPANION_SEGMENT_ICON_SIZE_VP)
};

const SEGMENT_ITEM_SPACE: LengthMetrics = LengthMetrics.vp(0);
const SEGMENT_BUTTON_PADDING: LengthMetrics = LengthMetrics.vp(COMPANION_SEGMENT_PADDING_VP);
const SEGMENT_ITEM_PADDING: LocalizedPadding = {
  top: LengthMetrics.vp(COMPANION_SEGMENT_ITEM_PAD_V_VP),
  bottom: LengthMetrics.vp(COMPANION_SEGMENT_ITEM_PAD_V_VP),
  start: LengthMetrics.vp(COMPANION_SEGMENT_ITEM_PAD_H_VP),
  end: LengthMetrics.vp(COMPANION_SEGMENT_ITEM_PAD_H_VP)
};
const SEGMENT_BUTTON_MIN_HEIGHT: LengthMetrics = LengthMetrics.vp(COMPANION_SEGMENT_HEIGHT_VP);
const SEGMENT_ITEM_MIN_HEIGHT: LengthMetrics = LengthMetrics.vp(COMPANION_SEGMENT_ITEM_HEIGHT_VP);
const SEGMENT_BUTTON_RADIUS: LengthMetrics = LengthMetrics.vp(COMPANION_SEGMENT_RADIUS_VP);
const SEGMENT_ITEM_RADIUS: LengthMetrics = LengthMetrics.vp(COMPANION_SEGMENT_ITEM_RADIUS_VP);
const ZERO_SHADOW: ShadowOptions = { radius: 0, color: '#00000000' };

/**
 * Reactive bridge owned by CompanionSheet and passed into HdsNavigation.titleBar.content.stackBuilderComponent.
 * Hosting the Companion title bar inside a single persistent ComponentContent prevents HdsNavigation from
 * recreating the migrated Mochi NodeContainer or TabSegmentButtonV2 when CompanionSheet content updates.
 */
@ObservedV2
export class CompanionTitleBarState {
  @Trace public theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Trace public selectedTab: number = 0;
  @Trace public mochiBridge: MochiNodeBridge | null = null;

  public onSelectTab: (idx: number) => void = () => {};
}

@Builder
export function buildCompanionTitleBarHost(param: Object) {
  CompanionTitleBarHost({ state: param as CompanionTitleBarState })
}

/**
 * Persistent native HdsNavigation titleBar stackBuilderComponent for CompanionSheet:
 * - Left: 40x40vp HDS glass circle (matching native close button diameter) centering the 36x36vp
 *   '#nuonuo_companion_mochi_slot' (hosts the single migrated Mochi NodeContainer at 36x26vp ratio).
 * - Center: Official API 26 TabSegmentButtonV2 with native backgroundSystemMaterial and exact
 *   concentric geometry (40vp track = 36vp selected plate + 2x2vp padding, compact 124vp = 3x40 + 4vp)
 *   so every icon center aligns 1:1 with the native selected plate across narrow/wide widths & themes.
 * - Right: Leaves symmetric full-width transparent space with mirrored 16vp edge margin for
 *   CompanionSheet's native HdsNavigation.titleBar.content.menu close button.
 */
@ComponentV2
export struct CompanionTitleBarHost {
  @Param @Require state: CompanionTitleBarState;

  @Local private session: SessionStore = StoreHub.get().session;
  @Local private winUtil: WindowUtil = WindowUtil.get();
  @Local private measuredBarWidthVp: number = 0;

  private readonly segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { icon: $r('app.media.ic_lucide_activity'), accessibilityText: '活动' },
    { icon: $r('app.media.ic_lucide_globe'), accessibilityText: '浏览器' },
    { icon: $r('app.media.ic_lucide_sparkles'), accessibilityText: '它是谁' }
  ]);

  @Computed
  get headerMetrics(): CompanionHeaderMetrics {
    const activeW: number = this.measuredBarWidthVp >= 240
      ? this.measuredBarWidthVp
      : this.winUtil.windowWidthVp;
    return resolveCompanionHeaderMetrics(activeW, this.winUtil.topSafeAreaVp);
  }

  /**
   * Memoizes material & ColorMetrics instances by theme + HDS tier so tab switches only update
   * TabSegmentButtonV2.selectedIndex without triggering material/color re-allocation churn.
   */
  @Computed
  get appearance(): SegmentThemeAppearance {
    const t: NuonuoPalette = this.state.theme;
    const tier: string = this.session.hdsMaterialTier;
    return {
      iconFill: safeColorMetrics(t.textSecondary),
      selectedIconFill: safeColorMetrics(t.textPrimary),
      trackBg: safeColorMetrics(t.segmentTrack),
      selectedBg: safeColorMetrics(t.segmentSelected),
      segmentMaterial: buildHdsSegmentMaterial(tier, t.isDark),
      leftOrbMaterial: buildHdsOrbMaterial(tier, t.isDark, false)
    };
  }

  @Builder
  private renderMochiSlot() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.state.mochiBridge !== null) {
        NodeContainer(this.state.mochiBridge.companion)
          .width(COMPANION_MOCHI_SLOT_SIZE_VP)
          .height(COMPANION_MOCHI_SLOT_SIZE_VP)
      } else {
        MochiMascot({
          status: this.session.mochiStatus,
          orbSize: COMPANION_MOCHI_SLOT_SIZE_VP,
          fillContainer: true,
          enableGlow: false,
          reduceMotion: this.session.reduceMotion,
          themeOverride: this.state.theme
        })
      }
    }
    .id('nuonuo_companion_mochi_slot')
    .width(COMPANION_MOCHI_SLOT_SIZE_VP)
    .height(COMPANION_MOCHI_SLOT_SIZE_VP)
  }

  @Builder
  private renderLeftMochiOrb() {
    Stack({ alignContent: Alignment.Center }) {
      if (isNativeImmersiveMaterialSupported()) {
        Stack({ alignContent: Alignment.Center }) {
          this.renderMochiSlot();
        }
        .width(COMPANION_SIDE_ORB_SIZE_VP)
        .height(COMPANION_SIDE_ORB_SIZE_VP)
        .borderRadius(COMPANION_SIDE_ORB_SIZE_VP / 2)
        .systemMaterial(this.appearance.leftOrbMaterial)
      } else {
        Stack({ alignContent: Alignment.Center }) {
          this.renderMochiSlot();
        }
        .width(COMPANION_SIDE_ORB_SIZE_VP)
        .height(COMPANION_SIDE_ORB_SIZE_VP)
        .borderRadius(COMPANION_SIDE_ORB_SIZE_VP / 2)
        .backgroundColor(this.state.theme.isDark ? '#991B1C20' : '#B8FFFFFF')
        .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
        .border({ width: 0.85, color: this.state.theme.hairline })
        .shadow(this.state.theme.cardShadow())
      }

      if (this.session.authenticated && !this.session.online) {
        Circle()
          .id('nuonuo_companion_offline_dot')
          .width(COMPANION_STATUS_DOT_SIZE_VP)
          .height(COMPANION_STATUS_DOT_SIZE_VP)
          .fill(this.state.theme.warning)
          .stroke(this.state.theme.canvas)
          .strokeWidth(1.5)
          .position({ x: COMPANION_STATUS_DOT_OFFSET_VP, y: COMPANION_STATUS_DOT_OFFSET_VP })
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .id('nuonuo_companion_mochi_orb')
    .width(COMPANION_SIDE_ORB_SIZE_VP)
    .height(COMPANION_SIDE_ORB_SIZE_VP)
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Left 40x40 Mochi orb with mirrored 16vp edge padding; right edge stays clear and pass-through for native close
      Row() {
        this.renderLeftMochiOrb();
      }
      .width('100%')
      .height(COMPANION_TITLE_BAR_HEIGHT_VP)
      .padding({
        left: this.headerMetrics.edgePadVp,
        right: this.headerMetrics.edgePadVp
      })
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Start)
      .hitTestBehavior(HitTestMode.Transparent)

      // Dead-centered native API 26 TabSegmentButtonV2 with HDS backgroundSystemMaterial
      Column() {
        TabSegmentButtonV2({
          items: this.segmentItems,
          selectedIndex: normalizeCompanionTabIndex(this.state.selectedTab),
          $selectedIndex: (idx: number) => {
            this.state.onSelectTab(normalizeCompanionTabIndex(idx));
          },
          enableStateAnimation: !this.session.reduceMotion,
          itemIconSize: SEGMENT_ICON_SIZE,
          itemIconFillColor: this.appearance.iconFill,
          itemSelectedIconFillColor: this.appearance.selectedIconFill,
          itemSpace: SEGMENT_ITEM_SPACE,
          buttonPadding: SEGMENT_BUTTON_PADDING,
          itemPadding: SEGMENT_ITEM_PADDING,
          buttonMinHeight: SEGMENT_BUTTON_MIN_HEIGHT,
          itemMinHeight: SEGMENT_ITEM_MIN_HEIGHT,
          buttonBorderRadius: SEGMENT_BUTTON_RADIUS,
          itemBorderRadius: SEGMENT_ITEM_RADIUS,
          backgroundSystemMaterial: this.appearance.segmentMaterial,
          buttonBackgroundColor: this.appearance.trackBg,
          buttonBackgroundBlurStyle: isNativeImmersiveMaterialSupported()
            ? undefined
            : BlurStyle.COMPONENT_THICK,
          itemSelectedBackgroundColor: this.appearance.selectedBg,
          itemShadow: this.state.theme.isDark ? ZERO_SHADOW : ShadowStyle.OUTER_DEFAULT_XS
        })
      }
      .id('nuonuo_companion_segment_wrap')
      .width(this.headerMetrics.segmentWidthVp)
      .responseRegion({
        x: 0,
        y: COMPANION_SEGMENT_TOUCH_OFFSET_Y_VP,
        width: '100%',
        height: COMPANION_SEGMENT_TOUCH_HEIGHT_VP
      })
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
    .id('nuonuo_companion_title_bar_host')
    .width('100%')
    .height(COMPANION_TITLE_BAR_HEIGHT_VP)
    .clip(false)
    .hitTestBehavior(HitTestMode.Transparent)
    .onAreaChange((_oldVal: Area, newVal: Area) => {
      const w: number = Number(newVal.width);
      if (Number.isFinite(w) && w >= 240 && Math.abs(w - this.measuredBarWidthVp) >= 1) {
        this.measuredBarWidthVp = w;
      }
    })
  }
}
