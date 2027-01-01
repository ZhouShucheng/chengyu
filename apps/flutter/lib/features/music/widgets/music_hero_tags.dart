/// 音乐封面共享元素 tag：列表卡片与详情页必须使用同一 tag。
String musicPlaylistCoverTag(String sourceId, String playlistId) =>
    'music.playlist.$sourceId.$playlistId';

String musicChartCoverTag(String sourceId, String chartId) =>
    'music.chart.$sourceId.$chartId';
