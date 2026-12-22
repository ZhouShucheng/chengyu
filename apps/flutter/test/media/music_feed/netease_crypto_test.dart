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
