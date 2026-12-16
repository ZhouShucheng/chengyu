import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/core/home/home_tile.dart';
import 'package:toolbox_app/features/home/home_layout_store.dart';

import '../support/fake_ios_files.dart';

const _defaults = [
  HomeTile(id: 'parse', size: HomeTileSize.wide),
  HomeTile(id: 'music'),
  HomeTile(id: 'ledger', shape: HomeTileShape.cut),
  HomeTile(id: 'notes', size: HomeTileSize.wide),
];

void main() {
  test('JSON sink 读写布局并兼容损坏内容', () async {
    final files = FakeIosFiles();
    final sink = JsonHomeLayoutSink(files);
    await sink.save(const [
      HomeTile(
        id: 'parse',
        size: HomeTileSize.large,
        shape: HomeTileShape.pill,
      ),
      HomeTile(
        id: 'music',
        size: HomeTileSize.tall,
        shape: HomeTileShape.circle,
      ),
    ]);
    final loaded = await sink.load();
    expect(loaded.map((tile) => tile.id), ['parse', 'music']);
    expect(loaded.first.size, HomeTileSize.large);
    expect(loaded.first.shape, HomeTileShape.pill);
    expect(loaded.last.size, HomeTileSize.tall);

    files.files['/library/application-support/home-layout.json'] = 'broken';
    expect(await sink.load(), isEmpty);
    files.files['/library/application-support/home-layout.json'] = jsonEncode({
      'version': 1,
      'tiles': [
        {'id': 'music', 'size': 'bad', 'shape': 'bad'},
        {'id': ''},
        'bad',
      ],
    });
    final tolerant = await sink.load();
    expect(tolerant.single.id, 'music');
    expect(tolerant.single.size, HomeTileSize.small);
    expect(tolerant.single.shape, HomeTileShape.rounded);
  });

  test('初始化合并已保存布局：保留顺序、丢弃未知、补齐新模块', () async {
    final sink = _MemoryLayoutSink([
      const HomeTile(id: 'notes', size: HomeTileSize.tall),
      const HomeTile(id: 'unknown', size: HomeTileSize.large),
      const HomeTile(id: 'parse', size: HomeTileSize.small),
      const HomeTile(id: 'notes', size: HomeTileSize.small),
    ]);
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();
    expect(store.tiles.map((tile) => tile.id), [
      'notes',
      'parse',
      'music',
      'ledger',
    ]);
    expect(store.tiles.first.size, HomeTileSize.tall);
    expect(store.tiles[1].size, HomeTileSize.small);
    expect(store.tiles[2].shape, HomeTileShape.rounded);
    store.dispose();
  });

  test('调整尺寸 / 形状、拖拽排序、重置都会持久化', () async {
    final sink = _MemoryLayoutSink(const []);
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();

    store.setSize('music', HomeTileSize.tall);
    store.setShape('music', HomeTileShape.circle);
    expect(
      store.tiles.firstWhere((t) => t.id == 'music').size,
      HomeTileSize.tall,
    );
    expect(
      store.tiles.firstWhere((t) => t.id == 'music').shape,
      HomeTileShape.circle,
    );
    await Future<void>.delayed(Duration.zero);
    expect(
      sink.saved.last.firstWhere((t) => t.id == 'music').size,
      HomeTileSize.tall,
    );

    store.moveTile('parse', 'ledger');
    expect(store.tiles.map((tile) => tile.id), [
      'music',
      'ledger',
      'parse',
      'notes',
    ]);
    store.moveTile('ledger', 'music');
    expect(store.tiles.map((tile) => tile.id), [
      'ledger',
      'music',
      'parse',
      'notes',
    ]);
    store.moveTile('missing', 'music');
    expect(store.tiles.map((tile) => tile.id), [
      'ledger',
      'music',
      'parse',
      'notes',
    ]);

    store.reset();
    expect(store.tiles.map((tile) => tile.id), [
      'parse',
      'music',
      'ledger',
      'notes',
    ]);
    expect(store.tiles.first.size, HomeTileSize.wide);
    expect(store.tiles[2].shape, HomeTileShape.cut);
    store.dispose();
  });

  test('编辑态与选中项、主题形状回退', () async {
    final sink = _MemoryLayoutSink(const []);
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();
    expect(store.editing, isFalse);
    store.setEditing(true);
    expect(store.editing, isTrue);
    expect(store.selectedId, 'parse');
    store.select('ledger');
    expect(store.selectedId, 'ledger');
    store.select('missing');
    expect(store.selectedId, 'ledger');
    store.setEditing(false);
    expect(store.editing, isFalse);

    const tile = HomeTile(id: 'music', shape: HomeTileShape.circle);
    expect(
      store.resolveShape(tile, const [
        HomeTileShape.rounded,
        HomeTileShape.cut,
      ]),
      HomeTileShape.rounded,
    );
    expect(
      store.resolveShape(tile, const [
        HomeTileShape.pill,
        HomeTileShape.circle,
      ]),
      HomeTileShape.circle,
    );
    expect(store.resolveShape(tile, const []), HomeTileShape.rounded);
    store.dispose();
  });
}

class _MemoryLayoutSink implements HomeLayoutSink {
  _MemoryLayoutSink(this.stored);

  List<HomeTile> stored;
  final List<List<HomeTile>> saved = [];

  @override
  Future<List<HomeTile>> load() async => List.of(stored);

  @override
  Future<void> save(List<HomeTile> tiles) async {
    stored = List.of(tiles);
    saved.add(List.of(tiles));
  }
}
