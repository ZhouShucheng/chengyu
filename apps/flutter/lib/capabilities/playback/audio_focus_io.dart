import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';

import 'audio_focus_types.dart';

/// 基于 `audio_session` 的音频焦点实现（Android / iOS 生效，其他平台静默降级）。
class AudioSessionFocusService implements AudioFocusService {
  AudioSessionFocusService();

  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;
  final StreamController<PlaybackInterruption> _interruptions =
      StreamController<PlaybackInterruption>.broadcast();
  final StreamController<void> _noisy = StreamController<void>.broadcast();
  bool _configured = false;

  @override
  Future<void> configure() async {
    if (_configured) return;
    _configured = true;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      _interruptionSub = session.interruptionEventStream.listen((event) {
        var kind = switch (event.type) {
          AudioInterruptionType.pause => PlaybackInterruptionKind.pause,
          AudioInterruptionType.duck => PlaybackInterruptionKind.duck,
          AudioInterruptionType.unknown => PlaybackInterruptionKind.unknown,
        };
        // audio_session 在 iOS 把打断开始标为 unknown；按“可恢复打断”处理，
        // 结束事件若没有 shouldResume 仍是 unknown，不会自动恢复。
        if (event.begin &&
            event.type == AudioInterruptionType.unknown &&
            Platform.isIOS) {
          kind = PlaybackInterruptionKind.pause;
        }
        _interruptions.add(
          PlaybackInterruption(begin: event.begin, kind: kind),
        );
      });
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        _noisy.add(null);
      });
    } catch (_) {
      // 平台不支持音频会话时静默保持不可用
    }
  }

  @override
  Stream<PlaybackInterruption> get interruptions => _interruptions.stream;

  @override
  Stream<void> get becomingNoisy => _noisy.stream;

  @override
  Future<void> dispose() async {
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    _interruptionSub = null;
    _noisySub = null;
    await _interruptions.close();
    await _noisy.close();
  }
}

AudioFocusService createAudioFocusService() => AudioSessionFocusService();
