import 'package:flutter/services.dart';

import 'merge_types.dart';

/// 通过 `chengyu/ffmpeg` 通道执行 nativeLibraryDir 里的 ffmpeg。
class IoMediaMerger implements MediaMerger {
  const IoMediaMerger();

  static const _channel = MethodChannel('chengyu/ffmpeg');

  @override
  bool get supported => true;

  Future<Map<String, dynamic>> _invoke(List<String> args) async {
    try {
      final result = await _channel.invokeMethod<Map>('run', {'args': args});
      return result?.cast<String, dynamic>() ?? const {};
    } on MissingPluginException {
      throw const MergeFailure('FFMPEG_FAILED', '当前平台不支持音视频处理');
    } on PlatformException catch (error) {
      throw MergeFailure('FFMPEG_FAILED', error.message ?? '音视频处理失败');
    }
  }

  Future<void> _run(List<String> args) async {
    final result = await _invoke(args);
    final code = (result['code'] as num?)?.toInt() ?? 0;
    if (code == 0) return;
    final output = (result['output'] as String?)?.trim() ?? '';
    throw MergeFailure('FFMPEG_FAILED', output.isEmpty ? '音视频处理失败' : output);
  }

  @override
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  }) => _run([
    '-y',
    '-i',
    video,
    '-i',
    audio,
    '-c',
    'copy',
    '-movflags',
    '+faststart',
    output,
  ]);

  @override
  Future<void> extractAudio({required String video, required String output}) =>
      _run([
        '-y',
        '-i',
        video,
        '-vn',
        '-c:a',
        'copy',
        '-movflags',
        '+faststart',
        output,
      ]);

  @override
  Future<String> version() async {
    final result = await _invoke(const ['-version']);
    final code = (result['code'] as num?)?.toInt() ?? -1;
    final output = (result['output'] as String?)?.trim() ?? '';
    if (code != 0 || output.isEmpty) {
      throw MergeFailure(
        'FFMPEG_FAILED',
        output.isEmpty ? 'ffmpeg 不可用' : output,
      );
    }
    return output.split('\n').first;
  }
}

MediaMerger createMediaMerger() => const IoMediaMerger();
