import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../core/home/home_edit_method.dart';
import '../../core/home/home_tile.dart';

const Set<HomeEditMethod> defaultHomeEditMethods = {HomeEditMethod.icon};

/// 首页布局落盘快照：磁贴顺序 / 尺寸 / 形状与编辑入口。
class HomeLayoutData {
  const HomeLayoutData({
    required this.tiles,
    this.editMethods = const <HomeEditMethod>{},
  });

  final List<HomeTile> tiles;
  final Set<HomeEditMethod> editMethods;
}

/// 首页磁贴布局的落盘接口。
abstract interface class HomeLayoutSink {
  Future<HomeLayoutData> load();
  Future<void> save(HomeLayoutData data);
}

/// `<support>/home-layout.json`：保存磁贴顺序、尺寸、形状与编辑入口。
class JsonHomeLayoutSink implements HomeLayoutSink {
  JsonHomeLayoutSink(this.files);

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/home-layout.json';

  @override
  Future<HomeLayoutData> load() async {
    try {
      final text = await files.readText(await _filePath());
      if (text == null || text.isEmpty) {
        return const HomeLayoutData(tiles: []);
      }
      final decoded = jsonDecode(text);
      final raw = decoded is Map ? decoded['tiles'] : decoded;
      final tiles = <HomeTile>[];
      if (raw is List) {
        for (final item in raw) {
          final tile = HomeTile.tryFromJson(item);
          if (tile != null) tiles.add(tile);
        }
      }
      final methods = <HomeEditMethod>{};
      final rawMethods = decoded is Map ? decoded['editMethods'] : null;
      if (rawMethods is List) {
        for (final item in rawMethods) {
          final method = HomeEditMethod.parse(item);
          if (method != null) methods.add(method);
        }
      }
      return HomeLayoutData(tiles: tiles, editMethods: methods);
    } catch (_) {
      return const HomeLayoutData(tiles: []);
    }
  }

  @override
  Future<void> save(HomeLayoutData data) async {
    try {
      final methods = data.editMethods.toList()
        ..sort((a, b) => a.index.compareTo(b.index));
      await files.writeText(
        await _filePath(),
        jsonEncode({
          'version': 1,
          'editMethods': [for (final method in methods) method.id],
          'tiles': [for (final tile in data.tiles) tile.toJson()],
        }),
      );
    } catch (_) {
      // 布局写失败不影响本次编辑
    }
  }
}

/// 首页磁贴顺序、尺寸、形状、编辑入口与编辑态；模块增删时自动合并默认项。
class HomeLayoutStore extends ChangeNotifier {
  HomeLayoutStore({
    required this.sink,
    required List<HomeTile> defaults,
    Set<HomeEditMethod> defaultEditMethods = defaultHomeEditMethods,
  }) : _defaults = List.unmodifiable(defaults),
       _defaultEditMethods = Set.unmodifiable(
         defaultEditMethods.isEmpty
             ? defaultHomeEditMethods
             : defaultEditMethods,
       ) {
    _tiles = List.of(_defaults);
    _editMethods = _defaultEditMethods;
  }

  final HomeLayoutSink sink;
  final List<HomeTile> _defaults;
  final Set<HomeEditMethod> _defaultEditMethods;
  late List<HomeTile> _tiles;
  late Set<HomeEditMethod> _editMethods;
  bool _editing = false;
  String? _selectedId;
  bool _disposed = false;

  List<HomeTile> get tiles => List.unmodifiable(_tiles);
  Set<HomeEditMethod> get editMethods => _editMethods;
  bool get editing => _editing;
  String? get selectedId => _selectedId;

  Future<void> init() async {
    try {
      final loaded = await sink.load();
      if (_disposed) return;
      final saved = loaded.tiles;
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
      _editMethods = loaded.editMethods.isEmpty
          ? _defaultEditMethods
          : Set.unmodifiable(loaded.editMethods);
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

  /// 多选切换编辑入口；最后一个选中项再点保持选中，至少保留一种方式。
  void toggleEditMethod(HomeEditMethod method) {
    if (_disposed) return;
    final next = Set<HomeEditMethod>.of(_editMethods);
    if (!next.remove(method)) next.add(method);
    if (next.isEmpty) return;
    _editMethods = Set.unmodifiable(next);
    notifyListeners();
    _persist();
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
    unawaited(
      sink.save(
        HomeLayoutData(
          tiles: List<HomeTile>.unmodifiable(_tiles),
          editMethods: _editMethods,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
