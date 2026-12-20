import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/music_artwork_loader.dart';
import 'music_track.dart';

/// 从曲目封面图提取主色，用于仿汽水音乐 tab / 全屏播放器的局部配色与整页背景。
///
/// 只做内存缓存，不落盘、不打印封面地址；失败或无封面返回 null，
/// 由调用方回退主题 `soda` 令牌。
class MusicCoverColorCache {
  MusicCoverColorCache._();

  static const int _maxEntries = 80;
  static final LinkedHashMap<String, Color?> _cache =
      LinkedHashMap<String, Color?>();
  static final Map<String, Future<Color?>> _pending = {};

  /// 测试可注入固定主色；返回 null 表示按无封面处理。
  @visibleForTesting
  static Future<Color?> Function(MusicTrack track)? loaderOverride;

  static String _key(MusicTrack track) {
    final cover = track.cover?.trim() ?? '';
    if (cover.isEmpty) return '';
    final headers = coverHeadersKey(track);
    return headers.isEmpty ? cover : '$cover|$headers';
  }

  static String coverHeadersKey(MusicTrack track) {
    if (track.coverHeaders.isEmpty) return '';
    final entries = track.coverHeaders.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.map((e) => '${e.key}=${e.value.hashCode}').join('&');
  }

  /// 是否已有该曲目的取色结果（包括「无封面 / 失败」）。
  static bool contains(MusicTrack track) => _cache.containsKey(_key(track));

  /// 同步读取已缓存主色；未缓存或失败返回 null。
  static Color? peek(MusicTrack track) => _cache[_key(track)];

  static Future<Color?> load(MusicTrack track) {
    final key = _key(track);
    if (key.isEmpty) return Future.value(null);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    final pending = _pending[key];
    if (pending != null) return pending;
    final future = () async {
      Color? color;
      try {
        final override = loaderOverride;
        color = override != null
            ? await override(track)
            : await _extractFromTrack(track);
      } catch (_) {
        color = null;
      }
      _pending.remove(key);
      _cache.remove(key);
      _cache[key] = color;
      while (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      return color;
    }();
    _pending[key] = future;
    return future;
  }

  static Future<Color?> _extractFromTrack(MusicTrack track) async {
    final cover = track.cover?.trim() ?? '';
    if (cover.isEmpty) return null;
    if (cover.startsWith(localArtworkPrefix)) {
      final uri = cover.substring(localArtworkPrefix.length);
      final bytes = await MusicArtworkCache.load(uri);
      if (bytes == null || bytes.isEmpty) return null;
      return _extractFromBytes(bytes);
    }
    if (!cover.startsWith('http://') && !cover.startsWith('https://')) {
      return null;
    }
    final provider = NetworkImage(cover, headers: track.coverHeaders);
    final image = await _resolveProvider(provider);
    if (image == null) return null;
    final resized = await _downscale(image, 48);
    return _colorFromImage(resized);
  }

  static Future<ui.Image?> _resolveProvider(ImageProvider provider) {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(info.image);
      },
      onError: (_, _) {
        stream.removeListener(listener);
        if (!completer.isCompleted) completer.complete(null);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  static Future<Color?> _extractFromBytes(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
      final frame = await codec.getNextFrame();
      image = frame.image;
      return await _colorFromImage(image);
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static Future<ui.Image> _downscale(ui.Image source, int side) async {
    if (source.width <= side && source.height <= side) return source;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final w = source.width * math.min(1.0, side / source.width);
    final h = source.height * math.min(1.0, side / source.height);
    canvas.drawImageRect(
      source,
      ui.Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
      ui.Rect.fromCenter(
        center: ui.Offset(side / 2, side / 2),
        width: math.min(w, side.toDouble()).toDouble(),
        height: math.min(h, side.toDouble()).toDouble(),
      ),
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(side, side);
    picture.dispose();
    return image;
  }

  static Future<Color?> _colorFromImage(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    return dominantColorFromRgba(
      data.buffer.asUint8List(),
      image.width,
      image.height,
    );
  }

  /// 把图像像素量化为立体的主色：跳过近黑 / 近白 / 透明，按饱和度加权取最优色桶。
  static Color? dominantColorFromRgba(Uint8List rgba, int width, int height) {
    final total = width * height;
    if (total <= 0 || rgba.length < total * 4) return null;
    final buckets = <int, List<double>>{};
    var anyAlpha = false;
    for (var i = 0; i < total; i += 1) {
      final off = i * 4;
      final a = rgba[off + 3];
      if (a < 128) continue;
      anyAlpha = true;
      final r = rgba[off];
      final g = rgba[off + 1];
      final b = rgba[off + 2];
      final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
      if (hsl.lightness >= 0.96 || hsl.lightness <= 0.04) continue;
      final weight = 0.35 + hsl.saturation * 1.65;
      final bucket = ((r >> 5) << 10) | ((g >> 5) << 5) | (b >> 5);
      final sums = buckets.putIfAbsent(bucket, () => [0, 0, 0, 0, 0]);
      sums[0] += r * weight;
      sums[1] += g * weight;
      sums[2] += b * weight;
      sums[3] += weight;
      sums[4] += 1;
    }
    if (!anyAlpha) return null;
    List<double>? best;
    for (final sums in buckets.values) {
      if (best == null || sums[3] > best[3]) best = sums;
    }
    if (best == null || best[3] <= 0) return null;
    final r = (best[0] / best[3]).round().clamp(0, 255);
    final g = (best[1] / best[3]).round().clamp(0, 255);
    final b = (best[2] / best[3]).round().clamp(0, 255);
    return Color.fromARGB(255, r, g, b);
  }

  @visibleForTesting
  static void resetForTest() {
    _cache.clear();
    _pending.clear();
    loaderOverride = null;
  }
}
