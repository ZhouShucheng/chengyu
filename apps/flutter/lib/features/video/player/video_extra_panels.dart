import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/vault/vault.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_font_library.dart';
import '../session/video_models.dart';
import '../session/video_online_subtitles.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_settings_backup.dart';
import '../session/video_subtitles.dart';

/// 章节面板：当前章节高亮，点击跳转；无章节时不提供入口。
Future<void> showVideoChaptersSheet({
  required BuildContext context,
  required VideoFeedSession session,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
        ),
        child: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final chapters = session.chapters;
            final current = session.currentChapter;
            final tokens = context.tokens;
            return SingleChildScrollView(
              padding: EdgeInsets.all(tokens.metrics.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PixelIcon(
                        tokens.icons.chapters,
                        size: tokens.metrics.icon,
                        color: tokens.colors.icon,
                      ),
                      SizedBox(width: tokens.metrics.sm),
                      Text('章节', style: tokens.type.label),
                    ],
                  ),
                  SizedBox(height: tokens.metrics.sm),
                  if (chapters.isEmpty)
                    Text(
                      '当前视频没有章节信息。',
                      style: tokens.type.caption.copyWith(
                        color: tokens.colors.muted,
                      ),
                    ),
                  for (var index = 0; index < chapters.length; index++)
                    GestureDetector(
                      key: ValueKey('video-chapter-$index'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        unawaited(session.seekToChapter(chapters[index]));
                        Navigator.of(sheetContext).maybePop();
                      },
                      child: Container(
                        margin: EdgeInsets.only(bottom: tokens.metrics.xs),
                        padding: EdgeInsets.symmetric(
                          horizontal: tokens.metrics.sm,
                          vertical: tokens.metrics.sm,
                        ),
                        decoration: BoxDecoration(
                          color: chapters[index] == current
                              ? tokens.colors.accent
                              : tokens.colors.field,
                          borderRadius: tokens.metrics.chipRadius,
                          border: Border.all(
                            color: tokens.colors.frame,
                            width: tokens.metrics.border / 2,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                chapters[index].title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: tokens.type.body.copyWith(
                                  color: chapters[index] == current
                                      ? tokens.colors.onAccent
                                      : tokens.colors.text,
                                ),
                              ),
                            ),
                            SizedBox(width: tokens.metrics.sm),
                            Text(
                              formatVideoClock(chapters[index].start),
                              style: tokens.type.caption.copyWith(
                                color: chapters[index] == current
                                    ? tokens.colors.onAccent
                                    : tokens.colors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
}

/// 字幕字体库面板：多字体导入、选择、删除与恢复默认。
Future<void> showVideoSubtitleFontSheet({
  required BuildContext context,
  required VideoPrefsController prefs,
  AppFiles? files,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (_) => _SubtitleFontSheet(prefs: prefs, files: files),
  );
}

class _SubtitleFontSheet extends StatefulWidget {
  const _SubtitleFontSheet({required this.prefs, required this.files});

  final VideoPrefsController prefs;
  final AppFiles? files;

  @override
  State<_SubtitleFontSheet> createState() => _SubtitleFontSheetState();
}

class _SubtitleFontSheetState extends State<_SubtitleFontSheet> {
  List<VideoSubtitleFont> _fonts = const [];
  bool _loading = true;
  String? _notice;

  VideoFontLibrary? get _library =>
      widget.files == null ? null : VideoFontLibrary(widget.files!);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final library = _library;
    if (library == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _fonts = const [];
        _notice = '当前无法读取字体目录';
      });
      return;
    }
    final fonts = await library.listFonts();
    await library.ensureFamilyLoaded(widget.prefs.subtitleOptions.fontFamily);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _fonts = fonts;
    });
  }

  Future<void> _import() async {
    final library = _library;
    if (library == null) {
      setState(() => _notice = '当前平台不支持导入字体文件');
      return;
    }
    if (widget.files is! MultiFilePicker) {
      setState(() => _notice = '当前平台不支持多选字体文件');
      return;
    }
    setState(() => _notice = null);
    final imported = await library.importFonts();
    if (!mounted) return;
    if (imported.isEmpty) {
      setState(() => _notice = '未选择可用的字体文件（支持 TTF / OTF）');
      return;
    }
    final first = imported.first;
    widget.prefs.setSubtitleOptions(
      widget.prefs.subtitleOptions.copyWith(fontFamily: first.family),
    );
    await library.loadFont(first);
    await _load();
    if (!mounted) return;
    setState(() => _notice = '已导入 ${imported.length} 个字体');
  }

  Future<void> _delete(VideoSubtitleFont font) async {
    final library = _library;
    if (library == null) return;
    await library.deleteFont(font);
    if (widget.prefs.subtitleOptions.fontFamily == font.family) {
      widget.prefs.setSubtitleOptions(
        widget.prefs.subtitleOptions.copyWith(fontFamily: ''),
      );
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(t.metrics.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PixelIcon(
                    t.icons.subtitleStyle,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(child: Text('字幕字体库', style: t.type.label)),
                ],
              ),
              SizedBox(height: t.metrics.xs),
              Text(
                '导入的 TTF / OTF 字体保存在应用私有目录，可在字幕样式里选择。',
                style: t.type.caption.copyWith(color: t.colors.muted),
              ),
              SizedBox(height: t.metrics.sm),
              Wrap(
                spacing: t.metrics.sm,
                runSpacing: t.metrics.sm,
                children: [
                  PixelChoiceChip(
                    key: const ValueKey('video-font-default'),
                    icon: t.icons.subtitles,
                    label: '默认字体',
                    selected: widget.prefs.subtitleOptions.fontFamily
                        .trim()
                        .isEmpty,
                    onTap: () {
                      widget.prefs.setSubtitleOptions(
                        widget.prefs.subtitleOptions.copyWith(fontFamily: ''),
                      );
                      setState(() {});
                    },
                  ),
                  PixelChoiceChip(
                    key: const ValueKey('video-font-import'),
                    icon: t.icons.add,
                    label: '导入字体',
                    selected: false,
                    onTap: () => unawaited(_import()),
                  ),
                ],
              ),
              if (_notice != null) ...[
                SizedBox(height: t.metrics.xs),
                Text(
                  _notice!,
                  style: t.type.caption.copyWith(color: t.colors.danger),
                ),
              ],
              SizedBox(height: t.metrics.sm),
              if (_loading)
                Text(
                  '正在读取字体…',
                  style: t.type.caption.copyWith(color: t.colors.muted),
                )
              else if (_fonts.isEmpty)
                Text(
                  '还没有导入字体。',
                  style: t.type.caption.copyWith(color: t.colors.muted),
                ),
              for (final font in _fonts)
                Container(
                  margin: EdgeInsets.only(bottom: t.metrics.xs),
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.sm,
                    vertical: t.metrics.xs,
                  ),
                  decoration: BoxDecoration(
                    color: t.colors.field,
                    borderRadius: t.metrics.chipRadius,
                    border: Border.all(
                      color: t.colors.frame,
                      width: t.metrics.border / 2,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          key: ValueKey('video-font-${font.family}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            widget.prefs.setSubtitleOptions(
                              widget.prefs.subtitleOptions.copyWith(
                                fontFamily: font.family,
                              ),
                            );
                            unawaited(_library?.loadFont(font));
                            setState(() {});
                          },
                          child: Text(
                            '${font.label}${widget.prefs.subtitleOptions.fontFamily == font.family ? '（当前）' : ''}',
                            style: t.type.body,
                          ),
                        ),
                      ),
                      PixelButton(
                        key: ValueKey('video-font-delete-${font.family}'),
                        label: '删除',
                        compact: true,
                        danger: true,
                        onTap: () => unawaited(_delete(font)),
                      ),
                    ],
                  ),
                ),
              SizedBox(height: t.metrics.sm),
              Align(
                alignment: Alignment.centerRight,
                child: PixelButton(
                  key: const ValueKey('video-font-done'),
                  label: '完成',
                  compact: true,
                  primary: true,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放器设置备份 / 恢复面板。
Future<void> showVideoSettingsBackupSheet({
  required BuildContext context,
  required VideoPrefsController prefs,
  AppFiles? files,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (_) => _SettingsBackupSheet(prefs: prefs, files: files),
  );
}

class _SettingsBackupSheet extends StatefulWidget {
  const _SettingsBackupSheet({required this.prefs, required this.files});

  final VideoPrefsController prefs;
  final AppFiles? files;

  @override
  State<_SettingsBackupSheet> createState() => _SettingsBackupSheetState();
}

class _SettingsBackupSheetState extends State<_SettingsBackupSheet> {
  bool _busy = false;
  String? _notice;
  bool _noticeError = false;

  Future<void> _export() async {
    final files = widget.files;
    if (files == null) {
      setState(() {
        _notice = '当前无法保存备份文件';
        _noticeError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    final result = await VideoSettingsBackup.exportToFile(
      widget.prefs.prefs,
      files,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = result.path == null
          ? result.message
          : '${result.message}：${result.path}';
      _noticeError = !result.ok;
    });
  }

  Future<void> _import() async {
    final files = widget.files;
    if (files == null) {
      setState(() {
        _notice = '当前无法读取备份文件';
        _noticeError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    final result = await VideoSettingsBackup.importFromFile(files);
    if (!mounted) return;
    if (result.ok && result.prefs != null) {
      widget.prefs.replace(result.prefs!);
    }
    setState(() {
      _busy = false;
      _notice = result.message;
      _noticeError = !result.ok;
    });
  }

  void _reset() {
    widget.prefs.replace(const VideoPrefs());
    setState(() {
      _notice = '已恢复默认播放器设置';
      _noticeError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(t.metrics.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(
                  t.icons.backup,
                  size: t.metrics.icon,
                  color: t.colors.icon,
                ),
                SizedBox(width: t.metrics.sm),
                Expanded(child: Text('播放器设置备份', style: t.type.label)),
              ],
            ),
            SizedBox(height: t.metrics.xs),
            Text(
              '导出 HUD、手势、播放模式、字幕样式、滤镜与均衡器预设；不包含账号凭据、字幕 Token 与媒体文件。',
              style: t.type.caption.copyWith(color: t.colors.muted),
            ),
            SizedBox(height: t.metrics.md),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                PixelButton(
                  key: const ValueKey('video-backup-export'),
                  label: '导出备份',
                  primary: true,
                  onTap: _busy ? null : () => unawaited(_export()),
                ),
                PixelButton(
                  key: const ValueKey('video-backup-import'),
                  label: '导入备份',
                  onTap: _busy ? null : () => unawaited(_import()),
                ),
                PixelButton(
                  key: const ValueKey('video-backup-reset'),
                  label: '恢复默认',
                  danger: true,
                  onTap: _busy ? null : _reset,
                ),
              ],
            ),
            if (_notice != null) ...[
              SizedBox(height: t.metrics.sm),
              Text(
                _notice!,
                style: t.type.caption.copyWith(
                  color: _noticeError ? t.colors.danger : t.colors.label,
                ),
              ),
            ],
            SizedBox(height: t.metrics.sm),
            Align(
              alignment: Alignment.centerRight,
              child: PixelButton(
                key: const ValueKey('video-backup-done'),
                label: '完成',
                compact: true,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 在线字幕搜索面板：只在用户点击搜索后联网；密钥保存在凭据保险库。
Future<void> showVideoOnlineSubtitleSearchSheet({
  required BuildContext context,
  required VideoFeedSession session,
  required VideoPrefsController prefs,
  AppFiles? files,
  CredentialVault? vault,
  OnlineSubtitleSearchService? service,
}) {
  final t = context.tokens;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: t.colors.panel,
    barrierColor: t.colors.overlay,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: t.metrics.panelRadius ?? BorderRadius.zero,
    ),
    builder: (_) => _OnlineSubtitleSheet(
      session: session,
      prefs: prefs,
      files: files,
      vault: vault ?? createCredentialVault(),
      service: service,
    ),
  );
}

class _OnlineSubtitleSheet extends StatefulWidget {
  const _OnlineSubtitleSheet({
    required this.session,
    required this.prefs,
    required this.files,
    required this.vault,
    required this.service,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final AppFiles? files;
  final CredentialVault vault;
  final OnlineSubtitleSearchService? service;

  @override
  State<_OnlineSubtitleSheet> createState() => _OnlineSubtitleSheetState();
}

class _OnlineSubtitleSheetState extends State<_OnlineSubtitleSheet> {
  static const List<(String, String)> _languages = [
    ('zh', '中文'),
    ('en', '英文'),
    ('ja', '日文'),
    ('ko', '韩文'),
  ];

  late final OnlineSubtitleSearchService _service;
  late final bool _ownsService;
  final TextEditingController _apiKey = TextEditingController();
  final TextEditingController _apiToken = TextEditingController();
  final TextEditingController _customName = TextEditingController();
  final TextEditingController _customUrl = TextEditingController();
  final TextEditingController _customToken = TextEditingController();
  late String _language;
  late bool _openSubtitlesEnabled;
  bool _loadingSecrets = true;
  bool _searching = false;
  String? _busyResultId;
  String? _notice;
  bool _noticeError = false;
  OnlineSubtitleSearchOutcome? _outcome;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OnlineSubtitleSearchService();
    _ownsService = widget.service == null;
    final settings = widget.prefs.onlineSubtitles;
    _language = settings.preferredLanguage;
    _openSubtitlesEnabled = settings.openSubtitlesEnabled;
    _customName.text = settings.customSourceName;
    _customUrl.text = settings.customSourceUrl;
    unawaited(_loadSecrets());
  }

  @override
  void dispose() {
    _apiKey.dispose();
    _apiToken.dispose();
    _customName.dispose();
    _customUrl.dispose();
    _customToken.dispose();
    if (_ownsService) unawaited(_service.close());
    super.dispose();
  }

  Future<void> _loadSecrets() async {
    Map<String, String> secrets = const {};
    try {
      secrets = await widget.vault.loadAll();
    } catch (_) {
      secrets = const {};
    }
    if (!mounted) return;
    _apiKey.text = secrets[openSubtitlesApiKeySecret] ?? '';
    _apiToken.text = secrets[openSubtitlesTokenSecret] ?? '';
    _customToken.text = secrets[customSubtitleTokenSecret] ?? '';
    setState(() => _loadingSecrets = false);
  }

  Future<Map<String, String>> _saveSources() async {
    final settings = widget.prefs.onlineSubtitles.copyWith(
      preferredLanguage: _language,
      openSubtitlesEnabled: _openSubtitlesEnabled,
      customSourceName: _customName.text,
      customSourceUrl: _customUrl.text,
    );
    widget.prefs.setOnlineSubtitles(settings);
    final secrets = <String, String>{
      openSubtitlesApiKeySecret: _apiKey.text.trim(),
      openSubtitlesTokenSecret: _apiToken.text.trim(),
      customSubtitleTokenSecret: _customToken.text.trim(),
    };
    if (widget.vault.supported) {
      try {
        for (final entry in secrets.entries) {
          if (entry.value.isEmpty) {
            await widget.vault.remove(entry.key);
          } else {
            await widget.vault.save(entry.key, entry.value);
          }
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _notice = '凭据保存失败，本次搜索仅使用当前输入';
            _noticeError = true;
          });
        }
      }
    }
    return secrets;
  }

  OnlineSubtitleQuery _buildQuery() {
    final series = widget.session.currentSeries;
    final location = series?.location;
    final fileName = location == null
        ? ''
        : location.value.replaceAll('\\', '/').split('/').last;
    return buildOnlineSubtitleQuery(
      title: series?.title ?? '视频',
      fileName: fileName,
      settings: widget.prefs.onlineSubtitles,
    );
  }

  Future<void> _search() async {
    if (_searching) return;
    setState(() {
      _searching = true;
      _notice = null;
      _outcome = null;
    });
    final secrets = await _saveSources();
    final settings = widget.prefs.onlineSubtitles;
    final outcome = await _service.search(
      query: _buildQuery(),
      settings: settings,
      secrets: secrets,
    );
    if (!mounted) return;
    setState(() {
      _searching = false;
      _outcome = outcome;
      if (outcome.statuses.isEmpty) {
        _notice = '请先启用 OpenSubtitles 或填写 HTTPS 自定义字幕源';
        _noticeError = true;
      }
    });
  }

  Future<void> _mount(OnlineSubtitleResult result) async {
    if (_busyResultId != null) return;
    final files = widget.files;
    if (files == null) {
      setState(() {
        _notice = '当前无法保存字幕文件';
        _noticeError = true;
      });
      return;
    }
    setState(() {
      _busyResultId = result.id;
      _notice = null;
    });
    final secrets = await _saveSources();
    try {
      final bytes = await _service.download(
        result,
        settings: widget.prefs.onlineSubtitles,
        secrets: secrets,
      );
      final ext = result.format.toLowerCase();
      final name = result.fileName.trim().isNotEmpty
          ? result.fileName.trim()
          : '${result.title.trim().isEmpty ? 'subtitle' : result.title.trim()}.$ext';
      final stored = await storeDecodedSubtitleBytes(
        files,
        name: name,
        bytes: bytes,
        label: result.displayLabel,
        language: result.language.trim().isEmpty
            ? 'und'
            : result.language.trim(),
        mimeType: subtitleMimeTypeForName(name),
      );
      if (stored == null) {
        throw const OnlineSubtitleException('字幕文件无法解码');
      }
      await widget.session.mountSubtitle(
        path: stored.path,
        label: stored.label,
        language: stored.language,
        mimeType: stored.mimeType,
        timelineText: stored.text,
      );
      if (!mounted) return;
      setState(() {
        _busyResultId = null;
        _notice = '已挂载字幕：${result.displayLabel}';
        _noticeError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busyResultId = null;
        _notice = error is OnlineSubtitleException
            ? error.message
            : '字幕下载或保存失败';
        _noticeError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final query = _buildQuery();
    final outcome = _outcome;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(t.metrics.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PixelIcon(
                    t.icons.onlineSubtitles,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(child: Text('在线字幕搜索', style: t.type.label)),
                ],
              ),
              SizedBox(height: t.metrics.xs),
              Text(
                '只在点击搜索时联网；不发送 Cookie，不自动上传播放记录。',
                style: t.type.caption.copyWith(color: t.colors.muted),
              ),
              SizedBox(height: t.metrics.sm),
              Text(
                '《${query.title}》${query.season != null && query.episode != null ? ' · S${query.season}E${query.episode}' : ''}${query.year != null ? ' · ${query.year}' : ''}',
                style: t.type.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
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
                      key: ValueKey('video-online-lang-$code'),
                      icon: t.icons.subtitles,
                      label: label,
                      selected: _language == code,
                      onTap: () {
                        setState(() => _language = code);
                        widget.prefs.setOnlineSubtitles(
                          widget.prefs.onlineSubtitles.copyWith(
                            preferredLanguage: code,
                          ),
                        );
                      },
                    ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              PixelCheckbox(
                key: const ValueKey('video-online-enable-opensubtitles'),
                checked: _openSubtitlesEnabled,
                label: '启用 OpenSubtitles 官方接口',
                onChanged: (value) =>
                    setState(() => _openSubtitlesEnabled = value),
              ),
              SizedBox(height: t.metrics.xs),
              if (_loadingSecrets)
                Text(
                  '正在读取凭据…',
                  style: t.type.caption.copyWith(color: t.colors.muted),
                )
              else ...[
                PixelTextField(
                  controller: _apiKey,
                  hint: 'OpenSubtitles API Key（保存在保险库）',
                  obscure: true,
                ),
                SizedBox(height: t.metrics.xs),
                PixelTextField(
                  controller: _apiToken,
                  hint: 'OpenSubtitles 登录 Token（可选）',
                  obscure: true,
                ),
              ],
              SizedBox(height: t.metrics.sm),
              Text(
                '自定义 HTTPS JSON 源',
                style: t.type.caption.copyWith(color: t.colors.label),
              ),
              SizedBox(height: t.metrics.xs),
              PixelTextField(controller: _customName, hint: '来源名称（可选）'),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _customUrl,
                hint: 'https://example.com/subtitles.json',
                keyboardType: TextInputType.url,
              ),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _customToken,
                hint: '自定义源 Token（可选，保存在保险库）',
                obscure: true,
              ),
              SizedBox(height: t.metrics.md),
              PixelButton(
                key: const ValueKey('video-online-search'),
                label: _searching ? '搜索中…' : '搜索字幕',
                primary: true,
                expanded: true,
                onTap: _searching ? null : () => unawaited(_search()),
              ),
              if (_notice != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  _notice!,
                  key: const ValueKey('video-online-notice'),
                  style: t.type.caption.copyWith(
                    color: _noticeError ? t.colors.danger : t.colors.label,
                  ),
                ),
              ],
              if (outcome != null) ...[
                SizedBox(height: t.metrics.sm),
                for (final status in outcome.statuses)
                  Padding(
                    padding: EdgeInsets.only(bottom: t.metrics.xs),
                    child: Text(
                      status.state == OnlineSubtitleSourceState.failure
                          ? '${status.label}：${status.message}'
                          : '${status.label}：找到 ${status.count} 条',
                      style: t.type.caption.copyWith(
                        color: status.state == OnlineSubtitleSourceState.failure
                            ? t.colors.danger
                            : t.colors.label,
                      ),
                    ),
                  ),
                if (outcome.results.isEmpty)
                  Text(
                    '没有找到匹配字幕。',
                    style: t.type.caption.copyWith(color: t.colors.muted),
                  ),
                for (final result in outcome.results)
                  Container(
                    margin: EdgeInsets.only(bottom: t.metrics.xs),
                    padding: EdgeInsets.all(t.metrics.sm),
                    decoration: BoxDecoration(
                      color: t.colors.field,
                      borderRadius: t.metrics.chipRadius,
                      border: Border.all(
                        color: t.colors.frame,
                        width: t.metrics.border / 2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                result.displayLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: t.type.body,
                              ),
                              SizedBox(height: t.metrics.xs / 2),
                              Text(
                                '${result.sourceLabel}${result.downloads > 0 ? ' · ${result.downloads} 次下载' : ''}',
                                style: t.type.caption.copyWith(
                                  color: t.colors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: t.metrics.sm),
                        PixelButton(
                          key: ValueKey('video-online-result-${result.id}'),
                          label: _busyResultId == result.id ? '下载中' : '使用',
                          compact: true,
                          onTap: _busyResultId == null
                              ? () => unawaited(_mount(result))
                              : null,
                        ),
                      ],
                    ),
                  ),
              ],
              SizedBox(height: t.metrics.sm),
              Align(
                alignment: Alignment.centerRight,
                child: PixelButton(
                  key: const ValueKey('video-online-done'),
                  label: '关闭',
                  compact: true,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
