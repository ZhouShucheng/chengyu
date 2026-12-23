import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/youtube/youtube_login_provider.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/youtube/$name').readAsStringSync();

void main() {
  test('YouTube 粘贴 Cookie 登录：校验 SAPISID、最小凭据集与账号资料', () async {
    final transport = FakeMusicFeedTransport((request) {
      final path = Uri.parse(request.url).path;
      if (path == '/youtubei/v1/account/account_menu') {
        expect(request.headers['Cookie'], contains('SAPISID=sapi-value'));
        expect(request.headers['Cookie'], contains('SID=sid-value'));
        expect(request.headers['Cookie'], isNot(contains('EXTRA=ignore')));
        expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
        expect(request.headers['X-Origin'], 'https://www.youtube.com');
        expect(request.headers['X-Goog-AuthUser'], '0');
        return MusicFeedHttpResponse(
          status: 200,
          body: _fixture('account_menu.json'),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = YoutubeLoginProvider(
      transport: transport,
      now: () => DateTime(2026, 12, 23, 12),
    );
    addTearDown(provider.close);
    expect(provider.id, 'youtube');
    expect(provider.name, 'YouTube');
    expect(provider.category, PlatformLoginCategory.music);
    expect(provider, isA<PlatformManualOnlyLoginProvider>());
    expect(provider.manualLoginLabel, '粘贴 Cookie 登录');

    await expectLater(
      provider.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );

    final result = await provider.loginWithManualCredential(
      'cookie: SID=sid-value; HSID=hsid-value; SSID=ssid-value; '
      'APISID=api-value; SAPISID=sapi-value; __Secure-1PSIDTS=ts-value; PREF=hl=zh; EXTRA=ignore',
    );
    expect(result.profile.id, 'UC123');
    expect(result.profile.displayName, '测试频道');
    final credential = YoutubeCredential.tryParse(result.credential)!;
    expect(credential.sapisid, 'sapi-value');
    expect(credential.cookies['SID'], 'sid-value');
    expect(credential.cookies['__Secure-1PSIDTS'], 'ts-value');
    expect(credential.cookies.containsKey('EXTRA'), isFalse);
    expect(credential.channelId, 'UC123');
    expect(credential.nickname, '测试频道');
    expect(credential.avatarUrl, 'https://yt3.ggpht.com/avatar.jpg');
    expect(provider.acceptsCredential(result.credential), isTrue);
    expect(transport.requests.single.method, 'POST');
    expect(
      (jsonDecode(transport.requests.single.body!)
          as Map)['context']['client']['clientName'],
      'WEB',
    );

    await expectLater(
      provider.loginWithManualCredential('SID=no-sapisid; PREF=hl=zh'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.message,
          'message',
          contains('SAPISID'),
        ),
      ),
    );
    expect(provider.acceptsCredential('{"version":1,"cookies":{}}'), isFalse);
  });

  test('YouTube Cookie 无效或过期：账号接口 401 提示重新获取', () async {
    final provider = YoutubeLoginProvider(
      transport: FakeMusicFeedTransport((request) {
        if (Uri.parse(request.url).path ==
            '/youtubei/v1/account/account_menu') {
          return MusicFeedHttpResponse(
            status: 401,
            body: _fixture('error_auth.json'),
          );
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }),
    );
    addTearDown(provider.close);
    await expectLater(
      provider.loginWithManualCredential('SAPISID=bad; SID=sid'),
      throwsA(
        isA<PlatformLoginException>().having(
          (error) => error.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
  });

  test('YouTube 登录控制器：保存 platform_login:youtube、刷新资料与退出登录', () async {
    var calls = 0;
    final vault = MemoryCredentialVault();
    final provider = YoutubeLoginProvider(
      transport: FakeMusicFeedTransport((request) {
        if (Uri.parse(request.url).path ==
            '/youtubei/v1/account/account_menu') {
          calls += 1;
          return MusicFeedHttpResponse(
            status: 200,
            body: _fixture('account_menu.json'),
          );
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }),
    );
    final controller = PlatformLoginController(
      vault: vault,
      providers: [provider],
    );
    addTearDown(controller.dispose);
    await controller.init();
    expect(controller.isLoggedIn('youtube'), isFalse);

    final result = await provider.loginWithManualCredential(
      'SAPISID=sapi-value; SID=sid-value',
    );
    await controller.completeLogin('youtube', result);
    expect(controller.isLoggedIn('youtube'), isTrue);
    expect(controller.account('youtube')?.displayName, '测试频道');
    expect(vault.values['platform_login:youtube'], contains('sapi-value'));
    expect(calls, 1);

    await controller.refreshProfile('youtube');
    expect(calls, 2);
    final refreshed = YoutubeCredential.tryParse(
      controller.credentialFor('youtube'),
    )!;
    expect(refreshed.nickname, '测试频道');
    expect(refreshed.sapisid, 'sapi-value');

    await controller.logout('youtube');
    expect(controller.isLoggedIn('youtube'), isFalse);
    expect(vault.values.containsKey('platform_login:youtube'), isFalse);
  });
}
