import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/session/music_lyrics.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

Future<void> _settle() async {
  for (var i = 0; i < 20; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

MusicFeedItem _item(String id) => MusicFeedItem(
  id: id,
  title: '歌曲$id',
  artist: '歌手$id',
  duration: const Duration(minutes: 2),
  streamUrl: 'https://cdn.example.com/$id.m4a',
  source: '汽水音乐',
);

MusicFeedLyrics _lyrics(String text) => MusicFeedLyrics(
  type: 'krc',
  lines: [
    MusicFeedLyricLine(
      start: Duration.zero,
      duration: const Duration(seconds: 1),
      text: '$text 第一句',
    ),
    MusicFeedLyricLine(
      start: const Duration(seconds: 2),
      duration: const Duration(seconds: 1),
      text: '$text 第二句',
    ),
  ],
);

class _FakeSource implements MusicFeedSource {
  _FakeSource(this.items);

  final List<MusicFeedItem> items;
  final List<String> playbackRequests = [];
  bool closed = false;

  @override
  MusicFeedSourceInfo get info => const MusicFeedSourceInfo(
    id: 'custom',
    name: '自定义授权音源',
    description: '测试',
  );

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async =>
      MusicFeedPage(items: items, nextCursor: null, hasMore: false);

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    playbackRequests.add(trackId);
    return MusicFeedPlayback(streamUrl: 'https://cdn.example.com/$trackId.m4a');
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _FakeLyricsSource extends _FakeSource implements MusicFeedLyricsSource {
  _FakeLyricsSource(
    super.items, {
    Map<String, MusicFeedLyrics?>? lyrics,
    this.sourceId = 'soda',
  }) : lyrics = lyrics ?? {};

  final String sourceId;
  final Map<String, MusicFeedLyrics?> lyrics;
  final Map<String, int> failures = {};
  final Map<String, int> lyricCalls = {};
  final Map<String, Completer<MusicFeedLyrics?>> pending = {};

  @override
  MusicFeedSourceInfo get info => MusicFeedSourceInfo(
    id: sourceId,
    name: sourceId == 'soda' ? '汽水音乐' : '测试音源',
    description: '测试',
    supportsLyrics: true,
  );

  @override
  Future<MusicFeedLyrics?> fetchLyrics(String trackId) async {
    lyricCalls[trackId] = (lyricCalls[trackId] ?? 0) + 1;
    final remaining = failures[trackId] ?? 0;
    if (remaining > 0) {
      failures[trackId] = remaining - 1;
      throw const MusicFeedException('UPSTREAM', '歌词暂时不可用');
    }
    final gate = pending[trackId];
    if (gate != null) return gate.future;
    return lyrics[trackId];
  }
}

class _LyricsEnv {
  _LyricsEnv({
    required this.session,
    required this.controller,
    required this.source,
    required this.store,
  });

  final MusicPlaybackSession session;
  final MusicRecommendationController controller;
  final _FakeSource source;
  final MediaSettingsStore store;
}

Future<_LyricsEnv> _createEnv({
  required _FakeSource source,
  String feedSource = 'soda',
}) async {
  final store = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: MemoryCredentialVault(),
  );
  await store.init();
  if (feedSource == 'custom') {
    await store.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: 'token',
    );
  }
  await store.setMusicFeedSource(feedSource);
  addTearDown(store.dispose);
  final engine = FakeMusicPlaybackEngine();
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
    snapshotEnabled: false,
  );
  addTearDown(session.dispose);
  final controller = MusicRecommendationController(
    session: session,
    settings: store,
    sourceFactory: (descriptor, settings) => source,
  );
  addTearDown(controller.dispose);
  return _LyricsEnv(
    session: session,
    controller: controller,
    source: source,
    store: store,
  );
}

