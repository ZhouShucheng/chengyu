import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_playback.dart';

Future<void> _pumpShell(
  WidgetTester tester, {
  required FakeMusicPlaybackEngine engine,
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
            home: AppShell(
              files: FakeIosFiles(),
              playback: engine,
              mediaTasks: tasks,
              musicSession: session,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('支持播放的平台显示音乐模块与磁贴，点击模块进入音乐首页', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(session.dispose);
    addTearDown(tasks.dispose);
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);
    expect(find.byKey(const ValueKey('home-tile-music')), findsOneWidget);
    expect(find.text('音乐'), findsWidgets);

    // 首页默认磁贴顺序：解析 / 音乐 / 记账 / 笔记（本地视频不支持时隐藏）。
    await tester.tap(find.byKey(const ValueKey('home-tile-music')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-search')), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
  });

  testWidgets('不支持本地播放的平台隐藏音乐模块与磁贴', (tester) async {
    final engine = FakeMusicPlaybackEngine(supported: false);
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(session.dispose);
    addTearDown(tasks.dispose);
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);
    expect(find.byKey(const ValueKey('home-tile-music')), findsNothing);
    expect(find.text('音乐'), findsNothing);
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
