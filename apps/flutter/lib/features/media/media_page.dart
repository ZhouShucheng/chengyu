import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/notify/notify.dart';
import '../../capabilities/parse/parse_engine.dart';
import '../../capabilities/vault/vault.dart';
import '../../core/media/failure.dart';
import '../../core/media/plan.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_panel.dart';
import 'media_format.dart';
import 'media_result_card.dart';
import 'parse_history_page.dart';
import 'parse_session.dart';
import 'task_sink.dart';
import 'task.dart';
import 'task_runner.dart';
import 'tasks_page.dart';
import '../settings/media_settings.dart';

/// 解析页：先解析出作品信息，再由用户选择要下载的资源。
class MediaPage extends StatefulWidget {
  const MediaPage({super.key, this.settings});

  /// 由 AppShell 注入，设置页与解析页共享同一份解析设置。
  final MediaSettingsStore? settings;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  final _input = TextEditingController();
  final _inputFocus = FocusNode();
  late final AppFiles _files;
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
    _ownsSettings = widget.settings == null;
    _settings =
        widget.settings ??
        MediaSettingsStore(
          sink: JsonMediaSettingsSink(_files),
          vault: createCredentialVault(),
        );
    if (_ownsSettings) unawaited(_settings.init());
    _engine = createParseEngine(
      hostProvider: () => _settings.settings.hostConfig(),
    );
    _parseHistory = ParseHistoryStore(JsonParseHistorySink(_files))..init();
    _tasks = MediaTaskStore(
      runner: DefaultMediaTaskRunner(files: _files),
      history: JsonMediaHistorySink(_files),
      sink: JsonMediaTaskSink(_files),
      files: _files,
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
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => TasksPage(store: _tasks)));
  }

  Future<void> _openHistory() async {
    final input = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => ParseHistoryPage(store: _parseHistory),
      ),
    );
    if (input == null || !mounted) return;
    _input.text = input;
    _parse();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: t.metrics.pagePadding,
      children: [
        Row(
          children: [
            Text('解析', style: t.type.display),
            const Spacer(),
            _HeaderIcon(
              icon: Icons.downloading,
              label: '下载任务',
              count: _tasks.unfinishedCount,
              onTap: _openTasks,
            ),
            SizedBox(width: t.metrics.sm),
            _HeaderIcon(
              icon: Icons.history,
              label: '解析历史',
              onTap: _openHistory,
            ),
          ],
        ),
        SizedBox(height: t.metrics.sm),
        Text('先解析作品信息，再选择要下载的视频、图片或音频。', style: t.type.caption),
        SizedBox(height: t.metrics.lg + 2),
        PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('分享链接', style: t.type.label),
              SizedBox(height: t.metrics.sm),
              PixelWell(
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.md - 2,
                  vertical: t.metrics.xs,
                ),
                child: TextField(
                  controller: _input,
                  focusNode: _inputFocus,
                  autofocus: false,
                  minLines: 3,
                  maxLines: 3,
                  textAlignVertical: TextAlignVertical.top,
                  style: t.type.body,
                  cursorColor: t.colors.accent,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _parse(),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'https://v.douyin.com/…',
                    hintStyle: t.type.caption,
                  ),
                ),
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
              SizedBox(height: t.metrics.sm),
              Text('链接只用于本次解析；解析历史保存在本机，可随时清空。', style: t.type.caption),
            ],
          ),
        ),
        if (_session.phase == ParsePhase.failed) ...[
          SizedBox(height: t.metrics.lg),
          _FailureCard(failure: _session.failure, onRetry: _parse),
        ],
        if (_session.plan != null) ...[
          SizedBox(height: t.metrics.lg),
          MediaResultCard(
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
          ),
        ],
      ],
    );
  }
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.label,
    required this.onTap,
    this.count = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: t.metrics.buttonHeight,
              height: t.metrics.buttonHeight,
              decoration: BoxDecoration(
                color: t.colors.sunk,
                border: Border.all(
                  color: t.colors.frame,
                  width: t.metrics.border,
                ),
              ),
              child: Icon(icon, size: t.metrics.icon, color: t.colors.accent),
            ),
            if (count > 0)
              Positioned(
                right: -3,
                top: -3,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.xs,
                    vertical: t.metrics.xs / 4,
                  ),
                  decoration: BoxDecoration(
                    color: t.colors.accent,
                    border: Border.all(
                      color: t.colors.page,
                      width: t.metrics.border / 2,
                    ),
                  ),
                  child: Text(
                    '$count',
                    style: t.type.button.copyWith(
                      fontSize: t.type.micro.fontSize,
                      color: t.colors.page,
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

class _FailureCard extends StatelessWidget {
  const _FailureCard({required this.failure, required this.onRetry});

  final MediaFailure? failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPanel(
      bracket: t.colors.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.error_outline,
                size: t.metrics.icon,
                color: t.colors.danger,
              ),
              SizedBox(width: t.metrics.sm),
              Text('解析失败', style: t.type.heading),
            ],
          ),
          SizedBox(height: t.metrics.sm),
          Text(
            failure?.message ?? '未知错误',
            style: t.type.body.copyWith(color: t.colors.danger),
          ),
          if (failure?.hint != null) ...[
            SizedBox(height: t.metrics.xs),
            Text(failure!.hint!, style: t.type.caption),
          ],
          SizedBox(height: t.metrics.md),
          PixelButton(label: '重新解析', onTap: onRetry),
        ],
      ),
    );
  }
}
