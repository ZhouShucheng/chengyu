import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_models.dart';
import '../../../ui/ui.dart';
import '../../platform_login/qr_login_dialog.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/music_track.dart';

/// 未登录时弹出 B 站扫码登录；已登录直接返回 true。
Future<bool> ensureBilibiliAccountLogin(
  BuildContext context,
  BilibiliAccountLibraryController library,
) async {
  if (library.isLoggedIn) return true;
  final login = library.platformLogin;
  final provider = login.provider(bilibiliAccountProviderId);
  if (provider == null) {
    showPixelToast(context, '当前版本不支持 B 站登录');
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
    final account = login.account(bilibiliAccountProviderId);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return ok;
}

String _folderLabel(BilibiliFavoriteFolder folder) {
  final count = folder.trackCount;
  return count == null ? folder.title : '${folder.title}（$count）';
}

const String _createFolderAction = '__create_folder__';

/// 把 B 站曲目加入账号收藏夹；列出全部收藏夹并支持新建收藏夹。
Future<void> showBilibiliAddToPlaylistSheet(
  BuildContext context,
  BilibiliAccountLibraryController library,
  MusicTrack track,
) async {
  final remote = track.remote;
  if (remote == null || remote.sourceId != 'bilibili') {
    showPixelToast(context, '暂未支持');
    return;
  }
  final loggedIn = await ensureBilibiliAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return;
  await library.ensureLoaded();
  if (!context.mounted) return;
  if (library.status == BilibiliLibraryStatus.error) {
    showPixelToast(context, library.error ?? 'B 站账号数据加载失败，请稍后重试');
    return;
  }
  final t = context.tokens;
  final actions = <PixelSheetAction<String>>[];
  for (final folder in library.folders) {
    final isDefault = folder.id == library.defaultFolder?.id;
    actions.add(
      PixelSheetAction(
        icon: isDefault ? t.icons.favorite : t.icons.playlist,
        label: _folderLabel(folder),
        value: folder.id,
      ),
    );
  }
  actions.add(
    PixelSheetAction(
      icon: t.icons.add,
      label: '新建收藏夹',
      value: _createFolderAction,
    ),
  );
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入收藏夹',
    actions: actions,
  );
  if (!context.mounted || picked == null) return;
  BilibiliFavoriteFolder? folder;
  if (picked == _createFolderAction) {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建收藏夹',
      hint: '收藏夹名称',
      confirmLabel: '创建并加入',
      validator: (value) => value.trim().isEmpty ? '请输入收藏夹名称' : null,
    );
    if (!context.mounted || name == null) return;
    try {
      folder = await library.createPlaylist(name);
    } on MusicFeedException catch (failure) {
      if (context.mounted) showPixelToast(context, failure.message);
      return;
    } catch (_) {
      if (context.mounted) showPixelToast(context, '新建收藏夹失败，请稍后重试');
      return;
    }
    if (!context.mounted) return;
  } else {
    folder = library.playlistById(picked);
  }
  if (folder == null) return;
  try {
    final added = await library.addToPlaylist(folder, track);
    if (context.mounted) {
      showPixelToast(
        context,
        added ? '已加入收藏夹：${folder.title}' : '已在收藏夹中：${folder.title}',
      );
    }
  } on MusicFeedException catch (failure) {
    if (context.mounted) showPixelToast(context, failure.message);
  } catch (_) {
    if (context.mounted) showPixelToast(context, '加入收藏夹失败，请稍后重试');
  }
}

/// 收藏 / 取消收藏 B 站曲目并提示结果；返回最新收藏状态，失败返回 null。
Future<bool?> toggleBilibiliAccountFavorite(
  BuildContext context,
  BilibiliAccountLibraryController library,
  MusicTrack track,
) async {
  final loggedIn = await ensureBilibiliAccountLogin(context, library);
  if (!loggedIn || !context.mounted) return null;
  try {
    final favorite = await library.toggleFavorite(track);
    if (context.mounted) {
      showPixelToast(context, favorite ? '已收藏到 B 站' : '已取消收藏');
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
