import 'package:flutter/painting.dart';

/// Web 端不启用本地缓存封面。
ImageProvider? musicArtworkFileImage(String path) => null;

/// Web 端委托浏览器 [NetworkImage]；浏览器会自动携带自己的 UA，
/// 并忽略脚本设置的 `User-Agent` 等禁用请求头。
ImageProvider musicArtworkImage(
  String url, {
  Map<String, String> headers = const {},
  double scale = 1.0,
}) =>
    NetworkImage(url, scale: scale, headers: headers.isEmpty ? null : headers);
