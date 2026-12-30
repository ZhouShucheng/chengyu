import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/clip/clip.dart';
import 'package:chengyu_app/capabilities/download/download_types.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/merge/merge.dart';
import 'package:chengyu_app/core/media/clip.dart';
import 'package:chengyu_app/core/media/failure.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/task_runner.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('只下载选中的资源，保存到下载并清理副本', () async {
    final files = _FakeFiles();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 2});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(2));
    expect(downloader.requests.first.headers['referer'], 'https://b.com/');
    expect(task.completedIndices, {0, 2});
    expect(task.files, ['Download/video.mp4', 'Download/image.jpg']);
    expect(files.deleted, hasLength(2));
    expect(task.progress, 1);
    expect(task.warnings, isEmpty);
    expect(task.playables, isEmpty);
  });

  test('发布时记录单个成品的可访问位置', () async {
    final files = _PlayableFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(task.files, ['Download/video.mp4']);
    expect(task.playables, hasLength(1));
    final playable = task.playables.single;
    expect(playable.kind, MediaPlayableKind.video);
    expect(playable.name, 'video.mp4');
    expect(playable.location.kind, DownloadLocationKind.file);
    expect(playable.location.value, '/downloads/video.mp4');
    expect(task.savedFiles, 1);
    expect(task.downloadedFileCount, 1);
  });

  test('文件夹发布时按顺序记录视频 / 音频 / 图片位置', () async {
    final files = _PlayableFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 1, 2});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(task.files, hasLength(1));
    expect(task.files.single, startsWith('Download/'));
    expect(task.playables.map((item) => item.kind), [
      MediaPlayableKind.video,
      MediaPlayableKind.audio,
      MediaPlayableKind.image,
    ]);
    expect(task.playables.map((item) => item.name), [
      'video.mp4',
      'audio.m4a',
      'image.jpg',
    ]);
    expect(task.playables.map((item) => item.location.value), [
      '/downloads/固定样本/video.mp4',
      '/downloads/固定样本/audio.m4a',
      '/downloads/固定样本/image.jpg',
    ]);
    expect(task.files, hasLength(1));
    expect(task.savedFiles, 3);
    expect(task.downloadedFileCount, 3);
  });

  test('平台不支持抽轨时跳过并提示', () async {
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: _FakeMerger(supported: false),
    );
    final task = _task(selected: {0, 3});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(1));
    expect(task.warnings.single, contains('当前平台不支持'));
  });

  test('抽轨音频从已选视频中提取', () async {
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: _FakeFiles(),
      merger: merger,
    );
    final task = _task(selected: {0, 3});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(merger.extracts, hasLength(1));
    expect(task.files, ['Download/video.mp4', 'Download/audio.m4a']);
    expect(task.completedIndices, {0, 3});
  });

  test('未选视频时临时下载源视频再抽轨，不保存视频', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = _task(selected: {3});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(1));
    expect(downloader.requests.single.url, 'https://cdn/video.mp4');
    expect(merger.extracts, hasLength(1));
    expect(task.files, ['Download/audio.m4a']);
    expect(task.completedIndices, {3});
  });

  test('只选视频时 DASH 自动下载音频并合流，视频带声音且不额外保存音频', () async {
    final merger = _FakeMerger();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 't-dash-video-only',
      plan: _mergePlan(),
      selectedIndices: {0},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(2));
    expect(downloader.requests.last.url, 'https://cdn/audio.m4s');
    expect(merger.merges, hasLength(1));
    expect(task.files, ['Download/video.mp4']);
    expect(task.completedIndices, {0});
    expect(task.warnings, isEmpty);
  });

  test('恢复抽轨任务时若视频已完成，会临时重取源视频并只补保存音频', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = _task(selected: {0, 3});
    task.completedIndices.add(0);

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/video.mp4',
    ]);
    expect(merger.extracts, hasLength(1));
    expect(task.files, ['Download/audio.m4a']);
    expect(task.completedIndices, {0, 3});
  });

  test('DASH 视频和音频都选时视频合流，音频作为额外文件单独保存', () async {
    final merger = _FakeMerger();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 't2',
      plan: _mergePlan(),
      selectedIndices: {0, 1},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(2));
    expect(merger.merges, hasLength(1));
    expect(task.files, ['Download/video.mp4', 'Download/audio.m4a']);
    expect(task.completedIndices, {0, 1});
  });

  test('只选音频时 DASH 直接保存独立音频', () async {
    final merger = _FakeMerger();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 't-audio-only',
      plan: _mergePlan(),
      selectedIndices: {1},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(1));
    expect(downloader.requests.single.url, 'https://cdn/audio.m4s');
    expect(merger.merges, isEmpty);
    expect(task.files, ['Download/audio.m4a']);
    expect(task.completedIndices, {1});
  });

  test('DASH 合流完成前进度不会提前到 100%', () async {
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 't-progress',
      plan: _mergePlan(),
      selectedIndices: {0, 1},
      createdAt: DateTime.now(),
    );
    var mergeAtProgress = -1.0;
    merger.onMerge = () => mergeAtProgress = task.progress;
    final updates = <double>[];
    await runner.run(
      task,
      cancel: task.cancel,
      onUpdate: () => updates.add(task.progress),
    );

    expect(merger.merges, hasLength(1));
    expect(mergeAtProgress, lessThan(1));
    expect(updates.last, 1);
    // 下载完成（进度到合流前）不应出现 100%。
    expect(updates.where((value) => value >= 1), hasLength(1));
  });

  test('合流失败时保留两条独立流并记警告', () async {
    final merger = _FakeMerger(failMerge: true);
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 't3',
      plan: _mergePlan(),
      selectedIndices: {0, 1},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(merger.merges, isEmpty);
    expect(task.files, hasLength(2));
    expect(task.warnings.single, contains('合流失败'));
    expect(task.completedIndices, {0, 1});
  });

  test('封面作为独立资源下载', () async {
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0}, cover: true);

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(2));
    expect(downloader.requests.last.url, 'https://i0.hdslb.com/cover.jpg');
    expect(task.coverCompleted, isTrue);
    expect(task.files.last, 'Download/固定样本_封面.jpg');
  });

  test('只选封面也能单独下载', () async {
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: _FakeMerger(),
    );
    final task = _task(selected: {}, cover: true);

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(1));
    expect(downloader.requests.single.url, 'https://i0.hdslb.com/cover.jpg');
    expect(task.files, ['Download/固定样本_封面.jpg']);
    expect(task.coverCompleted, isTrue);
  });

  test('保存失败时保留应用目录副本并记警告', () async {
    final files = _FakeFiles()..failSave = true;
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(task.files, ['/base/.tbx-t1/0-video.mp4']);
    expect(files.deleted, isEmpty);
    expect(task.warnings.single, contains('保存文件失败'));
  });

  test('暂停时保留分块、不做清理', () async {
    final downloader = _FakeDownloader()..pauseOnCall = true;
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0});

    await expectLater(
      runner.run(task, cancel: task.cancel, onUpdate: () {}),
      throwsA(
        isA<CanceledException>().having(
          (error) => error.paused,
          'paused',
          isTrue,
        ),
      ),
    );
    expect(downloader.cleanups, 0);
  });

  test('暂停后继续复用已完成文件并从断点续传，进度不回到 0', () async {
    final files = _FakeFiles();
    final downloader = _ResumeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = MediaTask(
      id: 't-resume',
      plan: _mergePlan(),
      selectedIndices: {0, 1},
      createdAt: DateTime.now(),
    );

    await expectLater(
      runner.run(task, cancel: task.cancel, onUpdate: () {}),
      throwsA(
        isA<CanceledException>().having(
          (error) => error.paused,
          'paused',
          isTrue,
        ),
      ),
    );
    final pausedProgress = task.progress;
    expect(pausedProgress, closeTo(0.35, 1e-9));
    expect(downloader.requestedUrls, [
      'https://cdn/video.m4s',
      'https://cdn/audio.m4s',
    ]);

    // 第一段视频已完成但真实大小 990 与平台预估 1000 不同。
    files.fileSizes['/base/.tbx-t-resume/0-video.mp4'] = 990;
    task.cancel = CancelToken();
    final resumeProgress = <double>[];
    await runner.run(
      task,
      cancel: task.cancel,
      onUpdate: () => resumeProgress.add(task.progress),
    );

    expect(downloader.requestedUrls, [
      'https://cdn/video.m4s',
      'https://cdn/audio.m4s',
      'https://cdn/audio.m4s',
    ], reason: '继续时应复用已完成的视频，只补下音频断点');
    expect(resumeProgress.every((value) => value >= pausedProgress), isTrue);
    expect(resumeProgress, contains(greaterThan(pausedProgress)));
    expect(task.progress, 1);
    expect(task.files, hasLength(2));
  });

  test('取消时清理未完成的分块与任务目录', () async {
    final downloader = _FakeDownloader()..cancelOnCall = true;
    final files = _FakeFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0});

    await expectLater(
      runner.run(task, cancel: task.cancel, onUpdate: () {}),
      throwsA(
        isA<CanceledException>().having(
          (error) => error.paused,
          'paused',
          isFalse,
        ),
      ),
    );
    expect(downloader.cleanups, 1);
    expect(files.deletedDirs, contains('/base/.tbx-${task.id}'));
  });

  test('超过 2 个下载项时放进下载目录里的同名文件夹', () async {
    final files = _FakeFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 1, 2});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(files.folders, hasLength(1));
    expect(files.folders['固定样本']?.keys.toList(), [
      'video.mp4',
      'audio.m4a',
      'image.jpg',
    ]);
    expect(task.files, ['Download/chengyu/固定样本']);
    expect(task.savedFiles, 3);
    expect(task.downloadedFileCount, 3);
    expect(task.completedIndices, {0, 1, 2});
  });

  test('2 个下载项仍单独保存，不建同名文件夹', () async {
    final files = _FakeFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 2});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(files.folders, isEmpty);
    expect(task.files, hasLength(2));
  });

  test('封面计入下载项：视频 + 音频 + 封面会放进同名文件夹', () async {
    final files = _FakeFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 3}, cover: true);

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(files.folders, hasLength(1));
    expect(files.folders['固定样本']?.keys.toList(), [
      'video.mp4',
      'audio.m4a',
      '固定样本_封面.jpg',
    ]);
    expect(task.files, ['Download/chengyu/固定样本']);
    expect(task.coverCompleted, isTrue);
    expect(task.completedIndices, {0, 3});
  });

  test('配置下载目录后直接在下载目录的隐藏任务子目录工作并改名发布', () async {
    final files = _DirectFiles();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = MediaTask(
      id: 't1',
      plan: _plan(),
      selectedIndices: {0},
      createdAt: DateTime.now(),
      downloadFolder: '我的视频',
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(files.prepared, ['我的视频']);
    expect(
      downloader.requests.single.targetPath,
      startsWith('/public/我的视频/.tbx-t1/'),
    );
    expect(files.published.single.folder, '我的视频');
    expect(files.published.single.name, 'video.mp4');
    expect(task.files, ['Download/我的视频/video.mp4']);
    expect(files.deletedDirs, contains('/public/我的视频/.tbx-t1'));
  });

  test('假 iOS 存储：下载在 App Documents 工作区并发布到「文件」App 路径', () async {
    final files = FakeIosFiles();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = MediaTask(
      id: 't-ios',
      plan: _plan(),
      selectedIndices: {0},
      createdAt: DateTime.now(),
      downloadFolder: '我的视频',
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(files.preparedFolders, ['我的视频']);
    expect(
      downloader.requests.single.targetPath,
      '/documents/我的视频/.tbx-t-ios/0-video.mp4',
    );
    expect(files.published.single.folder, '我的视频');
    expect(task.files, ['「文件」App/我的视频/video.mp4']);
    expect(task.files.single.contains('Download/'), isFalse);
    expect(task.warnings, isEmpty);
  });

  test('Web 样式存储没有可用工作区时任务明确失败', () async {
    final files = _NoWorkspaceFiles();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0});

    await expectLater(
      runner.run(task, cancel: task.cancel, onUpdate: () {}),
      throwsA(
        isA<MediaFailure>().having(
          (error) => error.code,
          'code',
          'DOWNLOAD_FAILED',
        ),
      ),
    );
  });

  test('同名文件夹内重复文件名自动追加序号', () async {
    final files = _FakeFiles();
    final downloader = _FakeDownloader();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: _FakeMerger(),
    );
    final task = MediaTask(
      id: 't-dup-images',
      plan: _duplicateImagePlan(),
      selectedIndices: const {0, 1, 2},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests, hasLength(3));
    expect(files.folders['重复图片']?.keys.toList(), [
      'picture.jpg',
      'picture_2.jpg',
      'picture_3.jpg',
    ]);
    expect(task.files, ['Download/chengyu/重复图片']);
    expect(task.savedFiles, 3);
    expect(task.downloadedFileCount, 3);
    expect(task.completedIndices, {0, 1, 2});
  });

  test('保存同名文件夹失败时退回逐个文件保存', () async {
    final files = _FakeFiles()..failFolder = true;
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: _FakeMerger(),
    );
    final task = _task(selected: {0, 1, 2});

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(task.files, hasLength(3));
    expect(task.warnings.single, contains('保存到同名文件夹失败'));
  });

  test('片段任务直接通过本地代理裁剪，不下载完整视频', () async {
    final files = _FakeFiles();
    final downloader = _FakeDownloader();
    final merger = _FakeMerger()
      ..onTrim = ((_, output) => files.fileSizes[output] = 420);
    final proxy = _FakeClipProxy();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: merger,
      clipProxy: proxy,
    );
    final task = MediaTask(
      id: 'clip-1',
      plan: _plan(),
      selectedIndices: const {0},
      createdAt: DateTime.now(),
      clip: const MediaClip(startMs: 1000, endMs: 5000),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(proxy.sources.single.url, 'https://cdn/video.mp4');
    expect(downloader.requests, isEmpty);
    final trim = merger.trims.single;
    expect(trim.input, proxy.sessionUri.toString());
    expect(trim.startMs, 1000);
    expect(trim.endMs, 5000);
    expect(task.files, ['Download/video_片段_0m01s-0m05s.mp4']);
    expect(task.completedIndices, {0});
    expect(task.progress, 1);
    expect(proxy.closed, 1);
  });

  test('本地代理不可用时回退为完整下载后裁剪并提示', () async {
    final files = _FakeFiles();
    final downloader = _FakeDownloader();
    final proxy = _FakeClipProxy(failOpen: true);
    final merger = _FakeMerger()
      ..onTrim = ((_, output) => files.fileSizes[output] = 500);
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: files,
      merger: merger,
      clipProxy: proxy,
    );
    final task = MediaTask(
      id: 'clip-fallback',
      plan: _plan(),
      selectedIndices: const {0},
      createdAt: DateTime.now(),
      clip: const MediaClip(startMs: 1000, endMs: 5000),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(proxy.sources, hasLength(1));
    expect(downloader.requests, hasLength(1));
    final rawPath = downloader.requests.single.targetPath;
    expect(rawPath, endsWith('0-video.mp4.full'));
    expect(merger.trims.single.input, rawPath);
    expect(merger.trims.single.startMs, 1000);
    expect(files.deleted, contains(rawPath));
    expect(task.files, ['Download/video_片段_0m01s-0m05s.mp4']);
    expect(task.warnings.any((item) => item.contains('完整下载后裁剪')), isTrue);
  });

  test('DASH 视频、音频与抽轨使用同一片段范围', () async {
    final files = _FakeFiles();
    final merger = _FakeMerger()
      ..onTrim = ((_, output) => files.fileSizes[output] = 500);
    final proxy = _FakeClipProxy();
    final runner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: files,
      merger: merger,
      clipProxy: proxy,
    );
    const clip = MediaClip(startMs: 1000, endMs: 3000);
    final dashTask = MediaTask(
      id: 'clip-dash',
      plan: _mergePlan(),
      selectedIndices: const {0, 1},
      createdAt: DateTime.now(),
      clip: clip,
    );
    await runner.run(dashTask, cancel: dashTask.cancel, onUpdate: () {});
    expect(proxy.sources.map((item) => item.url), [
      'https://cdn/video.m4s',
      'https://cdn/audio.m4s',
    ]);
    expect(merger.trims, hasLength(2));
    expect(merger.trims.every((item) => item.startMs == 1000), isTrue);
    expect(merger.trims.every((item) => item.endMs == 3000), isTrue);
    expect(merger.merges, hasLength(1));
    expect(dashTask.files, [
      'Download/video_片段_0m01s-0m03s.mp4',
      'Download/audio_片段_0m01s-0m03s.m4a',
    ]);

    final extractFiles = _FakeFiles();
    final extractMerger = _FakeMerger()
      ..onTrim = ((_, output) => extractFiles.fileSizes[output] = 500);
    final extractProxy = _FakeClipProxy();
    final extractRunner = DefaultMediaTaskRunner(
      downloader: _FakeDownloader(),
      files: extractFiles,
      merger: extractMerger,
      clipProxy: extractProxy,
    );
    final extractTask = MediaTask(
      id: 'clip-extract',
      plan: _plan(),
      selectedIndices: const {0, 3},
      createdAt: DateTime.now(),
      clip: clip,
    );
    await extractRunner.run(
      extractTask,
      cancel: extractTask.cancel,
      onUpdate: () {},
    );
    expect(extractProxy.sources, hasLength(1));
    expect(extractMerger.trims, hasLength(1));
    expect(extractMerger.extracts, hasLength(1));
    expect(extractTask.files, [
      'Download/video_片段_0m01s-0m03s.mp4',
      'Download/audio_片段_0m01s-0m03s.m4a',
    ]);
  });

  test('多画质抽轨跟随卡片选中的视频档位', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'multi-extract',
      plan: _multiExtractPlan(),
      selectedIndices: const {1, 3},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v720.mp4',
    ]);
    expect(merger.extractInputs.single, contains('1-v720.mp4'));
    expect(task.files, ['Download/v720.mp4', 'Download/audio.m4a']);
    expect(task.completedIndices, {1, 3});
  });

  test('仅音频抽轨时用最高档视频临时下载并从其提取', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'audio-only-extract',
      plan: _multiExtractPlan(),
      selectedIndices: const {3},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v1080.mp4',
    ]);
    expect(merger.extractInputs.single, contains('0-v1080.mp4'));
    expect(task.files, ['Download/audio.m4a']);
    expect(task.completedIndices, {3});
  });

  test('未勾选音频时 DASH 合流仍使用音频格式选择器所选音轨', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'multi-dash-video-only',
      plan: _multiDashPlan(),
      selectedIndices: const {1},
      videoVariantIndex: 1,
      audioVariantIndex: 3,
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v720.m4s',
      'https://cdn/a192.m4s',
    ]);
    expect(merger.mergeInputs.single.video, contains('1-v720.mp4'));
    expect(merger.mergeInputs.single.audio, contains('3-a192.m4a'));
    expect(task.files, ['Download/v720.mp4']);
    expect(task.completedIndices, {1});
    expect(task.warnings, isEmpty);
  });

  test('旧任务未记录音频选择时 DASH 合流取最高码率音轨', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'multi-dash-legacy',
      plan: _multiDashPlan(),
      selectedIndices: const {1},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v720.m4s',
      'https://cdn/a192.m4s',
    ]);
    expect(merger.mergeInputs.single.audio, contains('3-a192.m4a'));
    expect(task.files, ['Download/v720.mp4']);
    expect(task.completedIndices, {1});
  });

  test('DASH 多音轨用选中的音轨合流并同时保存音频', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'multi-dash',
      plan: _multiDashPlan(),
      selectedIndices: const {1, 3},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v720.m4s',
      'https://cdn/a192.m4s',
    ]);
    expect(merger.mergeInputs.single.video, contains('1-v720.mp4'));
    expect(merger.mergeInputs.single.audio, contains('3-a192.m4a'));
    expect(task.files, ['Download/v720.mp4', 'Download/a192.m4a']);
    expect(task.completedIndices, {1, 3});
  });

  test('未勾选视频时抽轨按视频画质选择器所选档位临时下载', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'audio-only-extract-preferred',
      plan: _multiExtractPlan(),
      selectedIndices: const {3},
      videoVariantIndex: 1,
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/v720.mp4',
    ]);
    expect(merger.extractInputs.single, contains('1-v720.mp4'));
    expect(task.files, ['Download/audio.m4a']);
    expect(task.completedIndices, {3});
  });

  test('DASH 仅音频时直接保存选中的音频格式，不触发合流', () async {
    final downloader = _FakeDownloader();
    final merger = _FakeMerger();
    final runner = DefaultMediaTaskRunner(
      downloader: downloader,
      files: _FakeFiles(),
      merger: merger,
    );
    final task = MediaTask(
      id: 'multi-dash-audio-only',
      plan: _multiDashPlan(),
      selectedIndices: const {3},
      createdAt: DateTime.now(),
    );

    await runner.run(task, cancel: task.cancel, onUpdate: () {});

    expect(downloader.requests.map((request) => request.url), [
      'https://cdn/a192.m4s',
    ]);
    expect(merger.merges, isEmpty);
    expect(task.files, ['Download/a192.m4a']);
    expect(task.completedIndices, {3});
  });
}

