import '../../capabilities/clip/clip.dart';
import '../../capabilities/download/download.dart';
import '../../capabilities/download/download_types.dart';
import '../../capabilities/files/app_files.dart';
import '../../capabilities/merge/merge.dart';
import '../../core/media/clip.dart';
import '../../core/media/failure.dart';
import '../../core/media/plan.dart';
import 'media_format.dart';
import 'playable.dart';
import 'task.dart';

/// 生产实现：下载用户选中的资源，必要时抽轨 / 合流，完成后发布到平台的下载存储。
class DefaultMediaTaskRunner implements MediaTaskRunner {
  DefaultMediaTaskRunner({
    Downloader? downloader,
    AppFiles? files,
    DownloadStorage? storage,
    MediaMerger? merger,
    ClipRangeProxy? clipProxy,
  }) : _downloader = downloader ?? createDownloader(),
       _files = files ?? createAppFiles(),
       _storage = _resolveStorage(files, storage),
       _merger = merger ?? createMediaMerger(),
       _clipProxy = clipProxy ?? createClipRangeProxy();

  final Downloader _downloader;
  final AppFiles _files;
  final DownloadStorage _storage;
  final MediaMerger _merger;
  final ClipRangeProxy _clipProxy;

  static DownloadStorage _resolveStorage(
    AppFiles? files,
    DownloadStorage? storage,
  ) {
    if (storage != null) return storage;
    final resolved = files;
    if (resolved is DownloadStorage) return resolved as DownloadStorage;
    return createDownloadStorage();
  }

  @override
  bool get supportsAudioExtraction => _merger.supported;

  @override
  bool get supportsClip => _merger.supported && _clipProxy.supported;

  /// ffmpeg 合流 / 抽轨串行执行：下载可以并发，CPU 密集步骤不并发抢资源。
  static Future<void> _mergeTail = Future<void>.value();

