import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/features/settings/account_format.dart';

void main() {
  test('手机号去掉空格和可选国家码', () {
    expect(normalizeMainlandPhone('138 0000 0000'), '13800000000');
    expect(normalizeMainlandPhone('+86 138 0000 0000'), '13800000000');
    expect(normalizeMainlandPhone('8613800000000'), '13800000000');
    expect(normalizeMainlandPhone(''), '');
  });

  test('只接受大陆 11 位手机号', () {
    expect(isMainlandMobile('13800000000'), isTrue);
    expect(isMainlandMobile('+86 138 0000 0000'), isTrue);
    expect(isMainlandMobile('12800000000'), isFalse);
    expect(isMainlandMobile('1380000000'), isFalse);
    expect(isMainlandMobile('abc'), isFalse);
  });

  test('手机号遮罩保留前 3 后 2，不显示国家码', () {
    expect(maskPhone('13800000000'), '138******00');
    expect(maskPhone('+86 138 0000 0000'), '138******00');
  });

  test('邮箱遮罩保留首尾并等量替换中间字符', () {
    expect(maskEmail('user@example.com'), 'u**r@example.com');
    expect(maskEmail('zhoushucheng_im@163.com'), 'zhou*******g_im@163.com');
  });
}
