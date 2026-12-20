import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_extensions.dart';
import 'app/app_route_tracker.dart';
import 'app/app_shell.dart';
import 'capabilities/files/app_files.dart';
import 'capabilities/playback/playback.dart';
import 'features/music/widgets/music_overlay_host.dart';
import 'features/music/session/music_cover_color.dart';
import 'features/music/session/music_player_mode.dart';
import 'features/music/session/music_progress_store.dart';
import 'features/music/session/music_recent_store.dart';
import 'features/music/session/music_session.dart';
import 'features/music/session/music_session_store.dart';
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
  late final ThemeController _theme;
  late final MotionPresetStore _motionPresets;
  late final PlaybackEngine _playback;
  late final MusicPlaybackSession _musicSession;
  late final MusicPlayerModeController _musicPlayerMode;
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
    _musicSession = MusicPlaybackSession(
      engine: _playback,
      progressStore: JsonMusicProgressStore(files: _files),
      sessionStore: JsonMusicSessionStore(files: _files),
      recentStore: JsonMusicRecentStore(files: _files),
    );
    unawaited(_musicSession.init());
    _musicPlayerMode = MusicPlayerModeController(
      store: JsonMusicPlayerModeStore(files: _files),
    );
    unawaited(_musicPlayerMode.init());
    _motionPresets = MotionPresetStore(files: _files);
    _theme = ThemeController(
      files: _files,
      onThemeInstalled: _handleThemeInstalled,
      onThemeUninstalled: _handleThemeUninstalled,
    );
    _theme.addListener(_syncMotionTheme);
    _musicSession.addListener(_syncCoverTint);
    _musicPlayerMode.addListener(_syncCoverTint);
    unawaited(_init());
  }

  Color? _coverTint;
  String? _coverKey;
  int _coverSeq = 0;

  void _syncCoverTint() {
    if (!mounted) return;
    final track = _musicPlayerMode.isSoda ? _musicSession.currentTrack : null;
    if (track == null) {
      _coverSeq += 1;
      if (_coverKey != null || _coverTint != null) {
        setState(() {
          _coverKey = null;
          _coverTint = null;
        });
      }
      return;
    }
    final key = '${track.progressKey}|${track.cover ?? ''}';
    if (key == _coverKey) return;
    _coverKey = key;
    final seq = ++_coverSeq;
    if (MusicCoverColorCache.contains(track)) {
      final cached = MusicCoverColorCache.peek(track);
      if (_coverTint != cached) setState(() => _coverTint = cached);
      return;
    }
    // 新曲目取色完成前沿用上一首的配色，避免整 app 先闪回主题原色。
    unawaited(
      MusicCoverColorCache.load(track).then((color) {
        if (!mounted || seq != _coverSeq) return;
        setState(() => _coverTint = color);
      }),
    );
  }

  Future<void> _init() async {
    await _theme.init();
    final activeThemeId = _theme.themeFor(_platformBrightness).id;
    await _motionPresets.init(activeThemeId: activeThemeId);
    if (!mounted) return;
    _motionReady = true;
    _syncMotionTheme();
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
    _musicSession.removeListener(_syncCoverTint);
    _musicPlayerMode.removeListener(_syncCoverTint);
    _musicPlayerMode.dispose();
    _musicSession.dispose();
    _routeTracker.dispose();
    _motionPresets.dispose();
    _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = _theme.themeFor(_platformBrightness);
    final cover = _musicPlayerMode.isSoda ? _coverTint : null;
    final activeTheme = cover == null
        ? baseTheme
        : coverTintedTheme(baseTheme, cover);
    return AnimatedBuilder(
      animation: Listenable.merge([_theme, _motionPresets]),
      builder: (context, _) => AppThemeScope(
        theme: activeTheme,
        // 主题只给 token；功能模块通过插槽追加 UI。
        child: AppUiScope(
          slots: buildAppUiSlots(),
          child: _App(
            theme: _theme,
            motionPresets: _motionPresets,
            playback: _playback,
            musicSession: _musicSession,
            musicPlayerMode: _musicPlayerMode,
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
    required this.musicPlayerMode,
    required this.navigatorKey,
    required this.routeTracker,
  });

  final ThemeController theme;
  final MotionPresetStore motionPresets;
  final PlaybackEngine playback;
  final MusicPlaybackSession musicSession;
  final MusicPlayerModeController musicPlayerMode;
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
      theme: buildMaterialTheme(active),
      // 状态栏 / 导航栏图标明暗跟随主题；「减少动画」默认跟随系统，手动设置优先。
      builder: (context, child) {
        final systemReduce =
            MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        final reduce = theme.reduceMotionOverride ?? systemReduce;
        return MotionScope(
          reduceMotion: reduce,
          preset: motionPresets.activePreset,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: systemUiOverlayStyleFor(active),
            child: MusicPlayerModeScope(
              controller: musicPlayerMode,
              child: MusicOverlayHost(
                session: musicSession,
                navigatorKey: navigatorKey,
                routeTracker: routeTracker,
                child: child ?? const SizedBox.shrink(),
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
        musicPlayerMode: musicPlayerMode,
      ),
    );
  }
}