  static Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _mergeTail.then((_) => action());
    _mergeTail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  static const _connections = 4;
  static const _chunkMinBytes = 4 * 1024 * 1024;
  static const _maxFileBytes = 512 * 1024 * 1024;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {
    var lastPercent = -1;
    void report() {
      final percent = (task.progress * 100).floor();
      if (percent == lastPercent) return;
      lastPercent = percent;
      onUpdate();
    }

    final videos = <MediaAsset>[];
    final images = <MediaAsset>[];
    final directAudios = <MediaAsset>[];
    final extractAudios = <MediaAsset>[];
    for (final asset in task.plan.assets) {
      if (!task.selectedIndices.contains(asset.index)) continue;
      if (task.completedIndices.contains(asset.index)) continue;
      if (asset.needsExtract) {
        if (_merger.supported) {
          extractAudios.add(asset);
        } else {
          _warnOnce(task, '「${asset.label}」需要音轨处理，当前平台不支持。');
        }
        continue;
      }
      if (asset.downloadUrl == null) {
        _warnOnce(task, '「${asset.label}」没有可用直链，已跳过。');
        continue;
      }
      switch (asset.role) {
        case MediaAssetRole.video:
          videos.add(asset);
        case MediaAssetRole.image:
          images.add(asset);
        case MediaAssetRole.audio:
          directAudios.add(asset);
      }
    }

    final videoIds = videos.map((asset) => asset.index).toSet();
    final extraSources = <MediaAsset>[];
    final extractSourceIndices = <int, int>{};
    for (final audio in extractAudios) {
      final sourceIndex = _extractionSourceIndex(task, audio);
      if (sourceIndex == null) {
        _warnOnce(task, '「${audio.label}」缺少视频来源，已跳过。');
        continue;
      }
      final source = _assetAt(task.plan, sourceIndex);
      if (source == null) {
        _warnOnce(task, '「${audio.label}」找不到对应视频，已跳过。');
        continue;
      }
      extractSourceIndices[audio.index] = sourceIndex;
      // 源视频若已保存完成（例如暂停发生在视频写完之后），抽轨仍需临时
      // 再取一份源文件，但不会再把它重复计入完成项 / 保存输出。
      if (!videoIds.contains(sourceIndex) &&
          !extraSources.any((asset) => asset.index == sourceIndex)) {
        extraSources.add(source);
      }
    }

    // DASH 的视频流本身没有音轨：优先用卡片选中的音频格式合流；
    // 音频下载项未勾选时仍合入音频格式选择器当前选中的音轨，旧任务没有
    // 选择记录时取最高码率音轨；只有勾选音频下载项才额外保存独立音频。
    MediaAsset? mergeAudioAsset;
    if (task.plan.requiresMerge && videos.isNotEmpty) {
      for (final asset in task.plan.assets) {
        if (task.selectedIndices.contains(asset.index) &&
            asset.role == MediaAssetRole.audio &&
            !asset.needsExtract &&
            asset.downloadUrl != null) {
          mergeAudioAsset = asset;
          break;
        }
      }
      mergeAudioAsset ??= _preferredDirectAudio(
        task.plan,
        task.audioVariantIndex,
      );
      mergeAudioAsset ??= _bestDirectAudio(task.plan);
      if (mergeAudioAsset != null &&
          !directAudios.any((asset) => asset.index == mergeAudioAsset!.index) &&
          !extraSources.any((asset) => asset.index == mergeAudioAsset!.index)) {
        extraSources.add(mergeAudioAsset);
      }
    }

    final cover = task.selectedCover && !task.coverCompleted
        ? coverAssetFor(task.plan)
        : null;
    if (task.selectedCover && cover == null) {
      _warnOnce(task, '这个作品没有可用封面。');
    }

    final downloadSteps =
        videos.length +
        images.length +
        directAudios.length +
        extractAudios.length +
        extraSources.length +
        (cover == null ? 0 : 1);
    task.expectedFiles = downloadSteps;
    if (downloadSteps == 0) {
      throw MediaFailure(
        code: 'NO_MEDIA',
        message: hintFor('NO_MEDIA'),
        action: FailureAction.none,
        retryable: false,
      );
    }

    // 进度按「下载资源 + 抽轨 / 合流 + 落盘」的步骤计，合流和保存完成前
    // 进度条不会提前停在 100%。下载资源内部再按已接收字节细分。
    final mergeSteps =
        task.plan.requiresMerge &&
            _merger.supported &&
            videos.isNotEmpty &&
            mergeAudioAsset != null
        ? 1
        : 0;
    final total = downloadSteps + mergeSteps + 1;

    final folder = normalizeDownloadFolder(task.downloadFolder);
    final workspace = await _storage.prepareWorkspace(folder);
    if (workspace == null) {
      throw const MediaFailure(
        code: 'DOWNLOAD_FAILED',
        message: '当前平台不支持应用内下载，请用浏览器打开',
        action: FailureAction.none,
        retryable: false,
      );
    }
    final dir = '$workspace/${taskWorkDirName(task.id)}';
    var done = 0;
    var mergeStepDone = false;
    final temps = <int, _TempFile>{};

    // 恢复任务时沿用已到达的进度：继续后进度条只能向前，不能因为
    // 重新进入 run / 对齐步骤而退回 0；实际断点仍由下载器从 .part / .parts 恢复。
    void updateProgress(double value) {
      final next = value.clamp(0.0, 1.0);
      if (next < task.progress) return;
      if (next == task.progress) return;
      task.progress = next;
      report();
    }

    void advance() {
      done += 1;
      updateProgress(done / total);
    }

    Future<_TempFile> downloadToTemp(MediaAsset asset) async {
      final target = '$dir/${asset.index}-${asset.fileName}';
      // 上次运行已完成、但还没来得及保存到系统下载的文件：直接复用。
      // 最终文件只会在下载完整后从 .part / .parts 改名得到，不能用平台
      // 预估大小（如 B 站 DASH 按时长×码率估算）与真实大小做相等判断。
      final existing = await _files.fileSize(target);
      if (existing != null && existing > 0) {
        final temp = _TempFile(target, asset.fileName, existing);
        temps[asset.index] = temp;
        advance();
        return temp;
      }
      final clip = task.clip;
      final appliesClip =
          clip != null &&
          (asset.role == MediaAssetRole.video ||
              asset.role == MediaAssetRole.audio);
      final result = appliesClip
          ? await _downloadClipped(
              task,
              asset,
              clip,
              dir: dir,
              cancel: cancel,
              onProgress: (received, size) {
                final fraction = size > 0
                    ? (received / size).clamp(0.0, 0.95)
                    : 0.0;
                updateProgress((done + fraction) / total);
              },
            )
          : await _download(
              asset,
              target,
              cancel: cancel,
              onProgress: (received, size) {
                final fraction = size > 0 ? received / size : 0.0;
                updateProgress((done + fraction) / total);
              },
            );
      final temp = _TempFile(result.path, asset.fileName, result.bytes);
      temps[asset.index] = temp;
      advance();
      return temp;
    }

    String outputName(MediaAsset asset) {
      final clip = task.clip;
      if (clip == null || asset.role == MediaAssetRole.image) {
        return asset.fileName;
      }
      return clipFileName(asset.fileName, clip);
    }

    try {
      for (final asset in videos) {
        await downloadToTemp(asset);
      }
      for (final asset in images) {
        await downloadToTemp(asset);
      }
      for (final asset in directAudios) {
        await downloadToTemp(asset);
      }
      for (final asset in extraSources) {
        await downloadToTemp(asset);
      }

      final outputs = <_Output>[];

      for (final audio in extractAudios) {
        cancel.throwIfCanceled();
        final sourceIndex = extractSourceIndices[audio.index];
        final source = sourceIndex == null ? null : temps[sourceIndex];
        if (source == null) {
          _warnOnce(task, '「${audio.label}」缺少视频文件，已跳过抽轨。');
          advance();
          continue;
        }
        final output =
            '$dir/extract-${audio.index}.${_extensionOf(audio.fileName)}';
        try {
          await _serialized(
            () => _merger.extractAudio(video: source.path, output: output),
          );
          outputs.add(
            _Output(
              index: audio.index,
              path: output,
              fileName: outputName(audio),
              bytes: 0,
              kind: MediaPlayableKind.audio,
            ),
          );
        } on MergeFailure catch (error) {
          _warnOnce(task, '「${audio.label}」抽轨失败：${error.message}');
        }
        advance();
      }

      final mergedAudio = <int>{};
      final mergeAudio = mergeAudioAsset;
      for (final video in videos) {
        final temp = temps[video.index];
        if (temp == null) continue;
        if (task.plan.requiresMerge &&
            _merger.supported &&
            mergeAudio != null &&
            !mergedAudio.contains(mergeAudio.index)) {
          final audioTemp = temps[mergeAudio.index];
          if (audioTemp != null) {
            cancel.throwIfCanceled();
            final output = '$dir/merge-${video.index}.mp4';
            try {
              await _serialized(
                () => _merger.merge(
                  video: temp.path,
                  audio: audioTemp.path,
                  output: output,
                ),
              );
              outputs.add(
                _Output(
                  index: video.index,
                  path: output,
                  fileName: outputName(video),
                  bytes: temp.bytes + audioTemp.bytes,
                  kind: MediaPlayableKind.video,
                ),
              );
              mergedAudio.add(mergeAudio.index);
              if (!mergeStepDone) {
                mergeStepDone = true;
                advance();
              }
              continue;
            } on MergeFailure catch (error) {
              _warnOnce(task, '合流失败，已保留独立流：${error.message}');
              if (!mergeStepDone) {
                mergeStepDone = true;
                advance();
              }
            }
          }
        }
        outputs.add(
          _Output(
            index: video.index,
            path: temp.path,
            fileName: outputName(video),
            bytes: temp.bytes,
            kind: MediaPlayableKind.video,
          ),
        );
        if (task.plan.requiresMerge && !_merger.supported) {
          _warnOnce(task, '当前平台不支持合流，已保存独立流。');
        } else if (task.plan.requiresMerge && mergeAudio == null) {
          _warnOnce(task, '没有可用音频，保存的视频没有音轨。');
        }
      }

      for (final audio in directAudios) {
        // 音频是独立下载项：即使已合入视频，勾选后仍额外保存一份音频文件。
        final temp = temps[audio.index];
        if (temp == null) continue;
        outputs.add(
          _Output(
            index: audio.index,
            path: temp.path,
            fileName: outputName(audio),
            bytes: temp.bytes,
            kind: MediaPlayableKind.audio,
          ),
        );
      }

      for (final image in images) {
        final temp = temps[image.index];
        if (temp == null) continue;
        outputs.add(
          _Output(
            index: image.index,
            path: temp.path,
            fileName: image.fileName,
            bytes: temp.bytes,
            kind: MediaPlayableKind.image,
          ),
        );
      }

      outputs.sort((a, b) => a.index.compareTo(b.index));

      if (cover != null) {
        cancel.throwIfCanceled();
        final temp = await downloadToTemp(cover);
        outputs.add(
          _Output(
            index: -1,
            path: temp.path,
            fileName: cover.fileName,
            bytes: temp.bytes,
            kind: MediaPlayableKind.image,
          ),
        );
      }

      // 下载项（不含临时源视频）超过 2 个时放进下载目录里的同名文件夹。
      final bundled =
          shouldSaveAsFolder(outputs.length) &&
          await _saveFolder(task, outputs, cancel);
      if (bundled) {
        for (final output in outputs) {
          await _files.deleteFile(output.path);
          temps.remove(output.index);
        }
      } else {
        for (final output in outputs) {
          cancel.throwIfCanceled();
          await _saveOutput(task, output);
          temps.remove(output.index);
        }
      }

      task.progress = 1;
      report();
    } finally {
      if (!cancel.isPaused) {
        for (final temp in temps.values) {
          if (task.files.contains(temp.path)) continue;
          await _files.deleteFile(temp.path);
        }
        // 取消任务时整个任务目录都算垃圾；正常结束则只在没有残留副本时清理。
        if (cancel.isCanceled ||
            !task.files.any((path) => path.startsWith('$dir/'))) {
          await _files.deleteDir(dir);
        }
      }
    }
  }

