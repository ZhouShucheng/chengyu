import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_extensions.dart';
import 'app/app_shell.dart';
import 'capabilities/files/app_files.dart';
import 'features/themes/motion_preset_controller.dart';
import 'features/themes/theme_controller.dart';
import 'ui/ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 边到边：状态栏 / 导航栏透明，图标明暗由各主题的 AnnotatedRegion 决定。
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(const ToolboxApp());
}

class ToolboxApp extends StatefulWidget {
  const ToolboxApp({super.key});

  @override
  State<ToolboxApp> createState() => _ToolboxAppState();
}

class _ToolboxAppState extends State<ToolboxApp> with WidgetsBindingObserver {
  late final AppFiles _files;
  late final ThemeController _theme;
  late final MotionPresetStore _motionPresets;
  bool _motionReady = false;
  Brightness _platformBrightness =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _files = createAppFiles();
    _motionPresets = MotionPresetStore(files: _files);
    _theme = ThemeController(
      files: _files,
      onThemeInstalled: _handleThemeInstalled,
      onThemeUninstalled: _handleThemeUninstalled,
    );
    _theme.addListener(_syncMotionTheme);
    unawaited(_init());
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
    _motionPresets.dispose();
    _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_theme, _motionPresets]),
      builder: (context, _) => AppThemeScope(
        theme: _theme.themeFor(_platformBrightness),
        // 主题只给 token；功能模块通过插槽追加 UI。
        child: AppUiScope(
          slots: buildAppUiSlots(),
          child: _App(theme: _theme, motionPresets: _motionPresets),
        ),
      ),
    );
  }
}

class _App extends StatelessWidget {
  const _App({required this.theme, required this.motionPresets});

  final ThemeController theme;
  final MotionPresetStore motionPresets;

  @override
  Widget build(BuildContext context) {
    final active = AppThemeScope.of(context);
    return MaterialApp(
      title: '工具箱',
      debugShowCheckedModeBanner: false,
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
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: AppShell(theme: theme, motionPresets: motionPresets),
    );
  }
}
