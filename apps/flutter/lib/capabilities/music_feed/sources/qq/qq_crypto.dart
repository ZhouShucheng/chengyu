import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// QQ 音乐网页接口的请求签名与 ag-1 请求加密。
///
/// 仅用于用户主动触发的账号写请求（红心 / 歌单增删）；不用于音频解密。
/// 算法参考公开的 `qmweb-sign`（MIT）与 QQ 音乐网页端协议，使用纯 Dart 实现。
const List<int> _ag1RequestKey = [
  189,
  48,
  95,
  16,
  208,
  255,
  116,
  182,
  239,
  84,
  218,
  184,
  53,
  181,
  225,
  207,
];
const List<int> _ag1ResponseKey = [
  122,
  63,
  140,
  29,
  94,
  155,
  47,
  10,
  108,
  77,
  126,
  139,
  31,
  58,
  92,
  157,
  14,
  43,
  111,
  74,
  129,
];

/// ptlogin 的 `hash33`：用于 `ptqrtoken`（init=0）与 `g_tk`（init=5381）。
int qqHash33(String value, {int init = 0}) {
  var hash = init;
  for (final code in value.runes) {
    hash = (hash + ((hash << 5) + code)) & 0x7fffffff;
  }
  return hash;
}

/// `musics.fcg` 的 `zzc` 请求签名：基于实际发送的 JSON 字符串。
String qqWebSign(String body) {
  final digest = crypto.sha1.convert(utf8.encode(body)).bytes;
  final hash = StringBuffer();
  for (final byte in digest) {
    hash.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
  }
  final hex = hash.toString();

  const part1Indexes = [23, 14, 6, 36, 16, 40, 7, 19];
  const part2Indexes = [16, 1, 32, 12, 19, 27, 8, 5];
  const scramble = [
    89,
    39,
    179,
    150,
    218,
    82,
    58,
    252,
    177,
    52,
    186,
    123,
    120,
    64,
    242,
    133,
    143,
    161,
    121,
    179,
  ];
  final part1 = StringBuffer();
  for (final index in part1Indexes) {
    if (index < hex.length) part1.write(hex[index]);
  }
  final part2 = StringBuffer();
  for (final index in part2Indexes) {
    part2.write(hex[index]);
  }
  final part3 = <int>[];
  for (var i = 0; i < scramble.length; i += 1) {
    final byte = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    part3.add(scramble[i] ^ byte);
  }
  final encoded = base64.encode(part3).replaceAll(RegExp(r'[/\\+=]'), '');
  return 'zzc$part1$encoded$part2'.toLowerCase();
}

/// `ag-1` 请求加密：随机 12 字节 nonce + AES-128-GCM 密文 + tag 的 Base64。
String qqEncryptAg1(String body, {Uint8List? nonce}) {
  final iv = nonce ?? _randomNonce();
  if (iv.length != 12) {
    throw ArgumentError.value(iv.length, 'nonce', '必须为 12 字节');
  }
  final plain = utf8.encode(body);
  final cipher = _aesGcmEncrypt(plain, _ag1RequestKey, iv);
  final packet = Uint8List(12 + cipher.length);
  packet.setRange(0, 12, iv);
  packet.setRange(12, packet.length, cipher);
  return base64.encode(packet);
}

/// `ag-1` 响应解码：响应字节按固定密钥循环 XOR 后解析为 JSON。
Map<String, dynamic> qqDecodeAg1(Uint8List bytes) {
  final decoded = Uint8List(bytes.length);
  for (var i = 0; i < bytes.length; i += 1) {
    decoded[i] = bytes[i] ^ _ag1ResponseKey[i % _ag1ResponseKey.length];
  }
  final text = utf8.decode(decoded, allowMalformed: true);
  final json = jsonDecode(text);
  if (json is! Map) {
    throw const FormatException('ag-1 response is not a JSON object');
  }
  return json.cast<String, dynamic>();
}

