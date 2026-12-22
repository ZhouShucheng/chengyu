import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_crypto.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/qq/qq_login_provider.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';

import '../../support/fake_music_feed.dart';

final _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=',
);

MusicFeedHttpResponse _profileResponse() => MusicFeedHttpResponse(
  status: 200,
  body: jsonEncode({
    'code': 0,
    'data': {
      'creator': {
        'nick': 'QQ 测试用户',
        'headpic': 'https://y.gtimg.cn/avatar.jpg',
        'isVip': 1,
      },
    },
  }),
);

MusicFeedHttpResponse _xloginResponse() => MusicFeedHttpResponse(
  status: 200,
  body: '<html>ptui_version:encodeURIComponent("26111016")</html>',
  setCookies: const [
    'pt_login_sig=test-login-sig; Path=/; Domain=ptlogin2.qq.com',
    'pt_local_token=local-token; Path=/; Domain=ptlogin2.qq.com',
    'pt_user_id=ui-only; Path=/; Domain=ui.ptlogin2.qq.com',
  ],
);

MusicFeedHttpResponse _qrShowResponse() => MusicFeedHttpResponse(
  status: 200,
  body: '',
  bodyBytes: _pngBytes,
  setCookies: const ['qrsig=test-qrsig; Path=/; Domain=ptlogin2.qq.com'],
);

