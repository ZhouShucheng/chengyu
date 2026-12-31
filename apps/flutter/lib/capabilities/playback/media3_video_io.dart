import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../files/app_files.dart';
import 'playback_types.dart';

const MethodChannel _media3Channel = MethodChannel('chengyu/media3_player');
const MethodChannel _videoFramesChannel = MethodChannel('chengyu/video_frames');

MediaPlaybackFailure _platformFailure(PlatformException error) {
  final code = error.code;
  final message = error.message ?? '';
  if (code == 'TIMEOUT') {
    return MediaPlaybackFailure(
      code: 'TIMEOUT',
      message: message,
      kind: MediaPlaybackFailureKind.timeout,
    );
  }
  return MediaPlaybackFailure.fromCode(code, message);
}

Future<Uint8List?> _loadVideoFrame(
  DownloadLocation location,
  Duration position,
  int width,
  int height,
) async {
  try {
    return await _videoFramesChannel
        .invokeMethod<Uint8List>('loadFrame', {
          'location': location.value,
          'contentUri': location.isContentUri,
          'timeMs': position.inMilliseconds,
          'width': width,
          'height': height,
        })
        .timeout(const Duration(seconds: 2));
  } catch (_) {
    return null;
  }
}

Future<Uint8List?> _captureVideoFrame(
  DownloadLocation location,
  Duration position,
  VideoFilterSettings filter,
) async {
  try {
    return await _videoFramesChannel
        .invokeMethod<Uint8List>('captureFrame', {
          'location': location.value,
          'contentUri': location.isContentUri,
          'timeMs': position.inMilliseconds,
          'brightness': filter.brightness,
          'contrast': filter.contrast,
          'saturation': filter.saturation,
          'hue': filter.hue,
          'gamma': filter.gamma,
          'sharpen': filter.sharpen,
        })
        .timeout(const Duration(seconds: 8));
  } catch (_) {
    return null;
  }
}

/// Android 自建 Media3 控制层的 Dart 控制器。
///
/// 画面通过 Flutter 外部纹理输出，状态由原生 `chengyu/media3_player` 轮询同步；
/// 音轨 / 字幕轨、外挂字幕、滤镜、均衡器与解码器偏好全部交给原生 ExoPlayer。
class Media3VideoController extends MediaPlaybackController {
  Media3VideoController._(
    this._playerId,
    this._textureId,
    this._location,
    this._contentType,
  );

  static Future<Media3VideoController> open({
    required String uri,
    required String contentType,
    DownloadLocation? location,
  }) async {
    final Object? response;
    try {
      response = await _media3Channel.invokeMethod<Object?>('create', {
        'uri': uri,
        'contentType': contentType,
      });
    } on PlatformException catch (error) {
      throw _platformFailure(error);
    } on MissingPluginException {
      throw const MediaPlaybackFailure(
        code: 'MEDIA3_UNAVAILABLE',
        message: '当前平台不支持视频播放器。',
      );
    }
    if (response is! Map) {
      throw const MediaPlaybackFailure(
        code: 'MEDIA3_CREATE',
        message: '无法创建视频播放器。',
      );
    }
    final playerId = (response['playerId'] as num?)?.toInt();
    final textureId = (response['textureId'] as num?)?.toInt();
    if (playerId == null || textureId == null) {
      throw const MediaPlaybackFailure(
        code: 'MEDIA3_CREATE',
        message: '无法创建视频播放器。',
      );
    }
    final controller = Media3VideoController._(
      playerId,
      textureId,
      location,
      contentType,
    );
    try {
      await controller._waitReady();
    } catch (_) {
      await controller.close();
      rethrow;
    }
    return controller;
  }

  final int _playerId;
  final int _textureId;
  final DownloadLocation? _location;
  final String _contentType;

  Timer? _timer;
  bool _closed = false;
  bool _polling = false;
  bool _initialized = false;
  MediaPlaybackFailure? _failure;
  _Media3State _state = const _Media3State();
  double _speed = 1;
  VideoDecoderPreference _decoderPreference = VideoDecoderPreference.auto;

  @override
  bool get playing => _state.playing;

  @override
  bool get playWhenReady => _state.playWhenReady;

  @override
  Duration get position => _state.position;

  @override
  Duration get duration => _state.duration;

  @override
  double? get aspectRatio => _state.aspectRatio;

  @override
  double get speed => _speed;

  @override
  bool get buffering => _state.buffering;

  @override
  bool get completed => _state.completed;

  @override
  MediaPlaybackFailure? get failure => _failure;

  @override
  bool get supportsTracks => true;

