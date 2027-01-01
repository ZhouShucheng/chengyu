import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// 一个可主题化的图标：Material 字形，或主题包里的位图 / SVG 资源。
class ThemeIcon {
  const ThemeIcon(this.data, {this.bytes, this.svgBytes, this.tint = true});

  /// 回退 / 默认字形；有 [bytes] / [svgBytes] 时仍保留，解码失败可回落。
  final IconData data;

  /// 主题包 `icons/<name>.png|webp|jpg` 的字节。
  final Uint8List? bytes;

  /// 主题包 `icons/<name>.svg` 的字节。
  final Uint8List? svgBytes;

  /// 是否用当前 UI 颜色着色；false 保留 artwork 原色。
  final bool tint;

  bool get isImage => bytes != null || svgBytes != null;

  ThemeIcon withBytes(Uint8List? value) =>
      ThemeIcon(data, bytes: value, svgBytes: svgBytes, tint: tint);
}

/// 主题作者可以引用的 Material 图标名。
///
/// 键是 `icons` 里的名字（写作 `"check": "done"`），值是 Material 字形。
/// 这里只收录内置 UI 会用到的图标与常见替代品，避免把整套 Material 图标
/// 都拉进包；未收录的名字会回退到默认字形。
const Map<String, IconData> themeIconCatalog = {
  // 当前 UI 使用
  'add': Icons.add,
  'album': Icons.album,
  'add_link': Icons.add_link,
  'animation': Icons.animation,
  'arrow_back': Icons.arrow_back,
  'aspect_ratio': Icons.aspect_ratio,
  'audiotrack': Icons.audiotrack,
  'auto_awesome': Icons.auto_awesome,
  'bookmark_add': Icons.bookmark_add_outlined,
  'decoder': Icons.memory,
  'equalizer': Icons.equalizer,
  'filter': Icons.photo_filter,
  'screenshot': Icons.camera_alt_outlined,
  'chapters': Icons.format_list_numbered,
  'playback_mode': Icons.repeat,
  'ab_loop': Icons.repeat_one,
  'background_playback': Icons.headset,
  'subtitle_style': Icons.text_fields,
  'online_subtitles': Icons.cloud_download,
  'hud_layout': Icons.tune,
  'gesture': Icons.touch_app_outlined,
  'picture_in_picture': Icons.picture_in_picture_alt,
  'subtitles': Icons.subtitles_outlined,
  'brightness_6': Icons.brightness_6,
  'fit_screen': Icons.fit_screen_outlined,
  'flip': Icons.flip,
  'forward_10': Icons.forward_10,
  'lock': Icons.lock,
  'lock_open': Icons.lock_open,
  'playlist_play': Icons.playlist_play,
  'pause_rounded': Icons.pause_rounded,
  'play_arrow_rounded': Icons.play_arrow_rounded,
  'queue_music_rounded': Icons.queue_music_rounded,
  'repeat': Icons.repeat,
  'repeat_one': Icons.repeat_one,
  'repeat_one_rounded': Icons.repeat_one_rounded,
  'repeat_rounded': Icons.repeat_rounded,
  'replay': Icons.replay,
  'replay_10': Icons.replay_10,
  'screen_rotation': Icons.screen_rotation,
  'shuffle': Icons.shuffle,
  'share': Icons.share_outlined,
  'share_filled': Icons.share,
  'thumb_down_outlined': Icons.thumb_down_outlined,
  'shuffle_rounded': Icons.shuffle_rounded,
  'skip_next': Icons.skip_next,
  'skip_next_rounded': Icons.skip_next_rounded,
  'skip_previous': Icons.skip_previous,
  'skip_previous_rounded': Icons.skip_previous_rounded,
  'speed': Icons.speed,
  'volume_off': Icons.volume_off,
  'volume_up': Icons.volume_up,
  'bookmark_border': Icons.bookmark_border,
  'bookmarks_outlined': Icons.bookmarks_outlined,
  'brightness_auto_outlined': Icons.brightness_auto_outlined,
  'broken_image_outlined': Icons.broken_image_outlined,
  'check': Icons.check,
  'check_circle_outline': Icons.check_circle_outline,
  'comment_outlined': Icons.comment_outlined,
  'comment_filled': Icons.comment,
  'chevron_right': Icons.chevron_right,
  'content_paste': Icons.content_paste,
  'create_new_folder_outlined': Icons.create_new_folder_outlined,
  'dark_mode_outlined': Icons.dark_mode_outlined,
  'data_object': Icons.data_object,
  'delete_outline': Icons.delete_outline,
  'delete_sweep_outlined': Icons.delete_sweep_outlined,
  'download_outlined': Icons.download_outlined,
  'downloading': Icons.downloading,
  'emoji_events_outlined': Icons.emoji_events_outlined,
  'drag_indicator': Icons.drag_indicator,
  'drive_file_move_outline': Icons.drive_file_move_outline,
  'edit_outlined': Icons.edit_outlined,
  'error_outline': Icons.error_outline,
  'expand_more': Icons.expand_more,
  'extension_outlined': Icons.extension_outlined,
  'file_download_outlined': Icons.file_download_outlined,
  'file_open_outlined': Icons.file_open_outlined,
  'file_upload_outlined': Icons.file_upload_outlined,
  'folder_open': Icons.folder_open,
  'folder_outlined': Icons.folder_outlined,
  'fullscreen': Icons.fullscreen,
  'fullscreen_exit': Icons.fullscreen_exit,
  'handyman_outlined': Icons.handyman_outlined,
  'hd_outlined': Icons.hd_outlined,
  'health_and_safety_outlined': Icons.health_and_safety_outlined,
  'high_quality_outlined': Icons.high_quality_outlined,
  'history': Icons.history,
  'history_toggle_off': Icons.history_toggle_off,
  'help_outline': Icons.help_outline,
  'image_not_supported_outlined': Icons.image_not_supported_outlined,
  'image_outlined': Icons.image_outlined,
  'info_outline': Icons.info_outline,
  'inbox_outlined': Icons.inbox_outlined,
  'inventory_2_outlined': Icons.inventory_2_outlined,
  'light_mode_outlined': Icons.light_mode_outlined,
  'link': Icons.link,
  'local_fire_department_outlined': Icons.local_fire_department_outlined,
  'looks_3_outlined': Icons.looks_3_outlined,
  'looks_4_outlined': Icons.looks_4_outlined,
  'looks_one_outlined': Icons.looks_one_outlined,
  'looks_two_outlined': Icons.looks_two_outlined,
  'more_horiz': Icons.more_horiz,
  'more_vert': Icons.more_vert,
  'movie_outlined': Icons.movie_outlined,
  'music_note': Icons.music_note,
  'notes': Icons.notes,
  'palette_outlined': Icons.palette_outlined,
  'person_outline': Icons.person_outline,
  'public': Icons.public,
  'receipt_long': Icons.receipt_long,
  'radio_button_checked': Icons.radio_button_checked,
  'radio_button_unchecked': Icons.radio_button_unchecked,
  'remove': Icons.remove,
  'schedule': Icons.schedule,
  'sd_outlined': Icons.sd_outlined,
  'search': Icons.search,
  'music_search': Icons.search,
  'sort_by_alpha': Icons.sort_by_alpha,
  'tune': Icons.tune,

  // 常见替代
  'account_circle': Icons.account_circle,
  'arrow_forward': Icons.arrow_forward,
  'backup': Icons.backup,
  'bookmark': Icons.bookmark,
  'bookmarks': Icons.bookmarks,
  'build': Icons.build,
  'cancel': Icons.cancel,
  'check_box': Icons.check_box,
  'check_box_outline_blank': Icons.check_box_outline_blank,
  'chevron_left': Icons.chevron_left,
  'close': Icons.close,
  'cloud': Icons.cloud,
  'cloud_download': Icons.cloud_download,
  'cloud_upload': Icons.cloud_upload,
  'code': Icons.code,
  'content_cut': Icons.content_cut,
  'delete': Icons.delete,
  'done': Icons.done,
  'download': Icons.download,
  'download_done': Icons.download_done,
  'edit': Icons.edit,
  'edit_note': Icons.edit_note,
  'expand_less': Icons.expand_less,
  'favorite': Icons.favorite,
  'favorite_border': Icons.favorite_border,
  'favorite_rounded': Icons.favorite_rounded,
  'comment_rounded': Icons.chat_bubble_rounded,
  'forward_rounded': Icons.forward_rounded,
  'file_copy': Icons.file_copy,
  'folder': Icons.folder,
  'grid_view': Icons.grid_view,
  'home': Icons.home,
  'home_filled': Icons.home,
  'home_outlined': Icons.home_outlined,
  'indeterminate_check_box': Icons.indeterminate_check_box,
  'info': Icons.info,
  'language': Icons.language,
  'list': Icons.list,
  'mail_outline': Icons.mail_outline,
  'menu': Icons.menu,
  'nights_stay': Icons.nights_stay,
  'palette': Icons.palette,
  'pause': Icons.pause,
  'person': Icons.person,
  'phone_outlined': Icons.phone_outlined,
  'play_arrow': Icons.play_arrow,
  'refresh': Icons.refresh,
  'save': Icons.save,
  'security': Icons.security,
  'select_all': Icons.select_all,
  'settings': Icons.settings,
  'shield': Icons.shield,
  'star_border': Icons.star_border,
  'stop': Icons.stop,
  'terminal': Icons.terminal,
  'update': Icons.update,
  'upload': Icons.upload,
  'visibility': Icons.visibility,
  'visibility_off': Icons.visibility_off,
  'warning': Icons.warning,
  'wb_sunny': Icons.wb_sunny,
  'widgets': Icons.widgets,
};

