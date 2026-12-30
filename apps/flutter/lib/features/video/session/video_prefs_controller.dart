import 'package:flutter/foundation.dart';

import '../../../capabilities/playback/playback_types.dart';
import 'video_models.dart';
import 'video_stores.dart';

/// 视频 tab / 播放器的用户偏好：推荐源、倍速、画幅、定时关闭。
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
  String get sourceId => _prefs.sourceId;
  double get speed => _prefs.speed;
  VideoFitMode get fit => _prefs.fit;
  int get sleepTimerMinutes => _prefs.sleepTimerMinutes;
  bool get muted => _prefs.muted;
  bool get mirror => _prefs.mirror;
  bool get ambientMode => _prefs.ambientMode;
  VideoSubtitleSize get subtitleSize => _prefs.subtitleSize;
  VideoSubtitleStyle get subtitleStyle => _prefs.subtitleStyle;
  VideoFilterSettings get videoFilter => _prefs.videoFilter;
  VideoEqualizerSettings get equalizer => _prefs.equalizer;
  VideoDecoderPreference get decoderPreference => _prefs.decoderPreference;

  Future<void> load() async {
    if (_loaded || _disposed) return;
    _prefs = await sink.load();
    _loaded = true;
    if (!_disposed) notifyListeners();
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

  void setMuted(bool muted) {
    if (_prefs.muted == muted || _disposed) return;
    _update(_prefs.copyWith(muted: muted));
  }

  void setMirror(bool mirror) {
    if (_prefs.mirror == mirror || _disposed) return;
    _update(_prefs.copyWith(mirror: mirror));
  }

  void setAmbientMode(bool ambientMode) {
    if (_prefs.ambientMode == ambientMode || _disposed) return;
    _update(_prefs.copyWith(ambientMode: ambientMode));
  }

  void setSubtitleSize(VideoSubtitleSize size) {
    if (_prefs.subtitleSize == size || _disposed) return;
    _update(_prefs.copyWith(subtitleSize: size));
  }

  void setSubtitleStyle(VideoSubtitleStyle style) {
    if (_prefs.subtitleStyle == style || _disposed) return;
    _update(_prefs.copyWith(subtitleStyle: style));
  }

  void setVideoFilter(VideoFilterSettings filter) {
    if (_prefs.videoFilter == filter || _disposed) return;
    _update(_prefs.copyWith(videoFilter: filter));
  }

  void setEqualizer(VideoEqualizerSettings equalizer) {
    if (_prefs.equalizer == equalizer || _disposed) return;
    _update(_prefs.copyWith(equalizer: equalizer));
  }

  void setDecoderPreference(VideoDecoderPreference preference) {
    if (_prefs.decoderPreference == preference || _disposed) return;
    _update(_prefs.copyWith(decoderPreference: preference));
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
