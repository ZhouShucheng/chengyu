import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../capabilities/files/app_files.dart';
import '../capabilities/sync/sync.dart';
import '../capabilities/vault/vault.dart';
import '../ui/ui.dart';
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

/// 四个底部标签的外壳：首页 / 书签 / 工具 / 设置；注入主题、插槽与共享 store。
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialIndex = 0,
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

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  late int _index;
  late final AppFiles _files;
  late final MediaSettingsStore _settings;
  late final BookmarkStore _bookmarks;
  late final AccountStore _account;
  late final ThemeController _theme;
  late final bool _ownsTheme;
  late final MotionPresetStore _motionPresets;
  late final bool _ownsMotionPresets;
  late final HomeModuleCatalog _homeCatalog;
  late final HomeLayoutStore _homeLayout;
  late final AnimationController _drawerController;
  bool _drawerOpen = false;

  @override
  void initState() {
    super.initState();
    _drawerController = AnimationController(
      vsync: this,
      duration: Duration.zero,
    );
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
    _homeCatalog = buildHomeModuleCatalog(settings: _settings);
    _homeLayout = HomeLayoutStore(
      sink: JsonHomeLayoutSink(_files),
      defaults: _homeCatalog.defaultTiles,
    )..init();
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
    _drawerController.dispose();
    _homeLayout.dispose();
    _settings.dispose();
    _bookmarks.dispose();
    _account.dispose();
    if (_ownsMotionPresets) _motionPresets.dispose();
    if (_ownsTheme) _theme.dispose();
    super.dispose();
  }

  void _setDrawerOpen(bool value) {
    if (_drawerOpen == value) return;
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
    if (_homeLayout.editing) _homeLayout.setEditing(false);
    if (_drawerOpen) {
      _drawerController
        ..stop()
        ..value = 0;
    }
    setState(() {
      _index = value;
      _drawerOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final themeId = AppThemeScope.of(context).id;
    final tabs = [
      PixelTabItem(icon: t.icons.home, label: '首页'),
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
    final drawerClip = effectiveOperationClip(
      context,
      MotionOperation.drawerToggle,
    );
    final quickButtonInset = _theme.quickButtonVisible
        ? t.metrics.quickButton + t.metrics.lg
        : 0.0;
    final menuTop = math.max(
      0.0,
      (t.metrics.homeHeaderHeight -
              t.metrics.buttonHeight -
              t.metrics.xs -
              t.metrics.homeTabIndicatorHeight) /
          2,
    );
    return PopScope<Object?>(
      canPop: !_drawerOpen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _drawerOpen) _closeDrawer();
      },
      child: Scaffold(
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
                          HomeHub(
                            modules: _homeCatalog.modules,
                            layoutStore: _homeLayout,
                            bottomInset: quickButtonInset,
                          ),
                          BookmarksPage(
                            store: _bookmarks,
                            files: _files,
                            bottomInset: quickButtonInset,
                          ),
                          ToolsPage(bottomInset: quickButtonInset),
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
                    onChanged: _selectTab,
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
            PixelDrawer(
              open: _drawerOpen,
              animation: _drawerController,
              clip: drawerClip,
              onClose: _closeDrawer,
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
                          morph: drawerClip.menuMorph ?? MotionMenuMorph.foldX,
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