  @override
  bool get supportsEqualizer => _state.equalizerSupported;

  @override
  List<MediaAudioTrack> get audioTracks => _state.audioTracks;

  @override
  List<MediaSubtitleTrack> get subtitleTracks => _state.subtitleTracks;

  @override
  List<String> get subtitleCues => _state.cues;

  @override
  List<MediaSubtitleCue> get subtitleCueDetails => _state.cueDetails;

  @override
  List<VideoChapter> get chapters => _state.chapters;

  @override
  String get decoderName => _state.decoderName;

  @override
  VideoDecoderPreference get decoderPreference => _decoderPreference;

  @override
  List<PlaybackBufferedRange> get bufferedRanges {
    final end = _state.bufferedEnd;
    if (end <= Duration.zero) return const <PlaybackBufferedRange>[];
    return [PlaybackBufferedRange(start: Duration.zero, end: end)];
  }

  @override
  Widget buildVideoView(BuildContext context) {
    final texture = Texture(textureId: _textureId);
    final rotation = _state.rotationDegrees;
    if (rotation == 0) return texture;
    return RotatedBox(quarterTurns: (rotation ~/ 90) % 4, child: texture);
  }

  @override
  Future<Uint8List?> loadVideoFrame(
    Duration position, {
    int width = 320,
    int height = 180,
  }) {
    final location = _location;
    if (location == null) return Future.value(null);
    return _loadVideoFrame(location, position, width, height);
  }

  @override
  Future<Uint8List?> captureFrame({
    VideoFilterSettings filter = VideoFilterSettings.neutral,
  }) {
    final location = _location;
    if (location == null) return Future.value(null);
    return _captureVideoFrame(location, position, filter);
  }

  Future<void> _waitReady() async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!_closed && !_initialized) {
      await _pollState();
      if (_failure != null) throw _failure!;
      if (_initialized) break;
      if (DateTime.now().isAfter(deadline)) {
        throw const MediaPlaybackFailure(
          code: 'TIMEOUT',
          message: '加载超时，稍后重试。',
          kind: MediaPlaybackFailureKind.timeout,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (_closed) return;
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => unawaited(_pollState()),
    );
  }

  Future<void> _pollState() async {
    if (_closed || _polling) return;
    _polling = true;
    try {
      final raw = await _media3Channel.invokeMethod<Object?>('getState', {
        'playerId': _playerId,
      });
      if (_closed) return;
      if (raw is! Map) return;
      final next = _Media3State.fromMap(raw);
      _initialized = next.initialized;
      _speed = next.speed;
      if (next != _state) {
        _state = next;
        _notify();
      }
      final error = next.error;
      if (error != null) {
        _fail(MediaPlaybackFailure.fromCode(error.code, error.message));
      }
    } on PlatformException catch (error) {
      _fail(_platformFailure(error));
    } on MissingPluginException {
      _fail(
        const MediaPlaybackFailure(
          code: 'MEDIA3_UNAVAILABLE',
          message: '当前平台不支持视频播放器。',
        ),
      );
    } catch (error) {
      _fail(MediaPlaybackFailure(message: error.toString()));
    } finally {
      _polling = false;
    }
  }

  void _fail(MediaPlaybackFailure failure) {
    if (_closed) return;
    _failure = failure;
    _timer?.cancel();
    _timer = null;
    _notify();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> _invoke(String method, [Map<String, Object?>? extra]) async {
    if (_closed) return;
    try {
      await _media3Channel.invokeMethod<Object?>(method, {
        'playerId': _playerId,
        ...?extra,
      });
    } on PlatformException catch (error) {
      _fail(_platformFailure(error));
    } on MissingPluginException {
      _fail(
        const MediaPlaybackFailure(
          code: 'MEDIA3_UNAVAILABLE',
          message: '当前平台不支持视频播放器。',
        ),
      );
    }
  }

  @override
  Future<void> play() async {
    if (_closed) return;
    if (completed) await seek(Duration.zero);
    await _invoke('play');
  }

  @override
  Future<void> pause() => _invoke('pause');

  @override
  Future<void> seek(Duration position) =>
      _invoke('seek', {'positionMs': position.inMilliseconds});

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _invoke('setSpeed', {'speed': speed});
    _notify();
  }

  @override
  Future<void> setVolume(double volume) async {
    await _invoke('setVolume', {'volume': volume.clamp(0.0, 1.0).toDouble()});
  }

  @override
  Future<void> selectAudioTrack(String? id) async {
    await _invoke('selectAudioTrack', {'trackId': id});
    await _pollState();
  }

  @override
  Future<void> selectSubtitleTrack(String? id) async {
    await _invoke('selectSubtitleTrack', {'trackId': id});
    await _pollState();
  }

  @override
  Future<void> addExternalSubtitle({
    required String path,
    required String label,
    String? language,
    String? mimeType,
  }) async {
    await _invoke('addSubtitle', {
      'path': path,
      'label': label,
      'language': language ?? 'und',
      'mimeType': mimeType,
    });
    await _pollState();
  }

  @override
  Future<void> setVideoFilter(VideoFilterSettings filter) async {
    await _invoke('setVideoFilter', {
      'brightness': filter.brightness,
      'contrast': filter.contrast,
      'saturation': filter.saturation,
      'hue': filter.hue,
      'gamma': filter.gamma,
      'sharpen': filter.sharpen,
    });
    await _pollState();
  }

  @override
  Future<void> setEqualizer(VideoEqualizerSettings settings) async {
    await _invoke('setEqualizer', {
      'enabled': settings.enabled,
      'bands': List<double>.of(settings.bands),
    });
    await _pollState();
  }

  @override
  Future<void> setDecoderPreference(VideoDecoderPreference preference) async {
    if (_decoderPreference == preference) return;
    _decoderPreference = preference;
    await _invoke('setDecoderPreference', {'preference': preference.name});
    await _pollState();
    _notify();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _timer = null;
    try {
      await _media3Channel.invokeMethod<Object?>('dispose', {
        'playerId': _playerId,
      });
    } catch (_) {
      // 播放器已随 Activity 销毁时忽略释放错误
    } finally {
      dispose();
    }
  }

  String get contentType => _contentType;
}

