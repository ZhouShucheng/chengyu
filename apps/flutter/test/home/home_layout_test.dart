import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/core/home/home_tile.dart';

void main() {
  test('默认磁贴按 4 列自动排布', () {
    const tiles = [
      HomeTile(id: 'parse', size: HomeTileSize.wide),
      HomeTile(id: 'music'),
      HomeTile(id: 'ledger', shape: HomeTileShape.cut),
      HomeTile(id: 'notes', size: HomeTileSize.wide),
    ];
    final placements = packHomeGrid(tiles);
    expect(placements.map((p) => p.tile.id), [
      'parse',
      'music',
      'ledger',
      'notes',
    ]);
    expect(
      placements.map((p) => (p.tile.id, p.column, p.row, p.columns, p.rows)),
      [
        ('parse', 0, 0, 4, 2),
        ('music', 0, 2, 2, 2),
        ('ledger', 2, 2, 2, 2),
        ('notes', 0, 4, 4, 2),
      ],
    );
  });

  test('不同尺寸组合从左上角找第一个空位', () {
    const tiles = [
      HomeTile(id: 'small', size: HomeTileSize.small),
      HomeTile(id: 'tall', size: HomeTileSize.tall),
      HomeTile(id: 'wide', size: HomeTileSize.wide),
      HomeTile(id: 'large', size: HomeTileSize.large),
      HomeTile(id: 'last'),
    ];
    final placements = packHomeGrid(tiles);
    final byId = {for (final p in placements) p.tile.id: p};
    expect((byId['small']!.column, byId['small']!.row), (0, 0));
    expect((byId['tall']!.column, byId['tall']!.row), (2, 0));
    // wide 从第 5 行开始，占满四列（tall 占住右侧两列四行）。
    expect((byId['wide']!.column, byId['wide']!.row), (0, 4));
    // large 排到 wide 之后。
    expect((byId['large']!.column, byId['large']!.row), (0, 6));
    // last 自动补进第 3 行左侧空位。
    expect((byId['last']!.column, byId['last']!.row), (0, 2));
  });

  test('尺寸与形状解析、序列化与容错', () {
    const tile = HomeTile(
      id: 'parse',
      size: HomeTileSize.tall,
      shape: HomeTileShape.circle,
    );
    final restored = HomeTile.tryFromJson(tile.toJson());
    expect(restored, isNotNull);
    expect(restored!.id, 'parse');
    expect(restored.size, HomeTileSize.tall);
    expect(restored.shape, HomeTileShape.circle);
    expect(HomeTile.tryFromJson('bad'), isNull);
    expect(HomeTile.tryFromJson({'id': ''}), isNull);
    final fallback = HomeTile.tryFromJson({
      'id': 'music',
      'size': 'unknown',
      'shape': 'unknown',
    })!;
    expect(fallback.size, HomeTileSize.small);
    expect(fallback.shape, HomeTileShape.rounded);
    expect(
      HomeTileShape.values.map((shape) => shape.id),
      containsAll(['rounded', 'cut', 'pill', 'circle']),
    );
  });

  test('旧尺寸名映射到 4×4 单位，并支持新尺寸 id', () {
    expect(HomeTileSize.small.columns, 2);
    expect(HomeTileSize.small.rows, 2);
    expect(HomeTileSize.wide.columns, 4);
    expect(HomeTileSize.wide.rows, 2);
    expect(HomeTileSize.tall.columns, 2);
    expect(HomeTileSize.tall.rows, 4);
    expect(HomeTileSize.large.columns, 4);
    expect(HomeTileSize.large.rows, 4);
    expect(HomeTileSize.parse('small'), HomeTileSize.twoByTwo);
    expect(HomeTileSize.parse('wide'), HomeTileSize.fourByTwo);
    expect(HomeTileSize.parse('tall'), HomeTileSize.twoByFour);
    expect(HomeTileSize.parse('large'), HomeTileSize.fourByFour);
    expect(HomeTileSize.parse('3x3'), HomeTileSize.threeByThree);
    expect(HomeTileSize.threeByThree.id, '3x3');
    expect(HomeTileSize.values, hasLength(16));
  });

  test('列数非法时报错', () {
    expect(() => packHomeGrid(const [], columns: 0), throwsArgumentError);
  });
}
