import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/playback/playback_types.dart';
import 'package:chengyu_app/features/music/session/music_format.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_controller.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_playback.dart';

MusicTrack _track(String name, String path) => MusicTrack(
  title: name,
  location: DownloadLocation.file(path),
  artist: '作者',
  fileName: '$name.m4a',
  duration: const Duration(minutes: 1),
);

Future<void> _settle() async {
  for (var i = 0; i < 12; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

MusicPlaybackSession _session(
  FakeMusicPlaybackEngine engine, {
  MusicProgressStore? progress,
  MusicSessionStore? store,
  AudioFocusService? focus,
  Random? random,
}) {
  return MusicPlaybackSession(
    engine: engine,
    progressStore: progress ?? MemoryMusicProgressStore(),
    sessionStore: store ?? MemoryMusicSessionStore(),
    audioFocus: focus ?? const NoopAudioFocusService(),
    random: random ?? Random(1),
  );
}

void main() {
  test('打开队列自动播放，有进度时续播并提示，播完自动下一首', () async {
    final engine = FakeMusicPlaybackEngine();
    final progress = MemoryMusicProgressStore()
      ..positions['file:/a.m4a'] = const Duration(seconds: 12);
    final session = _session(engine, progress: progress);
    addTearDown(session.dispose);

    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
    ], startIndex: 0);
    final first = engine.opened['/a.m4a']!;
    expect(first.playCalls, 1);
    expect(first.seeks.last, const Duration(seconds: 12));
    expect(session.playing, isTrue);
    expect(session.index, 0);
    expect(session.notice, '已从 00:12 继续');

    first.complete();
    await _settle();
    final second = engine.opened['/b.m4a']!;
    expect(second.playCalls, 1);
    expect(session.index, 1);
    expect(session.playing, isTrue);
    expect(session.error, isNull);
    await session.flush();
    expect(progress.positions.containsKey('file:/a.m4a'), isFalse);
  });

  test('上一首 3 秒规则、循环模式与播完后重新播放', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    addTearDown(session.dispose);
    await session.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 0);
    final a = engine.opened['/a.m4a']!;
    await session.skipNext();
    final b = engine.opened['/b.m4a']!;
    expect(session.index, 1);
    b.setPosition(const Duration(seconds: 1));
    await session.skipPrevious();
    expect(session.index, 0);
    final a2 = engine.opened['/a.m4a']!;
    expect(a2.playCalls, 1);
    a2.setPosition(const Duration(seconds: 4));
    await session.skipPrevious();
    expect(session.index, 0);
    expect(a2.seeks.last, Duration.zero);
    expect(a, isNot(same(a2)));

    // 列表循环：最后一首手动下一首回到第一首。
    await session.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 1);
    session.setRepeatMode(MusicRepeatMode.all);
    await session.skipNext();
    expect(session.index, 0);

    // 单曲循环：自动播完重播当前曲。
    session.setRepeatMode(MusicRepeatMode.one);
    final current = engine.opened['/a.m4a']!;
    final playsBefore = current.playCalls;
    current.complete();
    await _settle();
    expect(session.index, 0);
    expect(current.playCalls, greaterThan(playsBefore));
    expect(current.seeks.last, Duration.zero);

    // 顺序播放到最后一首：停在末尾暂停，再点播放从头开始。
    session.setRepeatMode(MusicRepeatMode.off);
    await session.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 1);
    final last = engine.opened['/b.m4a']!;
    last.complete();
    await _settle();
    expect(session.index, 1);
    expect(session.playing, isFalse);
    expect(session.error, isNull);
    await session.play();
    expect(last.seeks.last, Duration.zero);
    expect(last.playCalls, 2);
    expect(session.playing, isTrue);
  });

  test('推荐流只有顺序播放与单曲循环两态，单曲循环重播且不跳整段历史', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    addTearDown(session.dispose);
    final tracks = [for (var i = 1; i <= 4; i += 1) _track('R$i', '/r$i.m4a')];
    await session.playFeedQueue(tracks);
    expect(session.isFeedQueue, isTrue);
    expect(session.playMode, MusicPlayMode.sequential);

    // 顺序播放 ⇄ 单曲循环。
    session.cycleFeedPlayMode();
    expect(session.playMode, MusicPlayMode.repeatOne);
    final first = engine.opened['/r1.m4a']!;
    first.complete();
    await _settle();
    expect(session.index, 0);
    expect(first.playCalls, 2);
    expect(first.seeks.last, Duration.zero);

    // 单曲循环下第一首按上一首不会跳到整段历史末尾。
    first.setPosition(const Duration(seconds: 5));
    await session.skipPrevious();
    expect(session.index, 0);
    expect(first.seeks.last, Duration.zero);

    // 顺序播放到末尾按下一首也不会绕到最早的历史曲目。
    session.cycleFeedPlayMode();
    expect(session.playMode, MusicPlayMode.sequential);
    await session.jumpTo(3);
    await session.skipNext();
    expect(session.index, 3);

    // 同一次 app 内重新生成推荐流保留已选的单曲循环。
    session.cycleFeedPlayMode();
    await session.playFeedQueue(tracks);
    expect(session.playMode, MusicPlayMode.repeatOne);

    // 离开推荐流回到普通队列后回到顺序播放。
    await session.playQueue([_track('A', '/a.m4a')]);
    expect(session.isFeedQueue, isFalse);
    expect(session.playMode, MusicPlayMode.sequential);
  });

  test('随机播放保留当前曲，关闭后恢复原队列顺序', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine, random: Random(7));
    addTearDown(session.dispose);
    final tracks = [
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
      _track('C', '/c.m4a'),
      _track('D', '/d.m4a'),
    ];
    await session.playQueue(tracks, startIndex: 1);
    session.toggleShuffle();
    expect(session.shuffle, isTrue);
    expect(session.currentTrack, tracks[1]);
    expect(session.index, 0);
    expect(session.queue.length, 4);
    expect(
      session.queue.map((track) => track.title).toSet(),
      tracks.map((track) => track.title).toSet(),
    );
    session.toggleShuffle();
    expect(session.shuffle, isFalse);
    expect(session.queue.map((track) => track.title), ['A', 'B', 'C', 'D']);
    expect(session.index, 1);
  });

  test('四档播放模式循环：顺序 → 列表循环 → 单曲循环 → 随机 → 顺序', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine, random: Random(7));
    addTearDown(session.dispose);
    final tracks = [
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
      _track('C', '/c.m4a'),
    ];
    await session.playQueue(tracks, startIndex: 1);
    expect(session.playMode, MusicPlayMode.sequential);

    session.cyclePlayMode();
    expect(session.playMode, MusicPlayMode.repeatAll);
    expect(session.repeatMode, MusicRepeatMode.all);
    expect(session.shuffle, isFalse);
    expect(session.queue.map((track) => track.title), ['A', 'B', 'C']);

    session.cyclePlayMode();
    expect(session.playMode, MusicPlayMode.repeatOne);
    expect(session.repeatMode, MusicRepeatMode.one);

    session.cyclePlayMode();
    expect(session.playMode, MusicPlayMode.shuffle);
    expect(session.shuffle, isTrue);
    expect(session.repeatMode, MusicRepeatMode.all);
    expect(session.currentTrack, tracks[1]);

    session.cyclePlayMode();
    expect(session.playMode, MusicPlayMode.sequential);
    expect(session.shuffle, isFalse);
    expect(session.repeatMode, MusicRepeatMode.off);
    expect(session.queue.map((track) => track.title), ['A', 'B', 'C']);
    expect(session.index, 1);
  });

  test('队列支持下一首播放、移除、重排与跳转', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    addTearDown(session.dispose);
    final a = _track('A', '/a.m4a');
    final b = _track('B', '/b.m4a');
    final c = _track('C', '/c.m4a');
    final d = _track('D', '/d.m4a');
    final e = _track('E', '/e.m4a');
    await session.playQueue([a, b, c, d], startIndex: 0);
    await session.playNext(d);
    expect(session.queue.map((track) => track.title), ['A', 'D', 'B', 'C']);
    session.removeAt(0);
    expect(session.queue.first, a);
    session.removeAt(2);
    expect(session.queue.map((track) => track.title), ['A', 'D', 'C']);
    expect(session.reorderUpcoming(2, 1), isTrue);
    expect(session.queue.map((track) => track.title), ['A', 'C', 'D']);
    expect(session.reorderUpcoming(0, 2), isFalse);
    expect(session.queue.map((track) => track.title), ['A', 'C', 'D']);
    await session.playNext(e);
    expect(session.queue.map((track) => track.title), ['A', 'E', 'C', 'D']);
    await session.jumpTo(2);
    expect(session.index, 2);
    expect(session.currentTrack, c);
    expect(engine.opened['/c.m4a']!.playCalls, 1);
  });

  test('倍速、暂停进度、会话快照持久化与冷启动恢复为暂停态', () async {
    final files = FakeIosFiles();
    final progress = JsonMusicProgressStore(files: files);
    final store = JsonMusicSessionStore(files: files);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine, progress: progress, store: store);
    final tracks = [_track('A', '/a.m4a'), _track('B', '/b.m4a')];
    await session.playQueue(tracks, startIndex: 0);
    await session.setSpeed(1.5);
    session.setRepeatMode(MusicRepeatMode.all);
    final controller = engine.opened['/a.m4a']!;
    expect(controller.speedCalls.last, 1.5);
    controller.setPosition(const Duration(seconds: 25));
    await session.pause();
    await session.flush();
    final saved = await store.load();
    expect(saved?.queue.length, 2);
    expect(saved?.index, 0);
    expect(saved?.speed, 1.5);
    expect(saved?.repeatMode, MusicRepeatMode.all);
    expect(saved?.position, const Duration(seconds: 25));
    expect(await progress.load('file:/a.m4a'), const Duration(seconds: 25));
    session.dispose();

    final engine2 = FakeMusicPlaybackEngine();
    final restored = _session(engine2, progress: progress, store: store);
    addTearDown(restored.dispose);
    await restored.init();
    final restoredController = engine2.opened['/a.m4a']!;
    expect(restored.queue.length, 2);
    expect(restored.restoredFromSnapshot, isTrue);
    expect(restored.index, 0);
    expect(restored.speed, 1.5);
    expect(restored.repeatMode, MusicRepeatMode.all);
    expect(restored.playing, isFalse);
    expect(restoredController.playCalls, 0);
    expect(restoredController.seeks.last, const Duration(seconds: 25));
    expect(restored.position, const Duration(seconds: 25));
    expect(restored.notice, isNull);

    await restored.close();
    expect(restored.hasTrack, isFalse);
    expect(restored.restoredFromSnapshot, isFalse);
    expect(await store.load(), isNull);
    expect(await progress.load('file:/a.m4a'), const Duration(seconds: 25));
  });

  test('倍速格式化与 0.1 步进吸附到 0.5–2.0', () {
    expect(formatMusicSpeed(1.0), '1.0x');
    expect(formatMusicSpeed(1.1), '1.1x');
    expect(formatMusicSpeed(1.7000000000000002), '1.7x');
    expect(formatMusicSpeed(0.75), '0.75x');
    expect(quantizeMusicSpeed(0.44), 0.5);
    expect(quantizeMusicSpeed(1.06), 1.1);
    expect(quantizeMusicSpeed(2.4), 2.0);
  });

  test('临时倍速只改当前曲，切歌恢复全局；勾选后提升为全局并持久化', () async {
    final store = MemoryMusicSessionStore();
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine, store: store);
    addTearDown(session.dispose);
    await session.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 0);

    await session.setSpeed(1.4);
    expect(session.speed, 1.4);
    expect(session.globalSpeed, 1.4);
    expect(session.speedAppliesToAll, isTrue);

    await session.setSpeed(0.8, applyToAll: false);
    expect(session.speed, 0.8);
    expect(session.globalSpeed, 1.4);
    expect(session.speedAppliesToAll, isFalse);
    expect(engine.opened['/a.m4a']!.speedCalls.last, 0.8);
    await session.flush();
    expect(store.snapshot?.speed, 1.4);

    // 再次勾选「应用到全部音乐」：把当前倍速提升为全局并落盘。
    await session.setSpeed(session.speed);
    expect(session.speedAppliesToAll, isTrue);
    expect(session.globalSpeed, 0.8);
    await session.flush();
    expect(store.snapshot?.speed, 0.8);

    // 临时改 1.2 后切歌，新曲恢复全局 0.8，且回到旧曲也不再复活临时值。
    await session.setSpeed(1.2, applyToAll: false);
    expect(session.speed, 1.2);
    await session.skipNext();
    expect(session.index, 1);
    expect(session.speed, 0.8);
    expect(session.speedAppliesToAll, isTrue);
    expect(engine.opened['/b.m4a']!.speedCalls.last, 0.8);
    await session.skipPrevious();
    expect(session.index, 0);
    expect(session.speed, 0.8);
  });

  test('缺失曲目主动打开显示错误可重试，自动连播跳过缺失曲目并提示', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    addTearDown(session.dispose);
    final a = _track('A', '/a.m4a');
    final b = _track('B', '/b.m4a');
    final c = _track('C', '/c.m4a');

    engine.failLocations.add('/b.m4a');
    await session.playQueue([a, b], startIndex: 0);
    await session.skipNext();
    expect(session.index, 1);
    expect(session.error, '文件已不存在或无法打开');
    expect(session.playing, isFalse);
    engine.failLocations.remove('/b.m4a');
    await session.retry();
    expect(session.error, isNull);
    expect(session.playing, isTrue);
    expect(engine.opened['/b.m4a']!.playCalls, 1);

    engine.failLocations
      ..clear()
      ..add('/b.m4a');
    await session.playQueue([a, b, c], startIndex: 0);
    engine.opened['/a.m4a']!.complete();
    await _settle();
    expect(session.index, 2);
    expect(session.error, isNull);
    expect(session.playing, isTrue);
    expect(engine.opened['/c.m4a']!.playCalls, 1);
    expect(session.notice, '已跳过 1 首不可播放的曲目');
    expect(session.queue.length, 3);

    engine.failLocations
      ..clear()
      ..addAll(['/b.m4a', '/c.m4a']);
    await session.playQueue([a, b, c], startIndex: 0);
    engine.opened['/a.m4a']!.complete();
    await _settle();
    expect(session.index, 1);
    expect(session.error, '文件已不存在或无法打开');
    expect(session.notice, '已跳过 2 首不可播放的曲目');
  });

  test('音频焦点打断、暂时压低、拔出耳机与切后台处理', () async {
    final engine = FakeMusicPlaybackEngine();
    final focus = FakeAudioFocusService();
    final session = _session(engine, focus: focus);
    addTearDown(() async {
      session.dispose();
      await focus.dispose();
    });
    await session.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 0);
    final controller = engine.opened['/a.m4a']!;
    expect(session.playing, isTrue);

    focus.interrupt(PlaybackInterruptionKind.pause);
    await _settle();
    expect(session.playing, isFalse);
    expect(controller.pauseCalls, 1);
    focus.interrupt(PlaybackInterruptionKind.pause, begin: false);
    await _settle();
    expect(session.playing, isTrue);

    focus.interrupt(PlaybackInterruptionKind.duck);
    await _settle();
    expect(controller.volumeCalls.last, 0.25);
    expect(session.playing, isTrue);
    focus.interrupt(PlaybackInterruptionKind.duck, begin: false);
    await _settle();
    expect(controller.volumeCalls.last, 1.0);

    focus.noisy();
    await _settle();
    expect(session.playing, isFalse);
    await session.play();
    expect(session.playing, isTrue);

    focus.interrupt(PlaybackInterruptionKind.unknown);
    await _settle();
    expect(session.playing, isFalse);
    focus.interrupt(PlaybackInterruptionKind.pause, begin: false);
    await _settle();
    expect(session.playing, isFalse);

    await session.play();
    expect(session.playing, isTrue);
    session.didChangeAppLifecycleState(AppLifecycleState.paused);
    await _settle();
    expect(session.playing, isFalse);
  });

  test('空队列下一首播放直接开始播放', () async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    addTearDown(session.dispose);
    await session.playNext(_track('A', '/a.m4a'));
    expect(session.currentTrack?.title, 'A');
    expect(session.playing, isTrue);
    expect(session.index, 0);
  });
  test('会话快照开关：关闭时清空且不保存，开启后保存当前队列', () async {
    final engine = FakeMusicPlaybackEngine();
    final store = MemoryMusicSessionStore();
    final session = _session(engine, store: store);
    addTearDown(session.dispose);
    await session.playQueue([_track('A', '/a.m4a')]);
    await session.flush();
    expect(store.snapshot?.queue.single.title, 'A');

    await session.setSnapshotEnabled(false);
    await session.flush();
    expect(store.snapshot, isNull);
    await session.playQueue([_track('B', '/b.m4a')]);
    await session.flush();
    expect(store.snapshot, isNull);

    await session.setSnapshotEnabled(true);
    await session.flush();
    expect(store.snapshot?.queue.single.title, 'B');
  });

  test('会话快照关闭时 init 不恢复旧队列并清理旧快照', () async {
    final oldTracks = [_track('旧一', '/old1.m4a'), _track('旧二', '/old2.m4a')];
    final store = MemoryMusicSessionStore()
      ..snapshot = MusicSessionSnapshot(
        queue: oldTracks,
        index: 1,
        position: const Duration(seconds: 12),
        speed: 1,
        repeatMode: MusicRepeatMode.off,
        shuffle: false,
      );
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: store,
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(session.dispose);
    await session.init();
    expect(session.hasTrack, isFalse);
    expect(session.restoredFromSnapshot, isFalse);
    expect(store.snapshot, isNull);
    expect(engine.opened, isEmpty);
  });

  test('两个会话可共享口味与最近播放，队列与播放状态彼此独立', () async {
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore();
    final recent = MusicRecentController(store: recentStore);
    final sessionA = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentController: recent,
      audioFocus: const NoopAudioFocusService(),
    );
    final sessionB = MusicPlaybackSession(
      engine: engine,
      progressStore: sessionA.progressStore,
      sessionStore: MemoryMusicSessionStore(),
      recentController: recent,
      tasteController: sessionA.taste,
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(() {
      sessionB.dispose();
      sessionA.dispose();
    });
    await sessionA.playQueue([_track('A', '/a.m4a')]);
    expect(sessionB.recentTracks.map((track) => track.title), ['A']);
    expect(sessionA.queue.map((track) => track.title), ['A']);
    expect(sessionB.queue, isEmpty);

    await sessionB.playQueue([_track('B', '/b.m4a')]);
    expect(sessionA.recentTracks.map((track) => track.title), ['B', 'A']);
    expect(sessionA.queue.map((track) => track.title), ['A']);
    expect(sessionB.queue.map((track) => track.title), ['B']);
    expect(sessionB.taste, same(sessionA.taste));
    expect(sessionA.taste.statsFor('file:/a.m4a').playCount, 1);
    expect(sessionA.taste.statsFor('file:/b.m4a').playCount, 1);
    await sessionA.flush();
    await sessionB.flush();
    expect(recentStore.tracks.map((track) => track.title), ['B', 'A']);
  });

  test('在线播放异步失败：刷新地址重试一次，再次失败显示错误而不是停在 0:00 / 0:00', () async {
    final engine = FakeMusicPlaybackEngine(duration: Duration.zero);
    final session = _session(engine);
    addTearDown(session.dispose);
    var refreshes = 0;
    session.refreshRemoteTrack = (track) async {
      refreshes += 1;
      return track.copyWith(
        remote: RemoteMusicInfo(
          id: 'v1',
          sourceId: 'youtube',
          streamUrl: 'https://cdn.example.com/fresh-$refreshes.mp3',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      );
    };
    await session.playQueue([
      const MusicTrack(
        title: '在线曲',
        artist: '作者',
        source: 'YouTube',
        remote: RemoteMusicInfo(
          id: 'v1',
          sourceId: 'youtube',
          streamUrl: 'https://cdn.example.com/old.mp3',
        ),
      ),
    ], startIndex: 0);
    final first = engine.remoteOpened['https://cdn.example.com/old.mp3']!;
    expect(first.playCalls, 1);
    expect(session.playing, isTrue);
    expect(session.duration, Duration.zero);

    // 播放器异步报错（例如地址被拒绝 / 解码失败）：刷新地址并重新打开一次。
    first.failAsync();
    await _settle();
    expect(refreshes, 1);
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/fresh-1.mp3'),
      isTrue,
    );
    expect(session.error, isNull);
    expect(session.loading, isFalse);
    expect(session.playing, isTrue);

    // 续解析出的地址仍失败：只重试一次，结束加载态并给出错误。
    final second = engine.remoteOpened['https://cdn.example.com/fresh-1.mp3']!;
    second.failAsync();
    await _settle();
    expect(refreshes, 1);
    expect(session.error, '音频加载失败，请稍后重试');
    expect(session.loading, isFalse);
    expect(session.playing, isFalse);
    expect(second.closed, isTrue);
  });

  test('在线播放首次打开失败：刷新地址重试一次并继续播放', () async {
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 1),
    );
    final session = _session(engine);
    addTearDown(session.dispose);
    var refreshes = 0;
    session.refreshRemoteTrack = (track) async {
      refreshes += 1;
      return track.copyWith(
        remote: RemoteMusicInfo(
          id: 'v1',
          sourceId: 'youtube',
          streamUrl: 'https://cdn.example.com/fresh-$refreshes.mp3',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      );
    };
    engine.remoteOpenFailures['https://cdn.example.com/fresh-1.mp3'] =
        const MediaPlaybackFailure(
          code: '2004',
          kind: MediaPlaybackFailureKind.http,
        );
    await session.playQueue([
      const MusicTrack(
        title: '在线曲',
        artist: '作者',
        source: 'YouTube',
        remote: RemoteMusicInfo(id: 'v1', sourceId: 'youtube', streamUrl: ''),
      ),
    ], startIndex: 0);
    expect(refreshes, 2);
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/fresh-2.mp3'),
      isTrue,
    );
    expect(session.error, isNull);
    expect(session.playing, isTrue);
    expect(session.loading, isFalse);
  });

  test('在线播放失败：按失败类型显示可读提示', () async {
    final engine = FakeMusicPlaybackEngine(duration: Duration.zero);
    final session = _session(engine);
    addTearDown(session.dispose);
    var refreshes = 0;
    session.refreshRemoteTrack = (track) async {
      refreshes += 1;
      return track.copyWith(
        remote: RemoteMusicInfo(
          id: 'v1',
          sourceId: 'youtube',
          streamUrl: 'https://cdn.example.com/fresh-$refreshes.mp3',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
        ),
      );
    };
    await session.playQueue([
      const MusicTrack(
        title: '在线曲',
        artist: '作者',
        source: 'YouTube',
        remote: RemoteMusicInfo(
          id: 'v1',
          sourceId: 'youtube',
          streamUrl: 'https://cdn.example.com/old.mp3',
        ),
      ),
    ], startIndex: 0);
    final first = engine.remoteOpened['https://cdn.example.com/old.mp3']!;
    first.failAsync(
      const MediaPlaybackFailure(
        code: '2001',
        kind: MediaPlaybackFailureKind.network,
      ),
    );
    await _settle();
    final second = engine.remoteOpened['https://cdn.example.com/fresh-1.mp3']!;
    second.failAsync(
      const MediaPlaybackFailure(
        code: '2004',
        kind: MediaPlaybackFailureKind.http,
      ),
    );
    await _settle();
    expect(session.error, '音频地址无法访问，请切换网络后重试');
    expect(session.loading, isFalse);
    expect(session.playing, isFalse);
  });
}
