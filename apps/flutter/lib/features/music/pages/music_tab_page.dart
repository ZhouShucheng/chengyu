import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../ui/ui.dart';
import '../../media/task.dart';
import '../../video/session/video_progress_store.dart';
import 'charts_page.dart';
import 'downloaded_music_page.dart';
import 'local_music_page.dart';
import 'music_mine_tab.dart';
import 'recommended_playlists_page.dart';
import '../player/music_player_stage.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/music_library_controller.dart';
import '../session/music_online_cache_controller.dart';
import '../session/music_player_mode.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../widgets/music_cover_theme.dart';

/// 统一音乐 tab：顶部一行「菜单 / 歌单·榜单·推荐·我的·音乐库 / 搜索」，
/// 不再分推荐页与主页两级；两种听歌模式共用，顶部 tab 固定置顶。
class MusicTabPage extends StatefulWidget {
  const MusicTabPage({
    super.key,
    required this.tasks,
    required this.session,
    required this.feedSession,
    required this.library,
    required this.modeController,
    this.recommendations,
    this.active = true,
    this.selectedTab = 2,
    this.onTabChanged,
    this.onOpenSearch,
    this.menuButton,
    this.onOpenRecommendationSettings,
    this.playback,
    this.playerSystem,
    this.progressStore,
    this.onVideoPlaybackStarted,
    this.onlineCache,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
  });

  static const tabs = ['歌单', '榜单', '推荐', '我的', '音乐库'];
  static const recommendTabIndex = 2;

  final MediaTaskStore tasks;

  /// 普通播放器会话（歌单 / 榜单 / 我的 / 音乐库点歌用）。
  final MusicPlaybackSession session;

  /// 推荐流会话（「推荐」tab 的竖滑推荐流）。
  final MusicPlaybackSession feedSession;
  final MusicLibraryController library;
  final MusicPlayerModeController modeController;
  final MusicRecommendationController? recommendations;

  /// 当前音乐 tab 是否真正可见（选中底部音乐 tab 且没有二级页面遮挡）。
  final bool active;

  /// 父级持有的顶部 tab 选中项；不传时页面自管。
  final int selectedTab;
  final ValueChanged<int>? onTabChanged;
  final VoidCallback? onOpenSearch;

  /// 由 AppShell 注入的三横线菜单按钮（带动画，打开侧边栏抽屉）。
  final Widget? menuButton;
  final VoidCallback? onOpenRecommendationSettings;
  final PlaybackEngine? playback;
  final PlayerSystem? playerSystem;
  final VideoProgressStore? progressStore;
  final VoidCallback? onVideoPlaybackStarted;
  final MusicOnlineCacheController? onlineCache;
  final SodaAccountLibraryController? sodaLibrary;
  final QqAccountLibraryController? qqLibrary;
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;

  @override
  State<MusicTabPage> createState() => _MusicTabPageState();
}

class _MusicTabPageState extends State<MusicTabPage> {
  late int _tab;
  late final Set<int> _visited;

  @override
  void initState() {
    super.initState();
    _tab = widget.selectedTab.clamp(0, MusicTabPage.tabs.length - 1);
    _visited = {_tab};
  }

  @override
  void didUpdateWidget(covariant MusicTabPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.selectedTab.clamp(0, MusicTabPage.tabs.length - 1);
    if (next != oldWidget.selectedTab && next != _tab) {
      _tab = next;
      _visited.add(next);
    }
  }

  void _select(int index) {
    if (index == _tab) return;
    setState(() {
      _tab = index;
      _visited.add(index);
    });
    widget.onTabChanged?.call(index);
  }

  void _openDownloadedMusic() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) =>
            DownloadedMusicPage(tasks: widget.tasks, session: widget.session),
      ),
    );
  }

  Widget _buildRecommendTab() {
    return ListenableBuilder(
      listenable: widget.modeController,
      builder: (context, _) {
        final soda = widget.modeController.isSoda;
        return MusicCoverTheme(
          session: widget.feedSession,
          enabled: soda,
          applySystemOverlay: false,
          child: MusicPlayerStage(
            session: widget.feedSession,
            modeController: widget.modeController,
            embedded: true,
            active: widget.active && _tab == MusicTabPage.recommendTabIndex,
            onCollapse: () {},
            onOpenSearch: widget.onOpenSearch,
            onOpenLocal: () => _select(4),
            onOpenDownloaded: _openDownloadedMusic,
            recommendations: widget.recommendations,
            sodaLibrary: widget.sodaLibrary,
            qqLibrary: widget.qqLibrary,
            neteaseLibrary: widget.neteaseLibrary,
            bilibiliLibrary: widget.bilibiliLibrary,
            youtubeLibrary: widget.youtubeLibrary,
            onOpenRecommendationSettings: widget.onOpenRecommendationSettings,
          ),
        );
      },
    );
  }

  Widget _tabContent(int index) {
    return switch (index) {
      0 => RecommendedPlaylistsPage(
        session: widget.session,
        recommendations: widget.recommendations,
        embedded: true,
      ),
      1 => ChartsPage(
        session: widget.session,
        recommendations: widget.recommendations,
        embedded: true,
      ),
      2 => _buildRecommendTab(),
      3 => MusicMineTab(
        tasks: widget.tasks,
        session: widget.session,
        library: widget.library,
        playback: widget.playback,
        playerSystem: widget.playerSystem,
        progressStore: widget.progressStore,
        onVideoPlaybackStarted: widget.onVideoPlaybackStarted,
        onlineCache: widget.onlineCache,
        sodaLibrary: widget.sodaLibrary,
        qqLibrary: widget.qqLibrary,
        neteaseLibrary: widget.neteaseLibrary,
        bilibiliLibrary: widget.bilibiliLibrary,
        youtubeLibrary: widget.youtubeLibrary,
      ),
      _ => LocalMusicPage(
        controller: widget.library,
        session: widget.session,
        embedded: true,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
          child: Row(
            children: [
              SizedBox(
                width: t.metrics.buttonHeight,
                height: t.metrics.buttonHeight,
                child: widget.menuButton,
              ),
              Expanded(
                child: PixelTopTabs(
                  key: const ValueKey('music-top-tabs'),
                  labels: MusicTabPage.tabs,
                  selected: _tab,
                  onChanged: _select,
                  keyPrefix: 'music-top-tab',
                  centered: true,
                  dense: true,
                ),
              ),
              if (widget.onOpenSearch != null)
                PixelIconButton(
                  key: const ValueKey('music-top-search'),
                  icon: t.icons.musicSearch,
                  label: '搜索',
                  transparent: true,
                  accent: false,
                  color: t.type.heading.color ?? t.colors.text,
                  iconSize: t.metrics.buttonHeight - t.metrics.sm * 2,
                  onTap: widget.onOpenSearch,
                )
              else
                SizedBox(
                  width: t.metrics.buttonHeight,
                  height: t.metrics.buttonHeight,
                ),
            ],
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              for (var index = 0; index < MusicTabPage.tabs.length; index += 1)
                if (_visited.contains(index))
                  KeyedSubtree(
                    key: ValueKey('music-tab-page-$index'),
                    child: _tabContent(index),
                  )
                else
                  const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }
}
