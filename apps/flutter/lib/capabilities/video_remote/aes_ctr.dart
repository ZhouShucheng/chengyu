import 'dart:typed_data';

/// 纯 Dart 的 AES-128-CTR：用于 CENC 分集的按样本解密。
///
/// 只实现 CTR 所需部分（AES-128 单块加密 + 计数器递增），不引入额外依赖。
/// 实例保存当前计数器与未消费的密钥流，支持子样本加密时跳过明文字节后继续。
class Aes128Ctr {
  Aes128Ctr(Uint8List key, Uint8List iv) : _roundKeys = _expandKey(key) {
    if (key.length != 16) {
      throw ArgumentError.value(key.length, 'key', 'AES-128 需要 16 字节密钥');
    }
    if (iv.isEmpty || iv.length > 16) {
      throw ArgumentError.value(iv.length, 'iv', 'IV 长度必须为 1–16 字节');
    }
    _counter = Uint8List(16)..setRange(0, iv.length, iv);
    _keystream = Uint8List(16);
    _keystreamPos = 16;
  }

  final Uint8List _roundKeys;
  late final Uint8List _counter;
  late final Uint8List _keystream;
  int _keystreamPos = 16;

  /// 返回与输入等长的新字节串，不修改输入。
  Uint8List process(Uint8List input) {
    final output = Uint8List(input.length);
    for (var i = 0; i < input.length; i++) {
      if (_keystreamPos == 16) {
        _encryptBlock(_counter, _keystream);
        _incrementCounter();
        _keystreamPos = 0;
      }
      output[i] = input[i] ^ _keystream[_keystreamPos++];
    }
    return output;
  }

  void _incrementCounter() {
    for (var i = 15; i >= 0; i--) {
      final next = (_counter[i] + 1) & 0xff;
      _counter[i] = next;
      if (next != 0) return;
    }
  }

  static Uint8List _expandKey(Uint8List key) {
    if (key.length != 16) {
      throw ArgumentError.value(key.length, 'key', 'AES-128 需要 16 字节密钥');
    }
    final expanded = Uint8List(176);
    expanded.setRange(0, 16, key);
    var bytesGenerated = 16;
    var rcon = 1;
    final temp = Uint8List(4);
    while (bytesGenerated < 176) {
      temp.setRange(0, 4, expanded, bytesGenerated - 4);
      if (bytesGenerated % 16 == 0) {
        // RotWord + SubWord + Rcon
        final t = temp[0];
        temp[0] = _sBox[temp[1]] ^ rcon;
        temp[1] = _sBox[temp[2]];
        temp[2] = _sBox[temp[3]];
        temp[3] = _sBox[t];
        rcon = _xtime(rcon);
      }
      for (var i = 0; i < 4; i++) {
        expanded[bytesGenerated + i] =
            expanded[bytesGenerated - 16 + i] ^ temp[i];
      }
      bytesGenerated += 4;
    }
    return expanded;
  }

  void _encryptBlock(Uint8List input, Uint8List output) {
    final state = Uint8List(16);
    for (var i = 0; i < 16; i++) {
      state[i] = input[i] ^ _roundKeys[i];
    }
    for (var round = 1; round < 10; round++) {
      _subBytes(state);
      _shiftRows(state);
      _mixColumns(state);
      final base = round * 16;
      for (var i = 0; i < 16; i++) {
        state[i] ^= _roundKeys[base + i];
      }
    }
    _subBytes(state);
    _shiftRows(state);
    for (var i = 0; i < 16; i++) {
      output[i] = state[i] ^ _roundKeys[160 + i];
    }
  }

  static void _subBytes(Uint8List state) {
    for (var i = 0; i < 16; i++) {
      state[i] = _sBox[state[i]];
    }
  }

  static void _shiftRows(Uint8List s) {
    // state 为列主序：s[row + 4 * col]。
    final t = Uint8List.fromList(s);
    // row 1 左移 1
    for (var c = 0; c < 4; c++) {
      s[1 + 4 * c] = t[1 + 4 * ((c + 1) % 4)];
    }
    // row 2 左移 2
    for (var c = 0; c < 4; c++) {
      s[2 + 4 * c] = t[2 + 4 * ((c + 2) % 4)];
    }
    // row 3 左移 3
    for (var c = 0; c < 4; c++) {
      s[3 + 4 * c] = t[3 + 4 * ((c + 3) % 4)];
    }
  }

  static void _mixColumns(Uint8List s) {
    for (var c = 0; c < 4; c++) {
      final i = 4 * c;
      final a0 = s[i];
      final a1 = s[i + 1];
      final a2 = s[i + 2];
      final a3 = s[i + 3];
      final t = a0 ^ a1 ^ a2 ^ a3;
      s[i] ^= t ^ _xtime(a0 ^ a1);
      s[i + 1] ^= t ^ _xtime(a1 ^ a2);
      s[i + 2] ^= t ^ _xtime(a2 ^ a3);
      s[i + 3] ^= t ^ _xtime(a3 ^ a0);
    }
  }

