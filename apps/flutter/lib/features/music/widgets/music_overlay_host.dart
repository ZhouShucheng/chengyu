import 'package:material_ui/material_ui.dart';

import '../../../app/app_route_tracker.dart';
import '../../../ui/ui.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import 'music_route_chrome.dart';

/// 根级音乐浮层配置入口：通过 `PixelRouteChromeScope` 让所有 `pixelRoute`
/// 二级页自动渲染底部悬浮迷你条；根路由自己的迷你条仍由 `AppShell` 渲染。
class MusicOverlayHost extends StatelessWidget {
  const MusicOverlayHost({
    super.key,
    required this.session,
    required this.navigatorKey,
    required this.routeTracker,
    required this.child,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.recommendations,
  });

  final MusicPlaybackSession session;
  final GlobalKey<NavigatorState> navigatorKey;
  final AppRouteTracker routeTracker;
  final SodaAccountLibraryController? sodaLibrary;
  final QqAccountLibraryController? qqLibrary;
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;
  final MusicRecommendationController? recommendations;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MusicOverlayScope(
      session: session,
      navigatorKey: navigatorKey,
      routeTracker: routeTracker,
      sodaLibrary: sodaLibrary,
      qqLibrary: qqLibrary,
      neteaseLibrary: neteaseLibrary,
      bilibiliLibrary: bilibiliLibrary,
      youtubeLibrary: youtubeLibrary,
      recommendations: recommendations,
      child: PixelRouteChromeScope(
        builder: _wrapMusicRouteChrome,
        child: child,
      ),
    );
  }
}

Widget _wrapMusicRouteChrome(BuildContext context, Widget child) =>
    MusicRouteChrome(child: child);
