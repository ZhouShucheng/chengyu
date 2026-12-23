/// B 站音乐公开接口地址、静态请求头与内置榜单目录。
///
/// 只包含平台公开匿名数据、登录后的普通账号接口与公开音频流；不绕过付费、
/// 大会员、充电专属内容，也不做音频解密。
const String bilibiliApiHost = 'api.bilibili.com';
const String bilibiliPassportHost = 'passport.bilibili.com';
const String bilibiliReferer = 'https://www.bilibili.com/';
const String bilibiliOrigin = 'https://www.bilibili.com';
const String bilibiliUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/124.0.0.0 Safari/537.36';

/// 音乐区及其子分区 tid，用于筛选首页推荐中的音乐视频。
const Set<int> bilibiliMusicTids = {
  3, // 音乐
  25, // 电音（历史分区）
  28, // 原创音乐
  29, // 音乐现场
  30, // VOCALOID·UTAU
  31, // 翻唱
  59, // 演奏
  130, // 音乐综合
  193, // MV
  243, // 乐评盘点
  244, // 音乐教学
  265, // AI 音乐
  267, // 电台
};

/// 允许的 B 站媒体 / 封面 CDN 域名后缀。
const List<String> bilibiliMediaHostSuffixes = [
  '.bilivideo.com',
  '.bilivideo.cn',
  '.akamaized.net',
  '.hdslb.com',
  '.biliimg.com',
  '.bilibili.com',
];

/// 封面图片的公开静态请求头（不含账号凭据）。
const Map<String, String> bilibiliCoverHeaders = {
  'User-Agent': bilibiliUserAgent,
  'Referer': bilibiliReferer,
};

Map<String, String> bilibiliApiHeaders({bool withOrigin = false}) => {
  'Accept': 'application/json',
  'User-Agent': bilibiliUserAgent,
  'Referer': bilibiliReferer,
  if (withOrigin) 'Origin': bilibiliOrigin,
};

String bilibiliApiUrl(String path, [Map<String, String>? query]) =>
    Uri.https(bilibiliApiHost, path, query).toString();

String bilibiliPassportUrl(String path, [Map<String, String>? query]) =>
    Uri.https(bilibiliPassportHost, path, query).toString();

/// 把协议相对 / HTTP 图片或媒体地址统一升级为 HTTPS，并校验域名白名单。
String? bilibiliNormalizeMediaUrl(String? raw) {
  var value = raw?.trim() ?? '';
  if (value.isEmpty) return null;
  if (value.startsWith('//')) value = 'https:$value';
  if (value.startsWith('http://')) {
    value = 'https://${value.substring('http://'.length)}';
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  final allowed = bilibiliMediaHostSuffixes.any(
    (suffix) => host == suffix.substring(1) || host.endsWith(suffix),
  );
  return allowed ? value : null;
}

/// 内置榜单目录：音乐区总榜置顶，后面是各音乐子分区榜。
class BilibiliChartDefinition {
  const BilibiliChartDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.rid,
    required this.region,
  });

  final String id;
  final String title;
  final String description;
  final int rid;

  /// true 表示走分区排行接口（每榜条数较少）；false 表示音乐区总榜。
  final bool region;
}

const String bilibiliTotalChartId = 'music';

const List<BilibiliChartDefinition> bilibiliChartDefinitions = [
  BilibiliChartDefinition(
    id: bilibiliTotalChartId,
    title: '音乐区总榜',
    description: 'B 站音乐区排行榜',
    rid: 3,
    region: false,
  ),
  BilibiliChartDefinition(
    id: 'region-28',
    title: '原创音乐榜',
    description: 'B 站音乐区 · 原创音乐',
    rid: 28,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-31',
    title: '翻唱榜',
    description: 'B 站音乐区 · 翻唱',
    rid: 31,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-30',
    title: 'VOCALOID·UTAU 榜',
    description: 'B 站音乐区 · VOCALOID·UTAU',
    rid: 30,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-59',
    title: '演奏榜',
    description: 'B 站音乐区 · 演奏',
    rid: 59,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-29',
    title: '音乐现场榜',
    description: 'B 站音乐区 · 音乐现场',
    rid: 29,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-130',
    title: '音乐综合榜',
    description: 'B 站音乐区 · 音乐综合',
    rid: 130,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-193',
    title: 'MV 榜',
    description: 'B 站音乐区 · MV',
    rid: 193,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-243',
    title: '乐评盘点榜',
    description: 'B 站音乐区 · 乐评盘点',
    rid: 243,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-267',
    title: '电台榜',
    description: 'B 站音乐区 · 电台',
    rid: 267,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-265',
    title: 'AI 音乐榜',
    description: 'B 站音乐区 · AI 音乐',
    rid: 265,
    region: true,
  ),
  BilibiliChartDefinition(
    id: 'region-244',
    title: '音乐教学榜',
    description: 'B 站音乐区 · 音乐教学',
    rid: 244,
    region: true,
  ),
];

BilibiliChartDefinition? bilibiliChartById(String id) {
  for (final chart in bilibiliChartDefinitions) {
    if (chart.id == id) return chart;
  }
  return null;
}
