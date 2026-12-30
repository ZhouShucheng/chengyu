import 'merge_types.dart';

class UnsupportedMediaMerger implements MediaMerger {
  const UnsupportedMediaMerger();

  @override
  bool get supported => false;

  @override
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  }) async => throw const MergeFailure('FFMPEG_FAILED', '当前平台不支持音视频处理');

  @override
  Future<void> extractAudio({
    required String video,
    required String output,
  }) async => throw const MergeFailure('FFMPEG_FAILED', '当前平台不支持音视频处理');

  @override
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  }) async => throw const MergeFailure('FFMPEG_FAILED', '当前平台不支持音视频处理');

  @override
  Future<void> decryptCenc({
    required String video,
    required String output,
    required String keyHex,
    String? audio,
  }) async => throw const MergeFailure('FFMPEG_FAILED', '当前平台不支持音视频处理');

  @override
  Future<String> version() async => 'unavailable';
}

MediaMerger createMediaMerger() => const UnsupportedMediaMerger();