MediaPlan _multiExtractPlan() => const MediaPlan(
  platform: 'douyin',
  kind: MediaPlanKind.video,
  title: '多画质抽轨',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: 'v1080.mp4',
      url: 'https://cdn/v1080.mp4',
      width: 1080,
      height: 1920,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'v720.mp4',
      url: 'https://cdn/v720.mp4',
      width: 720,
      height: 1280,
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.video,
      label: '540p',
      fileName: 'v540.mp4',
      url: 'https://cdn/v540.mp4',
      width: 540,
      height: 960,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.audio,
      label: '音频（AAC_抽轨）',
      fileName: 'audio.m4a',
      extractFromIndex: 0,
    ),
  ],
);

MediaPlan _multiDashPlan() => const MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '多音轨 DASH',
  format: 'dash',
  requiresMerge: true,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1920×1080',
      fileName: 'v1080.mp4',
      url: 'https://cdn/v1080.m4s',
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.video,
      label: '1280×720',
      fileName: 'v720.mp4',
      url: 'https://cdn/v720.m4s',
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'a64.m4a',
      url: 'https://cdn/a64.m4s',
      codec: 'aac',
      bitrate: 64000,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'a192.m4a',
      url: 'https://cdn/a192.m4s',
      codec: 'aac',
      bitrate: 192000,
    ),
  ],
);

