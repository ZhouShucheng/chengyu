import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/notify/notify.dart';
import '../../core/media/cancel.dart';
import '../../core/media/clip.dart';
import '../../core/media/failure.dart';
import '../../core/media/plan.dart';
import 'media_format.dart';
import 'playable.dart';
import 'task_sink.dart';

enum TaskPhase { queued, downloading, paused, done, failed, canceled }

/// 一次下载任务。任务只下载用户选中的资源，不再触发解析。
class MediaTask {
  MediaTask({
    required this.id,
    required this.plan,
    required this.selectedIndices,
    required this.createdAt,
    this.selectedCover = false,
    this.downloadFolder = defaultDownloadFolder,
    this.clip,
    this.videoVariantIndex,
    this.audioVariantIndex,
  });

  factory MediaTask.fromJson(Map<String, dynamic> json) {
    final rawPlan = json['plan'];
    if (rawPlan is! Map) throw const FormatException('任务缺少 plan');
    final rawClip = json['clip'];
    MediaClip? clip;
    if (rawClip is Map) {
      try {
        clip = MediaClip.fromJson(rawClip.cast<String, dynamic>());
      } catch (_) {
        clip = null;
      }
    }
    final task = MediaTask(
      id: '${json['id']}',
      plan: MediaPlan.fromJson(rawPlan.cast<String, dynamic>()),
      selectedIndices: _intSet(json['selectedIndices']),
      selectedCover: json['selectedCover'] == true,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      downloadFolder: normalizeDownloadFolder(
        '${json['downloadFolder'] ?? defaultDownloadFolder}',
      ),
      clip: clip,
      videoVariantIndex: (json['videoVariantIndex'] as num?)?.toInt(),
      audioVariantIndex: (json['audioVariantIndex'] as num?)?.toInt(),
    );
    task.completedIndices.addAll(_intSet(json['completedIndices']));
    task.files.addAll(_stringList(json['files']));
    task.playables.addAll(mediaPlayablesFromJson(json['playables']));
    task.warnings.addAll(_stringList(json['warnings']));
    task.phase = TaskPhase.values.firstWhere(
      (value) => value.name == json['phase'],
      orElse: () => TaskPhase.paused,
    );
    task.progress = (json['progress'] as num?)?.toDouble() ?? 0;
    task.expectedFiles = (json['expectedFiles'] as num?)?.toInt() ?? 0;
    task.bytes = (json['bytes'] as num?)?.toInt() ?? 0;
    task.savedFiles = (json['savedFiles'] as num?)?.toInt() ?? 0;
    task.coverCompleted = json['coverCompleted'] == true;
    task.errorCode = json['errorCode'] as String?;
    task.errorMessage = json['errorMessage'] as String?;
    task.errorHint = json['errorHint'] as String?;
    final finished = json['finishedAt'];
    if (finished is String) task.finishedAt = DateTime.tryParse(finished);
    return task;
  }

  final String id;
  final MediaPlan plan;
  final Set<int> selectedIndices;
  final bool selectedCover;
  final DateTime createdAt;

  /// 本任务提交时的下载目录（存储内的相对文件夹名）；恢复任务沿用提交时的目录。
  final String downloadFolder;

  /// 只下载视频 / 音频的这个时间段；null 表示完整下载。
  final MediaClip? clip;

  /// 结果卡「视频画质 / 音频格式」当前选择的资源下标；对应下载项未勾选时，
  /// 仍用于 DASH 合流音轨与抽轨源视频的选择。
  final int? videoVariantIndex;
  final int? audioVariantIndex;

  final List<String> files = [];

  /// 已保存成品的位置与类型；完成后写入下载历史用于回放。
  final List<MediaPlayable> playables = [];

  /// 已完成的资源下标；暂停后恢复时跳过它们。
  final Set<int> completedIndices = {};

  CancelToken cancel = CancelToken();
  TaskPhase phase = TaskPhase.queued;
  double progress = 0;
  int expectedFiles = 0;
  int bytes = 0;

