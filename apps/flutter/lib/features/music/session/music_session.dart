import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/playback/audio_focus.dart';
import '../../../capabilities/playback/playback.dart';
import 'music_format.dart';
import 'music_online_cache_controller.dart';
import 'music_progress_store.dart';
import 'music_recent_controller.dart';
import 'music_recent_store.dart';
import 'music_session_store.dart';
import 'music_taste_controller.dart';
import 'music_taste_store.dart';
import 'music_track.dart';

const _resumeThreshold = Duration(seconds: 5);
const _progressTick = Duration(seconds: 5);
const _noticeDelay = Duration(milliseconds: 2500);

String _playbackFailureMessage(MediaPlaybackFailure failure) {
  return switch (failure.kind) {
    MediaPlaybackFailureKind.network => '网络连接失败，请检查网络后重试',
    MediaPlaybackFailureKind.timeout => '网络连接超时，请检查网络后重试',
    MediaPlaybackFailureKind.http => '音频地址无法访问，请切换网络后重试',
    MediaPlaybackFailureKind.format => '音频格式暂不支持播放',
    MediaPlaybackFailureKind.protectedContent => '该音频受保护，暂不支持播放',
    MediaPlaybackFailureKind.unknown => '音频加载失败，请稍后重试',
  };
}

class _ProgressPayload {
  const _ProgressPayload({
    required this.key,
    required this.clear,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final String key;
  final bool clear;
  final Duration position;
  final Duration duration;
}

/// 应用内全局音乐播放会话：队列、播放状态、循环 / 随机、倍速、续播与持久化。
///
/// 不依赖任何页面或下载历史；页面只观察状态并调用控制方法。
class MusicPlaybackSession extends ChangeNotifier with WidgetsBindingObserver {
  MusicPlaybackSession({
    required this.engine,
    MusicProgressStore? progressStore,
    MusicSessionStore? sessionStore,
    MusicRecentStore? recentStore,
    MusicRecentController? recentController,
    AudioFocusService? audioFocus,
    Random? random,
    MusicTasteStore? tasteStore,
    MusicTasteController? tasteController,
    this.onlineCache,
    this.snapshotEnabled = true,
  }) : _progress = progressStore ?? JsonMusicProgressStore(),
       _store = sessionStore ?? JsonMusicSessionStore(),
       _recent = recentController ?? MusicRecentController(store: recentStore),
       _ownsRecent = recentController == null,
       _focus = audioFocus ?? createAudioFocusService(),
       _random = random ?? Random(),
       _ownsTaste = tasteController == null,
       taste = tasteController ?? MusicTasteController(store: tasteStore) {
    _recent.addListener(_onRecentChanged);
    _attachLifecycle();
  }

  final PlaybackEngine engine;
  final MusicProgressStore _progress;
  final MusicSessionStore _store;
  final MusicRecentController _recent;
  final bool _ownsRecent;
  final AudioFocusService _focus;
  final Random _random;
  final bool _ownsTaste;

  /// 本地收藏、歌单与播放统计（本地推荐口味信号）。
  final MusicTasteController taste;

  /// 是否读写会话快照（`music-session.json`）；仿汽水模式下普通播放器关闭它。
  bool snapshotEnabled;

  /// 当前会话使用的逐曲进度存储（两个会话可共享同一实例）。
  MusicProgressStore get progressStore => _progress;

  /// 当前会话使用的最近播放控制器（两个会话可共享同一实例）。
  MusicRecentController get recent => _recent;

  /// 在线缓存控制器（两个会话共享）；为空时不缓存在线歌曲。
  final MusicOnlineCacheController? onlineCache;

  /// 在线推荐歌曲的播放地址刷新回调（由推荐控制器注入）；返回更新后的曲目，
  /// 失败返回 null 或抛错。没有回调时直接使用曲目里已有的地址。
  Future<MusicTrack?> Function(MusicTrack track)? refreshRemoteTrack;

  final List<MusicTrack> _queue = [];
  final List<int> _queueIds = [];
  int _nextQueueId = 1;
  int _index = 0;

  /// 仿汽水推荐流的滑动窗口队列：队列保留历史前缀，当前播放列表是当前曲及之后。
  bool _feedMode = false;

  /// 当前队列是否来自上次会话快照恢复；仿汽水 tab 进入时应丢弃它并重新生成推荐流。
  bool _restoredFromSnapshot = false;

  /// 队列操作代次：防止启动时异步读取旧快照晚于新队列操作后把旧状态恢复回来。
  int _queueEpoch = 0;

  /// 开启随机前的原队列与当前下标；关闭随机时恢复。
  List<MusicTrack>? _originalQueue;
  int? _originalIndex;

  MediaPlaybackController? _controller;
  int _token = 0;
  bool _loading = false;
  String? _error;
  String? _remoteError;

  /// 在线播放失败时客户端能做的下一步；默认只需重试。
  MusicPlaybackErrorAction _remoteErrorAction = MusicPlaybackErrorAction.none;
  bool _playbackRecoveryAvailable = false;
  MediaPlaybackController? _failedController;

  /// 全局倍速（持久化到会话快照）。
  double _speed = 1.0;

  /// 仅当前曲目生效的临时倍速（不持久化，切歌后失效）。
  double? _trackSpeed;
  String? _trackSpeedKey;
  MusicRepeatMode _repeatMode = MusicRepeatMode.off;
  bool _shuffle = false;
  bool _completedHandled = false;
  bool _currentPlayCounted = false;
  Duration _lastPosition = Duration.zero;
  String? _notice;
  bool _disposed = false;

  Timer? _saveTimer;
  Timer? _progressTimer;
  Timer? _noticeTimer;
  Future<void> _ioChain = Future<void>.value();

  StreamSubscription<PlaybackInterruption>? _interruptionSub;
  StreamSubscription<void>? _noisySub;
  bool _observerAttached = false;
  bool _resumeAfterInterruption = false;
  bool _ducked = false;

  // ---- 状态读取 ----

  List<MusicTrack> get queue => List.unmodifiable(_queue);

  /// 当前播放列表：仿汽水推荐流为「当前曲 + 后续歌曲」（不含已滑走的历史），
  /// 普通队列为完整队列。
  List<MusicTrack> get activeQueue => _feedMode
      ? List.unmodifiable(_queue.sublist(_index.clamp(0, _queue.length)))
      : queue;

  /// 当前播放列表在完整会话队列中的起始下标。
  int get activeQueueStart => _feedMode ? _index : 0;

  /// 当前播放列表长度（仿汽水推荐流下滑回看历史时会增长）。
  int get activeQueueLength => _feedMode
      ? (_queue.length - _index).clamp(0, _queue.length)
      : _queue.length;

  /// 当前曲在完整会话队列中的唯一键；同一曲在历史与当前列表重复出现时带出现序号。
  String queueEntryKeyAt(int index) {
    final track = _queue[index];
    var count = 0;
    for (final item in _queue) {
      if (item.progressKey == track.progressKey) count += 1;
    }
    if (count <= 1) return track.progressKey;
    final id = index >= 0 && index < _queueIds.length
        ? _queueIds[index]
        : index;
    return '${track.progressKey}#$id';
  }

  /// 最近成功播放过的曲目（最新在前，最多由音乐设置决定）。
  List<MusicTrack> get recentTracks => _recent.tracks;

  int get index => _index;

  bool get hasTrack => _queue.isNotEmpty;

  /// 当前队列是否是在线推荐流（含在线曲目）；推荐流固定顺序播放、不落盘。
  bool get isRecommendationQueue =>
      _queue.isNotEmpty && _queue.any((track) => track.isRemote);

  /// 当前队列是否为仿汽水推荐流的滑动窗口队列（本地 / 在线来源共用）。
  bool get isFeedQueue => _feedMode && _queue.isNotEmpty;

  /// 当前队列是否由上次 app 会话快照恢复（尚未被本次新播放替换）。
  bool get restoredFromSnapshot => _restoredFromSnapshot;

  MusicTrack? get currentTrack {
    if (_queue.isEmpty) return null;
    final safe = _index.clamp(0, _queue.length - 1);
    return _queue[safe];
  }

  bool get loading => _loading;

  String? get error => _error;

  /// 当前错误对应的操作提示；`platformLogin` 时播放器显示「去设置」。
  MusicPlaybackErrorAction get errorAction => _remoteErrorAction;

  String? get notice => _notice;

  bool get playing => _controller?.playing ?? false;

  bool get buffering => _controller?.buffering ?? false;

  Duration get position => _controller?.position ?? _lastPosition;

  Duration get duration {
    final current = _controller?.duration;
    if (current != null && current > Duration.zero) return current;
    return currentTrack?.duration ?? Duration.zero;
  }

  /// 当前实际生效倍速：有匹配当前曲目的临时倍速时优先。
  double get speed =>
      _trackSpeed != null && _trackSpeedKey == currentTrack?.progressKey
      ? _trackSpeed!
      : _speed;

  /// 全局倍速（写入会话快照、应用于全部音乐）。
  double get globalSpeed => _speed;

  /// 当前倍速是否已应用到全部音乐（否则仅当前曲目临时生效）。
  bool get speedAppliesToAll =>
      _trackSpeed == null || _trackSpeedKey != currentTrack?.progressKey;

  MusicRepeatMode get repeatMode => _repeatMode;

  bool get shuffle => _shuffle;

  /// 播放页单按钮使用的四档播放模式视图。
  MusicPlayMode get playMode {
    if (_shuffle) return MusicPlayMode.shuffle;
    return switch (_repeatMode) {
      MusicRepeatMode.off => MusicPlayMode.sequential,
      MusicRepeatMode.all => MusicPlayMode.repeatAll,
      MusicRepeatMode.one => MusicPlayMode.repeatOne,
    };
  }

  // ---- 生命周期与音频焦点 ----

  void _attachLifecycle() {
    try {
      WidgetsBinding.instance.addObserver(this);
      _observerAttached = true;
    } catch (_) {
      // 纯 Dart 环境没有 WidgetsBinding
    }
    unawaited(_focus.configure());
    _interruptionSub = _focus.interruptions.listen(_onInterruption);
    _noisySub = _focus.becomingNoisy.listen((_) {
      if (playing) unawaited(pause());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.inactive &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden) {
      return;
    }
    if (playing) unawaited(pause());
  }

  void _onInterruption(PlaybackInterruption event) {
    if (_disposed) return;
    if (event.begin) {
      switch (event.kind) {
        case PlaybackInterruptionKind.duck:
          if (playing) {
            _ducked = true;
            unawaited(_applyDuck(true));
          }
        case PlaybackInterruptionKind.pause:
          if (playing) {
            _resumeAfterInterruption = true;
            unawaited(_pauseInternal(keepInterruptionFlag: true));
          }
        case PlaybackInterruptionKind.unknown:
          // 永久失去音频焦点：暂停且不自动恢复。
          _resumeAfterInterruption = false;
          if (playing) unawaited(_pauseInternal());
      }
      return;
    }
    switch (event.kind) {
      case PlaybackInterruptionKind.duck:
        if (_ducked) {
          _ducked = false;
          unawaited(_applyDuck(false));
        }
      case PlaybackInterruptionKind.pause:
        if (_resumeAfterInterruption && hasTrack && !_disposed) {
          _resumeAfterInterruption = false;
          unawaited(play());
        }
      case PlaybackInterruptionKind.unknown:
        _resumeAfterInterruption = false;
    }
  }

  Future<void> _applyDuck(bool ducked) async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setVolume(ducked ? 0.25 : 1.0);
    } catch (_) {
      // 平台不支持音量时不强求
    }
  }

  // ---- 初始化恢复 ----

  /// 读取上次会话快照，恢复为暂停态并停在保存的位置，不自动出声。
  ///
  /// 会话快照关闭时（仿汽水模式下的普通播放器）不恢复旧队列，并清理旧快照。
  Future<void> init() async {
    if (_disposed) return;
    final epoch = _queueEpoch;
    await taste.ensureLoaded();
    if (_disposed) return;
    await _loadRecent();
    if (_disposed || _queue.isNotEmpty) return;
    if (!snapshotEnabled) {
      try {
        await _store.clear();
      } catch (_) {
        // 清理旧快照失败不影响使用
      }
      return;
    }
    final snapshot = await _store.load();
    if (_disposed ||
        snapshot == null ||
        _queue.isNotEmpty ||
        _queueEpoch != epoch) {
      return;
    }
    _feedMode = false;
    _restoredFromSnapshot = true;
    _queue
      ..clear()
      ..addAll(snapshot.queue);
    _resetQueueIds();
    _index = snapshot.index.clamp(0, _queue.length - 1);
    _speed = snapshot.speed;
    _trackSpeed = null;
    _trackSpeedKey = null;
    _repeatMode = snapshot.repeatMode;
    _shuffle = snapshot.shuffle;
    if (_shuffle && snapshot.originalQueue != null) {
      _originalQueue = List<MusicTrack>.of(snapshot.originalQueue!);
      _originalIndex = snapshot.originalIndex;
    } else {
      _originalQueue = null;
      _originalIndex = null;
    }
    _lastPosition = snapshot.position;
    notifyListeners();
    await _openCandidates(
      [_index],
      autoPlay: false,
      startPosition: snapshot.position,
      showResumeNotice: false,
      persistPrevious: false,
    );
  }

  // ---- 队列操作 ----

  Future<void> playQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    bool autoPlay = true,
  }) async {
    if (_disposed || tracks.isEmpty) return;
    // 离开推荐流回到普通队列时回到顺序播放，避免沿用推荐流的单曲循环。
    if (_feedMode) _repeatMode = MusicRepeatMode.off;
    _feedMode = false;
    await _startQueue(tracks, startIndex: startIndex, autoPlay: autoPlay);
  }

  Future<void> _startQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    bool autoPlay = true,
  }) async {
    if (_disposed || tracks.isEmpty) return;
    _queueEpoch += 1;
    _restoredFromSnapshot = false;
    _recordSkipIfEarly();
    final source = List<MusicTrack>.of(tracks);
    final selected = startIndex.clamp(0, source.length - 1);
    final oldPayload = _captureProgress();
    if (oldPayload != null) _enqueuePayload(oldPayload);
    _cancelSaveTimer();
    _clearNotice();

    final selectedTrack = source[selected];
    _queue.clear();
    _queueIds.clear();
    if (_shuffle) {
      _originalQueue = List<MusicTrack>.of(source);
      _originalIndex = selected;
      final rest = List<MusicTrack>.of(source)..removeAt(selected);
      rest.shuffle(_random);
      _queue.add(selectedTrack);
      _queue.addAll(rest);
      _resetQueueIds();
      _index = 0;
    } else {
      _originalQueue = null;
      _originalIndex = null;
      _queue.addAll(source);
      _resetQueueIds();
      _index = selected;
    }
    _error = null;
    _loading = false;
    _lastPosition = Duration.zero;
    _completedHandled = false;
    notifyListeners();
    await _openCandidates(
      [_index],
      autoPlay: autoPlay,
      showResumeNotice: true,
      persistPrevious: false,
    );
  }

  /// 用仿汽水推荐流替换当前队列：固定顺序播放、不随机、不循环回绕，
  /// 初始只放首批推荐；后续由控制器按滑动窗口追加。不写本地会话快照。
  ///
  /// [autoPlay] 为 false 时只加载首批并停在第一首，等用户点播放。
  Future<void> playFeedQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
    bool autoPlay = true,
  }) async {
    if (_disposed || tracks.isEmpty) return;
    _feedMode = true;
    _shuffle = false;
    // 推荐流只保留两态：默认顺序播放，用户在本次 app 内选过单曲循环就保留。
    if (_repeatMode != MusicRepeatMode.one) {
      _repeatMode = MusicRepeatMode.off;
    }
    _originalQueue = null;
    _originalIndex = null;
    _cancelSaveTimer();
    _ioChain = _ioChain
        .then((_) async {
          try {
            await _store.clear();
          } catch (_) {
            // 清空旧本地快照失败不影响推荐播放
          }
        })
        .catchError((_) {});
    await _startQueue(tracks, startIndex: startIndex, autoPlay: autoPlay);
  }

  /// 兼容旧调用：推荐流现在统一使用滑动窗口队列。
  Future<void> playRecommendationQueue(
    List<MusicTrack> tracks, {
    int startIndex = 0,
  }) => playFeedQueue(tracks, startIndex: startIndex);

  /// 推荐流追加到队尾：不打断当前播放，不改变当前下标。
  ///
  /// 仿汽水推荐流只与当前播放列表去重（允许历史前缀里出现同一首歌的旧位置）；
  /// [allowActiveDuplicates] 仅用于本地只有一首歌时循环补歌。
  /// [continueIfCompleted] 为 true 时，如果当前曲刚好在追加前自然播完停在队尾，
  /// 追加后自动开始下一首。
  Future<void> appendToQueue(
    List<MusicTrack> tracks, {
    bool continueIfCompleted = false,
    bool allowActiveDuplicates = false,
  }) async {
    if (_disposed || tracks.isEmpty) return;
    final seen = _feedMode
        ? _queue
              .sublist(_index.clamp(0, _queue.length))
              .map((track) => track.progressKey)
              .toSet()
        : _queue.map((track) => track.progressKey).toSet();
    final added = <MusicTrack>[];
    for (final track in tracks) {
      if (allowActiveDuplicates || seen.add(track.progressKey)) {
        added.add(track);
      }
    }
    if (added.isEmpty) return;
    if (_queue.isEmpty) {
      if (_feedMode) {
        await playFeedQueue(added);
      } else {
        await playRecommendationQueue(added);
      }
      return;
    }
    final oldLength = _queue.length;
    final wasCompleted = _completedHandled;
    _queue.addAll(added);
    for (var i = 0; i < added.length; i += 1) {
      _queueIds.add(_nextQueueId++);
    }
    if (_originalQueue != null) _originalQueue!.addAll(added);
    notifyListeners();
    if (continueIfCompleted &&
        wasCompleted &&
        _index == oldLength - 1 &&
        oldLength < _queue.length &&
        !_loading) {
      await _openCandidates([oldLength], autoPlay: true, showSkipNotice: true);
    }
  }

  /// 把曲目插到当前曲目后面；没有当前队列时直接开始播放。
  Future<void> playNext(MusicTrack track) async {
    if (_disposed) return;
    if (_queue.isEmpty) {
      await playQueue([track], startIndex: 0);
      return;
    }
    final current = currentTrack;
    if (current == track) return;
    final existing = _queue.indexOf(track);
    if (existing >= 0) {
      if (existing == _index) return;
      _queue.removeAt(existing);
      _queueIds.removeAt(existing);
      if (existing < _index) _index -= 1;
      _queue.insert(_index + 1, track);
      _queueIds.insert(_index + 1, _nextQueueId++);
    } else {
      _queue.insert(_index + 1, track);
      _queueIds.insert(_index + 1, _nextQueueId++);
    }
    if (_shuffle && _originalQueue != null) {
      _originalQueue!.removeWhere((item) => item == track);
      final currentAt = _originalQueue!.indexOf(current!);
      if (currentAt >= 0) {
        _originalQueue!.insert(currentAt + 1, track);
      } else {
        _originalQueue!.insert(0, track);
      }
    }
    _persistNow();
    notifyListeners();
  }

  void removeAt(int index) {
    if (_disposed || index < 0 || index >= _queue.length) return;
    if (index == _index) return; // 当前曲不可移除
    final removed = _queue.removeAt(index);
    if (index < _queueIds.length) _queueIds.removeAt(index);
    if (index < _index) _index -= 1;
    if (_shuffle && _originalQueue != null) {
      _originalQueue!.removeWhere((item) => item == removed);
      if (_originalQueue!.isEmpty) {
        _originalQueue = null;
        _originalIndex = null;
      }
    }
    _persistNow();
    notifyListeners();
  }

  /// 调整待播曲目顺序；[newIndex] 是移除旧项后要插入的最终位置。
  ///
  /// 返回是否真的发生了移动，供调用方决定是否播放落位反馈。
  bool reorderUpcoming(int oldIndex, int newIndex) {
    if (_disposed || oldIndex <= _index || oldIndex >= _queue.length) {
      return false;
    }
    var target = newIndex;
    final maxIndex = _queue.length - 1;
    if (target <= _index) target = _index + 1;
    if (target > maxIndex) target = maxIndex;
    if (target == oldIndex) return false;
    final track = _queue.removeAt(oldIndex);
    final id = oldIndex < _queueIds.length
        ? _queueIds.removeAt(oldIndex)
        : _nextQueueId++;
    _queue.insert(target, track);
    _queueIds.insert(target.clamp(0, _queueIds.length), id);
    _persistNow();
    notifyListeners();
    return true;
  }

  // ---- 播放控制 ----

  Future<void> togglePlay() async {
    if (playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) {
      if (_error != null) await retry();
      return;
    }
    try {
      if (controller.completed) {
        await controller.seek(Duration.zero);
        _lastPosition = Duration.zero;
      }
      _completedHandled = false;
      await controller.play();
    } catch (_) {
      final track = currentTrack;
      if (track?.isRemote == true && _playbackRecoveryAvailable) {
        _playbackRecoveryAvailable = false;
        unawaited(
          _openCandidates(
            [_index],
            autoPlay: true,
            forceRefreshRemote: true,
            allowFailureRecovery: false,
            persistPrevious: false,
            showResumeNotice: false,
          ),
        );
        return;
      }
      _setFailure();
      return;
    }
    final track = currentTrack;
    if (track != null) {
      await _recordRecent(track);
      _recordPlayStartIfNeeded(track);
      _notifyOnlineCacheStarted(
        track,
        fromCache: onlineCache?.isCached(track) ?? false,
      );
    }
    _resumeAfterInterruption = false;
    notifyListeners();
    _persistNow();
  }

  Future<void> pause() => _pauseInternal();

  Future<void> _pauseInternal({bool keepInterruptionFlag = false}) async {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.pause();
    } catch (_) {
      // 暂停失败保持当前状态
    }
    if (!keepInterruptionFlag) _resumeAfterInterruption = false;
    notifyListeners();
    await _persistNow();
  }

  Future<void> seek(Duration target) async {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) return;
    final total = duration;
    var ms = target.inMilliseconds;
    if (ms < 0) ms = 0;
    if (total > Duration.zero && ms > total.inMilliseconds) {
      ms = total.inMilliseconds;
    }
    final clamped = Duration(milliseconds: ms);
    try {
      await controller.seek(clamped);
      _completedHandled = false;
      _lastPosition = clamped;
    } catch (_) {
      return;
    }
    if (clamped <= Duration.zero) {
      final track = currentTrack;
      if (track != null) {
        _enqueuePayload(_ProgressPayload(key: track.progressKey, clear: true));
      }
    }
    notifyListeners();
    await _persistNow();
  }

  Future<void> skipNext() async {
    if (_disposed || _queue.isEmpty) return;
    if (_index < _queue.length - 1) {
      _recordSkipIfEarly();
      await _openCandidates([_index + 1], autoPlay: true);
      return;
    }
    // 推荐流到末尾不回到整段历史，交给滑动窗口继续补歌。
    if (!_feedMode && _repeatMode != MusicRepeatMode.off && _queue.isNotEmpty) {
      _recordSkipIfEarly();
      await _openCandidates([0], autoPlay: true);
    }
  }

  Future<void> skipPrevious() async {
    if (_disposed || _queue.isEmpty) return;
    final controller = _controller;
    if (controller != null &&
        !controller.completed &&
        controller.position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    if (_index > 0) {
      _recordSkipIfEarly();
      await _openCandidates([_index - 1], autoPlay: true);
      return;
    }
    // 推荐流第一首已是最早的历史，不再跳到整段队列末尾。
    if (!_feedMode && _repeatMode != MusicRepeatMode.off && _queue.length > 1) {
      _recordSkipIfEarly();
      await _openCandidates([_queue.length - 1], autoPlay: true);
      return;
    }
    await seek(Duration.zero);
  }

  Future<void> jumpTo(int index) async {
    if (_disposed || index < 0 || index >= _queue.length) return;
    if (index == _index && _controller != null && _error == null) return;
    _recordSkipIfEarly();
    await _openCandidates([index], autoPlay: true);
  }

  Future<void> retry() async {
    if (_disposed || _queue.isEmpty) return;
    final remote = currentTrack?.isRemote == true && _error != null;
    await _openCandidates([_index], autoPlay: true, forceRefreshRemote: remote);
  }

  Future<void> setSpeed(
    double value, {
    bool applyToAll = true,
    bool persist = true,
  }) async {
    final speed = value.clamp(0.5, 2.0).toDouble();
    if (applyToAll) {
      _speed = speed;
      _trackSpeed = null;
      _trackSpeedKey = null;
    } else {
      _trackSpeed = speed;
      _trackSpeedKey = currentTrack?.progressKey;
    }
    final controller = _controller;
    if (controller != null) {
      try {
        await controller.setSpeed(speed);
      } catch (_) {
        // 平台不支持倍速时保留偏好
      }
    }
    if (applyToAll && persist) _persistNow();
    notifyListeners();
  }

  void cycleRepeatMode() {
    _repeatMode = _repeatMode.next;
    _persistNow();
    notifyListeners();
  }

  /// 顺序播放 → 列表循环 → 单曲循环 → 随机播放 → 顺序播放。
  void cyclePlayMode() {
    final next = playMode.next;
    final wantShuffle = next == MusicPlayMode.shuffle;
    if (wantShuffle != _shuffle) toggleShuffle();
    _repeatMode = switch (next) {
      MusicPlayMode.sequential => MusicRepeatMode.off,
      MusicPlayMode.repeatAll => MusicRepeatMode.all,
      MusicPlayMode.repeatOne => MusicRepeatMode.one,
      MusicPlayMode.shuffle => MusicRepeatMode.all,
    };
    _persistNow();
    notifyListeners();
  }

  /// 仿汽水推荐流只有两态：顺序播放 ⇄ 单曲循环。
  void cycleFeedPlayMode() {
    _repeatMode = _repeatMode == MusicRepeatMode.one
        ? MusicRepeatMode.off
        : MusicRepeatMode.one;
    notifyListeners();
  }

  void setRepeatMode(MusicRepeatMode mode) {
    if (_repeatMode == mode) return;
    _repeatMode = mode;
    _persistNow();
    notifyListeners();
  }

  void toggleShuffle() {
    if (_queue.isNotEmpty) {
      if (!_shuffle) {
        final current = currentTrack!;
        _originalQueue = List<MusicTrack>.of(_queue);
        _originalIndex = _index;
        final rest = <MusicTrack>[];
        for (var i = 0; i < _queue.length; i += 1) {
          if (i != _index) rest.add(_queue[i]);
        }
        rest.shuffle(_random);
        _queue
          ..clear()
          ..add(current)
          ..addAll(rest);
        _resetQueueIds();
        _index = 0;
        _shuffle = true;
      } else {
        _shuffle = false;
        final original = _originalQueue;
        if (original != null && original.isNotEmpty) {
          final current = currentTrack;
          var found = current == null ? -1 : original.indexOf(current);
          if (found < 0) {
            found = (_originalIndex ?? 0).clamp(0, original.length - 1);
          }
          _queue
            ..clear()
            ..addAll(original);
          _resetQueueIds();
          _index = found;
        }
        _originalQueue = null;
        _originalIndex = null;
      }
    } else {
      _shuffle = !_shuffle;
    }
    _persistNow();
    notifyListeners();
  }

  /// 关闭播放：保存当前进度、清空会话队列并移除持久化快照。
  Future<void> close() async {
    if (_disposed) return;
    final payload = _captureProgress();
    if (payload != null) _enqueuePayload(payload);
    _cancelSaveTimer();
    _progressTimer?.cancel();
    _progressTimer = null;
    _noticeTimer?.cancel();
    _noticeTimer = null;
    _notice = null;
    onlineCache?.cancelActiveDownload();
    final token = ++_token;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      try {
        await controller.close();
      } catch (_) {
        // 释放失败不影响关闭
      }
    }
    if (_disposed || token != _token) return;
    _queueEpoch += 1;
    _restoredFromSnapshot = false;
    _queue.clear();
    _queueIds.clear();
    // 推荐流的单曲循环只属于当前推荐会话，关闭后回到顺序播放。
    if (_feedMode) _repeatMode = MusicRepeatMode.off;
    _feedMode = false;
    _index = 0;
    _originalQueue = null;
    _originalIndex = null;
    _error = null;
    _loading = false;
    _completedHandled = false;
    _lastPosition = Duration.zero;
    _resumeAfterInterruption = false;
    _trackSpeed = null;
    _trackSpeedKey = null;
    await _ioChain;
    try {
      await _store.clear();
    } catch (_) {
      // 清空失败不阻塞界面
    }
    if (!_disposed) notifyListeners();
  }

  /// 清空最近播放记录（不影响文件与当前队列）。
  Future<void> clearRecent() async {
    await _recent.clear();
    if (!_disposed) notifyListeners();
  }

  /// 开关会话快照持久化：关闭时清掉已有快照并停止写入，开启时立即保存当前状态。
  Future<void> setSnapshotEnabled(bool enabled) async {
    if (_disposed || snapshotEnabled == enabled) return;
    snapshotEnabled = enabled;
    if (!enabled) {
      _cancelSaveTimer();
      _ioChain = _ioChain
          .then((_) async {
            try {
              await _store.clear();
            } catch (_) {
              // 清理快照失败不影响播放
            }
          })
          .catchError((_) {});
    } else {
      _persistNow();
    }
  }

  /// 等待当前排队中的读写完成（测试与切换场景使用）。
  Future<void> flush() async {
    await _ioChain;
    await _recent.flush();
  }

  // ---- 内部实现 ----

  void _onRecentChanged() {
    notifyListeners();
  }

  void _resetQueueIds() {
    _queueIds
      ..clear()
      ..addAll([for (var i = 0; i < _queue.length; i += 1) _nextQueueId++]);
  }

  Future<void> _loadRecent() => _recent.ensureLoaded();

  void _recordPlayStartIfNeeded(MusicTrack track) {
    if (track.isRemote || _currentPlayCounted) return;
    _currentPlayCounted = true;
    unawaited(taste.recordPlayStart(track));
  }

  void _recordSkipIfEarly() {
    final track = currentTrack;
    final controller = _controller;
    if (track == null ||
        controller == null ||
        track.isRemote ||
        controller.completed) {
      return;
    }
    final total = controller.duration;
    final position = controller.position;
    final threshold = total > Duration.zero
        ? total * 0.3
        : const Duration(seconds: 15);
    if (position < threshold) unawaited(taste.recordSkip(track));
  }

  Future<void> _recordRecent(MusicTrack track) async {
    if (_disposed) return;
    final cached = onlineCache?.entryFor(track);
    await _recent.record(cached?.track ?? track);
  }

  void _notifyOnlineCacheStarted(MusicTrack track, {bool fromCache = false}) {
    final cache = onlineCache;
    if (cache == null || !track.isRemote) return;
    if (fromCache) {
      unawaited(cache.markPlayed(track));
    } else {
      cache.startCaching(track, onFailure: _showNotice);
    }
  }

  Future<void> _openCandidates(
    List<int> candidates, {
    required bool autoPlay,
    bool showSkipNotice = false,
    Duration? startPosition,
    bool showResumeNotice = true,
    bool persistPrevious = true,
    bool forceRefreshRemote = false,
    bool allowFailureRecovery = true,
  }) async {
    if (_disposed || candidates.isEmpty) return;
    final token = ++_token;
    _clearNotice();
    _failedController = null;
    _playbackRecoveryAvailable = allowFailureRecovery;
    final oldController = _controller;
    if (persistPrevious && oldController != null) {
      final payload = _captureProgress(oldController, currentTrack);
      if (payload != null) _enqueuePayload(payload);
    }
    _controller = null;
    if (oldController != null) {
      oldController.removeListener(_onControllerChanged);
      try {
        await oldController.close();
      } catch (_) {
        // 释放旧播放器失败不影响切换
      }
    }
    if (_disposed || token != _token) return;

    onlineCache?.cancelActiveDownload();
    _progressTimer?.cancel();
    _progressTimer = null;
    var skipped = 0;
    _remoteError = null;
    _remoteErrorAction = MusicPlaybackErrorAction.none;
    for (final candidate in candidates) {
      if (_disposed || token != _token) return;
      if (candidate < 0 || candidate >= _queue.length) continue;
      _index = candidate;
      _currentPlayCounted = false;
      if (_trackSpeed != null &&
          _trackSpeedKey != _queue[candidate].progressKey) {
        _trackSpeed = null;
        _trackSpeedKey = null;
      }
      _loading = true;
      _error = null;
      _completedHandled = false;
      _lastPosition = Duration.zero;
      notifyListeners();

      var track = _queue[candidate];
      MediaPlaybackController controller;
      var fromCache = false;
      try {
        final opened = await _openTrackAudio(
          track,
          candidate,
          forceRefresh: forceRefreshRemote,
        );
        controller = opened.controller;
        track = opened.track;
        fromCache = opened.fromCache;
      } catch (_) {
        skipped += 1;
        continue;
      }
      if (_disposed || token != _token) {
        unawaited(controller.close());
        return;
      }
      if (candidate < _queue.length &&
          _queue[candidate].progressKey == track.progressKey) {
        _queue[candidate] = track;
      }
      controller.addListener(_onControllerChanged);
      final targetSpeed = speed;
      if ((targetSpeed - 1.0).abs() > 0.0001) {
        try {
          await controller.setSpeed(targetSpeed);
        } catch (_) {
          // 平台不支持倍速时保持 1x
        }
      }
      if (_disposed || token != _token) return;
      final saved =
          startPosition ??
          (track.isRemote ? null : await _progress.load(track.progressKey));
      if (_disposed || token != _token) return;
      final total = controller.duration;
      if (saved != null &&
          saved > Duration.zero &&
          total > Duration.zero &&
          saved < total - _resumeThreshold) {
        try {
          await controller.seek(saved);
          _lastPosition = saved;
          if (showResumeNotice && !_disposed && token == _token) {
            _showNotice('已从 ${formatMusicClock(saved)} 继续');
          }
        } catch (_) {
          // 续播失败时从头开始
        }
      } else if (saved != null &&
          total > Duration.zero &&
          saved >= total - _resumeThreshold) {
        _enqueuePayload(_ProgressPayload(key: track.progressKey, clear: true));
      }
      if (_disposed || token != _token) return;
      _controller = controller;
      _loading = false;
      _error = null;
      _lastPosition = controller.position;
      if (autoPlay) {
        try {
          await controller.play();
          _completedHandled = false;
          _recordPlayStartIfNeeded(track);
        } catch (_) {
          _controller = null;
          controller.removeListener(_onControllerChanged);
          try {
            await controller.close();
          } catch (_) {
            // 忽略
          }
          skipped += 1;
          continue;
        }
      }
      if (_disposed || token != _token) return;
      if (autoPlay) {
        await _recordRecent(track);
        _notifyOnlineCacheStarted(track, fromCache: fromCache);
      }
      if (_disposed || token != _token) return;
      if (skipped > 0 && showSkipNotice) {
        _showNotice('已跳过 $skipped 首不可播放的曲目');
      }
      notifyListeners();
      _startProgressTimer();
      _persistNow();
      return;
    }

    if (_disposed || token != _token) return;
    _index = candidates.first.clamp(0, _queue.length - 1);
    _controller = null;
    _loading = false;
    _error =
        _queue.isNotEmpty && _queue[_index.clamp(0, _queue.length - 1)].isRemote
        ? (_remoteError ?? '音频加载失败，请稍后重试')
        : '文件已不存在或无法打开';
    _lastPosition = Duration.zero;
    if (skipped > 0 && showSkipNotice) {
      _showNotice('已跳过 $skipped 首不可播放的曲目');
    }
    notifyListeners();
    _persistNow();
  }

  Future<
    ({MediaPlaybackController controller, MusicTrack track, bool fromCache})
  >
  _openTrackAudio(
    MusicTrack track,
    int candidate, {
    bool forceRefresh = false,
  }) async {
    if (!track.isRemote) {
      return (
        controller: await engine.openAudio(track.location),
        track: track,
        fromCache: false,
      );
    }
    final cache = onlineCache;
    var fallbackTrack = track;
    if (cache != null) {
      final storedTrack = cache.entryFor(track)?.track;
      final cachedPath = await cache.cachedAudioPathFor(track);
      if (cachedPath != null) {
        try {
          final controller = await engine.openAudio(
            DownloadLocation.file(cachedPath),
          );
          final decorated = cache.decorateTrack(track);
          return (controller: controller, track: decorated, fromCache: true);
        } catch (_) {
          await cache.handleCachedPlaybackFailed(track);
          fallbackTrack = cache.decorateTrack(storedTrack ?? track);
        }
      } else {
        fallbackTrack = cache.decorateTrack(storedTrack ?? track);
      }
    }
    if (candidate >= 0 &&
        candidate < _queue.length &&
        _queue[candidate].progressKey == fallbackTrack.progressKey) {
      _queue[candidate] = fallbackTrack;
    }
    final remoteEngine = engine is RemoteAudioPlaybackEngine
        ? engine as RemoteAudioPlaybackEngine
        : null;
    if (remoteEngine == null) {
      throw UnsupportedError('当前平台不支持在线音频播放');
    }
    var current = fallbackTrack;
    final remote = current.remote!;
    if (forceRefresh) {
      final updated = await _refreshRemoteAt(candidate);
      if (updated == null) {
        _remoteError ??= '在线播放地址已失效，请稍后重试';
        throw StateError('无法刷新在线播放地址');
      }
      current = updated;
    } else if (remote.streamUrl.trim().isEmpty ||
        remote.isExpiredAt(DateTime.now())) {
      final updated = await _refreshRemoteAt(candidate);
      if (updated != null) current = updated;
    }
    if (current.remote!.streamUrl.trim().isEmpty) {
      _remoteError ??= '当前离线，该歌曲尚未缓存';
      throw StateError('在线播放地址为空');
    }
    Object? lastError;
    MediaPlaybackFailure? lastFailure;
    for (var attempt = 0; attempt < 2; attempt += 1) {
      try {
        final controller = await remoteEngine.openRemoteAudio(
          RemoteAudioSource(
            url: current.remote!.streamUrl,
            headers: current.remote!.headers,
          ),
        );
        return (controller: controller, track: current, fromCache: false);
      } catch (error) {
        lastError = error;
        if (error is MediaPlaybackFailure) lastFailure = error;
        if (attempt == 1) break;
        // 首次解析地址后若播放器打开失败，仍要刷新一次地址并重试。
        final updated = await _refreshRemoteAt(candidate);
        if (updated == null) break;
        current = updated;
        if (current.remote!.streamUrl.trim().isEmpty) {
          _remoteError ??= '当前离线，该歌曲尚未缓存';
          break;
        }
      }
    }
    if (lastFailure != null) {
      _remoteError ??= _playbackFailureMessage(lastFailure);
    }
    if (lastError != null) throw lastError;
    throw StateError('无法打开在线音频');
  }

  Future<MusicTrack?> _refreshRemoteAt(int index) async {
    if (_disposed || index < 0 || index >= _queue.length) return null;
    final current = _queue[index];
    if (!current.isRemote) return null;
    final refresher = refreshRemoteTrack;
    if (refresher == null) return null;
    try {
      final updated = await refresher(current);
      if (updated == null || _disposed) return null;
      if (index < _queue.length &&
          _queue[index].progressKey == updated.progressKey) {
        _queue[index] = updated;
        return updated;
      }
      return updated;
    } catch (error) {
      if (error is MusicFeedException) {
        _remoteErrorAction = error.code == 'SIGN_REQUIRED'
            ? MusicPlaybackErrorAction.platformLogin
            : MusicPlaybackErrorAction.none;
        if (error.message.trim().isNotEmpty) {
          _remoteError = error.code == 'NETWORK' || error.code == 'TIMEOUT'
              ? '当前离线，该歌曲尚未缓存'
              : error.message.trim();
        }
      }
      return null;
    }
  }

  void _onControllerChanged() {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) return;
    if (controller.failure != null) {
      if (!identical(_failedController, controller)) {
        _failedController = controller;
        unawaited(_handlePlaybackFailure(controller));
      }
      return;
    }
    _lastPosition = controller.position;
    if (controller.completed && !_completedHandled) {
      _completedHandled = true;
      unawaited(_handleCompletion());
    }
    notifyListeners();
  }

  Future<void> _handlePlaybackFailure(
    MediaPlaybackController controller,
  ) async {
    if (_disposed || !identical(_controller, controller)) return;
    final track = currentTrack;
    if (track == null) return;
    final failure = controller.failure;
    if (track.isRemote && _playbackRecoveryAvailable) {
      _playbackRecoveryAvailable = false;
      await _openCandidates(
        [_index],
        autoPlay: true,
        forceRefreshRemote: true,
        allowFailureRecovery: false,
        persistPrevious: false,
        showResumeNotice: false,
      );
      return;
    }
    final index = _index;
    controller.removeListener(_onControllerChanged);
    _controller = null;
    try {
      await controller.close();
    } catch (_) {
      // 释放失败不影响错误显示
    }
    if (_disposed || index != _index) return;
    if (failure != null) {
      _remoteError ??= _playbackFailureMessage(failure);
    }
    _loading = false;
    _lastPosition = Duration.zero;
    _error = track.isRemote ? (_remoteError ?? '音频加载失败，请稍后重试') : '文件已不存在或无法打开';
    notifyListeners();
    _persistNow();
  }

  Future<void> _handleCompletion() async {
    if (_disposed || _queue.isEmpty) return;
    final track = currentTrack;
    if (track != null) {
      _enqueuePayload(_ProgressPayload(key: track.progressKey, clear: true));
      if (!track.isRemote) unawaited(taste.recordCompleted(track));
    }
    _currentPlayCounted = false;
    if (_repeatMode == MusicRepeatMode.one) {
      final controller = _controller;
      if (controller == null) return;
      try {
        await controller.seek(Duration.zero);
        _lastPosition = Duration.zero;
        _completedHandled = false;
        await controller.play();
        if (track != null) _recordPlayStartIfNeeded(track);
      } catch (_) {
        _setFailure();
        return;
      }
      notifyListeners();
      _persistNow();
      return;
    }
    final candidates = <int>[];
    for (var i = _index + 1; i < _queue.length; i += 1) {
      candidates.add(i);
    }
    if (_repeatMode == MusicRepeatMode.all && !_feedMode) {
      for (var i = 0; i < _index; i += 1) {
        candidates.add(i);
      }
      if (candidates.isEmpty && _queue.length == 1) {
        final controller = _controller;
        if (controller != null) {
          try {
            await controller.seek(Duration.zero);
            _lastPosition = Duration.zero;
            _completedHandled = false;
            await controller.play();
          } catch (_) {
            _setFailure();
            return;
          }
          notifyListeners();
          _persistNow();
          return;
        }
      }
    }
    if (candidates.isEmpty) {
      // 顺序播放到最后一首：停在末尾并暂停。
      notifyListeners();
      _persistNow();
      return;
    }
    await _openCandidates(
      candidates,
      autoPlay: true,
      showSkipNotice: true,
      showResumeNotice: true,
    );
  }

  void _setFailure() {
    _loading = false;
    _error = currentTrack?.isRemote == true
        ? (_remoteError ?? '音频加载失败，请稍后重试')
        : '文件已不存在或无法打开';
    notifyListeners();
  }

  _ProgressPayload? _captureProgress([
    MediaPlaybackController? controllerOverride,
    MusicTrack? trackOverride,
  ]) {
    final controller = controllerOverride ?? _controller;
    final track = trackOverride ?? currentTrack;
    if (controller == null || track == null) return null;
    if (track.isRemote) return null;
    final total = controller.duration;
    if (total <= Duration.zero) return null;
    final current = controller.position;
    if (controller.completed ||
        (current > Duration.zero && current >= total - _resumeThreshold)) {
      return _ProgressPayload(key: track.progressKey, clear: true);
    }
    if (current <= Duration.zero) return null;
    return _ProgressPayload(
      key: track.progressKey,
      clear: false,
      position: current,
      duration: total,
    );
  }

  MusicSessionSnapshot? _buildSnapshot() {
    if (_queue.isEmpty) return null;
    return MusicSessionSnapshot(
      queue: List<MusicTrack>.of(_queue),
      index: _index.clamp(0, _queue.length - 1),
      position: _lastPosition,
      speed: _speed,
      repeatMode: _repeatMode,
      shuffle: _shuffle,
      originalQueue: _originalQueue == null
          ? null
          : List<MusicTrack>.of(_originalQueue!),
      originalIndex: _originalIndex,
    );
  }

  void _enqueuePayload(_ProgressPayload payload) {
    _ioChain = _ioChain
        .then((_) async {
          try {
            if (payload.clear) {
              await _progress.clear(payload.key);
            } else {
              await _progress.save(
                payload.key,
                payload.position,
                payload.duration,
              );
            }
          } catch (_) {
            // 单次进度写入失败不影响后续
          }
        })
        .catchError((_) {});
  }

  Future<void> _persistNow() {
    _cancelSaveTimer();
    if (_disposed || _queue.isEmpty) return _ioChain;
    if (isRecommendationQueue) {
      // 在线推荐流只存在于当前会话：不写会话快照，也不保存远程进度。
      return _ioChain;
    }
    final payload = _captureProgress();
    final snapshot = (_feedMode || !snapshotEnabled) ? null : _buildSnapshot();
    _ioChain = _ioChain
        .then((_) async {
          try {
            if (payload != null) {
              if (payload.clear) {
                await _progress.clear(payload.key);
              } else {
                await _progress.save(
                  payload.key,
                  payload.position,
                  payload.duration,
                );
              }
            }
          } catch (_) {
            // 忽略单次写入失败
          }
          if (snapshot != null) {
            try {
              await _store.save(snapshot);
            } catch (_) {
              // 忽略单次写入失败
            }
          }
        })
        .catchError((_) {});
    return _ioChain;
  }

  void _cancelSaveTimer() {
    _saveTimer?.cancel();
    _saveTimer = null;
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(_progressTick, (_) {
      if (_disposed) return;
      final controller = _controller;
      if (controller != null && controller.playing) {
        _persistNow();
      }
    });
  }

  void _clearNotice() {
    _noticeTimer?.cancel();
    _noticeTimer = null;
    _notice = null;
  }

  void _showNotice(String text) {
    if (_disposed) return;
    _notice = text;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(_noticeDelay, () {
      if (_disposed) return;
      _notice = null;
      notifyListeners();
    });
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _token += 1;
    onlineCache?.cancelActiveDownload();
    _cancelSaveTimer();
    _progressTimer?.cancel();
    _noticeTimer?.cancel();
    if (_observerAttached) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {
        // 忽略
      }
    }
    unawaited(_interruptionSub?.cancel());
    unawaited(_noisySub?.cancel());
    unawaited(_focus.dispose());
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      unawaited(controller.close());
    }
    _recent.removeListener(_onRecentChanged);
    if (_ownsRecent) _recent.dispose();
    if (_ownsTaste) taste.dispose();
    super.dispose();
  }
}

/// 在线播放失败时客户端能提供的下一步操作。
enum MusicPlaybackErrorAction {
  /// 只显示重试。
  none,

  /// 需要先在「平台登录管理 → YouTube」完成签名服务设置。
  platformLogin,
}
