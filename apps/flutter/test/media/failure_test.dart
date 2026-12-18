import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/media/failure.dart';

void main() {
  test('错误码映射到动作与可重试', () {
    final expired = MediaFailure.fromJson({
      'code': 'URL_EXPIRED',
      'message': '链接已过期',
      'status': 410,
    });
    expect(expired.action, FailureAction.retry);
    expect(expired.retryable, isTrue);

    final quality = MediaFailure.fromJson({
      'code': 'QUALITY_NOT_AVAILABLE',
      'message': '没有这个档位',
    });
    expect(quality.action, FailureAction.openQualitySettings);
    expect(quality.retryable, isFalse);

    final template = MediaFailure.fromJson({'code': 'INVALID_TEMPLATE'});
    expect(template.action, FailureAction.openTemplateSettings);
    expect(template.message, hintFor('INVALID_TEMPLATE'));
  });

  test('服务端显式 action 优先于本地映射', () {
    final failure = MediaFailure.fromJson({
      'code': 'CUSTOM',
      'message': '自定义',
      'action': 'start-service',
      'retryable': false,
    });
    expect(failure.action, FailureAction.startService);
    expect(failure.retryable, isFalse);
  });
}
