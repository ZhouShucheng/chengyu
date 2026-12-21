import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/music_artwork_loader.dart';
import 'music_track.dart';

/// 封面分析结果：主色（用于局部配色）+ 封面明暗从暗到亮的方向
/// （用于决定播放页整屏渐变方向）。
class MusicCoverProfile {
  const MusicCoverProfile({
    required this.color,
    this.ambientColor,
    this.lightDirection = fallbackLightDirection,
    this.textureBytes,
  });

  /// 封面接近纯色 / 无法判断方向时的默认方向（从上到下亮度递增）。
  static const Offset fallbackLightDirection = Offset(0, 1);

  /// 封面主色（饱和度加权的主色桶，用于保留封面的强调色 / 主色倾向）。
  final Color color;

  /// 封面模糊 / 面积平均后的原始氛围色；缺失时回退 [color]。
  final Color? ambientColor;

  /// 用于仿汽水音乐播放页的原始氛围色（低分辨率平均，近似毛玻璃底色）。
  Color get ambient => ambientColor ?? color;

  /// 归一化向量：x 向右为正、y 向下为正，从封面较暗区域指向较亮区域。
  final Offset lightDirection;

  /// 取色时顺带生成的低分辨率封面 PNG，供仿汽水播放页做封面虚化底；
  /// 测试注入的纯色 / 无封面 profile 为 null，调用方回退渐变。
  final Uint8List? textureBytes;
}

/// 从曲目封面图提取主色与明暗方向，用于仿汽水音乐 tab / 全屏播放器的局部配色
/// 与整页背景。
///
/// 只做内存缓存，不落盘、不打印封面地址；失败或无封面返回 null，
/// 由调用方回退主题 `soda` 令牌。
class MusicCoverColorCache {
  MusicCoverColorCache._();

  static const int _maxEntries = 80;
  static final LinkedHashMap<String, MusicCoverProfile?> _cache =
      LinkedHashMap<String, MusicCoverProfile?>();
  static final Map<String, Future<MusicCoverProfile?>> _pending = {};

  /// 测试可注入固定主色；返回 null 表示按无封面处理。
  @visibleForTesting
  static Future<Color?> Function(MusicTrack track)? loaderOverride;

  /// 测试可注入完整分析结果（含明暗方向）；优先于 [loaderOverride]。
  @visibleForTesting
  static Future<MusicCoverProfile?> Function(MusicTrack track)?
  profileLoaderOverride;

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

  /// 同步读取已缓存分析结果；未缓存或失败返回 null。
  static MusicCoverProfile? peekProfile(MusicTrack track) =>
      _cache[_key(track)];

  /// 同步读取已缓存主色；未缓存或失败返回 null。
  static Color? peek(MusicTrack track) => peekProfile(track)?.color;

  /// 只取主色（兼容旧调用方）。
  static Future<Color?> load(MusicTrack track) async =>
      (await loadProfile(track))?.color;

