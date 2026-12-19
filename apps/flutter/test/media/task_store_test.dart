import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/core/media/clip.dart';
import 'package:chengyu_app/core/media/failure.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/task_sink.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('任务完成后写历史且进度收尾到 1', () async {
    final sink = _MemorySink();
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {
        task.files.add('/tmp/a.mp4');
        task.playables.add(
          const MediaPlayable(
            kind: MediaPlayableKind.video,
            name: 'a.mp4',
            location: DownloadLocation.file('/tmp/a.mp4'),
          ),
        );
        task.bytes = 100;
        update();
      }),
      history: sink,
    );
    await store.init();

    final task = store.submit(_plan('固定样本'), {0});
    await _wait(() => task.finished);

    expect(task.phase, TaskPhase.done);
    expect(task.progress, 1);
    expect(task.files, hasLength(1));
    expect(sink.entries, hasLength(1));
    expect(sink.entries.single.title, '固定样本');
    expect(sink.entries.single.state, TaskPhase.done);
    expect(sink.entries.single.bytes, 100);
    expect(sink.entries.single.canPlay, isTrue);
    expect(sink.entries.single.playables.single.name, 'a.mp4');
    store.dispose();
  });

  test('失败任务保留错误码、文案与提示', () async {
    final sink = _MemorySink();
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {
        throw const MediaFailure(
          code: 'RESOLVE_FAILED',
          message: '作品不存在',
          action: FailureAction.retry,
          retryable: true,
        );
      }),
      history: sink,
    );
    await store.init();

    final task = store.submit(_plan('失败样本'), {0});
    await _wait(() => task.finished);

    expect(task.phase, TaskPhase.failed);
    expect(task.errorCode, 'RESOLVE_FAILED');
    expect(task.errorMessage, '作品不存在');
    expect(task.errorHint, hintFor('RESOLVE_FAILED'));
    expect(sink.entries.single.state, TaskPhase.failed);
    store.dispose();
  });

  test('并发设为 1 时按提交顺序串行执行', () async {
    final order = <String>[];
    final runner = _FakeRunner((task, cancel, update) async {
      order.add(task.displayTitle);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    final store = MediaTaskStore(
      runner: runner,
      history: _MemorySink(),
      concurrency: 1,
    );
    await store.init();

    final first = store.submit(_plan('one'), {0});
    final second = store.submit(_plan('two'), {0});
    await _wait(() => first.finished && second.finished);

    expect(runner.maxActive, 1);
    expect(order, ['one', 'two']);
    expect(first.phase, TaskPhase.done);
    expect(second.phase, TaskPhase.done);
    store.dispose();
  });

  test('并发生效：默认 2 个任务同时下载', () async {
    final runner = _FakeRunner((task, cancel, update) async {
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
    final store = MediaTaskStore(runner: runner, history: _MemorySink());
    await store.init();

    final first = store.submit(_plan('one'), {0});
    final second = store.submit(_plan('two'), {0});
    final third = store.submit(_plan('three'), {0});
    await _wait(() => first.finished && second.finished && third.finished);

    expect(runner.maxActive, 2);
    expect(store.tasks.every((task) => task.phase == TaskPhase.done), isTrue);
    store.dispose();
  });

  test('暂停后可恢复，恢复时换新的停止标记', () async {
    var calls = 0;
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {
        calls += 1;
        if (calls == 1) {
          await cancel.whenStopped;
          throw CanceledException(paused: cancel.isPaused);
        }
      }),
      history: _MemorySink(),
    );
    await store.init();

    final task = store.submit(_plan('暂停样本'), {0});
    await _wait(() => task.phase == TaskPhase.downloading);
    store.pause(task.id);
    await _wait(() => task.phase == TaskPhase.paused);

    final oldToken = task.cancel;
    store.resume(task.id);
    await _wait(() => task.finished);

    expect(task.phase, TaskPhase.done);
    expect(identical(task.cancel, oldToken), isFalse);
    store.dispose();
  });

  test('取消在途任务', () async {
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {
        await cancel.whenStopped;
        throw CanceledException(paused: cancel.isPaused);
      }),
      history: _MemorySink(),
    );
    await store.init();

    final task = store.submit(_plan('取消样本'), {0});
    store.cancel(task.id);
    await _wait(() => task.finished);

    expect(task.phase, TaskPhase.canceled);
    store.dispose();
  });

  test('假 iOS 存储：启动清理孤儿工作区，取消暂停任务删除任务目录', () async {
    final storage = FakeIosFiles();
    final persisted = MediaTask.fromJson({
      ..._taskJson('暂停样本'),
      'phase': 'paused',
      'downloadFolder': '我的视频',
    });
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {}),
      history: _MemorySink(),
      sink: _MemoryTaskSink([persisted]),
      storage: storage,
      downloadFolder: () => '成屿',
    );
    await store.init();

    expect(
      storage.cleanedOrphans.map((entry) => entry.$1),
      containsAll(['成屿', '我的视频']),
    );
    expect(
      storage.cleanedOrphans.every((entry) => entry.$2.contains(persisted.id)),
      isTrue,
    );

    store.cancel(persisted.id);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(storage.cleanedTasks, contains(('我的视频', persisted.id)));
    expect(persisted.phase, TaskPhase.canceled);
    store.dispose();
  });

  test('重启后恢复未结束任务为暂停状态', () async {
    final persisted = MediaTask.fromJson({
      ..._taskJson('恢复样本'),
      'phase': 'downloading',
      'progress': 0.4,
    });
    final sink = _MemoryTaskSink([persisted]);
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {}),
      history: _MemorySink(),
      sink: sink,
    );
    await store.init();

    expect(store.tasks, hasLength(1));
    final restored = store.tasks.single;
    expect(restored.displayTitle, '恢复样本');
    expect(restored.phase, TaskPhase.paused);
    expect(restored.progress, 0.4);
    expect(restored.selectedIndices, {0});

    store.resume(restored.id);
    await _wait(() => restored.finished);
    expect(restored.phase, TaskPhase.done);
    store.dispose();
  });

  test('任务 JSON 往返保留选择、完成下标、封面标记与下载目录', () {
    final task =
        MediaTask(
            id: 't-1',
            plan: _plan('固定样本'),
            selectedIndices: {0},
            selectedCover: true,
            createdAt: DateTime.parse('2026-12-12T08:00:00.000'),
            downloadFolder: '我的视频',
            clip: const MediaClip(startMs: 1000, endMs: 5000),
            videoVariantIndex: 1,
            audioVariantIndex: 2,
          )
          ..completedIndices.add(0)
          ..files.add('Download/a.mp4')
          ..bytes = 42
          ..savedFiles = 1
          ..phase = TaskPhase.downloading
          ..progress = 0.5;
    final restored = MediaTask.fromJson(task.toJson());
    expect(restored.id, 't-1');
    expect(restored.selectedCover, isTrue);
    expect(restored.selectedIndices, {0});
    expect(restored.completedIndices, {0});
    expect(restored.files.single, 'Download/a.mp4');
    expect(restored.bytes, 42);
    expect(restored.savedFiles, 1);
    expect(restored.downloadedFileCount, 1);
    expect(restored.phase, TaskPhase.downloading);
    expect(restored.createdAt, task.createdAt);
    expect(restored.downloadFolder, '我的视频');
    expect(restored.clip?.startMs, 1000);
    expect(restored.clip?.endMs, 5000);
    expect(restored.videoVariantIndex, 1);
    expect(restored.audioVariantIndex, 2);
  });

  test('任务记录卡片当前选择的视频画质与音频格式', () async {
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {}),
      history: _MemorySink(),
    );
    await store.init();

    final task = store.submit(
      _plan('变体样本'),
      {0},
      videoVariantIndex: 1,
      audioVariantIndex: 2,
    );
    expect(task.videoVariantIndex, 1);
    expect(task.audioVariantIndex, 2);
    final restored = MediaTask.fromJson(task.toJson());
    expect(restored.videoVariantIndex, 1);
    expect(restored.audioVariantIndex, 2);
    await _wait(() => task.finished);
    store.dispose();
  });

  test('旧任务 JSON 没有画质 / 格式选择字段时保持为空', () {
    final restored = MediaTask.fromJson(_taskJson('旧任务'));
    expect(restored.videoVariantIndex, isNull);
    expect(restored.audioVariantIndex, isNull);
    expect(restored.playables, isEmpty);
  });

  test('任务 JSON 往返保留可回放位置', () {
    final task =
        MediaTask(
            id: 't-playable',
            plan: _plan('可回放'),
            selectedIndices: {0},
            createdAt: DateTime(2026, 12, 12, 8),
          )
          ..playables.add(
            const MediaPlayable(
              kind: MediaPlayableKind.image,
              name: '图.webp',
              location: DownloadLocation.contentUri(
                'content://media/external/file/9',
              ),
            ),
          );
    final restored = MediaTask.fromJson(task.toJson());
    expect(restored.playables, hasLength(1));
    expect(restored.playables.single.kind, MediaPlayableKind.image);
    expect(restored.playables.single.name, '图.webp');
    expect(
      restored.playables.single.location.kind,
      DownloadLocationKind.contentUri,
    );
    expect(
      restored.playables.single.location.value,
      'content://media/external/file/9',
    );
  });

  test('任务完成时把头部快照与实际文件数写入历史', () async {
    final sink = _MemorySink();
    final plan = const MediaPlan(
      platform: 'douyin',
      kind: MediaPlanKind.video,
      title: '示例视频',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      author: '示例作者',
      cover: 'https://p3.douyinpic.com/cover.jpg',
      durationMs: 15000,
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: '视频.mp4',
          url: 'https://cdn/video.mp4',
        ),
      ],
    );
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {
        task.files.add('Download/示例视频');
        task.playables.addAll(const [
          MediaPlayable(
            kind: MediaPlayableKind.video,
            name: '视频.mp4',
            location: DownloadLocation.file('/storage/Download/示例/视频.mp4'),
          ),
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '音频.m4a',
            location: DownloadLocation.file('/storage/Download/示例/音频.m4a'),
          ),
          MediaPlayable(
            kind: MediaPlayableKind.image,
            name: '封面.jpg',
            location: DownloadLocation.file('/storage/Download/示例/封面.jpg'),
          ),
        ]);
        task.savedFiles = 3;
        task.bytes = 2831155;
        update();
      }),
      history: sink,
    );
    await store.init();

    final task = store.submit(plan, {0});
    await _wait(() => task.finished);

    final entry = sink.entries.single;
    expect(entry.title, '示例视频');
    expect(entry.platform, 'douyin');
    expect(entry.kind, 'video');
    expect(entry.files, 3);
    expect(entry.downloadedFileCount, 3);
    expect(entry.bytes, 2831155);
    expect(entry.author, '示例作者');
    expect(entry.durationMs, 15000);
    expect(entry.cover, 'https://p3.douyinpic.com/cover.jpg');
    expect(entry.playables, hasLength(3));
    store.dispose();
  });

  test('新任务记录提交时的下载目录，已提交任务不随设置变化', () async {
    var folder = '成屿';
    final store = MediaTaskStore(
      runner: _FakeRunner((task, cancel, update) async {}),
      history: _MemorySink(),
      downloadFolder: () => folder,
    );
    final first = store.submit(_plan('第一个'), {0});
    folder = '我的视频/抖音';
    final second = store.submit(_plan('第二个'), {0});
    expect(first.downloadFolder, '成屿');
    expect(second.downloadFolder, '我的视频/抖音');
    store.dispose();
  });

  test('历史 JSON 往返不丢字段', () async {
    final files = _MemoryFiles();
    final sink = JsonMediaHistorySink(files);
    final entry = MediaHistoryEntry(
      title: '固定样本',
      platform: 'bilibili',
      kind: 'video',
      state: TaskPhase.done,
      createdAt: DateTime.parse('2026-12-12T08:00:00.000'),
      files: 2,
      bytes: 2048,
      author: '示例作者',
      durationMs: 15000,
      cover: 'https://i0.hdslb.com/cover.jpg',
      coverHeaders: const {'referer': 'https://www.bilibili.com/'},
      playables: const [
        MediaPlayable(
          kind: MediaPlayableKind.video,
          name: '固定样本.mp4',
          location: DownloadLocation.file('/storage/Download/固定样本.mp4'),
        ),
        MediaPlayable(
          kind: MediaPlayableKind.audio,
          name: '固定样本_音频.m4a',
          location: DownloadLocation.file('/storage/Download/固定样本_音频.m4a'),
        ),
      ],
    );
    await sink.add(entry);

    final loaded = await sink.load();
    expect(loaded, hasLength(1));
    expect(loaded.single.title, '固定样本');
    expect(loaded.single.platform, 'bilibili');
    expect(loaded.single.files, 2);
    expect(loaded.single.bytes, 2048);
    expect(loaded.single.createdAt, entry.createdAt);
    expect(loaded.single.author, '示例作者');
    expect(loaded.single.durationMs, 15000);
    expect(loaded.single.cover, 'https://i0.hdslb.com/cover.jpg');
    expect(loaded.single.coverHeaders, {
      'referer': 'https://www.bilibili.com/',
    });
    expect(loaded.single.downloadedFileCount, 2);
    expect(loaded.single.playables, hasLength(2));
    expect(loaded.single.playables.last.kind, MediaPlayableKind.audio);
    expect(
      loaded.single.playables.last.location.value,
      '/storage/Download/固定样本_音频.m4a',
    );
  });

  test('历史记录忽略损坏的可回放条目', () {
    final entry = MediaHistoryEntry.fromJson({
      'title': '损坏记录',
      'platform': 'bilibili',
      'kind': 'video',
      'state': 'done',
      'at': '2026-12-12T08:00:00.000',
      'files': 1,
      'bytes': 1,
      'playables': [
        {
          'kind': 'video',
          'name': 'ok.mp4',
          'location': {'kind': 'file', 'value': '/a.mp4'},
        },
        {
          'kind': 'unknown',
          'name': 'bad.mp4',
          'location': {'kind': 'file', 'value': '/b.mp4'},
        },
        {'kind': 'video', 'name': 'nolocation.mp4'},
        'not-a-map',
      ],
    });
    expect(entry.playables, hasLength(1));
    expect(entry.playables.single.name, 'ok.mp4');
    expect(entry.canPlay, isTrue);
    expect(entry.author, isNull);
    expect(entry.durationMs, isNull);
    expect(entry.cover, isNull);
    expect(entry.coverHeaders, isEmpty);
    final folderEntry = MediaHistoryEntry.fromJson({
      'title': '文件夹任务',
      'platform': 'douyin',
      'kind': 'images',
      'state': 'done',
      'at': '2026-12-12T08:00:00.000',
      'files': 1,
      'bytes': 300,
      'playables': [
        for (var index = 0; index < 12; index += 1)
          {
            'kind': 'image',
            'name': '图$index.jpg',
            'location': {'kind': 'file', 'value': '/图$index.jpg'},
          },
      ],
    });
    expect(folderEntry.files, 1);
    expect(folderEntry.downloadedFileCount, 12);
  });
}