/// 当前主题的图标表。默认字形就是现在 UI 使用的 Material 图标；
/// 主题通过 `icons` 映射或 `icons/<name>.png` 资源替换。
/// 设计系统内置的仿汽水操作行矢量图标（实心圆角风格）。
///
/// 左侧三个图标路径按视觉边界紧贴视口左边界，`soda_more` 三个点在图标框内
/// 水平居中：操作行按图标框左 / 右对齐封面边框，`soda_more` 的点因此与
/// 封面右边框保留约半个图标框的视觉留白。主题包可用 `icons` 名称映射
/// 或 SVG / 位图资源覆盖这些名字。
final Map<String, Uint8List> _builtinSvgIcons = {
  'soda_favorite': _builtinSvg(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
    '<path fill="#FFFFFF" d="M16 30.5C15.3 30.5 14.7 30.2 14.3 29.8'
    'C7.9 24.3 0.5 17.8 0.5 10.5C0.5 5.6 4.3 1.8 9 1.8'
    'C12 1.8 14.7 3.4 16 5.8C17.3 3.4 20 1.8 23 1.8'
    'C27.7 1.8 31.5 5.6 31.5 10.5C31.5 17.8 24.1 24.3 17.7 29.8'
    'C17.3 30.2 16.7 30.5 16 30.5Z"/></svg>',
  ),
  'soda_comment': _builtinSvg(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
    '<path fill="#FFFFFF" fill-rule="evenodd" d="M8.5 3.5H23.5'
    'C28.2 3.5 32 7.3 32 12V16.5C32 21.2 28.2 25 23.5 25H15.8L8.3 29.6'
    'C7.2 30.2 5.8 29.5 5.8 28.2V24.6C2.4 23.2 0 19.8 0 15.8V12'
    'C0 7.3 3.8 3.5 8.5 3.5Z'
    'M9.2 14.5A2.3 2.3 0 1 0 13.8 14.5A2.3 2.3 0 1 0 9.2 14.5Z'
    'M15.6 14.5A2.3 2.3 0 1 0 20.2 14.5A2.3 2.3 0 1 0 15.6 14.5Z'
    'M22 14.5A2.3 2.3 0 1 0 26.6 14.5A2.3 2.3 0 1 0 22 14.5Z"/></svg>',
  ),
  'soda_share': _builtinSvg(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
    '<path fill="none" stroke="#FFFFFF" stroke-width="4.6" '
    'stroke-linecap="round" stroke-linejoin="round" '
    'd="M2.3 24.2C2.3 16.8 7.8 10.8 15.5 10.8H26.5"/>'
    '<path fill="none" stroke="#FFFFFF" stroke-width="4.6" '
    'stroke-linecap="round" stroke-linejoin="round" '
    'd="M20 4.5L27 11L20 17.5"/></svg>',
  ),
  'soda_more': _builtinSvg(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">'
    '<circle fill="#FFFFFF" cx="16" cy="5.5" r="3.4"/>'
    '<circle fill="#FFFFFF" cx="16" cy="16" r="3.4"/>'
    '<circle fill="#FFFFFF" cx="16" cy="26.5" r="3.4"/></svg>',
  ),
  // 音乐页顶栏搜索：圆圈更大、斜柄更短，整体可见宽度与三横线接近。
  'music_search': _builtinSvg(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<circle cx="10.2" cy="10.2" r="7.2" fill="none" stroke="#FFFFFF" '
    'stroke-width="2.2"/>'
    '<path d="M15.5 15.5L21 21" fill="none" stroke="#FFFFFF" '
    'stroke-width="2.2" stroke-linecap="round"/></svg>',
  ),
};

