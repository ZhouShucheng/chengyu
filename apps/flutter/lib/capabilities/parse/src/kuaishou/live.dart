import 'dart:convert';

import '../models.dart';
import '../shared/audio.dart';
import '../shared/json_utils.dart';
import '../shared/third_party.dart';
import 'share.dart';
import 'url.dart';

const String _graphqlUrl = 'https://www.kuaishou.com/graphql';
const String _uaDesktop =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const String _query = r'''query visionVideoDetail($photoId: String, $type: String, $page: String, $webPageArea: String) {
  visionVideoDetail(photoId: $photoId, type: $type, page: $page, webPageArea: $webPageArea) {
    status
    type
    author { id name headerUrl }
    photo {
      id
      duration
      caption
      coverUrl
      photoUrl
      manifest {
        adaptationSet {
          representation {
            url
            backupUrl
            height
            width
            qualityType
            codecs
            hidden
          }
        }
      }
    }
  }
}''';

typedef LiveVideo = LiveMotionSource;

class LiveResult {
  const LiveResult({
    required this.detected,
    required this.videos,
    this.provider,
    this.reason,
  });

  final bool detected;
  final List<LiveMotionSource> videos;
  final String? provider;
  final String? reason;
}

bool _truthy(Object? value) {
  if (value == null) return false;
  if (value is bool) return value;
  if (value is num) return value != 0 && !value.isNaN;
  if (value is String) return value.isNotEmpty;
  return true;
}

bool isKuaishouLivePhoto(KuaishouPhotoNode photo) {
  final single = asMap(photo['ext_params'])?['single'];
  return _truthy(single) && photo['photoType'] == 'SINGLE_PICTURE';
}

bool _captchaCode(Map<String, dynamic> response) {
  final result = response['result'];
  return result == 2001 || result == 400002 || result == 2;
}

Map<String, dynamic> _graphqlBody(String id) {
  return {
    'operationName': 'visionVideoDetail',
    'variables': {
      'photoId': id,
      'type': '',
      'page': 'detail',
      'webPageArea': '',
    },
    'query': _query,
  };
}

Map<String, String> _graphqlHeaders(HostCredential credential, String id) {
  return {
    'content-type': 'application/json',
    'user-agent': _uaDesktop,
    'accept': 'application/json',
    'cookie': credential.cookie,
    'referer': 'https://www.kuaishou.com/short-video/$id',
    'origin': 'https://www.kuaishou.com',
  };
}

/// 用用户 Cookie 换一个带新签名的 GraphQL 封面地址，作为分享页封面的备用候选。
Future<String?> getKuaishouOriginCover(
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final credential = host.getCredential('kuaishou');
  if (credential == null) return null;

  HostResponse response;
  try {
    response = await host.request(
      _graphqlUrl,
      init: HostRequest(
        method: 'POST',
        headers: _graphqlHeaders(credential, id),
        body: jsonEncode(_graphqlBody(id)),
        signal: signal,
      ),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    return null;
  }

  if (!response.ok) {
    response.discard();
    return null;
  }

  Map<String, dynamic> payload;
  try {
    payload = asMap(response.json()) ?? const <String, dynamic>{};
  } catch (_) {
    return null;
  }
  if (_captchaCode(payload)) return null;

  final cover = asStringOrNull(
    asMap(
      asMap(asMap(payload['data'])?['visionVideoDetail'])?['photo'],
    )?['coverUrl'],
  );
  if (cover == null || cover.isEmpty) return null;
  final parsed = parseAbsoluteUrl(cover);
  if (parsed == null) return null;
  return isKuaishouMediaHost(parsed.host) ? cover : null;
}

Future<LiveResult> _fetchLocalKuaishouLive(
  KuaishouPhotoNode photo,
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final detected = isKuaishouLivePhoto(photo);
  if (!detected) return const LiveResult(detected: false, videos: []);

  final credential = host.getCredential('kuaishou');
  if (credential == null) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'NO_CREDENTIAL',
    );
  }

  HostResponse response;
  try {
    response = await host.request(
      _graphqlUrl,
      init: HostRequest(
        method: 'POST',
        headers: _graphqlHeaders(credential, id),
        body: jsonEncode(_graphqlBody(id)),
        signal: signal,
      ),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'MOTION_NOT_FOUND',
    );
  }

  if (!response.ok) {
    final authFailure = response.status == 401 || response.status == 403;
    response.discard();
    return LiveResult(
      detected: true,
      videos: const [],
      reason: authFailure ? 'CREDENTIAL_INVALID' : 'MOTION_NOT_FOUND',
    );
  }

  Map<String, dynamic> payload;
  try {
    payload = asMap(response.json()) ?? const <String, dynamic>{};
  } catch (_) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'MOTION_NOT_FOUND',
    );
  }

  if (_captchaCode(payload)) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'CAPTCHA_REQUIRED',
    );
  }

  final detail = asMap(
    asMap(asMap(payload['data'])?['visionVideoDetail'])?['photo'],
  );
  if (detail == null) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'MOTION_NOT_FOUND',
    );
  }

  final video = pickVideo(detail);
  if (video == null) {
    return const LiveResult(
      detected: true,
      videos: [],
      reason: 'MOTION_NOT_FOUND',
    );
  }

  final rawDuration = detail['duration'];
  final durationMs = rawDuration is num ? rawDuration.toInt() : null;
  return LiveResult(
    detected: true,
    videos: [
      LiveMotionSource(
        source: video.url,
        label: '实况动图 1',
        durationMs: durationMs,
      ),
    ],
  );
}

Future<LiveResult> getKuaishouLive(
  KuaishouPhotoNode photo,
  String id,
  String input,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final local = await _fetchLocalKuaishouLive(photo, id, signal, host);
  if (!local.detected || local.videos.isNotEmpty) return local;

  final motion = await fetchThirdPartyMotion(
    input,
    'kuaishou',
    isAllowed: (hostname, providerHost) =>
        isKuaishouMediaHost(hostname) || hostname == providerHost,
    signal: signal,
    host: host,
  );
  if (motion == null) return local;

  return LiveResult(
    detected: true,
    videos: [
      LiveMotionSource(
        source: motion.source,
        label: '实况动图（第三方）',
        allowedHost: motion.host,
      ),
    ],
    provider: 'third-party',
  );
}

MediaSource buildLiveMediaSource(
  Object? video,
  int index,
  String fileNameBase,
) {
  if (video is LiveMotionSource) {
    return MediaSource(
      index: index,
      kind: MediaKind.video,
      label: video.label,
      fileNameBase: fileNameBase,
      source: video.source,
      allowedHost: video.allowedHost,
    );
  }
  if (video is Map) {
    final map = asMap(video) ?? const <String, dynamic>{};
    return MediaSource(
      index: index,
      kind: MediaKind.video,
      label: asString(map['label']),
      fileNameBase: fileNameBase,
      source: asString(map['source']),
      allowedHost: asStringOrNull(map['allowedHost']),
    );
  }
  throw ArgumentError.value(video, 'video', '无效的实况视频');
}
