import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_models.dart';
import '../../../ui/ui.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../session/music_track.dart';
import '../session/youtube_account_library_controller.dart';

/// 未登录时弹出 YouTube 粘贴 Cookie 登录；已登录直接返回 true。
Future<bool> ensureYoutubeAccountLogin(
  BuildContext context,
  YoutubeAccountLibraryController library,
) async {
  if (library.isLoggedIn) return true;
  final login = library.platformLogin;
  final provider = login.provider(youtubeAccountProviderId);
  if (provider == null) {
    showPixelToast(context, '当前版本不支持 YouTube 登录');
    return false;
  }
  if (!library.vaultSupported) {
    showPixelToast(context, '当前平台不支持安全保存登录状态');
    return false;
  }
  final ok = await showPlatformLoginDialog(
    context,
    provider: provider,
    controller: login,
  );
  if (ok && context.mounted) {
    final account = login.account(youtubeAccountProviderId);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return ok;
}

String _playlistLabel(YoutubePlaylist playlist) {
  final count = playlist.trackCount;
  return count == null ? playlist.title : '${playlist.title}（$count）';
}

const String _likedAction = '__liked__';
const String _createPlaylistAction = '__create_playlist__';

/// 把 YouTube 曲目加入喜欢视频或账号歌单；支持新建歌单。
Future<void> showYoutubeAddToPlaylistSheet(
  BuildContext context,
  YoutubeAccountLibraryController library,
  MusicTrack track,
) async {
  final remote = track.remote;
  if (remote == null || remote.sourceId != 'youtube') {
    showPixelToast(context, '暂未支持');
    return;
  }
  final loggedIn = await ensureYoutubeAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await library.ensureLoaded();
  if (!context.mounted) return;
  if (library.status == YoutubeLibraryStatus.error) {
    showPixelToast(context, library.error ?? 'YouTube 账号数据加载失败，请稍后重试');
    return;
  }
  final t = context.tokens;
  final actions = <PixelSheetAction<String>>[
    PixelSheetAction(
      icon: library.isFavorite(track)
          ? t.icons.favoriteFilled
          : t.icons.favorite,
      label: '喜欢视频',
      value: _likedAction,
    ),
    for (final playlist in library.playlists)
      PixelSheetAction(
        icon: t.icons.playlist,
        label: _playlistLabel(playlist),
        value: playlist.id,
      ),
    PixelSheetAction(
      icon: t.icons.add,
      label: '新建歌单',
      value: _createPlaylistAction,
    ),
  ];
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入歌单',
    actions: actions,
  );
  if (!context.mounted || picked == null) return;
  if (picked == _likedAction) {
    if (library.isFavorite(track)) {
      showPixelToast(context, '已在喜欢视频中');
      return;
    }
    try {
      await library.toggleFavorite(track);
      if (context.mounted) showPixelToast(context, '已添加到喜欢视频');
    } on MusicFeedException catch (failure) {
      if (context.mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (context.mounted) showPixelToast(context, '操作失败，请稍后重试');
    }
    return;
  }
  YoutubePlaylist? playlist;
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

/// 喜欢 / 取消喜欢 YouTube 曲目并提示结果；返回最新喜欢状态，失败返回 null。
Future<bool?> toggleYoutubeAccountFavorite(
  BuildContext context,
  YoutubeAccountLibraryController library,
  MusicTrack track,
) async {
  final loggedIn = await ensureYoutubeAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return null;
  try {
    final favorite = await library.toggleFavorite(track);
    if (context.mounted) {
      showPixelToast(context, favorite ? '已添加到喜欢视频' : '已取消喜欢');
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
