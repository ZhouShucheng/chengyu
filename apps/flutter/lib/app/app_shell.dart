import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../capabilities/files/app_files.dart';
import '../capabilities/music_feed/music_feed.dart';
import '../capabilities/share/share.dart';
import '../capabilities/music_library/music_library.dart';
import '../capabilities/notify/notify.dart';
import '../capabilities/platform_login/platform_login.dart';
import '../capabilities/playback/playback.dart';
import '../capabilities/player_system/player_system.dart';
import '../capabilities/storage/local_database.dart';
import '../capabilities/sync/sync.dart';
import '../capabilities/system/system_navigation.dart';
import '../capabilities/vault/vault.dart';
import '../capabilities/video_feed/video_feed.dart';
import '../capabilities/video_library/video_library.dart';
import '../features/media/history_storage.dart';
import '../features/media/task.dart';
import '../features/media/task_runner.dart';
import '../features/media/task_sink.dart';
import '../features/music/pages/downloaded_music_page.dart';
import '../features/music/pages/local_music_page.dart';
import '../features/music/pages/music_home_page.dart';
import '../features/music/pages/music_recommendation_settings_page.dart';
import '../features/music/pages/music_search_page.dart';
import '../features/music/player/music_navigation.dart';
import '../features/music/player/music_player_stage.dart';
import '../features/music/session/music_database.dart';
import '../features/music/session/music_library_controller.dart';
import '../features/music/session/music_library_store.dart';
import '../features/music/session/music_online_cache_controller.dart';
import '../features/music/session/music_player_mode.dart';
import '../features/music/session/music_progress_store.dart';
import '../features/music/session/music_recent_controller.dart';
import '../features/music/session/music_recent_store.dart';
import '../features/music/session/music_recommendation_controller.dart';
import '../features/music/session/music_session.dart';
import '../features/music/session/music_session_store.dart';
import '../features/music/session/music_taste_store.dart';
import '../features/music/session/bilibili_account_library_controller.dart';
import '../features/music/session/netease_account_library_controller.dart';
import '../features/music/session/qq_account_library_controller.dart';
import '../features/music/session/soda_account_library_controller.dart';
import '../features/music/session/youtube_account_library_controller.dart';
import '../features/music/session/music_sources.dart';
import '../features/music/widgets/mini_music_player.dart';
import '../features/music/widgets/music_cover_theme.dart';
import '../features/music/widgets/music_tab_cover.dart';
import '../features/platform_login/platform_login_controller.dart';
import '../features/video/pages/video_home_page.dart';
import '../features/video/pages/video_search_page.dart';
import '../features/video/player/video_feed_player.dart';
import '../features/video/player/video_route.dart';
import '../features/video/session/video_catalog.dart';
import '../features/video/session/video_feed_controller.dart';
import '../features/video/session/video_feed_session.dart';
import '../features/video/session/video_prefs_controller.dart';
import '../features/video/session/video_progress_store.dart';
import '../features/video/session/video_stores.dart';
import '../features/video/widgets/video_source_sheet.dart';
import '../ui/ui.dart';
import '../features/bookmarks/bookmark_import.dart';
import '../features/bookmarks/bookmark_store.dart';
import '../features/bookmarks/bookmarks_page.dart';
import '../features/home/home_hub.dart';
import '../features/home/home_layout_store.dart';
import '../features/settings/account_store.dart';
import '../features/settings/media_settings.dart';
import '../features/settings/settings_page.dart';
import '../features/themes/motion_preset_controller.dart';
import '../features/themes/theme_controller.dart';
import '../features/tools/tools_page.dart';
import 'home_modules.dart';

