/// 封面图片主备地址：QQ 专辑封面的 `y.qq.com` 与 `y.gtimg.cn` 提供同一份
/// 图片，但不同网络下 CDN 边缘可达性可能不同；主地址失败时按顺序尝试备用
/// 地址。
List<String> musicCoverFallbackUrls(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return const [];
  if (!uri.path.startsWith('/music/photo_new/')) return const [];
  final host = uri.host.toLowerCase();
  final String alternate;
  if (host == 'y.qq.com') {
    alternate = 'y.gtimg.cn';
  } else if (host == 'y.gtimg.cn') {
    alternate = 'y.qq.com';
  } else {
    return const [];
  }
  return [uri.replace(host: alternate).toString()];
}