class _Media3Error {
  const _Media3Error(this.code, this.message);

  final String code;
  final String message;

  @override
  bool operator ==(Object other) =>
      other is _Media3Error && other.code == code && other.message == message;

  @override
  int get hashCode => Object.hash(code, message);
}

class _Media3State {
  const _Media3State({
    this.initialized = false,
    this.playing = false,
    this.playWhenReady = false,
    this.buffering = false,
    this.completed = false,
    this.equalizerSupported = true,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.bufferedEnd = Duration.zero,
    this.speed = 1,
    this.volume = 1,
    this.aspectRatio,
    this.rotationDegrees = 0,
    this.decoderName = '',
    this.audioTracks = const <MediaAudioTrack>[],
    this.subtitleTracks = const <MediaSubtitleTrack>[],
    this.cues = const <String>[],
    this.cueDetails = const <MediaSubtitleCue>[],
    this.chapters = const <VideoChapter>[],
    this.error,
  });

  final bool initialized;
  final bool playing;
  final bool playWhenReady;
  final bool buffering;
  final bool completed;
  final bool equalizerSupported;
  final Duration position;
  final Duration duration;
  final Duration bufferedEnd;
  final double speed;
  final double volume;
  final double? aspectRatio;
  final int rotationDegrees;
  final String decoderName;
  final List<MediaAudioTrack> audioTracks;
  final List<MediaSubtitleTrack> subtitleTracks;
  final List<String> cues;
  final List<MediaSubtitleCue> cueDetails;
  final List<VideoChapter> chapters;
  final _Media3Error? error;

  static int _int(Object? raw) => raw is num ? raw.toInt() : 0;

  static double _double(Object? raw) => raw is num ? raw.toDouble() : 0;

  static String _string(Object? raw) => raw is String ? raw : '';

