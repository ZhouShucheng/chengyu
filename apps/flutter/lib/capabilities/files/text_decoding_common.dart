import 'dart:convert';
import 'dart:typed_data';

/// 字幕文本解码结果。
class DecodedText {
  const DecodedText({required this.text, required this.encoding});

  final String text;
  final String encoding;
}

/// 按显式编码解码；`auto` 之外的编码在纯 Dart 层只处理 UTF 系列与 Latin-1。
DecodedText decodeKnownText(List<int> bytes, String encoding) {
  final raw = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  switch (encoding) {
    case 'utf8':
    case 'utf-8':
      return DecodedText(
        text: utf8.decode(raw, allowMalformed: true),
        encoding: 'utf-8',
      );
    case 'utf16Le':
    case 'utf-16le':
      return _decodeUtf16(raw, littleEndian: true);
    case 'utf16Be':
    case 'utf-16be':
      return _decodeUtf16(raw, littleEndian: false);
    case 'latin1':
    case 'latin-1':
      return DecodedText(text: latin1.decode(raw), encoding: 'latin1');
    default:
      return DecodedText(text: latin1.decode(raw), encoding: 'latin1');
  }
}

/// BOM 或严格 UTF-8 可确定时返回结果；无法确定时返回 null 交给平台代码页探测。
DecodedText? detectUnicodeText(List<int> bytes) {
  final raw = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  if (raw.length >= 3 && raw[0] == 0xEF && raw[1] == 0xBB && raw[2] == 0xBF) {
    return DecodedText(
      text: utf8.decode(raw.sublist(3), allowMalformed: true),
      encoding: 'utf-8',
    );
  }
  if (raw.length >= 2 && raw[0] == 0xFF && raw[1] == 0xFE) {
    return _decodeUtf16(raw.sublist(2), littleEndian: true);
  }
  if (raw.length >= 2 && raw[0] == 0xFE && raw[1] == 0xFF) {
    return _decodeUtf16(raw.sublist(2), littleEndian: false);
  }
  // 无 BOM 的 UTF-16：ASCII 字符较多时大量 0 字节落在奇数 / 偶数位。
  // 必须在严格 UTF-8 之前判断，否则 `A\0B\0` 会被当作合法 UTF-8。
  if (raw.isNotEmpty && raw.length.isEven) {
    var zeroOdd = 0;
    var zeroEven = 0;
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] == 0) {
        if (i.isOdd) {
          zeroOdd += 1;
        } else {
          zeroEven += 1;
        }
      }
    }
    if (zeroOdd > raw.length ~/ 4) {
      return _decodeUtf16(raw, littleEndian: true);
    }
    if (zeroEven > raw.length ~/ 4) {
      return _decodeUtf16(raw, littleEndian: false);
    }
  }
  try {
    return DecodedText(text: utf8.decode(raw), encoding: 'utf-8');
  } catch (_) {
    return null;
  }
}

DecodedText _decodeUtf16(Uint8List bytes, {required bool littleEndian}) {
  final units = <int>[];
  for (var i = 0; i + 1 < bytes.length; i += 2) {
    final a = bytes[i];
    final b = bytes[i + 1];
    units.add(littleEndian ? (a | (b << 8)) : ((a << 8) | b));
  }
  return DecodedText(
    text: String.fromCharCodes(units),
    encoding: littleEndian ? 'utf-16le' : 'utf-16be',
  );
}

/// 自动探测：BOM / UTF-8 / UTF-16；失败时回退 Latin-1。
DecodedText decodeTextPure(List<int> bytes, {String encoding = 'auto'}) {
  if (encoding != 'auto') return decodeKnownText(bytes, encoding);
  final detected = detectUnicodeText(bytes);
  if (detected != null) return detected;
  final raw = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  return DecodedText(text: latin1.decode(raw), encoding: 'latin1');
}
