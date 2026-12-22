import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/netease/netease_models.dart';
import '../../../ui/ui.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../session/music_track.dart';
import '../session/netease_account_library_controller.dart';

/// 未登录时弹出网易云音乐扫码登录；已登录直接返回 true。
Future<bool> ensureNeteaseAccountLogin(
  BuildContext context,
  NeteaseAccountLibraryController library,
) async {
  if (library.isLoggedIn) return true;
  final login = library.platformLogin;
  final provider = login.provider(neteaseAccountProviderId);
  if (provider == null) {
    showPixelToast(context, '当前版本不支持网易云音乐登录');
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
    final account = login.account(neteaseAccountProviderId);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return ok;
}

String _playlistLabel(NeteaseAccountPlaylist playlist) {
  final count = playlist.trackCount;
  return count == null ? playlist.title : '${playlist.title}（$count）';
}

const String _createPlaylistAction = '__create_playlist__';

/// 把网易云音乐曲目加入官方歌单；列出「我喜欢的音乐」、自建歌单与新建歌单。
Future<void> showNeteaseAddToPlaylistSheet(
  BuildContext context,
  NeteaseAccountLibraryController library,
  MusicTrack track,
) async {
  final remote = track.remote;
  if (remote == null || remote.sourceId != 'netease') {
    showPixelToast(context, '暂未支持');
    return;
  }
  final loggedIn = await ensureNeteaseAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await library.ensureLoaded();
  if (!context.mounted) return;
  if (library.status == NeteaseLibraryStatus.error) {
    showPixelToast(context, library.error ?? '网易云音乐账号加载失败，请稍后重试');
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
  actions.add(
    PixelSheetAction(
      icon: t.icons.add,
      label: '新建歌单',
      value: _createPlaylistAction,
    ),
  );
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入歌单',
    actions: actions,
  );
  if (!context.mounted || picked == null) return;
  NeteaseAccountPlaylist? playlist;
  if (picked == _createPlaylistAction) {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建歌单',
      hint: '歌单名称',
      confirmLabel: '创建并加入',
      validator: (value) => value.trim().isEmpty ? '请输入歌单名称' : null,
    );
    if (!context.mounted || name == null) return;
    try {
      playlist = await library.createPlaylist(name);
    } on MusicFeedException catch (failure) {
      if (context.mounted) showPixelToast(context, failure.message);
      return;
    } catch (_) {
      if (context.mounted) showPixelToast(context, '新建歌单失败，请稍后重试');
      return;
    }
    if (!context.mounted) return;
  } else {
    playlist = library.playlistById(picked);
  }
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

/// 收藏 / 取消收藏网易云音乐曲目并提示结果；返回最新收藏状态，失败返回 null。
Future<bool?> toggleNeteaseAccountFavorite(
  BuildContext context,
  NeteaseAccountLibraryController library,
  MusicTrack track,
) async {
  final loggedIn = await ensureNeteaseAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return null;
  try {
    final favorite = await library.toggleFavorite(track);
    if (context.mounted) {
      showPixelToast(context, favorite ? '已收藏到网易云音乐' : '已取消收藏');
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
