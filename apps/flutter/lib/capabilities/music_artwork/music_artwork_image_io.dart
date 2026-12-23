import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../network/system_proxy.dart';
import 'music_cover_fallback.dart';

/// 创建本地缓存封面图片 provider（仅 IO 平台）。
ImageProvider? musicArtworkFileImage(String path) => FileImage(File(path));

/// 创建音乐封面网络图片 provider。
///
/// 与 [NetworkImage] 不同，这里的 [headers] 通过 `headers.set` 写入，可以覆盖
/// 默认 `User-Agent`（网易云封面 CDN 会拒绝 Dart 默认 UA）。
ImageProvider musicArtworkImage(
  String url, {
  Map<String, String> headers = const {},
  double scale = 1.0,
}) => MusicNetworkImage(url, headers: headers, scale: scale);

/// 支持覆盖任意请求头的网络图片 provider；只用于封面图片，不代理媒体字节。
class MusicNetworkImage extends ImageProvider<MusicNetworkImage> {
  const MusicNetworkImage(
    this.url, {
    this.headers = const {},
    this.scale = 1.0,
  });

  final String url;
  final Map<String, String> headers;
  final double scale;

  static const Duration _timeout = Duration(seconds: 20);

  @override
  Future<MusicNetworkImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<MusicNetworkImage>(this);

  @override
  ImageStreamCompleter loadImage(
    MusicNetworkImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _load(key, decode),
      scale: key.scale,
      debugLabel: key.url,
      informationCollector: () => <DiagnosticsNode>[
        DiagnosticsProperty<ImageProvider>('Image provider', this),
        DiagnosticsProperty<MusicNetworkImage>('Image key', key),
      ],
    );
  }

  Future<ui.Codec> _load(
    MusicNetworkImage key,
    ImageDecoderCallback decode,
  ) async {
    final candidates = <String>[key.url, ...musicCoverFallbackUrls(key.url)];
    Object? lastError;
    for (final candidate in candidates) {
      try {
        return await _loadUrl(candidate, key.headers, decode);
      } catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? StateError('No cover URL to load');
  }

  Future<ui.Codec> _loadUrl(
    String url,
    Map<String, String> headers,
    ImageDecoderCallback decode,
  ) async {
    final uri = Uri.parse(url);
    HttpClient? client;
    try {
      client = await createSystemHttpClient(
        uri,
        connectionTimeout: const Duration(seconds: 12),
      );
      final request = await client.getUrl(uri).timeout(_timeout);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: uri,
        );
      }
      final bytes = await consolidateHttpClientResponseBytes(response)
          .timeout(_timeout);
      if (bytes.isEmpty) {
        throw NetworkImageLoadException(
          statusCode: response.statusCode,
          uri: uri,
        );
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await decode(buffer);
    } finally {
      client?.close(force: true);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is MusicNetworkImage &&
      other.url == url &&
      other.scale == scale &&
      mapEquals(other.headers, headers);

  @override
  int get hashCode => Object.hash(
    url,
    scale,
    Object.hashAllUnordered(
      headers.entries.map((entry) => Object.hash(entry.key, entry.value)),
    ),
  );

  @override
  String toString() => 'MusicNetworkImage("$url", scale: $scale)';
}
