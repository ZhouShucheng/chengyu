import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_car_crypto.dart';

void main() {
  test('P-256 密钥生成、ECDSA 签名验证与 CSR 结构', () {
    final guard = generateSodaCarGuard(random: Random(7));
    final privateD = parseSodaCarPrivateKey(guard.privateKeyB64);
    expect(privateD, guard.privateKeyD);
    final (publicX, publicY) = deriveSodaCarPublicKey(privateD);

    final message = utf8.encode(
      'ticket=test&path=/api/luna/v1/platform/me/info/&timestamp=1',
    );
    final signature = signSodaCarMessage(message, privateD, random: Random(9));
    expect(signature.first, 0x30);
    expect(
      verifySodaCarSignature(message, signature, publicX, publicY),
      isTrue,
    );
    expect(
      verifySodaCarSignature(
        utf8.encode('tampered'),
        signature,
        publicX,
        publicY,
      ),
      isFalse,
    );

    final pem = utf8.decode(base64Decode(guard.csrB64));
    expect(pem, startsWith('-----BEGIN CERTIFICATE REQUEST-----\n'));
    expect(pem, endsWith('-----END CERTIFICATE REQUEST-----\n'));
    final body = pem
        .split('\n')
        .where((line) => line.isNotEmpty && !line.startsWith('-----'))
        .join();
    final csrDer = base64Decode(body);
    expect(csrDer.first, 0x30);
    // CSR 应包含 CN=bd-ticket-guard 与 ecdsa-with-SHA256 OID。
    expect(
      utf8.decode(csrDer, allowMalformed: true),
      contains('bd-ticket-guard'),
    );
    expect(
      _containsSublist(csrDer, const [
        0x2A,
        0x86,
        0x48,
        0xCE,
        0x3D,
        0x04,
        0x03,
        0x02,
      ]),
      isTrue,
    );
  });

  test('ticket-guard 请求头包含签名与证书', () {
    final guard = generateSodaCarGuard(random: Random(11));
    final headers = sodaCarGuardHeaders(
      ticket: 'ticket-123',
      guardTsSign: 'ts-sign',
      guardCert: 'cert',
      privateKeyB64: guard.privateKeyB64,
      path: '/me/info/',
      now: DateTime.fromMillisecondsSinceEpoch(1700000000000),
    );
    expect(headers['access-token'], 'ticket-123');
    expect(headers['bd-ticket-guard-version'], '1');
    expect(headers['bd-ticket-guard-client-cert'], 'cert');
    final data = jsonDecode(
      utf8.decode(base64Decode(headers['bd-ticket-guard-client-data']!)),
    ) as Map<String, dynamic>;
    expect(data['ts_sign'], 'ts-sign');
    expect(data['req_content'], 'ticket,path,timestamp');
    expect(data['timestamp'], 1700000000);
    expect(data['req_sign'], isA<String>());
  });
}

bool _containsSublist(List<int> data, List<int> pattern) {
  for (var i = 0; i + pattern.length <= data.length; i += 1) {
    var match = true;
    for (var j = 0; j < pattern.length; j += 1) {
      if (data[i + j] != pattern[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}
