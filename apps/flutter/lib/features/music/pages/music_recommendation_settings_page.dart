import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_client.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../ui/ui.dart';
import '../../settings/media_settings.dart';

/// 在线推荐音源设置：配置授权接口地址与访问 Token，并可即时测试连接。
///
/// 开关与地址写普通设置，Token 只写入凭据保险库（不落明文设置文件、
/// 不打印、不回显）；未配置时仿汽水播放器不会发起任何推荐请求。
class MusicRecommendationSettingsPage extends StatefulWidget {
  const MusicRecommendationSettingsPage({
    super.key,
    required this.store,
    this.transport,
  });

  final MediaSettingsStore store;

  /// 测试注入固定网络响应；为空时使用设备端网络实现。
  final MusicFeedTransport? transport;

  @override
  State<MusicRecommendationSettingsPage> createState() =>
      _MusicRecommendationSettingsPageState();
}

class _MusicRecommendationSettingsPageState
    extends State<MusicRecommendationSettingsPage> {
  final _url = TextEditingController();
  final _token = TextEditingController();
  bool _enabled = false;
  bool _testing = false;
  bool _synced = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_syncFromStore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFromStore();
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncFromStore);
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
      _enabled = settings.musicFeedEnabled;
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

  String? _validateInput({required bool requireToken}) {
    final url = _url.text.trim();
    final urlError = validateMusicFeedBaseUrl(url);
    if (urlError != null) return urlError;
    final token = _token.text.trim().isNotEmpty
        ? _token.text.trim()
        : widget.store.settings.musicFeedToken;
    if (requireToken && token.isEmpty) return '请填写访问 Token';
    return null;
  }

  Future<void> _save() async {
    if (!widget.store.vaultSupported) {
      _show('当前平台不支持本机安全保存，无法保存在线推荐音源配置', error: true);
      return;
    }
    final error = _validateInput(requireToken: _enabled);
    if (error != null) {
      _show(error, error: true);
      return;
    }
    try {
      await widget.store.setMusicFeed(
        enabled: _enabled,
        url: _url.text.trim(),
        token: _token.text,
      );
      _token.clear();
      _show(_enabled ? '已保存在线推荐音源，回到音乐页即可上下滑推荐歌曲' : '已关闭在线推荐');
    } catch (_) {
      _show('保存失败，请稍后重试', error: true);
    }
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    final error = _validateInput(requireToken: true);
    if (error != null) {
      _show(error, error: true);
      return;
    }
    final url = _url.text.trim();
    final token = _token.text.trim().isNotEmpty
        ? _token.text.trim()
        : widget.store.settings.musicFeedToken;
    setState(() {
      _testing = true;
      _message = null;
      _messageIsError = false;
    });
    final client = MusicFeedClient(
      baseUrl: url,
      token: token,
      transport: widget.transport,
    );
    try {
      final count = await client.testConnection();
      if (!mounted) return;
      _show('连接成功，已返回 $count 首推荐歌曲');
    } on MusicFeedException catch (failure) {
      if (!mounted) return;
      _show(failure.message, error: true);
    } catch (_) {
      if (!mounted) return;
      _show('连接失败，请稍后重试', error: true);
    } finally {
      if (widget.transport == null) unawaited(client.close());
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _clear() async {
    try {
      await widget.store.clearMusicFeed();
      _url.clear();
      _token.clear();
      if (mounted) {
        setState(() => _enabled = false);
        _show('已清除在线推荐音源配置');
      }
    } catch (_) {
      _show('清除失败，请稍后重试', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final settings = widget.store.settings;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '在线推荐', showBack: true),
          SizedBox(height: t.metrics.lg),
          ListenableBuilder(
            listenable: widget.store,
            builder: (context, _) {
              final configured = widget.store.settings.hasMusicFeed;
              return PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            configured ? '当前已启用在线推荐音源' : '当前未启用在线推荐音源',
                            style: t.type.body,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      '配置后，仿汽水音乐「音乐」页会从该服务获取推荐歌曲并支持上下滑切歌；未配置时不会发起请求。',
                      style: t.type.caption,
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelCheckbox(
                      checked: _enabled,
                      label: '启用在线推荐',
                      labelStyle: t.type.label,
                      expandLabel: false,
                      onChanged: (value) => setState(() => _enabled = value),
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
                      hint: settings.musicFeedToken.isNotEmpty
                          ? '已保存 Token，留空保持不变'
                          : '访问授权服务的 Token',
                      obscure: true,
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      '使用 Bearer Token 访问；推荐歌曲与播放地址由该服务提供。',
                      style: t.type.caption,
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
                          onTap: _save,
                        ),
                        PixelButton(
                          key: const ValueKey('music-feed-test'),
                          label: _testing ? '测试中…' : '测试连接',
                          onTap: _testing ? null : _testConnection,
                        ),
                        PixelButton(
                          key: const ValueKey('music-feed-clear'),
                          label: '清除配置',
                          onTap:
                              configured ||
                                  _enabled ||
                                  widget
                                      .store
                                      .settings
                                      .musicFeedUrl
                                      .isNotEmpty ||
                                  widget
                                      .store
                                      .settings
                                      .musicFeedToken
                                      .isNotEmpty
                              ? _clear
                              : null,
                        ),
                      ],
                    ),
                    if (!widget.store.vaultSupported) ...[
                      SizedBox(height: t.metrics.sm),
                      Text(
                        '当前平台不支持安全保存 Token，无法启用在线推荐。',
                        style: t.type.caption,
                      ),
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
        ],
      ),
    );
  }
}
