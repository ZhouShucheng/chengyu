String extensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(dot) : '';
}

String baseWithoutExtension(String fileName) {
  final dot = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

String resolutionOf(String label) {
  return RegExp(r'^\d+×\d+$').hasMatch(label) ? label : '';
}

String platformLabel(String platform) {
  if (platform == 'kuaishou') return '快手';
  if (platform == 'bilibili') return 'B站';
  if (platform == 'baidu') return '百度';
  if (platform == 'weibo') return '微博';
  return '抖音';
}

String kindLabel(String kind) {
  if (kind == 'images') return '图文';
  if (kind == 'live') return '实况';
  return '视频';
}
