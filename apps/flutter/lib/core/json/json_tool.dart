/// JSON 工具纯函数：本地校验、格式化、压缩与键排序。
///
/// 语义对齐 `packages/core/src/json.ts`；错误行列号来自自己的扫描器，
/// 不依赖不同平台 JSON 实现的报错格式。
library;

class JsonFailure {
  const JsonFailure({
    required this.message,
    this.line,
    this.column,
    this.position,
  });

  final String message;
  final int? line;
  final int? column;
  final int? position;
}

class JsonResult {
  const JsonResult._({this.value, this.text, this.failure});

  factory JsonResult.ok(Object? value, {String? text}) =>
      JsonResult._(value: value, text: text);

  factory JsonResult.failure(JsonFailure failure) =>
      JsonResult._(failure: failure);

  final Object? value;
  final String? text;
  final JsonFailure? failure;

  bool get ok => failure == null;
}

const _emptyMessage = '内容为空，请先粘贴或导入 JSON';
const _maxDepth = 512;
const _validEscapes = {'"', '\\', '/', 'b', 'f', 'n', 'r', 't'};

/// 扫描并解析 JSON；返回结构化错误位置。
JsonResult parseJsonText(String text) {
  if (text.trim().isEmpty) {
    return JsonResult.failure(const JsonFailure(message: _emptyMessage));
  }
  final syntax = _JsonScanner(text).scan();
  if (syntax != null) return JsonResult.failure(syntax);
  try {
    return JsonResult.ok(_decode(text));
  } catch (error) {
    return JsonResult.failure(JsonFailure(message: '$error'));
  }
}

Object? _decode(String text) {
  // 使用 dart:convert 的实际解码，扫描器只负责定位语法错误。
  return _Decoder(text).decode();
}

/// 格式化：`indent` 为空格数；`sortKeys` 递归排序对象键。
JsonResult formatJsonText(
  String text, {
  int indent = 2,
  bool sortKeys = false,
}) {
  final parsed = parseJsonText(text);
  if (!parsed.ok) return parsed;
  final value = sortKeys ? sortJsonDeep(parsed.value) : parsed.value;
  final spaces = ' ' * indent.clamp(0, 8);
  try {
    final output = _Encoder(spaces).convert(value);
    return JsonResult.ok(value, text: output);
  } catch (error) {
    return JsonResult.failure(JsonFailure(message: '无法序列化该 JSON：$error'));
  }
}

JsonResult minifyJsonText(String text) {
  final parsed = parseJsonText(text);
  if (!parsed.ok) return parsed;
  try {
    return JsonResult.ok(
      parsed.value,
      text: _Encoder(null).convert(parsed.value),
    );
  } catch (error) {
    return JsonResult.failure(JsonFailure(message: '无法序列化该 JSON：$error'));
  }
}

Object? sortJsonDeep(Object? value) {
  if (value is List) return value.map(sortJsonDeep).toList(growable: false);
  if (value is Map) {
    final keys = value.keys.map((key) => '$key').toList()..sort();
    return {for (final key in keys) key: sortJsonDeep(value[key])};
  }
  return value;
}

String describeJsonValue(Object? value) {
  if (value == null) return 'null';
  if (value is List) return '数组 · ${value.length} 项';
  if (value is Map) return '对象 · ${value.length} 个键';
  if (value is String) return '字符串';
  if (value is num) return '数字';
  if (value is bool) return '布尔值';
  return value.runtimeType.toString();
}

int jsonByteLength(String text) => _utf8Bytes(text);

String formatJsonBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

int _utf8Bytes(String value) {
  var bytes = 0;
  for (final rune in value.runes) {
    if (rune <= 0x7f) {
      bytes += 1;
    } else if (rune <= 0x7ff) {
      bytes += 2;
    } else if (rune <= 0xffff) {
      bytes += 3;
    } else {
      bytes += 4;
    }
  }
  return bytes;
}

/// 自己的 JSON 解码器：不依赖平台错误文案，数值按 int / double 还原。
class _Decoder {
  _Decoder(this.text);

  final String text;
  int index = 0;

  Object? decode() {
    _skipWhitespace();
    final value = _value();
    _skipWhitespace();
    if (index < text.length) throw const FormatException('JSON 结束后还有多余内容');
    return value;
  }

  void _skipWhitespace() {
    while (index < text.length) {
      final code = text.codeUnitAt(index);
      if (code == 0x20 || code == 0x09 || code == 0x0a || code == 0x0d) {
        index += 1;
      } else {
        break;
      }
    }
  }

