/// 播放器通用时间格式：`mm:ss`，超过一小时为 `h:mm:ss`。
String formatMusicClock(Duration duration) {
  final total = duration.isNegative ? 0 : duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String pad(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${pad(minutes)}:${pad(seconds)}'
      : '${pad(minutes)}:${pad(seconds)}';
}

String formatMusicSpeed(double speed) {
  final text = speed == speed.roundToDouble()
      ? speed.toStringAsFixed(1)
      : '$speed';
  return '${text}x';
}

const musicSpeedPresets = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
