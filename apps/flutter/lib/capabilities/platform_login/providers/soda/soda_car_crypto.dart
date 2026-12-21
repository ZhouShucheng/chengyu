import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 抖音开放平台车机 ticket-guard 使用的 P-256 密钥 / CSR / ECDSA 签名。
///
/// 纯 Dart 实现，不新增第三方依赖；私钥只保存在本机保险库的登录凭据 JSON 中。
class SodaCarGuard {
  const SodaCarGuard({
    required this.privateKeyD,
    required this.privateKeyB64,
    required this.csrB64,
  });

  final BigInt privateKeyD;
  final String privateKeyB64;

  /// base64(PEM PKCS#10 CSR)，直接放进 `bd-ticket-guard-client-csr` 请求头。
  final String csrB64;
}

class _Point {
  const _Point(this.x, this.y);

  final BigInt x;
  final BigInt y;
}

final BigInt _p = BigInt.parse(
  'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
  radix: 16,
);
final BigInt _a = _p - BigInt.from(3);
final BigInt _n = BigInt.parse(
  'ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551',
  radix: 16,
);
final BigInt _gx = BigInt.parse(
  '6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296',
  radix: 16,
);
final BigInt _gy = BigInt.parse(
  '4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5',
  radix: 16,
);
final _Point _generator = _Point(_gx, _gy);

BigInt _mod(BigInt value, BigInt modulus) {
  final result = value % modulus;
  return result.isNegative ? result + modulus : result;
}

BigInt _modInverse(BigInt value, BigInt modulus) {
  final normalized = _mod(value, modulus);
  if (normalized == BigInt.zero) {
    throw ArgumentError('value is not invertible');
  }
  return normalized.modInverse(modulus);
}

_Point? _pointAdd(_Point? left, _Point? right) {
  if (left == null) return right;
  if (right == null) return left;
  if (left.x == right.x) {
    if (_mod(left.y + right.y, _p) == BigInt.zero) return null;
    return _pointDouble(left);
  }
  final lambda = _mod(
    (right.y - left.y) * _modInverse(right.x - left.x, _p),
    _p,
  );
  final x3 = _mod(lambda * lambda - left.x - right.x, _p);
  final y3 = _mod(lambda * (left.x - x3) - left.y, _p);
  return _Point(x3, y3);
}

_Point? _pointDouble(_Point? point) {
  if (point == null || point.y == BigInt.zero) return null;
  final lambda = _mod(
    (BigInt.from(3) * point.x * point.x + _a) *
        _modInverse(BigInt.from(2) * point.y, _p),
    _p,
  );
  final x3 = _mod(lambda * lambda - BigInt.from(2) * point.x, _p);
  final y3 = _mod(lambda * (point.x - x3) - point.y, _p);
  return _Point(x3, y3);
}

_Point? _scalarMultiply(BigInt scalar, _Point point) {
  var k = _mod(scalar, _n);
  _Point? result;
  _Point? addend = point;
  while (k > BigInt.zero) {
    if (k.isOdd) result = _pointAdd(result, addend);
    addend = _pointDouble(addend);
    k >>= 1;
  }
  return result;
}

BigInt _bytesToBigInt(List<int> bytes) {
  var value = BigInt.zero;
  for (final byte in bytes) {
    value = (value << 8) | BigInt.from(byte & 0xFF);
  }
  return value;
}

Uint8List _bigIntToBytes(BigInt value, int length) {
  final out = Uint8List(length);
  var current = value;
  for (var i = length - 1; i >= 0; i -= 1) {
    out[i] = (current & BigInt.from(0xFF)).toInt();
    current >>= 8;
  }
  return out;
}

BigInt _randomScalar(Random random) {
  while (true) {
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final value = _bytesToBigInt(bytes);
    if (value > BigInt.zero && value < _n) return value;
  }
}

Random _secureRandom() {
  try {
    return Random.secure();
  } catch (_) {
    return Random();
  }
}

