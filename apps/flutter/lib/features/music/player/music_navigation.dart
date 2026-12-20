import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_player_mode.dart';
import '../session/music_session.dart';
import 'music_player_page.dart';

/// 打开公共全屏音乐播放器；返回时播放继续。
Future<void> openMusicPlayer(
  BuildContext context,
  MusicPlaybackSession session, {
  MusicPlayerModeController? modeController,
}) {
  final mode = modeController ?? MusicPlayerModeScope.maybeOf(context);
  return Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => MusicPlayerPage(session: session, modeController: mode),
    ),
  );
}

/// 从根 Navigator（全局迷你播放条）展开全屏播放器。
Future<void> openMusicPlayerFromNavigator(
  NavigatorState navigator,
  MusicPlaybackSession session, {
  MusicPlayerModeController? modeController,
}) {
  final mode =
      modeController ?? MusicPlayerModeScope.maybeOf(navigator.context);
  return navigator.push(
    pixelRoute<void>(
      navigator.context,
      (_) => MusicPlayerPage(session: session, modeController: mode),
    ),
  );
}
