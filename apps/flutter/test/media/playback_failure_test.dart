import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/playback/playback_types.dart';

void main() {
  test('播放失败分类：网络、超时、HTTP、格式、受保护与未知', () {
    expect(
      MediaPlaybackFailure.fromCode('2001', 'Source error').kind,
      MediaPlaybackFailureKind.network,
    );
    expect(
      MediaPlaybackFailure.fromCode('2002', 'Source error').kind,
      MediaPlaybackFailureKind.timeout,
    );
    expect(
      MediaPlaybackFailure.fromCode('2004', 'Source error').kind,
      MediaPlaybackFailureKind.http,
    );
    expect(
      MediaPlaybackFailure.fromCode('3001', 'Source error').kind,
      MediaPlaybackFailureKind.format,
    );
    expect(
      MediaPlaybackFailure.fromCode('1', 'Source error').kind,
      MediaPlaybackFailureKind.format,
    );
    expect(
      MediaPlaybackFailure.fromCode('6000', 'Source error').kind,
      MediaPlaybackFailureKind.protectedContent,
    );
    expect(
      MediaPlaybackFailure.fromCode(
        '',
        'Cleartext HTTP traffic not permitted',
      ).kind,
      MediaPlaybackFailureKind.network,
    );
    expect(
      MediaPlaybackFailure.fromCode('', 'Unexpected HTTP status 403').kind,
      MediaPlaybackFailureKind.http,
    );
    expect(
      MediaPlaybackFailure.fromCode('', 'Decoder initialization failed').kind,
      MediaPlaybackFailureKind.format,
    );
    expect(
      MediaPlaybackFailure.fromCode('', 'Source error').kind,
      MediaPlaybackFailureKind.unknown,
    );
    expect(const MediaPlaybackFailure().kind, MediaPlaybackFailureKind.unknown);
  });
}
