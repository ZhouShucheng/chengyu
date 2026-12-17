/// 首页磁贴尺寸：4×4 单位网格里的占格数。
///
/// 旧版本的四个名称继续作为兼容别名：旧 `small` 视觉上等于新 `2×2`，
/// `wide` 等于 `4×2`，`tall` 等于 `2×4`，`large` 等于 `4×4`。
enum HomeTileSize {
  oneByOne(columns: 1, rows: 1),
  twoByOne(columns: 2, rows: 1),
  threeByOne(columns: 3, rows: 1),
  fourByOne(columns: 4, rows: 1),
  oneByTwo(columns: 1, rows: 2),
  twoByTwo(columns: 2, rows: 2),
  threeByTwo(columns: 3, rows: 2),
  fourByTwo(columns: 4, rows: 2),
  oneByThree(columns: 1, rows: 3),
  twoByThree(columns: 2, rows: 3),
  threeByThree(columns: 3, rows: 3),
  fourByThree(columns: 4, rows: 3),
  oneByFour(columns: 1, rows: 4),
  twoByFour(columns: 2, rows: 4),
  threeByFour(columns: 3, rows: 4),
  fourByFour(columns: 4, rows: 4);

  const HomeTileSize({required this.columns, required this.rows});

  final int columns;
  final int rows;

  /// 旧版 2×2 网格里的尺寸名，映射到等价的 4×4 单位尺寸。
  static const HomeTileSize small = twoByTwo;
  static const HomeTileSize wide = fourByTwo;
  static const HomeTileSize tall = twoByFour;
  static const HomeTileSize large = fourByFour;

  String get id =>
      '$columns'
      'x'
      '$rows';

  static HomeTileSize? parse(Object? raw) {
    final value = '${raw ?? ''}'.trim();
    final legacy = switch (value) {
      'small' => small,
      'wide' => wide,
      'tall' => tall,
      'large' => large,
      _ => null,
    };
    if (legacy != null) return legacy;
    for (final size in values) {
      if (size.id == value || size.name == value) return size;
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
List<HomeGridPlacement> packHomeGrid(List<HomeTile> tiles, {int columns = 4}) {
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
