import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_extensions.dart';
import 'app/app_route_tracker.dart';
import 'app/app_shell.dart';
import 'capabilities/files/app_files.dart';
import 'capabilities/music_feed/sources/soda/soda_identity.dart';
import 'capabilities/storage/local_database.dart';
import 'capabilities/platform_login/platform_login.dart';
import 'capabilities/vault/vault.dart';
import 'capabilities/playback/playback.dart';
import 'capabilities/share/share.dart';
import 'capabilities/video_remote/video_remote.dart';
import 'features/music/widgets/music_overlay_host.dart';
import 'features/music/session/music_database.dart';
import 'features/music/session/music_online_cache_controller.dart';
import 'features/music/session/music_player_mode.dart';
import 'features/music/session/music_progress_store.dart';
import 'features/music/session/music_recent_controller.dart';
import 'features/music/session/music_recent_store.dart';
import 'features/music/session/music_recommendation_controller.dart';
import 'features/music/session/music_session.dart';
import 'features/music/session/music_session_store.dart';
import 'features/music/session/music_taste_store.dart';
import 'features/music/session/bilibili_account_library_controller.dart';
import 'features/music/session/netease_account_library_controller.dart';
import 'features/music/session/qq_account_library_controller.dart';
import 'features/music/session/soda_account_library_controller.dart';
import 'features/music/session/youtube_account_library_controller.dart';
import 'features/platform_login/platform_login_controller.dart';
import 'features/settings/media_settings.dart';
import 'features/settings/media_settings_scope.dart';
import 'features/video/session/video_prefs_controller.dart';
import 'features/video/session/video_scope.dart';
import 'features/video/session/video_stores.dart';
import 'features/themes/motion_preset_controller.dart';
import 'features/themes/theme_controller.dart';
import 'ui/ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 边到边：状态栏 / 导航栏透明，图标明暗由各主题的 AnnotatedRegion 决定。
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(const ChengyuApp());
}

class ChengyuApp extends StatefulWidget {
  const ChengyuApp({super.key});

  @override
  State<ChengyuApp> createState() => _ChengyuAppState();
}

