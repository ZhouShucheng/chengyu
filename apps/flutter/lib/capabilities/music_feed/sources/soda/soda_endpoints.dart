/// 汽水音乐公开匿名接口地址、静态请求头与 PC 公共参数。
///
/// 不包含 Cookie、设备签名、VIP 整曲接口或解密参数；发现页与电台使用 App
/// 公开匿名接口，热歌榜与歌单详情保留 PC 公开接口作为主路径或降级兜底。
const String sodaPcApiBase = 'https://api.qishui.com/luna/pc';
const String sodaAppApiBase = 'https://beta-luna.douyin.com';
const String sodaSeoApiBase = 'https://beta-luna.douyin.com/luna/h5/seo_track';
const String sodaHotChartId = '7036274230471712007';
const String sodaHotChartCoverUrl =
    'https://p3-luna.douyinpic.com/img/tos-cn-i-b829550vbb/'
    'd0d8d48461a62748e84689cdf049b19a.png~tplv-b829550vbb-resize:960:960.png';

/// 汽水官方榜单：匿名接口没有榜单目录，内置公开可用的四个官方榜。
const List<({String id, String title, String coverUrl, String description})>
sodaOfficialCharts = [
  (
    id: '7036274230471712007',
    title: '热歌榜',
    coverUrl: sodaHotChartCoverUrl,
    description: '汽水音乐内每周热度最高的50首歌，每周四更新',
  ),
  (
    id: '7060812597884869927',
    title: '新歌榜',
    coverUrl:
        'https://p3-luna.douyinpic.com/img/tos-cn-i-b829550vbb/'
        'f12f7eb5b54d0899c7c724df009668a8.png~tplv-b829550vbb-resize:960:960.png',
    description: '近期发行的热度最高的50首新歌，每周四更新',
  ),
  (
    id: '7061475546400005410',
    title: '欧美榜',
    coverUrl:
        'https://p3-luna.douyinpic.com/img/tos-cn-i-b829550vbb/'
        '33747550ed5499b58feda42a21748637.png~tplv-b829550vbb-resize:960:960.png',
    description: '汽水音乐内每周热度最高的50首外文歌曲，每周四更新',
  ),
  (
    id: '7415959718721494311',
    title: '音乐人歌曲榜',
    coverUrl:
        'https://p3-luna.douyinpic.com/img/tos-cn-v-2774c002/'
        'o8FQKiQQBxHWa2hzsBNAgYOX6iEHEAibADAbfB~tplv-b829550vbb-resize:960:960.png',
    description: '抖音音乐人开放平台上传歌曲，综合每周站内热度进行排序展示',
  ),
];
const String sodaPcUserAgent = 'LunaPC/3.3.0(359450208)';
const String sodaAppUserAgent = 'Luna/19.1.0 Android';
const String sodaWebUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/134.0.0.0 Safari/537.36';
const String sodaImageBase = 'https://p3-luna.douyinpic.com/img/';

Map<String, String> sodaAppHeaders() => {
  'User-Agent': sodaAppUserAgent,
  'Accept': 'application/json',
  'Content-Type': 'application/json; charset=utf-8',
};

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

Map<String, String> sodaSearchHeaders() => {
  ...sodaWebHeaders(),
  'Referer': 'https://www.qishui.com/',
};

/// 汽水 PC 公开歌单搜索（`q` + `cursor`，游标翻页）。
String sodaSearchPlaylistUrl({required String query, String cursor = ''}) =>
    Uri.parse('$sodaPcApiBase/search/playlist')
        .replace(
          queryParameters: {
            'aid': '386088',
            'device_platform': 'web',
            'channel': 'pc_web',
            'q': query,
            'cursor': cursor,
          },
        )
        .toString();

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
