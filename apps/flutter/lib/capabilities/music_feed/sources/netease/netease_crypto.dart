import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 网易云音乐请求加密工具。
///
/// `weapi` 用于用户主动触发的账号读写请求（收藏 / 歌单增删 / 新建歌单），
/// `eapi` 用于扫码登录请求；两者都不用于音频解密，也不调用 VIP 整曲或特殊
/// 加密音频接口。
const String _presetKey = '0CoJUm6Qyw8W8jud';
const String _iv = '0102030405060708';
const String _eapiKey = 'e82ckenh8dichen8';
const String _base62 =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
const String _publicKeyHex =
    '00e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725'
    '152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312'
    'ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424'
    'd813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';
const String _publicExponentHex = '010001';

/// 生成 `weapi` 表单字段 `params` 与 `encSecKey`。
///
/// [secretKey] 仅测试固定向量时传入；正常请求随机生成 16 位 base62 字符串。
({String params, String encSecKey}) neteaseWeapiEncrypt(
  Map<String, dynamic> data, {
  String? secretKey,
}) {
  final text = jsonEncode(data);
  final key = secretKey ?? _randomSecretKey();
  if (key.length != 16) {
    throw ArgumentError.value(key, 'secretKey', '必须为 16 个字符');
  }
  final first = _aesCbcEncryptBase64(text, _presetKey);
  final params = _aesCbcEncryptBase64(first, key);
  final reversed = key.split('').reversed.join();
  final encSecKey = _rsaEncryptHex(reversed);
  return (params: params, encSecKey: encSecKey);
}

/// 生成 `eapi` 请求表单字段 `params`（AES-128-ECB + MD5 digest 的十六进制）。
///
/// [route] 为 `/api/...` 形式的原始路径（用于摘要拼接），[data] 为明文参数。
String neteaseEapiEncrypt(String route, Map<String, dynamic> data) {
  final text = jsonEncode(data);
  final digest = md5
      .convert(utf8.encode('nobody${route}use${text}md5forencrypt'))
      .toString();
  final plain = '$route-36cd479b6b5-$text-36cd479b6b5-$digest';
  final bytes = utf8.encode(plain);
  final paddedLength = ((bytes.length ~/ 16) + 1) * 16;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, bytes.length, bytes);
  final pad = paddedLength - bytes.length;
  for (var i = bytes.length; i < paddedLength; i += 1) {
    padded[i] = pad;
  }
  final expanded = _expandAes128Key(utf8.encode(_eapiKey));
  final out = Uint8List(paddedLength);
  for (var offset = 0; offset < paddedLength; offset += 16) {
    final block = Uint8List.fromList(padded.sublist(offset, offset + 16));
    final encrypted = _aesEncryptBlock(block, expanded);
    out.setRange(offset, offset + 16, encrypted);
  }
  final buffer = StringBuffer();
  for (final byte in out) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

String _randomSecretKey() {
  Random random;
  try {
    random = Random.secure();
  } catch (_) {
    random = Random();
  }
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i += 1) {
    buffer.write(_base62[random.nextInt(_base62.length)]);
  }
  return buffer.toString();
}

String _rsaEncryptHex(String value) {
  final modulus = BigInt.parse(_publicKeyHex, radix: 16);
  final exponent = BigInt.parse(_publicExponentHex, radix: 16);
  var input = BigInt.zero;
  for (final code in value.codeUnits) {
    input = (input << 8) | BigInt.from(code & 0xff);
  }
  final encrypted = input.modPow(exponent, modulus);
  final hex = encrypted.toRadixString(16);
  final length = _publicKeyHex.length - 2; // 去掉前导 00
  return hex.padLeft(length, '0');
}

String _aesCbcEncryptBase64(String plain, String key) {
  final plainBytes = utf8.encode(plain);
  final keyBytes = utf8.encode(key);
  if (keyBytes.length != 16) {
    throw ArgumentError.value(key, 'key', 'AES-128 密钥必须为 16 字节');
  }
  final ivBytes = utf8.encode(_iv);
  final paddedLength = ((plainBytes.length ~/ 16) + 1) * 16;
  final padded = Uint8List(paddedLength);
  padded.setRange(0, plainBytes.length, plainBytes);
  final pad = paddedLength - plainBytes.length;
  for (var i = plainBytes.length; i < paddedLength; i += 1) {
    padded[i] = pad;
  }
  final expanded = _expandAes128Key(keyBytes);
  final out = Uint8List(paddedLength);
  var previous = Uint8List.fromList(ivBytes);
  for (var offset = 0; offset < paddedLength; offset += 16) {
    final block = Uint8List(16);
    for (var i = 0; i < 16; i += 1) {
      block[i] = padded[offset + i] ^ previous[i];
    }
    final encrypted = _aesEncryptBlock(block, expanded);
    out.setRange(offset, offset + 16, encrypted);
    previous = encrypted;
  }
  return base64Encode(out);
}

