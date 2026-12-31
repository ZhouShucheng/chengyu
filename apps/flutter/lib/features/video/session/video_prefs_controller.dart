import 'package:flutter/foundation.dart';

import '../../../capabilities/playback/playback_types.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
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
  VideoGestureSettings get gesture => _prefs.gesture;
  VideoHudArrangement get hud => _prefs.hud;
  VideoPlaybackMode get playbackMode => _prefs.playbackMode;
  bool get backgroundPlayback => _prefs.backgroundPlayback;
  VideoSubtitleStyleSettings get subtitleOptions => _prefs.subtitleOptions;
  List<VideoFilterPreset> get customFilterPresets => _prefs.customFilterPresets;
  List<VideoEqualizerPreset> get customEqualizerPresets =>
      _prefs.customEqualizerPresets;
  VideoOnlineSubtitleSettings get onlineSubtitles => _prefs.onlineSubtitles;
  VideoMoreTab get moreToolsTab => _prefs.moreToolsTab;
  int get videoCacheLimitMb => _prefs.videoCacheLimitMb;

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

  void setGesture(VideoGestureSettings gesture) {
    if (_prefs.gesture == gesture || _disposed) return;
    _update(_prefs.copyWith(gesture: gesture));
  }

  void setHud(VideoHudArrangement hud) {
    if (_prefs.hud == hud || _disposed) return;
    _update(_prefs.copyWith(hud: hud));
  }

  void resetHud() => setHud(VideoHudArrangement.defaults);

  void setPlaybackMode(VideoPlaybackMode mode) {
    if (_prefs.playbackMode == mode || _disposed) return;
    _update(_prefs.copyWith(playbackMode: mode));
  }

  void setBackgroundPlayback(bool enabled) {
    if (_prefs.backgroundPlayback == enabled || _disposed) return;
    _update(_prefs.copyWith(backgroundPlayback: enabled));
  }

  void setSubtitleOptions(VideoSubtitleStyleSettings options) {
    if (_prefs.subtitleOptions == options || _disposed) return;
    _update(_prefs.copyWith(subtitleOptions: options));
  }

  void setOnlineSubtitles(VideoOnlineSubtitleSettings settings) {
    if (_prefs.onlineSubtitles == settings || _disposed) return;
    _update(_prefs.copyWith(onlineSubtitles: settings));
  }

  void setMoreToolsTab(VideoMoreTab tab) {
    if (_prefs.moreToolsTab == tab || _disposed) return;
    _update(_prefs.copyWith(moreToolsTab: tab));
  }

  void setVideoCacheLimitMb(int limitMb) {
    final value = limitMb.clamp(0, maxRemoteVideoCacheLimitMb);
    if (_prefs.videoCacheLimitMb == value || _disposed) return;
    _update(_prefs.copyWith(videoCacheLimitMb: value));
  }

  void saveFilterPreset(String label, VideoFilterSettings settings) {
    final trimmed = label.trim();
    if (trimmed.isEmpty || _disposed) return;
    final existing = _prefs.customFilterPresets;
    final id = _newPresetId('filter', existing.map((preset) => preset.id));
    final next = [
      ...existing.where((preset) => preset.label != trimmed),
      VideoFilterPreset(id: id, label: trimmed, settings: settings),
    ];
    _update(_prefs.copyWith(customFilterPresets: next));
  }

  void deleteFilterPreset(String id) {
    if (_disposed) return;
    final next = [
      for (final preset in _prefs.customFilterPresets)
        if (preset.id != id) preset,
    ];
    if (next.length == _prefs.customFilterPresets.length) return;
    _update(_prefs.copyWith(customFilterPresets: next));
  }

  void saveEqualizerPreset(String label, List<double> bands) {
    final trimmed = label.trim();
    if (trimmed.isEmpty || _disposed) return;
    final existing = _prefs.customEqualizerPresets;
    final id = _newPresetId('eq', existing.map((preset) => preset.id));
    final next = [
      ...existing.where((preset) => preset.label != trimmed),
      VideoEqualizerPreset(
        id: id,
        label: trimmed,
        bands: VideoEqualizerSettings.normalizeBands(bands),
      ),
    ];
    _update(_prefs.copyWith(customEqualizerPresets: next));
  }

  void deleteEqualizerPreset(String id) {
    if (_disposed) return;
    final next = [
      for (final preset in _prefs.customEqualizerPresets)
        if (preset.id != id) preset,
    ];
    if (next.length == _prefs.customEqualizerPresets.length) return;
    _update(_prefs.copyWith(customEqualizerPresets: next));
  }

  /// 备份恢复 / 整体替换偏好；保留 sink 持久化。
  void replace(VideoPrefs prefs) {
    if (_disposed) return;
    _update(prefs);
  }

  String _newPresetId(String prefix, Iterable<String> existing) {
    final used = existing.toSet();
    var stamp = DateTime.now().microsecondsSinceEpoch;
    while (true) {
      final candidate = '$prefix-$stamp';
      if (used.add(candidate)) return candidate;
      stamp += 1;
    }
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