MediaPlan _duplicateImagePlan() => const MediaPlan(
  platform: 'douyin',
  kind: MediaPlanKind.images,
  title: '重复图片',
  format: 'image',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.image,
      label: '1080×1920',
      fileName: 'picture.jpg',
      url: 'https://cdn/image1.jpg',
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.image,
      label: '1080×1920',
      fileName: 'picture.jpg',
      url: 'https://cdn/image2.jpg',
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.image,
      label: '1080×1920',
      fileName: 'picture.jpg',
      url: 'https://cdn/image3.jpg',
    ),
  ],
);

MediaTask _task({required Set<int> selected, bool cover = false}) {
  return MediaTask(
    id: 't1',
    plan: _plan(),
    selectedIndices: selected,
    selectedCover: cover,
    createdAt: DateTime.now(),
  );
}

MediaPlan _plan() => const MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '固定样本',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  cover: 'https://i0.hdslb.com/cover.jpg',
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'video.mp4',
      url: 'https://cdn/video.mp4',
      headers: {'referer': 'https://b.com/'},
      size: 1000,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'audio.m4a',
      url: 'https://cdn/audio.m4a',
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.image,
      label: '图片 1',
      fileName: 'image.jpg',
      url: 'https://cdn/image.jpg',
      headers: {'referer': 'https://b.com/'},
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.audio,
      label: '音频（AAC_抽轨）',
      fileName: 'audio.m4a',
      extractFromIndex: 0,
    ),
  ],
);