  /// 已发布成品数量（文件夹里的每个成品各算一个）。
  int savedFiles = 0;
  bool coverCompleted = false;
  String? errorCode;
  String? errorMessage;
  String? errorHint;
  DateTime? finishedAt;
  final List<String> warnings = [];

  bool get active =>
      phase == TaskPhase.queued || phase == TaskPhase.downloading;

  bool get finished =>
      phase == TaskPhase.done ||
      phase == TaskPhase.failed ||
      phase == TaskPhase.canceled;

  bool get paused => phase == TaskPhase.paused;

  String get displayTitle => plan.title.isNotEmpty ? plan.title : '未命名作品';

  /// 已下载文件数：一个视频 / 音频 / 图片各算一个文件。
  int get downloadedFileCount {
    if (savedFiles > 0) return savedFiles;
    if (playables.isNotEmpty) return playables.length;
    return files.length;
  }

  /// 只持久化未结束的任务；已完成 / 失败 / 取消由历史记录表达。
  bool get persisted => active || paused;

  Map<String, dynamic> toJson() => {
    'id': id,
    'plan': plan.toJson(),
    'selectedIndices': selectedIndices.toList()..sort(),
    'selectedCover': selectedCover,
    'createdAt': createdAt.toIso8601String(),
    'downloadFolder': downloadFolder,
    if (clip != null) 'clip': clip!.toJson(),
    if (videoVariantIndex != null) 'videoVariantIndex': videoVariantIndex,
    if (audioVariantIndex != null) 'audioVariantIndex': audioVariantIndex,
    'completedIndices': completedIndices.toList()..sort(),
    'files': files,
    if (playables.isNotEmpty)
      'playables': playables.map((item) => item.toJson()).toList(),
    'warnings': warnings,
    'phase': phase.name,
    'progress': progress,
    'expectedFiles': expectedFiles,
    'bytes': bytes,
    if (savedFiles > 0) 'savedFiles': savedFiles,
    'coverCompleted': coverCompleted,
    if (errorCode != null) 'errorCode': errorCode,
    if (errorMessage != null) 'errorMessage': errorMessage,
    if (errorHint != null) 'errorHint': errorHint,
    if (finishedAt != null) 'finishedAt': finishedAt!.toIso8601String(),
  };
}

Set<int> _intSet(Object? value) {
  if (value is! List) return {};
  return {
    for (final item in value)
      if (item is num) item.toInt(),
  };
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

/// 任务的执行者：生产实现走下载器，测试里换成假实现。
abstract interface class MediaTaskRunner {
  /// 是否能做抽轨 / 合流（Web 与未打包 ffmpeg 时为 false）。
  bool get supportsAudioExtraction;

  /// 是否支持视频 / 音频片段下载。
  bool get supportsClip;

  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  });
}

class MediaHistoryEntry {
  const MediaHistoryEntry({
    required this.title,
    required this.platform,
    required this.kind,
    required this.state,
    required this.createdAt,
    this.files = 0,
    this.bytes = 0,
    this.playables = const [],
    this.author,
    this.durationMs,
    this.cover,
    this.coverHeaders = const {},
  });

  final String title;
  final String platform;
  final String kind;
  final TaskPhase state;
  final DateTime createdAt;
  final int files;
  final int bytes;

  /// 已保存文件的位置；旧记录或当前平台不支持时为空。
  final List<MediaPlayable> playables;

  /// 解析结果卡头部的快照；旧记录没有这些字段。
  final String? author;
  final int? durationMs;
  final String? cover;
  final Map<String, String> coverHeaders;

  bool get canPlay => state == TaskPhase.done && playables.isNotEmpty;

  /// 已下载文件数：旧记录没有逐项位置时回退到保存的文件数。
  int get downloadedFileCount =>
      playables.isNotEmpty ? playables.length : files;

