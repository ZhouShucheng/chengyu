import 'local_database_types.dart';

/// Web 等没有本地 SQLite 的平台返回 null，功能层继续用原有 JSON 存储。
LocalDatabase? createLocalDatabase({
  required Future<String> Function() directory,
  String fileName = 'toolbox.db',
}) => null;
