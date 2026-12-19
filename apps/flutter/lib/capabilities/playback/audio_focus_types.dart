/// 音频焦点 / 系统打断事件类型。
enum PlaybackInterruptionKind { pause, duck, unknown }

class PlaybackInterruption {
  const PlaybackInterruption({required this.begin, required this.kind});

  final bool begin;
  final PlaybackInterruptionKind kind;
}

/// 音乐播放器需要的系统音频焦点与耳机拔出事件。
///
/// 具体插件（`audio_session`）只收敛在能力层；测试与不支持平台使用空实现。
abstract interface class AudioFocusService {
  Future<void> configure();

  Stream<PlaybackInterruption> get interruptions;

  Stream<void> get becomingNoisy;

  Future<void> dispose();
}

/// 不产生任何事件的实现：测试与缺少音频会话能力的平台使用。
class NoopAudioFocusService implements AudioFocusService {
  const NoopAudioFocusService();

  @override
  Future<void> configure() async {}

  @override
  Stream<PlaybackInterruption> get interruptions => const Stream.empty();

  @override
  Stream<void> get becomingNoisy => const Stream.empty();

  @override
  Future<void> dispose() async {}
}
