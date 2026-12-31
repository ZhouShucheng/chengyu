import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

import '../files/app_files.dart';
import '../network/system_proxy.dart';
import 'media3_video_io.dart';
import 'playback_types.dart';
import 'remote_audio_proxy_io.dart';

const MethodChannel _filesChannel = MethodChannel('chengyu/files');
const MethodChannel _videoFramesChannel = MethodChannel('chengyu/video_frames');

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

/// 原生平台播放实现：视频走 video_player（Android Media3 / iOS AVPlayer），
/// 音频走 just_audio（Android Media3 / iOS AVPlayer）。
class IoPlaybackEngine
    implements
        PlaybackEngine,
        RemoteAudioPlaybackEngine,
        RemoteVideoPlaybackEngine {
  const IoPlaybackEngine({this.proxyResolver});

  final SystemProxyResolver? proxyResolver;

  @override
  bool get supported => true;

  // Android 走自建 Media3 控制层，音轨 / 字幕轨 / 滤镜 / 均衡器常驻可用；
  // iOS 的 video_player 回退没有这些能力。
  @override
  bool get supportsVideoTracks => Platform.isAndroid;

  @override
  bool get supportsVideoEqualizer => Platform.isAndroid;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    if (Platform.isAndroid) {
      if (location.kind == DownloadLocationKind.file) {
        final file = File(location.value);
        if (!await file.exists()) {
          throw StateError('视频文件不存在');
        }
      }
      return Media3VideoController.open(
        uri: location.value,
        contentType: location.isContentUri ? 'content' : 'file',
        location: location,
      );
    }
    final VideoPlayerController inner;
    switch (location.kind) {
      case DownloadLocationKind.file:
        final file = File(location.value);
        if (!await file.exists()) {
          throw StateError('视频文件不存在');
        }
        inner = VideoPlayerController.file(file);
      case DownloadLocationKind.contentUri:
        inner = VideoPlayerController.contentUri(Uri.parse(location.value));
    }
    try {
      await inner.initialize();
    } catch (_) {
      try {
        await inner.dispose();
      } catch (_) {
        // 初始化失败的控制器释放失败不影响错误上报
      }
      rethrow;
    }
    return _VideoPlaybackController(inner, location);
  }

  @override
  Future<MediaPlaybackController> openRemoteVideo(
    RemoteVideoPlaybackSource source,
  ) async {
    final uri = Uri.tryParse(source.url);
    if (uri == null || uri.host != '127.0.0.1' && uri.host != 'localhost') {
      throw const MediaPlaybackFailure(
        code: 'STREAM_URL',
        message: '在线视频流地址无效。',
      );
    }
    if (Platform.isAndroid) {
      return Media3VideoController.open(
        uri: source.url,
        contentType: source.format == RemoteVideoPlaybackFormat.dash
            ? 'remoteDash'
            : 'remoteProgressive',
      );
    }
    final inner = VideoPlayerController.networkUrl(
      uri,
      formatHint: source.format == RemoteVideoPlaybackFormat.dash
          ? VideoFormat.dash
          : VideoFormat.other,
    );
    try {
      await inner.initialize();
    } catch (_) {
      try {
        await inner.dispose();
      } catch (_) {}
      rethrow;
    }
    return _VideoPlaybackController(inner, null);
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) async {
    final player = AudioPlayer();
    try {
      final AudioSource source;
      switch (location.kind) {
        case DownloadLocationKind.file:
          final file = File(location.value);
          if (!await file.exists()) {
            throw StateError('音频文件不存在');
          }
          source = AudioSource.file(file.path);
        case DownloadLocationKind.contentUri:
          source = AudioSource.uri(Uri.parse(location.value));
      }
      await player.setAudioSource(source);
    } catch (_) {
      try {
        await player.dispose();
      } catch (_) {
        // 初始化失败的播放器释放失败不影响错误上报
      }
      rethrow;
    }
    return _AudioPlaybackController(player);
  }

  @override
  Future<MediaPlaybackController> openRemoteAudio(
    RemoteAudioSource source,
  ) async {
    final proxy = await RemoteAudioLoopbackProxy.start(
      source: source,
      proxyResolver: proxyResolver,
    );
    // 关闭 just_audio 自带的不走系统代理通道的明文代理，改由应用自己的
    // 本机回环网关经 SystemHttpClients 按系统代理 / VPN 统一请求并透传真实错误。
    final player = AudioPlayer(useProxyForRequestHeaders: false);
    try {
      await player
          .setAudioSource(AudioSource.uri(proxy.localUri))
          .timeout(const Duration(seconds: 20));
    } catch (error) {
      final upstreamFailure = proxy.lastFailure;
      try {
        await player.dispose();
      } catch (_) {
        // 初始化失败的播放器释放失败不影响错误上报
      }
      await proxy.close();
      throw upstreamFailure ?? _remotePlaybackFailure(error);
    }
    return _AudioPlaybackController(player, proxy: proxy);
  }

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async {
    try {
      if (!location.isContentUri) {
        final file = File(location.value);
        if (!await file.exists()) return null;
        return await file.readAsBytes();
      }
      return await _filesChannel.invokeMethod<Uint8List>('readMediaBytes', {
        'uri': location.value,
      });
    } catch (_) {
      return null;
    }
  }
}