  Future<DownloadResult> _download(
    MediaAsset asset,
    String target, {
    required CancelToken cancel,
    required void Function(int received, int total) onProgress,
  }) async {
    final size = asset.size;
    if (size != null && size > _maxFileBytes) {
      throw MediaFailure(
        code: 'TOO_LARGE',
        message: hintFor('TOO_LARGE'),
        action: FailureAction.none,
        retryable: false,
      );
    }
    try {
      return await _downloader.download(
        DownloadRequest(
          url: asset.downloadUrl!,
          targetPath: target,
          headers: asset.headers,
          backupUrls: asset.backupUrls,
          expectedSize: size,
          connections: _connections,
          chunkMinBytes: _chunkMinBytes,
        ),
        cancel: cancel,
        onProgress: onProgress,
      );
    } on DownloadCanceled catch (error) {
      if (!error.paused) await _downloader.cleanup(target);
      throw CanceledException(paused: error.paused);
    } on DownloadFailure catch (failure) {
      throw MediaFailure(
        code: failure.code,
        message: failure.message,
        action: actionFor(failure.code),
        retryable: failure.retryable,
      );
    }
  }

  /// 裁剪结果写到隐藏临时名：即使进程在 ffmpeg 写入途中被杀，也不会被恢复逻辑
  /// 当作完整下载项复用；成功后才交给任务作为临时成品。
  static String _trimOutputPath(MediaAsset asset, String dir) =>
      '$dir/.trim-${asset.index}-${asset.fileName}';

