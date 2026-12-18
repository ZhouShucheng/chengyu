import 'package:sqflite/sqflite.dart';

import 'local_database_types.dart';

/// Android / iOS 使用系统自带 SQLite（sqflite）；不打包额外 native 库。
LocalDatabase? createLocalDatabase({
  required Future<String> Function() directory,
  String fileName = 'chengyu.db',
}) => _SqfliteLocalDatabase(directory: directory, fileName: fileName);

class _SqfliteLocalDatabase implements LocalDatabase {
  _SqfliteLocalDatabase({required this.directory, required this.fileName});

  final Future<String> Function() directory;
  final String fileName;
  Future<Database>? _opening;
  bool _closed = false;

  Future<Database> _open() {
    if (_closed) return Future.error(StateError('本地数据库已关闭'));
    return _opening ??= _openNow();
  }

  Future<Database> _openNow() async {
    final root = await directory();
    return openDatabase('$root/$fileName');
  }

  @override
  Future<void> execute(String sql, [List<Object?> arguments = const []]) async {
    final db = await _open();
    await db.execute(sql, arguments);
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]) async {
    final db = await _open();
    return db.rawQuery(sql, arguments);
  }

  @override
  Future<T> transaction<T>(Future<T> Function(SqlExecutor txn) action) async {
    final db = await _open();
    return db.transaction<T>((txn) => action(_SqfliteExecutor(txn)));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final opening = _opening;
    _opening = null;
    if (opening == null) return;
    try {
      final db = await opening;
      if (db.isOpen) await db.close();
    } catch (_) {
      // 打开失败时没有可关闭的连接
    }
  }
}

class _SqfliteExecutor implements SqlExecutor {
  const _SqfliteExecutor(this._executor);

  final DatabaseExecutor _executor;

  @override
  Future<void> execute(String sql, [List<Object?> arguments = const []]) =>
      _executor.execute(sql, arguments);

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]) => _executor.rawQuery(sql, arguments);
}