Uint8List _builtinSvg(String source) => Uint8List.fromList(utf8.encode(source));

class AppIcons {
  const AppIcons._(this._overrides, this._bytes, this._svgBytes, this._tint);

  static const defaults = AppIcons._(
    <String, IconData>{},
    <String, Uint8List>{},
    <String, Uint8List>{},
    <String, bool>{},
  );

  final Map<String, IconData> _overrides;
  final Map<String, Uint8List> _bytes;
  final Map<String, Uint8List> _svgBytes;
  final Map<String, bool> _tint;

  /// 把主题包里的 `icons` 名字、位图 / SVG 字节与着色开关合成一套图标。
  factory AppIcons.resolve(
    Map<String, String> names,
    Map<String, Uint8List> bytes, {
    Map<String, Uint8List> svgBytes = const <String, Uint8List>{},
    Map<String, bool> tint = const <String, bool>{},
  }) {
    final overrides = <String, IconData>{};
    for (final entry in names.entries) {
      final data = themeIconCatalog[entry.value];
      if (data != null) overrides[entry.key] = data;
    }
    return AppIcons._(overrides, bytes, svgBytes, tint);
  }

  ThemeIcon _icon(String name, IconData fallback) {
    final override = _overrides[name];
    final themeBytes = _bytes[name];
    final themeSvg = _svgBytes[name];
    final builtin = override == null && themeBytes == null && themeSvg == null
        ? _builtinSvgIcons[name]
        : null;
    return ThemeIcon(
      override ?? fallback,
      bytes: themeBytes,
      svgBytes: themeSvg ?? builtin,
      tint: _tint[name] ?? _tint['*'] ?? true,
    );
  }