  Map<String, dynamic> toJson() => {
    'title': title,
    'platform': platform,
    'kind': kind,
    'state': state.name,
    'at': createdAt.toIso8601String(),
    'files': files,
    'bytes': bytes,
    if (playables.isNotEmpty)
      'playables': playables.map((item) => item.toJson()).toList(),
    if ((author ?? '').isNotEmpty) 'author': author,
    if (durationMs != null) 'durationMs': durationMs,
    if ((cover ?? '').isNotEmpty) 'cover': cover,
    if (coverHeaders.isNotEmpty) 'coverHeaders': coverHeaders,
  };

  factory MediaHistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['coverHeaders'];
    final author = json['author'];
    final cover = json['cover'];
    return MediaHistoryEntry(
      title: '${json['title'] ?? ''}',
      platform: '${json['platform'] ?? ''}',
      kind: '${json['kind'] ?? ''}',
      state: TaskPhase.values.firstWhere(
        (value) => value.name == json['state'],
        orElse: () => TaskPhase.done,
      ),
      createdAt: DateTime.tryParse('${json['at'] ?? ''}') ?? DateTime.now(),
      files: (json['files'] as num?)?.toInt() ?? 0,
      bytes: (json['bytes'] as num?)?.toInt() ?? 0,
      playables: mediaPlayablesFromJson(json['playables']),
      author: author is String && author.isNotEmpty ? author : null,
      durationMs: (json['durationMs'] as num?)?.toInt(),
      cover: cover is String && cover.isNotEmpty ? cover : null,
      coverHeaders: rawHeaders is Map
          ? {
              for (final entry in rawHeaders.entries)
                if (entry.key is String && entry.value is String)
                  entry.key as String: entry.value as String,
            }
          : const {},
    );
  }
}

abstract interface class MediaHistorySink {
  /// 按最新在前分页读取。
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  });

  Future<void> add(MediaHistoryEntry entry);
  Future<void> clear();
}

/// JSON 落盘：`<support>/media-history.json`，只记标题、平台、大小，不记分享链接。
///
/// 没有 SQLite 的平台与数据库不可用时继续用 JSON。
class JsonMediaHistorySink implements MediaHistorySink {
  JsonMediaHistorySink(this.files);

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/media-history.json';

