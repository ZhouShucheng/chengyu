import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/vault/vault.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import '../../../ui/ui.dart';
import '../player/video_extra_panels.dart';
import '../player/video_hud_editor.dart';
import '../session/video_models.dart';
import '../session/video_online_subtitles.dart';
import '../session/video_prefs_controller.dart';

/// 设置页的「播放器」子页面：手势、HUD、播放模式、后台播放、字幕字体库、
/// 在线字幕来源（密钥只写凭据保险库）与播放器设置备份。
class VideoSettingsPage extends StatefulWidget {
  const VideoSettingsPage({
    super.key,
    required this.prefs,
    this.files,
    this.vault,
    this.cache,
  });

  final VideoPrefsController prefs;
  final AppFiles? files;
  final CredentialVault? vault;
  final RemoteVideoCacheController? cache;

  @override
  State<VideoSettingsPage> createState() => _VideoSettingsPageState();
}

class _VideoSettingsPageState extends State<VideoSettingsPage> {
  static const List<(String, String)> _languages = [
    ('zh', '中文'),
    ('en', '英文'),
    ('ja', '日文'),
    ('ko', '韩文'),
  ];
  static const List<int> _cacheLimitPresetsMb = [
    0,
    512,
    1024,
    3072,
    5120,
    10240,
  ];

  late final CredentialVault _vault;
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _apiToken = TextEditingController();
  final TextEditingController _customName = TextEditingController();
  final TextEditingController _customUrl = TextEditingController();
  final TextEditingController _customToken = TextEditingController();
  final TextEditingController _cacheLimitController = TextEditingController();
  bool _loadingSecrets = true;
  String? _notice;
  bool _noticeError = false;
  String? _cacheNotice;
  bool _cacheNoticeError = false;

  @override
  void initState() {
    super.initState();
    _vault = widget.vault ?? createCredentialVault();
    final online = widget.prefs.onlineSubtitles;
    _customName.text = online.customSourceName;
    _customUrl.text = online.customSourceUrl;
    _cacheLimitController.text = '${widget.prefs.videoCacheLimitMb}';
    final cache = widget.cache;
    if (cache != null && cache.supported) {
      unawaited(cache.load());
    }
    unawaited(_loadSecrets());
  }

  @override
  void dispose() {
    _apiKey.dispose();
    _apiToken.dispose();
    _customName.dispose();
    _customUrl.dispose();
    _customToken.dispose();
    _cacheLimitController.dispose();
    super.dispose();
  }

  Future<void> _applyCacheLimitMb(int mb) async {
    final clamped = mb.clamp(0, maxRemoteVideoCacheLimitMb);
    widget.prefs.setVideoCacheLimitMb(clamped);
    _cacheLimitController.text = '$clamped';
    final cache = widget.cache;
    if (cache != null) {
      await cache.setMaxBytes(clamped * 1024 * 1024);
    }
    if (!mounted) return;
    setState(() {
      _cacheNotice = clamped == 0
          ? '已关闭在线视频缓存'
          : '缓存上限已设为 ${formatRemoteVideoCacheLimitMb(clamped)}';
      _cacheNoticeError = false;
    });
  }

  Future<void> _saveCustomCacheLimit() async {
    final parsed = int.tryParse(_cacheLimitController.text.trim());
    if (parsed == null || parsed < 0 || parsed > maxRemoteVideoCacheLimitMb) {
      setState(() {
        _cacheNotice = '请输入 0–$maxRemoteVideoCacheLimitMb 之间的整数（MB）';
        _cacheNoticeError = true;
      });
      return;
    }
    await _applyCacheLimitMb(parsed);
  }