  ThemeIcon get add => _icon('add', Icons.add);

  ThemeIcon get album => _icon('album', Icons.album);
  ThemeIcon get addLink => _icon('add_link', Icons.add_link);
  ThemeIcon get animation => _icon('animation', Icons.animation);
  ThemeIcon get arrowBack => _icon('arrow_back', Icons.arrow_back);
  ThemeIcon get aspectRatio => _icon('aspect_ratio', Icons.aspect_ratio);
  ThemeIcon get audioTrack => _icon('audiotrack', Icons.audiotrack);
  ThemeIcon get autoAwesome => _icon('auto_awesome', Icons.auto_awesome);
  ThemeIcon get brightness => _icon('brightness_6', Icons.brightness_6);
  ThemeIcon get backup => _icon('backup', Icons.backup);
  ThemeIcon get bookmark => _icon('bookmark_border', Icons.bookmark_border);
  ThemeIcon get bookmarkAdd =>
      _icon('bookmark_add', Icons.bookmark_add_outlined);
  ThemeIcon get bookmarks =>
      _icon('bookmarks_outlined', Icons.bookmarks_outlined);
  ThemeIcon get brightnessAuto =>
      _icon('brightness_auto_outlined', Icons.brightness_auto_outlined);
  ThemeIcon get brokenImage =>
      _icon('broken_image_outlined', Icons.broken_image_outlined);
  ThemeIcon get check => _icon('check', Icons.check);
  ThemeIcon get checkCircle =>
      _icon('check_circle_outline', Icons.check_circle_outline);
  ThemeIcon get chevronLeft => _icon('chevron_left', Icons.chevron_left);
  ThemeIcon get chevronRight => _icon('chevron_right', Icons.chevron_right);
  ThemeIcon get close => _icon('close', Icons.close);
  ThemeIcon get comment => _icon('comment_outlined', Icons.comment_outlined);
  ThemeIcon get commentFilled => _icon('comment_filled', Icons.comment);

