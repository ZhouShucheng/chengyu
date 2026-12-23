import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_player_mode.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import 'music_player_page.dart';

/// 打开公共全屏音乐播放器；返回时播放继续。
Future<void> openMusicPlayer(
  BuildContext context,
  MusicPlaybackSession session, {
  MusicPlayerModeController? modeController,
  SodaAccountLibraryController? sodaLibrary,
  QqAccountLibraryController? qqLibrary,
  NeteaseAccountLibraryController? neteaseLibrary,
  BilibiliAccountLibraryController? bilibiliLibrary,
  YoutubeAccountLibraryController? youtubeLibrary,
  MusicRecommendationController? recommendations,
}) {
  final mode = modeController ?? MusicPlayerModeScope.maybeOf(context);
  final library = sodaLibrary ?? SodaAccountLibraryScope.read(context);
  final qq = qqLibrary ?? QqAccountLibraryScope.read(context);
  final netease = neteaseLibrary ?? NeteaseAccountLibraryScope.read(context);
  final bilibili = bilibiliLibrary ?? BilibiliAccountLibraryScope.read(context);
  final youtube = youtubeLibrary ?? YoutubeAccountLibraryScope.read(context);
  final rec = recommendations ?? MusicRecommendationScope.maybeOf(context);
  return Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => MusicPlayerPage(
        session: session,
        modeController: mode,
        sodaLibrary: library,
        qqLibrary: qq,
        neteaseLibrary: netease,
        bilibiliLibrary: bilibili,
        youtubeLibrary: youtube,
        recommendations: rec,
      ),
    ),
  );
}

/// 从根 Navigator（全局迷你播放条）展开全屏播放器。
Future<void> openMusicPlayerFromNavigator(
  NavigatorState navigator,
  MusicPlaybackSession session, {
  MusicPlayerModeController? modeController,
  SodaAccountLibraryController? sodaLibrary,
  QqAccountLibraryController? qqLibrary,
  NeteaseAccountLibraryController? neteaseLibrary,
  BilibiliAccountLibraryController? bilibiliLibrary,
  YoutubeAccountLibraryController? youtubeLibrary,
  MusicRecommendationController? recommendations,
}) {
  final mode =
      modeController ?? MusicPlayerModeScope.maybeOf(navigator.context);
  final library =
      sodaLibrary ?? SodaAccountLibraryScope.read(navigator.context);
  final qq = qqLibrary ?? QqAccountLibraryScope.read(navigator.context);
  final netease =
      neteaseLibrary ?? NeteaseAccountLibraryScope.read(navigator.context);
  final bilibili =
      bilibiliLibrary ?? BilibiliAccountLibraryScope.read(navigator.context);
  final youtube =
      youtubeLibrary ?? YoutubeAccountLibraryScope.read(navigator.context);
  final rec =
      recommendations ?? MusicRecommendationScope.maybeOf(navigator.context);
  return navigator.push(
    pixelRoute<void>(
      navigator.context,
      (_) => MusicPlayerPage(
        session: session,
        modeController: mode,
        sodaLibrary: library,
        qqLibrary: qq,
        neteaseLibrary: netease,
        bilibiliLibrary: bilibili,
        youtubeLibrary: youtube,
        recommendations: rec,
      ),
    ),
  );
}

/// 从歌单 / 本地音乐 / 已下载 / 搜索等列表播放一组曲目：先启动普通播放器，
/// 仿汽水模式下再自动进入它的全屏播放页（退出后由迷你条继续回到全屏页）。
Future<void> playMusicQueue(
  BuildContext context,
  MusicPlaybackSession session,
  List<MusicTrack> tracks, {
  int startIndex = 0,
  SodaAccountLibraryController? sodaLibrary,
  QqAccountLibraryController? qqLibrary,
  NeteaseAccountLibraryController? neteaseLibrary,
  BilibiliAccountLibraryController? bilibiliLibrary,
  YoutubeAccountLibraryController? youtubeLibrary,
  MusicRecommendationController? recommendations,
}) async {
  await session.playQueue(tracks, startIndex: startIndex);
  if (!context.mounted) return;
  final mode = MusicPlayerModeScope.maybeOf(context);
  if ((mode?.isSoda ?? false) && session.hasTrack) {
    await openMusicPlayer(
      context,
      session,
      modeController: mode,
      sodaLibrary: sodaLibrary,
      qqLibrary: qqLibrary,
      neteaseLibrary: neteaseLibrary,
      bilibiliLibrary: bilibiliLibrary,
      youtubeLibrary: youtubeLibrary,
      recommendations:
          recommendations ?? MusicRecommendationScope.maybeOf(context),
    );
  }
}
