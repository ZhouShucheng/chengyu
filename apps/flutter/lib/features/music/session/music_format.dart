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
  final rounded = (speed * 100).round() / 100;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(1)
      : '$rounded';
  return '${text}x';
}

const musicSpeedMin = 0.5;
const musicSpeedMax = 2.0;
const musicSpeedStep = 0.1;
const musicSpeedPresets = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// 把任意倍速吸附到 0.1 步进并夹在 0.5–2.0 之间（倍速弹窗滑杆使用）。
double quantizeMusicSpeed(double speed) {
  final steps = (speed / musicSpeedStep).round();
  return (steps * musicSpeedStep)
      .clamp(musicSpeedMin, musicSpeedMax)
      .toDouble();
}
