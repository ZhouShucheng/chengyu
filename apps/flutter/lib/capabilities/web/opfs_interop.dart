import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart';

/// `FileSystemDirectoryHandle.values()` 尚未包含在 package:web 1.1.2 的
/// 生成绑定里；这里用最小 JS 互操作列出 OPFS 目录的直接子项。
Future<List<({String name, String kind})>> opfsListDirectory(
  FileSystemDirectoryHandle directory,
) async {
  final handle = directory as JSObject;
  final iterator = handle.callMethod<JSObject>('values'.toJS);
  final result = <({String name, String kind})>[];
  while (true) {
    final step = await iterator
        .callMethod<JSPromise<JSObject>>('next'.toJS)
        .toDart;
    final done = step.getProperty<JSBoolean>('done'.toJS).toDart;
    if (done) break;
    final value = step.getProperty<JSAny?>('value'.toJS);
    if (value == null) continue;
    final entry = value as JSObject;
    result.add((
      name: entry.getProperty<JSString>('name'.toJS).toDart,
      kind: entry.getProperty<JSString>('kind'.toJS).toDart,
    ));
  }
  return result;
}
