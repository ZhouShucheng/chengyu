import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_crypto.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_endpoints.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_qr.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/netease/netease_login_provider.dart';

import '../../support/fake_music_feed.dart';

MusicFeedHttpResponse _json(Object body) =>
    MusicFeedHttpResponse(status: 200, body: jsonEncode(body));

MusicFeedHttpResponse _accountProfile() => _json({
  'code': 200,
  'account': {'id': 10001, 'userName': '13600000000', 'vipType': 11},
  'profile': {
    'userId': 10001,
    'nickname': '网易云测试用户',
    'avatarUrl': 'http://p1.music.126.net/avatar.jpg',
    'vipType': 11,
  },
});

String _hexFromRandom(Random random, int length) {
  final buffer = StringBuffer();
  for (var i = 0; i < length; i += 1) {
    buffer.write(random.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

Map<String, dynamic> _eapiData(Map<String, dynamic> data, String deviceId) => {
  ...data,
  'e_r': false,
  'header': {
    'os': 'pc',
    'appver': neteasePcAppver,
    'deviceId': deviceId,
    'requestId': 0,
    'osver': neteasePcOsver,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('网易云登录：新版 eapi 协议 unikey -> 扫码确认 -> Cookie 与资料', () async {
    var polls = 0;
    const seed = 7;
    final expectedDeviceId = _hexFromRandom(Random(seed), 52);
    final now = DateTime(2026, 12, 22, 10);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == neteasePcApiHost &&
          uri.path == '/eapi/login/qrcode/unikey') {
        expect(request.method, 'POST');
        expect(request.headers['User-Agent'], contains('Mozilla/5.0'));
        expect(request.headers['Referer'], 'https://music.163.com/');
        expect(request.headers['Cookie'], contains('os=pc'));
        expect(
          request.headers['Cookie'],
          contains('deviceId=$expectedDeviceId'),
        );
        expect(
          request.body,
          'params=${neteaseEapiEncrypt('/api/login/qrcode/unikey', _eapiData(const {'type': 5}, expectedDeviceId))}',
        );
        return _json({'code': 200, 'unikey': 'unikey-1'});
      }
      if (uri.host == neteasePcApiHost &&
          uri.path == '/eapi/login/qrcode/client/login') {
        expect(
          request.body,
          'params=${neteaseEapiEncrypt('/api/login/qrcode/client/login', _eapiData({'key': 'unikey-1', 'type': 5}, expectedDeviceId))}',
        );
        polls += 1;
        if (polls == 1) {
          return _json({'code': 801, 'message': '等待扫码'});
        }
        if (polls == 2) {
          return _json({'code': 802, 'message': '待确认'});
        }
        return _json({
          'code': 803,
          'message': '授权登陆成功',
          'cookie': 'MUSIC_U=music-u-token; Max-Age=1296000; Path=/; __csrf=csrf-token',
        });
      }
      if (uri.path == '/api/nuser/account/get') {
        expect(request.headers['Cookie'], contains('MUSIC_U=music-u-token'));
        expect(request.headers['Cookie'], contains('__csrf=csrf-token'));
        return _accountProfile();
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = NeteaseLoginProvider(
      transport: transport,
      now: () => now,
      random: Random(seed),
    );
    expect(provider.id, 'netease');
    expect(provider.name, '网易云音乐');
    expect(provider.category, PlatformLoginCategory.music);

    final scanUrl = neteaseScanLoginUrl(
      unikey: 'unikey-1',
      deviceId: expectedDeviceId,
      now: now,
    );
    final scanUri = Uri.parse(scanUrl);
    expect(scanUri.host, 'st.music.163.com');
    expect(scanUri.path, '/st/platform/scanlogin');
    expect(scanUri.queryParameters['codekey'], 'unikey-1');
    expect(
      scanUri.queryParameters['chainId'],
      'v1_${expectedDeviceId}_pc_login_${now.millisecondsSinceEpoch}',
    );
    expect(scanUri.queryParameters['hdw_device'], 'pc');
    expect(scanUri.queryParameters['hdw_appid'], 'pc');
    expect(scanUri.queryParameters['hitExp'], '1');

    final login = await provider.createQrLogin();
    expect(login.title, '网易云音乐扫码登录');
    expect(login.expireAt, now.add(const Duration(minutes: 5)));
    expect(login.imageDataUrl, startsWith('data:image/png;base64,'));
    final bytes = decodePlatformQrImage(login.imageDataUrl);
    expect(bytes, isNotNull);
    expect(
      bytes!.sublist(0, 8),
      equals(
        Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
      ),
    );
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, greaterThan(0));
    expect(frame.image.width, frame.image.height);
    frame.image.dispose();
    codec.dispose();

    expect(
      (await provider.pollQrLogin(login)).kind,
      PlatformQrStatusKind.waiting,
    );
    expect(
      (await provider.pollQrLogin(login)).kind,
      PlatformQrStatusKind.scanned,
    );
    final confirmed = await provider.pollQrLogin(login);
    expect(confirmed.kind, PlatformQrStatusKind.confirmed);
    final result = confirmed.result!;
    final credential = NeteaseCredential.tryParse(result.credential);
    expect(credential, isNotNull);
    expect(credential!.musicU, 'music-u-token');
    expect(credential.csrf, 'csrf-token');
    expect(credential.uid, '10001');
    expect(credential.deviceId, expectedDeviceId);
    expect(credential.webDeviceId, expectedDeviceId);
    expect(credential.isValid, isTrue);
    expect(credential.cookieHeader, 'MUSIC_U=music-u-token; __csrf=csrf-token');
    expect(
      credential.playbackCookieHeader,
      'MUSIC_U=music-u-token; __csrf=csrf-token; os=pc; appver=8.9.70',
    );
    expect(result.profile.id, '10001');
    expect(result.profile.nickname, '网易云测试用户');
    expect(result.profile.isVip, isTrue);
    expect(result.profile.vipStage, '黑胶 VIP');
    expect(provider.acceptsCredential(result.credential), isTrue);
    expect(provider.acceptsCredential('bad'), isFalse);

    // 二维码确认后会话已移除，重复轮询按过期处理。
    expect(
      (await provider.pollQrLogin(login)).kind,
      PlatformQrStatusKind.expired,
    );
    await provider.close();
  });

  test('网易云登录：过期 800、缺少 __csrf 时补生成、失效凭据刷新报 AUTH_EXPIRED', () async {
    var mode = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/eapi/login/qrcode/unikey') {
        return _json({'code': 200, 'unikey': 'unikey-$mode'});
      }
      if (uri.path == '/eapi/login/qrcode/client/login') {
        if (mode == 0) return _json({'code': 800, 'message': '二维码已过期'});
        return _json({'code': 803, 'cookie': 'MUSIC_U=token-2'});
      }
      if (uri.path == '/api/nuser/account/get') {
        final cookie = request.headers['Cookie'] ?? '';
        if (cookie.contains('MUSIC_U=token-2')) {
          return _accountProfile();
        }
        return _json({'code': 200, 'account': null, 'profile': null});
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = NeteaseLoginProvider(transport: transport);

    final expiredLogin = await provider.createQrLogin();
    expect(
      (await provider.pollQrLogin(expiredLogin)).kind,
      PlatformQrStatusKind.expired,
    );

    mode = 1;
    final login = await provider.createQrLogin();
    final confirmed = await provider.pollQrLogin(login);
    expect(confirmed.kind, PlatformQrStatusKind.confirmed);
    final credential = NeteaseCredential.tryParse(
      confirmed.result!.credential,
    )!;
    expect(credential.csrf, hasLength(32));
    expect(credential.uid, '10001');

    await expectLater(
      provider.fetchProfile(
        const NeteaseCredential(
          musicU: 'bad-token',
          csrf: 'csrf',
          uid: '1',
        ).toJsonString(),
      ),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    await expectLater(
      provider.fetchProfile('not-json'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
    await provider.close();
  });

  test('网易云登录：风控 8821 给出明确提示并停止轮询', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/eapi/login/qrcode/unikey') {
        return _json({'code': 200, 'unikey': 'unikey-risk'});
      }
      if (uri.path == '/eapi/login/qrcode/client/login') {
        return _json({
          'code': 8821,
          'message': '请切换其他登录方式或升级新版本再试',
          'redirectUrl': 'https://qa-yyy.igame.163.com',
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = NeteaseLoginProvider(transport: transport);
    final login = await provider.createQrLogin();
    final status = await provider.pollQrLogin(login);
    expect(status.kind, PlatformQrStatusKind.failed);
    expect(status.message, contains('拦截'));
    expect(status.message, isNot(contains('升级新版本')));
    expect(
      (await provider.pollQrLogin(login)).kind,
      PlatformQrStatusKind.expired,
    );
    await provider.close();
  });

  test('网易云登录：粘贴 MUSIC_U 或完整 Cookie 登录，无效凭据报错', () async {
    final seenCookies = <String>[];
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/nuser/account/get') {
        final cookie = request.headers['Cookie'] ?? '';
        seenCookies.add(cookie);
        if (cookie.contains('MUSIC_U=manual-token') ||
            cookie.contains('MUSIC_U=bare-token')) {
          return _accountProfile();
        }
        return _json({'code': 200, 'account': null, 'profile': null});
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = NeteaseLoginProvider(transport: transport);
    final manual = provider as PlatformManualLoginProvider;
    expect(manual.manualLoginLabel, '粘贴 Cookie 登录');
    expect(manual.manualLoginHint, contains('MUSIC_U'));

    final fromCookie = await provider.loginWithManualCredential(
      'Cookie: MUSIC_U=manual-token; __csrf=manual-csrf; os=pc',
    );
    final credential = NeteaseCredential.tryParse(fromCookie.credential)!;
    expect(credential.musicU, 'manual-token');
    expect(credential.csrf, 'manual-csrf');
    expect(credential.uid, '10001');
    expect(credential.deviceId, matches(RegExp(r'^[0-9a-f]{52}$')));
    expect(credential.webDeviceId, credential.deviceId);
    expect(fromCookie.profile.nickname, '网易云测试用户');
    expect(seenCookies.last, 'MUSIC_U=manual-token; __csrf=manual-csrf');

    final fromBare = await provider.loginWithManualCredential('bare-token');
    final bareCredential = NeteaseCredential.tryParse(fromBare.credential)!;
    expect(bareCredential.musicU, 'bare-token');
    expect(bareCredential.csrf, hasLength(32));
    expect(seenCookies.last, contains('MUSIC_U=bare-token'));

    await expectLater(
      provider.loginWithManualCredential('bad-token'),
      throwsA(
        isA<PlatformLoginException>()
            .having((error) => error.code, 'code', 'INVALID_CREDENTIAL')
            .having((error) => error.message, 'message', contains('无效或已过期')),
      ),
    );
    await expectLater(
      provider.loginWithManualCredential('MUSIC_U=; __csrf=x'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
    await expectLater(
      provider.loginWithManualCredential('   '),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
    await provider.close();
  });
}
