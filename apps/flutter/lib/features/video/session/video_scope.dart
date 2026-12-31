import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import 'video_prefs_controller.dart';
import 'video_stores.dart';

/// 视频偏好、收藏 / 最近播放、播放标记与分享能力的作用域。
///
/// 挂在 MaterialApp 之上，因此被 push 出来的二级页面（下载历史、本地视频库、
/// 搜索页）都能拿到同一份数据，不需要一层层透传构造参数。
class VideoScope extends InheritedWidget {
  const VideoScope({
    super.key,
    required this.prefs,
    required this.collection,
    required this.share,
    this.bookmarks,
    this.library,
    this.files,
    this.cache,
    required super.child,
  });

  final VideoPrefsController prefs;
  final VideoCollectionStore collection;
  final MediaShare share;
  final VideoBookmarksStore? bookmarks;
  final VideoLibrary? library;
  final AppFiles? files;
  final RemoteVideoCacheController? cache;

  static VideoScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VideoScope>();

  static VideoScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'VideoScope 未挂载');
    return scope!;
  }

  @override
  bool updateShouldNotify(VideoScope oldWidget) =>
      prefs != oldWidget.prefs ||
      collection != oldWidget.collection ||
      share != oldWidget.share ||
      bookmarks != oldWidget.bookmarks ||
      library != oldWidget.library ||
      files != oldWidget.files ||
      cache != oldWidget.cache;
}
