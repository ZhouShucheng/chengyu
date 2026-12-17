import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/notify/notify.dart';
import '../../capabilities/parse/parse_engine.dart';
import '../../capabilities/vault/vault.dart';
import '../../core/media/plan.dart';
import '../../ui/ui.dart';
import 'history_storage.dart';
import 'media_format.dart';
import 'media_result_card.dart';
import 'media_result_skeleton.dart';
import 'parse_history_page.dart';
import 'parse_session.dart';
import 'task_sink.dart';
import 'task.dart';
import 'task_runner.dart';
import 'tasks_page.dart';
import '../settings/media_settings.dart';

/// 解析页：先解析出作品信息，再由用户选择要下载的资源。
class MediaPage extends StatefulWidget {
  const MediaPage({super.key, this.settings, this.engine});

  /// 由 AppShell 注入，设置页与解析页共享同一份解析设置。
  final MediaSettingsStore? settings;

  /// 可注入解析引擎（测试 / 嵌入）；为空时使用设备本地 Dart 解析器。
  final ParseEngine? engine;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  final GlobalKey _resultKey = GlobalKey();
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  late final AppFiles _files;
  late final DownloadStorage _storage;
  late final ParseEngine _engine;
  late final ParseHistoryStore _parseHistory;
  late final MediaTaskStore _tasks;
  late final MediaSettingsStore _settings;
  late final bool _ownsSettings;
  late final ParseSession _session;

  final Set<int> _selected = {};
  bool _coverSelected = false;
  bool _submitted = false;
  MediaPlan? _lastPlan;
  int _lastUnfinished = 0;

