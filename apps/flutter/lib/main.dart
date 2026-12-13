import 'package:material_ui/material_ui.dart';

import 'app/app_extensions.dart';
import 'app/app_shell.dart';
import 'capabilities/files/app_files.dart';
import 'features/themes/theme_controller.dart';
import 'ui/ui.dart';

void main() {
  runApp(const ToolboxApp());
}

class ToolboxApp extends StatefulWidget {
  const ToolboxApp({super.key});

  @override
  State<ToolboxApp> createState() => _ToolboxAppState();
}

class _ToolboxAppState extends State<ToolboxApp> with WidgetsBindingObserver {
  late final ThemeController _theme;
  Brightness _platformBrightness =
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _theme = ThemeController(files: createAppFiles())..init();
  }

  @override
  void didChangePlatformBrightness() {
    if (!mounted) return;
    setState(() {
      _platformBrightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _theme,
      builder: (context, _) => AppThemeScope(
        theme: _theme.themeFor(_platformBrightness),
        // 主题只给 token；功能模块通过插槽追加 UI。
        child: AppUiScope(
          slots: buildAppUiSlots(),
          child: _App(theme: _theme),
        ),
      ),
    );
  }
}

class _App extends StatelessWidget {
  const _App({required this.theme});

  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return MaterialApp(
      title: '工具箱',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: t.type.family,
        scaffoldBackgroundColor: t.colors.page,
        colorScheme: ColorScheme.dark(
          primary: t.colors.accent,
          onPrimary: t.colors.page,
          surface: t.colors.panel,
          onSurface: t.colors.text,
        ),
        splashFactory: NoSplash.splashFactory,
      ),
      home: AppShell(theme: theme),
    );
  }
}
