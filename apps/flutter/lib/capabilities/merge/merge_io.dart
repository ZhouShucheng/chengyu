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
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  }) {
    final start = (startMs / 1000).toStringAsFixed(3);
    final duration = ((endMs - startMs) / 1000).toStringAsFixed(3);
    final remote = input.startsWith('http://') || input.startsWith('https://');
    return _run([
      '-y',
      // 回环代理按小块提供 Range；缩小 TCP 接收缓冲，避免 ffmpeg 把
      // 「短距离 seek」当成顺序读并丢弃前面的字节。
      if (remote) ...['-recv_buffer_size', '65536'],
      '-ss',
      start,
      '-i',
      input,
      '-t',
      duration,
      '-map',
      '0:v:0?',
      '-map',
      '0:a:0?',
      '-sn',
      '-dn',
      '-c',
      'copy',
      '-avoid_negative_ts',
      'make_zero',
      '-movflags',
      '+faststart',
      output,
    ]);
  }

  @override
  Future<void> decryptCenc({
    required String video,
    required String output,
    required String keyHex,
    String? audio,
  }) {
    final key = keyHex.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{32}$|^[0-9a-f]{64}$').hasMatch(key)) {
      throw const MergeFailure('FFMPEG_FAILED', '内容密钥格式不正确');
    }
    return _run([
      '-y',
      '-decryption_key',
      key,
      '-i',
      video,
      if (audio != null && audio.isNotEmpty) ...[
        '-decryption_key',
        key,
        '-i',
        audio,
      ],
      '-map',
      '0:v:0?',
      '-map',
      audio != null && audio.isNotEmpty ? '1:a:0?' : '0:a:0?',
      '-sn',
      '-dn',
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      output,
    ]);
  }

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
