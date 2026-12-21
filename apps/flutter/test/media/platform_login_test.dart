import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_feed.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=';
const _qrDataUrl = 'data:image/png;base64,$_pngBase64';

MusicFeedHttpResponse _json(
  Object body, {
  int status = 200,
  List<String> setCookies = const [],
}) => MusicFeedHttpResponse(
  status: status,
  body: jsonEncode(body),
  setCookies: setCookies,
);

void main() {
  test('汽水扫码登录：创建二维码保存临时 Cookie，轮询确认提取 sessionid', () async {
    final expire = DateTime.now().add(const Duration(minutes: 5));
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/passport/web/get_qrcode/')) {
        expect(request.method, 'GET');
        expect(uri.host, 'api.qishui.com');
        expect(uri.queryParameters['aid'], '386088');
        expect(uri.queryParameters['need_logo'], 'false');
        expect(uri.queryParameters['need_short_url'], 'false');
        expect(uri.queryParameters['is_new_login'], '1');
        return _json(
          {
            'message': 'success',
            'data': {
              'token': 'qr-token',
              'qrcode': _qrDataUrl,
              'qrcode_index_url': 'https://bff-pc.qishui.com/ucenter_web/app/sdk-next?token=qr-token',
              'expire_time': expire.millisecondsSinceEpoch ~/ 1000,
              'copywriting': jsonEncode({
                'title': '请使用已登录账号的设备扫码',
                'desc': '为保障账号安全，请使用[color=red]「抖音 APP」[/]扫码验证',
              }),
            },
          },
          setCookies: const [
            'passport_csrf_token=csrf-value; Path=/; Domain=.qishui.com; HttpOnly',
            'passport_csrf_token_default=default-value; Path=/',
          ],
        );
      }
      if (uri.path.endsWith('/passport/web/check_qrconnect/')) {
        expect(request.method, 'POST');
        expect(
          request.headers['Content-Type'],
          'application/x-www-form-urlencoded',
        );
        expect(
          request.headers['Cookie'],
          contains('passport_csrf_token=csrf-value'),
        );
        expect(
          request.headers['Cookie'],
          contains('passport_csrf_token_default=default-value'),
        );
        final form = Uri.splitQueryString(request.body!);
        expect(form['token'], 'qr-token');
        expect(form['is_frontier'], 'true');
        return _json(
          {
            'message': 'success',
            'data': {'status': 'confirmed'},
          },
          setCookies: const [
            'csrf_token=csrf123; Path=/; HttpOnly',
            'sessionid=abc123; Path=/; HttpOnly',
          ],
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = SodaLoginProvider(transport: transport);
    addTearDown(provider.close);

    final qr = await provider.createQrLogin();
    expect(qr.token, 'qr-token');
    expect(qr.title, '请使用已登录账号的设备扫码');
    expect(qr.description, contains('抖音 APP'));
    expect(qr.description, isNot(contains('[color')));
    expect(
      qr.expireAt.millisecondsSinceEpoch,
      greaterThan(DateTime.now().millisecondsSinceEpoch),
    );
    expect(decodePlatformQrImage(qr.imageDataUrl), isNotNull);
    expect(decodePlatformQrImage('not-a-data-url'), isNull);

    final status = await provider.pollQrLogin(qr);
    expect(status.kind, PlatformQrStatusKind.confirmed);
    expect(status.sessionId, 'abc123');
    expect(transport.requests, hasLength(2));
    for (final request in transport.requests) {
      expect(request.url, isNot(contains('sessionid=abc123')));
    }
  });

  test('扫码状态映射：等待 / 已扫码 / 过期 / 取消 / 失败', () async {
    Future<PlatformQrStatus> pollWith(Object data) async {
      final transport = FakeMusicFeedTransport(
        (request) => _json({'message': 'success', 'data': data}),
      );
      final provider = SodaLoginProvider(transport: transport);
      addTearDown(provider.close);
      return provider.pollQrLogin(
        PlatformQrLogin(
          token: 'qr-token',
          imageDataUrl: _qrDataUrl,
          expireAt: DateTime.now().add(const Duration(minutes: 5)),
        ),
      );
    }

    expect(
      (await pollWith({'status': 'new'})).kind,
      PlatformQrStatusKind.waiting,
    );
    expect(
      (await pollWith({'status': 'scanned'})).kind,
      PlatformQrStatusKind.scanned,
    );
    expect(
      (await pollWith({'status': 'expired'})).kind,
      PlatformQrStatusKind.expired,
    );
    expect(
      (await pollWith({'status': 'cancelled'})).kind,
      PlatformQrStatusKind.cancelled,
    );
    final failed = await pollWith({'status': 'unknown', 'error_code': 10086});
    expect(failed.kind, PlatformQrStatusKind.failed);
    expect(failed.message, isNotEmpty);

    final missingSession = FakeMusicFeedTransport(
      (request) => _json({
        'data': {'status': 'confirmed'},
      }),
    );
    final missingProvider = SodaLoginProvider(transport: missingSession);
    addTearDown(missingProvider.close);
    await expectLater(
      missingProvider.pollQrLogin(
        PlatformQrLogin(
          token: 'qr-token',
          imageDataUrl: _qrDataUrl,
          expireAt: DateTime.now().add(const Duration(minutes: 5)),
        ),
      ),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'BAD_RESPONSE',
        ),
      ),
    );
  });

  test('读取账号资料携带 sessionid Cookie，失效与非法 session 被拒绝', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/luna/pc/me')) {
        expect(request.headers['Cookie'], 'sessionid=abc123;');
        return _json({
          'my_info': {'id': 'u1', 'nickname': '测试用户', 'is_vip': true},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = SodaLoginProvider(transport: transport);
    addTearDown(provider.close);
    final profile = await provider.fetchProfile('abc123');
    expect(profile.id, 'u1');
    expect(profile.nickname, '测试用户');
    expect(profile.displayName, '测试用户');
    expect(profile.isVip, isTrue);

    await expectLater(
      provider.fetchProfile('abc; foo=bar'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_SESSION',
        ),
      ),
    );
    expect(transport.requests, hasLength(1));

    final expired = SodaLoginProvider(
      transport: FakeMusicFeedTransport((_) => _json({'status_code': 1000016})),
    );
    addTearDown(expired.close);
    await expectLater(
      expired.fetchProfile('abc123'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
  });

  test('平台登录控制器：登录保存保险库、重新读取、刷新资料、退出与 cookies 隔离', () async {
    var nickname = '测试用户';
    final transport = FakeMusicFeedTransport((request) {
      if (Uri.parse(request.url).path.endsWith('/luna/pc/me')) {
        return _json({
          'my_info': {'id': 'u1', 'nickname': nickname, 'is_vip': false},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    await controller.init();
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(controller.sessionFor('soda'), isEmpty);

    final account = await controller.completeLogin('soda', 'abc123');
    expect(account.nickname, '测试用户');
    expect(controller.isLoggedIn('soda'), isTrue);
    expect(controller.sessionFor('soda'), 'abc123');
    expect(vault.values['platform_login:soda'], contains('abc123'));
    expect(vault.values['platform_login:soda'], contains('测试用户'));

    // 平台登录凭据不混入解析 Cookie 映射。
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: vault,
    );
    await store.init();
    addTearDown(store.dispose);
    expect(store.settings.cookies.containsKey('platform_login:soda'), isFalse);
    expect(store.settings.cookies, isEmpty);

    // 重新创建控制器可从保险库恢复账号。
    final reloaded = PlatformLoginController(
      vault: vault,
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(reloaded.dispose);
    await reloaded.init();
    expect(reloaded.account('soda')?.nickname, '测试用户');
    expect(reloaded.sessionFor('soda'), 'abc123');

    nickname = '新昵称';
    final refreshed = await controller.refreshProfile('soda');
    expect(refreshed.nickname, '新昵称');
    expect(vault.values['platform_login:soda'], contains('新昵称'));

    await controller.logout('soda');
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);
  });

  test('不支持安全存储的平台拒绝保存登录态', () async {
    final transport = FakeMusicFeedTransport(
      (_) => _json({
        'my_info': {'id': 'u1', 'nickname': '测试用户'},
      }),
    );
    final controller = PlatformLoginController(
      vault: const UnsupportedCredentialVault(),
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(controller.dispose);
    expect(controller.vaultSupported, isFalse);
    await expectLater(
      controller.completeLogin('soda', 'abc123'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );
  });
}
