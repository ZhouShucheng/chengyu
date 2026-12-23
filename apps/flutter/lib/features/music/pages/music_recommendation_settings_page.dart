import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed.dart';
import '../../../capabilities/platform_login/platform_login.dart';
import '../../../ui/ui.dart';
import '../../platform_login/platform_login_controller.dart';
import '../../platform_login/platform_login_page.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../../settings/media_settings.dart';

/// 在线推荐音源设置：内置汽水 / QQ 音乐 / 网易云音乐无需配置即可使用，
/// 也可切换到用户配置的自定义授权音源；选中内置在线源时提供可选账号登录
/// 入口（网易云音乐登录后支持账号权益内播放与收藏 / 歌单同步）。
///
/// 自定义源的开关与地址写普通设置，Token 与汽水登录态只写入凭据保险库（不落
/// 明文设置文件、不打印、不回显）。内置汽水源未登录也可匿名使用，也不包含
/// VIP 整曲或解密。
class MusicRecommendationSettingsPage extends StatefulWidget {
  const MusicRecommendationSettingsPage({
    super.key,
    required this.store,
    this.transport,
    this.platformLogin,
    this.sodaIdentityStore,
    this.qqIdentityStore,
    this.neteaseIdentityStore,
    this.bilibiliIdentityStore,
    this.youtubeIdentityStore,
  });

  final MediaSettingsStore store;

  /// 测试注入固定网络响应；为空时使用设备端网络实现。
  final MusicFeedTransport? transport;

  /// 平台登录控制器；为空时用设置保险库创建本页自有的默认实例。
  final PlatformLoginController? platformLogin;

  /// 汽水匿名 / 车机设备身份；为空时使用内存默认身份。
  final SodaIdentityStore? sodaIdentityStore;

  /// QQ 匿名设备身份；为空时使用内存默认身份。
  final QqIdentityStore? qqIdentityStore;

  /// 网易云匿名轮换状态；为空时使用内存默认身份。
  final NeteaseIdentityStore? neteaseIdentityStore;

  /// B 站匿名指纹与轮换状态；为空时使用内存默认身份。
  final BilibiliIdentityStore? bilibiliIdentityStore;

  /// YouTube 匿名访客标识与轮换状态；为空时使用内存默认身份。
  final YoutubeIdentityStore? youtubeIdentityStore;

  @override
  State<MusicRecommendationSettingsPage> createState() =>
      _MusicRecommendationSettingsPageState();
}

