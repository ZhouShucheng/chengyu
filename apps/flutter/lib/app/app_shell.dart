import 'package:material_ui/material_ui.dart';

import 'dart:async';

import '../capabilities/files/app_files.dart';
import '../capabilities/sync/sync.dart';
import '../capabilities/vault/vault.dart';
import '../ui/ui.dart';
import '../features/bookmarks/bookmark_store.dart';
import '../features/bookmarks/bookmarks_page.dart';
import '../features/media/media_page.dart';
import '../features/settings/account_store.dart';
import '../features/settings/media_settings.dart';
import '../features/settings/settings_page.dart';
import '../features/themes/motion_preset_controller.dart';
import '../features/themes/theme_controller.dart';
import '../features/tools/tools_page.dart';

/// 四个底部标签的外壳：注入主题、插槽与共享 store。
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 3,
    this.theme,
    this.motionPresets,
  });

  /// 截图与测试用；正常启动时由 `?tab=` 覆盖。
  final int initialIndex;

  /// 主题控制器由根节点注入；单独渲染时自建一个内存实例。
  final ThemeController? theme;

  /// 全局动画预设由根节点注入；单独渲染时自建实例。
  final MotionPresetStore? motionPresets;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index;
  late final AppFiles _files;
  late final MediaSettingsStore _settings;
  late final BookmarkStore _bookmarks;
  late final AccountStore _account;
  late final ThemeController _theme;
  late final bool _ownsTheme;
  late final MotionPresetStore _motionPresets;
  late final bool _ownsMotionPresets;

  @override
  void initState() {
    super.initState();
    final requested = int.tryParse(Uri.base.queryParameters['tab'] ?? '');
    _index = requested != null && requested >= 0 && requested <= 3
        ? requested
        : widget.initialIndex;
    _files = createAppFiles();
    _ownsTheme = widget.theme == null;
    _theme = widget.theme ?? ThemeController(files: _files);
    if (_ownsTheme) unawaited(_theme.init());
    _ownsMotionPresets = widget.motionPresets == null;
    _motionPresets = widget.motionPresets ?? MotionPresetStore(files: _files);
    if (_ownsMotionPresets) unawaited(_motionPresets.init());
    final vault = createCredentialVault();
    _settings = MediaSettingsStore(
      sink: JsonMediaSettingsSink(_files),
      vault: vault,
    );
    unawaited(_settings.init());
    _bookmarks = BookmarkStore(
      sink: JsonBookmarkSink(_files),
      trashSink: JsonBookmarkTrashSink(_files),
    );
    unawaited(_bookmarks.init());
    _account = AccountStore(
      files: _files,
      vault: vault,
      api: createSyncApi(),
      bookmarks: _bookmarks,
      settings: _settings,
    );
    unawaited(_account.init());
  }

  @override
  void dispose() {
    _settings.dispose();
    _bookmarks.dispose();
    _account.dispose();
    if (_ownsMotionPresets) _motionPresets.dispose();
    if (_ownsTheme) _theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final themeId = AppThemeScope.of(context).id;
    final tabs = [
      PixelTabItem(icon: t.icons.link, label: '解析'),
      PixelTabItem(icon: t.icons.bookmark, label: '书签'),
      PixelTabItem(icon: t.icons.handyman, label: '工具'),
      PixelTabItem(icon: t.icons.tune, label: '设置'),
    ];
    return MotionReplay(
      event: MotionEvent.themeSwitch,
      trigger: themeId,
      child: _shell(context, t, tabs),
    );
  }

  Widget _shell(BuildContext context, ThemeTokens t, List<PixelTabItem> tabs) {
    return Scaffold(
      backgroundColor: t.colors.page,
      body: Stack(
        children: [
          const Positioned.fill(child: CheckerBackground()),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                Expanded(
                  child: MotionReplay(
                    event: MotionEvent.tabSwitch,
                    trigger: _index,
                    child: IndexedStack(
                      index: _index,
                      children: [
                        MediaPage(settings: _settings),
                        BookmarksPage(store: _bookmarks, files: _files),
                        const ToolsPage(),
                        SettingsPage(
                          settings: _settings,
                          theme: _theme,
                          account: _account,
                          files: _files,
                          motionPresets: _motionPresets,
                          active: _index == 3,
                        ),
                      ],
                    ),
                  ),
                ),
                PixelTabBar(
                  items: tabs,
                  index: _index,
                  onChanged: (value) => setState(() => _index = value),
                ),
              ],
            ),
          ),
          if (_index != 3 && _theme.quickButtonVisible)
            Positioned(
              right: t.metrics.md + 2,
              bottom:
                  t.metrics.tabBarHeight +
                  MediaQuery.paddingOf(context).bottom +
                  t.metrics.lg,
              child: _QuickThemeButton(theme: _theme),
            ),
        ],
      ),
    );
  }
}

class _QuickThemeButton extends StatelessWidget {
  const _QuickThemeButton({required this.theme});

  final ThemeController theme;

  void _cycle() {
    final themes = theme.themes;
    final index = themes.indexWhere((item) => item.id == theme.currentId);
    final next = themes[(index + 1) % themes.length];
    unawaited(theme.select(next.id));
  }

  @override
  Widget build(BuildContext context) {
    return PixelFloatingButton(
      icon: context.tokens.icons.palette,
      label: '切换主题，当前 ${theme.current.name}',
      onTap: _cycle,
    );
  }
}
