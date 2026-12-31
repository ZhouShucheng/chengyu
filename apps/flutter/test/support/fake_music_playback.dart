import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';

class FakeMusicController extends MediaPlaybackController {
  FakeMusicController({
    required this.location,
    this.duration = const Duration(minutes: 1),
  });

  final DownloadLocation location;
  @override
  Duration duration;

  bool _playing = false;
  bool _completed = false;
  final bool _buffering = false;
  bool _closed = false;
  Duration _position = Duration.zero;
  double _speed = 1.0;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seeks = [];
  final List<double> speedCalls = [];
  final List<double> volumeCalls = [];
  bool failPlay = false;
  MediaPlaybackFailure? _failure;

  bool get closed => _closed;

  @override
  MediaPlaybackFailure? get failure => _failure;

  @override
  bool get playing => _playing;

  @override
  Duration get position => _position;

  @override
  double get speed => _speed;

  @override
  bool get buffering => _buffering;

  @override
  bool get completed => _completed;

  @override
  Future<void> play() async {
    if (failPlay) throw StateError('play failed');
    playCalls += 1;
    if (_completed) {
      _completed = false;
      _position = Duration.zero;
    }
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    pauseCalls += 1;
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _position = position;
    if (_position < duration) _completed = false;
    notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    speedCalls.add(speed);
    notifyListeners();
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeCalls.add(volume);
    notifyListeners();
  }

  @override
  Widget buildVideoView(BuildContext context) => const SizedBox.shrink();

  void setPosition(Duration position) {
    _position = position;
    notifyListeners();
  }

  void complete() {
    _playing = false;
    _completed = true;
    _position = duration;
    notifyListeners();
  }

  void failAsync([
    MediaPlaybackFailure failure = const MediaPlaybackFailure(),
  ]) {
    _failure = failure;
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _playing = false;
    dispose();
  }
}

class FakeMusicPlaybackEngine
    implements PlaybackEngine, RemoteAudioPlaybackEngine {
  FakeMusicPlaybackEngine({
    this.supported = true,
    this.duration = const Duration(minutes: 1),
  });

  @override
  final bool supported;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

  Duration duration;
  final Map<String, FakeMusicController> opened = {};
  final List<String> openedOrder = [];
  final Map<String, FakeMusicController> remoteOpened = {};
  final List<String> remoteOpenedOrder = [];
  final List<RemoteAudioSource> remoteSources = [];
  final Set<String> failLocations = {};
  final Set<String> failRemoteUrls = {};
  final Map<String, MediaPlaybackFailure> remoteOpenFailures = {};
  final Map<String, Uint8List?> images = {};

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) async {
    if (failLocations.contains(location.value)) {
      throw StateError('missing audio');
    }
    final controller = FakeMusicController(
      location: location,
      duration: duration,
    );
    opened[location.value] = controller;
    openedOrder.add(location.value);
    return controller;
  }

  @override
  Future<MediaPlaybackController> openRemoteAudio(
    RemoteAudioSource source,
  ) async {
    remoteSources.add(source);
    final failure = remoteOpenFailures[source.url];
    if (failure != null) throw failure;
    if (failRemoteUrls.contains(source.url)) {
      throw StateError('remote audio failed');
    }
    final controller = FakeMusicController(
      location: DownloadLocation.file(source.url),
      duration: duration,
    );
    remoteOpened[source.url] = controller;
    remoteOpenedOrder.add(source.url);
    return controller;
  }

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) =>
      Future.error(StateError('video not used'));

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async =>
      images[location.value];
}

class FakeAudioFocusService implements AudioFocusService {
  final StreamController<PlaybackInterruption> interruptionController =
      StreamController<PlaybackInterruption>.broadcast();
  final StreamController<void> noisyController =
      StreamController<void>.broadcast();
  bool disposed = false;

  @override
  Future<void> configure() async {}

  @override
  Stream<PlaybackInterruption> get interruptions =>
      interruptionController.stream;

  @override
  Stream<void> get becomingNoisy => noisyController.stream;

  void interrupt(PlaybackInterruptionKind kind, {bool begin = true}) {
    interruptionController.add(PlaybackInterruption(begin: begin, kind: kind));
  }

  void noisy() {
    noisyController.add(null);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await interruptionController.close();
    await noisyController.close();
  }
}
