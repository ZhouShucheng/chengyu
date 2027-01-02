import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/pages/music_search_page.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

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

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('搜索合并已下载与本地音乐，按文件去重且已下载排在前面', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    tasks.entries.add(
      MediaHistoryEntry(
        title: '晴天',
        platform: 'douyin',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 19, 10),
        files: 1,
        bytes: 1024,
        author: '周杰伦',
        playables: [
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '晴天_音频.m4a',
            location: DownloadLocation.file('/a.m4a'),
          ),
        ],
      ),
    );
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: const [
        LocalMusicItem(
          id: 'dup',
          uri: 'content://media/external/audio/media/dup',
          title: '晴天（本地副本）',
          artist: '周杰伦',
          folder: 'Music',
          filePath: '/a.m4a',
        ),
        LocalMusicItem(
          id: '2',
          uri: 'content://media/external/audio/media/2',
          title: '夜曲',
          artist: '周杰伦',
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/yequ.mp3',
        ),
        LocalMusicItem(
          id: '3',
          uri: 'content://media/external/audio/media/3',
          title: '稻香',
          artist: '周杰伦',
          folder: 'Music',
          filePath: '/storage/emulated/0/Music/daoxiang.mp3',
        ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: MusicSearchPage(
                tasks: tasks,
                session: session,
                library: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);

    expect(find.text('输入歌名、作者或来源'), findsOneWidget);
    expect(library.allScans, 1);

    await tester.enterText(find.byType(TextField), '周杰伦');
    await _frames(tester);
    expect(find.text('晴天'), findsOneWidget);
    expect(find.text('晴天（本地副本）'), findsNothing);
    expect(find.text('夜曲'), findsOneWidget);
    expect(find.text('稻香'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('晴天')).dy,
      lessThan(tester.getTopLeft(find.text('夜曲')).dy),
    );

    // 点击结果以当前结果列表为队列播放。
    await tester.tap(find.text('夜曲'));
    await _frames(tester);
    expect(session.currentTrack?.title, '夜曲');
    expect(session.queue.map((track) => track.title), ['晴天', '夜曲', '稻香']);

    // 行尾更多 → 下一首播放（把前面的「晴天」插到当前曲后面）。
    await tester.tap(find.byKey(const ValueKey('music-search-more-0')));
    await _frames(tester);
    await tester.tap(find.text('下一首播放'));
    await _frames(tester);
    expect(session.queue.map((track) => track.title), ['夜曲', '晴天', '稻香']);

    // 匹配文件夹名。
    await tester.enterText(find.byType(TextField), 'music/周杰伦');
    await _frames(tester);
    expect(find.text('夜曲'), findsOneWidget);
    expect(find.text('晴天'), findsNothing);

    // 无结果。
    await tester.enterText(find.byType(TextField), '不存在的歌');
    await _frames(tester);
    expect(find.text('没有找到相关音乐'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);

    // 清空输入：初始提示保持图标，不显示空状态视觉成品。
    await tester.tap(find.byKey(const ValueKey('music-search-clear')));
    await _frames(tester);
    expect(find.text('输入歌名、作者或来源'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
  });

  testWidgets('搜索结果按索引错峰入场，前 8 项外直接显示', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        for (var i = 0; i < 9; i += 1)
          LocalMusicItem(
            id: 's$i',
            uri: 'content://media/external/audio/media/s$i',
            title: '歌曲$i',
            artist: '歌手',
            folder: 'Music',
            filePath: '/storage/emulated/0/Music/s$i.mp3',
          ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: MusicSearchPage(
                tasks: tasks,
                session: session,
                library: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);
    await tester.enterText(find.byType(TextField), '歌曲');
    await tester.pump();
    await tester.pump();

    final reveals = find.byType(PixelListReveal, skipOffstage: false);
    expect(reveals, findsNWidgets(9));
    final firstReveal = find.byWidgetPredicate(
      (widget) => widget is PixelListReveal && widget.index == 0,
      skipOffstage: false,
    );
    final ninthReveal = find.byWidgetPredicate(
      (widget) => widget is PixelListReveal && widget.index == 8,
      skipOffstage: false,
    );
    expect(firstReveal, findsOneWidget);
    expect(ninthReveal, findsOneWidget);
    expect(
      find.descendant(
        of: firstReveal,
        matching: find.byType(SizeTransition, skipOffstage: false),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: ninthReveal,
        matching: find.byType(SizeTransition, skipOffstage: false),
      ),
      findsNothing,
    );
    await tester.pumpAndSettle();
    expect(find.text('歌曲0'), findsOneWidget);
    expect(find.text('歌曲8'), findsOneWidget);
  });

  testWidgets('本地音乐未授权时搜索只查已下载音频且不弹权限申请', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      allItems: const [
        LocalMusicItem(
          id: '1',
          uri: 'content://media/external/audio/media/1',
          title: '本地歌曲',
          artist: '本地作者',
        ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: MusicSearchPage(
                tasks: tasks,
                session: session,
                library: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);
    expect(library.permissionRequests, 0);
    expect(library.allScans, 0);
    await tester.enterText(find.byType(TextField), '本地');
    await _frames(tester);
    expect(find.text('没有找到相关音乐'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
  });
}
