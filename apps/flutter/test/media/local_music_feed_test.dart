import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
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

void main() {
  test('本地推荐合并：本地音乐在前、已下载追加并按进度 key 去重', () {
    final local = [
      const LocalMusicItem(
        id: 'local-1',
        uri: 'content://media/1',
        title: '本地一',
        artist: '歌手一',
        filePath: '/storage/Music/a.mp3',
      ),
      const LocalMusicItem(
        id: 'local-2',
        uri: 'content://media/2',
        title: '本地二',
        filePath: '/storage/Music/b.mp3',
      ),
    ];
    final downloaded = [
      const MusicTrack(
        title: '重复的本地一',
        location: DownloadLocation.file('/storage/Music/a.mp3'),
        source: '抖音',
        filePath: '/storage/Music/a.mp3',
      ),
      const MusicTrack(
        title: '已下载三',
        location: DownloadLocation.file('/storage/Download/c.m4a'),
        source: '抖音',
        filePath: '/storage/Download/c.m4a',
      ),
      const MusicTrack(
        title: '已下载重复',
        location: DownloadLocation.file('/storage/Download/c.m4a'),
        source: '快手',
        filePath: '/storage/Download/c.m4a',
      ),
    ];
    final merged = mergeLocalMusicTracks(local: local, downloaded: downloaded);
    expect(merged.map((track) => track.title), ['本地一', '本地二', '已下载三']);
    expect(merged.first.source, localMusicSourceLabel);
    expect(merged.last.source, '抖音');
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
      localTracksLoader: () async {
        localLoads += 1;
        return const [
          MusicTrack(
            title: '本地曲',
            location: DownloadLocation.file('/local/a.mp3'),
            source: localMusicSourceLabel,
            filePath: '/local/a.mp3',
          ),
        ];
      },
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
      localTracksLoader: () async {
        localLoads += 1;
        return const [];
      },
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
}
