import 'dart:io';

import 'package:flutter/services.dart';

import 'music_library_stub.dart';
import 'music_library_types.dart';

/// Android 本机音乐库：通过 `chengyu/music_library` 通道读取 MediaStore、
/// SAF 文件夹与内嵌封面；其他原生平台暂不支持。
class ChannelMusicLibrary implements MusicLibrary {
  const ChannelMusicLibrary({this.supportedOverride});

  final bool? supportedOverride;

  static const MethodChannel _channel = MethodChannel('chengyu/music_library');

  @override
  bool get supported => supportedOverride ?? Platform.isAndroid;

  MusicLibraryPermission _permission(Object? raw) => '$raw' == 'granted'
      ? MusicLibraryPermission.granted
      : MusicLibraryPermission.denied;

  @override
  Future<MusicLibraryPermission> permissionStatus() async {
    if (!supported) return MusicLibraryPermission.denied;
    try {
      return _permission(await _channel.invokeMethod<Object?>('status'));
    } catch (_) {
      return MusicLibraryPermission.denied;
    }
  }

  @override
  Future<MusicLibraryPermission> requestPermission() async {
    if (!supported) return MusicLibraryPermission.denied;
    try {
      return _permission(
        await _channel.invokeMethod<Object?>('requestPermission'),
      );
    } catch (_) {
      return MusicLibraryPermission.denied;
    }
  }

  @override
  Future<void> openSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (_) {
      // 设置页打不开时保持当前页面
    }
  }

  List<LocalMusicItem> _parseItems(Object? raw) {
    if (raw is! List) return const [];
    final items = <LocalMusicItem>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      try {
        items.add(LocalMusicItem.fromMap(entry.cast<Object?, Object?>()));
      } catch (_) {
        // 忽略字段损坏的单条音频
      }
    }
    return items;
  }

  @override
  Future<List<LocalMusicItem>> listAllMusic() async {
    if (!supported) return const [];
    try {
      return _parseItems(await _channel.invokeMethod<Object?>('listAllMusic'));
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<LocalMusicItem>> listMusicInFolders(List<String> treeUris) async {
    if (!supported || treeUris.isEmpty) return const [];
    try {
      return _parseItems(
        await _channel.invokeMethod<Object?>('listMusicInFolders', {
          'uris': treeUris,
        }),
      );
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<MusicFolder?> pickFolder() async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('pickFolder');
      if (raw is! Map) return null;
      return MusicFolder.fromMap(raw.cast<Object?, Object?>());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> releaseFolder(String treeUri) async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('releaseFolder', {'uri': treeUri});
    } catch (_) {
      // 授权已失效时忽略
    }
  }

  @override
  Future<Uint8List?> loadArtwork(String uri) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<Uint8List>('loadArtwork', {
        'uri': uri,
      });
    } catch (_) {
      return null;
    }
  }
}

MusicLibrary createMusicLibrary() => Platform.isAndroid
    ? const ChannelMusicLibrary()
    : const UnsupportedMusicLibrary();
