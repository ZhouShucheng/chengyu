import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/download/browser_download.dart';
import '../../capabilities/download/download_types.dart';
import '../../capabilities/files/app_files.dart';
import '../../capabilities/notify/notify.dart';
import '../../capabilities/parse/parse_engine.dart';
import '../../capabilities/playback/playback.dart';
import '../../capabilities/player_system/player_system.dart';
import '../../capabilities/vault/vault.dart';
import '../../core/media/plan.dart';
import '../../ui/ui.dart';
import '../music/session/music_session.dart';
import '../video/session/video_progress_store.dart';
import 'history_storage.dart';
import 'media_clip_dialog.dart';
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
  const MediaPage({
    super.key,
    this.settings,
    this.engine,
    this.browserDownloader,
    this.playback,
    this.playerSystem,
    this.progressStore,
    this.tasks,
    this.musicSession,
    this.onVideoPlaybackStarted,
  });

  /// 由 AppShell 注入，设置页与解析页共享同一份解析设置。
  final MediaSettingsStore? settings;

  /// 可注入解析引擎（测试 / 嵌入）；为空时使用设备本地 Dart 解析器。
  final ParseEngine? engine;

  /// 可注入浏览器直接下载能力（Web / 测试）；原生平台默认无操作。
  final BrowserDownloader? browserDownloader;

  /// 视频播放公共能力；由 AppShell 注入后与本地视频库共享。
  final PlaybackEngine? playback;
  final PlayerSystem? playerSystem;
  final VideoProgressStore? progressStore;

  /// 下载任务存储与音乐会话；由 AppShell 注入后与音乐页共享。
  final MediaTaskStore? tasks;
  final MusicPlaybackSession? musicSession;

  /// 视频开始播放时通知外部（暂停全局音乐会话）。
  final VoidCallback? onVideoPlaybackStarted;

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
  late final bool _ownsTasks;
  late final MediaSettingsStore _settings;
  late final bool _ownsSettings;
  late final ParseSession _session;
  late final BrowserDownloader _browserDownloader;

  final Set<int> _selected = {};
  int? _videoVariantIndex;
  int? _audioVariantIndex;
  bool _coverSelected = false;
  bool _submitted = false;
  bool _browserBusy = false;
  CancelToken? _browserCancel;
  MediaPlan? _lastPlan;
  int _lastUnfinished = 0;

  bool get _browserMode => _browserDownloader.supported;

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
    _browserDownloader = widget.browserDownloader ?? createBrowserDownloader();
    final history = createMediaHistorySinks(_files);
    _parseHistory = ParseHistoryStore(history.parse)..init();
    _ownsTasks = widget.tasks == null;
    _tasks =
        widget.tasks ??
        (MediaTaskStore(
          runner: DefaultMediaTaskRunner(files: _files, storage: _storage),
          history: history.media,
          sink: JsonMediaTaskSink(_files),
          storage: _storage,
          downloadFolder: () => _settings.settings.downloadFolder,
          notifier: createTaskNotifier(),
          concurrency: _settings.settings.downloadConcurrency,
        )..init());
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
    _browserCancel?.cancel();
    _session
      ..removeListener(_onSessionChanged)
      ..dispose();
    _tasks.removeListener(_onStoreChanged);
    if (_ownsTasks) _tasks.dispose();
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
      _videoVariantIndex = defaultVideoIndex(
        plan,
        maxHeight: _settings.settings.maxHeight,
      );
      _audioVariantIndex = defaultAudioIndex(
        plan,
        audioExtraction: _tasks.runner.supportsAudioExtraction,
      );
      _selected
        ..clear()
        ..addAll(
          defaultSelection(plan, maxHeight: _settings.settings.maxHeight),
        );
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
    _videoVariantIndex = null;
    _audioVariantIndex = null;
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
    if (_browserMode) {
      unawaited(_downloadInBrowser());
      return;
    }
    _tasks.submit(
      plan,
      _selected,
      cover: _coverSelected,
      videoVariantIndex: _videoVariantIndex,
      audioVariantIndex: _audioVariantIndex,
    );
    setState(() => _submitted = true);
  }

  Future<void> _openClip() async {
    final plan = _session.plan;
    if (plan == null || _browserMode || !_tasks.runner.supportsClip) return;
    final media =
        selectableAssets(
              plan,
              audioExtraction: _tasks.runner.supportsAudioExtraction,
            )
            .where(
              (asset) =>
                  (asset.role == MediaAssetRole.video ||
                      asset.role == MediaAssetRole.audio) &&
                  _selected.contains(asset.index),
            )
            .toList(growable: false);
    if (media.isEmpty) return;
    final clip = await showMediaClipDialog(
      context,
      durationMs: plan.durationMs,
      media: media,
    );
    if (clip == null || !mounted || !identical(_session.plan, plan)) return;
    _tasks.submit(
      plan,
      _selected,
      cover: _coverSelected,
      clip: clip,
      videoVariantIndex: _videoVariantIndex,
      audioVariantIndex: _audioVariantIndex,
    );
    setState(() => _submitted = true);
  }

  void _downloadCover() {
    final plan = _session.plan;
    if (plan == null || coverAssetFor(plan) == null) return;
    if (_browserMode) {
      final cover = coverAssetFor(plan);
      if (cover != null) {
        unawaited(_downloadCoverInBrowser(plan, cover));
      }
      return;
    }
    _tasks.submit(
      plan,
      const <int>{},
      cover: true,
      videoVariantIndex: _videoVariantIndex,
      audioVariantIndex: _audioVariantIndex,
    );
    showPixelToast(context, '封面已加入下载任务', anchorKey: _resultKey);
  }

  Future<void> _downloadInBrowser() async {
    final plan = _session.plan;
    if (plan == null || _browserBusy) return;
    final assets = <MediaAsset>[
      for (final asset in plan.assets)
        if (_selected.contains(asset.index) && asset.downloadUrl != null) asset,
    ];
    if (_coverSelected) {
      final cover = coverAssetFor(plan);
      if (cover != null) assets.add(cover);
    }
    if (assets.isEmpty) return;
    final selectable = selectableAssets(
      plan,
      audioExtraction: _tasks.runner.supportsAudioExtraction,
    );
    final allSelected =
        selectable.isNotEmpty &&
        _selected.length == selectable.length &&
        !_coverSelected;
    await _runBrowserDownload(plan, assets, allSelected: allSelected);
  }

  Future<void> _downloadCoverInBrowser(MediaPlan plan, MediaAsset cover) async {
    if (_browserBusy) return;
    await _runBrowserDownload(plan, [cover], allSelected: false);
  }

  Future<void> _runBrowserDownload(
    MediaPlan plan,
    List<MediaAsset> assets, {
    required bool allSelected,
  }) async {
    if (assets.isEmpty) return;
    final cancel = CancelToken();
    setState(() {
      _browserBusy = true;
      _browserCancel = cancel;
    });
    var saved = 0;
    var opened = 0;
    try {
      final zipImages =
          assets.length > 1 &&
          assets.every(
            (asset) =>
                asset.role == MediaAssetRole.image && asset.fetchUrl != null,
          );
      if (zipImages) {
        final base = bundleFolderBase(plan);
        final name = '$base${allSelected ? '' : '_选中'}.zip';
        await _browserDownloader.saveZip(
          fileName: name,
          items: [
            for (final asset in assets)
              BrowserZipItem(
                fileName: asset.fileName,
                fetchUrl: asset.fetchUrl,
                openUrl: asset.url,
                size: asset.size,
              ),
          ],
          cancel: cancel,
        );
        saved += assets.length;
      } else {
        for (final asset in assets) {
          if (cancel.isCanceled) throw const CanceledException();
          final outcome = await _browserDownloader.saveOrOpen(
            fileName: asset.fileName,
            fetchUrl: asset.fetchUrl,
            openUrl: asset.url,
            size: asset.size,
            cancel: cancel,
          );
          switch (outcome) {
            case BrowserSaveOutcome.saved:
              saved += 1;
            case BrowserSaveOutcome.opened:
              opened += 1;
          }
        }
      }
      if (!mounted) return;
      final message = switch ((saved, opened)) {
        (final s, 0) => '已保存 $s 个文件',
        (0, final o) => '已打开 $o 个链接',
        (final s, final o) => '已保存 $s 个文件，已打开 $o 个链接',
      };
      showPixelToast(context, message, anchorKey: _resultKey);
    } on DownloadFailure catch (failure) {
      if (!mounted) return;
      showPixelToast(context, failure.message, anchorKey: _resultKey);
    } on CanceledException {
      if (!mounted) return;
      showPixelToast(context, '已取消下载', anchorKey: _resultKey);
    } catch (_) {
      if (!mounted) return;
      showPixelToast(context, '保存失败，请稍后重试', anchorKey: _resultKey);
    } finally {
      if (mounted) {
        setState(() {
          if (identical(_browserCancel, cancel)) _browserCancel = null;
          _browserBusy = false;
        });
      }
    }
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

  void _selectVideo(MediaPlan plan, int videoIndex) {
    setState(() {
      final checked = selectedVideoAsset(plan, _selected) != null;
      for (final asset in videoVariants(plan)) {
        _selected.remove(asset.index);
      }
      _videoVariantIndex = videoIndex;
      if (checked) _selected.add(videoIndex);
      _submitted = false;
    });
  }

  void _selectAudio(MediaPlan plan, int audioIndex) {
    setState(() {
      final checked = selectedAudioAsset(plan, _selected) != null;
      for (final asset in audioVariants(plan)) {
        _selected.remove(asset.index);
      }
      _audioVariantIndex = audioIndex;
      if (checked) _selected.add(audioIndex);
      _submitted = false;
    });
  }

  void _openTasks() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => TasksPage(
          store: _tasks,
          playback: widget.playback,
          playerSystem: widget.playerSystem,
          progressStore: widget.progressStore,
          musicSession: widget.musicSession,
          onVideoPlaybackStarted: widget.onVideoPlaybackStarted,
        ),
      ),
    );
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
            if (!_browserMode) ...[
              SizedBox(width: t.metrics.sm),
              PixelIconButton(
                icon: t.icons.downloading,
                label: '下载任务',
                badge: _tasks.unfinishedCount,
                onTap: _openTasks,
              ),
            ],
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
          const MediaResultSkeleton(key: ValueKey('media-result-skeleton')),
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
          KeyedSubtree(
            key: _resultKey,
            child: MediaResultCard(
              plan: _session.plan!,
              coverInfo: _session.coverInfo,
              audioExtraction: _tasks.runner.supportsAudioExtraction,
              selected: _selected,
              videoVariantIndex: _videoVariantIndex,
              audioVariantIndex: _audioVariantIndex,
              coverSelected: _coverSelected,
              submitted: _submitted,
              onToggle: _toggle,
              onCoverChanged: (value) => setState(() {
                _coverSelected = value;
                _submitted = false;
              }),
              onSelectAllImages: _selectAllImages,
              onSelectVideo: (index) => _selectVideo(_session.plan!, index),
              onSelectAudio: (index) => _selectAudio(_session.plan!, index),
              onDownload: _download,
              onClip: _openClip,
              onOpenTasks: _openTasks,
              onDownloadCover: (_) => _downloadCover(),
              browserDownloads: _browserMode,
              clipSupported: !_browserMode && _tasks.runner.supportsClip,
              busy: _browserBusy,
            ),
          ),
        ],
      ],
    );
  }
}