  /// 仿汽水操作行专用实心圆角矢量图标（可被主题包替换）。
  ThemeIcon get sodaFavorite => _icon('soda_favorite', Icons.favorite_rounded);
  ThemeIcon get sodaComment => _icon('soda_comment', Icons.chat_bubble_rounded);
  ThemeIcon get sodaShare => _icon('soda_share', Icons.forward_rounded);
  ThemeIcon get sodaMore => _icon('soda_more', Icons.more_vert);
  ThemeIcon get contentPaste => _icon('content_paste', Icons.content_paste);
  ThemeIcon get cut => _icon('cut', Icons.content_cut);
  ThemeIcon get createFolder =>
      _icon('create_new_folder_outlined', Icons.create_new_folder_outlined);
  ThemeIcon get darkMode =>
      _icon('dark_mode_outlined', Icons.dark_mode_outlined);
  ThemeIcon get dataObject => _icon('data_object', Icons.data_object);
  ThemeIcon get delete => _icon('delete_outline', Icons.delete_outline);
  ThemeIcon get deleteSweep =>
      _icon('delete_sweep_outlined', Icons.delete_sweep_outlined);
  ThemeIcon get decoder => _icon('decoder', Icons.memory);
  ThemeIcon get download => _icon('download_outlined', Icons.download_outlined);
  ThemeIcon get downloading => _icon('downloading', Icons.downloading);
  ThemeIcon get equalizer => _icon('equalizer', Icons.equalizer);
  ThemeIcon get move =>
      _icon('drive_file_move_outline', Icons.drive_file_move_outline);
  ThemeIcon get dragHandle => _icon('drag_indicator', Icons.drag_indicator);
  ThemeIcon get home => _icon('home', Icons.home_outlined);
  ThemeIcon get homeFilled => _icon('home_filled', Icons.home);
  ThemeIcon get notes => _icon('notes', Icons.notes);
  ThemeIcon get music => _icon('music', Icons.music_note);
  ThemeIcon get ledger => _icon('ledger', Icons.receipt_long);
  ThemeIcon get edit => _icon('edit_outlined', Icons.edit_outlined);
  ThemeIcon get error => _icon('error_outline', Icons.error_outline);
  ThemeIcon get expandMore => _icon('expand_more', Icons.expand_more);
  ThemeIcon get favorite => _icon('favorite_border', Icons.favorite_border);
  ThemeIcon get favoriteFilled => _icon('favorite', Icons.favorite);
  ThemeIcon get flame => _icon(
    'local_fire_department_outlined',
    Icons.local_fire_department_outlined,
  );
  ThemeIcon get extension =>
      _icon('extension_outlined', Icons.extension_outlined);
  ThemeIcon get fileDownload =>
      _icon('file_download_outlined', Icons.file_download_outlined);
  ThemeIcon get fileOpen =>
      _icon('file_open_outlined', Icons.file_open_outlined);
  ThemeIcon get fileUpload =>
      _icon('file_upload_outlined', Icons.file_upload_outlined);
  ThemeIcon get filter => _icon('filter', Icons.photo_filter);
  ThemeIcon get screenshot => _icon('screenshot', Icons.camera_alt_outlined);
  ThemeIcon get chapters => _icon('chapters', Icons.format_list_numbered);
  ThemeIcon get playbackMode => _icon('playback_mode', Icons.repeat);
  ThemeIcon get abLoop => _icon('ab_loop', Icons.repeat_one);
  ThemeIcon get backgroundPlayback =>
      _icon('background_playback', Icons.headset);
  ThemeIcon get subtitleStyle => _icon('subtitle_style', Icons.text_fields);
  ThemeIcon get onlineSubtitles =>
      _icon('online_subtitles', Icons.cloud_download);
  ThemeIcon get hudLayout => _icon('hud_layout', Icons.tune);
  ThemeIcon get gesture => _icon('gesture', Icons.touch_app_outlined);
  ThemeIcon get fitScreen => _icon('fit_screen', Icons.fit_screen_outlined);
  ThemeIcon get flip => _icon('flip', Icons.flip);
  ThemeIcon get folder => _icon('folder_outlined', Icons.folder_outlined);
  ThemeIcon get folderOpen => _icon('folder_open', Icons.folder_open);
  ThemeIcon get forward10 => _icon('forward_10', Icons.forward_10);
  ThemeIcon get fullscreen => _icon('fullscreen', Icons.fullscreen);
  ThemeIcon get fullscreenExit =>
      _icon('fullscreen_exit', Icons.fullscreen_exit);
  ThemeIcon get handyman => _icon('handyman_outlined', Icons.handyman_outlined);
  ThemeIcon get hd => _icon('hd_outlined', Icons.hd_outlined);
  ThemeIcon get health =>
      _icon('health_and_safety_outlined', Icons.health_and_safety_outlined);
  ThemeIcon get highQuality =>
      _icon('high_quality_outlined', Icons.high_quality_outlined);
  ThemeIcon get help => _icon('help_outline', Icons.help_outline);
  ThemeIcon get history => _icon('history', Icons.history);
  ThemeIcon get historyOld =>
      _icon('history_toggle_off', Icons.history_toggle_off);
  ThemeIcon get image => _icon('image_outlined', Icons.image_outlined);
  ThemeIcon get imageBroken =>
      _icon('image_not_supported_outlined', Icons.image_not_supported_outlined);
  ThemeIcon get info => _icon('info_outline', Icons.info_outline);
  ThemeIcon get inbox => _icon('inbox_outlined', Icons.inbox_outlined);
  ThemeIcon get inventory =>
      _icon('inventory_2_outlined', Icons.inventory_2_outlined);
  ThemeIcon get lightMode =>
      _icon('light_mode_outlined', Icons.light_mode_outlined);
  ThemeIcon get link => _icon('link', Icons.link);
  ThemeIcon get lock => _icon('lock', Icons.lock);
  ThemeIcon get lockOpen => _icon('lock_open', Icons.lock_open);
  ThemeIcon get looks1 => _icon('looks_one_outlined', Icons.looks_one_outlined);
  ThemeIcon get looks2 => _icon('looks_two_outlined', Icons.looks_two_outlined);
  ThemeIcon get looks3 => _icon('looks_3_outlined', Icons.looks_3_outlined);
  ThemeIcon get looks4 => _icon('looks_4_outlined', Icons.looks_4_outlined);
  ThemeIcon get mail => _icon('mail_outline', Icons.mail_outline);
  ThemeIcon get more => _icon('more_vert', Icons.more_vert);
  ThemeIcon get moreHorizontal => _icon('more_horiz', Icons.more_horiz);
  ThemeIcon get movie => _icon('movie_outlined', Icons.movie_outlined);
  ThemeIcon get palette => _icon('palette_outlined', Icons.palette_outlined);
  ThemeIcon get pause => _icon('pause', Icons.pause);
  ThemeIcon get pauseRounded => _icon('pause_rounded', Icons.pause_rounded);
  ThemeIcon get person => _icon('person_outline', Icons.person_outline);
  ThemeIcon get phone => _icon('phone_outlined', Icons.phone_outlined);
  ThemeIcon get pictureInPicture =>
      _icon('picture_in_picture', Icons.picture_in_picture_alt);
  ThemeIcon get play => _icon('play_arrow', Icons.play_arrow);
  ThemeIcon get playRounded =>
      _icon('play_arrow_rounded', Icons.play_arrow_rounded);
  ThemeIcon get playlist => _icon('playlist_play', Icons.playlist_play);
  ThemeIcon get public => _icon('public', Icons.public);
  ThemeIcon get queueMusicRounded =>
      _icon('queue_music_rounded', Icons.queue_music_rounded);
  ThemeIcon get radioOn =>
      _icon('radio_button_checked', Icons.radio_button_checked);
  ThemeIcon get radioOff =>
      _icon('radio_button_unchecked', Icons.radio_button_unchecked);
  ThemeIcon get refresh => _icon('refresh', Icons.refresh);
  ThemeIcon get remove => _icon('remove', Icons.remove);
  ThemeIcon get repeat => _icon('repeat', Icons.repeat);
  ThemeIcon get repeatOne => _icon('repeat_one', Icons.repeat_one);
  ThemeIcon get repeatOneRounded =>
      _icon('repeat_one_rounded', Icons.repeat_one_rounded);
  ThemeIcon get repeatRounded => _icon('repeat_rounded', Icons.repeat_rounded);
  ThemeIcon get replay => _icon('replay', Icons.replay);
  ThemeIcon get replay10 => _icon('replay_10', Icons.replay_10);
  ThemeIcon get schedule => _icon('schedule', Icons.schedule);
  ThemeIcon get screenRotation =>
      _icon('screen_rotation', Icons.screen_rotation);
  ThemeIcon get sd => _icon('sd_outlined', Icons.sd_outlined);
  ThemeIcon get search => _icon('search', Icons.search);