  Object? _value() {
    _skipWhitespace();
    if (index >= text.length) {
      throw const FormatException('JSON 意外结束，可能缺少值或右括号');
    }
    final char = text[index];
    switch (char) {
      case '{':
        return _object();
      case '[':
        return _array();
      case '"':
        return _string();
      default:
        if (char == '-' || _isDigit(char)) return _number();
        if (text.startsWith('true', index)) {
          index += 4;
          return true;
        }
        if (text.startsWith('false', index)) {
          index += 5;
          return false;
        }
        if (text.startsWith('null', index)) {
          index += 4;
          return null;
        }
        throw FormatException('存在意外的字符 "$char"');
    }
  }

  Map<String, Object?> _object() {
    index += 1;
    final result = <String, Object?>{};
    _skipWhitespace();
    if (index >= text.length) {
      throw const FormatException('JSON 意外结束，可能缺少右花括号');
    }
    if (text[index] == '}') {
      index += 1;
      return result;
    }
    while (true) {
      _skipWhitespace();
      if (index >= text.length) {
        throw const FormatException('JSON 意外结束，可能缺少右花括号');
      }
      if (text[index] != '"') throw const FormatException('属性名必须用双引号包裹');
      final key = _string();
      _skipWhitespace();
      if (index >= text.length) {
        throw const FormatException('JSON 意外结束，可能缺少冒号');
      }
      if (text[index] != ':') throw const FormatException('属性名后缺少冒号');
      index += 1;
      result[key] = _value();
      _skipWhitespace();
      if (index >= text.length) {
        throw const FormatException('JSON 意外结束，可能缺少右花括号');
      }
      if (text[index] == ',') {
        index += 1;
        continue;
      }
      if (text[index] == '}') {
        index += 1;
        return result;
      }
      throw const FormatException('缺少逗号或右花括号');
    }
  }

  List<Object?> _array() {
    index += 1;
    final result = <Object?>[];
    _skipWhitespace();
    if (index >= text.length) {
      throw const FormatException('JSON 意外结束，可能缺少右方括号');
    }
    if (text[index] == ']') {
      index += 1;
      return result;
    }
    while (true) {
      result.add(_value());
      _skipWhitespace();
      if (index >= text.length) {
        throw const FormatException('JSON 意外结束，可能缺少右方括号');
      }
      if (text[index] == ',') {
        index += 1;
        continue;
      }
      if (text[index] == ']') {
        index += 1;
        return result;
      }
      throw const FormatException('缺少逗号或右方括号');
    }
  }

  String _string() {
    index += 1;
    final buffer = StringBuffer();
    while (index < text.length) {
      final char = text[index];
      if (char == '"') {
        index += 1;
        return buffer.toString();
      }
      if (char == '\\') {
        index += 1;
        if (index >= text.length) throw const FormatException('字符串在转义符后意外结束');
        final escaped = text[index];
        switch (escaped) {
          case '"':
            buffer.write('"');
          case '\\':
            buffer.write('\\');
          case '/':
            buffer.write('/');
          case 'b':
            buffer.write('\b');
          case 'f':
            buffer.write('\f');
          case 'n':
            buffer.write('\n');
          case 'r':
            buffer.write('\r');
          case 't':
            buffer.write('\t');
          case 'u':
            if (index + 4 >= text.length) {
              throw const FormatException('\\u 转义需要 4 位十六进制数字');
            }
            final hex = text.substring(index + 1, index + 5);
            final code = int.tryParse(hex, radix: 16);
            if (code == null) {
              throw const FormatException('\\u 转义需要 4 位十六进制数字');
            }
            buffer.writeCharCode(code);
            index += 4;
          default:
            throw const FormatException('存在非法的转义字符');
        }
        index += 1;
        continue;
      }
      final code = char.codeUnitAt(0);
      if (code < 0x20) throw const FormatException('字符串中包含非法控制字符');
      buffer.write(char);
      index += 1;
    }
    throw const FormatException('字符串缺少结束引号');
  }