  Future<List<MediaHistoryEntry>> _loadAll() async {
    try {
      final text = await files.readText(await _filePath());
      if (text == null || text.isEmpty) return [];
      final decoded = jsonDecode(text);
      final raw = decoded is Map ? decoded['entries'] : decoded;
      if (raw is! List) return [];
      return raw
          .whereType<Map>()
          .map(
            (item) => MediaHistoryEntry.fromJson(item.cast<String, dynamic>()),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll(List<MediaHistoryEntry> entries) async {
    try {
      await files.writeText(
        await _filePath(),
        jsonEncode({
          'version': 1,
          'entries': entries.map((entry) => entry.toJson()).toList(),
        }),
      );
    } catch (_) {
      // 历史写失败不影响当前任务
    }
  }

  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async {
    final all = await _loadAll();
    if (offset < 0 || limit <= 0 || offset >= all.length) return const [];
    final end = offset + limit < all.length ? offset + limit : all.length;
    return all.sublist(offset, end);
  }

  @override
  Future<void> add(MediaHistoryEntry entry) async {
    final all = await _loadAll();
    all.insert(0, entry);
    await _saveAll(all);
  }

  @override
  Future<void> clear() => _saveAll([]);
}

/// 并发固定为 1 的任务队列；支持暂停 / 恢复 / 取消、落盘与通知。
class MediaTaskStore extends ChangeNotifier {
  MediaTaskStore({
    required this.runner,
    required this.history,
    this.sink,
    this.storage,
    this.downloadFolder,
    this.notifier = const NoopTaskNotifier(),
    this.concurrency = 2,
  });

  /// 下载历史每页条数；列表底部「加载更多」继续取下一页。
  static const pageSize = 50;

  final MediaTaskRunner runner;
  final MediaHistorySink history;
  final MediaTaskSink? sink;
  final DownloadStorage? storage;

  /// 当前设置里的下载目录；只影响新提交的任务，已提交任务保持自己的目录。
  final String Function()? downloadFolder;
  final TaskNotifier notifier;
  final List<MediaTask> tasks = [];
  final List<MediaHistoryEntry> entries = [];

  /// 同时执行的下载任务数；由设置页调整，范围 1–4。
  int concurrency;

  /// 通知着色（ARGB）：由页面从主题强调色写入，下载过程中切换主题时生效。
  int? notificationColor;
  int _seq = 0;
  int _running = 0;
  bool _pumping = false;
  bool _disposed = false;
  bool _permissionRequested = false;
  bool _notifying = false;
  int _lastNotifiedPercent = -1;
  String _notificationTitle = '下载';
  bool _hasMoreHistory = false;
  bool _loadingMoreHistory = false;
  Timer? _persistTimer;

  int get unfinishedCount =>
      tasks.where((task) => task.active || task.paused).length;

  bool get hasMoreHistory => _hasMoreHistory;
  bool get loadingMoreHistory => _loadingMoreHistory;

  Future<void> init() async {
    final loadedHistory = await history.load(offset: 0, limit: pageSize + 1);
    final taskSink = sink;
    final loadedTasks = taskSink == null
        ? const <MediaTask>[]
        : await taskSink.load();
    if (_disposed) return;
    if (entries.isEmpty) {
      _hasMoreHistory = loadedHistory.length > pageSize;
      entries.addAll(loadedHistory.take(pageSize));
    }
    // 重启后把进行中的任务转成暂停：不静默续跑，等用户点「继续」。
    for (final task in loadedTasks) {
      if (!task.persisted) continue;
      if (task.active) task.phase = TaskPhase.paused;
      tasks.add(task);
    }
    await _cleanupOrphanDirs();
    _notify();
    if (taskSink != null) await taskSink.save(tasks);
  }

  MediaTask submit(
    MediaPlan plan,
    Set<int> selectedIndices, {
    bool cover = false,
    MediaClip? clip,
    int? videoVariantIndex,
    int? audioVariantIndex,
  }) {
    final now = DateTime.now();
    final task = MediaTask(
      id: '${now.millisecondsSinceEpoch}-${_seq++}',
      plan: plan,
      selectedIndices: Set.of(selectedIndices),
      selectedCover: cover,
      createdAt: now,
      downloadFolder: normalizeDownloadFolder(
        downloadFolder?.call() ?? defaultDownloadFolder,
      ),
      clip: clip,
      videoVariantIndex: videoVariantIndex,
      audioVariantIndex: audioVariantIndex,
    );
    tasks.insert(0, task);
    _notify();
    _persistSoon();
    unawaited(_pump());
    return task;
  }

  void pause(String id) {
    final task = _find(id);
    if (task == null || !task.active) return;
    if (task.phase == TaskPhase.queued) {
      task.phase = TaskPhase.paused;
      _persistSoon();
      _notify();
      unawaited(_syncNotification(force: true, task: task));
      return;
    }
    task.cancel.pause();
  }

  void resume(String id) {
    final task = _find(id);
    if (task == null || !task.paused) return;
    task.cancel = CancelToken();
    task.phase = TaskPhase.queued;
    _persistSoon();
    _notify();
    unawaited(_pump());
  }

  void cancel(String id) {
    final task = _find(id);
    if (task == null || task.finished) return;
    if (task.phase == TaskPhase.queued || task.phase == TaskPhase.paused) {
      task.phase = TaskPhase.canceled;
      task.finishedAt = DateTime.now();
      _record(task);
      _persistSoon();
      unawaited(_discardTaskFiles(task));
      _notify();
      unawaited(_syncNotification(force: true, task: task));
      return;
    }
    task.cancel.cancel();
  }

  void removeFinished() {
    tasks.removeWhere((task) => task.finished);
    _notify();
    _persistSoon();
  }

  void clearHistory() {
    entries.clear();
    _hasMoreHistory = false;
    _notify();
    unawaited(history.clear());
  }

  Future<void> loadMoreHistory() async {
    if (_disposed || _loadingMoreHistory || !_hasMoreHistory) return;
    _loadingMoreHistory = true;
    _notify();
    try {
      final loaded = await history.load(
        offset: entries.length,
        limit: pageSize + 1,
      );
      if (_disposed) return;
      _hasMoreHistory = loaded.length > pageSize;
      entries.addAll(loaded.take(pageSize));
    } catch (_) {
      // 保留已加载的历史，下次可以重试
    } finally {
      _loadingMoreHistory = false;
      _notify();
    }
  }

  /// 音乐页需要完整的下载历史来汇总全部音频；循环加载剩余分页。
  Future<void> loadAllHistory() async {
    while (!_disposed && _hasMoreHistory) {
      final before = entries.length;
      await loadMoreHistory();
      if (_disposed || entries.length == before) break;
    }
  }

  /// 打开系统「下载」；由任务页的按钮调用。
  Future<void> openDownloads() => notifier.openDownloads();

  MediaTask? _find(String id) {
    for (final task in tasks) {
      if (task.id == id) return task;
    }
    return null;
  }

  /// 调整同时下载的任务数；立即尝试启动排队任务。
  void setConcurrency(int value) {
    final next = value.clamp(1, 4);
    if (next == concurrency) return;
    concurrency = next;
    _notify();
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_pumping || _disposed) return;
    _pumping = true;
    try {
      while (!_disposed && _running < concurrency) {
        final task = _nextQueued();
        if (task == null) break;
        task.phase = TaskPhase.downloading;
        _running += 1;
        _notify();
        _persistSoon();
        unawaited(_runTask(task));
      }
    } finally {
      _pumping = false;
    }
  }

  Future<void> _runTask(MediaTask task) async {
    unawaited(_syncNotification(force: true));
    try {
      try {
        await runner.run(
          task,
          cancel: task.cancel,
          onUpdate: () {
            _notify();
            unawaited(_syncNotification());
          },
        );
        task.phase = task.cancel.isCanceled
            ? TaskPhase.canceled
            : TaskPhase.done;
      } on MediaFailure catch (failure) {
        if (failure.code == 'CANCELED') {
          task.phase = TaskPhase.canceled;
        } else {
          task.phase = TaskPhase.failed;
          task.errorCode = failure.code;
          task.errorMessage = failure.message;
          task.errorHint = failure.hint ?? hintFor(failure.code);
        }
      } on CanceledException catch (error) {
        task.phase = error.paused ? TaskPhase.paused : TaskPhase.canceled;
      } catch (error) {
        task.phase = TaskPhase.failed;
        task.errorCode = 'INTERNAL';
        task.errorMessage = '$error';
        task.errorHint = hintFor('INTERNAL');
      }
      if (task.phase == TaskPhase.done) task.progress = 1;
      if (task.phase != TaskPhase.paused) {
        task.finishedAt = DateTime.now();
        _record(task);
      }
    } finally {
      _running -= 1;
      if (task.phase == TaskPhase.canceled) {
        // runner 已经清过自己的临时文件；这里再兜底删除整个任务目录，
        // 防止取消时留下半截 .part / .tmp / 抽轨产物。
        await _discardTaskFiles(task);
      }
      if (!_disposed) {
        _persistSoon();
        _notify();
        unawaited(_syncNotification(force: true, task: task));
        unawaited(_pump());
      }
    }
  }

  /// 取消任务时删除它在下载存储里的全部临时文件。
  Future<void> _discardTaskFiles(MediaTask task) async {
    final downloadStorage = storage;
    if (downloadStorage == null) return;
    try {
      await downloadStorage.cleanupTaskWork(
        normalizeDownloadFolder(task.downloadFolder),
        task.id,
      );
    } catch (_) {
      // 清理失败时下次启动的孤儿清理会再处理
    }
  }

  /// 一条聚合通知：单任务显示标题与百分比，多任务显示数量和平均进度。
  Future<void> _syncNotification({bool force = false, MediaTask? task}) async {
    if (_disposed) return;
    final active = tasks.where((item) => item.active).toList(growable: false);
    if (active.isEmpty) {
      if (!_notifying) return;
      _notifying = false;
      _lastNotifiedPercent = -1;
      final title = task?.displayTitle ?? _notificationTitle;
      final text = switch (task?.phase) {
        TaskPhase.done =>
          '已完成 · ${task!.files.length} 个文件 · ${formatTaskBytes(task.bytes)}',
        TaskPhase.paused => '已暂停',
        TaskPhase.canceled => '已取消',
        TaskPhase.failed => '失败：${task?.errorMessage ?? '未知错误'}',
        _ => '已结束',
      };
      await notifier.finish(
        title: title,
        text: text,
        ok: task?.phase == TaskPhase.done,
        color: notificationColor,
      );
      return;
    }

    final total = active.fold<double>(0, (sum, item) => sum + item.progress);
    final progress = (total / active.length).clamp(0.0, 1.0);
    final percent = (progress * 100).floor().clamp(0, 100);
    if (!force && percent == _lastNotifiedPercent) return;
    if (!force && percent != 100 && percent - _lastNotifiedPercent < 2) return;
    _lastNotifiedPercent = percent;

    final title = active.length == 1
        ? active.first.displayTitle
        : '正在下载 ${active.length} 个任务';
    final text = active.length == 1
        ? '正在下载 $percent%'
        : '${active.length} 个任务 · $percent%';
    _notificationTitle = title;

    if (!_notifying) {
      if (!_permissionRequested) {
        _permissionRequested = true;
        await notifier.requestPermission();
      }
      _notifying = true;
      await notifier.start(
        title: title,
        text: text,
        progress: progress,
        color: notificationColor,
      );
      return;
    }
    await notifier.update(
      title: title,
      text: text,
      progress: progress,
      color: notificationColor,
    );
  }

  MediaTask? _nextQueued() {
    for (var index = tasks.length - 1; index >= 0; index -= 1) {
      if (tasks[index].phase == TaskPhase.queued) return tasks[index];
    }
    return null;
  }

  void _record(MediaTask task) {
    if (_disposed || task.phase == TaskPhase.paused) return;
    final plan = task.plan;
    final headers = imageHeadersFor(plan);
    final entry = MediaHistoryEntry(
      title: plan.title.isNotEmpty ? plan.title : task.displayTitle,
      platform: plan.platform,
      kind: plan.kind.name,
      state: task.phase,
      createdAt: task.createdAt,
      files: task.downloadedFileCount,
      bytes: task.bytes,
      playables: List.unmodifiable(task.playables),
      author: plan.author,
      durationMs: plan.durationMs,
      cover: plan.cover,
      coverHeaders: headers.isEmpty ? const {} : Map.unmodifiable(headers),
    );
    entries.insert(0, entry);
    unawaited(history.add(entry));
  }

  Future<void> _cleanupOrphanDirs() async {
    final downloadStorage = storage;
    if (downloadStorage == null) return;
    final keep = {for (final task in tasks) task.id};
    final folders = <String>{
      normalizeDownloadFolder(downloadFolder?.call() ?? defaultDownloadFolder),
      defaultDownloadFolder,
      for (final task in tasks) normalizeDownloadFolder(task.downloadFolder),
    };
    for (final folder in folders) {
      try {
        await downloadStorage.cleanupOrphans(folder, keep);
      } catch (_) {
        // 单个目录清理失败不影响任务恢复
      }
    }
  }

  void _persistSoon() {
    if (sink == null || _disposed) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 400), _persistNow);
  }

  void _persistNow() {
    final taskSink = sink;
    if (taskSink == null || _disposed) return;
    unawaited(taskSink.save(List<MediaTask>.unmodifiable(tasks)));
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _persistTimer?.cancel();
    _persistTimer = null;
    super.dispose();
  }
}

/// 与界面无关的字节格式，避免 `task.dart` 依赖展示层。
String formatTaskBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