  factory _Media3State.fromMap(Map<Object?, Object?> raw) {
    final width = _int(raw['width']);
    final height = _int(raw['height']);
    final aspect = width > 0 && height > 0 ? width / height : null;
    final audioTracks = <MediaAudioTrack>[];
    final rawAudio = raw['audioTracks'];
    if (rawAudio is List) {
      for (final item in rawAudio) {
        if (item is! Map) continue;
        final id = _string(item['id']);
        if (id.isEmpty) continue;
        audioTracks.add(
          MediaAudioTrack(
            id: id,
            label: _string(item['label']),
            language: _string(item['language']),
            codec: _string(item['codec']),
            channels: _int(item['channels']),
            selected: item['selected'] == true,
          ),
        );
      }
    }
    final subtitleTracks = <MediaSubtitleTrack>[];
    final rawSubtitles = raw['subtitleTracks'];
    if (rawSubtitles is List) {
      for (final item in rawSubtitles) {
        if (item is! Map) continue;
        final id = _string(item['id']);
        if (id.isEmpty) continue;
        subtitleTracks.add(
          MediaSubtitleTrack(
            id: id,
            label: _string(item['label']),
            language: _string(item['language']),
            external: item['external'] == true,
            selected: item['selected'] == true,
          ),
        );
      }
    }
    final cues = <String>[];
    final rawCues = raw['cues'];
    if (rawCues is List) {
      for (final item in rawCues) {
        final text = _string(item).trim();
        if (text.isNotEmpty) cues.add(text);
      }
    }
    final cueDetails = <MediaSubtitleCue>[];
    final rawCueDetails = raw['cueDetails'];
    if (rawCueDetails is List) {
      for (final item in rawCueDetails) {
        if (item is! Map) continue;
        final text = _string(item['text']).trim();
        if (text.isEmpty) continue;
        int? color(Object? value) => value is num ? value.toInt() : null;
        cueDetails.add(
          MediaSubtitleCue(
            text: text,
            foregroundColor: color(item['foregroundColor']),
            backgroundColor: color(item['backgroundColor']),
            bold: item['bold'] == true,
            italic: item['italic'] == true,
            underline: item['underline'] == true,
          ),
        );
      }
    }
    final chapters = <VideoChapter>[];
    final rawChapters = raw['chapters'];
    if (rawChapters is List) {
      for (final item in rawChapters) {
        if (item is! Map) continue;
        final start = _int(item['startMs']);
        final end = _int(item['endMs']);
        final title = _string(item['title']).trim();
        if (start < 0 || end <= start) continue;
        chapters.add(
          VideoChapter(
            title: title.isEmpty ? '章节 ${chapters.length + 1}' : title,
            start: Duration(milliseconds: start),
            end: Duration(milliseconds: end),
          ),
        );
      }
    }
    _Media3Error? error;
    final rawError = raw['error'];
    if (rawError is Map) {
      error = _Media3Error(
        _string(rawError['code']),
        _string(rawError['message']),
      );
    }
    int millis(Object? value) => _int(value).clamp(0, 1 << 52).toInt();
    return _Media3State(
      initialized: raw['initialized'] == true,
      playing: raw['playing'] == true,
      playWhenReady: raw.containsKey('playWhenReady')
          ? raw['playWhenReady'] == true
          : raw['playing'] == true,
      buffering: raw['buffering'] == true,
      completed: raw['completed'] == true,
      equalizerSupported: raw['equalizerSupported'] != false,
      position: Duration(milliseconds: millis(raw['positionMs'])),
      duration: Duration(milliseconds: millis(raw['durationMs'])),
      bufferedEnd: Duration(milliseconds: millis(raw['bufferedEndMs'])),
      speed: _double(raw['speed']) <= 0 ? 1 : _double(raw['speed']),
      volume: _double(raw['volume']).clamp(0.0, 1.0).toDouble(),
      aspectRatio: aspect,
      rotationDegrees: _int(raw['rotationDegrees']),
      decoderName: _string(raw['decoderName']),
      audioTracks: List<MediaAudioTrack>.unmodifiable(audioTracks),
      subtitleTracks: List<MediaSubtitleTrack>.unmodifiable(subtitleTracks),
      cues: List<String>.unmodifiable(cues),
      cueDetails: List<MediaSubtitleCue>.unmodifiable(cueDetails),
      chapters: List<VideoChapter>.unmodifiable(chapters),
      error: error,
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! _Media3State) return false;
    if (other.initialized != initialized ||
        other.playing != playing ||
        other.playWhenReady != playWhenReady ||
        other.buffering != buffering ||
        other.completed != completed ||
        other.equalizerSupported != equalizerSupported ||
        other.position != position ||
        other.duration != duration ||
        other.bufferedEnd != bufferedEnd ||
        other.speed != speed ||
        other.volume != volume ||
        other.aspectRatio != aspectRatio ||
        other.rotationDegrees != rotationDegrees ||
        other.decoderName != decoderName ||
        other.error != error) {
      return false;
    }
    return _sameList(other.audioTracks, audioTracks) &&
        _sameList(other.subtitleTracks, subtitleTracks) &&
        _sameList(other.cues, cues) &&
        _sameList(other.cueDetails, cueDetails) &&
        _sameList(other.chapters, chapters);
  }

  @override
  int get hashCode => Object.hash(
    initialized,
    playing,
    playWhenReady,
    buffering,
    completed,
    equalizerSupported,
    position,
    duration,
    bufferedEnd,
    speed,
    volume,
    aspectRatio,
    rotationDegrees,
    decoderName,
    error,
    Object.hashAll(audioTracks),
    Object.hashAll(subtitleTracks),
    Object.hashAll(cues),
    Object.hashAll(cueDetails),
    Object.hashAll(chapters),
  );

  static bool _sameList<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
