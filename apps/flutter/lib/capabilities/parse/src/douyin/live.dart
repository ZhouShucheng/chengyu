import 'dart:convert';
import 'dart:math' as math;

import '../models.dart';
import '../shared/audio.dart';
import '../shared/json_utils.dart';
import '../shared/third_party.dart';
import 'share.dart';
import 'url.dart';

const String _detailHost = 'www.douyin.com';
const String _salt = 'A96D855A08C0A9707F8BEF0D9A527E4E';
const String _uaDesktop =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

typedef LiveVideo = LiveMotionSource;

class LiveResult {
  const LiveResult({
    required this.detected,
    required this.videos,
    this.provider,
    this.reason,
  });

  final bool detected;
  final List<LiveVideo> videos;
  final String? provider;
  final String? reason;
}

/// URL 模板里的 tplv-dy-lqen-new 普通图文也会用，只有详情字段能确认是实况
bool isLivePhotoDetailImage(DouyinItem image) {
  final video = image['video'];
  final hasVideo = video != null && video != false && video != 0 && video != '';
  return hasVideo ||
      image.containsKey('live_photo_type') ||
      image.containsKey('clip_type');
}

Map<String, String> _cookieEntries(String cookie) {
  final entries = <String, String>{};
  for (final part in cookie.split(';')) {
    final index = part.indexOf('=');
    if (index < 0) continue;
    final key = part.substring(0, index).trim().toLowerCase();
    final value = part.substring(index + 1).trim();
    if (key.isNotEmpty && value.isNotEmpty) entries[key] = value;
  }
  return entries;
}

String _decodeQueryPart(String value) {
  try {
    return Uri.decodeComponent(value.replaceAll('+', ' '));
  } catch (_) {
    return value;
  }
}

String _encodeQueryValue(String value) {
  return Uri.encodeComponent(value)
      .replaceAll('%21', '!')
      .replaceAll('%2A', '*')
      .replaceAll('%27', "'")
      .replaceAll('%28', '(')
      .replaceAll('%29', ')');
}

// 与官方 Web SDK 一致：规范化 query，补 uifid/timestamp 后按固定明文算 MD5。
String signWebDetailUrl(
  String base,
  String query,
  String uifid,
  int timestamp,
  MediaHost host,
) {
  final parts = query.split('&').where((pair) => pair.isNotEmpty).map((pair) {
    final index = pair.indexOf('=');
    final key = _decodeQueryPart(index < 0 ? pair : pair.substring(0, index));
    final value = _decodeQueryPart(index < 0 ? '' : pair.substring(index + 1));
    return '$key=${_encodeQueryValue(value)}';
  }).toList();

  var canonical = parts.join('&');
  if (!parts.any((part) => part.split('=').first == 'uifid') &&
      uifid.isNotEmpty) {
    canonical = '$canonical&uifid=${_encodeQueryValue(uifid)}';
  }

  final signedQuery = '$canonical&timestamp=$timestamp';
  final plain = '${uifid}_${timestamp}_${_salt}_$signedQuery';
  final signature = host.hash('md5', plain);
  return '$base?$signedQuery&x-secsdk-web-signature=$signature';
}

String? _liveSourceFromImage(DouyinItem image) {
  final video = asMap(image['video']);
  final candidates = <Map<String, dynamic>?>[
    asMap(video?['play_addr']),
    asMap(video?['video_play_addr']),
    asMap(video?['video_download_addr']),
    asMap(image['video_play_addr']),
    asMap(image['video_download_addr']),
  ];

  for (final addr in candidates) {
    if (addr == null) continue;
    var uri = asStringOrNull(addr['uri']);
    if (uri == null) {
      final urls = asList(addr['url_list']);
      if (urls.isNotEmpty) uri = asStringOrNull(urls[0]);
    }
    if (uri == null || uri.isEmpty) continue;
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(uri)) {
      try {
        if (isDouyinMediaHost(Uri.parse(uri).host)) return uri;
      } catch (_) {
        continue;
      }
      continue;
    }
    return 'https://aweme.snssdk.com/aweme/v1/play/?video_id=${Uri.encodeComponent(uri)}&ratio=1080p&line=0';
  }

  return null;
}

