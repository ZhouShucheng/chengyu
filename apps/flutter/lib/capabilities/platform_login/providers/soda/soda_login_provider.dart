import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;

import '../../../music_feed/music_feed_http.dart';
import '../../../music_feed/sources/soda/soda_car_protocol.dart';
import '../../../music_feed/sources/soda/soda_identity.dart';
import '../../platform_login_types.dart';
import 'soda_car_crypto.dart';

/// 汽水音乐登录：抖音开放平台车机 OAuth 扫码。
///
/// 二维码是 `open.douyin.com/oauth/get_qrcode/` 下发的 PNG，内容为
/// `aweme://authorizedy?...` 深链，抖音 App 可直接识别并确认，不依赖网页。
/// 确认后换取 access_code、P-256 guard 证书与 ticket，再读取账号资料；
/// 凭据只由控制器保存到本机保险库，不打印、不回显。
class SodaLoginProvider implements PlatformLoginProvider {
  SodaLoginProvider({
    PlatformLoginTransport? transport,
    SodaIdentityStore? identityStore,
    DateTime Function()? now,
    this.random,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _identityStore = identityStore ?? MemorySodaIdentityStore(),
       _now = now ?? DateTime.now;

  static const String providerId = 'soda';

  static const _oauthBase = 'https://open.douyin.com';
  static const _qishuiBase = 'https://open.qishui.com';
  static const _ticketBase = 'https://open-client.douyin.com';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final SodaIdentityStore _identityStore;
  final DateTime Function() _now;
  final Random? random;
  final Map<String, String> _qrDeviceIds = {};

  @override
  String get id => providerId;

  @override
  String get name => '汽水音乐·车机版';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final identity = await _identityStore.load();
    final deviceId = identity.resolvedCarDeviceId;
    final uri = Uri.parse('$_oauthBase/oauth/get_qrcode/')
        .replace(queryParameters: _qrParams());
    final json = await _requestJson(
      'GET',
      uri.toString(),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
      },
    );
    final errorCode = _oauthErrorCode(json);
    if (errorCode != 0) {
      final description = _string(_unwrapData(json)['description']);
      throw PlatformLoginException('UPSTREAM', description ?? '二维码获取失败，请稍后重试');
    }
    final data = _unwrapData(json);
    final token = _string(data['token']);
    final qrcode = _string(data['qrcode']);
    if (token == null || qrcode == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    _qrDeviceIds[token] = deviceId;
    final image = qrcode.startsWith('data:image/')
        ? qrcode
        : 'data:image/png;base64,$qrcode';
    return PlatformQrLogin(
      token: token,
      imageDataUrl: image,
      expireAt: _now().add(const Duration(minutes: 5)),
      title: '抖音扫码登录',
      description: '打开抖音 App 扫一扫并确认登录，也可截图后识别',
    );
  }

  @override
  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login) async {
    final token = login.token.trim();
    if (token.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码信息无效，请刷新重试');
    }
    final uri = Uri.parse('$_oauthBase/oauth/check_qrcode/').replace(
      queryParameters: {
        ..._qrParams(),
        'token': token,
        'timestamp': '${_now().millisecondsSinceEpoch}',
      },
    );
    final json = await _requestJson(
      'GET',
      uri.toString(),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
      },
    );
    final errorCode = _oauthErrorCode(json);
    if (errorCode != 0) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final data = _unwrapData(json);
    final status = (_string(data['status']) ?? '').toLowerCase();
    switch (status) {
      case 'new':
        return const PlatformQrStatus.waiting();
      case 'scanned':
        return const PlatformQrStatus.scanned();
      case 'expired':
        _qrDeviceIds.remove(token);
        return const PlatformQrStatus.expired();
      case 'refused':
        _qrDeviceIds.remove(token);
        return const PlatformQrStatus.failed('已取消扫码登录');
      case 'confirmed':
        final authCode = _string(data['code']) ?? _string(data['auth_code']);
        if (authCode == null) {
          throw const PlatformLoginException('BAD_RESPONSE', '登录确认失败，请刷新二维码重试');
        }
        final deviceId =
            _qrDeviceIds[token] ??
            (await _identityStore.load()).resolvedCarDeviceId;
        final result = await _completeLogin(authCode, deviceId);
        _qrDeviceIds.remove(token);
        return PlatformQrStatus.confirmed(result);
      default:
        return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
  }