void main() {
  test('QQ 登录：xui 官方通道取码 -> 扫码确认 -> 换票 -> 资料，凭据只保存本机保险库', () async {
    var polls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/cgi-bin/xlogin') {
        expect(uri.queryParameters['appid'], '716027609');
        expect(uri.queryParameters['daid'], '383');
        expect(uri.queryParameters['pt_3rd_aid'], '100497308');
        expect(uri.queryParameters['style'], '33');
        return _xloginResponse();
      }
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/ssl/ptqrshow') {
        expect(uri.queryParameters['appid'], '716027609');
        expect(uri.queryParameters['daid'], '383');
        expect(uri.queryParameters['pt_3rd_aid'], '100497308');
        expect(
          uri.queryParameters['u1'],
          'https://graph.qq.com/oauth2.0/login_jump',
        );
        expect(request.headers['Referer'], contains('/cgi-bin/xlogin?'));
        expect(
          request.headers['Cookie'],
          contains('pt_login_sig=test-login-sig'),
        );
        expect(
          request.headers['Cookie'],
          contains('pt_local_token=local-token'),
        );
        expect(request.headers['Cookie'], isNot(contains('pt_user_id')));
        return _qrShowResponse();
      }
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/ssl/ptqrlogin') {
        polls += 1;
        expect(uri.queryParameters['ptqrtoken'], '${qqHash33('test-qrsig')}');
        expect(uri.queryParameters['login_sig'], 'test-login-sig');
        expect(uri.queryParameters['pt_uistyle'], '40');
        expect(uri.queryParameters['js_ver'], '26111016');
        expect(uri.queryParameters['aid'], '716027609');
        expect(uri.queryParameters['daid'], '383');
        expect(uri.queryParameters['pt_3rd_aid'], '100497308');
        expect(
          uri.queryParameters['u1'],
          'https://graph.qq.com/oauth2.0/login_jump',
        );
        expect(request.headers['Cookie'], contains('qrsig=test-qrsig'));
        expect(
          request.headers['Cookie'],
          contains('pt_login_sig=test-login-sig'),
        );
        if (polls == 1) {
          return const MusicFeedHttpResponse(
            status: 200,
            body: "ptuiCB('66','0','','0','二维码未失效。','')",
          );
        }
        if (polls == 2) {
          return const MusicFeedHttpResponse(
            status: 200,
            body: "ptuiCB('67','0','','0','二维码认证中。','')",
          );
        }
        return const MusicFeedHttpResponse(
          status: 200,
          body: "ptuiCB('0','0','https://ssl.ptlogin2.graph.qq.com/check_sig?uin=10001&service=ptqrlogin&nodirect=0&ptsigx=sig-1&s_url=https%3A%2F%2Fgraph.qq.com%2Foauth2.0%2Flogin_jump&ptlang=2052&ptredirect=100&aid=716027609&daid=383&j_later=0&low_login_hour=0&regmaster=0&pt_login_type=3&pt_aid=0&pt_aaid=16&pt_light=0&pt_3rd_aid=100497308','0','登录成功！','')",
        );
      }
      if (uri.host == 'ssl.ptlogin2.graph.qq.com' && uri.path == '/check_sig') {
        expect(uri.queryParameters['uin'], '10001');
        expect(uri.queryParameters['ptsigx'], 'sig-1');
        expect(
          uri.queryParameters['s_url'],
          'https://graph.qq.com/oauth2.0/login_jump',
        );
        expect(request.followRedirects, isFalse);
        return const MusicFeedHttpResponse(
          status: 302,
          body: '',
          headers: {'location': 'https://graph.qq.com/oauth2.0/login_jump'},
          setCookies: [
            'p_uin=10001; Path=/; Domain=graph.qq.com',
            'p_skey=pskey-1; Path=/; Domain=graph.qq.com',
            'pt_oauth_token=oauth-token-1; Path=/; Domain=graph.qq.com',
            'p_uin=; Path=/; Domain=graph.qq.com; Max-Age=0',
            'p_skey=; Path=/; Domain=graph.qq.com; Max-Age=0',
          ],
        );
      }
      if (uri.host == 'graph.qq.com' && uri.path == '/oauth2.0/login_jump') {
        expect(request.method, 'GET');
        expect(request.headers['Cookie'], contains('p_skey=pskey-1'));
        expect(request.headers['Cookie'], contains('p_uin=10001'));
        expect(
          request.headers['Cookie'],
          contains('pt_oauth_token=oauth-token-1'),
        );
        return const MusicFeedHttpResponse(status: 200, body: 'ok');
      }
      if (uri.host == 'graph.qq.com' && uri.path == '/oauth2.0/authorize') {
        expect(request.body, contains('switch=&'));
        final form = Uri.splitQueryString(request.body ?? '');
        final state = form['state'] ?? '';
        expect(state, isNotEmpty);
        expect(state, isNot('state'));
        expect(form['g_tk'], '${qqHash33('pskey-1', init: 5381)}');
        expect(form['client_id'], '100497308');
        expect(form['redirect_uri'], contains('/portal/wx_redirect.html'));
        expect(request.headers['Cookie'], contains('p_skey=pskey-1'));
        expect(request.headers['Cookie'], contains('p_uin=10001'));
        return MusicFeedHttpResponse(
          status: 302,
          body: '',
          headers: {
            'location':
                'https://y.qq.com/portal/wx_redirect.html?login_type=1&code=oauth-code-1&state=$state',
          },
        );
      }
      if (uri.host == 'u.y.qq.com' && uri.path.endsWith('musicu.fcg')) {
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        final block = body['req_0'] as Map<String, dynamic>;
        final comm = body['comm'] as Map<String, dynamic>;
        expect(block['module'], 'QQConnectLogin.LoginServer');
        expect(block['method'], 'QQLogin');
        expect((block['param'] as Map)['code'], 'oauth-code-1');
        expect(comm['tmeLoginType'], '2');
        return MusicFeedHttpResponse(
          status: 200,
          body: jsonEncode({
            'code': 0,
            'req_0': {
              'code': 0,
              'data': {'musicid': 10001, 'musickey': 'music-key-1'},
            },
          }),
        );
      }
      if (uri.host == 'c.y.qq.com' &&
          uri.path.contains('fcg_get_profile_homepage')) {
        expect(request.headers['Cookie'], contains('qm_keyst=music-key-1'));
        return _profileResponse();
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = QqLoginProvider(
      transport: transport,
      now: () => DateTime(2026, 12, 22, 12),
    );
    expect(provider.id, 'qq');
    expect(provider.name, 'QQ 音乐');
    expect(provider.category, PlatformLoginCategory.music);

    final qr = await provider.createQrLogin();
    expect(qr.imageDataUrl, startsWith('data:image/png;base64,'));
    expect(qr.title, 'QQ 扫码登录');
    expect(qr.expireAt, DateTime(2026, 12, 22, 12, 2));
    expect((await provider.pollQrLogin(qr)).kind, PlatformQrStatusKind.waiting);
    expect((await provider.pollQrLogin(qr)).kind, PlatformQrStatusKind.scanned);
    final confirmed = await provider.pollQrLogin(qr);
    expect(confirmed.kind, PlatformQrStatusKind.confirmed);
    final result = confirmed.result!;
    final credential = QqCredential.tryParse(result.credential);
    expect(credential, isNotNull);
    expect(credential!.uin, '10001');
    expect(credential.musicKey, 'music-key-1');
    expect(credential.nickname, 'QQ 测试用户');
    expect(credential.isVip, isTrue);
    expect(result.profile.displayName, 'QQ 测试用户');
    expect(provider.acceptsCredential(result.credential), isTrue);
    expect(provider.acceptsCredential('invalid'), isFalse);

    final refreshed = await provider.fetchProfile(result.credential);
    expect(refreshed.profile.nickname, 'QQ 测试用户');
    await provider.close();
  });

  test('QQ 登录：过期与取消状态，无效凭据拒绝', () async {
    var mode = 'expired';
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/cgi-bin/xlogin') {
        return _xloginResponse();
      }
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/ssl/ptqrshow') {
        return _qrShowResponse();
      }
      if (uri.host == 'xui.ptlogin2.qq.com' && uri.path == '/ssl/ptqrlogin') {
        if (mode == 'expired') {
          return const MusicFeedHttpResponse(
            status: 200,
            body: "ptuiCB('65','0','','0','二维码已失效。','')",
          );
        }
        return const MusicFeedHttpResponse(
          status: 200,
          body: "ptuiCB('68','0','','0','用户取消登录。','')",
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = QqLoginProvider(transport: transport);
    final qr = await provider.createQrLogin();
    expect((await provider.pollQrLogin(qr)).kind, PlatformQrStatusKind.expired);
    final second = await provider.createQrLogin();
    mode = 'cancelled';
    expect(
      (await provider.pollQrLogin(second)).kind,
      PlatformQrStatusKind.cancelled,
    );
    await expectLater(
      provider.fetchProfile('invalid'),
      throwsA(
        isA<PlatformLoginException>().having(
          (e) => e.code,
          'code',
          'INVALID_CREDENTIAL',
        ),
      ),
    );
    await provider.close();
  });

  test('QQ 登录：缺少 pt_login_sig 或 qrsig 时取码失败', () async {
    var mode = 'missingLoginSig';
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/cgi-bin/xlogin') {
        if (mode == 'missingLoginSig') {
          return const MusicFeedHttpResponse(
            status: 200,
            body: 'ok',
            setCookies: [
              'pt_local_token=local-token; Path=/; Domain=ptlogin2.qq.com',
            ],
          );
        }
        return _xloginResponse();
      }
      if (uri.path == '/ssl/ptqrshow') {
        if (mode == 'missingQrsig') {
          return MusicFeedHttpResponse(
            status: 200,
            body: '',
            bodyBytes: _pngBytes,
          );
        }
        return _qrShowResponse();
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final provider = QqLoginProvider(transport: transport);
    await expectLater(
      provider.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>().having(
          (e) => e.code,
          'code',
          'BAD_RESPONSE',
        ),
      ),
    );
    mode = 'missingQrsig';
    await expectLater(
      provider.createQrLogin(),
      throwsA(
        isA<PlatformLoginException>().having(
          (e) => e.code,
          'code',
          'BAD_RESPONSE',
        ),
      ),
    );
    await provider.close();
  });
}
