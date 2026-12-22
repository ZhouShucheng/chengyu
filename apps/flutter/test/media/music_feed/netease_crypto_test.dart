import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_crypto.dart';

void main() {
  test('weapi 请求加密固定向量：AES-CBC 两次 + RSA 反转 secretKey', () {
    final encrypted = neteaseWeapiEncrypt(const {
      'name': 'test',
      'privacy': '0',
      'type': 'NORMAL',
    }, secretKey: 'abcdefghijklmnop');
    expect(
      encrypted.params,
      '8OgshGPsXYzacbAV5k+E9RQKWcR1HAEjeB0Dma0Hc6dXvm7UT00W+h/e8yvUywlA37ZyL8crw6zW/'
      'vQYJ5XKhr/I6xm9XuHbdxcHJ+Nita0=',
    );
    expect(
      encrypted.encSecKey,
      'd15a1683c992095d0c234c19966605c5c5964911268bbeda8cb8d08d834913e5'
      '9d53b32358903a121b5fca784c1f5ae44951fd02524df58ecc98e52cc7cf8689'
      'b42c2e93ddf05b0592512d87f5960467e2f086c018849d76014d323500e30f13'
      'ef4cafbb0cf5a66731a3f1776c75ca35d0062dac70a3e33245afabcf47938487',
    );
  });

  test('eapi 请求加密固定向量：AES-128-ECB + MD5 digest', () {
    final params = neteaseEapiEncrypt('/api/login/qrcode/unikey', {
      'type': 5,
      'e_r': false,
      'header': {
        'os': 'pc',
        'appver': '3.1.40.205461',
        'deviceId':
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        'requestId': 0,
        'osver': 'Microsoft-Windows-11-Enterprise-Edition-build-26200-64bit',
      },
    });
    expect(
      params,
      '1ca81a97b7baeb099f29a9b99a25cd6e58e7ba5b35f25231033065c776830c0a'
      '36a32240be449d0ce0b3400b5943ddc8b6f5729a107ec7833927084215b21eaf'
      'e57c859a1118a73a46dd97f4aaf9887d329a0049f82d167ac07d4ba853733efa'
      '639eda21f881de8361e84cd88b4b8c7e18a264858ef7c244de63cc5612087594'
      'da4c4c54ea0b353ebc8e2f28fa04fa8ada4c4c54ea0b353ebc8e2f28fa04fa8a'
      'da4c4c54ea0b353ebc8e2f28fa04fa8aa9764787153f6db80273743d32be95a1'
      '0578b8df97f99e40f342e0104dc765ecbb30337cf94fb914b01dc0279b6c3bd1'
      '0d99846f6a5a03df71c15573a7319e8ac8aafd61ae5bf177ca66c8f3281af928'
      '445b36828c4b3ac08fa9ccb2b116cd92cd11d6925bc0e41f007611ccbff27e7f'
      'a309112c10c706d0fc6a59d8ce3a9799ef891778f86a2536ac1f9cdabf1c4575',
    );
  });

  test('weapi 随机 secretKey 每次生成不同密文且字段完整', () {
    final first = neteaseWeapiEncrypt(const {'id': '1'});
    final second = neteaseWeapiEncrypt(const {'id': '1'});
    expect(first.params, isNotEmpty);
    expect(first.encSecKey, hasLength(256));
    expect(second.encSecKey, hasLength(256));
    expect(
      first.params == second.params && first.encSecKey == second.encSecKey,
      isFalse,
    );
  });
}
