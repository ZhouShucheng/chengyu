import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/tasks_page.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/pages/music_mine_tab.dart';
import 'package:chengyu_app/features/music/pages/recent_music_page.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_library.dart';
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
}) => MediaHistoryEntry(
  title: title,
  platform: platform,
  kind: 'video',
  state: TaskPhase.done,
  createdAt: DateTime(2026, 12, 19, 10),
  files: playables.length,
  bytes: 1024,
  author: author,
  durationMs: durationMs,
  playables: playables,
);

MusicPlaybackSession _buildSession(
  FakeMusicPlaybackEngine engine,
  MemoryMusicRecentStore recent,
) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: recent,
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _pump(WidgetTester tester, Widget home) async {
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
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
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

void main() {
  testWidgets('我的 tab 展示最近播放 / 在线缓存 / 已下载音乐 / 下载管理与平台歌单标签', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore();
    final session = _buildSession(engine, recentStore);
    await session.playQueue([
      const MusicTrack(
        title: '最近播放曲目',
        location: DownloadLocation.file('/recent.m4a'),
        artist: '示例作者',
        source: '抖音',
      ),
    ], startIndex: 0);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    tasks.entries.addAll([
      _entry(
        title: '已下载歌曲',
        author: '作者甲',
        durationMs: 65000,
        playables: [_audio('已下载歌曲_音频.m4a', '/a.m4a')],
      ),
      _entry(
        title: '另一首',
        platform: 'bilibili',
        playables: [_audio('另一首_音频.m4a', '/b.m4a')],
      ),
    ]);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(
      tester,
      MusicMineTab(tasks: tasks, session: session, library: controller),
    );

    expect(find.byKey(const ValueKey('music-home-recent')), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
    expect(find.text('最近播放曲目'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-home-online-cache')),
      findsOneWidget,
    );
    expect(find.text('在线缓存'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-playlist-downloaded')),
      findsOneWidget,
    );
    expect(find.text('已下载音乐'), findsOneWidget);
    expect(find.text('2 首'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-downloads')), findsOneWidget);
    expect(find.text('下载管理'), findsOneWidget);
    expect(find.text('查看任务与历史'), findsOneWidget);

    for (final label in ['收藏', '汽水音乐', 'QQ 音乐', '网易云音乐', 'B 站', 'YouTube']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('music-tab-favorites')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-add')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-search')), findsNothing);
    expect(find.byKey(const ValueKey('music-tile-local')), findsNothing);
    expect(find.byKey(const ValueKey('music-home-menu')), findsNothing);
    expect(find.text('还没有收藏歌曲。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);

    // 切到汽水平台标签：顶部四行入口保持可见，新建歌单按钮隐藏。
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('music-home-add')), findsNothing);
    expect(find.text('已下载音乐'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-account-unavailable')),
      findsOneWidget,
    );

    // 回到收藏标签，新建歌单弹窗可打开 / 取消。
    await tester.tap(find.byKey(const ValueKey('music-tab-favorites')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('music-home-add')));
    await _frames(tester);
    expect(find.text('新建歌单'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await _frames(tester);
  });

  testWidgets('我的入口可进入最近播放、已下载音乐与下载管理页', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore();
    final session = _buildSession(engine, recentStore);
    await session.playQueue([
      const MusicTrack(
        title: '最近播放曲目',
        location: DownloadLocation.file('/recent.m4a'),
      ),
    ], startIndex: 0);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    tasks.entries.add(
      _entry(title: '已下载歌曲', playables: [_audio('已下载歌曲_音频.m4a', '/a.m4a')]),
    );
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await controller.load();

    await _pump(
      tester,
      MusicMineTab(tasks: tasks, session: session, library: controller),
    );

    // 最近播放页与清空确认。
    await tester.tap(find.byKey(const ValueKey('music-home-recent')));
    await _frames(tester);
    expect(find.byType(RecentMusicPage), findsOneWidget);
    expect(find.text('最近播放曲目'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recent-music-clear')));
    await _frames(tester);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('清空')),
    );
    await _frames(tester);
    expect(session.recentTracks, isEmpty);
    expect(find.text('还没有播放记录。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
    );
    await _frames(tester);

    // 已下载音乐二级页。
    await tester.tap(find.byKey(const ValueKey('music-playlist-downloaded')));
    await _frames(tester);
    expect(find.byType(DownloadedMusicPage), findsOneWidget);
    expect(find.text('共 1 首音频'), findsOneWidget);
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
    );
    await _frames(tester);

    // 下载管理二级页。
    await tester.tap(find.byKey(const ValueKey('music-home-downloads')));
    await _frames(tester);
    expect(find.byType(TasksPage), findsOneWidget);
  });

  testWidgets('收藏标签先展示本机歌单再展示收藏歌曲，可播放、新建 / 查看 / 移除 / 删除歌单', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _buildSession(engine, MemoryMusicRecentStore());
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final library = FakeMusicLibrary();
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    final track = const MusicTrack(
      title: '收藏曲',
      location: DownloadLocation.file('/fav.m4a'),
      source: '本地音乐',
      filePath: '/fav.m4a',
    );
    await session.taste.toggleFavorite(track);
    final playlist = await session.taste.createPlaylist('通勤');
    await session.taste.addToPlaylist(playlist.id, track);

    await _pump(
      tester,
      MusicMineTab(tasks: tasks, session: session, library: controller),
    );
    final playlistRow = find.byKey(ValueKey('music-playlist-${playlist.id}'));
    final favoriteTile = find.byKey(
      const ValueKey('music-favorite-file:/fav.m4a'),
    );
    expect(playlistRow, findsOneWidget);
    expect(favoriteTile, findsOneWidget);
    expect(find.text('本机歌单'), findsOneWidget);
    expect(find.text('收藏歌曲'), findsOneWidget);
    // 本机歌单排在收藏歌曲之前。
    expect(
      tester.getTopLeft(playlistRow).dy,
      lessThan(tester.getTopLeft(favoriteTile).dy),
    );

    // 收藏歌曲可直接播放，不再自动弹全屏播放页。
    await tester.tap(favoriteTile);
    await tester.pumpAndSettle();
    expect(session.currentTrack?.title, '收藏曲');
    expect(engine.opened.containsKey('/fav.m4a'), isTrue);

    // 进入本地歌单页：移除歌曲、删除歌单。
    await tester.tap(playlistRow);
    await tester.pumpAndSettle();
    expect(find.text('通勤'), findsOneWidget);
    expect(find.text('共 1 首歌曲'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-playlist-more-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从歌单移除'));
    await tester.pumpAndSettle();
    expect(find.text('歌单里还没有歌曲。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-playlist-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除').last);
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('music-playlist-${playlist.id}')), findsNothing);

    // 新建歌单。
    await tester.tap(find.byKey(const ValueKey('music-home-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '睡前');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(session.taste.playlists.single.name, '睡前');
    expect(find.text('睡前'), findsOneWidget);
  });
}