Uint8List _randomNonce() {
  Random random;
  try {
    random = Random.secure();
  } catch (_) {
    random = Random();
  }
  return Uint8List.fromList([
    for (var i = 0; i < 12; i += 1) random.nextInt(256),
  ]);
}

// ---------------------------------------------------------------------------
// AES-128-GCM（仅加密方向；QQ ag-1 响应只用 XOR，不需要 AES 解密）。
// ---------------------------------------------------------------------------

List<int> _aesGcmEncrypt(List<int> plain, List<int> key, List<int> nonce) {
  final expanded = _expandAes128Key(key);
  final h = _aesEncryptBlock(List<int>.filled(16, 0), expanded);
  final j0 = Uint8List(16)..setRange(0, 12, nonce);
  j0[15] = 1;
  final tagMask = _aesEncryptBlock(j0, expanded);

  final cipher = Uint8List(plain.length);
  final counter = Uint8List.fromList(j0);
  for (var offset = 0; offset < plain.length; offset += 16) {
    _inc32(counter);
    final stream = _aesEncryptBlock(counter, expanded);
    final end = min(offset + 16, plain.length);
    for (var i = offset; i < end; i += 1) {
      cipher[i] = plain[i] ^ stream[i - offset];
    }
  }

  final tag = _ghash(h, cipher);
  for (var i = 0; i < 16; i += 1) {
    tag[i] ^= tagMask[i];
  }
  final out = Uint8List(cipher.length + 16);
  out.setRange(0, cipher.length, cipher);
  out.setRange(cipher.length, out.length, tag);
  return out;
}

void _inc32(Uint8List counter) {
  for (var i = 15; i >= 12; i -= 1) {
    counter[i] = (counter[i] + 1) & 0xff;
    if (counter[i] != 0) break;
  }
}

List<int> _ghash(List<int> h, List<int> cipher) {
  final bigH = _bytesToBigInt(h);
  var x = BigInt.zero;
  for (var offset = 0; offset < cipher.length; offset += 16) {
    final block = Uint8List(16);
    final end = min(offset + 16, cipher.length);
    block.setRange(0, end - offset, cipher.sublist(offset, end));
    x = _gf128Mul(x ^ _bytesToBigInt(block), bigH);
  }
  final lengthBlock = Uint8List(16);
  final bitLength = BigInt.from(cipher.length * 8);
  final low = bitLength & ((BigInt.one << 64) - BigInt.one);
  final lowBytes = _bigIntToBytes(low, 8);
  lengthBlock.setRange(8, 16, lowBytes);
  x = _gf128Mul(x ^ _bytesToBigInt(lengthBlock), bigH);
  return _bigIntToBytes(x, 16);
}

BigInt _bytesToBigInt(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte);
  }
  return value;
}

Uint8List _bigIntToBytes(BigInt value, int length) {
  final out = Uint8List(length);
  var current = value;
  for (var i = length - 1; i >= 0; i -= 1) {
    out[i] = (current & BigInt.from(0xff)).toInt();
    current = current >> 8;
  }
  return out;
}

final BigInt _gcmR = BigInt.from(0xe1) << 120;

BigInt _gf128Mul(BigInt x, BigInt y) {
  var z = BigInt.zero;
  var v = y;
  for (var i = 127; i >= 0; i -= 1) {
    if (((x >> i) & BigInt.one) == BigInt.one) {
      z ^= v;
    }
    if ((v & BigInt.one) == BigInt.zero) {
      v = v >> 1;
    } else {
      v = (v >> 1) ^ _gcmR;
    }
  }
  return z;
}

List<int> _expandAes128Key(List<int> key) {
  if (key.length != 16) {
    throw ArgumentError.value(key.length, 'key', 'AES-128 密钥必须为 16 字节');
  }
  final w = List<int>.filled(176, 0);
  w.setRange(0, 16, key);
  final rcon = [0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36];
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

List<int> _aesEncryptBlock(List<int> input, List<int> roundKeys) {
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
  return state;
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