List<Map<String, dynamic>> _extractWebImages(Map<String, dynamic>? detail) {
  if (detail == null) return [];
  final aweme = asMap(detail['aweme_detail']);
  if (aweme == null) return [];
  Object? raw;
  final directImages = aweme['images'];
  final postInfo = asMap(aweme['image_post_info']);
  if (directImages != null) {
    raw = directImages;
  } else if (postInfo != null && postInfo['images'] != null) {
    raw = postInfo['images'];
  } else if (postInfo != null && postInfo['image_list'] != null) {
    raw = postInfo['image_list'];
  }
  return asList(raw).map(asMap).whereType<Map<String, dynamic>>().toList();
}

final RegExp _captchaRe = RegExp(r'captcha|verify', caseSensitive: false);

Future<({Map<String, dynamic>? detail, String? reason})> fetchWebDetail(
  String id,
  String cookie,
  String uifid,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final cookies = _cookieEntries(cookie);
  final msToken = cookies['mstoken'];
  final timestamp = host.now() ~/ 1000;
  final params = <String, String>{
    'aweme_id': id,
    'aid': '6383',
    'channel': 'channel_pc_web',
    'device_platform': 'webapp',
    'version_code': '170400',
    'update_version_code': '170400',
    'cookie_gen_time': '$timestamp',
  };
  if (msToken != null && msToken.isNotEmpty) params['msToken'] = msToken;

  final query = params.entries
      .map((entry) => '${entry.key}=${_encodeQueryValue(entry.value)}')
      .join('&');
  final url = signWebDetailUrl(
    'https://$_detailHost/aweme/v1/web/aweme/detail/',
    query,
    uifid,
    timestamp,
    host,
  );

  final response = await host.request(
    url,
    init: HostRequest(
      headers: {
        'user-agent': _uaDesktop,
        'accept': 'application/json, text/plain, */*',
        'cookie': cookie,
        'uifid': uifid,
        'referer': 'https://www.douyin.com/note/$id',
      },
      signal: signal,
    ),
  );

  final text = response.text();
  if (!response.ok) {
    return (detail: null, reason: 'CREDENTIAL_INVALID');
  }

  Map<String, dynamic> payload;
  try {
    payload = asMap(jsonDecode(text)) ?? <String, dynamic>{};
  } catch (_) {
    return (detail: null, reason: 'MOTION_NOT_FOUND');
  }

  if (payload['status_code'] != 0) {
    return (detail: payload, reason: 'CREDENTIAL_INVALID');
  }
  if (_captchaRe.hasMatch(asString(payload['filter_detail']))) {
    return (detail: payload, reason: 'CAPTCHA_REQUIRED');
  }

  return (detail: payload, reason: null);
}

class OriginCover {
  const OriginCover({
    required this.url,
    required this.width,
    required this.height,
  });

  final String url;
  final int width;
  final int height;
}

