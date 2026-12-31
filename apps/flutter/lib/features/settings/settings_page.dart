import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/download/browser_download.dart';
import '../../capabilities/files/app_files.dart';
import '../../capabilities/music_feed/sources/bilibili/bilibili_identity.dart';
import '../../capabilities/music_feed/sources/youtube/youtube_identity.dart';
import '../../capabilities/music_feed/sources/netease/netease_identity.dart';
import '../../capabilities/music_feed/sources/qq/qq_identity.dart';
import '../../capabilities/music_feed/sources/soda/soda_identity.dart';
import '../../capabilities/parse/self_test.dart';
import '../../capabilities/platform_login/platform_login.dart';
import '../../core/home/home_edit_method.dart';
import '../../ui/ui.dart';
import '../home/home_layout_store.dart';
import '../music/pages/music_recommendation_settings_page.dart';
import '../music/session/music_online_cache_controller.dart';
import '../platform_login/platform_login_controller.dart';
import '../platform_login/platform_login_page.dart';
import '../themes/appearance_panel.dart';
import '../themes/motion_preset_controller.dart';
import '../themes/motion_preset_page.dart';
import '../themes/motion_preview_page.dart';
import '../themes/theme_controller.dart';
import '../video/pages/video_settings_page.dart';
import '../video/session/video_scope.dart';
import 'account_auth_dialog.dart';
import 'account_page.dart';
import 'account_store.dart';
import 'media_settings.dart';
import 'media_settings_page.dart';
import 'music_settings_page.dart';
import 'sync_backup_page.dart';