  @override
  Future<PlatformLoginResult> fetchProfile(String credential) async {
    var current = _SodaCarCredential.tryParse(credential);
    if (current == null) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录状态无效，请重新扫码');
    }
    final expiresAt = current.expiresAt;
    if (expiresAt > 0 && _now().millisecondsSinceEpoch > expiresAt - 3600000) {
      current = await _refreshCredential(current);
    }
    final profile = await _fetchProfile(current);
    final userId = profile.id.trim().isNotEmpty
        ? profile.id.trim()
        : current.userId;
    final updated = current.copyWith(userId: userId);
    return PlatformLoginResult(
      credential: updated.toJsonString(),
      profile: profile,
    );
  }

  @override
  bool acceptsCredential(String credential) =>
      _SodaCarCredential.tryParse(credential) != null;

  @override
  void cancelQrLogin(PlatformQrLogin login) {
    _qrDeviceIds.remove(login.token);
  }

  @override
  Future<void> close() async {
    _qrDeviceIds.clear();
    if (_ownsTransport) await _transport.close();
  }

  Map<String, String> _qrParams() => {
    'aid': '1128',
    'client_key': sodaCarClientKey,
    'scope': sodaCarScope,
    'state': '',
    'next': '',
    'jump_type': 'native',
    'optional_scope_check': '',
    'optional_scope_uncheck': '',
    'customize_params': '{"source":"pc_auth","not_skip_confirm":"true"}',
    'source_from': 'native',
    'device_platform': 'android',
    'app_identity': crypto.md5
        .convert(utf8.encode('com.luna.music.car'))
        .toString(),
    'signature': sodaCarSignature,
  };

  Map<String, String> _platformParams(String deviceId) => sodaCarPlatformParams(
    deviceId,
    now: _now(),
    nonce: (random ?? Random()).nextInt(65536),
  );

  Future<PlatformLoginResult> _completeLogin(
    String authCode,
    String deviceId,
  ) async {
    final accessUri =
        Uri.parse('$_qishuiBase$sodaCarPlatformPrefix/access/code/get/')
            .replace(
              queryParameters: {
                'auth_code': authCode,
                ..._platformParams(deviceId),
              },
            );
    final accessJson = await _requestJson(
      'GET',
      accessUri.toString(),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
      },
    );
    _checkPlatformError(accessJson);
    final accessRoot = _unwrapData(accessJson);
    final access = _map(accessRoot['data']) ?? accessRoot;
    final accessCode = _string(access['access_code']);
    if (accessCode == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录凭据缺失，请刷新二维码重试');
    }
    final openId =
        _string(access['open_id']) ?? _string(access['open_uid']) ?? '';
    final expiresAt = _credentialExpiry(access['expires_time']);
    final guard = generateSodaCarGuard(random: random);
    final exchanged = await _exchangeTicket(
      accessCode: accessCode,
      openId: openId,
      csrB64: guard.csrB64,
    );
    final credential = _SodaCarCredential(
      deviceId: deviceId,
      ticket: exchanged.ticket,
      guardKey: guard.privateKeyB64,
      guardCert: exchanged.guardCert,
      guardTsSign: exchanged.guardTsSign,
      accessCode: accessCode,
      openId: openId,
      userId: '',
      expiresAt: expiresAt,
    );
    final profile = await _fetchProfile(credential);
    final userId = profile.id.trim().isNotEmpty ? profile.id.trim() : openId;
    final updated = credential.copyWith(userId: userId);
    return PlatformLoginResult(
      credential: updated.toJsonString(),
      profile: profile,
    );
  }

  Future<({String ticket, String guardTsSign, String guardCert})>
  _exchangeTicket({
    required String accessCode,
    required String openId,
    String? csrB64,
    String? guardCert,
  }) async {
    final uri = Uri.parse('$_ticketBase/passport/open/get_access_ticket/')
        .replace(
          queryParameters: const {
            'aid': '1128',
            'client_key': sodaCarClientKey,
            'device_platform': 'android',
          },
        );
    final response = await _request(
      'POST',
      uri.toString(),
      headers: {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
        'Content-Type': 'application/x-www-form-urlencoded',
        'bd-ticket-guard-version': '1',
        'bd-ticket-guard-client-csr': ?csrB64,
        'bd-ticket-guard-client-cert': ?guardCert,
      },
      body:
          'access_code=${Uri.encodeQueryComponent(accessCode)}'
          '&open_id=${Uri.encodeQueryComponent(openId)}',
    );
    final raw = response.headers['bd-ticket-guard-server-data'];
    if (raw == null || raw.trim().isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录授权失败，请刷新二维码重试');
    }
    Map<String, dynamic> server;
    try {
      final decoded = jsonDecode(utf8.decode(base64Decode(raw.trim())));
      if (decoded is! Map) {
        throw const FormatException('invalid guard data');
      }
      server = decoded.cast<String, dynamic>();
    } catch (_) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录授权数据格式不正确');
    }
    final ticket = _string(server['ticket']);
    final tsSign = _string(server['ts_sign']);
    final rawCert = server['client_cert'];
    if (ticket == null ||
        tsSign == null ||
        rawCert is! String ||
        rawCert.trim().isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录授权证书不完整');
    }
    final cert = rawCert.contains('-----BEGIN')
        ? base64.encode(utf8.encode(rawCert))
        : rawCert.trim();
    return (ticket: ticket, guardTsSign: tsSign, guardCert: cert);
  }

  Future<_SodaCarCredential> _refreshCredential(
    _SodaCarCredential credential,
  ) async {
    final uri =
        Uri.parse('$_qishuiBase$sodaCarPlatformPrefix/access/code/refresh/')
            .replace(
              queryParameters: {
                'access_code': credential.accessCode,
                ..._platformParams(credential.deviceId),
              },
            );
    final json = await _requestJson(
      'GET',
      uri.toString(),
      headers: const {
        'Accept': 'application/json',
        'User-Agent': sodaCarUserAgent,
      },
    );
    _checkPlatformError(json, authCodes: true);
    final root = _unwrapData(json);
    final access = _map(root['data']) ?? root;
    final accessCode = _string(access['access_code']);
    if (accessCode == null) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    final openId =
        _string(access['open_id']) ??
        _string(access['open_uid']) ??
        credential.openId;
    final expiresAt = _credentialExpiry(access['expires_time']);
    final exchanged = await _exchangeTicket(
      accessCode: accessCode,
      openId: openId,
      guardCert: credential.guardCert,
    );
    return credential.copyWith(
      ticket: exchanged.ticket,
      guardTsSign: exchanged.guardTsSign,
      guardCert: exchanged.guardCert,
      accessCode: accessCode,
      openId: openId,
      expiresAt: expiresAt,
    );
  }

  Future<PlatformAccountProfile> _fetchProfile(
    _SodaCarCredential credential,
  ) async {
    final uri = Uri.parse('$_oauthBase$sodaCarPlatformPrefix/me/info/')
        .replace(queryParameters: _platformParams(credential.deviceId));
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': sodaCarUserAgent,
      'Content-Type': 'application/json; charset=utf-8',
      ...sodaCarGuardHeaders(
        ticket: credential.ticket,
        guardTsSign: credential.guardTsSign,
        guardCert: credential.guardCert,
        privateKeyB64: credential.guardKey,
        path: '/me/info/',
        now: _now(),
      ),
    };
    final body = jsonEncode({
      'common_params': {
        if (credential.userId.trim().isNotEmpty)
          'user_id': credential.userId.trim(),
      },
    });
    final json = await _requestJson(
      'POST',
      uri.toString(),
      headers: headers,
      body: body,
    );
    _checkPlatformError(json, authCodes: true);
    final data = _unwrapData(json);
    final nested = _map(data['data']) ?? data;
    final info = _map(nested['my_info']) ?? _map(nested['user']) ?? nested;
    final id = _idString(info['id']);
    if (id == null || !_isAccountId(id)) {
      throw const PlatformLoginException('BAD_RESPONSE', '账号信息无效，请重新扫码');
    }
    return PlatformAccountProfile(
      id: id,
      nickname: _string(info['nickname']) ?? _string(info['name']) ?? '',
      isVip:
          info['is_vip'] == true ||
          info['is_vip'] == 1 ||
          info['is_vip'] == '1',
      vipStage: _string(info['vip_stage']) ?? '',
    );
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String url, {
    required Map<String, String> headers,
    String? body,
  }) async {
    final response = await _request(method, url, headers: headers, body: body);
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw const PlatformLoginException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    if (decoded is! Map) {
      throw const PlatformLoginException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    return decoded.cast<String, dynamic>();
  }

  Future<PlatformLoginHttpResponse> _request(
    String method,
    String url, {
    required Map<String, String> headers,
    String? body,
  }) async {
    PlatformLoginHttpResponse response;
    try {
      response = await _transport.send(
        PlatformLoginHttpRequest(
          method: method,
          url: url,
          headers: headers,
          body: body,
        ),
      );
    } catch (_) {
      throw const PlatformLoginException('NETWORK', '网络异常，请检查网络后重试');
    }
    if (response.status < 200 || response.status >= 300) {
      if (response.status == 401 || response.status == 403) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      if (response.status >= 500) {
        throw const PlatformLoginException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
      }
      throw PlatformLoginException(
        'HTTP_${response.status}',
        '汽水音乐请求失败（${response.status}）',
      );
    }
    return response;
  }

  int _oauthErrorCode(Map<String, dynamic> json) {
    final data = _unwrapData(json);
    return _int(json['error_code']) ??
        _int(json['err_no']) ??
        _int(data['error_code']) ??
        0;
  }

  void _checkPlatformError(
    Map<String, dynamic> json, {
    bool authCodes = false,
  }) {
    final data = _unwrapData(json);
    final code =
        _int(json['err_no']) ??
        _int(json['error_code']) ??
        _int(data['error_code']) ??
        0;
    if (code == 0) return;
    if (authCodes &&
        const {28001003, 28001007, 28001008, 10007}.contains(code)) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    throw const PlatformLoginException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> json) {
    final data = _map(json['data']);
    if (data == null) return json;
    return data;
  }

  int _credentialExpiry(Object? raw) {
    final value = _int(raw) ?? 0;
    final now = _now().millisecondsSinceEpoch;
    if (value > 1000000000000) return value;
    if (value > 1000000000) return value * 1000;
    if (value > 0) return now + value * 1000;
    return now + 6 * 3600 * 1000;
  }
}

