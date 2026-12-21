import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_sources.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

Future<void> _settle() async {
  for (var i = 0; i < 20; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('本地推荐源：本地音乐在前、已下载追加并按进度 key 去重', () async {
    final source = LocalMusicFeedSource(
      loadLocal: () async => const [
        MusicFeedLocalItem(
          id: 'local-1',
          title: '本地一',
          artist: '歌手一',
          source: localMusicSourceLabel,
          location: DownloadLocation.contentUri('content://media/1'),
          filePath: '/storage/Music/a.mp3',
        ),
        MusicFeedLocalItem(
          id: 'local-2',
          title: '本地二',
          source: localMusicSourceLabel,
          location: DownloadLocation.contentUri('content://media/2'),
          filePath: '/storage/Music/b.mp3',
        ),
      ],
      loadDownloaded: () async => const [
        MusicFeedLocalItem(
          id: 'dup-local',
          title: '重复的本地一',
          source: '抖音',
          location: DownloadLocation.file('/storage/Music/a.mp3'),
          filePath: '/storage/Music/a.mp3',
        ),
        MusicFeedLocalItem(
          id: 'download-1',
          title: '已下载三',
          source: '抖音',
          location: DownloadLocation.file('/storage/Download/c.m4a'),
          filePath: '/storage/Download/c.m4a',
        ),
        MusicFeedLocalItem(
          id: 'download-dup',
          title: '已下载重复',
          source: '快手',
          location: DownloadLocation.file('/storage/Download/c.m4a'),
          filePath: '/storage/Download/c.m4a',
        ),
      ],
    );
    final merged = await source.loadTracks();
    expect(merged, hasLength(3));
    expect(merged.map((item) => item.title).toSet(), {'本地一', '本地二', '已下载三'});
    expect(
      merged.firstWhere((item) => item.title == '本地一').source,
      localMusicSourceLabel,
    );
    expect(merged.firstWhere((item) => item.title == '已下载三').source, '抖音');
  });

  test('本地音乐 / 已下载音频转换为推荐源本地条目并保留播放位置', () {
    const local = LocalMusicItem(
      id: 'local-1',
      uri: 'content://media/1',
      title: '本地一',
      artist: '歌手一',
      album: '专辑一',
      filePath: '/storage/Music/a.mp3',
    );
    final fromLocal = localFeedItemFromLocalMusic(local);
    expect(fromLocal.title, '本地一');
    expect(fromLocal.location.value, 'content://media/1');
    expect(fromLocal.filePath, '/storage/Music/a.mp3');
    expect(fromLocal.source, localMusicSourceLabel);
    expect(fromLocal.album, '专辑一');
    expect(fromLocal.coverUrl, 'embedded:content://media/1');
    expect(localMusicTrack(local).artistAlbumLine, '歌手一 · 专辑一');

    const downloaded = MusicTrack(
      title: '已下载',
      location: DownloadLocation.file('/storage/Download/b.m4a'),
      source: '抖音',
      filePath: '/storage/Download/b.m4a',
    );
    final fromDownloaded = localFeedItemFromTrack(downloaded);
    expect(fromDownloaded.title, '已下载');
    expect(fromDownloaded.progressKey, 'file:/storage/Download/b.m4a');
    expect(fromDownloaded.location.value, '/storage/Download/b.m4a');
  });

  test('推荐控制器：默认本地加载合并队列，切换来源持久化并即时重载', () async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    expect(store.settings.musicFeedSource, 'local');
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [fakeFeedItemJson('online-1', title: '在线曲')],
        'nextCursor': null,
        'hasMore': false,
      }),
    );
    var localLoads = 0;
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
      localSource: LocalMusicFeedSource(
        loadLocal: () async {
          localLoads += 1;
          return const [
            MusicFeedLocalItem(
              id: 'local-a',
              title: '本地曲',
              source: localMusicSourceLabel,
              location: DownloadLocation.file('/local/a.mp3'),
              filePath: '/local/a.mp3',
            ),
          ];
        },
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await store.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: 'token',
    );

    await controller.startFresh();
    expect(localLoads, 1);
    expect(controller.currentSourceInfo.id, 'local');
    expect(controller.isLocalSource, isTrue);
    expect(controller.active, isTrue);
    expect(session.currentTrack?.title, '本地曲');
    expect(session.currentTrack?.isRemote, isFalse);
    expect(session.isRecommendationQueue, isFalse);
    expect(engine.opened.containsKey('/local/a.mp3'), isTrue);
    expect(transport.requests, isEmpty);

    await controller.switchSource('custom');
    expect(store.settings.musicFeedSource, 'custom');
    expect(controller.currentSourceInfo.id, 'custom');
    expect(session.currentTrack?.remote?.id, 'online-1');
    expect(controller.active, isTrue);
    expect(transport.requests, hasLength(1));

    await controller.switchSource('local');
    expect(store.settings.musicFeedSource, 'local');
    expect(localLoads, 2);
    expect(session.currentTrack?.title, '本地曲');
    expect(session.isRecommendationQueue, isFalse);
    expect(transport.requests, hasLength(1));
  });

  test('推荐控制器：设置读取完成前不自动加载；本地空结果不报错', () async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    var localLoads = 0;
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      localSource: LocalMusicFeedSource(
        loadLocal: () async {
          localLoads += 1;
          return const [];
        },
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await controller.startFresh();
    expect(controller.ready, isFalse);
    expect(localLoads, 0);
    expect(session.hasTrack, isFalse);

    await store.init();
    expect(controller.ready, isTrue);
    await controller.startFresh();
    expect(localLoads, 1);
    expect(controller.status, MusicRecommendationStatus.ready);
    expect(controller.error, isNull);
    expect(controller.hasMore, isFalse);
    expect(session.hasTrack, isFalse);
  });

  test('本地推荐控制器：初始 9 首、倒数第三补 6 首，循环补歌且当前播放列表不重复', () async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final engine = FakeMusicPlaybackEngine();
    final sessionStore = MemoryMusicSessionStore();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: sessionStore,
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final localItems = [
      for (var i = 1; i <= 12; i += 1)
        MusicFeedLocalItem(
          id: 'local-$i',
          title: '本地$i',
          source: localMusicSourceLabel,
          location: DownloadLocation.file('/local/$i.mp3'),
          filePath: '/local/$i.mp3',
        ),
    ];
    var localLoads = 0;
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      localSource: LocalMusicFeedSource(
        loadLocal: () async {
          localLoads += 1;
          return localItems;
        },
        loadDownloaded: () async => const [],
        random: math.Random(9),
      ),
    );
    addTearDown(controller.dispose);

    await controller.startFresh();
    await _settle();
    expect(localLoads, 1);
    expect(session.isFeedQueue, isTrue);
    expect(session.isRecommendationQueue, isFalse);
    expect(controller.active, isTrue);
    expect(session.queue, hasLength(9));
    expect(session.activeQueueLength, 9);
    expect(
      session.activeQueue.map((track) => track.progressKey).toSet(),
      hasLength(9),
    );

    // 滑到倒数第三首时补 6 首，当前播放列表保持 9 首且不重复。
    for (var i = 0; i < 6; i += 1) {
      await session.skipNext();
    }
    await _settle();
    expect(session.index, 6);
    expect(session.queue, hasLength(15));
    expect(session.activeQueueLength, 9);
    expect(
      session.activeQueue.map((track) => track.progressKey).toSet(),
      hasLength(9),
    );

    // 继续滑到倒数第三首，曲库已全部出现过后仍按口味循环补歌。
    for (var i = 0; i < 6; i += 1) {
      await session.skipNext();
    }
    await _settle();
    expect(session.index, 12);
    expect(session.queue, hasLength(21));
    expect(session.activeQueueLength, 9);
    final activeKeys = session.activeQueue
        .map((track) => track.progressKey)
        .toList();
    expect(activeKeys.toSet(), hasLength(9));

    // 下滑回历史：列表可以超过 9 首，且历史与当前列表同曲时条目键仍唯一。
    await session.jumpTo(0);
    await _settle();
    expect(session.activeQueueLength, 21);
    final keys = [
      for (var i = 0; i < session.queue.length; i += 1)
        session.queueEntryKeyAt(i),
    ];
    expect(keys.toSet(), hasLength(session.queue.length));
    expect(localLoads, 1);
    await session.flush();
    expect(sessionStore.snapshot, isNull);
  });
}