  Future<void> _confirmClearCache() async {
    final cache = widget.cache;
    if (cache == null) return;
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '清空视频缓存',
      subtitle: '清空后已缓存的视频片段将被删除，播放记录与收藏不受影响。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '清空', value: true, danger: true),
      ],
    );
    if (confirmed != true) return;
    await cache.clear();
    if (!mounted) return;
    setState(() {
      _cacheNotice = '已清空视频缓存';
      _cacheNoticeError = false;
    });
  }

  Future<void> _loadSecrets() async {
    Map<String, String> secrets = const {};
    try {
      secrets = await _vault.loadAll();
    } catch (_) {
      secrets = const {};
    }
    if (!mounted) return;
    _apiKey.text = secrets[openSubtitlesApiKeySecret] ?? '';
    _apiToken.text = secrets[openSubtitlesTokenSecret] ?? '';
    _customToken.text = secrets[customSubtitleTokenSecret] ?? '';
    setState(() => _loadingSecrets = false);
  }

  Future<void> _saveOnlineSources() async {
    final url = _customUrl.text.trim();
    if (url.isNotEmpty && !url.startsWith('https://')) {
      setState(() {
        _notice = '自定义字幕源必须是 HTTPS 地址';
        _noticeError = true;
      });
      return;
    }
    final online = widget.prefs.onlineSubtitles.copyWith(
      customSourceName: _customName.text,
      customSourceUrl: url,
    );
    widget.prefs.setOnlineSubtitles(online);
    final secrets = <String, String>{
      openSubtitlesApiKeySecret: _apiKey.text.trim(),
      openSubtitlesTokenSecret: _apiToken.text.trim(),
      customSubtitleTokenSecret: _customToken.text.trim(),
    };
    if (!_vault.supported) {
      setState(() {
        _notice = '当前平台不支持安全保存密钥，在线字幕可能无法使用';
        _noticeError = true;
      });
      return;
    }
    try {
      for (final entry in secrets.entries) {
        if (entry.value.isEmpty) {
          await _vault.remove(entry.key);
        } else {
          await _vault.save(entry.key, entry.value);
        }
      }
      if (!mounted) return;
      setState(() {
        _notice = '在线字幕设置已保存';
        _noticeError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notice = '密钥保存失败，请稍后重试';
        _noticeError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '播放器', showBack: true),
          SizedBox(height: t.metrics.xl),
          ListenableBuilder(
            listenable: widget.prefs,
            builder: (context, _) {
              final prefs = widget.prefs;
              final online = prefs.onlineSubtitles;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PixelPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PixelSectionTitle(
                          icon: t.icons.playbackMode,
                          text: '播放',
                          compact: true,
                        ),
                        SizedBox(height: t.metrics.md),
                        Text(
                          '播放模式',
                          style: t.type.caption.copyWith(color: t.colors.label),
                        ),
                        SizedBox(height: t.metrics.xs),
                        Wrap(
                          spacing: t.metrics.sm,
                          runSpacing: t.metrics.sm,
                          children: [
                            for (final mode in VideoPlaybackMode.values)
                              PixelChoiceChip(
                                key: ValueKey(
                                  'video-settings-playback-${mode.name}',
                                ),
                                icon: t.icons.playbackMode,
                                label: mode.label,
                                selected: prefs.playbackMode == mode,
                                onTap: () => prefs.setPlaybackMode(mode),
                              ),
                          ],
                        ),
                        SizedBox(height: t.metrics.md),
                        PixelCheckbox(
                          key: const ValueKey('video-settings-background'),
                          checked: prefs.backgroundPlayback,
                          label: '允许后台播放（Android 通知栏控制）',
                          onChanged: prefs.setBackgroundPlayback,
                        ),
                        SizedBox(height: t.metrics.md),
                        Wrap(
                          spacing: t.metrics.sm,
                          runSpacing: t.metrics.sm,
                          children: [
                            PixelButton(
                              key: const ValueKey('video-settings-gesture'),
                              label: '手势设置',
                              onTap: () => unawaited(
                                showVideoGestureSettings(context, prefs),
                              ),
                            ),
                            PixelButton(
                              key: const ValueKey('video-settings-hud'),
                              label: 'HUD 编排',
                              onTap: () =>
                                  unawaited(showVideoHudEditor(context, prefs)),
                            ),
                            PixelButton(
                              key: const ValueKey('video-settings-hud-reset'),
                              label: '恢复默认 HUD',
                              onTap: prefs.resetHud,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: t.metrics.lg),
                  _buildCachePanel(context, t, prefs),
                  SizedBox(height: t.metrics.lg),
                  PixelPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        PixelSectionTitle(
                          icon: t.icons.subtitleStyle,
                          text: '字幕与字体',
                          compact: true,
                        ),
                        SizedBox(height: t.metrics.md),
                        Wrap(
                          spacing: t.metrics.sm,
                          runSpacing: t.metrics.sm,
                          children: [
                            PixelButton(
                              key: const ValueKey('video-settings-fonts'),
                              label: '字幕字体库',
                              onTap: () => unawaited(
                                showVideoSubtitleFontSheet(
                                  context: context,
                                  prefs: prefs,
                                  files: widget.files,
                                ),
                              ),
                            ),
                            PixelButton(
                              key: const ValueKey('video-settings-backup'),
                              label: '设置备份 / 恢复',
                              onTap: () => unawaited(
                                showVideoSettingsBackupSheet(
                                  context: context,
                                  prefs: prefs,
                                  files: widget.files,
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: t.metrics.md),
                        Text(
                          '在线字幕来源（只在播放器内主动点击搜索时联网）',
                          style: t.type.caption.copyWith(color: t.colors.label),
                        ),
                        SizedBox(height: t.metrics.sm),
                        Text(
                          '首选语言',
                          style: t.type.caption.copyWith(color: t.colors.label),
                        ),
                        SizedBox(height: t.metrics.xs),
                        Wrap(
                          spacing: t.metrics.sm,
                          runSpacing: t.metrics.sm,
                          children: [
                            for (final (code, label) in _languages)
                              PixelChoiceChip(
                                key: ValueKey('video-settings-lang-$code'),
                                icon: t.icons.subtitles,
                                label: label,
                                selected: online.preferredLanguage == code,
                                onTap: () => prefs.setOnlineSubtitles(
                                  online.copyWith(preferredLanguage: code),
                                ),
                              ),
                          ],
                        ),
                        SizedBox(height: t.metrics.sm),
                        PixelCheckbox(
                          key: const ValueKey('video-settings-opensubtitles'),
                          checked: online.openSubtitlesEnabled,
                          label: '启用 OpenSubtitles 官方接口',
                          onChanged: (value) => prefs.setOnlineSubtitles(
                            online.copyWith(openSubtitlesEnabled: value),
                          ),
                        ),
                        SizedBox(height: t.metrics.sm),
                        if (_loadingSecrets)
                          Text(
                            '正在读取凭据…',
                            style: t.type.caption.copyWith(
                              color: t.colors.muted,
                            ),
                          )
                        else ...[
                          PixelTextField(
                            key: const ValueKey(
                              'video-settings-opensubtitles-key',
                            ),
                            controller: _apiKey,
                            hint: 'OpenSubtitles API Key',
                            obscure: true,
                          ),
                          SizedBox(height: t.metrics.xs),
                          PixelTextField(
                            key: const ValueKey(
                              'video-settings-opensubtitles-token',
                            ),
                            controller: _apiToken,
                            hint: 'OpenSubtitles 登录 Token（可选）',
                            obscure: true,
                          ),
                        ],
                        SizedBox(height: t.metrics.md),
                        Text(
                          '自定义 HTTPS JSON 源',
                          style: t.type.caption.copyWith(color: t.colors.label),
                        ),
                        SizedBox(height: t.metrics.xs),
                        PixelTextField(
                          key: const ValueKey('video-settings-custom-name'),
                          controller: _customName,
                          hint: '来源名称（可选）',
                        ),
                        SizedBox(height: t.metrics.xs),
                        PixelTextField(
                          key: const ValueKey('video-settings-custom-url'),
                          controller: _customUrl,
                          hint: 'https://example.com/subtitles.json',
                          keyboardType: TextInputType.url,
                        ),
                        SizedBox(height: t.metrics.xs),
                        PixelTextField(
                          key: const ValueKey('video-settings-custom-token'),
                          controller: _customToken,
                          hint: '自定义源 Token（可选）',
                          obscure: true,
                        ),
                        SizedBox(height: t.metrics.xs),
                        Text(
                          _vault.supported
                              ? '密钥加密保存在系统保险库，不写入备份与偏好文件。'
                              : '当前平台不支持安全存储；不会保存密钥。',
                          style: t.type.caption.copyWith(color: t.colors.muted),
                        ),
                        SizedBox(height: t.metrics.md),
                        Align(
                          alignment: Alignment.centerRight,
                          child: PixelButton(
                            key: const ValueKey('video-settings-online-save'),
                            label: '保存在线字幕设置',
                            primary: true,
                            onTap: () => unawaited(_saveOnlineSources()),
                          ),
                        ),
                        if (_notice != null) ...[
                          SizedBox(height: t.metrics.sm),
                          Text(
                            _notice!,
                            key: const ValueKey('video-settings-notice'),
                            style: t.type.caption.copyWith(
                              color: _noticeError
                                  ? t.colors.danger
                                  : t.colors.label,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCachePanel(
    BuildContext context,
    ThemeTokens t,
    VideoPrefsController prefs,
  ) {
    final cache = widget.cache;
    return ListenableBuilder(
      listenable: Listenable.merge([prefs, ?cache]),
      builder: (context, _) {
        final limitMb = prefs.videoCacheLimitMb;
        final usageLine = cache == null || !cache.supported
            ? '当前平台不支持在线视频缓存'
            : '已用 ${formatRemoteVideoCacheBytes(cache.totalBytes)} · ${cache.entries.length} 集 · 私有缓存目录，不占下载目录';
        return PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelSectionTitle(
                icon: t.icons.download,
                text: '在线视频缓存',
                compact: true,
              ),
              SizedBox(height: t.metrics.xs),
              Text(
                usageLine,
                key: const ValueKey('video-settings-cache-usage'),
                style: t.type.caption.copyWith(color: t.colors.muted),
              ),
              SizedBox(height: t.metrics.md),
              Text(
                '缓存上限（默认 3 GB，0 为关闭）',
                style: t.type.caption.copyWith(color: t.colors.label),
              ),
              SizedBox(height: t.metrics.xs),
              Wrap(
                spacing: t.metrics.sm,
                runSpacing: t.metrics.sm,
                children: [
                  for (final preset in _cacheLimitPresetsMb)
                    PixelChoiceChip(
                      key: ValueKey('video-settings-cache-limit-$preset'),
                      icon: t.icons.download,
                      label: preset == 0
                          ? '关闭'
                          : formatRemoteVideoCacheLimitMb(preset),
                      selected: limitMb == preset,
                      onTap: () => unawaited(_applyCacheLimitMb(preset)),
                    ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              Row(
                children: [
                  Expanded(
                    child: PixelTextField(
                      key: const ValueKey('video-settings-cache-input'),
                      controller: _cacheLimitController,
                      hint: '自定义上限（MB）',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  PixelButton(
                    key: const ValueKey('video-settings-cache-save'),
                    label: '应用',
                    onTap: () => unawaited(_saveCustomCacheLimit()),
                  ),
                ],
              ),
              if (cache != null && cache.supported) ...[
                SizedBox(height: t.metrics.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: PixelButton(
                    key: const ValueKey('video-settings-cache-clear'),
                    label: '清理视频缓存',
                    danger: true,
                    onTap: () => unawaited(_confirmClearCache()),
                  ),
                ),
              ],
              if (_cacheNotice != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  _cacheNotice!,
                  key: const ValueKey('video-settings-cache-notice'),
                  style: t.type.caption.copyWith(
                    color: _cacheNoticeError ? t.colors.danger : t.colors.label,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
