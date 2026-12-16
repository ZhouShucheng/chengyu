/// SQL 执行器：数据库本身与事务内执行器共用同一组最小操作。
///
/// 平台差异（sqflite / Web 不支持）只留在 `capabilities/storage/`。
abstract interface class SqlExecutor {
  /// 执行一条不返回结果的 SQL（参数必须用 `?` 占位）。
  Future<void> execute(String sql, [List<Object?> arguments = const []]);

  /// 执行查询，返回只读行列表。
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]);
}

/// 应用本地 SQLite 能力：解析 / 下载历史与后续结构化数据落盘。
///
/// `features` 只依赖本接口；Web 等没有本地 SQLite 的平台由
/// `createLocalDatabase` 返回 null，功能层退回 JSON 文件。
abstract interface class LocalDatabase implements SqlExecutor {
  /// 在一个事务里执行多条语句；回调里必须使用传入的 [txn] 执行器。
  Future<T> transaction<T>(Future<T> Function(SqlExecutor txn) action);

  Future<void> close();
}
