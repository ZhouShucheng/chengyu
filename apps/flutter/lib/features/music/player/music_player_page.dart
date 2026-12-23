import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_player_mode.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import '../widgets/music_cover_theme.dart';
import 'music_player_stage.dart';
import 'shared/music_player_style.dart';

/// 公共音乐播放器全屏竖屏页：只依赖全局会话，不接触下载历史或曲库。
///
/// 按「听歌模式」渲染经典唱机或仿汽水竖向滑动皮肤；切换模式只换皮，
/// 不打断当前播放。顶部快捷切换与侧边栏「听歌模式」读写同一个控制器。
class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({
    super.key,
    required this.session,
    this.modeController,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.recommendations,
  });

  final MusicPlaybackSession session;
  final MusicPlayerModeController? modeController;
  final SodaAccountLibraryController? sodaLibrary;
  final QqAccountLibraryController? qqLibrary;
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;
  final MusicRecommendationController? recommendations;

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> {
  @override
  void initState() {
    super.initState();
    unawaited(_enterStage());
  }

  @override
  void dispose() {
    unawaited(_restoreSystem());
    super.dispose();
  }

  Future<void> _enterStage() async {
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    } catch (_) {
      // 桌面 / 测试环境不支持方向锁定
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {
      // 不支持沉浸式时保持系统栏
    }
  }

  Future<void> _restoreSystem() async {
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    } catch (_) {
      // 忽略
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // 忽略
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = MusicPlayerModeScope.maybeOf(context);
    final modeController = widget.modeController ?? scope;
    final recommendations =
        widget.recommendations ?? MusicRecommendationScope.maybeOf(context);
    Widget buildStage(bool soda) {
      return MusicCoverTheme(
        session: widget.session,
        enabled: soda,
        child: Builder(
          builder: (context) {
            final palette = musicPlayerPaletteFor(context.tokens, soda: soda);
            return PixelMediaStage(
              background: palette.background,
              child: MusicPlayerStage(
                session: widget.session,
                modeController: modeController,
                sodaLibrary: widget.sodaLibrary,
                qqLibrary: widget.qqLibrary,
                neteaseLibrary: widget.neteaseLibrary,
                bilibiliLibrary: widget.bilibiliLibrary,
                youtubeLibrary: widget.youtubeLibrary,
                recommendations: recommendations,
                onCollapse: () => Navigator.of(context).maybePop(),
              ),
            );
          },
        ),
      );
    }

    if (modeController == null) return buildStage(false);
    return ListenableBuilder(
      listenable: modeController,
      builder: (context, _) => buildStage(modeController.isSoda),
    );
  }
}