/// 从 Web 详情接口找平台原始封面：优先分辨率高、长宽比与视频一致的字段。
/// 详情接口常见 origin_cover 只有 360 宽、cover 是方形裁切，这类都不适合当封面，直接跳过。
Future<OriginCover?> getDouyinOriginCover(
  String id,
  int? videoWidth,
  int? videoHeight,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final credential = host.getCredential('douyin');
  if (credential == null) return null;
  final uifid = _cookieEntries(credential.cookie)['uifid'] ?? '';
  if (uifid.isEmpty) return null;

  Map<String, dynamic>? detail;
  try {
    final result = await fetchWebDetail(
      id,
      credential.cookie,
      uifid,
      signal,
      host,
    );
    if (result.reason != null) return null;
    detail = result.detail;
  } catch (error) {
    if (signal.aborted) rethrow;
    return null;
  }

  final video = asMap(asMap(detail?['aweme_detail'])?['video']);
  if (video == null) return null;

  final ratio =
      (videoWidth != null &&
          videoWidth != 0 &&
          videoHeight != null &&
          videoHeight != 0)
      ? videoWidth / videoHeight
      : 0.0;
  final covers = [
    video['origin_cover'],
    video['cover_original_scale'],
    video['cover'],
    video['dynamic_cover'],
  ];
  OriginCover? best;

  for (final raw in covers) {
    final cover = asMap(raw);
    final width = asIntOrNull(cover?['width']) ?? 0;
    final height = asIntOrNull(cover?['height']) ?? 0;
    if (math.max(width, height) < 720 || math.min(width, height) < 360) {
      continue;
    }
    if (ratio != 0 && (width / height - ratio).abs() > 0.08) continue;

    String? url;
    for (final candidate in asList(cover?['url_list'])) {
      if (candidate is! String) continue;
      try {
        if (isDouyinMediaHost(Uri.parse(candidate).host)) {
          url = candidate;
          break;
        }
      } catch (_) {
        // 尝试下一个候选地址
      }
    }
    if (url == null || url.isEmpty) continue;
    if (best == null || width * height > best.width * best.height) {
      best = OriginCover(url: url, width: width, height: height);
    }
  }

  return best;
}

Future<LiveResult> _fetchLocalDouyinLive(
  DouyinItem item,
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  if (asList(item['images']).isEmpty) {
    return const LiveResult(detected: false, videos: []);
  }

  final credential = host.getCredential('douyin');
  if (credential == null) {
    return const LiveResult(detected: false, videos: []);
  }

  final cookies = _cookieEntries(credential.cookie);
  final uifid = cookies['uifid'] ?? '';
  if (uifid.isEmpty) {
    return const LiveResult(detected: false, videos: []);
  }

  Map<String, dynamic>? detail;
  try {
    final result = await fetchWebDetail(
      id,
      credential.cookie,
      uifid,
      signal,
      host,
    );
    detail = result.detail;
  } catch (error) {
    if (signal.aborted) rethrow;
    return const LiveResult(detected: false, videos: []);
  }
  if (detail == null) {
    return const LiveResult(detected: false, videos: []);
  }

  final images = _extractWebImages(detail);
  if (!images.any(isLivePhotoDetailImage)) {
    return const LiveResult(detected: false, videos: []);
  }

  final seen = <String>{};
  final videos = <LiveVideo>[];
  for (final image in images) {
    final source = _liveSourceFromImage(image);
    if (source == null || source.isEmpty || seen.contains(source)) continue;
    seen.add(source);
    videos.add(
      LiveVideo(
        source: source,
        label: '实况动图 ${videos.length + 1}',
        durationMs: asIntOrNull(asMap(image['video'])?['duration']),
      ),
    );
  }

  if (videos.isEmpty) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'MOTION_NOT_FOUND',
    );
  }
  return LiveResult(detected: true, videos: videos);
}

Future<LiveResult> getDouyinLive(
  DouyinItem item,
  String id,
  String input,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final local = await _fetchLocalDouyinLive(item, id, signal, host);
  if (!local.detected || local.videos.isNotEmpty) return local;

  final motion = await fetchThirdPartyMotion(
    input,
    'douyin',
    isAllowed: (hostname, providerHost) =>
        isDouyinMediaHost(hostname) || hostname == providerHost,
    signal: signal,
    host: host,
  );
  if (motion == null) return local;

  return LiveResult(
    detected: true,
    videos: [
      LiveVideo(
        source: motion.source,
        label: '实况动图（第三方）',
        allowedHost: motion.host,
      ),
    ],
    provider: 'third-party',
  );
}

MediaSource buildLiveMediaSource(
  LiveVideo video,
  int index,
  String fileNameBase,
) {
  return MediaSource(
    index: index,
    kind: MediaKind.video,
    label: video.label,
    fileNameBase: fileNameBase,
    source: video.source,
    allowedHost: video.allowedHost,
  );
}