  Future<DownloadResult> _downloadClipped(
    MediaTask task,
    MediaAsset asset,
    MediaClip clip, {
    required String dir,
    required CancelToken cancel,
    required void Function(int received, int total) onProgress,
  }) async {
    if (!supportsClip) {
      throw const MediaFailure(
        code: 'FFMPEG_FAILED',
        message: '当前平台不支持分段下载',
        action: FailureAction.none,
        retryable: false,
      );
    }
    final output = _trimOutputPath(asset, dir);
    final expected = _estimateClipBytes(asset, clip, task.plan.durationMs);
    ClipProxySession? session;
    try {
      cancel.throwIfCanceled();
      await _deleteQuietly(output);
      session = await _clipProxy.open(
        source: ClipSource(
          url: asset.downloadUrl!,
          backupUrls: asset.backupUrls,
          headers: asset.headers,
          fileName: asset.fileName,
        ),
        cancel: cancel,
        onBytes: (bytes) => onProgress(bytes, expected ?? 0),
      );
      cancel.throwIfCanceled();
      await _serialized(
        () => _merger.trim(
          input: session!.url.toString(),
          output: output,
          startMs: clip.startMs,
          endMs: clip.endMs,
        ),
      );
      cancel.throwIfCanceled();
      final bytes = await _files.fileSize(output) ?? 0;
      if (bytes <= 0) {
        throw const MergeFailure('FFMPEG_FAILED', '片段生成失败');
      }
      return DownloadResult(path: output, bytes: bytes);
    } on CanceledException catch (error) {
      await _deleteQuietly(output);
      throw CanceledException(paused: error.paused);
    } on MergeFailure {
      await _deleteQuietly(output);
      if (cancel.isStopped) {
        throw CanceledException(paused: cancel.isPaused);
      }
      _warnOnce(task, '当前媒体无法直接读取片段，已改为完整下载后裁剪。');
    } catch (_) {
      await _deleteQuietly(output);
      if (cancel.isStopped) {
        throw CanceledException(paused: cancel.isPaused);
      }
      _warnOnce(task, '当前媒体不支持分段读取，已改为完整下载后裁剪。');
    } finally {
      await session?.close().catchError((_) {});
    }
    return _downloadFullThenTrim(
      asset,
      clip,
      dir: dir,
      cancel: cancel,
      onProgress: onProgress,
    );
  }

