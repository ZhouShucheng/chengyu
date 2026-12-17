import 'dart:convert';

import '../../capabilities/files/app_files.dart';
import 'bookmark_store.dart';

/// 一次多文件 / 分享导入的汇总结果。
class BookmarkImportBatchResult {
  const BookmarkImportBatchResult({
    required this.fileCount,
    required this.added,
    required this.duplicates,
    required this.failedFiles,
    this.singleOutcome,
  });

  final int fileCount;
  final int added;
  final int duplicates;
  final List<String> failedFiles;

  /// 只选了一个文件且导入成功时保留原始统计（书签 / 文件夹总数）。
  final BookmarkImportOutcome? singleOutcome;

  int get failedCount => failedFiles.length;
  bool get hasFailures => failedFiles.isNotEmpty;
  bool get hasImported => added > 0 || duplicates > 0;
}

/// 逐个导入一批 HTML 文件：跨文件同名文件夹继续合并、重复书签跳过；
/// 单个文件读取或识别失败不影响其他文件。
BookmarkImportBatchResult importBookmarkFiles(
  BookmarkStore store,
  List<PickedFile> files,
) {
  var added = 0;
  var duplicates = 0;
  final failed = <String>[];
  BookmarkImportOutcome? singleOutcome;
  for (final file in files) {
    final name = file.name.trim().isEmpty ? '未命名文件' : file.name.trim();
    final bytes = file.bytes;
    if (bytes == null || file.error != null) {
      failed.add(name);
      continue;
    }
    final html = utf8.decode(bytes, allowMalformed: true);
    if (html.trim().isEmpty) {
      failed.add(name);
      continue;
    }
    final outcome = store.importHtml(html);
    if (outcome == null) {
      failed.add(name);
      continue;
    }
    added += outcome.added;
    duplicates += outcome.duplicates;
    if (files.length == 1) singleOutcome = outcome;
  }
  return BookmarkImportBatchResult(
    fileCount: files.length,
    added: added,
    duplicates: duplicates,
    failedFiles: List.unmodifiable(failed),
    singleOutcome: singleOutcome,
  );
}