List<int> _expandAes128Key(List<int> key) {
  if (key.length != 16) {
    throw ArgumentError.value(key.length, 'key', 'AES-128 密钥必须为 16 字节');
  }
  final w = List<int>.filled(176, 0);
  w.setRange(0, 16, key);
  const rcon = [0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36];
  for (var i = 4; i < 44; i += 1) {
    var temp = w.sublist((i - 1) * 4, i * 4);
    if (i % 4 == 0) {
      temp = [temp[1], temp[2], temp[3], temp[0]];
      for (var j = 0; j < 4; j += 1) {
        temp[j] = _sbox[temp[j]];
      }
      temp[0] ^= rcon[i ~/ 4 - 1];
    }
    for (var j = 0; j < 4; j += 1) {
      w[i * 4 + j] = w[(i - 4) * 4 + j] ^ temp[j];
    }
  }
  return w;
}

Uint8List _aesEncryptBlock(List<int> input, List<int> roundKeys) {
  final state = List<int>.of(input);
  _addRoundKey(state, roundKeys, 0);
  for (var round = 1; round < 10; round += 1) {
    for (var i = 0; i < 16; i += 1) {
      state[i] = _sbox[state[i]];
    }
    _shiftRows(state);
    _mixColumns(state);
    _addRoundKey(state, roundKeys, round * 16);
  }
  for (var i = 0; i < 16; i += 1) {
    state[i] = _sbox[state[i]];
  }
  _shiftRows(state);
  _addRoundKey(state, roundKeys, 160);
  return Uint8List.fromList(state);
}

void _addRoundKey(List<int> state, List<int> roundKeys, int offset) {
  for (var i = 0; i < 16; i += 1) {
    state[i] ^= roundKeys[offset + i];
  }
}

void _shiftRows(List<int> state) {
  final copy = List<int>.of(state);
  for (var row = 1; row < 4; row += 1) {
    for (var col = 0; col < 4; col += 1) {
      state[row + 4 * col] = copy[row + 4 * ((col + row) % 4)];
    }
  }
}

int _xtime(int value) =>
    ((value << 1) ^ ((value & 0x80) != 0 ? 0x1b : 0)) & 0xff;

void _mixColumns(List<int> state) {
  for (var col = 0; col < 4; col += 1) {
    final i = col * 4;
    final a0 = state[i];
    final a1 = state[i + 1];
    final a2 = state[i + 2];
    final a3 = state[i + 3];
    final t = a0 ^ a1 ^ a2 ^ a3;
    state[i] = a0 ^ t ^ _xtime(a0 ^ a1);
    state[i + 1] = a1 ^ t ^ _xtime(a1 ^ a2);
    state[i + 2] = a2 ^ t ^ _xtime(a2 ^ a3);
    state[i + 3] = a3 ^ t ^ _xtime(a3 ^ a0);
  }
}

int _gfMul(int a, int b) {
  var result = 0;
  var x = a;
  var y = b;
  for (var i = 0; i < 8; i += 1) {
    if ((y & 1) != 0) result ^= x;
    x = _xtime(x);
    y >>= 1;
  }
  return result & 0xff;
}

int _gfPow(int base, int exponent) {
  var result = 1;
  var current = base;
  var e = exponent;
  while (e > 0) {
    if ((e & 1) != 0) result = _gfMul(result, current);
    current = _gfMul(current, current);
    e >>= 1;
  }
  return result;
}

int _rotl8(int value, int shift) =>
    ((value << shift) | (value >> (8 - shift))) & 0xff;

final List<int> _sbox = _buildSbox();

List<int> _buildSbox() {
  final box = List<int>.filled(256, 0);
  for (var i = 0; i < 256; i += 1) {
    final inverse = i == 0 ? 0 : _gfPow(i, 254);
    box[i] =
        inverse ^
        _rotl8(inverse, 1) ^
        _rotl8(inverse, 2) ^
        _rotl8(inverse, 3) ^
        _rotl8(inverse, 4) ^
        0x63;
  }
  return box;
}