/// 底部标签外壳：首页 / 书签 / 音乐 / 工具 / 设置（不支持本地播放时隐藏音乐）；
/// 注入主题、插槽与共享 store。
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 0,
    this.theme,
    this.motionPresets,
    this.files,
    this.systemNavigation,
    this.videoLibrary,
    this.playback,
    this.playerSystem,
    this.videoProgressStore,
    this.mediaTasks,
    this.musicSession,
    this.musicFeedSession,
    this.recommendationsSlot,
    this.musicLibrary,
    this.musicPlayerMode,
    this.onlineCache,
    this.settings,
    this.platformLogin,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.videoPrefs,
    this.videoCollection,
    this.videoBookmarks,
    this.videoShare,
  });

  /// 截图与测试用；正常启动时由 `?tab=` 覆盖。
  final int initialIndex;

  /// 主题控制器由根节点注入；单独渲染时自建一个内存实例。
  final ThemeController? theme;

  /// 全局动画预设由根节点注入；单独渲染时自建实例。
  final MotionPresetStore? motionPresets;

  /// 文件能力由根节点注入；单独渲染或测试时替换默认原生实现。
  final AppFiles? files;

  /// 系统返回 / 回到桌面能力；单独渲染或测试时替换默认原生实现。
  final SystemNavigation? systemNavigation;

  /// 本地视频库、公共播放能力与播放进度；测试可注入。
  final VideoLibrary? videoLibrary;
  final PlaybackEngine? playback;
  final PlayerSystem? playerSystem;
  final VideoProgressStore? videoProgressStore;

  /// 下载任务存储与全局音乐会话；生产环境由根节点注入，独立渲染时自建。
  final MediaTaskStore? mediaTasks;
  final MusicPlaybackSession? musicSession;

  /// 仿汽水推荐流播放器会话；生产环境由根节点注入，独立渲染时自建。
  final MusicPlaybackSession? musicFeedSession;

  /// 推荐 / 歌词控制器注册槽；根节点在 Navigator 之上提供给全屏播放页。
  final ValueNotifier<MusicRecommendationController?>? recommendationsSlot;
  final MusicLibraryController? musicLibrary;
  final MusicPlayerModeController? musicPlayerMode;

  /// 在线缓存控制器；生产环境由根节点注入，独立渲染时自建。
  final MusicOnlineCacheController? onlineCache;

  /// 在线推荐等媒体设置；单独渲染或测试时替换默认原生实现。
  final MediaSettingsStore? settings;

  /// 平台登录管理控制器；单独渲染或测试时可注入。
  final PlatformLoginController? platformLogin;

  /// 汽水音乐账号库控制器；单独渲染或测试时可注入。
  final SodaAccountLibraryController? sodaLibrary;

  /// QQ 音乐账号库控制器；单独渲染或测试时可注入。
  final QqAccountLibraryController? qqLibrary;

  /// 网易云音乐账号库控制器；单独渲染或测试时可注入。
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;

  /// 视频偏好、收藏 / 最近播放、播放标记与分享；由根节点注入，独立渲染时自建。
  final VideoPrefsController? videoPrefs;
  final VideoCollectionStore? videoCollection;
  final VideoBookmarksStore? videoBookmarks;
  final MediaShare? videoShare;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _doubleBackWindow = Duration(seconds: 2);

  late int _index;
  late final SystemNavigation _systemNavigation;
  late final AppFiles _files;
  late final VideoLibrary _videoLibrary;
  late final PlaybackEngine _playback;
  late final PlayerSystem _playerSystem;
  late final VideoProgressStore _videoProgressStore;
  late final MediaTaskStore _mediaTasks;
  late final bool _ownsMediaTasks;
  late final MusicPlaybackSession _musicSession;
  late final bool _ownsMusicSession;
  late final MusicPlaybackSession _feedSession;
  late final bool _ownsMusicFeedSession;
  late final MusicLibraryController _musicLibrary;
  late final bool _ownsMusicLibrary;
  late final MusicPlayerModeController _musicPlayerMode;
  late final bool _ownsMusicPlayerMode;
  late final ValueNotifier<bool> _hasMusicTrack;
  bool _feedWasPlaying = false;
  late final MediaSettingsStore _settings;
  late final bool _ownsSettings;
  late final MusicOnlineCacheController _onlineCache;
  late final bool _ownsOnlineCache;
  MusicRecentController? _fallbackRecent;
  late final SodaIdentityStore _sodaIdentityStore;
  late final QqIdentityStore _qqIdentityStore;
  late final NeteaseIdentityStore _neteaseIdentityStore;
  late final BilibiliIdentityStore _bilibiliIdentityStore;
  late final YoutubeIdentityStore _youtubeIdentityStore;
  late final PlatformLoginController _platformLogin;
  late final bool _ownsPlatformLogin;
  late final SodaAccountLibraryController _sodaLibrary;
  late final bool _ownsSodaLibrary;
  late final QqAccountLibraryController _qqLibrary;
  late final bool _ownsQqLibrary;
  late final NeteaseAccountLibraryController _neteaseLibrary;
  late final bool _ownsNeteaseLibrary;
  late final BilibiliAccountLibraryController _bilibiliLibrary;
  late final bool _ownsBilibiliLibrary;
  late final YoutubeAccountLibraryController _youtubeLibrary;
  late final bool _ownsYoutubeLibrary;
  late final MusicRecommendationController _musicRecommendations;
  late final BookmarkStore _bookmarks;
  late final VideoPrefsController _videoPrefs;
  late final bool _ownsVideoPrefs;
  late final VideoCollectionStore _videoCollection;
  late final bool _ownsVideoCollection;
  late final VideoBookmarksStore _videoBookmarks;
  late final bool _ownsVideoBookmarks;
  late final MediaShare _videoShare;
  late final VideoCatalog _videoCatalog;
  late final VideoFeedSession _videoSession;
  late final VideoFeedController _videoController;
  late final AccountStore _account;
  late final ThemeController _theme;
  late final bool _ownsTheme;
  late final MotionPresetStore _motionPresets;
  late final bool _ownsMotionPresets;
  late final Future<void> _bookmarksReady;
  bool _drainingShared = false;
  late final HomeModuleCatalog _homeCatalog;
  late final HomeLayoutStore _homeLayout;
  late final AnimationController _drawerController;
  bool _drawerOpen = false;
  bool _exitArmed = false;
  Timer? _exitTimer;
  bool _videoFeedResumeOnReturn = false;
  bool _videoFeedLandscape = false;

  @override
  void initState() {
    super.initState();
    _drawerController = AnimationController(
      vsync: this,
      duration: Duration.zero,
    );
    WidgetsBinding.instance.addObserver(this);
    _files = widget.files ?? createAppFiles();
    _systemNavigation = widget.systemNavigation ?? createSystemNavigation();
    _videoLibrary = widget.videoLibrary ?? createVideoLibrary();
    _playback = widget.playback ?? createPlaybackEngine();
    _playerSystem = widget.playerSystem ?? createPlayerSystem();
    final maxTab = _playback.supported ? 4 : 3;
    final requested = int.tryParse(Uri.base.queryParameters['tab'] ?? '');
    _index = requested != null && requested >= 0 && requested <= maxTab
        ? requested
        : widget.initialIndex;
    _ownsMusicPlayerMode = widget.musicPlayerMode == null;
    _musicPlayerMode = widget.musicPlayerMode ?? MusicPlayerModeController();
    _musicPlayerMode.addListener(_onMusicPlayerModeChanged);
    _videoProgressStore =
        widget.videoProgressStore ?? JsonVideoProgressStore(files: _files);
    _ownsVideoPrefs = widget.videoPrefs == null;
    _videoPrefs =
        widget.videoPrefs ??
        VideoPrefsController(sink: JsonVideoPrefsSink(_files));
    if (_ownsVideoPrefs) unawaited(_videoPrefs.load());
    _videoPrefs.addListener(_onVideoPrefsChanged);
    _ownsVideoCollection = widget.videoCollection == null;
    _videoCollection =
        widget.videoCollection ??
        VideoCollectionStore(sink: JsonVideoCollectionSink(_files));
    if (_ownsVideoCollection) unawaited(_videoCollection.load());
    _ownsVideoBookmarks = widget.videoBookmarks == null;
    _videoBookmarks =
        widget.videoBookmarks ??
        VideoBookmarksStore(sink: JsonVideoBookmarksSink(_files));
    if (_ownsVideoBookmarks) unawaited(_videoBookmarks.load());
    _videoShare = widget.videoShare ?? createMediaShare();
    final vault = createCredentialVault();
    _ownsSettings = widget.settings == null;
    if (widget.settings != null) {
      _settings = widget.settings!;
    } else {
      _settings = MediaSettingsStore(
        sink: JsonMediaSettingsSink(_files),
        vault: vault,
      );
      unawaited(_settings.init());
    }
    LocalDatabase? fallbackDb;
    MusicDatabase? fallbackDatabase;
    if (widget.musicSession == null || widget.onlineCache == null) {
      fallbackDb = createLocalDatabase(
        directory: _files.supportDir,
        fileName: 'music.db',
      );
      fallbackDatabase = fallbackDb == null
          ? null
          : MusicDatabase(files: _files, db: fallbackDb);
    }
    _ownsOnlineCache = widget.onlineCache == null;
    if (widget.onlineCache != null) {
      _onlineCache = widget.onlineCache!;
    } else {
      _onlineCache = MusicOnlineCacheController(
        settings: _settings,
        database: fallbackDatabase,
      );
      unawaited(_onlineCache.init());
    }
    _ownsMusicSession = widget.musicSession == null;
    if (widget.musicSession != null) {
      _musicSession = widget.musicSession!;
    } else {
      final recent = MusicRecentController(
        store: fallbackDatabase == null
            ? JsonMusicRecentStore(files: _files)
            : SqliteMusicRecentStore(database: fallbackDatabase),
        settings: _settings,
      );
      _fallbackRecent = recent;
      final session = MusicPlaybackSession(
        engine: _playback,
        progressStore: JsonMusicProgressStore(files: _files),
        sessionStore: JsonMusicSessionStore(files: _files),
        recentController: recent,
        tasteStore: JsonMusicTasteStore(files: _files),
        onlineCache: _onlineCache,
      );
      _musicSession = session;
      unawaited(session.init());
    }
    _ownsMusicFeedSession = widget.musicFeedSession == null;
    if (widget.musicFeedSession != null) {
      _feedSession = widget.musicFeedSession!;
    } else {
      final feed = MusicPlaybackSession(
        engine: _playback,
        progressStore: _musicSession.progressStore,
        sessionStore: MemoryMusicSessionStore(),
        recentController: _musicSession.recent,
        tasteController: _musicSession.taste,
        onlineCache: _onlineCache,
        snapshotEnabled: false,
      );
      _feedSession = feed;
      unawaited(feed.init());
    }
    _ownsMusicLibrary = widget.musicLibrary == null;
    _musicLibrary =
        widget.musicLibrary ??
        MusicLibraryController(store: JsonMusicLibraryStore(files: _files));
    if (_ownsMusicLibrary) unawaited(_musicLibrary.load());
    _hasMusicTrack = ValueNotifier<bool>(_musicSession.hasTrack);
    _feedWasPlaying = _feedSession.playing;
    _musicSession.addListener(_onMusicSessionChanged);
    _feedSession.addListener(_onFeedSessionChanged);
    _ownsTheme = widget.theme == null;
    _theme = widget.theme ?? ThemeController(files: _files);
    if (_ownsTheme) unawaited(_theme.init());
    _ownsMotionPresets = widget.motionPresets == null;
    _motionPresets = widget.motionPresets ?? MotionPresetStore(files: _files);
    if (_ownsMotionPresets) unawaited(_motionPresets.init());
    _sodaIdentityStore = JsonSodaIdentityStore(files: _files);
    _qqIdentityStore = JsonQqIdentityStore(files: _files);
    _neteaseIdentityStore = JsonNeteaseIdentityStore(files: _files);
    _bilibiliIdentityStore = JsonBilibiliIdentityStore(files: _files);
    _youtubeIdentityStore = JsonYoutubeIdentityStore(files: _files);
    _ownsPlatformLogin = widget.platformLogin == null;
    _platformLogin =
        widget.platformLogin ??
        PlatformLoginController(
          vault: vault,
          providers: PlatformLoginRegistry.createDefaultProviders(
            sodaIdentityStore: _sodaIdentityStore,
          ),
        );
    if (_ownsPlatformLogin) unawaited(_platformLogin.init());
    _ownsSodaLibrary = widget.sodaLibrary == null;
    _sodaLibrary =
        widget.sodaLibrary ??
        SodaAccountLibraryController(platformLogin: _platformLogin);
    _ownsQqLibrary = widget.qqLibrary == null;
    _qqLibrary =
        widget.qqLibrary ??
        QqAccountLibraryController(platformLogin: _platformLogin);
    _ownsNeteaseLibrary = widget.neteaseLibrary == null;
    _neteaseLibrary =
        widget.neteaseLibrary ??
        NeteaseAccountLibraryController(platformLogin: _platformLogin);
    _ownsBilibiliLibrary = widget.bilibiliLibrary == null;
    _bilibiliLibrary =
        widget.bilibiliLibrary ??
        BilibiliAccountLibraryController(platformLogin: _platformLogin);
    _ownsYoutubeLibrary = widget.youtubeLibrary == null;
    _youtubeLibrary =
        widget.youtubeLibrary ??
        YoutubeAccountLibraryController(platformLogin: _platformLogin);
    _musicRecommendations = MusicRecommendationController(
      session: _feedSession,
      normalSession: _musicSession,
      settings: _settings,
      platformLogin: _platformLogin,
      sodaIdentityStore: _sodaIdentityStore,
      qqIdentityStore: _qqIdentityStore,
      neteaseIdentityStore: _neteaseIdentityStore,
      bilibiliIdentityStore: _bilibiliIdentityStore,
      youtubeIdentityStore: _youtubeIdentityStore,
      shouldAutoPlay: () => !_musicSession.hasTrack,
      onlineCache: _onlineCache,
      localSource: LocalMusicFeedSource(
        loadLocal: _loadLocalFeedItems,
        loadDownloaded: _loadDownloadedFeedItems,
        loadTaste: () async {
          await _musicSession.taste.ensureLoaded();
          return _musicSession.taste.recommendationSignals();
        },
      ),
    );
    widget.recommendationsSlot?.value = _musicRecommendations;
    _musicSession.refreshRemoteTrack =
        _musicRecommendations.resolveLibraryPlayback;
    _onlineCache.lyricsFetcher = _musicRecommendations.fetchLyricsFor;
    _onlineCache.isPlayingCachedTrack = _isPlayingCachedTrack;
    _ownsMediaTasks = widget.mediaTasks == null;
    if (widget.mediaTasks != null) {
      _mediaTasks = widget.mediaTasks!;
    } else {
      final history = createMediaHistorySinks(_files);
      final storage = _files is DownloadStorage
          ? _files as DownloadStorage
          : createDownloadStorage();
      _mediaTasks = MediaTaskStore(
        runner: DefaultMediaTaskRunner(files: _files, storage: storage),
        history: history.media,
        sink: JsonMediaTaskSink(_files),
        storage: storage,
        downloadFolder: () => _settings.settings.downloadFolder,
        notifier: createTaskNotifier(),
        concurrency: _settings.settings.downloadConcurrency,
      )..init();
    }
    _bookmarks = BookmarkStore(
      sink: JsonBookmarkSink(_files),
      trashSink: JsonBookmarkTrashSink(_files),
    );
    _bookmarksReady = _bookmarks.init();
    _videoCatalog = VideoCatalog(library: _videoLibrary, tasks: _mediaTasks);
    final videoRouter = VideoPlaybackRouter();
    _videoSession = VideoFeedSession(
      engine: _playback,
      progress: _videoProgressStore,
      collection: _videoCollection,
      prefs: _videoPrefs,
      bookmarks: _videoBookmarks,
      resolvePlayback: videoRouter.resolve,
      onPlaybackStarted: _pauseMusicForVideo,
    );
    _videoController = VideoFeedController(
      catalog: _videoCatalog,
      collection: _videoCollection,
      session: _videoSession,
      prefs: _videoPrefs,
      router: videoRouter,
    );
    if (_index == 1 && _playback.supported) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_videoController.ensureStarted());
      });
    }
    _homeCatalog = buildHomeModuleCatalog(
      settings: _settings,
      videoLibrary: _videoLibrary,
      playback: _playback,
      playerSystem: _playerSystem,
      progressStore: _videoProgressStore,
      tasks: _mediaTasks,
      musicSession: _musicSession,
      musicLibrary: _musicLibrary,
      bookmarks: _bookmarks,
      files: _files,
      onVideoPlaybackStarted: _pauseMusicForVideo,
    );
    _homeLayout = HomeLayoutStore(
      sink: JsonHomeLayoutSink(_files),
      defaults: _homeCatalog.defaultTiles,
    )..init();
    _account = AccountStore(
      files: _files,
      vault: vault,
      api: createSyncApi(),
      bookmarks: _bookmarks,
      settings: _settings,
    );
    unawaited(_account.init());
    _applyModePolicy();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_drainIncomingShares());
    });
  }

  void _onMusicSessionChanged() {
    final hasTrack = _musicSession.hasTrack;
    if (_hasMusicTrack.value != hasTrack) _hasMusicTrack.value = hasTrack;
    // 普通播放器开始加载 / 播放：立即暂停推荐流并记住当前曲 / 位置，
    // 避免推荐流在普通会话加载期间继续通知而误清空普通会话。
    if (_musicSession.hasTrack && _feedSession.playing) {
      unawaited(_feedSession.pause());
    }
  }

  void _onFeedSessionChanged() {
    final playing = _feedSession.playing;
    final started = playing && !_feedWasPlaying;
    _feedWasPlaying = playing;
    // 只在推荐流真正从暂停变为播放时关闭普通播放器（迷你条随之消失）；
    // 播放中的位置 / 状态通知不应关闭正在加载或播放的普通会话。
    if (started && _musicSession.hasTrack) {
      unawaited(_musicSession.close());
    }
  }

  bool _isPlayingCachedTrack() {
    final normal = _musicSession.currentTrack;
    if (_musicSession.playing &&
        normal != null &&
        _onlineCache.isCached(normal)) {
      return true;
    }
    final feed = _feedSession.currentTrack;
    if (_feedSession.playing && feed != null && _onlineCache.isCached(feed)) {
      return true;
    }
    return false;
  }

  void _pauseMusicForVideo() {
    unawaited(_musicSession.pause());
    unawaited(_feedSession.pause());
  }

  /// 听歌模式切换时同步会话策略：仿汽水模式不保存/恢复普通播放器快照，
  /// 并让推荐流暂停保留状态；经典模式恢复普通播放器快照持久化。
  void _applyModePolicy() {
    if (_musicPlayerMode.isSoda) {
      unawaited(_musicSession.setSnapshotEnabled(false));
      if (_musicSession.restoredFromSnapshot) {
        unawaited(_musicSession.close());
      }
    } else {
      unawaited(_musicSession.setSnapshotEnabled(true));
      if (_feedSession.playing) unawaited(_feedSession.pause());
    }
  }

  void _onMusicPlayerModeChanged() {
    _applyModePolicy();
    if (mounted) setState(() {});
  }

  bool get _showMusic => _playback.supported;

  bool get _showVideo => _playback.supported;

  int get _videoTab => _showVideo ? 1 : -1;

  bool get _onVideoFeedTab => _showVideo && _index == _videoTab;

  int get _musicTab => _showMusic ? 2 : -1;

  int get _settingsTab => _showMusic ? 4 : 3;

  bool get _onSodaMusicTab =>
      _showMusic && _index == _musicTab && _musicPlayerMode.isSoda;

  void _handleHomeExternalModule(String id, {String? tileId}) {
    if (id == 'music' && _showMusic) _selectTab(_musicTab);
    if (id == 'bookmarks') {
      unawaited(openBookmarksPage(context, store: _bookmarks, files: _files));
    }
  }

  void _openMusicSearch() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => MusicSearchPage(
          tasks: _mediaTasks,
          session: _musicSession,
          library: _musicLibrary,
        ),
      ),
    );
  }

  Future<List<MusicFeedLocalItem>> _loadLocalFeedItems() async {
    await _musicLibrary.load();
    if (_musicLibrary.supported &&
        _musicLibrary.permission == MusicLibraryPermission.granted &&
        _musicLibrary.items.isEmpty) {
      await _musicLibrary.refresh();
    }
    return [
      for (final item in _musicLibrary.items) localFeedItemFromLocalMusic(item),
    ];
  }

  Future<List<MusicFeedLocalItem>> _loadDownloadedFeedItems() async {
    await _mediaTasks.loadAllHistory();
    return [
      for (final track in downloadedMusicTracks(_mediaTasks))
        localFeedItemFromTrack(track),
    ];
  }

  Future<void> _refreshLocalRecommendationIfEmpty() async {
    if (!mounted ||
        !_musicRecommendations.ready ||
        !_musicRecommendations.isLocalSource ||
        _feedSession.hasTrack) {
      return;
    }
    await _musicRecommendations.startFresh();
  }

  Future<void> _openLocalMusic() async {
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) =>
            LocalMusicPage(controller: _musicLibrary, session: _musicSession),
      ),
    );
    if (mounted) await _refreshLocalRecommendationIfEmpty();
  }

  Future<void> _openDownloadedMusic() async {
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => DownloadedMusicPage(tasks: _mediaTasks, session: _musicSession),
      ),
    );
    if (mounted) await _refreshLocalRecommendationIfEmpty();
  }

  void _openMusicLibrary() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => _MusicLibraryRoutePage(
          tasks: _mediaTasks,
          session: _musicSession,
          library: _musicLibrary,
          onlineCache: _onlineCache,
          sodaLibrary: _sodaLibrary,
          qqLibrary: _qqLibrary,
          neteaseLibrary: _neteaseLibrary,
          bilibiliLibrary: _bilibiliLibrary,
          youtubeLibrary: _youtubeLibrary,
          playback: _playback,
          playerSystem: _playerSystem,
          progressStore: _videoProgressStore,
          onVideoPlaybackStarted: _pauseMusicForVideo,
        ),
      ),
    );
  }

  void _openMusicRecommendationSettings() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => MusicRecommendationSettingsPage(
          store: _settings,
          platformLogin: _platformLogin,
          sodaIdentityStore: _sodaIdentityStore,
          qqIdentityStore: _qqIdentityStore,
          neteaseIdentityStore: _neteaseIdentityStore,
          bilibiliIdentityStore: _bilibiliIdentityStore,
          youtubeIdentityStore: _youtubeIdentityStore,
        ),
      ),
    );
  }

  Widget _buildVideoTab({required bool active}) {
    final t = context.tokens;
    return VideoFeedPlayer(
      session: _videoSession,
      prefs: _videoPrefs,
      feedController: _videoController,
      system: _playerSystem,
      share: _videoShare,
      files: _files,
      embedded: true,
      active: active,
      bottomInset:
          t.metrics.tabBarHeight + MediaQuery.paddingOf(context).bottom,
      onHome: () => unawaited(_openVideoHome()),
      onSearch: _openVideoSearch,
      onOpenSource: _openVideoSource,
      onOpenSeries: _openVideoSeriesFromFeed,
      onLandscapeChanged: (value) {
        if (!mounted || _videoFeedLandscape == value) return;
        setState(() => _videoFeedLandscape = value);
      },
    );
  }

  /// 视频 tab 永远落在推荐流；视频首页像音乐库一样从推荐流点开，
  /// 是带返回键的二级页，返回 / 「开始刷剧」回到推荐流并保留队列与位置。
  Future<void> _openVideoHome() async {
    final resume = _videoSession.playing;
    if (resume) unawaited(_videoSession.pause());
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (routeContext) => PixelPage(
          child: VideoHomePage(
            session: _videoSession,
            prefs: _videoPrefs,
            collection: _videoCollection,
            catalog: _videoCatalog,
            library: _videoLibrary,
            tasks: _mediaTasks,
            playback: _playback,
            progressStore: _videoProgressStore,
            playerSystem: _playerSystem,
            share: _videoShare,
            musicSession: _musicSession,
            onVideoPlaybackStarted: _pauseMusicForVideo,
            onOpenFeed: () => Navigator.of(routeContext).maybePop(),
            onBack: () => Navigator.of(routeContext).maybePop(),
          ),
        ),
      ),
    );
    if (!mounted || !resume) return;
    if (_index != _videoTab ||
        _videoSession.playing ||
        _videoSession.status != VideoFeedStatus.ready) {
      return;
    }
    unawaited(_videoSession.togglePlay());
  }

  Widget _buildMusicTab({required bool active}) {
    if (_musicPlayerMode.isSoda) {
      return ValueListenableBuilder<bool>(
        valueListenable: _hasMusicTrack,
        builder: (context, hasNormalTrack, _) {
          final t = context.tokens;
          return MusicPlayerStage(
            session: _feedSession,
            modeController: _musicPlayerMode,
            embedded: true,
            active: active,
            bottomOverlayInset: hasNormalTrack
                ? MusicMiniPlayer.heightFor(t) + t.metrics.xs
                : 0,
            onCollapse: () {},
            onOpenLibrary: _openMusicLibrary,
            onOpenSearch: _openMusicSearch,
            onOpenLocal: () => unawaited(_openLocalMusic()),
            onOpenDownloaded: () => unawaited(_openDownloadedMusic()),
            recommendations: _musicRecommendations,
            sodaLibrary: _sodaLibrary,
            neteaseLibrary: _neteaseLibrary,
            bilibiliLibrary: _bilibiliLibrary,
            youtubeLibrary: _youtubeLibrary,
            onOpenRecommendationSettings: _openMusicRecommendationSettings,
          );
        },
      );
    }
    return MusicHomePage(
      tasks: _mediaTasks,
      session: _musicSession,
      library: _musicLibrary,
      onlineCache: _onlineCache,
      sodaLibrary: _sodaLibrary,
      qqLibrary: _qqLibrary,
      neteaseLibrary: _neteaseLibrary,
      bilibiliLibrary: _bilibiliLibrary,
      youtubeLibrary: _youtubeLibrary,
      playback: _playback,
      playerSystem: _playerSystem,
      progressStore: _videoProgressStore,
      onVideoPlaybackStarted: _pauseMusicForVideo,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resetExitConfirmation();
    if (state == AppLifecycleState.resumed) {
      unawaited(_drainIncomingShares());
    }
  }

  Future<void> _drainIncomingShares() async {
    if (_drainingShared) return;
    final source = _files;
    if (source is! SharedFileSource) return;
    _drainingShared = true;
    try {
      await _bookmarksReady;
      if (!mounted) return;
      final files = await (source as SharedFileSource).takeSharedFiles();
      if (!mounted || files.isEmpty) return;
      final result = importBookmarkFiles(_bookmarks, files);
      if (!mounted) return;
      unawaited(openBookmarksPage(context, store: _bookmarks, files: _files));
      await showBookmarkImportResult(context, result, preferDialog: true);
    } on PickedFilesException catch (error) {
      if (!mounted) return;
      showPixelToast(context, error.message);
    } catch (_) {
      // 分享读取失败不影响当前页面
    } finally {
      _drainingShared = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _exitTimer?.cancel();
    _exitTimer = null;
    _drawerController.dispose();
    _homeLayout.dispose();
    if (identical(widget.recommendationsSlot?.value, _musicRecommendations)) {
      widget.recommendationsSlot?.value = null;
    }
    _musicRecommendations.dispose();
    if (_ownsOnlineCache) _onlineCache.dispose();
    _fallbackRecent?.dispose();
    if (_ownsSodaLibrary) _sodaLibrary.dispose();
    if (_ownsQqLibrary) _qqLibrary.dispose();
    if (_ownsNeteaseLibrary) _neteaseLibrary.dispose();
    if (_ownsBilibiliLibrary) _bilibiliLibrary.dispose();
    if (_ownsYoutubeLibrary) _youtubeLibrary.dispose();
    if (_ownsPlatformLogin) _platformLogin.dispose();
    if (_ownsSettings) _settings.dispose();
    _videoPrefs.removeListener(_onVideoPrefsChanged);
    _videoController.dispose();
    _videoSession.dispose();
    if (_ownsVideoPrefs) _videoPrefs.dispose();
    if (_ownsVideoCollection) _videoCollection.dispose();
    if (_ownsVideoBookmarks) _videoBookmarks.dispose();
    _musicSession.removeListener(_onMusicSessionChanged);
    _feedSession.removeListener(_onFeedSessionChanged);
    _musicPlayerMode.removeListener(_onMusicPlayerModeChanged);
    _hasMusicTrack.dispose();
    if (_ownsMediaTasks) _mediaTasks.dispose();
    if (_ownsMusicFeedSession) _feedSession.dispose();
    if (_ownsMusicSession) _musicSession.dispose();
    if (_ownsMusicLibrary) _musicLibrary.dispose();
    if (_ownsMusicPlayerMode) _musicPlayerMode.dispose();
    _bookmarks.dispose();
    _account.dispose();
    if (_ownsMotionPresets) _motionPresets.dispose();
    if (_ownsTheme) _theme.dispose();
    super.dispose();
  }

  void _setDrawerOpen(bool value) {
    if (_drawerOpen == value) return;
    if (value) _resetExitConfirmation();
    final clip = effectiveOperationClip(context, MotionOperation.drawerToggle);
    final duration = motionClipDurationFor(context, clip);
    setState(() => _drawerOpen = value);
    _drawerController.duration = duration;
    if (duration == Duration.zero) {
      _drawerController.value = value ? 1 : 0;
    } else if (value) {
      _drawerController.forward();
    } else {
      _drawerController.reverse();
    }
  }

  void _openDrawer() => _setDrawerOpen(true);

  void _closeDrawer() => _setDrawerOpen(false);

  void _selectTab(int value) {
    _resetExitConfirmation();
    if (_homeLayout.editing) _homeLayout.setEditing(false);
    if (_drawerOpen) {
      _drawerController
        ..stop()
        ..value = 0;
    }
    final leavingVideo = _index == 1 && value != 1;
    if (leavingVideo) {
      _videoFeedResumeOnReturn = _videoSession.playing;
    }
    setState(() {
      _index = value;
      _drawerOpen = false;
    });
    if (_playback.supported && value == 1) {
      final resume = _videoFeedResumeOnReturn;
      _videoFeedResumeOnReturn = false;
      unawaited(_ensureVideoFeedReady(resume: resume));
    } else {
      unawaited(_videoSession.pause());
    }
  }

  void _onVideoPrefsChanged() {
    if (!mounted) return;
    setState(() {});
  }

  /// 进入 / 返回推荐流：没有队列就按当前来源起一批；有队列时保持现状，
  /// 只在离开前正在播放且要求续播时恢复播放。
  Future<void> _ensureVideoFeedReady({bool resume = false}) async {
    if (!mounted || !_playback.supported) return;
    final hasQueue = _videoSession.hasQueue;
    await _videoController.ensureStarted(autoPlay: !hasQueue);
    if (!mounted) return;
    if (resume &&
        _videoSession.hasQueue &&
        _videoSession.status == VideoFeedStatus.ready &&
        !_videoSession.playing) {
      await _videoSession.togglePlay();
    }
  }

  void _openVideoSeriesFromFeed() {
    unawaited(
      openVideoSeriesFromFeed(
        context,
        session: _videoSession,
        system: _playerSystem,
        share: _videoShare,
      ),
    );
  }

  void _openVideoSearch() {
    final resume = _videoSession.playing;
    if (resume) unawaited(_videoSession.pause());
    final activeRemote = _videoController.currentSource;
    final reuseActive =
        activeRemote != null && activeRemote.info.id == 'hongguo';
    final remote = reuseActive
        ? activeRemote
        : (VideoFeedRegistry.descriptor('hongguo').available
              ? VideoFeedRegistry.create(
                  'hongguo',
                  catalog: () async => const [],
                )
              : null);
    unawaited(
      Navigator.of(context)
          .push(
            pixelRoute<void>(
              context,
              (_) => VideoSearchPage(
                catalog: _videoCatalog,
                library: _videoLibrary,
                playback: _playback,
                progressStore: _videoProgressStore,
                playerSystem: _playerSystem,
                share: _videoShare,
                onVideoPlaybackStarted: _pauseMusicForVideo,
                remoteSource: remote,
                initialOnline: _videoPrefs.sourceId == 'hongguo',
                disposeRemoteSource: !reuseActive,
              ),
            ),
          )
          .then((_) {
            if (!mounted || !resume) return;
            if (_index != 1 ||
                _videoSession.playing ||
                _videoSession.status != VideoFeedStatus.ready) {
              return;
            }
            unawaited(_videoSession.togglePlay());
          }),
    );
  }

  void _openVideoSource() {
    unawaited(
      showVideoSourceSheet(
        context,
        selectedId: _videoPrefs.sourceId,
        onSelected: (id) => unawaited(_videoController.switchSource(id)),
      ),
    );
  }

  void _resetExitConfirmation({bool dismissToast = true}) {
    _exitTimer?.cancel();
    _exitTimer = null;
    final wasArmed = _exitArmed;
    _exitArmed = false;
    if (dismissToast && wasArmed) dismissPixelToast();
  }

  void _handleSystemBack() {
    if (_drawerOpen) {
      _resetExitConfirmation();
      _closeDrawer();
      return;
    }
    if (_playback.supported && _index == 1 && _videoFeedLandscape) {
      // 横屏全屏由推荐流播放器自己的 PopScope 退出横屏。
      return;
    }
    _handleRootSystemBack();
  }

  void _handleRootSystemBack() {
    if (!_systemNavigation.supportsDoubleBackToHome) {
      _resetExitConfirmation();
      return;
    }
    if (_exitArmed) {
      _resetExitConfirmation();
      unawaited(_systemNavigation.moveToBackground());
      return;
    }
    _exitArmed = true;
    _exitTimer?.cancel();
    _exitTimer = Timer(_doubleBackWindow, () {
      _exitTimer = null;
      _exitArmed = false;
    });
    showPixelToast(
      context,
      '再返回一次回到桌面',
      placement: PixelToastPlacement.center,
      animation: const PixelToastAnimation(holdDuration: _doubleBackWindow),
    );
  }

  @override
  Widget build(BuildContext context) {
    return QqAccountLibraryScope(
      controller: _qqLibrary,
      child: NeteaseAccountLibraryScope(
        controller: _neteaseLibrary,
        child: BilibiliAccountLibraryScope(
          controller: _bilibiliLibrary,
          child: YoutubeAccountLibraryScope(
            controller: _youtubeLibrary,
            child: MusicCoverTheme(
              session: _onSodaMusicTab ? _feedSession : _musicSession,
              enabled: _onSodaMusicTab,
              child: Builder(
                builder: (context) {
                  final t = context.tokens;
                  final routeCurrent = ModalRoute.isCurrentOf(context) ?? true;
                  if (!routeCurrent && (_exitArmed || _exitTimer != null)) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _resetExitConfirmation();
                    });
                  }
                  final themeId = AppThemeScope.of(context).id;
                  return MotionReplay(
                    event: MotionEvent.themeSwitch,
                    trigger: themeId,
                    child: _shell(context, t, routeCurrent: routeCurrent),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shell(
    BuildContext context,
    ThemeTokens t, {
    required bool routeCurrent,
  }) {
    final sodaTab = _onSodaMusicTab;
    final videoTab = _onVideoFeedTab;
    final immersive = sodaTab || videoTab;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final drawerClip = effectiveOperationClip(
      context,
      MotionOperation.drawerToggle,
    );
    final menuTop = math.max(
      0.0,
      (t.metrics.homeHeaderHeight -
              t.metrics.buttonHeight -
              t.metrics.xs -
              t.metrics.homeTabIndicatorHeight) /
          2,
    );
    final interceptSystemBack = _systemNavigation.supportsDoubleBackToHome;
    final tabsStack = MotionReplay(
      event: MotionEvent.tabSwitch,
      trigger: _index,
      child: IndexedStack(
        index: _index,
        children: [
          HomeHub(
            modules: _homeCatalog.modules,
            layoutStore: _homeLayout,
            onOpenExternalModule: _handleHomeExternalModule,
          ),
          if (_showVideo)
            _buildVideoTab(
              // 只看是否在视频 tab：打开整剧 / 更多 / 推荐源 / 搜索 / 视频首页
              // 等上层路由时推荐流会话不能被误暂停（整剧页与它共用同一控制器）。
              active: _index == _videoTab,
            ),
          if (_showMusic)
            _buildMusicTab(
              active: routeCurrent && _index == _musicTab && _onSodaMusicTab,
            ),
          ToolsPage(bookmarks: _bookmarks, files: _files),
          SettingsPage(
            settings: _settings,
            theme: _theme,
            onlineCache: _onlineCache,
            account: _account,
            homeLayout: _homeLayout,
            files: _files,
            motionPresets: _motionPresets,
            platformLogin: _platformLogin,
            sodaIdentityStore: _sodaIdentityStore,
            qqIdentityStore: _qqIdentityStore,
            neteaseIdentityStore: _neteaseIdentityStore,
            bilibiliIdentityStore: _bilibiliIdentityStore,
            youtubeIdentityStore: _youtubeIdentityStore,
            active: _index == _settingsTab,
          ),
        ],
      ),
    );
    return PopScope<Object?>(
      canPop: !interceptSystemBack && !_drawerOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleSystemBack();
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          if (_exitArmed) _resetExitConfirmation();
        },
        child: Scaffold(
          backgroundColor: t.colors.page,
          body: Stack(
            fit: StackFit.expand,
            children: [
              if (!immersive) const Positioned.fill(child: CheckerBackground()),
              Positioned.fill(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _hasMusicTrack,
                  builder: (context, hasTrack, _) {
                    // 仿汽水音乐 tab 整屏铺满，底部 tab 栏透明悬浮在其上；
                    // 普通页面仍为顶部安全区 + 底部迷你条 / tab 栏留白。
                    final reserve = immersive
                        ? 0.0
                        : t.metrics.tabBarHeight +
                              bottomInset +
                              (hasTrack ? MusicMiniPlayer.heightFor(t) : 0.0);
                    return SafeArea(
                      top: !immersive,
                      bottom: false,
                      left: !immersive,
                      right: !immersive,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: reserve),
                        child: tabsStack,
                      ),
                    );
                  },
                ),
              ),
              if (_index != _settingsTab &&
                  !immersive &&
                  _theme.quickButtonVisible)
                Positioned.fill(
                  child: _QuickThemeButtonLayer(
                    theme: _theme,
                    hasMusicTrack: _hasMusicTrack,
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ListenableBuilder(
                  listenable: Listenable.merge([
                    _musicSession,
                    _feedSession,
                    _musicPlayerMode,
                    _musicRecommendations,
                  ]),
                  builder: (context, _) {
                    if (videoTab && _videoFeedLandscape) {
                      return const SizedBox.shrink();
                    }
                    final coverTrack = _musicPlayerMode.isSoda
                        ? _feedSession.currentTrack
                        : _musicSession.currentTrack;
                    // 只有仿汽水推荐流本身在播放、且当前不在音乐 tab 时才在
                    // 底栏音乐缩略图上显示均衡器；普通播放器点播不显示。
                    final feedTabPlaying =
                        _musicPlayerMode.isSoda &&
                        _index != _musicTab &&
                        !_musicSession.playing &&
                        _feedSession.playing &&
                        _feedSession.isFeedQueue &&
                        _musicRecommendations.active;
                    final tabs = [
                      const PixelTabItem(label: '首页'),
                      if (_showVideo) const PixelTabItem(label: '视频'),
                      if (_showMusic)
                        PixelTabItem(
                          label: '音乐',
                          leading: MusicTabCover(
                            track: coverTrack,
                            soda: sodaTab,
                            feedPlaying: feedTabPlaying,
                          ),
                        ),
                      const PixelTabItem(label: '工具'),
                      const PixelTabItem(label: '设置'),
                    ];
                    if (videoTab) {
                      final player = t.player;
                      return PixelTabBar(
                        items: tabs,
                        index: _index,
                        onChanged: _selectTab,
                        overlay: true,
                        overlaySelectedColor: player.foreground,
                        overlayUnselectedColor: player.tabMuted,
                        overrides: {
                          if (_videoTab >= 0)
                            _videoTab: _VideoTabPlayButton(
                              session: _videoSession,
                            ),
                        },
                      );
                    }
                    if (sodaTab) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_musicSession.hasTrack)
                            MusicMiniPlayer(
                              session: _musicSession,
                              onOpen: () => unawaited(
                                openMusicPlayer(
                                  context,
                                  _musicSession,
                                  modeController: _musicPlayerMode,
                                  recommendations: _musicRecommendations,
                                ),
                              ),
                            ),
                          PixelTabBar(
                            items: tabs,
                            index: _index,
                            onChanged: _selectTab,
                            overlay: true,
                            overrides: {
                              if (_musicTab >= 0)
                                _musicTab: _SodaTabPlayButton(
                                  session: _feedSession,
                                ),
                            },
                          ),
                        ],
                      );
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_musicSession.hasTrack)
                          MusicMiniPlayer(
                            session: _musicSession,
                            onOpen: () => unawaited(
                              openMusicPlayer(
                                context,
                                _musicSession,
                                modeController: _musicPlayerMode,
                                recommendations: _musicRecommendations,
                              ),
                            ),
                          ),
                        PixelTabBar(
                          items: tabs,
                          index: _index,
                          onChanged: _selectTab,
                        ),
                      ],
                    );
                  },
                ),
              ),
              PixelDrawer(
                open: _drawerOpen,
                animation: _drawerController,
                clip: drawerClip,
                onClose: _closeDrawer,
                builtIn: [_DrawerModeSection(controller: _musicPlayerMode)],
              ),
              if (_index == 0)
                Positioned.fill(
                  child: SafeArea(
                    bottom: false,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: EdgeInsets.only(
                          left: t.metrics.sm,
                          top: menuTop,
                        ),
                        child: AnimatedBuilder(
                          animation: _drawerController,
                          builder: (context, _) => PixelMenuButton(
                            key: const ValueKey('open-menu'),
                            label: _drawerOpen ? '关闭菜单' : '打开菜单',
                            morph:
                                drawerClip.menuMorph ?? MotionMenuMorph.foldX,
                            progress: motionClipProgress(
                              drawerClip,
                              t.motion,
                              _drawerController.value,
                            ),
                            onTap: _drawerOpen ? _closeDrawer : _openDrawer,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 视频 feed 面覆盖底部「视频」tab 的播放 / 暂停圆键。
class _VideoTabPlayButton extends StatelessWidget {
  const _VideoTabPlayButton({required this.session});

  final VideoFeedSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final hasError = session.status == VideoFeedStatus.error;
        final label = hasError ? '重试' : (session.playing ? '暂停' : '播放');
        final icon = hasError
            ? t.icons.refresh
            : (session.playing ? t.icons.pauseRounded : t.icons.playRounded);
        final color = hasError ? p.error : p.foreground;
        final size = p.tabPlaySize;
        return Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: const ValueKey('video-tab-play'),
            behavior: HitTestBehavior.opaque,
            onTap: () =>
                unawaited(hasError ? session.retry() : session.togglePlay()),
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.surface,
                border: Border.all(color: color, width: t.metrics.border),
              ),
              child: PixelIcon(
                icon,
                size: p.tabPlayIconSize,
                color: color,
                shadows: p.iconShadows,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 仿汽水音乐在「音乐」tab 上覆盖底部中间 tab 的播放 / 暂停圆键。
class _SodaTabPlayButton extends StatelessWidget {
  const _SodaTabPlayButton({required this.session});

  final MusicPlaybackSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final soda = t.soda;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final hasError = session.error != null;
        final label = hasError ? '重试' : (session.playing ? '暂停' : '播放');
        final icon = hasError
            ? t.icons.refresh
            : (session.playing ? t.icons.pauseRounded : t.icons.playRounded);
        final color = hasError ? soda.error : soda.foreground;
        final size = soda.tabPlaySize;
        return Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            key: const ValueKey('soda-tab-play'),
            behavior: HitTestBehavior.opaque,
            onTap: () =>
                unawaited(hasError ? session.retry() : session.togglePlay()),
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: soda.tabPlayStroke),
              ),
              child: PixelIcon(icon, size: soda.tabPlayIconSize, color: color),
            ),
          ),
        );
      },
    );
  }
}

/// 仿汽水音乐顶栏「音乐库」打开的二级页：包一层统一页面骨架，复用音乐首页。
class _MusicLibraryRoutePage extends StatelessWidget {
  const _MusicLibraryRoutePage({
    required this.tasks,
    required this.session,
    required this.library,
    required this.onlineCache,
    required this.sodaLibrary,
    required this.qqLibrary,
    required this.neteaseLibrary,
    required this.bilibiliLibrary,
    required this.youtubeLibrary,
    required this.playback,
    required this.playerSystem,
    required this.progressStore,
    required this.onVideoPlaybackStarted,
  });

  final MediaTaskStore tasks;
  final MusicPlaybackSession session;
  final MusicLibraryController library;
  final MusicOnlineCacheController onlineCache;
  final SodaAccountLibraryController sodaLibrary;
  final QqAccountLibraryController qqLibrary;
  final NeteaseAccountLibraryController neteaseLibrary;
  final BilibiliAccountLibraryController bilibiliLibrary;
  final YoutubeAccountLibraryController youtubeLibrary;
  final PlaybackEngine playback;
  final PlayerSystem playerSystem;
  final VideoProgressStore progressStore;
  final VoidCallback onVideoPlaybackStarted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: const PixelPageHeader(title: '音乐', showBack: true),
          ),
          Expanded(
            child: MusicHomePage(
              tasks: tasks,
              session: session,
              library: library,
              onlineCache: onlineCache,
              sodaLibrary: sodaLibrary,
              qqLibrary: qqLibrary,
              neteaseLibrary: neteaseLibrary,
              bilibiliLibrary: bilibiliLibrary,
              youtubeLibrary: youtubeLibrary,
              playback: playback,
              playerSystem: playerSystem,
              progressStore: progressStore,
              onVideoPlaybackStarted: onVideoPlaybackStarted,
            ),
          ),
        ],
      ),
    );
  }
}

