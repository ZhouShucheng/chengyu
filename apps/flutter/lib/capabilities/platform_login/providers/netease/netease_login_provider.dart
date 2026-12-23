import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../../music_feed/music_feed_http.dart';
import '../../../music_feed/music_feed_types.dart';
import '../../../music_feed/sources/netease/netease_credential.dart';
import '../../../music_feed/sources/netease/netease_crypto.dart';
import '../../../music_feed/sources/netease/netease_endpoints.dart';
import '../../../music_feed/sources/netease/netease_protocol.dart';
import '../../../music_feed/sources/netease/netease_qr.dart';
import '../../platform_login_types.dart';

/// 网易云音乐扫码登录：新版 PC 协议 eapi 请求 unikey + 本地生成二维码 →
/// 轮询确认 → 账号资料；扫码被风控拦截时支持粘贴 MUSIC_U / Cookie 兜底。
///
/// 登录 Cookie 只由控制器保存到本机保险库，不打印、不回显。扫码 Cookie 不支持
/// 刷新接口，失效后需要重新扫码。
class NeteaseLoginProvider
    implements PlatformLoginProvider, PlatformManualLoginProvider {
  NeteaseLoginProvider({
    PlatformLoginTransport? transport,
    DateTime Function()? now,
    Random? random,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _random = random ?? _createRandom();

  static const String providerId = 'netease';

  static const String _unikeyRoute = '/api/login/qrcode/unikey';
  static const String _pollRoute = '/api/login/qrcode/client/login';
  static const String _accountUrl =
      'https://music.163.com/api/nuser/account/get';
  static const String _riskControlMessage =
      '网易云音乐暂时拦截了本次登录，请稍后重试或切换网络，也可使用粘贴 Cookie 登录';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final Random _random;
  final Map<String, _NeteaseQrSession> _qrSessions = {};
  late final String _deviceId = _randomHex(52);

  @override
  String get id => providerId;

  @override
  String get name => '网易云音乐';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  String get manualLoginLabel => '粘贴 Cookie 登录';

  @override
  String get manualLoginHint =>
      '在浏览器打开 music.163.com 登录后，复制 Cookie 中的 MUSIC_U 或整段 Cookie 粘贴到这里';

  @override
  String get manualLoginInputHint => 'MUSIC_U=... 或完整 Cookie';

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final response = await _sendEapi(_unikeyRoute, const {'type': 5});
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', '二维码获取失败，请稍后重试');
    }
    final root = _decodeJson(response.body);
    final code = neteaseInt(root['code']);
    if (_isRiskControlCode(code)) {
      throw const PlatformLoginException('RISK_CONTROL', _riskControlMessage);
    }
    final unikey = neteaseString(root['unikey']);
    if (unikey == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    final now = _now();
    final expireAt = now.add(const Duration(minutes: 5));
    final token = _randomToken();
    _qrSessions[token] = _NeteaseQrSession(unikey: unikey, expireAt: expireAt);
    final payload = neteaseScanLoginUrl(
      unikey: unikey,
      deviceId: _deviceId,
      now: now,
    );
    final imageDataUrl = neteaseQrPngDataUrl(payload);
    return PlatformQrLogin(
      token: token,
      imageDataUrl: imageDataUrl,
      expireAt: expireAt,
      title: '网易云音乐扫码登录',
      description: '打开网易云音乐 App 扫一扫并确认登录',
    );
  }

  @override
  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login) async {
    final token = login.token.trim();
    final session = _qrSessions[token];
    if (session == null || !_now().isBefore(session.expireAt)) {
      _qrSessions.remove(token);
      return const PlatformQrStatus.expired();
    }
    final response = await _sendEapi(_pollRoute, {
      'key': session.unikey,
      'type': 5,
    });
    if (response.status < 200 || response.status >= 300) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final root = _decodeJsonOrNull(response.body);
    if (root == null) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final code = neteaseInt(root['code']);
    if (_isRiskControlCode(code)) {
      _qrSessions.remove(token);
      return const PlatformQrStatus.failed(_riskControlMessage);
    }
    switch (code) {
      case 800:
        _qrSessions.remove(token);
        return const PlatformQrStatus.expired();
      case 801:
        return const PlatformQrStatus.waiting();
      case 802:
        return const PlatformQrStatus.scanned();
      case 803:
        _qrSessions.remove(token);
        return _completeLogin(root, response);
      default:
        return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
  }

  @override
  Future<PlatformLoginResult> loginWithManualCredential(String input) async {
    var raw = input.trim();
    if (raw.isEmpty) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '请粘贴登录凭据');
    }
    if (raw.toLowerCase().startsWith('cookie:')) {
      raw = raw.substring(7).trim();
    }
    final normalized = raw.replaceAll(RegExp(r'[\r\n]+'), ';').trim();
    String? musicU;
    String? csrf;
    final looksLikeCookie =
        normalized.contains('=') &&
        (normalized.toLowerCase().contains('music_u') ||
            normalized.contains(';'));
    if (looksLikeCookie) {
      final cookies = _parseCookieHeader(normalized);
      musicU = cookies['MUSIC_U']?.trim();
      csrf = cookies['__csrf']?.trim();
      if (musicU == null || musicU.isEmpty) {
        throw const PlatformLoginException(
          'INVALID_CREDENTIAL',
          '未找到 MUSIC_U，请粘贴完整 Cookie 或 MUSIC_U 值',
        );
      }
    } else {
      musicU = normalized;
    }
    if (musicU.contains(RegExp(r'\s'))) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录凭据格式不正确，请重新粘贴',
      );
    }
    final token = csrf != null && csrf.isNotEmpty ? csrf : _randomHex(32);
    final credential = NeteaseCredential(
      musicU: musicU,
      csrf: token,
      deviceId: _deviceId,
    );
    try {
      final result = await _fetchProfileWithCredential(credential);
      return PlatformLoginResult(
        credential: result.$1.toJsonString(),
        profile: result.$2,
      );
    } on PlatformLoginException catch (failure) {
      if (failure.code == 'AUTH_EXPIRED' ||
          failure.code == 'INVALID_CREDENTIAL') {
        throw const PlatformLoginException(
          'INVALID_CREDENTIAL',
          'Cookie 无效或已过期，请重新获取',
        );
      }
      rethrow;
    }
  }

  Future<PlatformQrStatus> _completeLogin(
    Map<String, dynamic> root,
    MusicFeedHttpResponse response,
  ) async {
    final cookies = <String, String>{};
    final rawCookie = neteaseString(root['cookie']);
    if (rawCookie != null) {
      cookies.addAll(_parseCookieHeader(rawCookie));
    }
    for (final header in response.setCookies) {
      cookies.addAll(_parseSetCookie(header));
    }
    final musicU = cookies['MUSIC_U'];
    if (musicU == null || musicU.trim().isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录信息不完整，请刷新二维码重试');
    }
    var csrf = cookies['__csrf']?.trim() ?? '';
    if (csrf.isEmpty) csrf = _randomHex(32);
    var credential = NeteaseCredential(
      musicU: musicU.trim(),
      csrf: csrf,
      deviceId: _deviceId,
    );
    PlatformAccountProfile profile = PlatformAccountProfile(
      id: credential.uid,
      nickname: credential.nickname,
      isVip: credential.isVip,
      vipStage: credential.vipStage,
    );
    try {
      final result = await _fetchProfileWithCredential(credential);
      credential = result.$1;
      profile = result.$2;
    } catch (_) {
      // 资料读取失败不影响已经拿到的登录凭据，后续刷新资料可补齐。
    }
    return PlatformQrStatus.confirmed(
      PlatformLoginResult(
        credential: credential.toJsonString(),
        profile: profile,
      ),
    );
  }

  @override
  Future<PlatformLoginResult> fetchProfile(
    String credential, {
    bool forceRefresh = false,
  }) async {
    final parsed = NeteaseCredential.tryParse(credential);
    if (parsed == null || !parsed.isValid) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录状态无效，请重新扫码');
    }
    final result = await _fetchProfileWithCredential(parsed);
    return PlatformLoginResult(
      credential: result.$1.toJsonString(),
      profile: result.$2,
    );
  }

  Future<(NeteaseCredential, PlatformAccountProfile)>
  _fetchProfileWithCredential(NeteaseCredential credential) async {
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: _accountUrl,
        headers: {
          'Accept': 'application/json',
          'User-Agent': neteaseUserAgent,
          'Referer': neteaseReferer,
          'Cookie': credential.cookieHeader,
        },
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status == 401 || response.status == 403) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    final root = _decodeJson(response.body);
    final code = neteaseInt(root['code']);
    if (code == 301 || code == 302) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (code != null && code != 200) {
      throw const PlatformLoginException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    final profile = neteaseMap(root['profile']);
    final account = neteaseMap(root['account']);
    if (profile == null && account == null) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    final uid =
        neteaseIdString(profile?['userId']) ??
        neteaseIdString(account?['id']) ??
        credential.uid;
    if (uid.trim().isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '账号资料不完整，请刷新资料重试');
    }
    final nickname =
        neteaseString(profile?['nickname']) ??
        neteaseString(account?['userName']) ??
        credential.nickname;
    final avatar = neteaseString(profile?['avatarUrl']) ?? credential.avatarUrl;
    final vipType =
        neteaseInt(profile?['vipType']) ?? neteaseInt(account?['vipType']);
    final isVip = (vipType ?? 0) > 0;
    final vipStage = isVip ? '黑胶 VIP' : '';
    final updated = credential.copyWith(
      uid: uid,
      nickname: nickname,
      avatarUrl: avatar,
      isVip: isVip,
      vipStage: vipStage,
    );
    return (
      updated,
      PlatformAccountProfile(
        id: uid,
        nickname: nickname,
        isVip: isVip,
        vipStage: vipStage,
      ),
    );
  }

  @override
  bool acceptsCredential(String credential) {
    final parsed = NeteaseCredential.tryParse(credential);
    return parsed != null && parsed.isValid;
  }

  @override
  void cancelQrLogin(PlatformQrLogin login) {
    _qrSessions.remove(login.token);
  }

  @override
  Future<void> close() async {
    _qrSessions.clear();
    if (_ownsTransport) await _transport.close();
  }

  Map<String, Object> _pcHeader() => {
    'os': 'pc',
    'appver': neteasePcAppver,
    'deviceId': _deviceId,
    'requestId': 0,
    'osver': neteasePcOsver,
  };

  String get _pcCookie =>
      'os=pc; appver=$neteasePcAppver; deviceId=$_deviceId; '
      'requestId=0; osver=$neteasePcOsver';

  Future<MusicFeedHttpResponse> _sendEapi(
    String route,
    Map<String, dynamic> data,
  ) {
    final params = neteaseEapiEncrypt(route, {
      ...data,
      'e_r': false,
      'header': _pcHeader(),
    });
    final path = route.startsWith('/api/') ? route.substring(4) : route;
    return _send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: 'https://$neteasePcApiHost/eapi$path',
        headers: {
          'Accept': 'application/json',
          'User-Agent': neteaseUserAgent,
          'Referer': neteaseReferer,
          'Content-Type': 'application/x-www-form-urlencoded',
          'Cookie': _pcCookie,
        },
        body: 'params=$params',
        timeout: const Duration(seconds: 15),
      ),
    );
  }

  bool _isRiskControlCode(int? code) =>
      code == 8821 || code == -462 || code == 8810 || code == -460;

  Future<MusicFeedHttpResponse> _send(MusicFeedHttpRequest request) async {
    try {
      return await _transport.send(request);
    } on MusicFeedException catch (failure) {
      if (failure.code == 'TIMEOUT') {
        throw const PlatformLoginException('TIMEOUT', '请求超时，请检查网络后重试');
      }
      throw PlatformLoginException(
        'NETWORK',
        failure.code == 'UNSUPPORTED' ? '当前平台不支持登录' : '网络连接失败，请检查网络后重试',
      );
    } catch (_) {
      throw const PlatformLoginException('NETWORK', '网络连接失败，请检查网络后重试');
    }
  }

  Map<String, dynamic> _decodeJson(String body) {
    final root = _decodeJsonOrNull(body);
    if (root == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
    return root;
  }

  Map<String, dynamic>? _decodeJsonOrNull(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return decoded.cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  String _randomToken() => _randomHex(24);

  String _randomHex(int length) {
    final buffer = StringBuffer();
    for (var i = 0; i < length; i += 1) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  static Random _createRandom() {
    try {
      return Random.secure();
    } catch (_) {
      return Random();
    }
  }
}

Map<String, String> _parseCookieHeader(String raw) {
  final result = <String, String>{};
  for (final part in raw.split(';')) {
    final pair = part.trim();
    final index = pair.indexOf('=');
    if (index <= 0) continue;
    final name = pair.substring(0, index).trim();
    final value = pair.substring(index + 1).trim();
    if (name.isEmpty || value.isEmpty) continue;
    if (_cookieAttributeNames.contains(name.toLowerCase())) continue;
    result[name] = value;
  }
  return result;
}

Map<String, String> _parseSetCookie(String raw) {
  final pair = raw.split(';').first.trim();
  final index = pair.indexOf('=');
  if (index <= 0) return const {};
  final name = pair.substring(0, index).trim();
  final value = pair.substring(index + 1).trim();
  if (name.isEmpty || value.isEmpty) return const {};
  return {name: value};
}

const Set<String> _cookieAttributeNames = {
  'path',
  'domain',
  'expires',
  'max-age',
  'samesite',
  'priority',
  'httponly',
  'secure',
};

class _NeteaseQrSession {
  const _NeteaseQrSession({required this.unikey, required this.expireAt});

  final String unikey;
  final DateTime expireAt;
}