MediaPlan _mergePlan() => const MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '合流样本',
  format: 'dash',
  requiresMerge: true,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: 'video.mp4',
      url: 'https://cdn/video.m4s',
      size: 1000,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'audio.m4a',
      url: 'https://cdn/audio.m4s',
      size: 200,
    ),
  ],
);

class _ResumeDownloader implements Downloader {
  final List<String> requestedUrls = [];
  int _calls = 0;

  @override
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    requestedUrls.add(request.url);
    final call = _calls++;
    if (call == 0) {
      onProgress?.call(500, 1000);
      onProgress?.call(1000, 1000);
      return DownloadResult(path: request.targetPath, bytes: 990);
    }
    if (call == 1) {
      onProgress?.call(400, 1000);
      cancel?.pause();
      throw const DownloadCanceled(paused: true);
    }
    if (call == 2) onProgress?.call(700, 1000);
    onProgress?.call(1000, 1000);
    return DownloadResult(path: request.targetPath, bytes: 200);
  }

  @override
  Future<void> cleanup(String targetPath) async {}
}

class _FakeDownloader implements Downloader {
  final List<DownloadRequest> requests = [];
  bool pauseOnCall = false;
  bool cancelOnCall = false;
  int cleanups = 0;

  @override
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    requests.add(request);
    if (pauseOnCall) {
      cancel?.pause();
      throw const DownloadCanceled(paused: true);
    }
    if (cancelOnCall) {
      cancel?.cancel();
      throw const DownloadCanceled();
    }
    onProgress?.call(600, 1000);
    onProgress?.call(1000, 1000);
    return DownloadResult(path: request.targetPath, bytes: 1000);
  }

  @override
  Future<void> cleanup(String targetPath) async => cleanups += 1;
}

