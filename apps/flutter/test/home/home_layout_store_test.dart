import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/core/home/home_edit_method.dart';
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
  test('JSON sink 读写布局与编辑入口并兼容损坏内容', () async {
    final files = FakeIosFiles();
    final sink = JsonHomeLayoutSink(files);
    await sink.save(
      const HomeLayoutData(
        tiles: [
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
        ],
        editMethods: {HomeEditMethod.icon, HomeEditMethod.pull},
      ),
    );
    final loaded = await sink.load();
    expect(loaded.tiles.map((tile) => tile.id), ['parse', 'music']);
    expect(loaded.tiles.first.size, HomeTileSize.large);
    expect(loaded.tiles.first.shape, HomeTileShape.pill);
    expect(loaded.tiles.last.size, HomeTileSize.tall);
    expect(loaded.editMethods, {HomeEditMethod.icon, HomeEditMethod.pull});

    files.files['/library/application-support/home-layout.json'] = 'broken';
    final broken = await sink.load();
    expect(broken.tiles, isEmpty);
    expect(broken.editMethods, isEmpty);
    files.files['/library/application-support/home-layout.json'] = jsonEncode({
      'version': 1,
      'tiles': [
        {'id': 'music', 'size': 'bad', 'shape': 'bad'},
        {'id': ''},
        'bad',
      ],
    });
    final tolerant = await sink.load();
    expect(tolerant.tiles.single.id, 'music');
    expect(tolerant.tiles.single.size, HomeTileSize.small);
    expect(tolerant.tiles.single.shape, HomeTileShape.rounded);
    expect(tolerant.editMethods, isEmpty);

    files.files['/library/application-support/home-layout.json'] = jsonEncode({
      'version': 1,
      'editMethods': ['pull', 'unknown', 'pull', 3],
      'tiles': <Object>[],
    });
    expect((await sink.load()).editMethods, {HomeEditMethod.pull});
  });

  test('初始化合并已保存布局，并补默认编辑入口', () async {
    final sink = _MemoryLayoutSink(const [
      HomeTile(id: 'notes', size: HomeTileSize.tall),
      HomeTile(id: 'unknown', size: HomeTileSize.large),
      HomeTile(id: 'parse', size: HomeTileSize.small),
      HomeTile(id: 'notes', size: HomeTileSize.small),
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
    expect(store.editMethods, {HomeEditMethod.icon});
    store.dispose();
  });

  test('初始化读取已保存的编辑入口', () async {
    final sink = _MemoryLayoutSink(
      const [],
      editMethods: const {
        HomeEditMethod.icon,
        HomeEditMethod.pull,
        HomeEditMethod.longPress,
      },
    );
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();
    expect(store.editMethods, {
      HomeEditMethod.icon,
      HomeEditMethod.pull,
      HomeEditMethod.longPress,
    });
    store.dispose();
  });

  test('调整尺寸 / 形状、拖拽排序、重置都会持久化，编辑入口不被重置', () async {
    final sink = _MemoryLayoutSink(const []);
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();

    store.toggleEditMethod(HomeEditMethod.pull);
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
      sink.saved.last.tiles.firstWhere((t) => t.id == 'music').size,
      HomeTileSize.tall,
    );
    expect(sink.saved.last.editMethods, {
      HomeEditMethod.icon,
      HomeEditMethod.pull,
    });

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
    expect(store.editMethods, {HomeEditMethod.icon, HomeEditMethod.pull});
    store.dispose();
  });

  test('首页编辑入口多选、全选且至少保留一个', () async {
    final sink = _MemoryLayoutSink(const []);
    final store = HomeLayoutStore(sink: sink, defaults: _defaults);
    await store.init();
    expect(store.editMethods, {HomeEditMethod.icon});

    store.toggleEditMethod(HomeEditMethod.pull);
    expect(store.editMethods, {HomeEditMethod.icon, HomeEditMethod.pull});
    store.toggleEditMethod(HomeEditMethod.longPress);
    expect(store.editMethods, {
      HomeEditMethod.icon,
      HomeEditMethod.pull,
      HomeEditMethod.longPress,
    });
    store.toggleEditMethod(HomeEditMethod.icon);
    expect(store.editMethods, {HomeEditMethod.pull, HomeEditMethod.longPress});
    store.toggleEditMethod(HomeEditMethod.pull);
    expect(store.editMethods, {HomeEditMethod.longPress});
    final savedCount = sink.saved.length;
    store.toggleEditMethod(HomeEditMethod.longPress);
    expect(store.editMethods, {HomeEditMethod.longPress});
    expect(sink.saved.length, savedCount);
    await Future<void>.delayed(Duration.zero);
    expect(sink.saved.last.editMethods, {HomeEditMethod.longPress});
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
  _MemoryLayoutSink(this.stored, {this.editMethods = const {}});

  List<HomeTile> stored;
  Set<HomeEditMethod> editMethods;
  final List<HomeLayoutData> saved = [];

  @override
  Future<HomeLayoutData> load() async =>
      HomeLayoutData(tiles: List.of(stored), editMethods: Set.of(editMethods));

  @override
  Future<void> save(HomeLayoutData data) async {
    stored = List.of(data.tiles);
    editMethods = Set.of(data.editMethods);
    saved.add(
      HomeLayoutData(
        tiles: List.of(data.tiles),
        editMethods: Set.of(data.editMethods),
      ),
    );
  }
}
