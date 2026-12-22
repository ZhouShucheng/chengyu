import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/music_cache/music_cache_storage.dart';
import '../../ui/ui.dart';
import '../media/media_format.dart';
import '../music/session/music_online_cache_controller.dart';
import 'media_settings.dart';

/// 音乐设置子页面：最近播放上限、在线缓存上限与缓存目录。
class MusicSettingsPage extends StatefulWidget {
  const MusicSettingsPage({super.key, required this.store, this.onlineCache});

  final MediaSettingsStore store;
  final MusicOnlineCacheController? onlineCache;

  @override
  State<MusicSettingsPage> createState() => _MusicSettingsPageState();
}

class _MusicSettingsPageState extends State<MusicSettingsPage> {
  final _recentLimit = TextEditingController();
  final _onlineCacheLimit = TextEditingController();
  final _cacheFolder = TextEditingController();
  final _cacheFolderFocus = FocusNode();
  late final MusicCacheStorage _storage;
  bool _synced = false;
  String _lastCacheFolder = '';
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _storage = widget.onlineCache?.storage ?? createMusicCacheStorage();
    widget.store.addListener(_syncFromStore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFromStore();
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncFromStore);
    _recentLimit.dispose();
    _onlineCacheLimit.dispose();
    _cacheFolder.dispose();
    _cacheFolderFocus.dispose();
    super.dispose();
  }

  void _syncFromStore() {
    if (!mounted) return;
    final settings = widget.store.settings;
    if (!_synced) {
      _synced = true;
      _lastCacheFolder = settings.cacheFolder;
      _recentLimit.text = '${settings.recentLimit}';
      _onlineCacheLimit.text = '${settings.onlineCacheLimit}';
      _cacheFolder.text = settings.cacheFolder;
      setState(() {});
      return;
    }
    if (settings.cacheFolder != _lastCacheFolder) {
      _lastCacheFolder = settings.cacheFolder;
      if (!_cacheFolderFocus.hasFocus) {
        _cacheFolder.text = settings.cacheFolder;
      }
    }
    setState(() {});
  }

  void _show(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  int? _parseLimit(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final value = int.tryParse(text);
    if (value == null || value < 0 || value > 9999) return null;
    return value;
  }

  Future<void> _saveLimits() async {
    final recent = _parseLimit(_recentLimit.text);
    final cache = _parseLimit(_onlineCacheLimit.text);
    if (recent == null || cache == null) {
      _show('请输入 0–9999 的整数', error: true);
      return;
    }
    await widget.store.setRecentLimit(recent);
    await widget.store.setOnlineCacheLimit(cache);
    if (!mounted) return;
    _recentLimit.text = '$recent';
    _onlineCacheLimit.text = '$cache';
    _show('已保存数量设置');
  }

  Future<void> _saveFolder(String raw) async {
    final cache = widget.onlineCache;
    if (cache != null) {
      final error = await cache.changeDirectory(raw);
      if (!mounted) return;
      if (error != null) {
        _show(error, error: true);
        return;
      }
      _cacheFolder.text = widget.store.settings.cacheFolder;
      _lastCacheFolder = widget.store.settings.cacheFolder;
      _show('已保存缓存目录');
      return;
    }
    final next = normalizeMusicCacheFolder(raw);
    if (next == null) {
      _show('请输入 Download 下的相对目录，不能使用绝对路径或 ..', error: true);
      return;
    }
    await widget.store.setCacheFolder(next);
    if (!mounted) return;
    _cacheFolder.text = widget.store.settings.cacheFolder;
    _lastCacheFolder = widget.store.settings.cacheFolder;
    _show('已保存缓存目录');
  }

  Future<void> _pickFolder() async {
    if (!_storage.supportsFolderPicker) return;
    try {
      final folder = await _storage.pickFolder();
      if (!mounted || folder == null) return;
      _cacheFolder.text = folder;
      await _saveFolder(folder);
    } on PlatformException catch (error) {
      if (!mounted) return;
      _show(error.message ?? '无法选择文件夹', error: true);
    } catch (_) {
      if (!mounted) return;
      _show('无法选择文件夹', error: true);
    }
  }

  Future<void> _resetFolder() async {
    _cacheFolder.text = defaultMusicCacheFolder;
    await _saveFolder(defaultMusicCacheFolder);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final settings = widget.store.settings;
          final cache = widget.onlineCache;
          final displayPath =
              cache?.displayPath ?? _storage.displayPath(settings.cacheFolder);
          return PixelPageList(
            children: [
              const PixelPageHeader(title: '音乐', showBack: true),
              SizedBox(height: t.metrics.xl),
              PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('最近播放', style: t.type.label),
                    SizedBox(height: t.metrics.xs),
                    Row(
                      children: [
                        Expanded(
                          child: PixelTextField(
                            key: const ValueKey('music-recent-limit'),
                            controller: _recentLimit,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                          ),
                        ),
                        SizedBox(width: t.metrics.sm),
                        Text('首', style: t.type.body),
                      ],
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text('0 表示关闭最近播放记录。', style: t.type.caption),
                    SizedBox(height: t.metrics.md),
                    Text('在线缓存', style: t.type.label),
                    SizedBox(height: t.metrics.xs),
                    Row(
                      children: [
                        Expanded(
                          child: PixelTextField(
                            key: const ValueKey('music-online-cache-limit'),
                            controller: _onlineCacheLimit,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                          ),
                        ),
                        SizedBox(width: t.metrics.sm),
                        Text('首', style: t.type.body),
                      ],
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text('0 表示不缓存在线歌曲。', style: t.type.caption),
                    SizedBox(height: t.metrics.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: PixelButton(
                        key: const ValueKey('music-limits-save'),
                        label: '保存数量设置',
                        primary: true,
                        onTap: () => unawaited(_saveLimits()),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: t.metrics.lg),
              PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('缓存目录', style: t.type.label),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      displayPath,
                      style: t.type.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (cache != null) ...[
                      SizedBox(height: t.metrics.xs),
                      Text(
                        '已缓存 ${cache.entries.length} 首 · '
                        '${formatBytes(cache.totalBytes)}',
                        style: t.type.caption,
                      ),
                    ],
                    SizedBox(height: t.metrics.sm),
                    PixelTextField(
                      key: const ValueKey('music-cache-folder'),
                      controller: _cacheFolder,
                      focusNode: _cacheFolderFocus,
                      hint: 'chengyu/Cache',
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      '填写 Download 下的相对目录，例如 chengyu/Cache。',
                      style: t.type.caption,
                    ),
                    SizedBox(height: t.metrics.md),
                    Wrap(
                      spacing: t.metrics.sm,
                      runSpacing: t.metrics.sm,
                      children: [
                        if (_storage.supportsFolderPicker)
                          PixelButton(
                            key: const ValueKey('music-cache-folder-pick'),
                            label: '选择文件夹',
                            onTap: () => unawaited(_pickFolder()),
                          ),
                        PixelButton(
                          key: const ValueKey('music-cache-folder-save'),
                          label: '保存目录',
                          primary: true,
                          onTap: () =>
                              unawaited(_saveFolder(_cacheFolder.text)),
                        ),
                        PixelButton(
                          key: const ValueKey('music-cache-folder-reset'),
                          label: '恢复默认',
                          onTap: () => unawaited(_resetFolder()),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_message != null) ...[
                SizedBox(height: t.metrics.md),
                Text(
                  _message!,
                  style: t.type.caption.copyWith(
                    color: _messageIsError ? t.colors.danger : t.colors.success,
                  ),
                ),
              ],
              SizedBox(height: t.metrics.xl),
            ],
          );
        },
      ),
    );
  }
}
