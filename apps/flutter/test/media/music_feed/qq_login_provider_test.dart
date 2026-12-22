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

void main() {
  test('QQ 登录：二维码 -> 等待 / 已扫描 -> 换票 -> 资料，凭据只保存本机保险库', () async {
    var polls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'ssl.ptlogin2.qq.com' && uri.path == '/ptqrshow') {
        return MusicFeedHttpResponse(
          status: 200,
          body: '',
          bodyBytes: _pngBytes,
          setCookies: const [
            'qrsig=test-qrsig; Path=/; Domain=ptlogin2.qq.com',
          ],
        );
      }
      if (uri.host == 'ssl.ptlogin2.qq.com' && uri.path == '/ptqrlogin') {
        polls += 1;
        expect(uri.queryParameters['ptqrtoken'], '${qqHash33('test-qrsig')}');
        expect(request.headers['Cookie'], 'qrsig=test-qrsig');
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
          body: "ptuiCB('0','0','https://ssl.ptlogin2.graph.qq.com/check_sig?uin=10001&ptsigx=sig-1','0','登录成功！','')",
        );
      }
      if (uri.host == 'ssl.ptlogin2.graph.qq.com' && uri.path == '/check_sig') {
        return const MusicFeedHttpResponse(
          status: 302,
          body: '',
          headers: {'location': 'https://graph.qq.com/'},
          setCookies: ['p_skey=pskey-1; Path=/; Domain=graph.qq.com'],
        );
      }
      if (uri.host == 'graph.qq.com' && uri.path == '/oauth2.0/authorize') {
        final form = Uri.splitQueryString(request.body ?? '');
        expect(form['g_tk'], '${qqHash33('pskey-1', init: 5381)}');
        expect(form['client_id'], '100497308');
        expect(request.headers['Cookie'], contains('p_skey=pskey-1'));
        return const MusicFeedHttpResponse(
          status: 302,
          body: '',
          headers: {
            'location': 'https://y.qq.com/portal/wx_redirect.html?login_type=1&code=oauth-code-1&state=state',
          },
        );
      }
      if (uri.host == 'u.y.qq.com' && uri.path.endsWith('musicu.fcg')) {
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        final block = body['req_0'] as Map<String, dynamic>;
        expect(block['module'], 'QQConnectLogin.LoginServer');
        expect(block['method'], 'QQLogin');
        expect((block['param'] as Map)['code'], 'oauth-code-1');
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
      if (uri.path == '/ptqrshow') {
        return MusicFeedHttpResponse(
          status: 200,
          body: '',
          bodyBytes: _pngBytes,
          setCookies: const ['qrsig=qr-2; Path=/'],
        );
      }
      if (uri.path == '/ptqrlogin') {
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
}
