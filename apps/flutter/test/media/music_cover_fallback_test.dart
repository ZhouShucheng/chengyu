import 'package:chengyu_app/capabilities/music_artwork/music_cover_fallback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('QQ 专辑封面双域名互备，其它路径与非 HTTPS 不回退', () {
    expect(
      musicCoverFallbackUrls(
        'https://y.qq.com/music/photo_new/T002R300x300M000abc.jpg',
      ),
      ['https://y.gtimg.cn/music/photo_new/T002R300x300M000abc.jpg'],
    );
    expect(
      musicCoverFallbackUrls(
        'https://y.gtimg.cn/music/photo_new/T002R300x300M000abc.jpg',
      ),
      ['https://y.qq.com/music/photo_new/T002R300x300M000abc.jpg'],
    );
    expect(
      musicCoverFallbackUrls('http://y.qq.com/music/photo_new/a.jpg'),
      isEmpty,
    );
    expect(musicCoverFallbackUrls('https://y.qq.com/other/a.jpg'), isEmpty);
    expect(
      musicCoverFallbackUrls('https://qpic.y.qq.com/music_cover/a/600'),
      isEmpty,
    );
    expect(musicCoverFallbackUrls('not a url'), isEmpty);
  });
}
