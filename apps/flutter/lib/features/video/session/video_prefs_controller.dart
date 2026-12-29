import 'package:flutter/foundation.dart';

import 'video_models.dart';
import 'video_stores.dart';

/// 视频 tab / 播放器的用户偏好：上次表面、推荐源、倍速、画幅、定时关闭。
class VideoPrefsController extends ChangeNotifier {
  VideoPrefsController({
    required this.sink,
    VideoPrefs initial = const VideoPrefs(),
  }) : _prefs = initial;

  final VideoPrefsSink sink;
  VideoPrefs _prefs;
  bool _loaded = false;
  bool _disposed = false;

  VideoPrefs get prefs => _prefs;
  VideoSurface get surface => _prefs.surface;
  String get sourceId => _prefs.sourceId;
  double get speed => _prefs.speed;
  VideoFitMode get fit => _prefs.fit;
  int get sleepTimerMinutes => _prefs.sleepTimerMinutes;

  Future<void> load() async {
    if (_loaded || _disposed) return;
    _prefs = await sink.load();
    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  void setSurface(VideoSurface surface) {
    if (_prefs.surface == surface || _disposed) return;
    _update(_prefs.copyWith(surface: surface));
  }

  void setSource(String sourceId) {
    if (_prefs.sourceId == sourceId || _disposed) return;
    _update(_prefs.copyWith(sourceId: sourceId));
  }

  void setSpeed(double speed) {
    final value = speed.clamp(0.5, 3.0).toDouble();
    if (_prefs.speed == value || _disposed) return;
    _update(_prefs.copyWith(speed: value));
  }

  void setFit(VideoFitMode fit) {
    if (_prefs.fit == fit || _disposed) return;
    _update(_prefs.copyWith(fit: fit));
  }

  void setSleepTimerMinutes(int minutes) {
    final value = minutes.clamp(0, 600);
    if (_prefs.sleepTimerMinutes == value || _disposed) return;
    _update(_prefs.copyWith(sleepTimerMinutes: value));
  }

  void _update(VideoPrefs next) {
    _prefs = next;
    notifyListeners();
    sink.save(next).catchError((Object _) {});
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
