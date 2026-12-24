/// YouTube 音乐公开接口地址、静态请求头、内置主题榜单与推荐主题。
///
/// 只使用标准 YouTube 公开网页接口（InnerTube）与公开音频流；不绕过会员、
/// 年龄、地区限制，也不解密受保护内容。
const String youtubeOrigin = 'https://www.youtube.com';
const String youtubeReferer = 'https://www.youtube.com/';
const String youtubeApiHost = 'www.youtube.com';
const String youtubeUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/143.0.0.0 Safari/537.36';

/// 网页 Safari 客户端（HLS 直链 / 登录态播放尝试）使用的 UA。
const String youtubeSafariUserAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/605.1.15 (KHTML, like Gecko) '
    'Version/15.5 Safari/605.1.15,gzip(gfe)';

/// 可切换的 YouTube 客户端配置：网页接口、播放提取与账号接口共用。
class YoutubeClientProfile {
  const YoutubeClientProfile({
    required this.clientName,
    required this.clientVersion,
    required this.clientNumber,
    required this.userAgent,
    this.extra = const {},
    this.usesWebClientVersion = false,
  });

  final String clientName;
  final String clientVersion;
  final String clientNumber;
  final String userAgent;
  final Map<String, dynamic> extra;

  /// 使用 `YoutubeClient.clientVersion`（从首页刷新）而不是固定值。
  final bool usesWebClientVersion;
}

const YoutubeClientProfile youtubeWebProfile = YoutubeClientProfile(
  clientName: 'WEB',
  clientVersion: youtubeWebClientVersion,
  clientNumber: '1',
  userAgent: youtubeUserAgent,
  usesWebClientVersion: true,
);

const Map<String, dynamic> youtubeSafariClientExtra = {
  'deviceMake': 'Apple',
  'deviceModel': '',
  'osName': 'Macintosh',
  'osVersion': '10_15_7',
  'platform': 'DESKTOP',
  'browserName': 'Safari',
  'browserVersion': '15.5',
  'acceptHeader': 'text/html',
};

/// 网页 Safari 客户端：支持 Cookie，部分可信 / 登录会话会返回 HLS。
const YoutubeClientProfile youtubeWebSafariProfile = YoutubeClientProfile(
  clientName: 'WEB',
  clientVersion: youtubeWebClientVersion,
  clientNumber: '1',
  userAgent: youtubeSafariUserAgent,
  extra: youtubeSafariClientExtra,
  usesWebClientVersion: true,
);

const String youtubeWebCreatorClientVersion = '1.20261220.00.00';

/// 创作者后台 Safari 客户端：支持 Cookie，不触发普通网页端 GVS poToken 拦截，
/// 在 Safari UA 下可返回预签名 HLS 清单或可用直链（必须使用独立的 1.x 版本号）。
const YoutubeClientProfile youtubeWebCreatorSafariProfile =
    YoutubeClientProfile(
      clientName: 'WEB_CREATOR',
      clientVersion: youtubeWebCreatorClientVersion,
      clientNumber: '62',
      userAgent: youtubeSafariUserAgent,
      extra: youtubeSafariClientExtra,
    );

/// 嵌入式播放器：支持 Cookie，允许嵌入的视频可返回直链音频。
const YoutubeClientProfile youtubeWebEmbeddedProfile = YoutubeClientProfile(
  clientName: 'WEB_EMBEDDED_PLAYER',
  clientVersion: youtubeWebClientVersion,
  clientNumber: '56',
  userAgent: youtubeSafariUserAgent,
  extra: youtubeSafariClientExtra,
  usesWebClientVersion: true,
);

/// 电视端 Samsung/Tizen 客户端 UA（`/tv` 页面与 `tv_samsung` 播放请求共用）。
const String youtubeTvUserAgent =
    'Mozilla/5.0 (SMART-TV; Linux; Tizen 2.4.0) '
    'AppleWebKit/538.1 (KHTML, like Gecko) '
    'Version/2.4.0 TV Safari/538.1';

const Map<String, dynamic> youtubeTvClientExtra = {
  'deviceMake': 'Samsung',
  'deviceModel': 'SmartTV',
  'osName': 'Tizen',
  'osVersion': '2.4.0',
  'browserName': 'Safari',
};

