import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_route_tracker.dart';
import '../../../ui/ui.dart';
import 'mini_music_player.dart';
import '../player/music_navigation.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';

/// 根级音乐浮层：在全屏舞台、弹窗之外，为二级页面提供迷你播放条。
///
/// 根路由（AppShell）自己的迷你条放在底部导航上方，由 AppShell 渲染；
/// 这里只处理被推入的普通页面。
class MusicOverlayHost extends StatefulWidget {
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
  State<MusicOverlayHost> createState() => _MusicOverlayHostState();
}

class _MusicOverlayHostState extends State<MusicOverlayHost> {
  late final MediaStageController _stageController = MediaStageController();

  @override
  void dispose() {
    _stageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.session,
        widget.routeTracker.topRoute,
        widget.routeTracker.atRoot,
        _stageController,
      ]),
      builder: (context, _) {
        final t = context.tokens;
        final route = widget.routeTracker.topRoute.value;
        final atRoot = widget.routeTracker.atRoot.value;
        final isModal = route != null && route is! PageRoute;
        final show =
            widget.session.hasTrack &&
            !atRoot &&
            !_stageController.active &&
            !isModal;
        final media = MediaQuery.of(context);
        final miniHeight = MusicMiniPlayer.heightFor(t);
        Widget child = widget.child;
        if (show) {
          final reserve = miniHeight + t.metrics.xs;
          child = MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(
                bottom: media.padding.bottom + reserve,
              ),
            ),
            child: child,
          );
        }
        return MediaStageScope(
          controller: _stageController,
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              if (show)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: media.padding.bottom,
                  child: MusicMiniPlayer(
                    session: widget.session,
                    floating: true,
                    onOpen: () {
                      final navigator = widget.navigatorKey.currentState;
                      if (navigator == null) return;
                      unawaited(
                        openMusicPlayerFromNavigator(
                          navigator,
                          widget.session,
                          sodaLibrary: widget.sodaLibrary,
                          qqLibrary: widget.qqLibrary,
                          neteaseLibrary: widget.neteaseLibrary,
                          bilibiliLibrary: widget.bilibiliLibrary,
                          youtubeLibrary: widget.youtubeLibrary,
                          recommendations:
                              widget.recommendations ??
                              MusicRecommendationScope.maybeOf(context),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
