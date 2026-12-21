import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_car_crypto.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_feed.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=';
const _carDeviceId = '1234567890123456789';
final _now = DateTime(2026, 12, 21, 12);

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

MusicFeedHttpResponse _qrResponse(String token) => _json({
  'message': 'success',
  'data': {'error_code': 0, 'token': token, 'qrcode': _pngBase64},
});

MusicFeedHttpResponse _checkResponse(Map<String, dynamic> data) => _json({
  'message': 'success',
  'data': {'error_code': 0, ...data},
});

Map<String, dynamic> _credentialJson({
  required String guardKey,
  required String guardCert,
  required String guardTsSign,
  required String ticket,
  required String accessCode,
  String openId = 'open-1',
  String userId = '123456',
  String deviceId = _carDeviceId,
  required int expiresAt,
}) => {
  'version': 1,
  'deviceId': deviceId,
  'ticket': ticket,
  'guardKey': guardKey,
  'guardCert': guardCert,
  'guardTsSign': guardTsSign,
  'accessCode': accessCode,
  'openId': openId,
  'userId': userId,
  'expiresAt': expiresAt,
};

MemorySodaIdentityStore _identityStore() => MemorySodaIdentityStore(
  const SodaAnonymousIdentity(
    deviceId: '1000000000000001',
    installId: '1000000000000002',
    fp: '1000000000000001',
    carDeviceId: _carDeviceId,
  ),
);