  Future<DownloadResult> _downloadFullThenTrim(
    MediaAsset asset,
    MediaClip clip, {
    required String dir,
    required CancelToken cancel,
    required void Function(int received, int total) onProgress,
  }) async {
    final raw = '$dir/${asset.index}-${asset.fileName}.full';
    final output = _trimOutputPath(asset, dir);
    var rawBytes = await _files.fileSize(raw);
    if (rawBytes == null || rawBytes <= 0) {
      final downloaded = await _download(
        asset,
        raw,
        cancel: cancel,
        onProgress: onProgress,
      );
      rawBytes = downloaded.bytes;
      cancel.throwIfCanceled();
    }
    await _deleteQuietly(output);
    try {
      await _serialized(
        () => _merger.trim(
          input: raw,
          output: output,
          startMs: clip.startMs,
          endMs: clip.endMs,
        ),
      );
    } on MergeFailure {
      await _deleteQuietly(output);
      if (cancel.isStopped) {
        throw CanceledException(paused: cancel.isPaused);
      }
      throw const MediaFailure(
        code: 'FFMPEG_FAILED',
        message: '片段裁剪失败',
        action: FailureAction.retry,
        retryable: true,
      );
    }
    cancel.throwIfCanceled();
    await _deleteQuietly(raw);
    final bytes = await _files.fileSize(output) ?? 0;
    if (bytes <= 0) {
      throw const MediaFailure(
        code: 'FFMPEG_FAILED',
        message: '片段生成失败',
        action: FailureAction.retry,
        retryable: true,
      );
    }
    return DownloadResult(path: output, bytes: bytes);
  }