/// 电视客户端：支持 Cookie，部分账号 / 会话可返回直链音频且不依赖 PO Token。
const YoutubeClientProfile youtubeTvSamsungProfile = YoutubeClientProfile(
  clientName: 'TVHTML5',
  clientVersion: youtubeWebClientVersion,
  clientNumber: '7',
  userAgent: youtubeTvUserAgent,
  extra: youtubeTvClientExtra,
);

/// 当前可返回直链音频且不依赖 PO Token 的客户端（优先用于播放提取）。
const YoutubeClientProfile youtubeVisionOsProfile = YoutubeClientProfile(
  clientName: 'VISIONOS',
  clientVersion: '1.02',
  clientNumber: '101',
  userAgent:
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15',
  extra: {
    'deviceMake': 'Apple',
    'deviceModel': 'RealityDevice17,1',
    'osName': 'visionOS',
    'osVersion': '26.5.23O471',
  },
);

const YoutubeClientProfile youtubeIosProducerProfile = YoutubeClientProfile(
  clientName: 'IOS_PRODUCER',
  clientVersion: '0.147.945',
  clientNumber: '92',
  userAgent:
      'com.google.ios.youtubeproducer/0.147.945 '
      '(iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
  extra: {
    'deviceMake': 'Apple',
    'deviceModel': 'iPhone16,2',
    'osName': 'iPhone',
    'osVersion': '18.3.2.22D82',
  },
);

const YoutubeClientProfile youtubeAndroidVrProfile = YoutubeClientProfile(
  clientName: 'ANDROID_VR',
  clientVersion: '1.60.19',
  clientNumber: '28',
  userAgent:
      'com.google.android.apps.youtube.vr.oculus/1.60.19 '
      '(Linux; U; Android 12; en_US; Quest 3 Build/SQ3A.220605.009.A1) gzip',
  extra: {
    'deviceMake': 'Oculus',
    'deviceModel': 'Quest 3',
    'androidSdkVersion': 32,
    'osName': 'Android',
    'osVersion': '12',
  },
);

/// 公开网页客户端使用的 InnerTube 参数；接口返回 400 时会从首页重新读取。
const String youtubePublicApiKey = 'AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8';
const String youtubeWebClientVersion = '2.20261222.00.00';

/// 搜索结果里“播放列表”筛选项对应的 params。
const String youtubePlaylistSearchParams = 'EgIQAw%3D%3D';

/// 允许的媒体 / 封面 CDN 域名后缀。
const List<String> youtubeMediaHostSuffixes = ['.googlevideo.com'];
const List<String> youtubeCoverHostSuffixes = [
  '.ytimg.com',
  '.ggpht.com',
  '.googleusercontent.com',
];

/// 封面图片的公开静态请求头（不含账号凭据）。
const Map<String, String> youtubeCoverHeaders = {
  'User-Agent': youtubeUserAgent,
};

Map<String, String> youtubeClientHeaders(
  YoutubeClientProfile profile, {
  String? visitorData,
  bool withOrigin = false,
  String? clientVersion,
}) => {
  'Accept': 'application/json',
  'User-Agent': profile.userAgent,
  'Referer': youtubeReferer,
  'X-YouTube-Client-Name': profile.clientNumber,
  'X-YouTube-Client-Version': clientVersion ?? profile.clientVersion,
  'X-Goog-Api-Format-Version': '2',
  if (withOrigin) 'Origin': youtubeOrigin,
  if (visitorData != null && visitorData.trim().isNotEmpty)
    'X-Goog-Visitor-Id': visitorData.trim(),
};

Map<String, String> youtubeWebHeaders({
  String? visitorData,
  bool withOrigin = false,
  String? clientVersion,
}) => youtubeClientHeaders(
  youtubeWebProfile,
  visitorData: visitorData,
  withOrigin: withOrigin,
  clientVersion: clientVersion,
);

Map<String, String> youtubeVrHeaders({String? visitorData}) =>
    youtubeClientHeaders(youtubeAndroidVrProfile, visitorData: visitorData);

String youtubeApiUrl(String path, {String apiKey = youtubePublicApiKey}) =>
    Uri.https(youtubeApiHost, '/youtubei/v1/$path', {
      'key': apiKey,
      'prettyPrint': 'false',
    }).toString();

