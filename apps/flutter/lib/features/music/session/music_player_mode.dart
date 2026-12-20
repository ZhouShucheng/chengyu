import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/files/app_files.dart';

/// 全屏音乐播放器的听歌模式：经典唱机（QQ 音乐式）或仿汽水竖向滑动。
enum MusicPlayerMode {
  classic('经典模式'),
  soda('仿汽水音乐');

  const MusicPlayerMode(this.label);

  final String label;

  static MusicPlayerMode? parse(Object? raw) {
    final text = '${raw ?? ''}'.trim().toLowerCase();
    return switch (text) {
      'classic' || '经典模式' || '经典' => MusicPlayerMode.classic,
      'soda' || '仿汽水模式' || '仿汽水音乐' || '汽水模式' || '汽水' => MusicPlayerMode.soda,
      _ => null,
    };
  }
}

/// 听歌模式持久化：只保存在本机，读写失败静默降级。
abstract interface class MusicPlayerModeStore {
  Future<MusicPlayerMode?> load();

  Future<void> save(MusicPlayerMode mode);
}

/// `<support>/music-player-mode.json`。
class JsonMusicPlayerModeStore implements MusicPlayerModeStore {
  JsonMusicPlayerModeStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-player-mode.json';

  @override
  Future<MusicPlayerMode?> load() async {
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return MusicPlayerMode.parse(decoded['mode']);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(MusicPlayerMode mode) async {
    try {
      await _files.writeText(
        await _filePath(),
        jsonEncode({'mode': mode.name}),
      );
    } catch (_) {
      // 写失败不影响当前选择
    }
  }
}

/// 测试与内存场景使用。
class MemoryMusicPlayerModeStore implements MusicPlayerModeStore {
  MemoryMusicPlayerModeStore([this.mode]);

  MusicPlayerMode? mode;

  @override
  Future<MusicPlayerMode?> load() async => mode;

  @override
  Future<void> save(MusicPlayerMode value) async {
    mode = value;
  }
}

/// 全局听歌模式状态：默认经典模式；切换立即生效并持久化。
class MusicPlayerModeController extends ChangeNotifier {
  MusicPlayerModeController({
    MusicPlayerModeStore? store,
    MusicPlayerMode initial = MusicPlayerMode.classic,
  }) : _store = store ?? MemoryMusicPlayerModeStore(),
       _mode = initial;

  final MusicPlayerModeStore _store;
  MusicPlayerMode _mode;
  bool _disposed = false;

  MusicPlayerMode get mode => _mode;

  bool get isSoda => _mode == MusicPlayerMode.soda;

  Future<void> init() async {
    final loaded = await _store.load();
    if (_disposed || loaded == null || loaded == _mode) return;
    _mode = loaded;
    notifyListeners();
  }

  Future<void> setMode(MusicPlayerMode mode) async {
    if (_disposed || mode == _mode) return;
    _mode = mode;
    notifyListeners();
    await _store.save(mode);
  }

  Future<void> toggle() =>
      setMode(isSoda ? MusicPlayerMode.classic : MusicPlayerMode.soda);

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 把听歌模式控制器提供给全屏播放页、音乐 tab 与侧边栏。
class MusicPlayerModeScope
    extends InheritedNotifier<MusicPlayerModeController> {
  const MusicPlayerModeScope({
    super.key,
    required MusicPlayerModeController controller,
    required super.child,
  }) : super(notifier: controller);

  static MusicPlayerModeController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<MusicPlayerModeScope>()
      ?.notifier;

  static MusicPlayerModeController of(BuildContext context) =>
      maybeOf(context) ??
      (throw FlutterError('MusicPlayerModeScope not found in context'));
}
