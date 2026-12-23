import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const target = YoutubeDiagnosticTarget(videoId: 'jBNw6ojz_Ps', label: '音乐视频');
  const control = YoutubeDiagnosticTarget(
    videoId: 'dQw4w9WgXcQ',
    label: '对照视频',
  );

  test('诊断文本：记录线路状态、分片结果与汇总，只写域名不写完整地址', () {
    const manifestUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/abc/playlist/index.m3u8?sig=secret-signature';
    const segmentUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=seg&expire=1798031683&sig=secret-signature&n=challenge';
    const directUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=aac&expire=1798031683&pot=token-value';

    final text = formatYoutubeDiagnostic(
      now: DateTime(2026, 12, 23, 15, 4, 5),
      loggedIn: true,
      hasVisitor: true,
      stages: const ['web_creator', 'android_vr'],
      results: const [
        YoutubeDiagnosticStage(
          target: target,
          stage: 'web_creator',
          playability: 'LOGIN_REQUIRED',
          reason: 'Sign in to confirm you are not a bot',
          directCount: 0,
        ),
        YoutubeDiagnosticStage(
          target: target,
          stage: 'android_vr',
          playability: 'OK',
          directCount: 1,
          hasHls: true,
          probes: [
            YoutubeDiagnosticProbe(
              label: '直链',
              url: directUrl,
              status: 206,
              bytes: 1024,
              contentType: 'audio/mp4',
            ),
            YoutubeDiagnosticProbe(
              label: 'HLS 主清单',
              url: manifestUrl,
              status: 200,
              bytes: 1200,
              contentType: 'application/vnd.apple.mpegurl',
            ),
            YoutubeDiagnosticProbe(
              label: 'HLS 首分片',
              url: segmentUrl,
              status: 403,
              bytes: 0,
              contentType: 'audio/mp4',
            ),
          ],
        ),
        YoutubeDiagnosticStage(
          target: control,
          stage: 'android_vr',
          playability: 'OK',
          directCount: 2,
          probes: [
            YoutubeDiagnosticProbe(
              label: '直链',
              url: directUrl,
              status: 206,
              bytes: 1024,
              contentType: 'audio/mp4',
            ),
          ],
        ),
      ],
    );

    expect(text, contains('YouTube 播放诊断 2026-12-23 15:04:05'));
    expect(text, contains('登录状态：已登录'));
    expect(text, contains('访客标识：有'));
    expect(text, contains('【音乐视频｜jBNw6ojz_Ps】'));
    expect(text, contains('【对照视频｜dQw4w9WgXcQ】'));
    expect(text, contains('LOGIN_REQUIRED'));
    expect(text, contains('player HTTP 2xx'));
    expect(text, contains('直链 @rr1---sn-abc.googlevideo.com（pot=有 / n=无）'));
    expect(text, contains('HTTP 403，0 字节'));
    expect(text, contains('该线路不可播放'));
    expect(text, contains('该线路可播放'));
    expect(text, contains('汇总：'));
    expect(text, contains('对照视频 → ANDROID_VR（匿名）'));
    // 不泄露签名、令牌与完整地址
    expect(text, isNot(contains('secret-signature')));
    expect(text, isNot(contains('token-value')));
    expect(text, isNot(contains('http://')));
    expect(text, isNot(contains('https://')));
    expect(text, isNot(contains('challenge')));
  });

  test('诊断文本：未登录时登录线路不出现，跳过与请求失败都有明确记录', () {
    final text = formatYoutubeDiagnostic(
      now: DateTime(2026, 12, 23, 9, 0, 0),
      loggedIn: false,
      hasVisitor: false,
      stages: const ['visionos', 'android_vr'],
      results: const [
        YoutubeDiagnosticStage(
          target: target,
          stage: 'visionos',
          skipped: true,
        ),
        YoutubeDiagnosticStage(
          target: target,
          stage: 'android_vr',
          error: 'HTTP_403',
        ),
      ],
    );

    expect(text, contains('登录状态：未登录'));
    expect(text, contains('访客标识：无'));
    expect(text, contains('未取得会话，跳过'));
    expect(text, contains('player 请求失败（HTTP_403）'));
    expect(text, contains('可用线路：无'));
    expect(text, isNot(contains('WEB_CREATOR')));
  });

  test('诊断文本：媒体地址只暴露域名与 pot / n 是否存在', () {
    expect(
      youtubeMediaHost('https://rr2---sn-x.googlevideo.com/videoplayback?a=1'),
      'rr2---sn-x.googlevideo.com',
    );
    expect(youtubeMediaHost('not a url'), '未知域名');
    expect(youtubeMediaTokenFlags('https://host/videoplayback?pot=abc&n=xyz'), (
      pot: true,
      nsig: true,
    ));
    expect(youtubeMediaTokenFlags('https://host/videoplayback?id=1'), (
      pot: false,
      nsig: false,
    ));
  });
}