  /// 取完整分析结果（主色 + 明暗方向）。
  static Future<MusicCoverProfile?> loadProfile(MusicTrack track) {
    final key = _key(track);
    if (key.isEmpty) return Future.value(null);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    final pending = _pending[key];
    if (pending != null) return pending;
    final future = () async {
      MusicCoverProfile? profile;
      try {
        final profileOverride = profileLoaderOverride;
        final colorOverride = loaderOverride;
        if (profileOverride != null) {
          profile = await profileOverride(track);
        } else if (colorOverride != null) {
          final color = await colorOverride(track);
          profile = color == null ? null : MusicCoverProfile(color: color);
        } else {
          profile = await _extractProfileFromTrack(track);
        }
      } catch (_) {
        profile = null;
      }
      _pending.remove(key);
      _cache.remove(key);
      _cache[key] = profile;
      while (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      return profile;
    }();
    _pending[key] = future;
    return future;
  }

  static Future<MusicCoverProfile?> _extractProfileFromTrack(
    MusicTrack track,
  ) async {
    final cover = track.cover?.trim() ?? '';
    if (cover.isEmpty) return null;
    if (cover.startsWith(localArtworkPrefix)) {
      final uri = cover.substring(localArtworkPrefix.length);
      final bytes = await MusicArtworkCache.load(uri);
      if (bytes == null || bytes.isEmpty) return null;
      return _extractProfileFromBytes(bytes);
    }
    if (!cover.startsWith('http://') && !cover.startsWith('https://')) {
      return null;
    }
    final provider = NetworkImage(cover, headers: track.coverHeaders);
    final image = await _resolveProvider(provider);
    if (image == null) return null;
    final resized = await _downscale(image, 48);
    return _profileFromImage(resized);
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

  static Future<MusicCoverProfile?> _extractProfileFromBytes(
    Uint8List bytes,
  ) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
      final frame = await codec.getNextFrame();
      image = frame.image;
      return await _profileFromImage(image);
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static Future<ui.Image> _downscale(ui.Image source, int side) async {
    if (source.width <= side && source.height <= side) return source;
    final byWidth = side / source.width;
    final byHeight = side / source.height;
    final scale = math.min(byWidth, byHeight);
    final w = math.max(1, (source.width * scale).round());
    final h = math.max(1, (source.height * scale).round());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImageRect(
      source,
      ui.Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
      ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    picture.dispose();
    return image;
  }

  static Future<MusicCoverProfile?> _profileFromImage(ui.Image image) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final profile = analyzeRgba(
      data.buffer.asUint8List(),
      image.width,
      image.height,
    );
    if (profile == null) return null;
    Uint8List? textureBytes;
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png != null) {
        textureBytes = Uint8List.fromList(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
      }
    } catch (_) {
      textureBytes = null;
    }
    return MusicCoverProfile(
      color: profile.color,
      ambientColor: profile.ambientColor,
      lightDirection: profile.lightDirection,
      textureBytes: textureBytes,
    );
  }

  /// 从 RGBA 像素同时提取主色与明暗方向。
  static MusicCoverProfile? analyzeRgba(Uint8List rgba, int width, int height) {
    final color = dominantColorFromRgba(rgba, width, height);
    if (color == null) return null;
    final direction = lightDirectionFromRgba(rgba, width, height);
    return MusicCoverProfile(
      color: color,
      ambientColor: averageColorFromRgba(rgba, width, height),
      lightDirection: direction ?? MusicCoverProfile.fallbackLightDirection,
    );
  }

  /// 整张封面按面积加权的平均色（含白色 / 浅色背景），近似强模糊后的底色。
  static Color? averageColorFromRgba(Uint8List rgba, int width, int height) {
    final total = width * height;
    if (total <= 0 || rgba.length < total * 4) return null;
    var sumR = 0.0;
    var sumG = 0.0;
    var sumB = 0.0;
    var sumA = 0.0;
    for (var i = 0; i < total; i += 1) {
      final off = i * 4;
      final alpha = rgba[off + 3] / 255.0;
      if (alpha <= 0) continue;
      sumR += rgba[off] * alpha;
      sumG += rgba[off + 1] * alpha;
      sumB += rgba[off + 2] * alpha;
      sumA += alpha;
    }
    if (sumA <= 0) return null;
    return Color.fromARGB(
      255,
      (sumR / sumA).round().clamp(0, 255),
      (sumG / sumA).round().clamp(0, 255),
      (sumB / sumA).round().clamp(0, 255),
    );
  }

  /// 用网格亮度最小二乘拟合封面明暗方向：返回从暗到亮的归一化向量，
  /// 纯色 / 明暗变化太弱时返回 null。
  static Offset? lightDirectionFromRgba(Uint8List rgba, int width, int height) {
    final total = width * height;
    if (total <= 0 || width <= 0 || height <= 0 || rgba.length < total * 4) {
      return null;
    }
    const grid = 4;
    final weights = List<double>.filled(grid * grid, 0);
    final lumSums = List<double>.filled(grid * grid, 0);
    var any = false;
    for (var y = 0; y < height; y += 1) {
      final gy = ((y * grid) ~/ height).clamp(0, grid - 1);
      for (var x = 0; x < width; x += 1) {
        final off = (y * width + x) * 4;
        if (rgba[off + 3] < 128) continue;
        final gx = ((x * grid) ~/ width).clamp(0, grid - 1);
        final index = gy * grid + gx;
        weights[index] += 1;
        lumSums[index] += _relativeLuminance(
          rgba[off],
          rgba[off + 1],
          rgba[off + 2],
        );
        any = true;
      }
    }
    if (!any) return null;

    final cells = <_LumCell>[];
    var sumW = 0.0;
    var meanX = 0.0;
    var meanY = 0.0;
    var meanL = 0.0;
    for (var cy = 0; cy < grid; cy += 1) {
      for (var cx = 0; cx < grid; cx += 1) {
        final index = cy * grid + cx;
        final weight = weights[index];
        if (weight <= 0) continue;
        final cell = _LumCell(
          x: ((cx + 0.5) / grid) * 2 - 1,
          y: ((cy + 0.5) / grid) * 2 - 1,
          weight: weight,
          luminance: lumSums[index] / weight,
        );
        cells.add(cell);
        sumW += weight;
        meanX += cell.x * weight;
        meanY += cell.y * weight;
        meanL += cell.luminance * weight;
      }
    }
    if (cells.length < 2 || sumW <= 0) return null;
    meanX /= sumW;
    meanY /= sumW;
    meanL /= sumW;

    var sxx = 0.0;
    var syy = 0.0;
    var sxy = 0.0;
    var sxl = 0.0;
    var syl = 0.0;
    for (final cell in cells) {
      final dx = cell.x - meanX;
      final dy = cell.y - meanY;
      final dl = cell.luminance - meanL;
      final w = cell.weight;
      sxx += w * dx * dx;
      syy += w * dy * dy;
      sxy += w * dx * dy;
      sxl += w * dx * dl;
      syl += w * dy * dl;
    }
    final det = sxx * syy - sxy * sxy;
    if (det.abs() < 1e-9) return null;
    final bx = (sxl * syy - syl * sxy) / det;
    final by = (syl * sxx - sxl * sxy) / det;
    final magnitude = math.sqrt(bx * bx + by * by);
    // 整体亮度变化太弱时不硬凑方向，交给调用方回落默认纵向渐变。
    if (magnitude < 0.025) return null;
    return Offset(bx / magnitude, by / magnitude);
  }

  static double _relativeLuminance(int r, int g, int b) {
    double linear(int channel) {
      final c = channel / 255.0;
      return c <= 0.04045
          ? c / 12.92
          : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b);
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
    profileLoaderOverride = null;
  }
}

class _LumCell {
  const _LumCell({
    required this.x,
    required this.y,
    required this.weight,
    required this.luminance,
  });

  final double x;
  final double y;
  final double weight;
  final double luminance;
}
