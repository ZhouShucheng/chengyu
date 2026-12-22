/// 网易云音乐公开匿名接口地址、静态请求头与榜单。
///
/// 这里只包含平台公开匿名数据与公开试听片段；不包含账号登录态、签名器或
/// 音频解密参数。
const String neteaseApiHost = 'music.163.com';
const String neteasePcApiHost = 'interfacepc.music.163.com';
const String neteasePcAppver = '3.1.40.205461';
const String neteasePcOsver =
    'Microsoft-Windows-11-Enterprise-Edition-build-26200-64bit';
const String neteaseReferer = 'https://music.163.com/';
const String neteaseUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/120.0.0.0 Safari/537.36';

/// 现代网页端账号写请求使用的浏览器 UA，与 `os=web` Cookie 保持一致。
const String neteaseWebUserAgent =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
    'AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/157.0.0.0 Safari/537.36';

/// 播放地址请求附带的静态客户端参数（非账号 Cookie，不含登录态）。
///
/// 平台据此对会员歌曲返回公开 30 秒试听片段，并带 `freeTrialInfo`。
const String neteaseClientCookie = 'os=pc; appver=8.9.70';

/// 轮换使用的公开榜单：飙升榜 / 新歌榜 / 原创榜 / 热歌榜。
const List<int> neteaseChartIds = [19723756, 3779629, 2884035, 3778678];

/// 允许的网易云媒体 / 封面 CDN 域名后缀。
const List<String> neteaseMediaHostSuffixes = [
  '.music.126.net',
  'music.126.net',
];

Map<String, String> neteaseHeaders({bool playback = false}) => {
  'Accept': 'application/json',
  'User-Agent': neteaseUserAgent,
  'Referer': neteaseReferer,
  if (playback) 'Cookie': neteaseClientCookie,
};

String neteaseUrl(String path, [Map<String, String>? query]) =>
    Uri.https(neteaseApiHost, path, query).toString();

/// 平台 CDN 地址可能以 `http://` 返回；统一升级为 HTTPS。
String neteaseNormalizeMediaUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.startsWith('http://')) {
    return 'https://${trimmed.substring('http://'.length)}';
  }
  return trimmed;
}

bool isValidNeteaseMediaUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
  final host = uri.host.toLowerCase();
  return neteaseMediaHostSuffixes.any((suffix) => host.endsWith(suffix));
}

String? neteaseCoverUrl(Object? raw) {
  if (raw is! String) return null;
  final normalized = neteaseNormalizeMediaUrl(raw);
  if (normalized.isEmpty || !isValidNeteaseMediaUrl(normalized)) return null;
  return normalized;
}