  num _number() {
    final start = index;
    if (text[index] == '-') index += 1;
    if (index >= text.length) throw const FormatException('数字格式不正确');
    if (text[index] == '0') {
      index += 1;
      if (index < text.length && _isDigit(text[index])) {
        throw const FormatException('数字不能以 0 开头');
      }
    } else if (_isDigit(text[index])) {
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    } else {
      throw const FormatException('数字格式不正确');
    }
    var isDouble = false;
    if (index < text.length && text[index] == '.') {
      isDouble = true;
      index += 1;
      if (index >= text.length || !_isDigit(text[index])) {
        throw const FormatException('小数点后缺少数字');
      }
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    }
    if (index < text.length && (text[index] == 'e' || text[index] == 'E')) {
      isDouble = true;
      index += 1;
      if (index < text.length && (text[index] == '+' || text[index] == '-')) {
        index += 1;
      }
      if (index >= text.length || !_isDigit(text[index])) {
        throw const FormatException('指数部分缺少数字');
      }
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    }
    final literal = text.substring(start, index);
    return isDouble ? double.parse(literal) : int.parse(literal);
  }

  static bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }
}

/// 语法扫描器：只为了给出精确行列号，实际值由 [_Decoder] 产出。
class _JsonScanner {
  _JsonScanner(this.text);

  final String text;
  int index = 0;
  int depth = 0;

  JsonFailure? scan() {
    try {
      _parseValue();
      _skipWhitespace();
      if (index < text.length) {
        return _failure('JSON 结束后还有多余内容');
      }
      return null;
    } on JsonFailure catch (failure) {
      return failure;
    }
  }

  void _skipWhitespace() {
    while (index < text.length) {
      final code = text.codeUnitAt(index);
      if (code == 0x20 || code == 0x09 || code == 0x0a || code == 0x0d) {
        index += 1;
      } else {
        break;
      }
    }
  }

  bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 0x30 && code <= 0x39;
  }

  JsonFailure _failure(String message, [int? position]) {
    final at = (position ?? index).clamp(0, text.length);
    final before = text.substring(0, at);
    final lines = before.split('\n');
    return JsonFailure(
      message: message,
      line: lines.length,
      column: lines.last.length + 1,
      position: at,
    );
  }

  void _parseString() {
    index += 1;
    while (index < text.length) {
      final char = text[index];
      if (char == '"') {
        index += 1;
        return;
      }
      if (char == '\\') {
        index += 1;
        if (index >= text.length) {
          throw _failure('字符串在转义符后意外结束');
        }
        final escaped = text[index];
        if (escaped == 'u') {
          for (var offset = 1; offset <= 4; offset += 1) {
            if (index + offset >= text.length ||
                !_hex(text.codeUnitAt(index + offset))) {
              throw _failure('\\u 转义需要 4 位十六进制数字', index + offset);
            }
          }
          index += 4;
        } else if (!_validEscapes.contains(escaped)) {
          throw _failure('存在非法的转义字符');
        }
        index += 1;
        continue;
      }
      if (char.codeUnitAt(0) < 0x20) {
        throw _failure('字符串中包含非法控制字符');
      }
      index += 1;
    }
    throw _failure('字符串缺少结束引号');
  }

  static bool _hex(int code) =>
      (code >= 0x30 && code <= 0x39) ||
      (code >= 0x41 && code <= 0x46) ||
      (code >= 0x61 && code <= 0x66);

  void _parseNumber() {
    final start = index;
    if (text[index] == '-') index += 1;
    if (index >= text.length) throw _failure('数字格式不正确', start);
    if (text[index] == '0') {
      index += 1;
      if (index < text.length && _isDigit(text[index])) {
        throw _failure('数字不能以 0 开头', start);
      }
    } else if (_isDigit(text[index])) {
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    } else {
      throw _failure('数字格式不正确', start);
    }
    if (index < text.length && text[index] == '.') {
      index += 1;
      if (index >= text.length || !_isDigit(text[index])) {
        throw _failure('小数点后缺少数字');
      }
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    }
    if (index < text.length && (text[index] == 'e' || text[index] == 'E')) {
      index += 1;
      if (index < text.length && (text[index] == '+' || text[index] == '-')) {
        index += 1;
      }
      if (index >= text.length || !_isDigit(text[index])) {
        throw _failure('指数部分缺少数字');
      }
      while (index < text.length && _isDigit(text[index])) {
        index += 1;
      }
    }
  }

  void _parseObject() {
    index += 1;
    _skipWhitespace();
    if (index >= text.length) throw _failure('JSON 意外结束，可能缺少右花括号');
    if (text[index] == '}') {
      index += 1;
      return;
    }
    while (true) {
      _skipWhitespace();
      if (index >= text.length) throw _failure('JSON 意外结束，可能缺少右花括号');
      if (text[index] != '"') throw _failure('属性名必须用双引号包裹');
      _parseString();
      _skipWhitespace();
      if (index >= text.length) throw _failure('JSON 意外结束，可能缺少冒号');
      if (text[index] != ':') throw _failure('属性名后缺少冒号');
      index += 1;
      _parseValue();
      _skipWhitespace();
      if (index >= text.length) throw _failure('JSON 意外结束，可能缺少右花括号');
      if (text[index] == ',') {
        index += 1;
        continue;
      }
      if (text[index] == '}') {
        index += 1;
        return;
      }
      throw _failure('缺少逗号或右花括号');
    }
  }

  void _parseArray() {
    index += 1;
    _skipWhitespace();
    if (index >= text.length) throw _failure('JSON 意外结束，可能缺少右方括号');
    if (text[index] == ']') {
      index += 1;
      return;
    }
    while (true) {
      _parseValue();
      _skipWhitespace();
      if (index >= text.length) throw _failure('JSON 意外结束，可能缺少右方括号');
      if (text[index] == ',') {
        index += 1;
        continue;
      }
      if (text[index] == ']') {
        index += 1;
        return;
      }
      throw _failure('缺少逗号或右方括号');
    }
  }

  void _parseValue() {
    _skipWhitespace();
    if (index >= text.length) {
      throw _failure('JSON 意外结束，可能缺少值或右括号');
    }
    final char = text[index];
    if (char == '{') {
      depth += 1;
      if (depth > _maxDepth) throw _failure('JSON 嵌套层级过深（超过 512 层）');
      _parseObject();
      depth -= 1;
      return;
    }
    if (char == '[') {
      depth += 1;
      if (depth > _maxDepth) throw _failure('JSON 嵌套层级过深（超过 512 层）');
      _parseArray();
      depth -= 1;
      return;
    }
    if (char == '"') {
      _parseString();
      return;
    }
    if (char == '-' || _isDigit(char)) {
      _parseNumber();
      return;
    }
    for (final literal in const ['true', 'false', 'null']) {
      if (text.startsWith(literal, index)) {
        index += literal.length;
        return;
      }
    }
    throw _failure('存在意外的字符 "$char"');
  }
}