class _FakeMerger implements MediaMerger {
  _FakeMerger({this.supported = true, this.failMerge = false});

  @override
  final bool supported;
  final bool failMerge;
  final List<String> extracts = [];
  final List<String> extractInputs = [];
  final List<String> merges = [];
  final List<({String video, String audio})> mergeInputs = [];
  void Function()? onMerge;
  void Function(String input, String output)? onTrim;

  @override
  Future<void> decryptCenc({
    required String video,
    required String output,
    required String keyHex,
    String? audio,
  }) async {
    if (failMerge) throw const MergeFailure('FFMPEG_FAILED', 'boom');
  }

  @override
  Future<void> extractAudio({
    required String video,
    required String output,
  }) async {
    extractInputs.add(video);
    extracts.add(output);
  }

  @override
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  }) async {
    onMerge?.call();
    if (failMerge) throw const MergeFailure('FFMPEG_FAILED', 'boom');
    mergeInputs.add((video: video, audio: audio));
    merges.add(output);
  }

  final List<({String input, String output, int startMs, int endMs})> trims =
      [];
  bool failTrim = false;

  @override
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  }) async {
    if (failTrim) throw const MergeFailure('FFMPEG_FAILED', 'trim boom');
    trims.add((input: input, output: output, startMs: startMs, endMs: endMs));
    onTrim?.call(input, output);
  }

  @override
  Future<String> version() async => 'ffmpeg version test';
}

