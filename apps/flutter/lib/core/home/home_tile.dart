/// 首页磁贴尺寸：两列网格里的占格数。
enum HomeTileSize {
  small(columns: 1, rows: 1),
  wide(columns: 2, rows: 1),
  tall(columns: 1, rows: 2),
  large(columns: 2, rows: 2);

  const HomeTileSize({required this.columns, required this.rows});

  final int columns;
  final int rows;

  String get id => name;

  static HomeTileSize? parse(Object? raw) {
    final value = '${raw ?? ''}'.trim();
    for (final size in values) {
      if (size.name == value) return size;
    }
    return null;
  }
}

/// 首页磁贴外观预设；主题通过 `homeShapes` 决定可用集合。
enum HomeTileShape {
  rounded,
  cut,
  pill,
  circle;

  String get id => name;

  static HomeTileShape? parse(Object? raw) {
    final value = '${raw ?? ''}'.trim();
    for (final shape in values) {
      if (shape.name == value) return shape;
    }
    return null;
  }
}

const List<HomeTileShape> defaultHomeTileShapes = [
  HomeTileShape.rounded,
  HomeTileShape.cut,
  HomeTileShape.pill,
  HomeTileShape.circle,
];

/// 首页一张功能磁贴的配置：功能 id、尺寸与形状。
class HomeTile {
  const HomeTile({
    required this.id,
    this.size = HomeTileSize.small,
    this.shape = HomeTileShape.rounded,
  });

  final String id;
  final HomeTileSize size;
  final HomeTileShape shape;

  HomeTile copyWith({HomeTileSize? size, HomeTileShape? shape}) =>
      HomeTile(id: id, size: size ?? this.size, shape: shape ?? this.shape);

  Map<String, dynamic> toJson() => {
    'id': id,
    'size': size.id,
    'shape': shape.id,
  };

  /// 损坏或未知字段返回 null，由调用方回退默认布局。
  static HomeTile? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    if (id.isEmpty) return null;
    final size = HomeTileSize.parse(raw['size']) ?? HomeTileSize.small;
    final shape = HomeTileShape.parse(raw['shape']) ?? HomeTileShape.rounded;
    return HomeTile(id: id, size: size, shape: shape);
  }
}

/// 磁贴在两列网格中的位置与占格。
class HomeGridPlacement {
  const HomeGridPlacement({
    required this.tile,
    required this.column,
    required this.row,
    required this.columns,
    required this.rows,
  });

  final HomeTile tile;
  final int column;
  final int row;
  final int columns;
  final int rows;
}

/// 按给定顺序把磁贴自动排进网格：每张从头扫描第一个能放下的位置。
List<HomeGridPlacement> packHomeGrid(List<HomeTile> tiles, {int columns = 2}) {
  if (columns < 1) throw ArgumentError.value(columns, 'columns', '必须大于 0');
  final occupied = <(int, int)>{};
  final placements = <HomeGridPlacement>[];
  for (final tile in tiles) {
    final width = tile.size.columns > columns ? columns : tile.size.columns;
    final height = tile.size.rows;
    var row = 0;
    int? placedColumn;
    while (placedColumn == null) {
      for (var column = 0; column <= columns - width; column += 1) {
        var free = true;
        for (var dy = 0; dy < height && free; dy += 1) {
          for (var dx = 0; dx < width; dx += 1) {
            if (occupied.contains((row + dy, column + dx))) {
              free = false;
              break;
            }
          }
        }
        if (!free) continue;
        placedColumn = column;
        for (var dy = 0; dy < height; dy += 1) {
          for (var dx = 0; dx < width; dx += 1) {
            occupied.add((row + dy, column + dx));
          }
        }
        placements.add(
          HomeGridPlacement(
            tile: tile,
            column: column,
            row: row,
            columns: width,
            rows: height,
          ),
        );
        break;
      }
      if (placedColumn == null) row += 1;
    }
  }
  return placements;
}
