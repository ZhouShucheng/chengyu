/// 用户选择的下载片段（毫秒）；只作用于任务里的视频 / 音频项。
class MediaClip {
  const MediaClip({required this.startMs, required this.endMs});

  final int startMs;
  final int endMs;

  int get durationMs => endMs - startMs;

  Map<String, dynamic> toJson() => {'startMs': startMs, 'endMs': endMs};

  factory MediaClip.fromJson(Map<String, dynamic> json) {
    final start = (json['startMs'] as num?)?.toInt();
    final end = (json['endMs'] as num?)?.toInt();
    if (start == null || end == null || start < 0 || end - start < 1000) {
      throw const FormatException('任务片段范围不合法');
    }
    return MediaClip(startMs: start, endMs: end);
  }
}

String _two(int value) => value.toString().padLeft(2, '0');

/// 界面时长：`2:17` / `1:02:17`。
String clipClockSeconds(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  final secs = safe % 60;
  return hours > 0
      ? '$hours:${_two(minutes)}:${_two(secs)}'
      : '$minutes:${_two(secs)}';
}

String clipClock(int ms) => clipClockSeconds((ms / 1000).round());

/// 文件名片段标记：`1m23s-2m05s`。
String clipFileLabel(MediaClip clip) {
  String part(int ms) {
    final total = (ms / 1000).round();
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    return hours > 0
        ? '${hours}h${_two(minutes)}m${_two(seconds)}s'
        : '${minutes}m${_two(seconds)}s';
  }

  return '${part(clip.startMs)}-${part(clip.endMs)}';
}

/// 在原文件名扩展名前插入片段标记，避免不同片段互相覆盖。
String clipFileName(String fileName, MediaClip clip) {
  final suffix = '_片段_${clipFileLabel(clip)}';
  final dot = fileName.lastIndexOf('.');
  if (dot <= 0) return '$fileName$suffix';
  return '${fileName.substring(0, dot)}$suffix${fileName.substring(dot)}';
}