class _FakeClipProxy implements ClipRangeProxy {
  _FakeClipProxy({this.failOpen = false});

  final bool failOpen;
  final List<ClipSource> sources = [];
  final Uri sessionUri = Uri.parse(
    'http://127.0.0.1:43000/clip/fake-token/input.mp4',
  );
  int closed = 0;

  @override
  bool get supported => true;

  @override
  Future<ClipProxySession> open({
    required ClipSource source,
    required CancelToken cancel,
    required void Function(int bytes) onBytes,
  }) async {
    sources.add(source);
    if (failOpen) throw const ClipProxyUnsupported('不支持 Range');
    onBytes(100);
    return ClipProxySession(
      url: sessionUri,
      totalBytes: 1000,
      close: () async => closed += 1,
    );
  }
}

class _FakeFiles implements AppFiles, DownloadStorage, FolderDownloadStorage {
  bool failSave = false;
  bool failFolder = false;
  final Map<String, int> fileSizes = {};
  final List<String> deleted = [];
  final List<String> deletedDirs = [];
  final Map<String, Map<String, String>> zips = {};
  final Map<String, Map<String, String>> folders = {};

  @override
  Future<String> supportDir() async => '/base';

  @override
  Future<String> downloadsDir() async => '/base';

  @override
  Future<String?> readText(String path) async => null;

