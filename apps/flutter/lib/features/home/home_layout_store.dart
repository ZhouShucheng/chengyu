import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/home/home_tile.dart';

/// 首页磁贴布局的落盘接口。
abstract interface class HomeLayoutSink {
  Future<List<HomeTile>> load();
  Future<void> save(List<HomeTile> tiles);
}

/// `<support>/home-layout.json`：只保存磁贴顺序、尺寸与形状。
class JsonHomeLayoutSink implements HomeLayoutSink {
  JsonHomeLayoutSink(this.files);

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/home-layout.json';

  @override
  Future<List<HomeTile>> load() async {
    try {
      final text = await files.readText(await _filePath());
      if (text == null || text.isEmpty) return const [];
      final decoded = jsonDecode(text);
      final raw = decoded is Map ? decoded['tiles'] : decoded;
      if (raw is! List) return const [];
      final tiles = <HomeTile>[];
      for (final item in raw) {
        final tile = HomeTile.tryFromJson(item);
        if (tile != null) tiles.add(tile);
      }
      return tiles;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(List<HomeTile> tiles) async {
    try {
      await files.writeText(
        await _filePath(),
        jsonEncode({
          'version': 1,
          'tiles': tiles.map((tile) => tile.toJson()).toList(),
        }),
      );
    } catch (_) {
      // 布局写失败不影响本次编辑
    }
  }
}

/// 首页磁贴顺序、尺寸、形状与编辑态；模块增删时自动合并默认项。
class HomeLayoutStore extends ChangeNotifier {
  HomeLayoutStore({required this.sink, required List<HomeTile> defaults})
    : _defaults = List.unmodifiable(defaults) {
    _tiles = List.of(_defaults);
  }

  final HomeLayoutSink sink;
  final List<HomeTile> _defaults;
  late List<HomeTile> _tiles;
  bool _editing = false;
  String? _selectedId;
  bool _disposed = false;

  List<HomeTile> get tiles => List.unmodifiable(_tiles);
  bool get editing => _editing;
  String? get selectedId => _selectedId;

  Future<void> init() async {
    try {
      final saved = await sink.load();
      if (_disposed) return;
      final known = {for (final tile in _defaults) tile.id};
      final merged = <HomeTile>[];
      final seen = <String>{};
      for (final tile in saved) {
        if (!known.contains(tile.id) || !seen.add(tile.id)) continue;
        merged.add(tile);
      }
      for (final tile in _defaults) {
        if (seen.add(tile.id)) merged.add(tile);
      }
      _tiles = merged;
      if (_selectedId != null &&
          !_tiles.any((tile) => tile.id == _selectedId)) {
        _selectedId = _tiles.isEmpty ? null : _tiles.first.id;
      }
      notifyListeners();
    } catch (_) {
      // 读取失败保持默认布局
    }
  }

  void setEditing(bool value) {
    if (_disposed || _editing == value) return;
    _editing = value;
    if (value &&
        (_selectedId == null || !_tiles.any((t) => t.id == _selectedId))) {
      _selectedId = _tiles.isEmpty ? null : _tiles.first.id;
    }
    notifyListeners();
  }

  void select(String id) {
    if (_disposed || _selectedId == id) return;
    if (!_tiles.any((tile) => tile.id == id)) return;
    _selectedId = id;
    notifyListeners();
  }

  void setSize(String id, HomeTileSize size) {
    _update(id, (tile) => tile.size == size ? tile : tile.copyWith(size: size));
  }

  void setShape(String id, HomeTileShape shape) {
    _update(
      id,
      (tile) => tile.shape == shape ? tile : tile.copyWith(shape: shape),
    );
  }

  /// 把拖拽磁贴移动到目标磁贴的原位置：向后拖落在目标之后，向前落在目标之前。
  void moveTile(String draggedId, String targetId) {
    if (_disposed || draggedId == targetId) return;
    final from = _tiles.indexWhere((tile) => tile.id == draggedId);
    final to = _tiles.indexWhere((tile) => tile.id == targetId);
    if (from < 0 || to < 0) return;
    final next = List<HomeTile>.of(_tiles);
    final moved = next.removeAt(from);
    next.insert(to, moved);
    _tiles = next;
    notifyListeners();
    _persist();
  }

  void reset() {
    if (_disposed) return;
    _tiles = List.of(_defaults);
    if (_tiles.isNotEmpty &&
        (_selectedId == null || !_tiles.any((t) => t.id == _selectedId))) {
      _selectedId = _tiles.first.id;
    }
    notifyListeners();
    _persist();
  }

  /// 主题可用形状变化时回退到第一个可用形状，不修改已保存的偏好。
  HomeTileShape resolveShape(HomeTile tile, List<HomeTileShape> available) {
    if (available.isEmpty) return HomeTileShape.rounded;
    return available.contains(tile.shape) ? tile.shape : available.first;
  }

  void _update(String id, HomeTile Function(HomeTile tile) update) {
    if (_disposed) return;
    final index = _tiles.indexWhere((tile) => tile.id == id);
    if (index < 0) return;
    final current = _tiles[index];
    final next = update(current);
    if (identical(next, current)) return;
    final list = List<HomeTile>.of(_tiles);
    list[index] = next;
    _tiles = list;
    notifyListeners();
    _persist();
  }

  void _persist() {
    unawaited(sink.save(List<HomeTile>.unmodifiable(_tiles)));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
