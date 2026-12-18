import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

/// 把 Dart 字节包成浏览器 Blob。
Blob webBlobFromBytes(
  List<int> bytes, {
  String type = 'application/octet-stream',
}) {
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final parts = <BlobPart>[data.toJS];
  return Blob(parts.toJS, BlobPropertyBag(type: type));
}

/// 触发浏览器“另存为”下载；对象 URL 延迟回收，避免下载尚未开始就被释放。
void saveBlobAsFile(Blob blob, String fileName) {
  final url = URL.createObjectURL(blob);
  final anchor = HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  Timer(const Duration(seconds: 10), () {
    URL.revokeObjectURL(url);
  });
}

void saveBytesAsFile(
  List<int> bytes,
  String fileName, {
  String type = 'application/octet-stream',
}) {
  saveBlobAsFile(webBlobFromBytes(bytes, type: type), fileName);
}

/// 新标签打开外部直链；`noreferrer` 避免抖音 CDN 拒绝本站 Referer。
void openExternalUrl(String url) {
  final anchor = HTMLAnchorElement()
    ..href = url
    ..target = '_blank'
    ..rel = 'noreferrer noopener'
    ..style.display = 'none';
  document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
}

String? readWebLocalStorage(String key) {
  try {
    return window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeWebLocalStorage(String key, String value) {
  try {
    window.localStorage.setItem(key, value);
  } catch (_) {
    // 隐私模式 / 存储已满时忽略
  }
}