  @override
  void initState() {
    super.initState();
    _files = createAppFiles();
    _storage = _files as DownloadStorage;
    _ownsSettings = widget.settings == null;
    _settings =
        widget.settings ??
        MediaSettingsStore(
          sink: JsonMediaSettingsSink(_files),
          vault: createCredentialVault(),
        );
    if (_ownsSettings) unawaited(_settings.init());
    _engine =
        widget.engine ??
        createParseEngine(hostProvider: () => _settings.settings.hostConfig());
    final history = createMediaHistorySinks(_files);
    _parseHistory = ParseHistoryStore(history.parse)..init();
    _tasks = MediaTaskStore(
      runner: DefaultMediaTaskRunner(files: _files, storage: _storage),
      history: history.media,
      sink: JsonMediaTaskSink(_files),
      storage: _storage,
      downloadFolder: () => _settings.settings.downloadFolder,
      notifier: createTaskNotifier(),
      concurrency: _settings.settings.downloadConcurrency,
    )..init();
    _settings.addListener(_onSettingsChanged);
    _session = ParseSession(engine: _engine, history: _parseHistory)
      ..addListener(_onSessionChanged);
    _tasks.addListener(_onStoreChanged);
    _lastUnfinished = _tasks.unfinishedCount;
    // 输入框默认不获取焦点，打开页面时不出现光标 / 键盘。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _inputFocus.unfocus();
    });
  }

  @override
  void dispose() {
    _session
      ..removeListener(_onSessionChanged)
      ..dispose();
    _tasks
      ..removeListener(_onStoreChanged)
      ..dispose();
    _parseHistory.dispose();
    _settings.removeListener(_onSettingsChanged);
    if (_ownsSettings) _settings.dispose();
    _input.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final plan = _session.plan;
    if (plan != null && !identical(plan, _lastPlan)) {
      _lastPlan = plan;
      _selected
        ..clear()
        ..addAll(defaultSelection(plan));
      _coverSelected = false;
      _submitted = false;
    }
    setState(() {});
  }

  void _onSettingsChanged() {
    _tasks.setConcurrency(_settings.settings.downloadConcurrency);
  }

  void _onStoreChanged() {
    // 任务进度会高频通知；解析页只需要在未完成任务数变化时刷新角标，
    // 避免每 1% 都重建整个结果列表（多图时会明显卡顿）。
    final unfinished = _tasks.unfinishedCount;
    if (unfinished == _lastUnfinished) return;
    _lastUnfinished = unfinished;
    if (mounted) setState(() {});
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text == null || text.isEmpty || !mounted) return;
      _input.text = text;
      setState(() {});
    } catch (_) {
      // 剪贴板不可用时让用户手动粘贴
    }
  }

  void _parse() {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _inputFocus.unfocus();
    _lastPlan = null;
    _selected.clear();
    _coverSelected = false;
    _submitted = false;
    final settings = _settings.settings;
    unawaited(
      _session.parse(
        text,
        options: ParseOptions(
          maxHeight: settings.maxHeight,
          fileNameTemplate: settings.hasCustomTemplates
              ? settings.templates()
              : null,
        ),
      ),
    );
  }

  void _download() {
    final plan = _session.plan;
    if (plan == null) return;
    if (_selected.isEmpty && !_coverSelected) return;
    _tasks.submit(plan, _selected, cover: _coverSelected);
    setState(() => _submitted = true);
  }

  void _downloadCover() {
    final plan = _session.plan;
    if (plan == null || coverAssetFor(plan) == null) return;
    _tasks.submit(plan, const <int>{}, cover: true);
    showPixelToast(context, '封面已加入下载任务', anchorKey: _resultKey);
  }

  void _toggle(int index, bool value) {
    setState(() {
      if (value) {
        _selected.add(index);
      } else {
        _selected.remove(index);
      }
      _submitted = false;
    });
  }

  void _selectAllImages(List<MediaAsset> images, bool selected) {
    setState(() {
      for (final image in images) {
        if (image.downloadUrl == null) continue;
        if (selected) {
          _selected.add(image.index);
        } else {
          _selected.remove(image.index);
        }
      }
      _submitted = false;
    });
  }

  /// 顶部「全选 / 全不选」：控制所有可下载项，含封面。
  void _toggleAll(MediaPlan plan, bool selected, bool audioExtraction) {
    final assets = selectableAssets(plan, audioExtraction: audioExtraction);
    setState(() {
      _selected.clear();
      if (selected) {
        _selected.addAll(assets.map((asset) => asset.index));
        _coverSelected = coverAssetFor(plan) != null;
      } else {
        _coverSelected = false;
      }
      _submitted = false;
    });
  }

  void _openTasks() {
    Navigator.of(context)
        .push(pixelRoute<void>(context, (_) => TasksPage(store: _tasks)));
  }

  Future<void> _openHistory() async {
    final input = await Navigator.of(context).push<String>(
      pixelRoute<String>(
        context,
        (_) => ParseHistoryPage(store: _parseHistory),
      ),
    );
    if (input == null || !mounted) return;
    _input.text = input;
    _parse();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    _tasks.notificationColor = t.colors.accent.toARGB32();
    return ListView(
      padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '粘贴抖音、快手、B站、百度或微博分享链接，解析后要下载的视频、图片或音频',
                style: t.type.caption,
              ),
            ),
            SizedBox(width: t.metrics.sm),
            PixelIconButton(
              icon: t.icons.downloading,
              label: '下载任务',
              badge: _tasks.unfinishedCount,
              onTap: _openTasks,
            ),
            SizedBox(width: t.metrics.sm),
            PixelIconButton(
              icon: t.icons.history,
              label: '解析历史',
              onTap: _openHistory,
            ),
          ],
        ),
        SizedBox(height: t.metrics.lg + 2),
        PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('分享链接', style: t.type.label),
              SizedBox(height: t.metrics.sm),
              PixelTextField(
                controller: _input,
                focusNode: _inputFocus,
                minLines: 3,
                maxLines: 3,
                verticalAlignTop: true,
                keyboardType: TextInputType.url,
                hint: 'https://v.douyin.com/…',
                onSubmitted: (_) => _parse(),
              ),
              SizedBox(height: t.metrics.md),
              Row(
                children: [
                  Expanded(
                    child: PixelButton(
                      label: _session.phase == ParsePhase.parsing
                          ? '解析中…'
                          : '解析',
                      primary: true,
                      expanded: true,
                      motionId: 'parse.submit',
                      onTap: _session.phase == ParsePhase.parsing
                          ? null
                          : _parse,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  if (_session.phase == ParsePhase.parsing)
                    PixelButton(label: '取消', onTap: _session.cancel)
                  else
                    PixelButton(label: '粘贴', onTap: _paste),
                ],
              ),
            ],
          ),
        ),
        if (_session.phase == ParsePhase.parsing) ...[
          SizedBox(height: t.metrics.lg),
          MotionReplay(
            event: MotionEvent.contentSwap,
            trigger: _session.phase,
            playOnMount: true,
            child: const MediaResultSkeleton(
              key: ValueKey('media-result-skeleton'),
            ),
          ),
        ],
        if (_session.phase == ParsePhase.failed) ...[
          SizedBox(height: t.metrics.lg),
          PixelMessageCard(
            kind: PixelMessageKind.danger,
            title: '解析失败',
            message: _session.failure?.message ?? '未知错误',
            detail: _session.failure?.hint,
            action: PixelButton(label: '重新解析', onTap: _parse),
          ),
        ],
        if (_session.plan != null) ...[
          SizedBox(height: t.metrics.lg),
          MotionReplay(
            event: MotionEvent.contentSwap,
            clipOperation: MotionOperation.parseResult,
            trigger: _session.plan,
            playOnMount: true,
            child: KeyedSubtree(
              key: _resultKey,
              child: MediaResultCard(
                plan: _session.plan!,
                coverInfo: _session.coverInfo,
                audioExtraction: _tasks.runner.supportsAudioExtraction,
                selected: _selected,
                coverSelected: _coverSelected,
                submitted: _submitted,
                onToggle: _toggle,
                onCoverChanged: (value) => setState(() {
                  _coverSelected = value;
                  _submitted = false;
                }),
                onSelectAllImages: _selectAllImages,
                onToggleAll: (value) => _toggleAll(
                  _session.plan!,
                  value,
                  _tasks.runner.supportsAudioExtraction,
                ),
                onDownload: _download,
                onOpenTasks: _openTasks,
                onDownloadCover: (_) => _downloadCover(),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