  static int? _estimateClipBytes(
    MediaAsset asset,
    MediaClip clip,
    int? planDurationMs,
  ) {
    final size = asset.size;
    if (size == null || size <= 0) return null;
    if (planDurationMs == null || planDurationMs <= 0) return null;
    final ratio = (clip.durationMs / planDurationMs).clamp(0.0, 1.0);
    final value = (size * ratio).round();
    return value < 1 ? 1 : (value > size ? size : value);
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await _files.deleteFile(path);
    } catch (_) {
      // 清理临时文件失败不影响主流程
    }
  }

  Future<void> _saveOutput(MediaTask task, _Output output) async {
    final saved = await _saveAndDelete(task, output);
    task.files.add(saved.displayPath);
    final playable = saved.playable;
    if (playable != null) task.playables.add(playable);
    task.bytes += output.bytes;
    task.savedFiles += 1;
    if (output.index < 0) {
      task.coverCompleted = true;
      return;
    }
    task.completedIndices.add(output.index);
  }

  /// 把全部输出放进下载目录里的同名文件夹；失败时返回 false，调用方逐个保存。
  Future<bool> _saveFolder(
    MediaTask task,
    List<_Output> outputs,
    CancelToken cancel,
  ) async {
    final playableStorage = _storage is PlayableDownloadStorage
        ? _storage as PlayableDownloadStorage
        : null;
    final folderStorage = _storage is FolderDownloadStorage
        ? _storage as FolderDownloadStorage
        : null;
    if (playableStorage == null && folderStorage == null) return false;
    try {
      cancel.throwIfCanceled();
      final fileNames = uniqueOutputFileNames(
        outputs.map((output) => output.fileName),
      );
      final files = [
        for (var index = 0; index < outputs.length; index += 1)
          FolderDownloadFile(
            path: outputs[index].path,
            fileName: fileNames[index],
          ),
      ];
      SavedDownload? saved;
      if (playableStorage != null) {
        saved = await playableStorage.publishPlayableFolder(
          folder: task.downloadFolder,
          folderName: bundleFolderBase(task.plan),
          files: files,
        );
      } else {
        final displayPath = await folderStorage!.publishFolder(
          folder: task.downloadFolder,
          folderName: bundleFolderBase(task.plan),
          files: files,
        );
        if (displayPath != null && displayPath.isNotEmpty) {
          saved = SavedDownload(displayPath: displayPath);
        }
      }
      if (saved == null || saved.displayPath.isEmpty) {
        _warnOnce(task, '保存到同名文件夹失败，已改为单独保存');
        return false;
      }
      task.files.add(saved.displayPath);
      for (var index = 0; index < outputs.length; index += 1) {
        if (index >= saved.files.length) break;
        final file = saved.files[index];
        task.playables.add(
          MediaPlayable(
            kind: outputs[index].kind,
            name: file.fileName,
            location: file.location,
          ),
        );
      }
      var bytes = 0;
      var hasCover = false;
      for (final output in outputs) {
        bytes += output.bytes;
        if (output.index < 0) {
          hasCover = true;
          continue;
        }
        task.completedIndices.add(output.index);
      }
      task.bytes += bytes;
      task.savedFiles += outputs.length;
      if (hasCover) task.coverCompleted = true;
      return true;
    } on CanceledException {
      rethrow;
    } catch (error) {
      _warnOnce(task, '保存到同名文件夹失败，已改为单独保存：$error');
      return false;
    }
  }

  Future<({String displayPath, MediaPlayable? playable})> _saveAndDelete(
    MediaTask task,
    _Output output,
  ) async {
    final path = output.path;
    try {
      final folder = normalizeDownloadFolder(task.downloadFolder);
      final SavedDownload saved;
      final storage = _storage;
      final playableStorage = storage is PlayableDownloadStorage
          ? storage as PlayableDownloadStorage
          : null;
      if (playableStorage != null) {
        saved = await playableStorage.publishPlayable(
          path,
          output.fileName,
          folder,
        );
      } else {
        saved = SavedDownload(
          displayPath: await storage.publish(path, output.fileName, folder),
        );
      }
      if (saved.displayPath != path) await _files.deleteFile(path);
      MediaPlayable? playable;
      if (saved.files.isNotEmpty) {
        final file = saved.files.first;
        playable = MediaPlayable(
          kind: output.kind,
          name: file.fileName,
          location: file.location,
        );
      }
      return (displayPath: saved.displayPath, playable: playable);
    } catch (error) {
      // 保存失败时保留工作目录副本，至少文件还在
      task.warnings.add('保存文件失败：$error');
      return (displayPath: path, playable: null);
    }
  }

  void _warnOnce(MediaTask task, String message) {
    if (!task.warnings.contains(message)) task.warnings.add(message);
  }

  /// 抽轨音频跟随卡片选中的视频画质；未勾选视频时用视频画质选择器当前
  /// 指向的档位临时下载，缺失时退回最高可用视频。
  int? _extractionSourceIndex(MediaTask task, MediaAsset audio) {
    if (task.plan.kind == MediaPlanKind.video) {
      for (final asset in task.plan.assets) {
        if (asset.role == MediaAssetRole.video &&
            task.selectedIndices.contains(asset.index)) {
          return asset.index;
        }
      }
      final preferred = task.videoVariantIndex;
      if (preferred != null) {
        for (final asset in task.plan.assets) {
          if (asset.index == preferred &&
              asset.role == MediaAssetRole.video &&
              asset.downloadUrl != null) {
            return asset.index;
          }
        }
      }
      for (final asset in task.plan.assets) {
        if (asset.role == MediaAssetRole.video && asset.downloadUrl != null) {
          return asset.index;
        }
      }
      for (final asset in task.plan.assets) {
        if (asset.role == MediaAssetRole.video) return asset.index;
      }
    }
    return audio.extractFromIndex;
  }

  static MediaAsset? _preferredDirectAudio(MediaPlan plan, int? index) {
    if (index == null) return null;
    for (final asset in plan.assets) {
      if (asset.index == index &&
          asset.role == MediaAssetRole.audio &&
          !asset.needsExtract &&
          asset.downloadUrl != null) {
        return asset;
      }
    }
    return null;
  }

  static MediaAsset? _bestDirectAudio(MediaPlan plan) {
    MediaAsset? best;
    for (final asset in plan.assets) {
      if (asset.role != MediaAssetRole.audio ||
          asset.needsExtract ||
          asset.downloadUrl == null) {
        continue;
      }
      if (best == null) {
        best = asset;
        continue;
      }
      final bitrate = asset.bitrate ?? 0;
      final bestBitrate = best.bitrate ?? 0;
      if (bitrate > bestBitrate ||
          (bitrate == bestBitrate && (asset.size ?? 0) > (best.size ?? 0))) {
        best = asset;
      }
    }
    return best;
  }

  static MediaAsset? _assetAt(MediaPlan plan, int index) {
    for (final asset in plan.assets) {
      if (asset.index == index) return asset;
    }
    return null;
  }

  static String _extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return 'm4a';
    return fileName.substring(dot + 1);
  }
}

class _TempFile {
  const _TempFile(this.path, this.fileName, this.bytes);

  final String path;
  final String fileName;
  final int bytes;
}

class _Output {
  const _Output({
    required this.index,
    required this.path,
    required this.fileName,
    required this.bytes,
    required this.kind,
  });

  final int index;
  final String path;
  final String fileName;
  final int bytes;
  final MediaPlayableKind kind;
}
