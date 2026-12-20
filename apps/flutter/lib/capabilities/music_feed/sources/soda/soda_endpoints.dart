/// 汽水音乐公开匿名接口地址、静态请求头与 PC 公共参数。
///
/// 不包含 Cookie、设备签名、VIP 整曲接口或解密参数；只访问公开榜单、
/// 发现页推荐歌单与匿名歌曲详情 / 播放信息接口。
const String sodaPcApiBase = 'https://api.qishui.com/luna/pc';
const String sodaSeoApiBase = 'https://beta-luna.douyin.com/luna/h5/seo_track';
const String sodaHotChartId = '7036274230471712007';
const String sodaPcUserAgent = 'LunaPC/3.3.0(359450208)';
const String sodaWebUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const String sodaImageBase = 'https://p3-luna.douyinpic.com/img/';

Map<String, String> sodaPcHeaders({bool jsonBody = false}) => {
  'User-Agent': sodaPcUserAgent,
  'Accept': 'application/json',
  'x-luna-background-type': 'foreground',
  'x-luna-is-background-req': '0',
  'x-luna-is-local-user': '1',
  if (jsonBody) 'Content-Type': 'application/json; charset=utf-8',
};

Map<String, String> sodaWebHeaders() => {
  'User-Agent': sodaWebUserAgent,
  'Accept': 'application/json',
};

Map<String, String> sodaPcQueryParams({DateTime? now}) {
  final stamp = (now ?? DateTime.now()).millisecondsSinceEpoch.toString();
  return {
    'aid': '386088',
    'app_name': 'luna_pc',
    'region': 'cn',
    'geo_region': 'cn',
    'os_region': 'cn',
    'sim_region': '',
    'device_id': stamp,
    'cdid': '',
    'iid': (BigInt.parse(stamp) + BigInt.one).toString(),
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
    'fp': stamp,
  };
}

String sodaChartUrl(String chartId, {DateTime? now}) =>
    Uri.parse('$sodaPcApiBase/charts/${Uri.encodeComponent(chartId)}')
        .replace(queryParameters: sodaPcQueryParams(now: now))
        .toString();

String sodaDiscoverMixUrl({DateTime? now}) =>
    Uri.parse('$sodaPcApiBase/discover/mix')
        .replace(queryParameters: sodaPcQueryParams(now: now))
        .toString();

String sodaPlaylistDetailUrl(
  String playlistId, {
  String cursor = '',
  int count = 100,
  DateTime? now,
}) => Uri.parse('$sodaPcApiBase/playlist/detail')
    .replace(
      queryParameters: {
        ...sodaPcQueryParams(now: now),
        'playlist_id': playlistId,
        'cursor': cursor,
        'count': '$count',
      },
    )
    .toString();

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