  /// 音乐页顶栏专用搜索图标：大圆圈 + 短斜柄（可被主题包覆盖）。
  ThemeIcon get musicSearch => _icon('music_search', Icons.search);
  ThemeIcon get settings => _icon('settings', Icons.settings);
  ThemeIcon get share => _icon('share', Icons.share_outlined);
  ThemeIcon get shareFilled => _icon('share_filled', Icons.share);
  ThemeIcon get thumbDown =>
      _icon('thumb_down_outlined', Icons.thumb_down_outlined);
  ThemeIcon get shield => _icon('shield', Icons.shield);
  ThemeIcon get shuffle => _icon('shuffle', Icons.shuffle);
  ThemeIcon get shuffleRounded =>
      _icon('shuffle_rounded', Icons.shuffle_rounded);
  ThemeIcon get skipNext => _icon('skip_next', Icons.skip_next);
  ThemeIcon get skipNextRounded =>
      _icon('skip_next_rounded', Icons.skip_next_rounded);
  ThemeIcon get skipPrevious => _icon('skip_previous', Icons.skip_previous);
  ThemeIcon get skipPreviousRounded =>
      _icon('skip_previous_rounded', Icons.skip_previous_rounded);
  ThemeIcon get sort => _icon('sort_by_alpha', Icons.sort_by_alpha);
  ThemeIcon get speed => _icon('speed', Icons.speed);
  ThemeIcon get subtitles => _icon('subtitles', Icons.subtitles_outlined);
  ThemeIcon get trophy =>
      _icon('emoji_events_outlined', Icons.emoji_events_outlined);
  ThemeIcon get tune => _icon('tune', Icons.tune);
  ThemeIcon get volumeOff => _icon('volume_off', Icons.volume_off);
  ThemeIcon get volumeUp => _icon('volume_up', Icons.volume_up);
}