  @override
  Future<void> writeText(String path, String content) async {}

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async {
    if (failSave) throw StateError('磁盘已满');
    return 'Download/$fileName';
  }

  @override
  bool get supportsFolderPicker => true;

  @override
  String displayPath(String folder) {
    final normalized = normalizeDownloadFolder(folder);
    return normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
  }

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<String?> prepareWorkspace(String folder) async => '/base';

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async {
    if (failSave) throw StateError('磁盘已满');
    return 'Download/$fileName';
  }

  @override
  Future<void> cleanupTaskWork(String folder, String taskId) async {}

  @override
  Future<void> cleanupOrphans(String folder, Set<String> keepIds) async {}

  @override
  Future<int?> fileSize(String path) async => fileSizes[path];

  @override
  Future<void> deleteFile(String path) async => deleted.add(path);

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async => deletedDirs.add(path);

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {
    zips[zipPath] = Map.of(entries);
  }

  @override
  Future<String?> publishFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  }) async {
    if (failFolder) throw StateError('保存文件夹失败');
    final normalized = normalizeDownloadFolder(folder);
    final prefix = normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
    folders[folderName] = {for (final file in files) file.fileName: file.path};
    return '$prefix$folderName';
  }
}

class _PlayableFiles extends _FakeFiles implements PlayableDownloadStorage {
  @override
  Future<SavedDownload> publishPlayable(
    String sourcePath,
    String fileName,
    String folder,
  ) async {
    if (failSave) throw StateError('磁盘已满');
    return SavedDownload(
      displayPath: 'Download/$fileName',
      files: [
        SavedDownloadFile(
          fileName: fileName,
          location: DownloadLocation.file('/downloads/$fileName'),
        ),
      ],
    );
  }

  @override
  Future<SavedDownload?> publishPlayableFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  }) async {
    if (failFolder) throw StateError('保存文件夹失败');
    final normalized = normalizeDownloadFolder(folder);
    final prefix = normalized.isEmpty ? 'Download/' : 'Download/$normalized/';
    folders[folderName] = {for (final file in files) file.fileName: file.path};
    return SavedDownload(
      displayPath: '$prefix$folderName',
      files: [
        for (final file in files)
          SavedDownloadFile(
            fileName: file.fileName,
            location: DownloadLocation.file(
              '/downloads/$folderName/${file.fileName}',
            ),
          ),
      ],
    );
  }
}

class _DirectFiles extends _FakeFiles {
  final List<String> prepared = [];
  final List<({String source, String name, String folder})> published = [];

  @override
  Future<String?> prepareWorkspace(String folder) async {
    prepared.add(folder);
    return '/public/$folder';
  }

  @override
  Future<String> publish(
    String sourcePath,
    String fileName,
    String folder,
  ) async {
    published.add((source: sourcePath, name: fileName, folder: folder));
    return 'Download/$folder/$fileName';
  }
}

class _NoWorkspaceFiles extends _FakeFiles {
  @override
  Future<String?> prepareWorkspace(String folder) async => null;
}