/// 稳定的 JSON 编码器：对象键保持插入顺序（排序由 [sortJsonDeep] 负责）。
class _Encoder {
  _Encoder(this.spaces);

  final String? spaces;

  String convert(Object? value) => _write(value, '');

  String _write(Object? value, String indent) {
    if (value == null) return 'null';
    if (value is String) return _quote(value);
    if (value is num) {
      if (value is double) {
        if (value.isNaN || value.isInfinite) {
          throw const FormatException('数字不是有限值');
        }
        if (value == value.truncateToDouble() && value.abs() < 1e21) {
          return value.toInt().toString();
        }
      }
      return value.toString();
    }
    if (value is bool) return value ? 'true' : 'false';
    final next = spaces == null ? indent : '$indent$spaces';
    if (value is List) {
      if (value.isEmpty) return '[]';
      final items = value
          .map((item) => _write(item, next))
          .toList(growable: false);
      if (spaces == null) return '[${items.join(',')}]';
      return '[\n$next${items.join(',\n$next')}\n$indent]';
    }
    if (value is Map) {
      if (value.isEmpty) return '{}';
      final entries = value.entries
          .map(
            (entry) =>
                '${_quote('${entry.key}')}: '
                '${_write(entry.value, next)}',
          )
          .toList(growable: false);
      if (spaces == null) {
        return '{${value.entries.map((entry) => '${_quote('${entry.key}')}:${_write(entry.value, next)}').join(',')}}';
      }
      return '{\n$next${entries.join(',\n$next')}\n$indent}';
    }
    throw FormatException('无法序列化该类型：${value.runtimeType}');
  }

  static String _quote(String value) {
    final buffer = StringBuffer('"');
    for (final rune in value.runes) {
      switch (rune) {
        case 0x22:
          buffer.write('\\"');
        case 0x5c:
          buffer.write('\\\\');
        case 0x08:
          buffer.write('\\b');
        case 0x0c:
          buffer.write('\\f');
        case 0x0a:
          buffer.write('\\n');
        case 0x0d:
          buffer.write('\\r');
        case 0x09:
          buffer.write('\\t');
        default:
          if (rune < 0x20) {
            buffer.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
          } else {
            buffer.writeCharCode(rune);
          }
      }
    }
    buffer.write('"');
    return buffer.toString();
  }
}
