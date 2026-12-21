import '../../../platform_login/credential_cookie.dart';

/// 汽水音乐公开接口地址、静态请求头与 PC 公共参数。
///
/// 默认匿名请求；用户可选手动导入登录态后，发现页 / 电台 / 歌单请求携带本机
/// 保险库里的完整 Cookie。不包含设备签名、VIP 整曲接口或解密参数；发现页与
/// 电台使用 App 公开接口，热歌榜与歌单详情保留 PC 公开接口作为主路径或降级兜底。
const String sodaPcApiBase = 'https://api.qishui.com/luna/pc';
const String sodaAppApiBase = 'https://beta-luna.douyin.com';
const String sodaSeoApiBase = 'https://beta-luna.douyin.com/luna/h5/seo_track';
const String sodaHotChartId = '7036274230471712007';
const String sodaPcUserAgent = 'LunaPC/3.3.0(359450208)';
const String sodaAppUserAgent = 'Luna/19.1.0 Android';
const String sodaWebUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const String sodaImageBase = 'https://p3-luna.douyinpic.com/img/';

Map<String, String> sodaAppHeaders({String? session}) {
  final cookie = _sessionCookie(session);
  return {
    'User-Agent': sodaAppUserAgent,
    'Accept': 'application/json',
    'Content-Type': 'application/json; charset=utf-8',
    'Cookie': ?cookie,
  };
}

Map<String, String> sodaPcHeaders({bool jsonBody = false, String? session}) {
  final cookie = _sessionCookie(session);
  return {
    'User-Agent': sodaPcUserAgent,
    'Accept': 'application/json',
    'x-luna-background-type': 'foreground',
    'x-luna-is-background-req': '0',
    'x-luna-is-local-user': '1',
    if (jsonBody) 'Content-Type': 'application/json; charset=utf-8',
    'Cookie': ?cookie,
  };
}

String? _sessionCookie(String? session) {
  final trimmed = session?.trim() ?? '';
  if (trimmed.isEmpty) return null;
  final normalized = tryNormalizeCookieCredential(trimmed);
  if (normalized == null) return null;
  return '$normalized;';
}

Map<String, String> sodaWebHeaders() => {
  'User-Agent': sodaWebUserAgent,
  'Accept': 'application/json',
};

Map<String, String> sodaPcQueryParams({
  DateTime? now,
  String? deviceId,
  String? installId,
  String? fp,
}) {
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch.toString();
  final resolvedDeviceId = deviceId ?? stamp;
  return {
    'aid': '386088',
    'app_name': 'luna_pc',
    'region': 'cn',
    'geo_region': 'cn',
    'os_region': 'cn',
    'sim_region': '',
    'device_id': resolvedDeviceId,
    'cdid': '',
    'iid': installId ?? (BigInt.parse(stamp) + BigInt.one).toString(),
    'version_name': '3.3.0',
    'version_code': '30030000',
    'channel': 'official',
    'build_mode': 'master',
    'network_carrier': '',
    'ac': 'wifi',
    'tz_name': 'Asia/Shanghai',
    'resolution': '',
    'device_platform': 'windows',
    'device_type': 'Windows',
    'os_version': 'Windows 11',
    'fp': fp ?? resolvedDeviceId,
  };
}

String sodaChartUrl(
  String chartId, {
  DateTime? now,
  String? deviceId,
  String? installId,
  String? fp,
}) =>
    Uri.parse('$sodaPcApiBase/charts/${Uri.encodeComponent(chartId)}')
        .replace(
          queryParameters: sodaPcQueryParams(
            now: now,
            deviceId: deviceId,
            installId: installId,
            fp: fp,
          ),
        )
        .toString();

String sodaDiscoverMixUrl({
  DateTime? now,
  String? deviceId,
  String? installId,
  String? fp,
}) => Uri.parse('$sodaPcApiBase/discover/mix')
    .replace(
      queryParameters: sodaPcQueryParams(
        now: now,
        deviceId: deviceId,
        installId: installId,
        fp: fp,
      ),
    )
    .toString();

String sodaPlaylistDetailUrl(
  String playlistId, {
  String cursor = '',
  int count = 100,
  DateTime? now,
  String? deviceId,
  String? installId,
  String? fp,
}) => Uri.parse('$sodaPcApiBase/playlist/detail')
    .replace(
      queryParameters: {
        ...sodaPcQueryParams(
          now: now,
          deviceId: deviceId,
          installId: installId,
          fp: fp,
        ),
        'playlist_id': playlistId,
        'cursor': cursor,
        'count': '$count',
      },
    )
    .toString();

String sodaAppDiscoverUrl() => '$sodaAppApiBase/luna/discover';

String sodaAppRadioTracksUrl() => '$sodaAppApiBase/luna/feed/radio/tracks';

String sodaAppPlaylistDetailUrl() => '$sodaAppApiBase/luna/playlist/detail';

String sodaSeoTrackUrl(String trackId) => Uri.parse(sodaSeoApiBase)
    .replace(queryParameters: {'track_id': trackId, 'device_platform': 'web'})
    .toString();

String sodaWebTrackV2Url(String trackId) => Uri.parse('$sodaPcApiBase/track_v2')
    .replace(
      queryParameters: {
        'track_id': trackId,
        'media_type': 'track',
        'aid': '386088',
        'device_platform': 'web',
        'channel': 'pc_web',
      },
    )
    .toString();