/// 生成新的 P-256 密钥与 PKCS#10 CSR。
SodaCarGuard generateSodaCarGuard({Random? random}) {
  final rng = random ?? _secureRandom();
  final privateD = _randomScalar(rng);
  final publicPoint = _scalarMultiply(privateD, _generator);
  if (publicPoint == null) {
    throw StateError('failed to derive public key');
  }
  final privateKeyB64 = base64.encode(_bigIntToBytes(privateD, 32));
  final csrDer = _buildCsrDer(privateD, publicPoint, rng);
  final pem = StringBuffer()..write('-----BEGIN CERTIFICATE REQUEST-----\n');
  final body = base64.encode(csrDer);
  for (var i = 0; i < body.length; i += 64) {
    final end = i + 64 < body.length ? i + 64 : body.length;
    pem
      ..write(body.substring(i, end))
      ..write('\n');
  }
  pem.write('-----END CERTIFICATE REQUEST-----\n');
  return SodaCarGuard(
    privateKeyD: privateD,
    privateKeyB64: privateKeyB64,
    csrB64: base64.encode(utf8.encode(pem.toString())),
  );
}

/// 用 P-256 私钥对消息做 SHA-256 ECDSA 签名，返回 DER 签名。
Uint8List signSodaCarMessage(
  List<int> message,
  BigInt privateKeyD, {
  Random? random,
}) {
  final rng = random ?? _secureRandom();
  final hash = sha256.convert(message).bytes;
  final z = _bytesToBigInt(hash);
  while (true) {
    final k = _randomScalar(rng);
    final point = _scalarMultiply(k, _generator);
    if (point == null) continue;
    final r = point.x % _n;
    if (r == BigInt.zero) continue;
    final s = _mod(_modInverse(k, _n) * (z + r * privateKeyD), _n);
    if (s == BigInt.zero) continue;
    return _derEncodeEcdsaSignature(r, s);
  }
}

/// 解析 base64 的 P-256 私钥（32 字节大端）。
BigInt parseSodaCarPrivateKey(String privateKeyB64) {
  final bytes = base64.decode(privateKeyB64);
  if (bytes.length != 32) {
    throw const FormatException('invalid P-256 private key');
  }
  final value = _bytesToBigInt(bytes);
  if (value <= BigInt.zero || value >= _n) {
    throw const FormatException('invalid P-256 private key');
  }
  return value;
}

/// 构造 ticket-guard 请求头。
Map<String, String> sodaCarGuardHeaders({
  required String ticket,
  required String guardTsSign,
  required String guardCert,
  required String privateKeyB64,
  required String path,
  DateTime? now,
}) {
  final timestamp = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final content =
      'ticket=$ticket&path=/api/luna/v1/platform$path&timestamp=$timestamp';
  final privateD = parseSodaCarPrivateKey(privateKeyB64);
  final signature = signSodaCarMessage(utf8.encode(content), privateD);
  final data = jsonEncode({
    'ts_sign': guardTsSign,
    'req_content': 'ticket,path,timestamp',
    'req_sign': base64.encode(signature),
    'timestamp': timestamp,
  });
  return {
    'access-token': ticket,
    'bd-ticket-guard-version': '1',
    'bd-ticket-guard-client-cert': guardCert,
    'bd-ticket-guard-client-data': base64.encode(utf8.encode(data)),
  };
}

/// 测试用：验证 P-256 ECDSA DER 签名。
bool verifySodaCarSignature(
  List<int> message,
  List<int> derSignature,
  BigInt publicX,
  BigInt publicY,
) {
  final parsed = _derDecodeEcdsaSignature(derSignature);
  if (parsed == null) return false;
  final r = parsed.$1;
  final s = parsed.$2;
  if (r <= BigInt.zero || r >= _n || s <= BigInt.zero || s >= _n) {
    return false;
  }
  final z = _bytesToBigInt(sha256.convert(message).bytes);
  final w = _modInverse(s, _n);
  final u1 = _mod(z * w, _n);
  final u2 = _mod(r * w, _n);
  final point = _pointAdd(
    _scalarMultiply(u1, _generator),
    _scalarMultiply(u2, _Point(publicX, publicY)),
  );
  return point != null && point.x % _n == r;
}

/// 测试用：从私钥推导公钥坐标。
(BigInt, BigInt) deriveSodaCarPublicKey(BigInt privateKeyD) {
  final point = _scalarMultiply(privateKeyD, _generator);
  if (point == null) throw StateError('invalid private key');
  return (point.x, point.y);
}

