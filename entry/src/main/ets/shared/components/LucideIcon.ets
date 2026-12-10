import { NUONUO_THEME_KEY, NuonuoPalette, NuonuoTheme } from '../theme/NuonuoTheme';

/**
 * Resolve a Lucide icon key (hyphen or underscore) to its bundled single-file SVG Resource.
 * All SVGs use stroke="#000000" and stroke-width="1.75" and are dynamically tinted via
 * Image.supportSvg2(false).fillColor(color) on HarmonyOS API 26.
 */
export function resolveLucideResource(name: string): Resource {
  const key: string = name.trim().toLowerCase().replace(/-/g, '_');
  switch (key) {
    case 'activity': return $r('app.media.ic_lucide_activity');
    case 'arrow_down': return $r('app.media.ic_lucide_arrow_down');
    case 'arrow_up': return $r('app.media.ic_lucide_arrow_up');
    case 'bell': return $r('app.media.ic_lucide_bell');
    case 'book_open': return $r('app.media.ic_lucide_book_open');
    case 'check': return $r('app.media.ic_lucide_check');
    case 'chevron_down': return $r('app.media.ic_lucide_chevron_down');
    case 'chevron_left': return $r('app.media.ic_lucide_chevron_left');
    case 'chevron_right': return $r('app.media.ic_lucide_chevron_right');
    case 'chevron_up': return $r('app.media.ic_lucide_chevron_up');
    case 'circle_check': return $r('app.media.ic_lucide_circle_check');
    case 'copy': return $r('app.media.ic_lucide_copy');
    case 'eye': return $r('app.media.ic_lucide_eye');
    case 'file_text': return $r('app.media.ic_lucide_file_text');
    case 'film': return $r('app.media.ic_lucide_film');
    case 'globe': return $r('app.media.ic_lucide_globe');
    case 'image': return $r('app.media.ic_lucide_image');
    case 'info': return $r('app.media.ic_lucide_info');
    case 'message_circle': return $r('app.media.ic_lucide_message_circle');
    case 'messages_square': return $r('app.media.ic_lucide_messages_square');
    case 'mic': return $r('app.media.ic_lucide_mic');
    case 'music': return $r('app.media.ic_lucide_music');
    case 'palette': return $r('app.media.ic_lucide_palette');
    case 'paperclip': return $r('app.media.ic_lucide_paperclip');
    case 'pause': return $r('app.media.ic_lucide_pause');
    case 'play': return $r('app.media.ic_lucide_play');
    case 'plus': return $r('app.media.ic_lucide_plus');
    case 'refresh_cw': return $r('app.media.ic_lucide_refresh_cw');
    case 'scan_line': return $r('app.media.ic_lucide_scan_line');
    case 'search': return $r('app.media.ic_lucide_search');
    case 'server': return $r('app.media.ic_lucide_server');
    case 'settings': return $r('app.media.ic_lucide_settings');
    case 'shield': return $r('app.media.ic_lucide_shield');
    case 'shield_alert': return $r('app.media.ic_lucide_shield_alert');
    case 'sliders': return $r('app.media.ic_lucide_sliders');
    case 'smartphone': return $r('app.media.ic_lucide_smartphone');
    case 'sparkles': return $r('app.media.ic_lucide_sparkles');
    case 'square': return $r('app.media.ic_lucide_square');
    case 'table': return $r('app.media.ic_lucide_table');
    case 'terminal': return $r('app.media.ic_lucide_terminal');
    case 'trash_2': return $r('app.media.ic_lucide_trash_2');
    case 'volume_2': return $r('app.media.ic_lucide_volume_2');
    case 'x': return $r('app.media.ic_lucide_x');
    default: return $r('app.media.ic_lucide_sparkles');
  }
}

@ComponentV2
export struct LucideIcon {
  @Consumer(NUONUO_THEME_KEY) theme: NuonuoPalette = NuonuoTheme.DEFAULT_LIGHT;
  @Require @Param name: string;
  @Param iconSize: number = 20;
  @Param tintColor: string = '';
  @Param animateTint: boolean = false;

  build() {
    Image(resolveLucideResource(this.name))
      .width(this.iconSize)
      .height(this.iconSize)
      .objectFit(ImageFit.Contain)
      .supportSvg2(false)
      .fillColor(this.tintColor.length > 0 ? this.tintColor : this.theme.textPrimary)
      .animation(this.animateTint ? { duration: 200, curve: Curve.FastOutSlowIn } : undefined)
      .draggable(false)
  }
}
