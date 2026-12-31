import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/vault/vault.dart';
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
  });

  final VideoPrefsController prefs;
  final AppFiles? files;
  final CredentialVault? vault;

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

  late final CredentialVault _vault;
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _apiToken = TextEditingController();
  final TextEditingController _customName = TextEditingController();
  final TextEditingController _customUrl = TextEditingController();
  final TextEditingController _customToken = TextEditingController();
  bool _loadingSecrets = true;
  String? _notice;
  bool _noticeError = false;

  @override
  void initState() {
    super.initState();
    _vault = widget.vault ?? createCredentialVault();
    final online = widget.prefs.onlineSubtitles;
    _customName.text = online.customSourceName;
    _customUrl.text = online.customSourceUrl;
    unawaited(_loadSecrets());
  }

  @override
  void dispose() {
    _apiKey.dispose();
    _apiToken.dispose();
    _customName.dispose();
    _customUrl.dispose();
    _customToken.dispose();
    super.dispose();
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
}