class _ChengyuAppState extends State<ChengyuApp> with WidgetsBindingObserver {
  late final AppFiles _files;
  late final MediaSettingsStore _settings;
  late final MusicRecentController _recent;
  late final MusicOnlineCacheController _onlineCache;
  late final ThemeController _theme;
  late final MotionPresetStore _motionPresets;
  late final PlaybackEngine _playback;
  late final MusicPlaybackSession _musicSession;
  late final MusicPlaybackSession _musicFeedSession;
  late final MusicPlayerModeController _musicPlayerMode;
  late final VideoPrefsController _videoPrefs;
  late final VideoCollectionStore _videoCollection;
  late final VideoBookmarksStore _videoBookmarks;
  late final MediaShare _videoShare;
  late final RemoteVideoCacheController _videoCache;
  final ValueNotifier<MusicRecommendationController?> _musicRecommendations =
      ValueNotifier(null);
  late final PlatformLoginController _platformLogin;
  late final SodaAccountLibraryController _sodaLibrary;
  late final QqAccountLibraryController _qqLibrary;
  late final NeteaseAccountLibraryController _neteaseLibrary;
  late final BilibiliAccountLibraryController _bilibiliLibrary;
  late final YoutubeAccountLibraryController _youtubeLibrary;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final AppRouteTracker _routeTracker = AppRouteTracker();
  bool _motionReady = false;
  Brightness _platformBrightness =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _files = createAppFiles();
    _playback = createPlaybackEngine();
    final vault = createCredentialVault();
    _settings = MediaSettingsStore(
      sink: JsonMediaSettingsSink(_files),
      vault: vault,
    );
    final db = createLocalDatabase(
      directory: _files.supportDir,
      fileName: 'music.db',
    );
    final musicDatabase = db == null
        ? null
        : MusicDatabase(files: _files, db: db);
    _recent = MusicRecentController(
      store: musicDatabase == null
          ? JsonMusicRecentStore(files: _files)
          : SqliteMusicRecentStore(database: musicDatabase),
      settings: _settings,
    );
    _onlineCache = MusicOnlineCacheController(
      settings: _settings,
      database: musicDatabase,
    );
    final progress = JsonMusicProgressStore(files: _files);
    _musicSession = MusicPlaybackSession(
      engine: _playback,
      progressStore: progress,
      sessionStore: JsonMusicSessionStore(files: _files),
      recentController: _recent,
      tasteStore: JsonMusicTasteStore(files: _files),
      onlineCache: _onlineCache,
    );
    _musicFeedSession = MusicPlaybackSession(
      engine: _playback,
      progressStore: progress,
      sessionStore: MemoryMusicSessionStore(),
      recentController: _recent,
      tasteController: _musicSession.taste,
      onlineCache: _onlineCache,
      snapshotEnabled: false,
    );
    _musicPlayerMode = MusicPlayerModeController(
      store: JsonMusicPlayerModeStore(files: _files),
    );
    _videoPrefs = VideoPrefsController(sink: JsonVideoPrefsSink(_files));
    _videoCache = createRemoteVideoCacheController();
    _videoPrefs.addListener(_syncVideoCacheLimit);
    unawaited(
      _videoPrefs.load().then((_) {
        _syncVideoCacheLimit();
        if (_videoCache.supported) {
          unawaited(_videoCache.load());
        }
      }),
    );
    _videoCollection = VideoCollectionStore(
      sink: JsonVideoCollectionSink(_files),
    );
    unawaited(_videoCollection.load());
    _videoBookmarks = VideoBookmarksStore(sink: JsonVideoBookmarksSink(_files));
    unawaited(_videoBookmarks.load());
    _videoShare = createMediaShare();
    _platformLogin = PlatformLoginController(
      vault: vault,
      providers: PlatformLoginRegistry.createDefaultProviders(
        sodaIdentityStore: JsonSodaIdentityStore(files: _files),
      ),
    );
    unawaited(_platformLogin.init());
    _sodaLibrary = SodaAccountLibraryController(platformLogin: _platformLogin);
    _qqLibrary = QqAccountLibraryController(platformLogin: _platformLogin);
    _neteaseLibrary = NeteaseAccountLibraryController(
      platformLogin: _platformLogin,
    );
    _bilibiliLibrary = BilibiliAccountLibraryController(
      platformLogin: _platformLogin,
    );
    _youtubeLibrary = YoutubeAccountLibraryController(
      platformLogin: _platformLogin,
    );
    unawaited(_bootstrapMusic());
    _motionPresets = MotionPresetStore(files: _files);
    _theme = ThemeController(
      files: _files,
      onThemeInstalled: _handleThemeInstalled,
      onThemeUninstalled: _handleThemeUninstalled,
    );
    _theme.addListener(_syncMotionTheme);
    unawaited(_init());
  }

  /// 先读取听歌模式，再决定普通播放器是否恢复 / 保存会话快照。
  Future<void> _bootstrapMusic() async {
    await _settings.init();
    await _onlineCache.init();
    await _musicPlayerMode.init();
    if (_musicPlayerMode.isSoda) {
      await _musicSession.setSnapshotEnabled(false);
    }
    await _musicSession.init();
    await _musicFeedSession.init();
  }

  Future<void> _init() async {
    await _theme.init();
    final activeThemeId = _theme.themeFor(_platformBrightness).id;
    await _motionPresets.init(activeThemeId: activeThemeId);
    if (!mounted) return;
    _motionReady = true;
    _syncMotionTheme();
  }

  void _syncVideoCacheLimit() {
    if (!_videoCache.supported) return;
    unawaited(
      _videoCache.setMaxBytes(_videoPrefs.videoCacheLimitMb * 1024 * 1024),
    );
  }

  void _syncMotionTheme() {
    if (!_motionReady || !mounted) return;
    _motionPresets.activateTheme(_theme.themeFor(_platformBrightness).id);
  }

  Future<void> _handleThemeInstalled(String themeId) async {
    if (!_motionReady) return;
    await _motionPresets.clearThemeBinding(themeId);
    _motionPresets.activateTheme(themeId);
  }

  Future<void> _handleThemeUninstalled(String themeId) async {
    if (!_motionReady) return;
    _syncMotionTheme();
    await _motionPresets.clearThemeBinding(themeId);
  }

  @override
  void didChangePlatformBrightness() {
    if (!mounted) return;
    setState(() {
      _platformBrightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
    _syncMotionTheme();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _theme.removeListener(_syncMotionTheme);
    _sodaLibrary.dispose();
    _qqLibrary.dispose();
    _neteaseLibrary.dispose();
    _bilibiliLibrary.dispose();
    _youtubeLibrary.dispose();
    _platformLogin.dispose();
    _musicRecommendations.value = null;
    _musicRecommendations.dispose();
    _musicPlayerMode.dispose();
    _videoPrefs.removeListener(_syncVideoCacheLimit);
    _videoPrefs.dispose();
    _videoCollection.dispose();
    _videoBookmarks.dispose();
    _onlineCache.dispose();
    _musicFeedSession.dispose();
    _musicSession.dispose();
    _recent.dispose();
    _settings.dispose();
    _routeTracker.dispose();
    _motionPresets.dispose();
    _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = _theme.themeFor(_platformBrightness);
    return AnimatedBuilder(
      animation: Listenable.merge([_theme, _motionPresets]),
      builder: (context, _) => AppThemeScope(
        theme: baseTheme,
        // 主题只给 token；功能模块通过插槽追加 UI。
        child: AppUiScope(
          slots: buildAppUiSlots(),
          child: _App(
            theme: _theme,
            motionPresets: _motionPresets,
            playback: _playback,
            musicSession: _musicSession,
            musicFeedSession: _musicFeedSession,
            musicPlayerMode: _musicPlayerMode,
            recommendationsSlot: _musicRecommendations,
            platformLogin: _platformLogin,
            sodaLibrary: _sodaLibrary,
            qqLibrary: _qqLibrary,
            neteaseLibrary: _neteaseLibrary,
            bilibiliLibrary: _bilibiliLibrary,
            youtubeLibrary: _youtubeLibrary,
            settings: _settings,
            onlineCache: _onlineCache,
            videoPrefs: _videoPrefs,
            videoCollection: _videoCollection,
            videoBookmarks: _videoBookmarks,
            videoShare: _videoShare,
            videoCache: _videoCache,
            files: _files,
            navigatorKey: _navigatorKey,
            routeTracker: _routeTracker,
          ),
        ),
      ),
    );
  }
}

class _App extends StatelessWidget {
  const _App({
    required this.theme,
    required this.motionPresets,
    required this.playback,
    required this.musicSession,
    required this.musicFeedSession,
    required this.musicPlayerMode,
    required this.recommendationsSlot,
    required this.platformLogin,
    required this.sodaLibrary,
    required this.qqLibrary,
    required this.neteaseLibrary,
    required this.bilibiliLibrary,
    required this.youtubeLibrary,
    required this.settings,
    required this.onlineCache,
    required this.videoPrefs,
    required this.videoCollection,
    required this.videoBookmarks,
    required this.videoShare,
    required this.videoCache,
    required this.files,
    required this.navigatorKey,
    required this.routeTracker,
  });

  final ThemeController theme;
  final MotionPresetStore motionPresets;
  final PlaybackEngine playback;
  final MusicPlaybackSession musicSession;
  final MusicPlaybackSession musicFeedSession;
  final MusicPlayerModeController musicPlayerMode;
  final ValueNotifier<MusicRecommendationController?> recommendationsSlot;
  final PlatformLoginController platformLogin;
  final SodaAccountLibraryController sodaLibrary;
  final QqAccountLibraryController qqLibrary;
  final NeteaseAccountLibraryController neteaseLibrary;
  final BilibiliAccountLibraryController bilibiliLibrary;
  final YoutubeAccountLibraryController youtubeLibrary;
  final MediaSettingsStore settings;
  final MusicOnlineCacheController onlineCache;
  final VideoPrefsController videoPrefs;
  final VideoCollectionStore videoCollection;
  final VideoBookmarksStore videoBookmarks;
  final MediaShare videoShare;
  final RemoteVideoCacheController videoCache;
  final AppFiles files;
  final GlobalKey<NavigatorState> navigatorKey;
  final AppRouteTracker routeTracker;

  @override
  Widget build(BuildContext context) {
    final active = AppThemeScope.of(context);
    return MaterialApp(
      title: '成屿',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      navigatorObservers: [routeTracker],
      // Material 自带组件（文本选择 / 滚动条 / 键盘 / SnackBar）跟随主题明暗。
      theme: buildMaterialTheme(active)
          .copyWith(pageTransitionsTheme: pixelPageTransitionsTheme()),
      // 状态栏 / 导航栏图标明暗跟随主题；「减少动画」默认跟随系统，手动设置优先。
      builder: (context, child) {
        final systemReduce =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final reduce = theme.reduceMotionOverride ?? systemReduce;
        return MotionScope(
          reduceMotion: reduce,
          preset: motionPresets.activePreset,
          child: MotionScreenTapLayer(
            child: MediaSettingsScope(
              settings: settings,
              platformLogin: platformLogin,
              child: VideoScope(
                prefs: videoPrefs,
                collection: videoCollection,
                bookmarks: videoBookmarks,
                share: videoShare,
                files: files,
                cache: videoCache,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value: systemUiOverlayStyleFor(active),
                  child: MusicRecommendationScope(
                    controller: recommendationsSlot,
                    child: QqAccountLibraryScope(
                      controller: qqLibrary,
                      child: NeteaseAccountLibraryScope(
                        controller: neteaseLibrary,
                        child: BilibiliAccountLibraryScope(
                          controller: bilibiliLibrary,
                          child: YoutubeAccountLibraryScope(
                            controller: youtubeLibrary,
                            child: SodaAccountLibraryScope(
                              controller: sodaLibrary,
                              child: MusicPlayerModeScope(
                                controller: musicPlayerMode,
                                child: MusicOverlayHost(
                                  session: musicSession,
                                  navigatorKey: navigatorKey,
                                  routeTracker: routeTracker,
                                  sodaLibrary: sodaLibrary,
                                  qqLibrary: qqLibrary,
                                  neteaseLibrary: neteaseLibrary,
                                  bilibiliLibrary: bilibiliLibrary,
                                  youtubeLibrary: youtubeLibrary,
                                  child: child ?? const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      home: AppShell(
        theme: theme,
        motionPresets: motionPresets,
        playback: playback,
        musicSession: musicSession,
        musicFeedSession: musicFeedSession,
        musicPlayerMode: musicPlayerMode,
        recommendationsSlot: recommendationsSlot,
        platformLogin: platformLogin,
        sodaLibrary: sodaLibrary,
        qqLibrary: qqLibrary,
        neteaseLibrary: neteaseLibrary,
        bilibiliLibrary: bilibiliLibrary,
        youtubeLibrary: youtubeLibrary,
        settings: settings,
        onlineCache: onlineCache,
        videoPrefs: videoPrefs,
        videoCollection: videoCollection,
        videoBookmarks: videoBookmarks,
        videoShare: videoShare,
      ),
    );
  }
}
