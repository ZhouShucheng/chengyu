import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/music_feed/music_feed.dart';
import '../../capabilities/platform_login/platform_login.dart';
import '../../ui/ui.dart';
import '../settings/media_settings.dart';
import '../settings/media_settings_scope.dart';
import 'platform_cookie_panel.dart';
import 'platform_login_controller.dart';
import 'qr_login_dialog.dart';

/// 设置 →「平台登录管理」：按「全部 / 解析 / 音乐」分类统一查看平台登录账号
/// 与解析平台 Cookie，并可扫码登录、刷新资料、退出登录或保存 / 清除 Cookie。
class PlatformLoginPage extends StatefulWidget {
  const PlatformLoginPage({
    super.key,
    required this.controller,
    required this.settings,
    this.appFiles,
  });

  final PlatformLoginController controller;
  final MediaSettingsStore settings;

  /// 播放诊断日志的落盘能力；默认为当前平台实现。
  final AppFiles? appFiles;

  @override
  State<PlatformLoginPage> createState() => _PlatformLoginPageState();
}

class _PlatformLoginPageState extends State<PlatformLoginPage> {
  static const _tabLabels = ['全部', '解析', '音乐'];
  static const _allTab = 0;
  static const _parseTab = 1;
  static const _musicTab = 2;

  int _tab = _allTab;
  String? _message;
  bool _messageIsError = false;
  String? _busyProvider;
  bool _diagnosing = false;
  AppFiles? _appFiles;

  void _show(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  void _selectTab(int index) {
    if (index == _tab) return;
    setState(() {
      _tab = index;
      _message = null;
    });
  }

  Future<void> _login(PlatformLoginProvider provider) async {
    if (!widget.controller.vaultSupported) {
      _show('当前平台不支持安全保存登录状态', error: true);
      return;
    }
    setState(() => _message = null);
    final ok = await showPlatformLoginDialog(
      context,
      provider: provider,
      controller: widget.controller,
    );
    if (!mounted || !ok) return;
    _show('${provider.name}登录成功');
  }

  Future<void> _refresh(PlatformLoginProvider provider) async {
    if (_busyProvider != null) return;
    setState(() {
      _busyProvider = provider.id;
      _message = null;
    });
    try {
      final account = await widget.controller.refreshProfile(provider.id);
      if (!mounted) return;
      _show('账号资料已更新：${account.displayName}');
    } on PlatformLoginException catch (failure) {
      if (!mounted) return;
      _show(failure.message, error: true);
    } catch (_) {
      if (!mounted) return;
      _show('账号资料刷新失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _logout(PlatformLoginProvider provider) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '退出登录',
      subtitle: '退出后将从本机移除 ${provider.name} 的登录状态。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(
          label: '退出登录',
          value: true,
          primary: true,
          danger: true,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.logout(provider.id);
    if (!mounted) return;
    _show('已退出 ${provider.name} 登录');
  }

  /// 播放诊断：逐条线路记录 YouTube 播放失败发生在哪一步，并把记录保存到
  /// 下载目录，便于把结果发出来定位（不含 Cookie 与完整地址）。
  Future<void> _runYoutubeDiagnostic() async {
    if (_diagnosing) return;
    setState(() {
      _diagnosing = true;
      _message = null;
    });
    final credential = widget.controller.credentialFor('youtube');
    final created = MusicFeedRegistry.create(
      'youtube',
      youtubeIdentityStore: MemoryYoutubeIdentityStore(),
      youtubeCredential: credential,
      youtubeCredentialProvider: () =>
          widget.controller.credentialFor('youtube'),
      youtubeSignUrl: widget.settings.settings.youtubeSignUrl,
      youtubeSignToken: widget.settings.settings.youtubeSignToken,
    );
    if (created is! YoutubeMusicFeedSource) {
      unawaited(created.close());
      if (mounted) setState(() => _diagnosing = false);
      return;
    }
    final source = created;
    try {
      final text = await source.diagnosePlayback();
      final files = _appFiles ??= widget.appFiles ?? createAppFiles();
      final dir = await files.supportDir();
      final path = '$dir/youtube-diagnostic.txt';
      await files.writeText(path, text);
      final saved = await files.saveToDownloads(path, 'youtube-diagnostic.txt');
      if (!mounted) return;
      _show(
        saved == path ? '播放诊断完成，记录已保存在：$saved' : '播放诊断完成，记录已保存到下载目录：$saved',
      );
    } on MusicFeedException catch (failure) {
      if (!mounted) return;
      _show('播放诊断失败：${failure.message}', error: true);
    } catch (_) {
      if (!mounted) return;
      _show('播放诊断失败，请稍后重试', error: true);
    } finally {
      unawaited(source.close());
      if (mounted) setState(() => _diagnosing = false);
    }
  }

  bool _providerVisible(PlatformLoginProvider provider) {
    return switch (_tab) {
      _parseTab => provider.category == PlatformLoginCategory.parse,
      _musicTab => provider.category == PlatformLoginCategory.music,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '平台登录管理', showBack: true),
          SizedBox(height: t.metrics.md),
          PixelTopTabs(
            labels: _tabLabels,
            selected: _tab,
            onChanged: _selectTab,
          ),
          SizedBox(height: t.metrics.md),
          if (_message != null) ...[
            Text(
              _message!,
              key: const ValueKey('platform-login-message'),
              style: t.type.caption.copyWith(
                color: _messageIsError ? t.colors.danger : t.colors.success,
              ),
            ),
            SizedBox(height: t.metrics.md),
          ],
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => _buildTabContent(context),
          ),
          SizedBox(height: t.metrics.xl),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context) {
    final t = context.tokens;
    final providers = widget.controller.providers
        .where(_providerVisible)
        .toList();
    final showCookies = _tab == _allTab || _tab == _parseTab;
    final blocks = <Widget>[
      for (final provider in providers) _buildProviderPanel(context, provider),
    ];
    if (showCookies) {
      if (widget.settings.vaultSupported) {
        for (final spec in parsePlatformCookieSpecs) {
          blocks.add(
            PlatformCookieCard(
              key: ValueKey('platform-cookie-panel-${spec.id}'),
              spec: spec,
              store: widget.settings,
            ),
          );
        }
      } else {
        blocks.add(
          PixelPanel(
            key: const ValueKey('platform-cookie-unsupported'),
            child: Text('当前平台不支持安全存储，平台 Cookie 不可用。', style: t.type.body),
          ),
        );
      }
    }
    if (blocks.isEmpty) {
      return PixelPanel(child: Text('暂无可登录平台', style: t.type.body));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i += 1) ...[
          blocks[i],
          if (i != blocks.length - 1) SizedBox(height: t.metrics.lg),
        ],
      ],
    );
  }

