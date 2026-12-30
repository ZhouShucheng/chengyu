import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'cover_tint.dart';

/// 从内存图片字节提取氛围主色（低饱和中等偏深底色）；失败返回 null。
Future<Color?> extractAmbientColorFromBytes(Uint8List bytes) {
  if (bytes.isEmpty) return Future.value(null);
  return extractAmbientColorFromProvider(MemoryImage(bytes));
}

/// 从任意 [ImageProvider] 解码一帧并提取氛围主色；失败或超时返回 null。
Future<Color?> extractAmbientColorFromProvider(ImageProvider provider) async {
  final completer = Completer<Color?>();
  final stream = provider.resolve(const ImageConfiguration());
  late final ImageStreamListener listener;

  void finish(Color? color) {
    if (completer.isCompleted) return;
    stream.removeListener(listener);
    completer.complete(color);
  }

  listener = ImageStreamListener((info, _) {
    final image = info.image;
    unawaited(() async {
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) {
          finish(null);
          return;
        }
        final rgba = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final dominant = dominantAmbientColorFromRgba(
          rgba,
          image.width,
          image.height,
        );
        finish(dominant == null ? null : coverAmbientColor(dominant));
      } catch (_) {
        finish(null);
      }
    }());
  }, onError: (_, _) => finish(null));
  stream.addListener(listener);
  return completer.future.timeout(
    const Duration(seconds: 3),
    onTimeout: () {
      stream.removeListener(listener);
      return null;
    },
  );
}
