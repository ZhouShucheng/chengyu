import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_hls.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const manifest =
      'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
      'expire/1798031683/id/abc/playlist/index.m3u8';

  test('YouTube HLS：最高码率视频关联的音频子清单优先', () {
    const body = '''
#EXTM3U
#EXT-X-MEDIA:URI="audio-low.m3u8",TYPE=AUDIO,GROUP-ID="low",NAME="Low",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-MEDIA:URI="audio-high.m3u8",TYPE=AUDIO,GROUP-ID="high",NAME="High",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-STREAM-INF:BANDWIDTH=300000,AUDIO="low"
video-low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,AUDIO="high"
video-high.m3u8
''';
    expect(
      parseYoutubeHlsAudioUrl(body, manifest),
      'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
      'expire/1798031683/id/abc/playlist/audio-high.m3u8',
    );
  });

  test('YouTube HLS：已是媒体清单直接返回，无音频轨时选最低码率变体', () {
    const media = '''
#EXTM3U
#EXT-X-TARGETDURATION:10
#EXTINF:10.0,
segment0.m4s
''';
    expect(parseYoutubeHlsAudioUrl(media, manifest), manifest);

    const muxed = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=500000
low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=5000000
high.m3u8
''';
    expect(
      parseYoutubeHlsAudioUrl(muxed, manifest),
      'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
      'expire/1798031683/id/abc/playlist/low.m3u8',
    );
  });

  test('YouTube HLS：拒绝非 googlevideo 地址', () {
    const body = '''
#EXTM3U
#EXT-X-MEDIA:URI="https://evil.example.com/audio.m3u8",TYPE=AUDIO,GROUP-ID="a"
#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="a"
video.m3u8
''';
    expect(parseYoutubeHlsAudioUrl(body, manifest), isNull);
  });

  test('YouTube HLS：允许 AES-128，拒绝 SAMPLE-AES 等 DRM 清单', () {
    const aes = '''
#EXTM3U
#EXT-X-TARGETDURATION:10
#EXT-X-KEY:METHOD=AES-128,URI="key.bin"
#EXTINF:10,
segment.m4s
''';
    expect(youtubeHlsHasDrm(aes), isFalse);
    expect(youtubeHlsPlayable(aes, media: true), isTrue);

    const fairplay = '''
#EXTM3U
#EXT-X-TARGETDURATION:10
#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://fairplay"
#EXTINF:10,
segment.m4s
''';
    expect(youtubeHlsHasDrm(fairplay), isTrue);
    expect(youtubeHlsPlayable(fairplay, media: true), isFalse);

    const master = '''
#EXTM3U
#EXT-X-SESSION-KEY:METHOD=SAMPLE-AES-CTR,URI="https://license.example/key"
#EXT-X-MEDIA:URI="audio.m3u8",TYPE=AUDIO,GROUP-ID="a"
#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="a"
video.m3u8
''';
    expect(youtubeHlsHasDrm(master), isTrue);
    expect(youtubeHlsPlayable(master, media: false), isFalse);

    const masterNoSegment = '''
#EXTM3U
#EXT-X-MEDIA:URI="audio.m3u8",TYPE=AUDIO,GROUP-ID="a"
#EXT-X-STREAM-INF:BANDWIDTH=1000,AUDIO="a"
video.m3u8
''';
    expect(youtubeHlsPlayable(masterNoSegment, media: false), isTrue);
    expect(youtubeHlsPlayable(masterNoSegment, media: true), isFalse);
  });
}
