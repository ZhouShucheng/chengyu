import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/parse_session.dart';
import 'package:chengyu_app/features/media/task.dart';

void main() {
  test('解析历史每页 50 条并支持加载更多、去重置顶与清空', () async {
    final sink = _FakeParseHistorySink([
      for (var index = 0; index < 120; index += 1)
        ParseHistoryEntry(
          input: 'https://example.com/$index',
          title: '作品 $index',
          platform: 'bilibili',
          kind: 'video',
          at: DateTime(2026, 12, 16).subtract(Duration(minutes: index)),
        ),
    ]);
    final store = ParseHistoryStore(sink);
    await store.init();

    expect(store.entries, hasLength(50));
    expect(store.entries.first.title, '作品 0');
    expect(store.hasMore, isTrue);
    expect(sink.loads, 1);

    await store.loadMore();
    expect(store.entries, hasLength(100));
    expect(store.entries.last.title, '作品 99');
    expect(store.hasMore, isTrue);

    await store.loadMore();
    expect(store.entries, hasLength(120));
    expect(store.hasMore, isFalse);

    await store.loadMore();
    expect(sink.loads, 3);
    expect(store.entries, hasLength(120));

    final refreshed = ParseHistoryEntry(
      input: 'https://example.com/10',
      title: '更新后的作品',
      platform: 'bilibili',
      kind: 'video',
      at: DateTime(2026, 12, 17),
    );
    store.upsert(refreshed);
    expect(store.entries, hasLength(120));
    expect(store.entries.first.title, '更新后的作品');
    await Future<void>.delayed(Duration.zero);
    expect(sink.upserts.single.input, refreshed.input);

    store.remove('https://example.com/0');
    expect(store.entries, hasLength(119));
    await Future<void>.delayed(Duration.zero);
    expect(sink.deletes, ['https://example.com/0']);

    store.clear();
    expect(store.entries, isEmpty);
    expect(store.hasMore, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(sink.cleared, 1);
    store.dispose();
  });

  test('下载历史每页 50 条并支持加载更多与清空', () async {
    final sink = _FakeMediaHistorySink([
      for (var index = 0; index < 120; index += 1)
        MediaHistoryEntry(
          title: '下载 $index',
          platform: 'bilibili',
          kind: 'video',
          state: TaskPhase.done,
          createdAt: DateTime(2026, 12, 16).subtract(Duration(minutes: index)),
        ),
    ]);
    final store = MediaTaskStore(runner: _NoopRunner(), history: sink);
    await store.init();

    expect(store.entries, hasLength(50));
    expect(store.entries.first.title, '下载 0');
    expect(store.hasMoreHistory, isTrue);

    await store.loadMoreHistory();
    expect(store.entries, hasLength(100));
    expect(store.hasMoreHistory, isTrue);

    await store.loadMoreHistory();
    expect(store.entries, hasLength(120));
    expect(store.hasMoreHistory, isFalse);

    store.clearHistory();
    expect(store.entries, isEmpty);
    expect(store.hasMoreHistory, isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(sink.cleared, 1);
    expect(sink.entries, isEmpty);
    store.dispose();
  });
}

class _FakeParseHistorySink implements ParseHistorySink {
  _FakeParseHistorySink(this.entries);

  List<ParseHistoryEntry> entries;
  int loads = 0;
  int cleared = 0;
  final List<ParseHistoryEntry> upserts = [];
  final List<String> deletes = [];

  @override
  Future<List<ParseHistoryEntry>> load({
    int offset = 0,
    int limit = ParseHistoryStore.pageSize,
  }) async {
    loads += 1;
    if (offset >= entries.length) return const [];
    final end = offset + limit < entries.length
        ? offset + limit
        : entries.length;
    return entries.sublist(offset, end);
  }

  @override
  Future<void> upsert(ParseHistoryEntry entry) async {
    upserts.add(entry);
    entries.removeWhere((item) => item.input == entry.input);
    entries.insert(0, entry);
  }

  @override
  Future<void> delete(String input) async {
    deletes.add(input);
    entries.removeWhere((item) => item.input == input);
  }

  @override
  Future<void> clear() async {
    cleared += 1;
    entries = [];
  }
}

class _FakeMediaHistorySink implements MediaHistorySink {
  _FakeMediaHistorySink(this.entries);

  List<MediaHistoryEntry> entries;
  int cleared = 0;

  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async {
    if (offset >= entries.length) return const [];
    final end = offset + limit < entries.length
        ? offset + limit
        : entries.length;
    return entries.sublist(offset, end);
  }

  @override
  Future<void> add(MediaHistoryEntry entry) async => entries.insert(0, entry);

  @override
  Future<void> clear() async {
    cleared += 1;
    entries = [];
  }
}

class _NoopRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {}
}