class _MusicRecommendationSettingsPageState
    extends State<MusicRecommendationSettingsPage> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  String _source = MusicFeedRegistry.localSourceInfo.id;
  bool _customEnabled = false;
  bool _testing = false;
  bool _synced = false;
  String? _message;
  bool _messageIsError = false;
  late final PlatformLoginController _platformLogin;
  late final bool _ownsPlatformLogin;

  @override
  void initState() {
    super.initState();
    _ownsPlatformLogin = widget.platformLogin == null;
    _platformLogin =
        widget.platformLogin ??
        PlatformLoginController(
          vault: widget.store.vault,
          providers: PlatformLoginRegistry.createDefaultProviders(
            sodaIdentityStore: widget.sodaIdentityStore,
          ),
        );
    if (_ownsPlatformLogin) unawaited(_platformLogin.init());
    widget.store.addListener(_syncFromStore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFromStore();
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncFromStore);
    if (_ownsPlatformLogin) _platformLogin.dispose();
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  void _syncFromStore() {
    if (!mounted) return;
    final settings = widget.store.settings;
    if (!_synced) {
      _synced = true;
      _url.text = settings.musicFeedUrl;
      _source = settings.musicFeedSource;
      _customEnabled = settings.musicFeedEnabled;
    }
    setState(() {});
  }

  void _show(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  Future<void> _selectSource(String id) async {
    if (_source == id) return;
    setState(() {
      _source = id;
      _message = null;
    });
    try {
      await widget.store.setMusicFeedSource(id);
      final descriptor = MusicFeedRegistry.descriptor(id);
      if (mounted) _show('已切换推荐来源：${descriptor.name}');
    } catch (_) {
      if (mounted) _show('切换失败，请稍后重试', error: true);
    }
  }

  String? _validateCustomInput({required bool requireToken}) {
    final url = _url.text.trim();
    final urlError = validateMusicFeedBaseUrl(url);
    if (urlError != null) return urlError;
    final token = _token.text.trim().isNotEmpty
        ? _token.text.trim()
        : widget.store.settings.musicFeedToken;
    if (requireToken && token.isEmpty) return '请填写访问 Token';
    return null;
  }

  Future<void> _saveCustom() async {
    if (!widget.store.vaultSupported) {
      _show('当前平台不支持本机安全保存，无法保存自定义音源配置', error: true);
      return;
    }
    final error = _validateCustomInput(requireToken: _customEnabled);
    if (error != null) {
      _show(error, error: true);
      return;
    }
    try {
      await widget.store.setMusicFeed(
        enabled: _customEnabled,
        url: _url.text.trim(),
        token: _token.text,
      );
      _token.clear();
      _show(_customEnabled ? '已保存自定义授权音源' : '已关闭自定义授权音源');
    } catch (_) {
      _show('保存失败，请稍后重试', error: true);
    }
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    final isCustom = _source == CustomContractSource.sourceInfo.id;
    if (_source == MusicFeedRegistry.localSourceInfo.id) return;
    if (isCustom) {
      final error = _validateCustomInput(requireToken: true);
      if (error != null) {
        _show(error, error: true);
        return;
      }
    }
    final settings = widget.store.settings;
    final url = isCustom ? _url.text.trim() : '';
    final token = isCustom
        ? (_token.text.trim().isNotEmpty
              ? _token.text.trim()
              : settings.musicFeedToken)
        : '';
    setState(() {
      _testing = true;
      _message = null;
      _messageIsError = false;
    });
    final source = MusicFeedRegistry.create(
      _source,
      baseUrl: url,
      token: token,
      transport: widget.transport,
      sodaIdentityStore: widget.sodaIdentityStore,
      sodaCredential: _source == SodaMusicFeedSource.sourceInfo.id
          ? _platformLogin.credentialFor(SodaMusicFeedSource.sourceInfo.id)
          : '',
      qqIdentityStore: widget.qqIdentityStore,
      qqCredential: _source == QqMusicFeedSource.sourceInfo.id
          ? _platformLogin.credentialFor(QqMusicFeedSource.sourceInfo.id)
          : '',
      neteaseIdentityStore: widget.neteaseIdentityStore,
      neteaseCredential: _source == NeteaseMusicFeedSource.sourceInfo.id
          ? _platformLogin.credentialFor(NeteaseMusicFeedSource.sourceInfo.id)
          : '',
      neteaseCredentialProvider: () =>
          _platformLogin.credentialFor(NeteaseMusicFeedSource.sourceInfo.id),
      bilibiliIdentityStore: widget.bilibiliIdentityStore,
      bilibiliCredential: _source == BilibiliMusicFeedSource.sourceInfo.id
          ? _platformLogin.credentialFor(BilibiliMusicFeedSource.sourceInfo.id)
          : '',
      bilibiliCredentialProvider: () =>
          _platformLogin.credentialFor(BilibiliMusicFeedSource.sourceInfo.id),
      youtubeIdentityStore: widget.youtubeIdentityStore,
      youtubeCredential: _source == YoutubeMusicFeedSource.sourceInfo.id
          ? _platformLogin.credentialFor(YoutubeMusicFeedSource.sourceInfo.id)
          : '',
      youtubeCredentialProvider: () =>
          _platformLogin.credentialFor(YoutubeMusicFeedSource.sourceInfo.id),
      youtubeSignUrl: widget.store.settings.youtubeSignUrl,
      youtubeSignToken: widget.store.settings.youtubeSignToken,
    );
    try {
      final page = await source.fetchRecommendations(
        const MusicFeedQuery(limit: 1),
      );
      if (!mounted) return;
      _show('连接成功，已返回 ${page.items.length} 首推荐歌曲');
    } on MusicFeedException catch (failure) {
      if (!mounted) return;
      _show(failure.message, error: true);
    } catch (_) {
      if (!mounted) return;
      _show('连接失败，请稍后重试', error: true);
    } finally {
      unawaited(source.close());
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _loginAccount(String providerId) async {
    if (!_platformLogin.vaultSupported) {
      _show('当前平台不支持安全保存登录状态', error: true);
      return;
    }
    final provider = _platformLogin.provider(providerId);
    if (provider == null) {
      _show('暂不支持该平台登录', error: true);
      return;
    }
    setState(() => _message = null);
    final ok = await showPlatformLoginDialog(
      context,
      provider: provider,
      controller: _platformLogin,
    );
    if (!mounted || !ok) return;
    final account = _platformLogin.account(provider.id);
    _show('已登录：${account?.displayName ?? provider.name}');
  }

  Future<void> _logoutAccount(String providerId, String name) async {
    await _platformLogin.logout(providerId);
    if (!mounted) return;
    _show('已退出$name登录');
  }

  Future<void> _openPlatformLogin() async {
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => PlatformLoginPage(
          controller: _platformLogin,
          settings: widget.store,
        ),
      ),
    );
  }

  Future<void> _clearCustom() async {
    try {
      await widget.store.clearMusicFeed();
      await widget.store.setMusicFeedSource(
        MusicFeedRegistry.localSourceInfo.id,
      );
      _url.clear();
      _token.clear();
      if (mounted) {
        setState(() {
          _customEnabled = false;
          _source = MusicFeedRegistry.localSourceInfo.id;
        });
        _show('已清除自定义授权音源配置');
      }
    } catch (_) {
      _show('清除失败，请稍后重试', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final isCustom = _source == CustomContractSource.sourceInfo.id;
    final isLocal = _source == MusicFeedRegistry.localSourceInfo.id;
    final descriptor = MusicFeedRegistry.descriptor(_source);
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '在线推荐', showBack: true),
          SizedBox(height: t.metrics.lg),
          ListenableBuilder(
            listenable: Listenable.merge([widget.store, _platformLogin]),
            builder: (context, _) {
              final currentSettings = widget.store.settings;
              final customConfigured = currentSettings.hasMusicFeed;
              final currentReady = !isCustom || customConfigured;
              return PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentReady
                          ? '当前使用：${descriptor.name}'
                          : '当前来源：${descriptor.name}（未配置完整）',
                      key: const ValueKey('music-feed-current-source'),
                      style: t.type.body,
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      isLocal
                          ? '使用本地音乐与已下载音频，按收藏、歌单与播放次数加权随机推荐，无需联网或额外配置。'
                          : _source == SodaMusicFeedSource.sourceInfo.id
                          ? '默认加载官方推荐流；登录后按账号推荐，未登录也可匿名使用。'
                          : _source == QqMusicFeedSource.sourceInfo.id
                          ? '无需登录即可播放免费歌曲与试听片段；登录后可播放账号权益内完整歌曲并同步收藏与歌单。'
                          : _source == NeteaseMusicFeedSource.sourceInfo.id
                          ? '无需登录即可播放免费歌曲与试听片段；登录后可播放账号权益内完整歌曲并同步收藏与歌单。'
                          : _source == BilibiliMusicFeedSource.sourceInfo.id
                          ? '无需登录即可播放公开视频音频；登录后可同步收藏夹并播放账号权益内内容。'
                          : _source == YoutubeMusicFeedSource.sourceInfo.id
                          ? '无需登录即可播放公开视频音频；登录后可同步喜欢视频与歌单。'
                          : '从你配置的授权推荐服务加载歌曲与播放地址；请填写服务地址和访问 Token。',
                      style: t.type.caption,
                    ),
                    SizedBox(height: t.metrics.md),
                    Text('推荐来源', style: t.type.label),
                    SizedBox(height: t.metrics.sm),
                    for (final item in MusicFeedRegistry.descriptors) ...[
                      SizedBox(
                        width: double.infinity,
                        child: PixelButton(
                          key: ValueKey('music-feed-source-${item.id}'),
                          label: item.name,
                          primary: _source == item.id,
                          onTap: () => unawaited(_selectSource(item.id)),
                        ),
                      ),
                      if (item != MusicFeedRegistry.descriptors.last)
                        SizedBox(height: t.metrics.xs),
                    ],
                    SizedBox(height: t.metrics.sm),
                    Text(descriptor.description, style: t.type.caption),
                    if (!isLocal) ...[
                      SizedBox(height: t.metrics.md),
                      Wrap(
                        spacing: t.metrics.sm,
                        runSpacing: t.metrics.sm,
                        children: [
                          PixelButton(
                            key: const ValueKey('music-feed-test'),
                            label: _testing ? '测试中…' : '测试连接',
                            onTap: _testing ? null : _testConnection,
                          ),
                        ],
                      ),
                    ],
                    if (_source == SodaMusicFeedSource.sourceInfo.id ||
                        _source == QqMusicFeedSource.sourceInfo.id ||
                        _source == NeteaseMusicFeedSource.sourceInfo.id ||
                        _source == BilibiliMusicFeedSource.sourceInfo.id ||
                        _source == YoutubeMusicFeedSource.sourceInfo.id) ...[
                      SizedBox(height: t.metrics.md),
                      const PixelDivider(spacing: false),
                      SizedBox(height: t.metrics.md),
                      Text('${descriptor.name}账号（可选）', style: t.type.label),
                      SizedBox(height: t.metrics.xs),
                      Builder(
                        builder: (context) {
                          final providerId = _source;
                          final account = _platformLogin.account(providerId);
                          return Text(
                            account == null
                                ? '未登录'
                                : '已登录：${account.displayName}',
                            key: ValueKey(
                              'music-feed-$providerId-account-status',
                            ),
                            style: t.type.body,
                          );
                        },
                      ),
                      SizedBox(height: t.metrics.sm),
                      Wrap(
                        spacing: t.metrics.sm,
                        runSpacing: t.metrics.sm,
                        children: [
                          if (!_platformLogin.isLoggedIn(_source))
                            PixelButton(
                              key: ValueKey('music-feed-$_source-login'),
                              label:
                                  _platformLogin.provider(_source)
                                      is PlatformManualOnlyLoginProvider
                                  ? '粘贴 Cookie 登录'
                                  : '扫码登录',
                              primary: true,
                              onTap: _platformLogin.vaultSupported
                                  ? () => unawaited(_loginAccount(_source))
                                  : null,
                            )
                          else ...[
                            PixelButton(
                              key: ValueKey('music-feed-$_source-manage'),
                              label: '账号管理',
                              onTap: () => unawaited(_openPlatformLogin()),
                            ),
                            PixelButton(
                              key: ValueKey('music-feed-$_source-logout'),
                              label: '退出登录',
                              danger: true,
                              onTap: () => unawaited(
                                _logoutAccount(_source, descriptor.name),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (!_platformLogin.vaultSupported) ...[
                        SizedBox(height: t.metrics.sm),
                        Text('当前平台不支持安全保存登录状态。', style: t.type.caption),
                      ],
                    ],
                    if (isCustom) ...[
                      SizedBox(height: t.metrics.md),
                      const PixelDivider(spacing: false),
                      SizedBox(height: t.metrics.md),
                      Text('自定义授权音源', style: t.type.label),
                      SizedBox(height: t.metrics.xs),
                      Text(
                        '接口需提供推荐列表与播放地址刷新，使用 Bearer Token 访问。',
                        style: t.type.caption,
                      ),
                      SizedBox(height: t.metrics.sm),
                      PixelCheckbox(
                        key: const ValueKey('music-feed-enabled'),
                        checked: _customEnabled,
                        label: '启用自定义授权音源',
                        labelStyle: t.type.label,
                        expandLabel: false,
                        onChanged: (value) =>
                            setState(() => _customEnabled = value),
                      ),
                      SizedBox(height: t.metrics.md),
                      Text('服务地址', style: t.type.label),
                      SizedBox(height: t.metrics.xs),
                      PixelTextField(
                        key: const ValueKey('music-feed-url'),
                        controller: _url,
                        hint: 'https://example.com',
                        keyboardType: TextInputType.url,
                      ),
                      SizedBox(height: t.metrics.sm),
                      Text('访问 Token', style: t.type.label),
                      SizedBox(height: t.metrics.xs),
                      PixelTextField(
                        key: const ValueKey('music-feed-token'),
                        controller: _token,
                        hint: currentSettings.musicFeedToken.isNotEmpty
                            ? '已保存 Token，留空保持不变'
                            : '访问授权服务的 Token',
                        obscure: true,
                      ),
                      SizedBox(height: t.metrics.md),
                      Wrap(
                        spacing: t.metrics.sm,
                        runSpacing: t.metrics.sm,
                        children: [
                          PixelButton(
                            key: const ValueKey('music-feed-save'),
                            label: '保存',
                            primary: true,
                            onTap: _saveCustom,
                          ),
                          PixelButton(
                            key: const ValueKey('music-feed-clear'),
                            label: '清除配置',
                            onTap:
                                customConfigured ||
                                    _customEnabled ||
                                    currentSettings.musicFeedUrl.isNotEmpty ||
                                    currentSettings.musicFeedToken.isNotEmpty
                                ? _clearCustom
                                : null,
                          ),
                        ],
                      ),
                      if (!widget.store.vaultSupported) ...[
                        SizedBox(height: t.metrics.sm),
                        Text(
                          '当前平台不支持安全保存 Token，无法启用自定义音源。',
                          style: t.type.caption,
                        ),
                      ],
                    ],
                    if (_message != null) ...[
                      SizedBox(height: t.metrics.sm),
                      Text(
                        _message!,
                        key: const ValueKey('music-feed-message'),
                        style: t.type.caption.copyWith(
                          color: _messageIsError
                              ? t.colors.danger
                              : t.colors.success,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          SizedBox(height: t.metrics.xl),
        ],
      ),
    );
  }
}