/// `PLAYER_JS_URL` / `jsUrl` 常是 `/s/player/.../base.js` 这种相对路径；
/// 补成绝对地址，否则取 `STS` 与签名服务都会拿到非法 URL。
String normalizeYoutubePlayerUrl(String? raw) {
  var value = raw?.trim() ?? '';
  if (value.isEmpty) return '';
  if (value.startsWith('//')) value = 'https:$value';
  if (value.startsWith('/')) return '$youtubeOrigin$value';
  return value;
}

String? youtubeNormalizeMediaUrl(String? raw) {
  var value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  if (value.startsWith('//')) value = 'https:$value';
  if (value.startsWith('http://')) {
    value = 'https://${value.substring('http://'.length)}';
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  final allowed = youtubeMediaHostSuffixes.any(
    (suffix) => host == suffix.substring(1) || host.endsWith(suffix),
  );
  return allowed ? value : null;
}

String? youtubeNormalizeCoverUrl(String? raw) {
  var value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  if (value.startsWith('//')) value = 'https:$value';
  if (value.startsWith('http://')) {
    value = 'https://${value.substring('http://'.length)}';
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  final allowed = youtubeCoverHostSuffixes.any(
    (suffix) => host == suffix.substring(1) || host.endsWith(suffix),
  );
  return allowed ? value : null;
}

/// 内置主题榜单：由公开搜索与相关推荐生成，不标榜官方实时榜。
class YoutubeChartDefinition {
  const YoutubeChartDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.query,
  });

  final String id;
  final String title;
  final String description;
  final String query;
}

const List<YoutubeChartDefinition> youtubeChartDefinitions = [
  YoutubeChartDefinition(
    id: 'popular-mv',
    title: '音乐热门 MV',
    description: 'YouTube 热门音乐视频与 MV',
    query: '热门音乐 MV',
  ),
  YoutubeChartDefinition(
    id: 'mandopop',
    title: '华语流行',
    description: '华语流行歌曲与 MV',
    query: '华语流行 新歌 MV',
  ),
  YoutubeChartDefinition(
    id: 'western-pop',
    title: '欧美流行',
    description: '欧美流行歌曲与 MV',
    query: '欧美流行 热门歌曲',
  ),
  YoutubeChartDefinition(
    id: 'jpop-kpop',
    title: '日韩流行',
    description: '日本与韩国流行音乐',
    query: '日韩流行 热门歌曲',
  ),
  YoutubeChartDefinition(
    id: 'hiphop',
    title: '说唱',
    description: '说唱与嘻哈音乐',
    query: '说唱 嘻哈 热门歌曲',
  ),
  YoutubeChartDefinition(
    id: 'electronic',
    title: '电子',
    description: '电子音乐与舞曲',
    query: '电子音乐 热门',
  ),
  YoutubeChartDefinition(
    id: 'rock',
    title: '摇滚',
    description: '摇滚歌曲与现场',
    query: '摇滚 经典歌曲',
  ),
  YoutubeChartDefinition(
    id: 'folk',
    title: '民谣',
    description: '民谣与唱作歌曲',
    query: '民谣 歌曲',
  ),
  YoutubeChartDefinition(
    id: 'live',
    title: '现场',
    description: '音乐现场与演唱会',
    query: '音乐现场 Live',
  ),
  YoutubeChartDefinition(
    id: 'new',
    title: '新歌',
    description: '近期新歌与 MV',
    query: '最新 MV 2026',
  ),
  YoutubeChartDefinition(
    id: 'classic',
    title: '经典',
    description: '经典老歌',
    query: '经典老歌',
  ),
  YoutubeChartDefinition(
    id: 'instrumental',
    title: '纯音乐',
    description: '纯音乐与轻音乐',
    query: '纯音乐 轻音乐',
  ),
];

YoutubeChartDefinition? youtubeChartById(String id) {
  for (final chart in youtubeChartDefinitions) {
    if (chart.id == id) return chart;
  }
  return null;
}

/// 匿名推荐池使用的搜索主题（轮换换一批）。
const List<String> youtubeRecommendationQueries = [
  '最新 MV',
  '热门音乐',
  '华语新歌',
  '欧美流行',
  '日韩音乐',
  '说唱 音乐',
];

/// 推荐歌单使用的搜索主题（轮换换一批）。
const List<String> youtubePlaylistQueries = [
  '华语流行 歌单',
  '欧美流行 歌单',
  '日韩音乐 歌单',
  '说唱 歌单',
  '电子音乐 歌单',
  '纯音乐 歌单',
];