Uint8List _buildCsrDer(BigInt privateD, _Point publicPoint, Random random) {
  final subject = _derSequence([
    _derSet([
      _derSequence([
        _derOid(const [0x55, 0x04, 0x03]),
        _derUtf8('bd-ticket-guard'),
      ]),
    ]),
    _derSet([
      _derSequence([
        _derOid(const [0x55, 0x04, 0x0B]),
        _derUtf8(''),
      ]),
    ]),
    _derSet([
      _derSequence([
        _derOid(const [0x55, 0x04, 0x0A]),
        _derUtf8(''),
      ]),
    ]),
  ]);
  final spki = _derSequence([
    _derSequence([
      _derOid(const [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x02, 0x01]),
      _derOid(const [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07]),
    ]),
    _derBitString(
      Uint8List.fromList([
        0x04,
        ..._bigIntToBytes(publicPoint.x, 32),
        ..._bigIntToBytes(publicPoint.y, 32),
      ]),
    ),
  ]);
  final info = _derSequence([
    _derInteger(BigInt.zero),
    subject,
    spki,
    _derTag(0xA0, const []),
  ]);
  final signature = signSodaCarMessage(info, privateD, random: random);
  final algorithm = _derSequence([
    _derOid(const [0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x04, 0x03, 0x02]),
  ]);
  return _derSequence([info, algorithm, _derBitString(signature)]);
}

Uint8List _derEncodeEcdsaSignature(BigInt r, BigInt s) =>
    _derSequence([_derInteger(r), _derInteger(s)]);

(BigInt, BigInt)? _derDecodeEcdsaSignature(List<int> bytes) {
  final seq = _derRead(bytes, 0, 0x30);
  if (seq == null) return null;
  final r = _derReadInteger(bytes, seq.$1);
  if (r == null) return null;
  final s = _derReadInteger(bytes, r.$2);
  if (s == null) return null;
  return (r.$1, s.$1);
}

(int, int)? _derRead(List<int> bytes, int offset, int tag) {
  if (offset + 2 > bytes.length || bytes[offset] != tag) return null;
  var length = bytes[offset + 1];
  var cursor = offset + 2;
  if (length & 0x80 != 0) {
    final count = length & 0x7F;
    if (count == 0 || cursor + count > bytes.length) return null;
    length = 0;
    for (var i = 0; i < count; i += 1) {
      length = (length << 8) | bytes[cursor + i];
    }
    cursor += count;
  }
  if (cursor + length > bytes.length) return null;
  return (cursor, cursor + length);
}

(BigInt, int)? _derReadInteger(List<int> bytes, int offset) {
  final read = _derRead(bytes, offset, 0x02);
  if (read == null) return null;
  final value = _bytesToBigInt(bytes.sublist(read.$1, read.$2));
  return (value, read.$2);
}

Uint8List _derTag(int tag, List<int> content) {
  final length = content.length;
  final header = <int>[tag];
  if (length < 0x80) {
    header.add(length);
  } else if (length < 0x100) {
    header.addAll([0x81, length]);
  } else if (length < 0x10000) {
    header.addAll([0x82, (length >> 8) & 0xFF, length & 0xFF]);
  } else {
    header.addAll([
      0x83,
      (length >> 16) & 0xFF,
      (length >> 8) & 0xFF,
      length & 0xFF,
    ]);
  }
  return Uint8List.fromList([...header, ...content]);
}

Uint8List _derSequence(List<List<int>> parts) =>
    _derTag(0x30, [for (final part in parts) ...part]);

Uint8List _derSet(List<List<int>> parts) =>
    _derTag(0x31, [for (final part in parts) ...part]);

Uint8List _derInteger(BigInt value) {
  if (value == BigInt.zero) return _derTag(0x02, const [0]);
  final bytes = <int>[];
  var current = value;
  while (current > BigInt.zero) {
    bytes.insert(0, (current & BigInt.from(0xFF)).toInt());
    current >>= 8;
  }
  if (bytes.isNotEmpty && bytes.first & 0x80 != 0) {
    bytes.insert(0, 0x00);
  }
  return _derTag(0x02, bytes);
}

Uint8List _derOid(List<int> body) => _derTag(0x06, body);

Uint8List _derUtf8(String value) => _derTag(0x0C, utf8.encode(value));

Uint8List _derBitString(List<int> bytes) => _derTag(0x03, [0x00, ...bytes]);