class _SodaCarCredential {
  const _SodaCarCredential({
    required this.deviceId,
    required this.ticket,
    required this.guardKey,
    required this.guardCert,
    required this.guardTsSign,
    required this.accessCode,
    required this.openId,
    required this.userId,
    required this.expiresAt,
  });

  final String deviceId;
  final String ticket;
  final String guardKey;
  final String guardCert;
  final String guardTsSign;
  final String accessCode;
  final String openId;
  final String userId;
  final int expiresAt;

  _SodaCarCredential copyWith({
    String? ticket,
    String? guardCert,
    String? guardTsSign,
    String? accessCode,
    String? openId,
    String? userId,
    int? expiresAt,
  }) => _SodaCarCredential(
    deviceId: deviceId,
    ticket: ticket ?? this.ticket,
    guardKey: guardKey,
    guardCert: guardCert ?? this.guardCert,
    guardTsSign: guardTsSign ?? this.guardTsSign,
    accessCode: accessCode ?? this.accessCode,
    openId: openId ?? this.openId,
    userId: userId ?? this.userId,
    expiresAt: expiresAt ?? this.expiresAt,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'deviceId': deviceId,
    'ticket': ticket,
    'guardKey': guardKey,
    'guardCert': guardCert,
    'guardTsSign': guardTsSign,
    'accessCode': accessCode,
    'openId': openId,
    'userId': userId,
    'expiresAt': expiresAt,
  };

  String toJsonString() => jsonEncode(toJson());

  static _SodaCarCredential? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final deviceId = _string(map['deviceId']);
      final ticket = _string(map['ticket']);
      final guardKey = _string(map['guardKey']);
      final guardCert = _string(map['guardCert']);
      final guardTsSign = _string(map['guardTsSign']);
      final accessCode = _string(map['accessCode']);
      if (deviceId == null ||
          ticket == null ||
          guardKey == null ||
          guardCert == null ||
          guardTsSign == null ||
          accessCode == null) {
        return null;
      }
      return _SodaCarCredential(
        deviceId: deviceId,
        ticket: ticket,
        guardKey: guardKey,
        guardCert: guardCert,
        guardTsSign: guardTsSign,
        accessCode: accessCode,
        openId: _string(map['openId']) ?? '',
        userId: _string(map['userId']) ?? '',
        expiresAt: _int(map['expiresAt']) ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

String? _idString(Object? raw) {
  if (raw is num) return raw.toString();
  return _string(raw);
}

bool _isAccountId(String value) =>
    value.isNotEmpty &&
    value.length <= 512 &&
    !RegExp(r'[\s\x00-\x1f\x7f]').hasMatch(value);

int? _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}