/// 侧边栏内置的「听歌模式」区块：经典模式 / 仿汽水音乐两个单选项。
class _DrawerModeSection extends StatelessWidget {
  const _DrawerModeSection({required this.controller});

  final MusicPlayerModeController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('听歌模式', style: t.type.label.copyWith(color: t.colors.muted)),
          SizedBox(height: t.metrics.xs),
          for (final mode in MusicPlayerMode.values) ...[
            _DrawerModeOption(
              mode: mode,
              selected: controller.mode == mode,
              onTap: () => unawaited(controller.setMode(mode)),
            ),
            if (mode != MusicPlayerMode.values.last)
              SizedBox(height: t.metrics.xs),
          ],
        ],
      ),
    );
  }
}

class _DrawerModeOption extends StatelessWidget {
  const _DrawerModeOption({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final MusicPlayerMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      child: GestureDetector(
        key: ValueKey('drawer-mode-${mode.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.md,
            vertical: t.metrics.sm,
          ),
          decoration: BoxDecoration(
            color: selected ? t.music.accentSoft : t.colors.field,
            borderRadius: t.metrics.buttonRadius,
            border: Border.all(
              color: selected ? t.colors.accent : t.colors.frame,
              width: selected ? t.metrics.border : t.metrics.border / 2,
            ),
          ),
          child: Row(
            children: [
              PixelIcon(
                selected ? t.icons.radioOn : t.icons.radioOff,
                size: t.metrics.icon,
                color: selected ? t.colors.accent : t.colors.icon,
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(
                child: Text(
                  mode.label,
                  style: t.type.body.copyWith(
                    color: selected ? t.colors.text : t.colors.label,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickThemeButtonLayer extends StatefulWidget {
  const _QuickThemeButtonLayer({
    required this.theme,
    required this.hasMusicTrack,
  });

  final ThemeController theme;
  final ValueListenable<bool> hasMusicTrack;

  @override
  State<_QuickThemeButtonLayer> createState() => _QuickThemeButtonLayerState();
}

class _QuickThemeButtonLayerState extends State<_QuickThemeButtonLayer> {
  final GlobalKey _layerKey = GlobalKey();
  Offset? _dragPosition;
  Offset _dragOffset = Offset.zero;
  double _left = 0;
  double _right = 0;
  double _top = 0;
  double _bottom = 0;

  Offset get _position {
    final raw =
        _dragPosition ?? widget.theme.quickButtonPosition ?? const Offset(1, 1);
    return Offset(
      raw.dx.clamp(0.0, 1.0).toDouble(),
      raw.dy.clamp(0.0, 1.0).toDouble(),
    );
  }

  Offset _buttonOffset(Offset normalized) => Offset(
    _left + (_right - _left) * normalized.dx,
    _top + (_bottom - _top) * normalized.dy,
  );

  Offset? _localPosition(Offset global) {
    final box = _layerKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return null;
    return box.globalToLocal(global);
  }

  void _cycle() {
    final themes = widget.theme.themes;
    final index = themes.indexWhere(
      (item) => item.id == widget.theme.currentId,
    );
    final next = themes[(index + 1) % themes.length];
    unawaited(widget.theme.select(next.id));
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final local = _localPosition(details.globalPosition);
    if (local == null) return;
    final position = _position;
    _dragOffset = local - _buttonOffset(position);
    setState(() => _dragPosition = position);
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    final local = _localPosition(details.globalPosition);
    if (local == null) return;
    final target = local - _dragOffset;
    final x = target.dx.clamp(_left, _right).toDouble();
    final y = target.dy.clamp(_top, _bottom).toDouble();
    final xRange = _right - _left;
    final yRange = _bottom - _top;
    setState(() {
      _dragPosition = Offset(
        xRange > 0 ? (x - _left) / xRange : 0,
        yRange > 0 ? (y - _top) / yRange : 0,
      );
    });
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    final position = _dragPosition;
    setState(() => _dragPosition = null);
    if (position != null) {
      unawaited(widget.theme.setQuickButtonPosition(position));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final padding = MediaQuery.paddingOf(context);
    return ValueListenableBuilder<bool>(
      valueListenable: widget.hasMusicTrack,
      builder: (context, hasMusic, _) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final button = t.metrics.quickButton;
          final side = t.metrics.md + 2;
          final miniHeight = hasMusic ? MusicMiniPlayer.heightFor(t) : 0.0;
          _left = side;
          _right = math.max(_left, size.width - side - button);
          _top = padding.top + side;
          _bottom = math.max(
            _top,
            size.height -
                (t.metrics.tabBarHeight +
                    padding.bottom +
                    t.metrics.lg +
                    miniHeight) -
                button,
          );
          final offset = _buttonOffset(_position);
          return Stack(
            key: _layerKey,
            children: [
              Positioned(
                left: offset.dx,
                top: offset.dy,
                child: PixelFloatingButton(
                  icon: t.icons.palette,
                  label: '切换主题，当前 ${widget.theme.current.name}；长按可拖动',
                  onTap: _cycle,
                  onLongPressStart: _onLongPressStart,
                  onLongPressMoveUpdate: _onLongPressMoveUpdate,
                  onLongPressEnd: _onLongPressEnd,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
