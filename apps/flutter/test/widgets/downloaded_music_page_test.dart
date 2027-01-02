import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_playback.dart';

MediaPlayable _audio(String name, String path) => MediaPlayable(
  kind: MediaPlayableKind.audio,
  name: name,
  location: DownloadLocation.file(path),
);

MediaHistoryEntry _entry({
  required String title,
  String platform = 'douyin',
  String? author,
  int? durationMs,
  List<MediaPlayable> playables = const [],
  TaskPhase state = TaskPhase.done,
}) => MediaHistoryEntry(
  title: title,
  platform: platform,
  kind: 'video',
  state: state,
  createdAt: DateTime(2026, 12, 19, 10),
  files: playables.length,
  bytes: 1024,
  author: author,
  durationMs: durationMs,
  playables: playables,
);

Future<void> _pump(
  WidgetTester tester, {
  required MediaTaskStore tasks,
  required MusicPlaybackSession session,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: DownloadedMusicPage(tasks: tasks, session: session),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('下载音频列表按历史顺序展示曲目信息，旧记录与失败记录被忽略', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.addAll([
      _entry(
        title: '第一首作品',
        author: '作者甲',
        durationMs: 65000,
        playables: [
          _audio('第一首作品_音频.m4a', '/a.m4a'),
          const MediaPlayable(
            kind: MediaPlayableKind.image,
            name: '封面.jpg',
            location: DownloadLocation.file('/cover.jpg'),
          ),
        ],
      ),
      _entry(
        title: '第二首作品',
        platform: 'bilibili',
        playables: [_audio('第二首作品_音频.m4a', '/b.m4a')],
      ),
      _entry(title: '旧记录', playables: const []),
      _entry(
        title: '失败记录',
        state: TaskPhase.failed,
        playables: [_audio('失败.m4a', '/f.m4a')],
      ),
    ]);
    await _pump(tester, tasks: store, session: session);

    expect(find.text('共 2 首音频'), findsOneWidget);
    expect(find.text('第一首作品'), findsOneWidget);
    expect(find.text('作者甲 · 抖音'), findsOneWidget);
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('第二首作品'), findsOneWidget);
    expect(find.text('未知作者 · B 站'), findsOneWidget);
    expect(find.text('旧记录'), findsNothing);
    expect(find.text('失败记录'), findsNothing);
  });

  testWidgets('点击曲目以当前列表为队列播放，更多菜单支持下一首播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.addAll([
      _entry(
        title: '第一首作品',
        author: '作者甲',
        playables: [_audio('第一首作品_音频.m4a', '/a.m4a')],
      ),
      _entry(
        title: '第二首作品',
        platform: 'bilibili',
        playables: [_audio('第二首作品_音频.m4a', '/b.m4a')],
      ),
    ]);
    await _pump(tester, tasks: store, session: session);

    await tester.tap(find.text('第二首作品'));
    await tester.pump();
    expect(find.byType(DownloadedMusicPage), findsOneWidget);
    expect(session.playing, isTrue);
    expect(session.currentTrack?.title, '第二首作品');
    expect(session.queue.map((track) => track.title), ['第一首作品', '第二首作品']);
    expect(engine.opened['/b.m4a']!.playCalls, 1);

    await tester.tap(find.byKey(const ValueKey('music-row-more-0')));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(session.queue.map((track) => track.title), ['第二首作品', '第一首作品']);
    expect(session.currentTrack?.title, '第二首作品');
    expect(session.playing, isTrue);
  });

  testWidgets('没有下载音频时显示空态', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.add(_entry(title: '只有视频', playables: const []));
    await _pump(tester, tasks: store, session: session);
    expect(find.text('还没有下载音频。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
  });
}

class _NoopRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {}
}

class _NullHistory implements MediaHistorySink {
  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async => const [];

  @override
  Future<void> add(MediaHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}
}
