import 'subtitle_online_types.dart';

class UnsupportedSubtitleHttpTransport implements SubtitleHttpTransport {
  const UnsupportedSubtitleHttpTransport();

  @override
  Future<SubtitleHttpResponse> send(SubtitleHttpRequest request) async {
    throw const SubtitleHttpException('当前平台不支持在线字幕搜索');
  }

  @override
  Future<void> close() async {}
}

SubtitleHttpTransport createSubtitleHttpTransport() =>
    const UnsupportedSubtitleHttpTransport();