void main() {
  test('车机 OAuth 创建二维码：请求开放平台参数，二维码为 PNG data URL', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      expect(request.method, 'GET');
      expect(uri.host, 'open.douyin.com');
      expect(uri.path, '/oauth/get_qrcode/');
      final query = uri.queryParameters;
      expect(query['aid'], '1128');
      expect(query['client_key'], 'aw4bbxfujo741d09');
      expect(query['signature'], 'cf9024ea72d9c71813238b13ea107a3d');
      expect(
        query['app_identity'],
        crypto.md5.convert(utf8.encode('com.luna.music.car')).toString(),
      );
      expect(query['scope'], contains('luna.openapi.platform.me_tab'));
      expect(query['jump_type'], 'native');
      expect(query['device_platform'], 'android');
      expect(jsonDecode(query['customize_params']!) as Map<String, dynamic>, {
        'source': 'pc_auth',
        'not_skip_confirm': 'true',
      });
      expect(request.headers['User-Agent'], 'LunaOpenSDK/1.0.10');
      return _qrResponse('qr-token');
    });
    final provider = SodaLoginProvider(
      transport: transport,
      identityStore: _identityStore(),
      now: () => _now,
    );
    addTearDown(provider.close);

    final qr = await provider.createQrLogin();
    expect(qr.token, 'qr-token');
    expect(qr.title, '抖音扫码登录');
    expect(qr.description, contains('抖音 App'));
    expect(qr.description, contains('截图'));
    expect(qr.expireAt, _now.add(const Duration(minutes: 5)));
    expect(decodePlatformQrImage(qr.imageDataUrl), isNotNull);
    expect(decodePlatformQrImage('not-a-data-url'), isNull);
    expect(transport.requests, hasLength(1));
  });

  test('扫码状态映射：等待 / 已扫码 / 过期 / 取消 / 失败', () async {
    Future<PlatformQrStatus> pollWith(Map<String, dynamic> data) async {
      final transport = FakeMusicFeedTransport((request) {
        final uri = Uri.parse(request.url);
        expect(uri.host, 'open.douyin.com');
        expect(uri.path, '/oauth/check_qrcode/');
        expect(uri.queryParameters['token'], 'qr-token');
        expect(
          uri.queryParameters['timestamp'],
          '${_now.millisecondsSinceEpoch}',
        );
        return _checkResponse(data);
      });
      final provider = SodaLoginProvider(
        transport: transport,
        identityStore: _identityStore(),
        now: () => _now,
      );
      addTearDown(provider.close);
      return provider.pollQrLogin(
        PlatformQrLogin(
          token: 'qr-token',
          imageDataUrl: 'data:image/png;base64,$_pngBase64',
          expireAt: _now.add(const Duration(minutes: 5)),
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
    final refused = await pollWith({'status': 'refused'});
    expect(refused.kind, PlatformQrStatusKind.failed);
    expect(refused.message, '已取消扫码登录');
    final unknown = await pollWith({'status': 'unknown'});
    expect(unknown.kind, PlatformQrStatusKind.failed);
    expect(unknown.message, isNotEmpty);

    final missingCode = SodaLoginProvider(
      transport: FakeMusicFeedTransport(
        (_) => _checkResponse({'status': 'confirmed'}),
      ),
      identityStore: _identityStore(),
      now: () => _now,
    );
    addTearDown(missingCode.close);
    await expectLater(
      missingCode.pollQrLogin(
        PlatformQrLogin(
          token: 'qr-token',
          imageDataUrl: 'data:image/png;base64,$_pngBase64',
          expireAt: _now.add(const Duration(minutes: 5)),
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

  test('扫码确认完成换票与资料读取：CSR 换票、guard 签名、凭据字段与账号资料', () async {
    final guardProbe = generateSodaCarGuard(random: Random(99));
    expect(
      parseSodaCarPrivateKey(guardProbe.privateKeyB64),
      guardProbe.privateKeyD,
    );
    final expiresAt = _now.add(const Duration(hours: 6)).millisecondsSinceEpoch;
    final expiresSeconds = expiresAt ~/ 1000;
    const certPem =
        '-----BEGIN CERTIFICATE-----\nCERTDATA\n-----END CERTIFICATE-----\n';
    String? capturedCsr;
    String? capturedGuardData;
    String? capturedCertHeader;
    Map<String, dynamic>? capturedMeBody;

    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/oauth/get_qrcode/') return _qrResponse('qr-token');
      if (uri.path == '/oauth/check_qrcode/') {
        return _checkResponse({'status': 'confirmed', 'code': 'auth-code-1'});
      }
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/access/code/get/') {
        expect(uri.queryParameters['auth_code'], 'auth-code-1');
        expect(uri.queryParameters['aid'], '765213');
        expect(uri.queryParameters['device_id'], _carDeviceId);
        expect(uri.queryParameters['did'], _carDeviceId);
        expect(uri.queryParameters['iid'], _carDeviceId);
        expect(uri.queryParameters['vehicle_id'], 'qishui-$_carDeviceId');
        expect(uri.queryParameters['app_name'], 'byte_autoservice_lite');
        expect(uri.queryParameters['channel'], 'bydSong');
        expect(
          uri.queryParameters['_timestamp'],
          '${_now.millisecondsSinceEpoch ~/ 1000}',
        );
        expect(uri.queryParameters.containsKey('_nonce'), isTrue);
        return _json({
          'err_no': 0,
          'data': {
            'access_code': 'access-1',
            'open_id': 'open-1',
            'expires_time': expiresSeconds,
          },
        });
      }
      if (uri.host == 'open-client.douyin.com' &&
          uri.path == '/passport/open/get_access_ticket/') {
        expect(request.method, 'POST');
        expect(uri.queryParameters['aid'], '1128');
        expect(uri.queryParameters['client_key'], 'aw4bbxfujo741d09');
        expect(request.headers['bd-ticket-guard-version'], '1');
        capturedCsr = request.headers['bd-ticket-guard-client-csr'];
        expect(capturedCsr, isNotNull);
        expect(
          request.headers.containsKey('bd-ticket-guard-client-cert'),
          isFalse,
        );
        final form = Uri.splitQueryString(request.body!);
        expect(form['access_code'], 'access-1');
        expect(form['open_id'], 'open-1');
        final serverData = base64.encode(
          utf8.encode(
            jsonEncode({
              'ticket': 'ticket-1',
              'ts_sign': 'ts-sign-1',
              'client_cert': certPem,
            }),
          ),
        );
        return MusicFeedHttpResponse(
          status: 200,
          body: '{}',
          headers: {'bd-ticket-guard-server-data': serverData},
        );
      }
      if (uri.host == 'open.douyin.com' &&
          uri.path == '/api/luna/v1/platform/me/info/') {
        expect(request.method, 'POST');
        expect(uri.queryParameters['device_id'], _carDeviceId);
        expect(request.headers['access-token'], 'ticket-1');
        expect(request.headers['bd-ticket-guard-version'], '1');
        expect(
          request.headers['bd-ticket-guard-client-cert'],
          base64.encode(utf8.encode(certPem)),
        );
        capturedGuardData = request.headers['bd-ticket-guard-client-data'];
        capturedCertHeader = request.headers['bd-ticket-guard-client-cert'];
        capturedMeBody = jsonDecode(request.body!) as Map<String, dynamic>;
        return _json({
          'err_no': 0,
          'data': {
            'my_info': {
              'id': 123456,
              'nickname': '车机用户',
              'is_vip': true,
              'vip_stage': 'vip',
            },
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = SodaLoginProvider(
      transport: transport,
      identityStore: _identityStore(),
      now: () => _now,
      random: Random(7),
    );
    addTearDown(provider.close);

    final qr = await provider.createQrLogin();
    final status = await provider.pollQrLogin(qr);
    expect(status.kind, PlatformQrStatusKind.confirmed);
    final result = status.result!;
    expect(result.profile.id, '123456');
    expect(result.profile.nickname, '车机用户');
    expect(result.profile.isVip, isTrue);
    expect(result.profile.vipStage, 'vip');
    expect(result.profile.displayName, '车机用户');
    expect(capturedMeBody!['common_params'], isEmpty);

    final credential = jsonDecode(result.credential) as Map<String, dynamic>;
    expect(credential['version'], 1);
    expect(credential['deviceId'], _carDeviceId);
    expect(credential['ticket'], 'ticket-1');
    expect(credential['guardTsSign'], 'ts-sign-1');
    expect(credential['guardCert'], base64.encode(utf8.encode(certPem)));
    expect(credential['accessCode'], 'access-1');
    expect(credential['openId'], 'open-1');
    expect(credential['userId'], '123456');
    expect(credential['expiresAt'], expiresAt);
    expect(parseSodaCarPrivateKey(credential['guardKey'] as String), isNotNull);
    expect(capturedCertHeader, credential['guardCert']);
    expect(provider.acceptsCredential(result.credential), isTrue);
    expect(provider.acceptsCredential('sessionid=old-cookie'), isFalse);

    // 校验 guard 请求头签名与 CSR 中的公钥匹配。
    final guardData = jsonDecode(
      utf8.decode(base64Decode(capturedGuardData!)),
    ) as Map<String, dynamic>;
    expect(guardData['ts_sign'], 'ts-sign-1');
    expect(guardData['req_content'], 'ticket,path,timestamp');
    final timestamp = guardData['timestamp'] as int;
    expect(timestamp, _now.millisecondsSinceEpoch ~/ 1000);
    final (pubX, pubY) = _publicKeyFromCsr(capturedCsr!);
    final content =
        'ticket=ticket-1&path=/api/luna/v1/platform/me/info/&timestamp=$timestamp';
    expect(
      verifySodaCarSignature(
        utf8.encode(content),
        base64Decode(guardData['req_sign'] as String),
        pubX,
        pubY,
      ),
      isTrue,
    );
    expect(transport.requests, hasLength(5));
  });

  test('读取账号资料携带 ticket-guard 头，临近过期自动刷新换票', () async {
    final guard = generateSodaCarGuard(random: Random(5));
    final now = _now;
    final soon = now.add(const Duration(minutes: 30)).millisecondsSinceEpoch;
    final renewed = now.add(const Duration(hours: 6)).millisecondsSinceEpoch;
    const oldCert = 'old-cert-b64';
    const newCertPem =
        '-----BEGIN CERTIFICATE-----\nNEWCERT\n-----END CERTIFICATE-----\n';
    final credential = jsonEncode(
      _credentialJson(
        guardKey: guard.privateKeyB64,
        guardCert: oldCert,
        guardTsSign: 'ts-sign-old',
        ticket: 'ticket-old',
        accessCode: 'access-old',
        expiresAt: soon,
      ),
    );
    var ticketExchanged = false;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/access/code/refresh/') {
        expect(request.method, 'GET');
        expect(uri.queryParameters['access_code'], 'access-old');
        expect(uri.queryParameters['device_id'], _carDeviceId);
        return _json({
          'err_no': 0,
          'data': {
            'access_code': 'access-new',
            'open_id': 'open-1',
            'expires_time': renewed ~/ 1000,
          },
        });
      }
      if (uri.host == 'open-client.douyin.com' &&
          uri.path == '/passport/open/get_access_ticket/') {
        ticketExchanged = true;
        expect(request.headers['bd-ticket-guard-version'], '1');
        expect(request.headers['bd-ticket-guard-client-cert'], oldCert);
        expect(
          request.headers.containsKey('bd-ticket-guard-client-csr'),
          isFalse,
        );
        final form = Uri.splitQueryString(request.body!);
        expect(form['access_code'], 'access-new');
        expect(form['open_id'], 'open-1');
        final serverData = base64.encode(
          utf8.encode(
            jsonEncode({
              'ticket': 'ticket-new',
              'ts_sign': 'ts-sign-new',
              'client_cert': newCertPem,
            }),
          ),
        );
        return MusicFeedHttpResponse(
          status: 200,
          body: '{}',
          headers: {'bd-ticket-guard-server-data': serverData},
        );
      }
      if (uri.host == 'open.douyin.com' &&
          uri.path == '/api/luna/v1/platform/me/info/') {
        expect(request.headers['access-token'], 'ticket-new');
        expect(
          request.headers['bd-ticket-guard-client-cert'],
          base64.encode(utf8.encode(newCertPem)),
        );
        final guardData = jsonDecode(
          utf8.decode(
            base64Decode(request.headers['bd-ticket-guard-client-data']!),
          ),
        ) as Map<String, dynamic>;
        expect(guardData['ts_sign'], 'ts-sign-new');
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        expect(
          (body['common_params'] as Map<String, dynamic>)['user_id'],
          '123456',
        );
        return _json({
          'err_no': 0,
          'data': {
            'my_info': {'id': '123456', 'nickname': '刷新用户', 'is_vip': false},
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = SodaLoginProvider(
      transport: transport,
      identityStore: _identityStore(),
      now: () => now,
      random: Random(11),
    );
    addTearDown(provider.close);

    final result = await provider.fetchProfile(credential);
    expect(ticketExchanged, isTrue);
    expect(result.profile.id, '123456');
    expect(result.profile.nickname, '刷新用户');
    final updated = jsonDecode(result.credential) as Map<String, dynamic>;
    expect(updated['ticket'], 'ticket-new');
    expect(updated['guardTsSign'], 'ts-sign-new');
    expect(updated['guardCert'], base64.encode(utf8.encode(newCertPem)));
    expect(updated['accessCode'], 'access-new');
    expect(updated['expiresAt'], renewed);
    expect(updated['userId'], '123456');
    expect(updated['guardKey'], guard.privateKeyB64);
  });

  test('登录错误映射：二维码失败、HTTP 异常、网络异常与登录失效', () async {
    final qrError = SodaLoginProvider(
      transport: FakeMusicFeedTransport(
        (_) => _json({
          'message': 'error',
          'data': {'error_code': 1001, 'description': '参数错误'},
        }),
      ),
    );
    addTearDown(qrError.close);
    await expectLater(
      qrError.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>()
            .having((error) => error.code, 'code', 'UPSTREAM')
            .having((error) => error.message, 'message', '参数错误'),
      ),
    );

    final serverError = SodaLoginProvider(
      transport: FakeMusicFeedTransport(
        (_) => const MusicFeedHttpResponse(status: 500, body: '{}'),
      ),
    );
    addTearDown(serverError.close);
    await expectLater(
      serverError.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'UPSTREAM',
        ),
      ),
    );

    final networkError = SodaLoginProvider(
      transport: FakeMusicFeedTransport((_) {
        throw const MusicFeedException('NETWORK', 'offline');
      }),
    );
    addTearDown(networkError.close);
    await expectLater(
      networkError.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'NETWORK',
        ),
      ),
    );

    final guard = generateSodaCarGuard(random: Random(13));
    final credential = jsonEncode(
      _credentialJson(
        guardKey: guard.privateKeyB64,
        guardCert: 'cert',
        guardTsSign: 'ts',
        ticket: 'ticket',
        accessCode: 'access',
        expiresAt: _now.add(const Duration(hours: 6)).millisecondsSinceEpoch,
      ),
    );
    final expiredProvider = SodaLoginProvider(
      transport: FakeMusicFeedTransport(
        (_) => const MusicFeedHttpResponse(status: 401, body: '{}'),
      ),
      now: () => _now,
    );
    addTearDown(expiredProvider.close);
    await expectLater(
      expiredProvider.fetchProfile(credential),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    await expectLater(
      expiredProvider.fetchProfile('not-a-car-credential'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );

    final platformAuthError = SodaLoginProvider(
      transport: FakeMusicFeedTransport(
        (_) => _json({'err_no': 28001003, 'data': <String, dynamic>{}}),
      ),
      now: () => _now,
    );
    addTearDown(platformAuthError.close);
    await expectLater(
      platformAuthError.fetchProfile(credential),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
  });

  test('平台登录控制器：保存保险库、重新读取、刷新资料、退出与旧凭据清理', () async {
    final guard = generateSodaCarGuard(random: Random(17));
    final credential = jsonEncode(
      _credentialJson(
        guardKey: guard.privateKeyB64,
        guardCert: 'cert',
        guardTsSign: 'ts',
        ticket: 'ticket',
        accessCode: 'access',
        expiresAt: _now.add(const Duration(hours: 6)).millisecondsSinceEpoch,
      ),
    );
    var nickname = '测试用户';
    final transport = FakeMusicFeedTransport((request) {
      if (Uri.parse(request.url).path == '/api/luna/v1/platform/me/info/') {
        return _json({
          'err_no': 0,
          'data': {
            'my_info': {'id': 'u1', 'nickname': nickname, 'is_vip': false},
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(
          transport: transport,
          identityStore: _identityStore(),
          now: () => _now,
        ),
      ],
    );
    addTearDown(controller.dispose);
    await controller.init();
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(controller.credentialFor('soda'), isEmpty);

    final account = await controller.completeLogin(
      'soda',
      PlatformLoginResult(
        credential: credential,
        profile: const PlatformAccountProfile(
          id: 'u1',
          nickname: '测试用户',
          isVip: true,
          vipStage: 'vip',
        ),
      ),
    );
    expect(account.nickname, '测试用户');
    expect(account.isVip, isTrue);
    expect(controller.isLoggedIn('soda'), isTrue);
    expect(controller.credentialFor('soda'), credential);
    expect(vault.values['platform_login:soda'], contains('测试用户'));
    expect(vault.values['platform_login:soda'], isNot(contains('sessionid')));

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
      providers: [
        SodaLoginProvider(
          transport: transport,
          identityStore: _identityStore(),
          now: () => _now,
        ),
      ],
    );
    addTearDown(reloaded.dispose);
    await reloaded.init();
    expect(reloaded.account('soda')?.nickname, '测试用户');
    expect(reloaded.credentialFor('soda'), credential);

    nickname = '新昵称';
    final refreshed = await controller.refreshProfile('soda');
    expect(refreshed.nickname, '新昵称');
    expect(vault.values['platform_login:soda'], contains('新昵称'));

    await controller.logout('soda');
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);

    // 旧版手动导入的 Cookie 记录在初始化时清理，不再显示为已登录。
    final legacyVault = MemoryCredentialVault();
    legacyVault.values['platform_login:soda'] = jsonEncode({
      'credential': 'sessionid=old-cookie',
      'nickname': '旧用户',
      'accountId': 'u-old',
    });
    final legacyController = PlatformLoginController(
      vault: legacyVault,
      providers: [
        SodaLoginProvider(
          transport: transport,
          identityStore: _identityStore(),
          now: () => _now,
        ),
      ],
    );
    addTearDown(legacyController.dispose);
    await legacyController.init();
    expect(legacyController.isLoggedIn('soda'), isFalse);
    expect(legacyVault.values.containsKey('platform_login:soda'), isFalse);
  });

  test('账号失效时刷新资料自动退出登录；不支持安全存储的平台拒绝保存', () async {
    final guard = generateSodaCarGuard(random: Random(19));
    final credential = jsonEncode(
      _credentialJson(
        guardKey: guard.privateKeyB64,
        guardCert: 'cert',
        guardTsSign: 'ts',
        ticket: 'ticket',
        accessCode: 'access',
        expiresAt: _now.add(const Duration(hours: 6)).millisecondsSinceEpoch,
      ),
    );
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 401, body: '{}'),
          ),
          identityStore: _identityStore(),
          now: () => _now,
        ),
      ],
    );
    addTearDown(controller.dispose);
    await controller.completeLogin(
      'soda',
      PlatformLoginResult(
        credential: credential,
        profile: const PlatformAccountProfile(id: 'u1', nickname: '测试用户'),
      ),
    );
    await expectLater(
      controller.refreshProfile('soda'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);

    final unsupported = PlatformLoginController(
      vault: const UnsupportedCredentialVault(),
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
          identityStore: _identityStore(),
          now: () => _now,
        ),
      ],
    );
    addTearDown(unsupported.dispose);
    expect(unsupported.vaultSupported, isFalse);
    await expectLater(
      unsupported.completeLogin(
        'soda',
        PlatformLoginResult(
          credential: credential,
          profile: const PlatformAccountProfile(id: 'u1', nickname: '测试用户'),
        ),
      ),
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

(BigInt, BigInt) _publicKeyFromCsr(String csrB64) {
  final pem = utf8.decode(base64Decode(csrB64));
  final body = pem
      .split('\n')
      .where((line) => line.isNotEmpty && !line.startsWith('-----'))
      .join();
  final der = base64Decode(body);
  for (var i = 0; i + 4 + 64 <= der.length; i += 1) {
    if (der[i] == 0x03 &&
        der[i + 1] == 0x42 &&
        der[i + 2] == 0x00 &&
        der[i + 3] == 0x04) {
      final x = _bytesToBigInt(der.sublist(i + 4, i + 36));
      final y = _bytesToBigInt(der.sublist(i + 36, i + 68));
      return (x, y);
    }
  }
  throw StateError('public key not found in CSR');
}

BigInt _bytesToBigInt(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}
