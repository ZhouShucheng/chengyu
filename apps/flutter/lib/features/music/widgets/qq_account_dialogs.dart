import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/qq/qq_models.dart';
import '../../../ui/ui.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../session/qq_account_library_controller.dart';
import '../session/music_track.dart';

/// 未登录时弹出 QQ 音乐扫码登录；已登录直接返回 true。
Future<bool> ensureQqAccountLogin(
  BuildContext context,
  QqAccountLibraryController library,
) async {
  if (library.isLoggedIn) return true;
  final login = library.platformLogin;
  final provider = login.provider(qqAccountProviderId);
  if (provider == null) {
    showPixelToast(context, '当前版本不支持 QQ 音乐登录');
    return false;
  }
  if (!library.vaultSupported) {
    showPixelToast(context, '当前平台不支持安全保存登录状态');
    return false;
  }
  final ok = await showPlatformQrLoginDialog(
    context,
    provider: provider,
    controller: login,
  );
  if (ok && context.mounted) {
    final account = login.account(qqAccountProviderId);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return ok;
}

String _playlistLabel(QqAccountPlaylist playlist) {
  final count = playlist.trackCount;
  return count == null ? playlist.title : '${playlist.title}（$count）';
}

/// 把 QQ 音乐推荐曲目加入官方歌单；只列出可写目标（「我喜欢的音乐」与
/// 自建歌单）。收藏歌单只读，客户端也不提供新建歌单。
Future<void> showQqAddToPlaylistSheet(
  BuildContext context,
  QqAccountLibraryController library,
  MusicTrack track,
) async {
  final remote = track.remote;
  if (remote == null || remote.sourceId != 'qq') {
    showPixelToast(context, '暂未支持');
    return;
  }
  final loggedIn = await ensureQqAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await library.ensureLoaded();
  if (!context.mounted) return;
  if (library.status == QqLibraryStatus.error) {
    showPixelToast(context, library.error ?? 'QQ 音乐账号加载失败，请稍后重试');
    return;
  }
  final t = context.tokens;
  final actions = <PixelSheetAction<String>>[];
  final liked = library.likedPlaylist;
  if (liked != null) {
    actions.add(
      PixelSheetAction(
        icon: t.icons.favorite,
        label: _playlistLabel(liked),
        value: liked.id,
      ),
    );
  }
  for (final playlist in library.editablePlaylists) {
    actions.add(
      PixelSheetAction(
        icon: t.icons.playlist,
        label: _playlistLabel(playlist),
        value: playlist.id,
      ),
    );
  }
  if (actions.isEmpty) {
    showPixelToast(context, '暂无可添加的歌单，请先在 QQ 音乐 App 中创建歌单');
    return;
  }
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入歌单',
    actions: actions,
  );
  if (!context.mounted || picked == null) return;
  final playlist = library.playlistById(picked);
  if (playlist == null) return;
  try {
    final added = await library.addToPlaylist(playlist, track);
    if (context.mounted) {
      showPixelToast(
        context,
        added ? '已加入歌单：${playlist.title}' : '已在歌单中：${playlist.title}',
      );
    }
  } on MusicFeedException catch (failure) {
    if (context.mounted) showPixelToast(context, failure.message);
  } catch (_) {
    if (context.mounted) showPixelToast(context, '加入歌单失败，请稍后重试');
  }
}

/// 收藏 / 取消收藏 QQ 音乐推荐曲目并提示结果；返回最新收藏状态，失败返回 null。
Future<bool?> toggleQqAccountFavorite(
  BuildContext context,
  QqAccountLibraryController library,
  MusicTrack track,
) async {
  final loggedIn = await ensureQqAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return null;
  try {
    final favorite = await library.toggleFavorite(track);
    if (context.mounted) {
      showPixelToast(context, favorite ? '已收藏到 QQ 音乐' : '已取消收藏');
    }
    return favorite;
  } on MusicFeedException catch (failure) {
    if (context.mounted) showPixelToast(context, failure.message);
    return null;
  } catch (_) {
    if (context.mounted) showPixelToast(context, '操作失败，请稍后重试');
    return null;
  }
}

/// 未登录时点按需要账号的操作：弹出登录，成功后再执行 [action]。
Future<void> runWithQqAccount(
  BuildContext context,
  QqAccountLibraryController library,
  Future<void> Function() action,
) async {
  final loggedIn = await ensureQqAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await action();
}