  static int _xtime(int value) {
    final shifted = (value << 1) & 0xff;
    return shifted ^ (value & 0x80 != 0 ? 0x1b : 0);
  }

  static const List<int> _sBox = [
    0x63,
    0x7c,
    0x77,
    0x7b,
    0xf2,
    0x6b,
    0x6f,
    0xc5,
    0x30,
    0x01,
    0x67,
    0x2b,
    0xfe,
    0xd7,
    0xab,
    0x76,
    0xca,
    0x82,
    0xc9,
    0x7d,
    0xfa,
    0x59,
    0x47,
    0xf0,
    0xad,
    0xd4,
    0xa2,
    0xaf,
    0x9c,
    0xa4,
    0x72,
    0xc0,
    0xb7,
    0xfd,
    0x93,
    0x26,
    0x36,
    0x3f,
    0xf7,
    0xcc,
    0x34,
    0xa5,
    0xe5,
    0xf1,
    0x71,
    0xd8,
    0x31,
    0x15,
    0x04,
    0xc7,
    0x23,
    0xc3,
    0x18,
    0x96,
    0x05,
    0x9a,
    0x07,
    0x12,
    0x80,
    0xe2,
    0xeb,
    0x27,
    0xb2,
    0x75,
    0x09,
    0x83,
    0x2c,
    0x1a,
    0x1b,
    0x6e,
    0x5a,
    0xa0,
    0x52,
    0x3b,
    0xd6,
    0xb3,
    0x29,
    0xe3,
    0x2f,
    0x84,
    0x53,
    0xd1,
    0x00,
    0xed,
    0x20,
    0xfc,
    0xb1,
    0x5b,
    0x6a,
    0xcb,
    0xbe,
    0x39,
    0x4a,
    0x4c,
    0x58,
    0xcf,
    0xd0,
    0xef,
    0xaa,
    0xfb,
    0x43,
    0x4d,
    0x33,
    0x85,
    0x45,
    0xf9,
    0x02,
    0x7f,
    0x50,
    0x3c,
    0x9f,
    0xa8,
    0x51,
    0xa3,
    0x40,
    0x8f,
    0x92,
    0x9d,
    0x38,
    0xf5,
    0xbc,
    0xb6,
    0xda,
    0x21,
    0x10,
    0xff,
    0xf3,
    0xd2,
    0xcd,
    0x0c,
    0x13,
    0xec,
    0x5f,
    0x97,
    0x44,
    0x17,
    0xc4,
    0xa7,
    0x7e,
    0x3d,
    0x64,
    0x5d,
    0x19,
    0x73,
    0x60,
    0x81,
    0x4f,
    0xdc,
    0x22,
    0x2a,
    0x90,
    0x88,
    0x46,
    0xee,
    0xb8,
    0x14,
    0xde,
    0x5e,
    0x0b,
    0xdb,
    0xe0,
    0x32,
    0x3a,
    0x0a,
    0x49,
    0x06,
    0x24,
    0x5c,
    0xc2,
    0xd3,
    0xac,
    0x62,
    0x91,
    0x95,
    0xe4,
    0x79,
    0xe7,
    0xc8,
    0x37,
    0x6d,
    0x8d,
    0xd5,
    0x4e,
    0xa9,
    0x6c,
    0x56,
    0xf4,
    0xea,
    0x65,
    0x7a,
    0xae,
    0x08,
    0xba,
    0x78,
    0x25,
    0x2e,
    0x1c,
    0xa6,
    0xb4,
    0xc6,
    0xe8,
    0xdd,
    0x74,
    0x1f,
    0x4b,
    0xbd,
    0x8b,
    0x8a,
    0x70,
    0x3e,
    0xb5,
    0x66,
    0x48,
    0x03,
    0xf6,
    0x0e,
    0x61,
    0x35,
    0x57,
    0xb9,
    0x86,
    0xc1,
    0x1d,
    0x9e,
    0xe1,
    0xf8,
    0x98,
    0x11,
    0x69,
    0xd9,
    0x8e,
    0x94,
    0x9b,
    0x1e,
    0x87,
    0xe9,
    0xce,
    0x55,
    0x28,
    0xdf,
    0x8c,
    0xa1,
    0x89,
    0x0d,
    0xbf,
    0xe6,
    0x42,
    0x68,
    0x41,
    0x99,
    0x2d,
    0x0f,
    0xb0,
    0x54,
    0xbb,
    0x16,
  ];
}