MediaPlan _plan(String title) => MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: title,
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: const [],
  assets: const [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'video.mp4',
      url: 'https://cdn/video.mp4',
    ),
  ],
);

Map<String, dynamic> _taskJson(String title) => {
  'id': 'restored-1',
  'plan': _plan(title).toJson(),
  'selectedIndices': [0],
  'selectedCover': false,
  'createdAt': '2026-12-12T08:00:00.000',
};

class _MemoryTaskSink implements MediaTaskSink {
  _MemoryTaskSink([this.tasks = const []]);

  List<MediaTask> tasks;

  @override
  Future<List<MediaTask>> load() async => tasks;

  @override
  Future<void> save(List<MediaTask> value) async => tasks = [...value];
}

Future<void> _wait(bool Function() predicate) async {
  final deadline = DateTime.now().add(const Duration(seconds: 3));
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) fail('等待任务结束超时');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _FakeRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  _FakeRunner(this.body);

  final Future<void> Function(
    MediaTask task,
    CancelToken cancel,
    void Function() update,
  )
  body;

  int active = 0;
  int maxActive = 0;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {
    active += 1;
    if (active > maxActive) maxActive = active;
    try {
      await body(task, cancel, onUpdate);
    } finally {
      active -= 1;
    }
  }
}

class _MemorySink implements MediaHistorySink {
  List<MediaHistoryEntry> entries = [];

  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async {
    if (offset < 0 || limit <= 0 || offset >= entries.length) return const [];
    final end = offset + limit < entries.length
        ? offset + limit
        : entries.length;
    return entries.sublist(offset, end);
  }

  @override
  Future<void> add(MediaHistoryEntry entry) async => entries.insert(0, entry);

  @override
  Future<void> clear() async => entries = [];
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};
  final List<String> deletedDirs = [];

  @override
  Future<String> supportDir() async => '/tmp/chengyu-test';

  @override
  Future<String> downloadsDir() async => '/tmp/chengyu-test/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      'Download/$fileName';

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async => deletedDirs.add(path);

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async =>
      files[zipPath] = entries.keys.join(',');
}
