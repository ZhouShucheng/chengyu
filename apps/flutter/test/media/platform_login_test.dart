import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_feed.dart';

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

void main() {
  test('Cookie 规范化：完整 Cookie、Cookie 前缀、raw sessionid 与非法输入', () {
    expect(normalizeCookieCredential('abc123'), 'sessionid=abc123');
    expect(normalizeCookieCredential('sessionid=abc123'), 'sessionid=abc123');
    expect(
      normalizeCookieCredential('Cookie: sessionid=abc123; sid_guard=guard'),
      'sessionid=abc123; sid_guard=guard',
    );
    expect(
      normalizeCookieCredential('sessionid=abc123\nsid_guard=guard'),
      'sessionid=abc123; sid_guard=guard',
    );
    expect(
      normalizeCookieCredential('sessionid="abc123"; sid_guard=guard'),
      'sessionid=abc123; sid_guard=guard',
    );
    expect(
      () => normalizeCookieCredential(''),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
    expect(
      () => normalizeCookieCredential('sid_guard=guard'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.message,
          'message',
          contains('缺少 sessionid'),
        ),
      ),
    );
    expect(
      () => normalizeCookieCredential('sessionid=abc; bad'),
      throwsA(isA<PlatformLoginException>()),
    );
    expect(
      () => normalizeCookieCredential('sessionid=abc\x01'),
      throwsA(isA<PlatformLoginException>()),
    );
    expect(
      () => normalizeCookieCredential('sessionid=abc def'),
      throwsA(isA<PlatformLoginException>()),
    );
  });

  test('汽水手动导入：解析 Cookie，调用资料接口校验并返回规范化凭据', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/luna/pc/me')) {
        expect(request.method, 'GET');
        expect(uri.host, 'api.qishui.com');
        expect(uri.queryParameters['aid'], '386088');
        expect(
          request.headers['Cookie'],
          'sessionid=abc123; sid_guard=guard; sessionid_ss=ss;',
        );
        return _json({
          'my_info': {
            'id': 'u1',
            'nickname': '测试用户',
            'is_vip': true,
            'vip_stage': 'vip',
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = SodaLoginProvider(transport: transport);
    addTearDown(provider.close);

    final imported = await provider.importCredential(
      'Cookie: sessionid=abc123; sid_guard=guard; sessionid_ss=ss',
    );
    expect(
      imported.credential,
      'sessionid=abc123; sid_guard=guard; sessionid_ss=ss',
    );
    expect(imported.profile.id, 'u1');
    expect(imported.profile.nickname, '测试用户');
    expect(imported.profile.displayName, '测试用户');
    expect(imported.profile.isVip, isTrue);
    expect(imported.profile.vipStage, 'vip');
    expect(transport.requests, hasLength(1));
  });

  test('资料读取：失效状态、HTTP 401/403 与网络异常', () async {
    Future<PlatformAccountProfile> fetchWith(
      MusicFeedHttpResponse response,
    ) async {
      final provider = SodaLoginProvider(
        transport: FakeMusicFeedTransport((_) => response),
      );
      addTearDown(provider.close);
      return provider.fetchProfile('sessionid=abc123');
    }

    await expectLater(
      fetchWith(_json({'status_code': 1000016})),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    await expectLater(
      fetchWith(const MusicFeedHttpResponse(status: 401, body: '{}')),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    await expectLater(
      fetchWith(const MusicFeedHttpResponse(status: 403, body: '{}')),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    final network = SodaLoginProvider(
      transport: FakeMusicFeedTransport((_) => throw Exception('offline')),
    );
    addTearDown(network.close);
    await expectLater(
      network.fetchProfile('sessionid=abc123'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'NETWORK',
        ),
      ),
    );
  });

  test('平台登录控制器：手动导入保存保险库、恢复、刷新、退出与 cookies 隔离', () async {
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
    expect(controller.credentialFor('soda'), isEmpty);

    final account = await controller.importCredential(
      'soda',
      'sessionid=abc123; sid_guard=guard',
    );
    expect(account.nickname, '测试用户');
    expect(controller.isLoggedIn('soda'), isTrue);
    expect(
      controller.credentialFor('soda'),
      'sessionid=abc123; sid_guard=guard',
    );
    expect(vault.values['platform_login:soda'], contains('sessionid=abc123'));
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
    expect(reloaded.credentialFor('soda'), 'sessionid=abc123; sid_guard=guard');

    nickname = '新昵称';
    final refreshed = await controller.refreshProfile('soda');
    expect(refreshed.nickname, '新昵称');
    expect(vault.values['platform_login:soda'], contains('新昵称'));

    await controller.logout('soda');
    expect(controller.isLoggedIn('soda'), isFalse);
    expect(vault.values.containsKey('platform_login:soda'), isFalse);
  });

  test('旧版裸 sessionid 记录可恢复为 Cookie 凭据', () async {
    final vault = MemoryCredentialVault();
    vault.values['platform_login:soda'] = jsonEncode({
      'sessionId': 'legacy-token',
      'nickname': '旧用户',
      'accountId': 'u1',
    });
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(transport: FakeMusicFeedTransport((_) => _json({}))),
      ],
    );
    addTearDown(controller.dispose);
    await controller.init();
    expect(controller.credentialFor('soda'), 'sessionid=legacy-token');
    expect(controller.account('soda')?.nickname, '旧用户');
  });

  test('导入失败不会保存登录态，不支持安全存储的平台拒绝导入', () async {
    final vault = MemoryCredentialVault();
    final expiredController = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => _json({'status_code': 1000016}),
          ),
        ),
      ],
    );
    addTearDown(expiredController.dispose);
    await expectLater(
      expiredController.importCredential('soda', 'sessionid=abc'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    expect(expiredController.isLoggedIn('soda'), isFalse);
    expect(vault.values, isEmpty);

    final transport = FakeMusicFeedTransport(
      (_) => _json({
        'my_info': {'id': 'u1', 'nickname': '测试用户'},
      }),
    );
    final unsupported = PlatformLoginController(
      vault: const UnsupportedCredentialVault(),
      providers: [SodaLoginProvider(transport: transport)],
    );
    addTearDown(unsupported.dispose);
    expect(unsupported.vaultSupported, isFalse);
    await expectLater(
      unsupported.importCredential('soda', 'sessionid=abc'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );
    expect(transport.requests, isEmpty);
  });
}