/// 设置页：账号、外观、下载、解析与诊断入口。样式全部来自主题 token。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.theme,
    required this.account,
    required this.homeLayout,
    this.files,
    this.storage,
    this.motionPresets,
    this.browserDownloader,
    this.platformLogin,
    this.sodaIdentityStore,
    this.qqIdentityStore,
    this.neteaseIdentityStore,
    this.bilibiliIdentityStore,
    this.youtubeIdentityStore,
    this.onlineCache,
    this.active = true,
  });

  final MediaSettingsStore settings;
  final ThemeController theme;
  final AccountStore account;
  final HomeLayoutStore homeLayout;
  final AppFiles? files;
  final DownloadStorage? storage;
  final MotionPresetStore? motionPresets;
  final BrowserDownloader? browserDownloader;

  /// 平台登录管理控制器；为空时用设置保险库创建本页自有的默认实例。
  final PlatformLoginController? platformLogin;

  /// 汽水匿名 / 车机设备身份；为空时按当前文件能力创建。
  final SodaIdentityStore? sodaIdentityStore;

  /// QQ 匿名设备身份；为空时按当前文件能力创建。
  final QqIdentityStore? qqIdentityStore;

  /// 网易云匿名轮换状态；为空时按当前文件能力创建。
  final NeteaseIdentityStore? neteaseIdentityStore;

  /// B 站匿名指纹与轮换状态；为空时按当前文件能力创建。
  final BilibiliIdentityStore? bilibiliIdentityStore;

  /// YouTube 匿名访客标识与轮换状态；为空时按当前文件能力创建。
  final YoutubeIdentityStore? youtubeIdentityStore;

  /// 在线缓存控制器；为空时音乐设置页直接读写设置项。
  final MusicOnlineCacheController? onlineCache;

  /// 设置页是否是当前底部标签；切回来时把强调图标重置到第一行。
  final bool active;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final GlobalKey _downloadActionsKey = GlobalKey();
  late final AppFiles _files;
  late final DownloadStorage _storage;
  late final BrowserDownloader _browserDownloader;
  late final MotionPresetStore _motionPresets;
  late final bool _ownsMotionPresets;
  late final SodaIdentityStore _sodaIdentityStore;
  late final QqIdentityStore _qqIdentityStore;
  late final NeteaseIdentityStore _neteaseIdentityStore;
  late final BilibiliIdentityStore _bilibiliIdentityStore;
  late final YoutubeIdentityStore _youtubeIdentityStore;
  late final PlatformLoginController _platformLogin;
  late final bool _ownsPlatformLogin;
  bool _testing = false;
  ParseSelfTestResult? _selfTest;
  int _accented = 0;

  @override
  void initState() {
    super.initState();
    _files = widget.files ?? createAppFiles();
    _storage =
        widget.storage ??
        (_files is DownloadStorage
            ? _files as DownloadStorage
            : createDownloadStorage());
    _browserDownloader = widget.browserDownloader ?? createBrowserDownloader();
    _ownsMotionPresets = widget.motionPresets == null;
    _motionPresets = widget.motionPresets ?? MotionPresetStore(files: _files);
    if (_ownsMotionPresets) unawaited(_motionPresets.init());
    _sodaIdentityStore =
        widget.sodaIdentityStore ?? JsonSodaIdentityStore(files: _files);
    _qqIdentityStore =
        widget.qqIdentityStore ?? JsonQqIdentityStore(files: _files);
    _neteaseIdentityStore =
        widget.neteaseIdentityStore ?? JsonNeteaseIdentityStore(files: _files);
    _bilibiliIdentityStore =
        widget.bilibiliIdentityStore ??
        JsonBilibiliIdentityStore(files: _files);
    _youtubeIdentityStore =
        widget.youtubeIdentityStore ?? JsonYoutubeIdentityStore(files: _files);
    _ownsPlatformLogin = widget.platformLogin == null;
    _platformLogin =
        widget.platformLogin ??
        PlatformLoginController(
          vault: widget.settings.vault,
          providers: PlatformLoginRegistry.createDefaultProviders(
            sodaIdentityStore: _sodaIdentityStore,
          ),
        );
    if (_ownsPlatformLogin) unawaited(_platformLogin.init());
  }

  @override
  void dispose() {
    if (_ownsMotionPresets) _motionPresets.dispose();
    if (_ownsPlatformLogin) _platformLogin.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.active && widget.active) _accented = 0;
  }

  /// 手指 / 鼠标落在某个小节上时，把图标强调色切到这一行。
  Widget _touchSection(int index, Widget child) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (_accented == index) return;
        setState(() => _accented = index);
      },
      child: child,
    );
  }

  Future<void> _openAccount() async {
    if (!widget.account.signedIn) {
      final signedIn = await showAccountAuthDialog(context, widget.account);
      if (!signedIn || !mounted) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      pixelRoute<void>(context, (_) => AccountPage(account: widget.account)),
    );
  }

  Future<void> _openMediaSettings() {
    return Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => MediaSettingsPage(store: widget.settings),
      ),
    );
  }

  Future<void> _openMusicRecommendationSettings() {
    return Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => MusicRecommendationSettingsPage(
          store: widget.settings,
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

  Future<void> _openMusicSettings() {
    return Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => MusicSettingsPage(
          store: widget.settings,
          onlineCache: widget.onlineCache,
        ),
      ),
    );
  }

  Future<void> _openVideoSettings() {
    final video = VideoScope.maybeOf(context);
    if (video == null) return Future<void>.value();
    return Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => VideoSettingsPage(
          prefs: video.prefs,
          files: video.files ?? _files,
          vault: widget.settings.vault,
          cache: video.cache,
        ),
      ),
    );
  }

  Future<void> _openPlatformLogin() {
    return Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => PlatformLoginPage(
          controller: _platformLogin,
          settings: widget.settings,
        ),
      ),
    );
  }

  Future<void> _openMotionPreview() {
    return Navigator.of(context)
        .push(pixelRoute<void>(context, (_) => const MotionPreviewPage()));
  }

  Future<void> _openCustomMotion() {
    return Navigator.of(context).push(
      pixelRoute<void>(context, (_) => MotionPresetPage(store: _motionPresets)),
    );
  }

  Future<void> _openSyncBackup() async {
    if (!widget.account.signedIn) {
      final signedIn = await showAccountAuthDialog(context, widget.account);
      if (!signedIn || !mounted) return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      pixelRoute<void>(context, (_) => SyncBackupPage(account: widget.account)),
    );
  }

  Future<void> _pickDownloadFolder() async {
    if (!_storage.supportsFolderPicker) return;
    try {
      final folder = await _storage.pickFolder();
      if (!mounted || folder == null) return;
      await widget.settings.setDownloadFolder(folder);
      if (!mounted) return;
      showPixelToast(
        context,
        '已保存下载目录：${_storage.displayPath(widget.settings.settings.downloadFolder)}',
        anchorKey: _downloadActionsKey,
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      showPixelToast(
        context,
        error.message ?? '无法选择文件夹',
        anchorKey: _downloadActionsKey,
      );
    } catch (_) {
      if (!mounted) return;
      showPixelToast(context, '无法选择文件夹', anchorKey: _downloadActionsKey);
    }
  }

  Future<void> _resetDownloadFolder() async {
    await widget.settings.setDownloadFolder(defaultDownloadFolder);
    if (!mounted) return;
    showPixelToast(
      context,
      '已恢复默认下载目录：${_storage.displayPath(defaultDownloadFolder)}',
      anchorKey: _downloadActionsKey,
    );
  }

  Future<void> _runSelfTest() async {
    setState(() {
      _testing = true;
      _selfTest = null;
    });
    final result = await runParseSelfTest();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _selfTest = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasVideoScope = VideoScope.maybeOf(context) != null;
    // 设置页标题与图标比下面的配置内容再向左半个中文字宽。
    final titleShift = (t.type.heading.fontSize ?? 0) / 2;
    final navPadding = EdgeInsets.only(
      left: t.metrics.panelPadding.left - titleShift,
      right: t.metrics.panelPadding.right,
      top: t.metrics.panelPadding.top,
      bottom: t.metrics.panelPadding.bottom,
    );
    return ListView(
      padding: t.metrics.pagePadding,
      children: [
        PixelPageHeader(title: '设置', display: true),
        SizedBox(height: t.metrics.xl),
        _touchSection(
          0,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              icon: t.icons.person,
              title: '账号',
              accent: _accented == 0,
              padding: navPadding,
              onTap: _openAccount,
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          1,
          ListenableBuilder(
            listenable: widget.theme,
            builder: (context, _) {
              final override = widget.theme.reduceMotionOverride;
              return PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: Offset(-titleShift, 0),
                      child: PixelSectionTitle(
                        icon: t.icons.animation,
                        text: 'UI 动画',
                        accent: _accented == 1,
                      ),
                    ),
                    SizedBox(height: t.metrics.md),
                    Text('动画开关', style: t.type.label),
                    SizedBox(height: t.metrics.sm),
                    PixelSegmented(
                      key: const ValueKey('motion-animation-switch'),
                      options: [
                        (icon: t.icons.brightnessAuto, label: '跟随系统'),
                        (icon: t.icons.play, label: '开启'),
                        (icon: t.icons.close, label: '关闭'),
                      ],
                      selected: override == null
                          ? 0
                          : override
                          ? 2
                          : 1,
                      onChanged: (index) =>
                          widget.theme.setReduceMotion(switch (index) {
                            0 => null,
                            1 => false,
                            _ => true,
                          }),
                    ),
                    SizedBox(height: t.metrics.md),
                    Row(
                      children: [
                        Expanded(
                          child: PixelButton(
                            label: '自定义动画',
                            onTap: _openCustomMotion,
                          ),
                        ),
                        SizedBox(width: t.metrics.sm),
                        Expanded(
                          child: PixelButton(
                            label: '动画预览',
                            onTap: _openMotionPreview,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          2,
          AppearancePanel(
            theme: widget.theme,
            files: _files,
            accent: _accented == 2,
            titleShift: titleShift,
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          3,
          ListenableBuilder(
            listenable: widget.homeLayout,
            builder: (context, _) {
              final methods = widget.homeLayout.editMethods;
              Widget option(HomeEditMethod method, String label) => Expanded(
                child: PixelButton(
                  key: ValueKey('home-edit-method-${method.id}'),
                  label: label,
                  primary: methods.contains(method),
                  onTap: () => widget.homeLayout.toggleEditMethod(method),
                ),
              );
              return PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: Offset(-titleShift, 0),
                      child: PixelSectionTitle(
                        icon: t.icons.home,
                        text: '首页编辑',
                        accent: _accented == 3,
                      ),
                    ),
                    SizedBox(height: t.metrics.md),
                    Row(
                      children: [
                        option(HomeEditMethod.icon, '显示图标'),
                        SizedBox(width: t.metrics.sm),
                        option(HomeEditMethod.pull, '下拉编辑'),
                        SizedBox(width: t.metrics.sm),
                        option(HomeEditMethod.longPress, '长按编辑'),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          4,
          ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) {
              if (_browserDownloader.supported) {
                return PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Transform.translate(
                        offset: Offset(-titleShift, 0),
                        child: PixelSectionTitle(
                          icon: t.icons.download,
                          text: '下载',
                          accent: _accented == 4,
                        ),
                      ),
                      SizedBox(height: t.metrics.md),
                      Text('当前平台直接保存文件；大文件会打开链接。', style: t.type.caption),
                    ],
                  ),
                );
              }
              final concurrency = widget.settings.settings.downloadConcurrency;
              final folder = normalizeDownloadFolder(
                widget.settings.settings.downloadFolder,
              );
              return PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Transform.translate(
                      offset: Offset(-titleShift, 0),
                      child: PixelSectionTitle(
                        icon: t.icons.download,
                        text: '下载',
                        accent: _accented == 4,
                      ),
                    ),
                    SizedBox(height: t.metrics.md),
                    Text('同时下载任务数，建议 2', style: t.type.label),
                    SizedBox(height: t.metrics.sm),
                    PixelSegmented(
                      options: [
                        (icon: t.icons.looks1, label: '1'),
                        (icon: t.icons.looks2, label: '2'),
                        (icon: t.icons.looks3, label: '3'),
                        (icon: t.icons.looks4, label: '4'),
                      ],
                      selected: concurrency - 1,
                      onChanged: (index) =>
                          widget.settings.setDownloadConcurrency(index + 1),
                    ),
                    SizedBox(height: t.metrics.md),
                    Text('下载目录', style: t.type.label),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      _storage.displayPath(folder),
                      style: t.type.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: t.metrics.sm),
                    KeyedSubtree(
                      key: _downloadActionsKey,
                      child: Row(
                        key: const ValueKey('download-actions-row'),
                        children: [
                          if (_storage.supportsFolderPicker) ...[
                            PixelButton(
                              label: '选择文件夹',
                              onTap: _pickDownloadFolder,
                            ),
                            SizedBox(width: t.metrics.sm),
                          ],
                          PixelButton(
                            label: '恢复默认',
                            onTap: folder == defaultDownloadFolder
                                ? null
                                : _resetDownloadFolder,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          5,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              icon: t.icons.hd,
              title: '解析',
              accent: _accented == 5,
              padding: navPadding,
              onTap: _openMediaSettings,
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          6,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              icon: t.icons.flame,
              title: '在线推荐',
              accent: _accented == 6,
              padding: navPadding,
              onTap: _openMusicRecommendationSettings,
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          7,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              key: const ValueKey('settings-music'),
              icon: t.icons.music,
              title: '音乐',
              accent: _accented == 7,
              padding: navPadding,
              onTap: _openMusicSettings,
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        if (hasVideoScope) ...[
          _touchSection(
            8,
            PixelPanel(
              padding: EdgeInsets.zero,
              child: PixelNavRow(
                key: const ValueKey('settings-video'),
                icon: t.icons.movie,
                title: '播放器',
                accent: _accented == 8,
                padding: navPadding,
                onTap: _openVideoSettings,
              ),
            ),
          ),
        ],
        SizedBox(height: t.metrics.lg),
        _touchSection(
          9,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              icon: t.icons.lock,
              title: '平台登录管理',
              accent: _accented == 9,
              padding: navPadding,
              onTap: _openPlatformLogin,
            ),
          ),
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          10,
          PixelPanel(
            padding: EdgeInsets.zero,
            child: PixelNavRow(
              icon: t.icons.backup,
              title: '同步与备份',
              accent: _accented == 10,
              padding: navPadding,
              onTap: _openSyncBackup,
            ),
          ),
        ),
        context.uiSlots.buildColumn(
          context,
          AppSlot.settingsSections,
          spacing: t.metrics.lg,
        ),
        SizedBox(height: t.metrics.lg),
        _touchSection(
          11,
          PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Transform.translate(
                  offset: Offset(-titleShift, 0),
                  child: PixelSectionTitle(
                    icon: t.icons.health,
                    text: '诊断',
                    accent: _accented == 11,
                  ),
                ),
                SizedBox(height: t.metrics.md),
                Text(
                  _browserDownloader.supported
                      ? '运行解析自检，确认当前平台的解析能力可用。'
                      : '三段自检都在设备本地完成，不访问外网：Dart 解析器、固定样本解析链路、ffmpeg 原生执行。',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.md + 2),
                PixelButton(
                  label: _testing ? '自检中…' : '运行解析自检',
                  primary: true,
                  onTap: _testing ? null : _runSelfTest,
                ),
                if (_selfTest != null) ...[
                  SizedBox(height: t.metrics.md),
                  Text(
                    '结果：${_selfTest!.headline}',
                    style: t.type.body.copyWith(
                      color: _selfTest!.ok ? t.colors.success : t.colors.danger,
                    ),
                  ),
                  for (final stage in _selfTest!.stages) ...[
                    SizedBox(height: t.metrics.md - 2),
                    Text(
                      '${stage.ok ? '✓' : '✗'} ${stage.title}',
                      style: t.type.caption.copyWith(
                        color: stage.ok ? t.colors.success : t.colors.danger,
                      ),
                    ),
                    for (final line in stage.lines)
                      Text('  $line', style: t.type.caption),
                    if (stage.error != null)
                      Text(
                        '  ${stage.error}',
                        style: t.type.caption.copyWith(color: t.colors.danger),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
