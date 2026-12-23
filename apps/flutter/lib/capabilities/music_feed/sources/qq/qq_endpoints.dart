/// QQ 音乐公开接口地址、静态请求头与质量档位。
///
/// 这里只包含公开匿名元数据 / 歌词与登录后的普通播放、账号接口；不包含
/// 加密音频格式接口。
const String qqMusicGateway = 'https://u.y.qq.com/cgi-bin/musicu.fcg';
const String qqMusicSignedGateway = 'https://u.y.qq.com/cgi-bin/musics.fcg';
const String qqMusicReferer = 'https://y.qq.com/';
const String qqMusicUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0.0.0 Safari/537.36';

/// 热歌榜；作为公开推荐池的兜底。
const int qqHotChartId = 26;

/// 榜单目录排序：热歌 / 流行指数 / 新歌 / 飙升四个巅峰榜核心置顶。
const List<int> qqCoreChartIds = [26, 4, 27, 62];

/// 榜单目录中非歌曲榜单（巅峰榜·MV、有声榜），没有可播放歌曲，直接从目录过滤。
const Set<int> qqNonSongChartIds = {201, 75};

/// QQ 音乐公开榜单目录（旧版 fcg，返回全部榜单与 Top3 / 封面 / 听歌量）。
String qqChartDirectoryUrl() =>
    Uri.https('c.y.qq.com', '/v8/fcg-bin/fcg_myqq_toplist.fcg', const {
      'g_tk': '5381',
      'uin': '0',
      'format': 'json',
      'inCharset': 'utf-8',
      'outCharset': 'utf-8',
      'notice': '0',
      'platform': 'h5',
      'needNewCode': '1',
    }).toString();

/// 推荐新歌类型：1 内地 / 2 欧美 / 3 日本 / 4 韩国 / 5 最新 / 6 港台。
const List<int> qqNewSongTypes = [5, 1, 2, 6, 4, 3];

/// 播放音质候选：先标准 128k MP3，再低码率 AAC；不请求加密 / VIP 格式。
const List<({String prefix, String ext})> qqPlaybackQualities = [
  (prefix: 'M500', ext: 'mp3'),
  (prefix: 'C400', ext: 'm4a'),
];

/// 允许的 QQ 媒体 / 封面 CDN 域名后缀。
const List<String> qqMediaHostSuffixes = [
  '.qqmusic.qq.com',
  '.stream.qqmusic.qq.com',
  '.y.qq.com',
  '.gtimg.cn',
  '.qq.com',
];

/// QQ 封面 CDN 的静态请求头（公开匿名，不含账号凭据）。
const Map<String, String> qqCoverHeaders = {
  'User-Agent': qqMusicUserAgent,
  'Referer': qqMusicReferer,
};

/// 生成 QQ 专辑封面地址。
///
/// 走 QQ 主站同域的 `y.qq.com` 镜像（与 `y.gtimg.cn` 同图）；图片加载失败时
/// 由封面 provider 自动回退到另一个域名。
String? qqAlbumCoverUrl(String? albumMid) {
  final mid = albumMid?.trim() ?? '';
  if (mid.isEmpty) return null;
  return 'https://y.qq.com/music/photo_new/T002R300x300M000$mid.jpg';
}

/// 公开歌词兜底接口。
String qqLegacyLyricUrl(String songMid) {
  final uri = Uri.https(
    'c.y.qq.com',
    '/lyric/fcgi-bin/fcg_query_lyric_new.fcg',
    {'songmid': songMid, 'format': 'json', 'nobase64': '1', 'g_tk': '5381'},
  );
  return uri.toString();
}

/// 歌单搜索使用 PC 端网页公共参数（与推荐歌单广场的 `comm` 不同）：匿名即可
/// 返回歌单结果，请求参数为 `search_type=3`、`remoteplace=sizer.newclient.playlist`。
Map<String, dynamic> qqSearchCommOverrides() => {
  'ct': '19',
  'cv': '2276',
  '_channelid': '20',
  '_os_version': '6.2.9200-2',
  'patch': '118',
  'tmeAppID': 'qqmusic',
};

/// QQ 音乐网页端通用请求信封（未登录 / 登录均可用）。
Map<String, dynamic> qqWebComm({String uin = '0'}) => {
  'ct': 24,
  'cv': 4747474,
  'platform': 'yqq.json',
  'uin': uin,
  'g_tk': 5381,
  'g_tk_new_20200303': 5381,
  'format': 'json',
  'inCharset': 'utf-8',
  'outCharset': 'utf-8',
  'notice': 0,
  'need_new_code': 1,
};
