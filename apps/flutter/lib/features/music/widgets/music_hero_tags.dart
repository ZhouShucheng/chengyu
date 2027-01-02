import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';

/// 音乐封面共享元素 tag：列表卡片与详情页必须使用同一 tag。
String musicPlaylistCoverTag(String sourceId, String playlistId) =>
    'music.playlist.$sourceId.$playlistId';

String musicChartCoverTag(String sourceId, String chartId) =>
    'music.chart.$sourceId.$chartId';

/// 共享封面统一的解码宽度：列表卡片、详情头部与 Hero shuttle 必须使用同一个
/// provider key，飞行时才能直接命中已加载缓存，避免重新下载造成闪烁 / 空白。
int musicHeroCoverCacheWidth(BuildContext context) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  return (context.tokens.metrics.historyThumb * 4 * dpr).round();
}