  Widget _buildProviderPanel(
    BuildContext context,
    PlatformLoginProvider provider,
  ) {
    final t = context.tokens;
    final account = widget.controller.account(provider.id);
    final loggedIn = account != null;
    final busy = _busyProvider == provider.id;
    return PixelPanel(
      key: ValueKey('platform-login-panel-${provider.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(
                t.icons.person,
                size: t.metrics.icon,
                color: t.colors.icon,
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(child: Text(provider.name, style: t.type.heading)),
            ],
          ),
          SizedBox(height: t.metrics.md),
          Text(
            loggedIn ? '已登录：${account.displayName}' : '未登录',
            key: ValueKey('platform-login-status-${provider.id}'),
            style: t.type.body,
          ),
          if (loggedIn && account.accountId.trim().isNotEmpty) ...[
            SizedBox(height: t.metrics.xs),
            Text('账号 ID：${account.accountId}', style: t.type.caption),
          ],
          if (loggedIn && account.isVip) ...[
            SizedBox(height: t.metrics.xs),
            Text('会员账号', style: t.type.caption),
          ],
          SizedBox(height: t.metrics.md),
          if (!loggedIn)
            PixelButton(
              key: ValueKey('platform-login-${provider.id}'),
              label: provider is PlatformManualOnlyLoginProvider
                  ? '粘贴 Cookie 登录'
                  : '扫码登录',
              primary: true,
              onTap: widget.controller.vaultSupported
                  ? () => unawaited(_login(provider))
                  : null,
            )
          else
            Row(
              children: [
                Expanded(
                  child: PixelButton(
                    key: ValueKey('platform-login-refresh-${provider.id}'),
                    label: busy ? '刷新中…' : '刷新资料',
                    expanded: true,
                    onTap: busy ? null : () => unawaited(_refresh(provider)),
                  ),
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(
                  child: PixelButton(
                    key: ValueKey('platform-login-logout-${provider.id}'),
                    label: '退出登录',
                    danger: true,
                    expanded: true,
                    onTap: busy ? null : () => unawaited(_logout(provider)),
                  ),
                ),
              ],
            ),
          if (!widget.controller.vaultSupported) ...[
            SizedBox(height: t.metrics.sm),
            Text('当前平台不支持安全保存登录状态。', style: t.type.caption),
          ],
          if (provider.id == YoutubeMusicFeedSource.sourceInfo.id) ...[
            SizedBox(height: t.metrics.md),
            YoutubeSignCard(store: widget.settings),
            SizedBox(height: t.metrics.md),
            PixelButton(
              key: const ValueKey('platform-login-diagnose-youtube'),
              label: _diagnosing ? '诊断中…' : '播放诊断',
              expanded: true,
              onTap: _diagnosing
                  ? null
                  : () => unawaited(_runYoutubeDiagnostic()),
            ),
            SizedBox(height: t.metrics.xs),
            Text('播放失败时生成一份排查记录，保存到下载目录后可发送定位。', style: t.type.caption),
          ],
        ],
      ),
    );
  }
}

/// 从播放器等深层页面打开「平台登录管理」，用于补齐播放所需配置。
Future<void> openPlatformLoginPage(BuildContext context) async {
  final scope = MediaSettingsScope.read(context);
  if (scope == null) return;
  await Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => PlatformLoginPage(
        controller: scope.platformLogin,
        settings: scope.settings,
      ),
    ),
  );
}
