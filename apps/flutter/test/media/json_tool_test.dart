import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/json/json_tool.dart';

void main() {
  test('格式化保持缩进并还原数字类型', () {
    final result = formatJsonText('{"b":1,"a":[true,null,2.5]}');
    expect(result.ok, isTrue);
    expect(
      result.text,
      '{\n  "b": 1,\n  "a": [\n    true,\n    null,\n    2.5\n  ]\n}',
    );
    expect(describeJsonValue(result.value), '对象 · 2 个键');
  });

  test('递归排序对象键', () {
    final result = formatJsonText('{"b":{"z":1,"a":2},"a":0}', sortKeys: true);
    expect(result.ok, isTrue);
    expect(
      result.text,
      '{\n  "a": 0,\n  "b": {\n    "a": 2,\n    "z": 1\n  }\n}',
    );
  });

  test('压缩去掉空白', () {
    final result = minifyJsonText('{\n "a": 1,\n "b": [2, 3]\n}');
    expect(result.text, '{"a":1,"b":[2,3]}');
  });

  test('错误给出行列号', () {
    final result = parseJsonText('{\n  "a": 1,\n  "b": 2,\n}');
    expect(result.ok, isFalse);
    expect(result.failure!.line, 4);
    expect(result.failure!.message, contains('属性名'));
  });

  test('未闭合与多余内容都有明确错误', () {
    final unclosed = parseJsonText('{"a": [1, 2');
    expect(unclosed.ok, isFalse);
    expect(unclosed.failure!.message, contains('意外结束'));

    final trailing = parseJsonText('{"a": 1} extra');
    expect(trailing.ok, isFalse);
    expect(trailing.failure!.message, contains('多余内容'));
  });

  test('空内容与非法转义', () {
    expect(parseJsonText('   ').failure!.message, contains('内容为空'));
    final badEscape = parseJsonText('"a\\q"');
    expect(badEscape.ok, isFalse);
    expect(badEscape.failure!.message, contains('转义'));
  });

  test('字符串转义与 Unicode 往返', () {
    final result = formatJsonText('{"s":"line\\n\\u4e2d"}');
    expect(result.ok, isTrue);
    final minified = minifyJsonText(result.text!);
    expect(minified.text, '{"s":"line\\n中"}');
    expect(jsonByteLength(minified.text!), 17);
    expect(formatJsonBytes(1536), '1.5 KB');
  });

  test('数字格式错误被拒绝', () {
    for (final input in ['01', '1.', '1e', '-']) {
      expect(parseJsonText(input).ok, isFalse, reason: input);
    }
  });
}
