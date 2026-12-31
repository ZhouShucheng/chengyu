import 'dart:convert';

import 'package:flutter/services.dart';

import 'text_decoding_common.dart';

const MethodChannel _codecChannel = MethodChannel('chengyu/text_codec');

Future<String?> _platformDecode(List<int> bytes, String encoding) async {
  try {
    return await _codecChannel.invokeMethod<String>('decode', {
      'bytes': base64Encode(bytes),
      'encoding': encoding,
    });
  } catch (_) {
    return null;
  }
}

int _replacementScore(String text) {
  var score = 0;
  for (final rune in text.runes) {
    if (rune == 0xFFFD) score += 4;
    if (rune == 0) score += 8;
  }
  return score;
}

Future<DecodedText> decodeTextBytes(
  List<int> bytes, {
  String encoding = 'auto',
}) async {
  if (encoding != 'auto') {
    if (encoding == 'gb18030' || encoding == 'big5') {
      final decoded = await _platformDecode(bytes, encoding);
      if (decoded != null) {
        return DecodedText(text: decoded, encoding: encoding);
      }
    }
    return decodeKnownText(bytes, encoding);
  }
  final unicode = detectUnicodeText(bytes);
  if (unicode != null) return unicode;
  DecodedText? best;
  var bestScore = 1 << 30;
  for (final candidate in ['gb18030', 'big5']) {
    final decoded = await _platformDecode(bytes, candidate);
    if (decoded == null) continue;
    final score = _replacementScore(decoded);
    if (score < bestScore) {
      bestScore = score;
      best = DecodedText(text: decoded, encoding: candidate);
    }
  }
  if (best != null) return best;
  return decodeTextPure(bytes, encoding: 'auto');
}
