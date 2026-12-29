import 'package:flutter/foundation.dart';

import '../capabilities/files/app_files.dart';
import '../capabilities/playback/playback.dart';
import '../capabilities/player_system/player_system.dart';
import '../capabilities/video_library/video_library.dart';
import '../core/home/home_tile.dart';
import '../features/bookmarks/bookmarks_page.dart';
import '../features/bookmarks/bookmark_store.dart';
import '../features/home/coming_soon_page.dart';
import '../features/home/home_module.dart';
import '../features/home/home_overview_page.dart';
import '../features/media/media_page.dart';
import '../features/media/task.dart';
import '../features/music/pages/music_home_page.dart';
import '../features/music/session/music_library_controller.dart';
import '../features/music/session/music_session.dart';
import '../features/video/session/video_progress_store.dart';
import '../features/settings/media_settings.dart';
import '../features/video_library/video_library_page.dart';
import '../ui/ui.dart';

/// 首页模块的组合根：顶部顺序为 笔记 / 首页 / 解析 / 本地视频 / 记账
/// （音乐、视频改由底部 tab 承载，视频把书签挤出 tab，书签只保留磁贴与工具页入口），
/// 首页磁贴默认顺序为 解析 / 本地视频 / 音乐 / 记账 / 笔记 / 书签。
/// 不支持系统媒体库的平台（Web / 桌面）不展示本地视频模块与磁贴；
/// 不支持本地播放的平台同样隐藏音乐磁贴。
class HomeModuleCatalog {
  const HomeModuleCatalog({
    required this.modules,
    required this.defaultTiles,
    required this.homeIndex,
  });

  final List<HomeModule> modules;
  final List<HomeTile> defaultTiles;
  final int homeIndex;
}

HomeModuleCatalog buildHomeModuleCatalog({
  required MediaSettingsStore settings,
  required VideoLibrary videoLibrary,
  required PlaybackEngine playback,
  required PlayerSystem playerSystem,
  required VideoProgressStore progressStore,
  required MediaTaskStore tasks,
  required MusicPlaybackSession musicSession,
  required MusicLibraryController musicLibrary,
  required BookmarkStore bookmarks,
  required AppFiles files,
  required VoidCallback onVideoPlaybackStarted,
}) {
  final showLocalVideo = videoLibrary.supported;
  final showMusic = playback.supported;
  final modules = <HomeModule>[
    HomeModule(
      id: 'notes',
      title: '笔记',
      icon: (tokens) => tokens.icons.notes,
      builder: (context, scope) =>
          ComingSoonPage(title: '笔记', icon: context.tokens.icons.notes),
    ),
    HomeModule(
      id: 'home',
      title: '首页',
      icon: (tokens) => tokens.icons.home,
      builder: (context, scope) => HomeOverviewPage(
        modules: scope.modules,
        store: scope.store,
        onOpenModule: scope.openModule,
      ),
    ),
    HomeModule(
      id: 'parse',
      title: '解析',
      icon: (tokens) => tokens.icons.link,
      builder: (context, scope) => MediaPage(
        settings: settings,
        playback: playback,
        playerSystem: playerSystem,
        progressStore: progressStore,
        tasks: tasks,
        musicSession: musicSession,
        onVideoPlaybackStarted: onVideoPlaybackStarted,
      ),
    ),
    if (showLocalVideo)
      HomeModule(
        id: 'local_video',
        title: '本地视频',
        icon: (tokens) => tokens.icons.movie,
        builder: (context, scope) => LocalVideoLibraryPage(
          library: videoLibrary,
          playback: playback,
          playerSystem: playerSystem,
          progressStore: progressStore,
          onVideoPlaybackStarted: onVideoPlaybackStarted,
        ),
      ),
    if (showMusic)
      HomeModule(
        id: 'music',
        title: '音乐',
        icon: (tokens) => tokens.icons.music,
        showInTabs: false,
        builder: (context, scope) => MusicHomePage(
          tasks: tasks,
          session: musicSession,
          library: musicLibrary,
          playback: playback,
          playerSystem: playerSystem,
          progressStore: progressStore,
          onVideoPlaybackStarted: onVideoPlaybackStarted,
        ),
      ),
    HomeModule(
      id: 'bookmarks',
      title: '书签',
      icon: (tokens) => tokens.icons.bookmarks,
      showInTabs: false,
      builder: (context, scope) =>
          BookmarksPage(store: bookmarks, files: files, showBack: true),
    ),
    HomeModule(
      id: 'ledger',
      title: '记账',
      icon: (tokens) => tokens.icons.ledger,
      builder: (context, scope) =>
          ComingSoonPage(title: '记账', icon: context.tokens.icons.ledger),
    ),
  ];
  final defaultTiles = <HomeTile>[
    const HomeTile(id: 'parse', size: HomeTileSize.wide),
    if (showLocalVideo) const HomeTile(id: 'local_video'),
    if (showMusic) const HomeTile(id: 'music'),
    const HomeTile(
      id: 'bookmarks',
      size: HomeTileSize.wide,
      shape: HomeTileShape.pill,
    ),
    const HomeTile(id: 'ledger', shape: HomeTileShape.cut),
    const HomeTile(id: 'notes', size: HomeTileSize.wide),
  ];
  return HomeModuleCatalog(
    modules: List.unmodifiable(modules),
    defaultTiles: defaultTiles,
    homeIndex: modules.indexWhere((module) => module.id == 'home'),
  );
}