void main() {
  test('歌词行下标按当前播放位置推进，第一行开始前返回 -1', () {
    final lyrics = _lyrics('A').lines;
    expect(activeLyricIndex(lyrics, Duration.zero), 0);
    expect(activeLyricIndex(lyrics, const Duration(milliseconds: 1999)), 0);
    expect(activeLyricIndex(lyrics, const Duration(seconds: 2)), 1);
    expect(activeLyricIndex(lyrics, const Duration(seconds: 30)), 1);
    final later = [
      MusicFeedLyricLine(start: const Duration(seconds: 1), text: '开始'),
    ];
    expect(activeLyricIndex(later, const Duration(milliseconds: 500)), -1);
  });

  test('汽水曲目自动加载歌词并按曲目缓存，切歌不重复请求，无歌词进入 empty', () async {
    final source = _FakeLyricsSource(
      [_item('t1'), _item('t2')],
      lyrics: {'t1': _lyrics('曲一'), 't2': null},
    );
    final env = await _createEnv(source: source);
    expect(env.controller.supportsLyricsFor(env.session.currentTrack), isFalse);

    await env.controller.startFresh(autoPlay: false);
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't1');
    expect(env.controller.supportsLyricsFor(env.session.currentTrack), isTrue);
    final ready = env.controller.lyricsFor(env.session.currentTrack);
    expect(ready.status, MusicLyricsStatus.ready);
    expect(ready.lyrics?.lines.first.text, '曲一 第一句');
    expect(source.lyricCalls['t1'], 1);

    await env.session.skipNext();
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't2');
    final empty = env.controller.lyricsFor(env.session.currentTrack);
    expect(empty.status, MusicLyricsStatus.empty);
    expect(source.lyricCalls['t2'], 1);

    await env.session.skipPrevious();
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't1');
    final cached = env.controller.lyricsFor(env.session.currentTrack);
    expect(cached.status, MusicLyricsStatus.ready);
    expect(source.lyricCalls['t1'], 1);
  });

  test('歌词加载中显示 loading，失败进入 error 且可重试', () async {
    final source = _FakeLyricsSource([_item('t1')]);
    final gate = Completer<MusicFeedLyrics?>();
    source.pending['t1'] = gate;
    final env = await _createEnv(source: source);
    await env.controller.startFresh(autoPlay: false);
    await _settle();
    expect(
      env.controller.lyricsFor(env.session.currentTrack).status,
      MusicLyricsStatus.loading,
    );

    // 第一次失败后进入 error。
    source.pending.remove('t1');
    gate.completeError(const MusicFeedException('UPSTREAM', '歌词暂时不可用'));
    await _settle();
    final failed = env.controller.lyricsFor(env.session.currentTrack);
    expect(failed.status, MusicLyricsStatus.error);
    expect(failed.message, '歌词暂时不可用');

    source.lyrics['t1'] = _lyrics('重试');
    await env.controller.retryLyrics(env.session.currentTrack!);
    await _settle();
    final retried = env.controller.lyricsFor(env.session.currentTrack);
    expect(retried.status, MusicLyricsStatus.ready);
    expect(retried.lyrics?.lines.first.text, '重试 第一句');
    expect(source.lyricCalls['t1'], 2);
  });

  test('普通会话播放缓存 / 账号库在线曲目时按音源读取歌词，不依赖推荐流当前音源', () async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    final engine = FakeMusicPlaybackEngine();
    final feedSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(feedSession.dispose);
    final normalSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(normalSession.dispose);
    final sodaSource = _FakeLyricsSource(
      [_item('t1')],
      lyrics: {'t1': _lyrics('汽水')},
    );
    final neteaseSource = _FakeLyricsSource(
      const [],
      lyrics: {'n1': _lyrics('普通')},
      sourceId: 'netease',
    );
    final controller = MusicRecommendationController(
      session: feedSession,
      normalSession: normalSession,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          descriptor.id == 'netease' ? neteaseSource : sodaSource,
    );
    addTearDown(controller.dispose);
    await controller.startFresh(autoPlay: false);
    await _settle();
    expect(sodaSource.lyricCalls['t1'], 1);

    await normalSession.playQueue([
      const MusicTrack(
        title: '普通在线',
        remote: RemoteMusicInfo(
          id: 'n1',
          sourceId: 'netease',
          streamUrl: 'https://cdn.example.com/n1.m4a',
        ),
      ),
    ]);
    await _settle();
    final state = controller.lyricsFor(normalSession.currentTrack);
    expect(state.status, MusicLyricsStatus.ready);
    expect(state.lyrics?.lines.first.text, '普通 第一句');
    expect(neteaseSource.lyricCalls['n1'], 1);
    expect(sodaSource.lyricCalls['n1'], isNull);
  });

  test('自定义音源不支持歌词，不发起歌词请求', () async {
    final source = _FakeSource([_item('c1')]);
    final env = await _createEnv(source: source, feedSource: 'custom');
    await env.controller.startFresh(autoPlay: false);
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 'c1');
    expect(env.controller.supportsLyricsFor(env.session.currentTrack), isFalse);
    expect(
      env.controller.lyricsFor(env.session.currentTrack).status,
      MusicLyricsStatus.idle,
    );
  });

  test('切换推荐源重新生成队列时清空旧歌词缓存', () async {
    final source = _FakeLyricsSource(
      [_item('t1')],
      lyrics: {'t1': _lyrics('旧')},
    );
    final env = await _createEnv(source: source);
    await env.controller.startFresh(autoPlay: false);
    await _settle();
    expect(
      env.controller.lyricsFor(env.session.currentTrack).status,
      MusicLyricsStatus.ready,
    );
    expect(source.lyricCalls['t1'], 1);

    await env.controller.startFresh(autoPlay: false);
    await _settle();
    expect(
      env.controller.lyricsFor(env.session.currentTrack).status,
      MusicLyricsStatus.ready,
    );
    expect(source.lyricCalls['t1'], 2);
  });
}
