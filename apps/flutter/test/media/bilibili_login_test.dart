import 'dart:convert';

import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/bilibili/bilibili_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/bilibili/bilibili_login_provider.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_music_feed.dart';

void main() {
  test('B 站扫码登录：生成二维码、轮询状态、确认后解析 Cookie 与资料', () async {
    final now = DateTime(2026, 12, 23, 12);
    var pollCode = 86101;
    var confirmed = false;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/passport-login/web/qrcode/generate') {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'url': 'https://account.bilibili.com/h5/account-h5/auth/scan-web?qrcode_key=key123',
            'qrcode_key': 'key123',
          },
        });
      }
      if (uri.path == '/x/passport-login/web/qrcode/poll') {
        expect(uri.queryParameters['qrcode_key'], 'key123');
        if (!confirmed) {
          return fakeFeedJson({
            'code': 0,
            'data': {'code': pollCode, 'message': '等待'},
          });
        }
        return MusicFeedHttpResponse(
          status: 200,
          body: jsonEncode({
            'code': 0,
            'data': {
              'code': 0,
              'url': 'https://passport.biligame.com/x/passport-login/web/crossDomain?DedeUserID=123&DedeUserID__ckMd5=md5&DedeUserID__ckMd5=md5&SESSDATA=abc%2Cdef&bili_jct=csrf-token&gourl=https%3A%2F%2Fwww.bilibili.com',
            },
          }),
          setCookies: const [
            'SESSDATA=abc%2Cdef; Path=/; HttpOnly',
            'bili_jct=csrf-token; Path=/',
            'DedeUserID=123; Path=/',
            'DedeUserID__ckMd5=md5; Path=/',
            'sid=sid1; Path=/',
          ],
        );
      }
      if (uri.path == '/x/web-interface/nav') {
        expect(request.headers['Cookie'], contains('SESSDATA=abc%2Cdef'));
        expect(request.headers['Cookie'], contains('bili_jct=csrf-token'));
        return fakeFeedJson({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 123,
            'uname': 'B站用户',
            'face': 'https://i0.hdslb.com/bfs/face/u.jpg',
            'vipStatus': 1,
            'vipType': 2,
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = BilibiliLoginProvider(
      transport: transport,
      now: () => now,
    );
    addTearDown(provider.close);

    final login = await provider.createQrLogin();
    expect(login.imageDataUrl, startsWith('data:image/png;base64,'));
    expect(login.title, 'B 站扫码登录');
    expect(login.expireAt, now.add(const Duration(minutes: 3)));

    final waiting = await provider.pollQrLogin(login);
    expect(waiting.kind, PlatformQrStatusKind.waiting);
    pollCode = 86090;
    final scanned = await provider.pollQrLogin(login);
    expect(scanned.kind, PlatformQrStatusKind.scanned);

    confirmed = true;
    final done = await provider.pollQrLogin(login);
    expect(done.kind, PlatformQrStatusKind.confirmed);
    final result = done.result!;
    final credential = BilibiliCredential.tryParse(result.credential)!;
    expect(credential.sessData, 'abc%2Cdef');
    expect(credential.biliJct, 'csrf-token');
    expect(credential.dedeUserId, '123');
    expect(credential.dedeUserIdCkMd5, 'md5');
    expect(credential.sid, 'sid1');
    expect(credential.mid, '123');
    expect(credential.nickname, 'B站用户');
    expect(credential.isVip, isTrue);
    expect(result.profile.id, '123');
    expect(result.profile.displayName, 'B站用户');
    expect(provider.acceptsCredential(result.credential), isTrue);

    // 已确认的二维码会话被清理，再次轮询返回过期。
    final expired = await provider.pollQrLogin(login);
    expect(expired.kind, PlatformQrStatusKind.expired);
  });

  test('B 站扫码登录：已扫码后过期、取消与失败状态', () async {
    final now = DateTime(2026, 12, 23, 12);
    var code = 86038;
    final provider = BilibiliLoginProvider(
      transport: FakeMusicFeedTransport((request) {
        final uri = Uri.parse(request.url);
        if (uri.path.endsWith('/qrcode/generate')) {
          return fakeFeedJson({
            'code': 0,
            'data': {'url': 'https://example.com/qr', 'qrcode_key': 'k'},
          });
        }
        return fakeFeedJson({
          'code': 0,
          'data': {'code': code},
        });
      }),
      now: () => now,
    );
    addTearDown(provider.close);
    final login = await provider.createQrLogin();
    final expired = await provider.pollQrLogin(login);
    expect(expired.kind, PlatformQrStatusKind.expired);

    final second = await provider.createQrLogin();
    code = 86090;
    final scanned = await provider.pollQrLogin(second);
    expect(scanned.kind, PlatformQrStatusKind.scanned);
    provider.cancelQrLogin(second);
    final cancelled = await provider.pollQrLogin(second);
    expect(cancelled.kind, PlatformQrStatusKind.expired);
  });

  test('B 站粘贴 Cookie 登录：必须包含 SESSDATA 和 bili_jct，并通过 nav 校验', () async {
    var valid = true;
    final provider = BilibiliLoginProvider(
      transport: FakeMusicFeedTransport((request) {
        final uri = Uri.parse(request.url);
        if (uri.path == '/x/web-interface/nav') {
          if (!valid) {
            return fakeFeedJson({'code': -101, 'message': '账号未登录'});
          }
          return fakeFeedJson({
            'code': 0,
            'data': {
              'isLogin': true,
              'mid': 456,
              'uname': '粘贴用户',
              'face': 'https://i0.hdslb.com/bfs/face/p.jpg',
              'vipStatus': 0,
              'vipType': 0,
            },
          });
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }),
    );
    addTearDown(provider.close);

    await expectLater(
      provider.loginWithManualCredential('SESSDATA=only-sess'),
      throwsA(
        isA<PlatformLoginException>()
            .having((error) => error.code, 'code', 'INVALID_CREDENTIAL')
            .having(
              (error) => error.message,
              'message',
              '需要粘贴包含 SESSDATA 和 bili_jct 的完整 Cookie',
            ),
      ),
    );
    await expectLater(
      provider.loginWithManualCredential('bili_jct=only-csrf'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );

    final result = await provider.loginWithManualCredential(
      'Cookie: SESSDATA=sess%2C1; bili_jct=csrf1; DedeUserID=456; DedeUserID__ckMd5=md5',
    );
    final credential = BilibiliCredential.tryParse(result.credential)!;
    expect(credential.sessData, 'sess%2C1');
    expect(credential.biliJct, 'csrf1');
    expect(credential.mid, '456');
    expect(credential.nickname, '粘贴用户');
    expect(credential.isVip, isFalse);
    expect(result.profile.displayName, '粘贴用户');
    expect(provider.acceptsCredential(result.credential), isTrue);

    valid = false;
    await expectLater(
      provider.loginWithManualCredential('SESSDATA=s; bili_jct=j'),
      throwsA(
        isA<PlatformLoginException>()
            .having((error) => error.code, 'code', 'INVALID_CREDENTIAL')
            .having((error) => error.message, 'message', 'Cookie 无效或已过期，请重新获取'),
      ),
    );
  });

  test('B 站账号资料刷新与平台登录控制器保存凭据', () async {
    final provider = BilibiliLoginProvider(
      transport: FakeMusicFeedTransport((request) {
        if (request.url.contains('/x/web-interface/nav')) {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'isLogin': true,
              'mid': 789,
              'uname': '刷新后昵称',
              'face': 'https://i0.hdslb.com/bfs/face/r.jpg',
              'vipStatus': 0,
              'vipType': 0,
            },
          });
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }),
    );
    addTearDown(provider.close);
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [provider],
    );
    addTearDown(controller.dispose);
    await controller.init();

    final credential = const BilibiliCredential(
      sessData: 'sess',
      biliJct: 'csrf',
      mid: '789',
    );
    expect(
      provider.acceptsCredential(
        const BilibiliCredential(sessData: 'sess', biliJct: '').toJsonString(),
      ),
      isFalse,
    );
    expect(
      provider.acceptsCredential(
        const BilibiliCredential(sessData: 's', biliJct: 'j').toJsonString(),
      ),
      isTrue,
    );

    final account = await controller.completeLogin(
      'bilibili',
      PlatformLoginResult(
        credential: credential.toJsonString(),
        profile: const PlatformAccountProfile(id: '789', nickname: '旧昵称'),
      ),
    );
    expect(account.displayName, '旧昵称');
    expect(vault.values['platform_login:bilibili'], contains('旧昵称'));
    expect(vault.values['platform_login:bilibili'], contains('credential'));

    final refreshed = await controller.refreshProfile('bilibili');
    expect(refreshed.displayName, '刷新后昵称');
    final parsed = BilibiliCredential.tryParse(
      controller.credentialFor('bilibili'),
    )!;
    expect(parsed.mid, '789');
    expect(parsed.nickname, '刷新后昵称');

    await controller.logout('bilibili');
    expect(controller.isLoggedIn('bilibili'), isFalse);
    expect(vault.values.containsKey('platform_login:bilibili'), isFalse);
  });
}