class _VideoPlaybackController extends MediaPlaybackController {
  _VideoPlaybackController(this._inner, this._location) {
    _inner.addListener(_onChanged);
  }

  final VideoPlayerController _inner;
  final DownloadLocation? _location;

  void _onChanged() => notifyListeners();

  @override
  bool get playing => _inner.value.isPlaying;

  @override
  Duration get position => _inner.value.position;

  @override
  Duration get duration => _inner.value.duration;

  @override
  double? get aspectRatio => _inner.value.aspectRatio;

  @override
  double get speed => _inner.value.playbackSpeed;

  @override
  bool get buffering => _inner.value.isBuffering;

  @override
  List<PlaybackBufferedRange> get bufferedRanges => [
    for (final range in _inner.value.buffered)
      PlaybackBufferedRange(start: range.start, end: range.end),
  ];

  @override
  bool get completed => _inner.value.isCompleted;

  @override
  Widget buildVideoView(BuildContext context) => VideoPlayer(_inner);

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
  Future<void> play() async {
    final value = _inner.value;
    if (value.duration > Duration.zero && value.position >= value.duration) {
      await _inner.seekTo(Duration.zero);
    }
    await _inner.play();
  }

  @override
  Future<void> pause() => _inner.pause();

  @override
  Future<void> seek(Duration position) => _inner.seekTo(position);

  @override
  Future<void> setSpeed(double speed) => _inner.setPlaybackSpeed(speed);

  @override
  Future<void> setVolume(double volume) =>
      _inner.setVolume(volume.clamp(0.0, 1.0).toDouble());

  @override
  Future<void> close() async {
    _inner.removeListener(_onChanged);
    try {
      await _inner.dispose();
    } finally {
      dispose();
    }
  }
}

class _AudioPlaybackController extends MediaPlaybackController {
  _AudioPlaybackController(this._player, {this.proxy}) {
    _subscriptions.addAll([
      _player.playerStateStream.listen((_) => notifyListeners()),
      _player.positionStream.listen((_) => notifyListeners()),
      _player.durationStream.listen((_) => notifyListeners()),
      _player.errorStream.listen((error) {
        _failure =
            proxy?.lastFailure ??
            MediaPlaybackFailure.fromCode('${error.code}', error.message ?? '');
        if (!_closed) notifyListeners();
      }),
    ]);
  }

  final AudioPlayer _player;
  final RemoteAudioLoopbackProxy? proxy;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  bool _closed = false;
  MediaPlaybackFailure? _failure;

  @override
  MediaPlaybackFailure? get failure => _failure;

  @override
  bool get playing =>
      _player.playing && _player.processingState != ProcessingState.completed;

  @override
  Duration get position => _player.position;

  @override
  Duration get duration => _player.duration ?? Duration.zero;

  @override
  double get speed => _player.speed;

  @override
  bool get buffering =>
      _player.processingState == ProcessingState.loading ||
      _player.processingState == ProcessingState.buffering;

  @override
  bool get completed => _player.processingState == ProcessingState.completed;

  @override
  Future<void> play() async {
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    // just_audio 的 play() 会等到暂停 / 播完才完成，这里不阻塞调用方；
    // 异步失败通过 errorStream 写入 failure，由播放会话重试或显示错误。
    unawaited(
      _player.play().catchError((Object error, StackTrace stack) {
        _failure = proxy?.lastFailure ?? _remotePlaybackFailure(error);
        if (!_closed) notifyListeners();
      }),
    );
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed.clamp(0.5, 2.0).toDouble());
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume.clamp(0.0, 1.0).toDouble());
    if (!_closed) notifyListeners();
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    try {
      await _player.dispose();
    } finally {
      final loopback = proxy;
      if (loopback != null) {
        await loopback.close();
      }
      dispose();
    }
  }
}

MediaPlaybackFailure _remotePlaybackFailure(Object error) {
  if (error is MediaPlaybackFailure) return error;
  if (error is PlayerException) {
    return MediaPlaybackFailure.fromCode('${error.code}', error.message ?? '');
  }
  if (error is TimeoutException) {
    return MediaPlaybackFailure(
      code: 'TIMEOUT',
      message: error.toString(),
      kind: MediaPlaybackFailureKind.timeout,
    );
  }
  if (error is SocketException || error is HandshakeException) {
    return MediaPlaybackFailure(
      code: 'NETWORK',
      message: error.toString(),
      kind: MediaPlaybackFailureKind.network,
    );
  }
  if (error is HttpException) {
    return MediaPlaybackFailure(
      code: 'HTTP',
      message: error.toString(),
      kind: MediaPlaybackFailureKind.http,
    );
  }
  if (error is PlatformException) {
    return MediaPlaybackFailure.fromCode(error.code, error.message ?? '');
  }
  return MediaPlaybackFailure(message: error.toString());
}

PlaybackEngine createPlaybackEngine() => const IoPlaybackEngine();
