import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_route_tracker.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import 'mini_music_player.dart';

/// 根级音乐浮层配置：提供给每个 `pixelRoute` 外壳读取。
class MusicOverlayScope extends InheritedWidget {
  const MusicOverlayScope({
    super.key,
    required this.session,
    required this.navigatorKey,
    required this.routeTracker,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.recommendations,
    required super.child,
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

  static MusicOverlayScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MusicOverlayScope>();

  @override
  bool updateShouldNotify(MusicOverlayScope oldWidget) =>
      oldWidget.session != session ||
      oldWidget.navigatorKey != navigatorKey ||
      oldWidget.routeTracker != routeTracker ||
      oldWidget.sodaLibrary != sodaLibrary ||
      oldWidget.qqLibrary != qqLibrary ||
      oldWidget.neteaseLibrary != neteaseLibrary ||
      oldWidget.bilibiliLibrary != bilibiliLibrary ||
      oldWidget.youtubeLibrary != youtubeLibrary ||
      oldWidget.recommendations != recommendations;
}

/// 路由内容内的悬浮迷你播放条：放在 `pixelRoute` 外壳里，位于全屏页路由下方，
/// 退出全屏播放页时随底层页面一起露出；根路由的迷你条仍由 `AppShell` 负责。
class MusicRouteChrome extends StatelessWidget {
  const MusicRouteChrome({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = MusicOverlayScope.maybeOf(context);
    if (scope == null) return child;
    return ListenableBuilder(
      listenable: Listenable.merge([
        scope.session,
        scope.routeTracker.topRoute,
      ]),
      child: child,
      builder: (context, routeChild) {
        final t = context.tokens;
        final top = scope.routeTracker.topRoute.value;
        final isModal = top != null && top is! PageRoute;
        final hasTrack = scope.session.hasTrack;
        final show = hasTrack && !isModal;
        final media = MediaQuery.of(context);
        final miniHeight = MusicMiniPlayer.heightFor(t);
        final reserve = hasTrack ? miniHeight + t.metrics.xs : 0.0;
        // 始终保留 MediaQuery 包裹，避免 hasTrack 或弹窗显隐切换树形导致二级页重建、重新请求与重播入场动画。
        final content = MediaQuery(
          data: reserve == 0
              ? media
              : media.copyWith(
                  padding: media.padding.copyWith(
                    bottom: media.padding.bottom + reserve,
                  ),
                ),
          child: routeChild!,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            content,
            if (show)
              Positioned(
                left: 0,
                right: 0,
                bottom: media.padding.bottom,
                child: MusicMiniPlayer(
                  session: scope.session,
                  floating: true,
                  onOpen: () {
                    final navigator = scope.navigatorKey.currentState;
                    if (navigator == null) return;
                    unawaited(
                      openMusicPlayerFromNavigator(
                        navigator,
                        scope.session,
                        sodaLibrary: scope.sodaLibrary,
                        qqLibrary: scope.qqLibrary,
                        neteaseLibrary: scope.neteaseLibrary,
                        bilibiliLibrary: scope.bilibiliLibrary,
                        youtubeLibrary: scope.youtubeLibrary,
                        recommendations:
                            scope.recommendations ??
                            MusicRecommendationScope.maybeOf(context),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
