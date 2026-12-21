import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/soda/soda_car_account.dart';
import '../../../ui/ui.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../session/soda_account_library_controller.dart';
import '../session/music_track.dart';

/// 未登录时弹出汽水音乐车机版扫码登录；已登录直接返回 true。
Future<bool> ensureSodaAccountLogin(
  BuildContext context,
  SodaAccountLibraryController library,
) async {
  if (library.isLoggedIn) return true;
  final login = library.platformLogin;
  final provider = login.provider(sodaAccountProviderId);
  if (provider == null) {
    showPixelToast(context, '当前版本不支持汽水音乐登录');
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
    final account = login.account(sodaAccountProviderId);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return ok;
}

/// 把汽水推荐曲目加入官方歌单；支持选择自建歌单或新建歌单后加入。
Future<void> showSodaAddToPlaylistSheet(
  BuildContext context,
  SodaAccountLibraryController library,
  MusicTrack track,
) async {
  final remote = track.remote;
  if (remote == null || remote.sourceId != 'soda') {
    showPixelToast(context, '暂未支持');
    return;
  }
  final loggedIn = await ensureSodaAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await library.ensureLoaded();
  if (!context.mounted) return;
  if (library.status == SodaLibraryStatus.error) {
    showPixelToast(context, library.error ?? '汽水音乐账号加载失败，请稍后重试');
    return;
  }
  final t = context.tokens;
  final playlists = library.editablePlaylists;
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入歌单',
    actions: [
      for (final playlist in playlists)
        PixelSheetAction(
          icon: t.icons.playlist,
          label: '${playlist.title}（${playlist.trackCount}）',
          value: playlist.id,
        ),
      PixelSheetAction(icon: t.icons.add, label: '新建歌单', value: '__new__'),
    ],
  );
  if (!context.mounted || picked == null) return;
  if (picked == '__new__') {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建歌单',
      hint: '歌单名称',
      confirmLabel: '创建',
      validator: (value) => value.trim().isEmpty ? '请输入歌单名称' : null,
    );
    if (!context.mounted || name == null) return;
    SodaAccountPlaylist created;
    try {
      created = await library.createPlaylist(name);
    } on MusicFeedException catch (failure) {
      if (context.mounted) showPixelToast(context, failure.message);
      return;
    } catch (_) {
      if (context.mounted) showPixelToast(context, '新建歌单失败，请稍后重试');
      return;
    }
    try {
      await library.addToPlaylist(created, track);
      if (context.mounted) {
        showPixelToast(context, '已加入歌单：${created.title}');
      }
    } on MusicFeedException catch (failure) {
      if (context.mounted) {
        showPixelToast(context, '已创建歌单：${created.title}，${failure.message}');
      }
    } catch (_) {
      if (context.mounted) {
        showPixelToast(context, '已创建歌单：${created.title}，加入歌曲失败');
      }
    }
    return;
  }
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

/// 收藏 / 取消收藏汽水推荐曲目并提示结果；返回最新收藏状态，失败返回 null。
Future<bool?> toggleSodaAccountFavorite(
  BuildContext context,
  SodaAccountLibraryController library,
  MusicTrack track,
) async {
  final loggedIn = await ensureSodaAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return null;
  try {
    final favorite = await library.toggleFavorite(track);
    if (context.mounted) {
      showPixelToast(context, favorite ? '已收藏到汽水音乐' : '已取消收藏');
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
Future<void> runWithSodaAccount(
  BuildContext context,
  SodaAccountLibraryController library,
  Future<void> Function() action,
) async {
  final loggedIn = await ensureSodaAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await action();
}
