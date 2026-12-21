import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';

/// 把本地 / 已下载曲目加入本地歌单；支持选择已有歌单或新建歌单。
Future<void> showAddToPlaylistSheet(
  BuildContext context,
  MusicPlaybackSession session,
  MusicTrack track,
) async {
  if (track.isRemote) {
    showPixelToast(context, '暂未支持');
    return;
  }
  final t = context.tokens;
  await session.taste.ensureLoaded();
  if (!context.mounted) return;
  final playlists = session.taste.playlists;
  final picked = await showPixelActionSheet<String>(
    context: context,
    title: '加入歌单',
    actions: [
      for (final playlist in playlists)
        PixelSheetAction(
          icon: t.icons.playlist,
          label: '${playlist.name}（${playlist.tracks.length}）',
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
    final playlist = await session.taste.createPlaylist(name);
    await session.taste.addToPlaylist(playlist.id, track);
    if (context.mounted) showPixelToast(context, '已加入歌单：${playlist.name}');
    return;
  }
  final playlist = session.taste.playlistById(picked);
  if (playlist == null) return;
  final added = await session.taste.addToPlaylist(picked, track);
  if (context.mounted) {
    showPixelToast(
      context,
      added ? '已加入歌单：${playlist.name}' : '已在歌单中：${playlist.name}',
    );
  }
}
