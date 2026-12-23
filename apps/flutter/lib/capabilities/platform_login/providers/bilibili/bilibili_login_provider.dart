import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../../music_feed/music_feed_http.dart';
import '../../../music_feed/music_feed_types.dart';
import '../../../music_feed/sources/bilibili/bilibili_credential.dart';
import '../../../music_feed/sources/bilibili/bilibili_endpoints.dart';
import '../../../music_feed/sources/bilibili/bilibili_qr.dart';
import '../../../music_feed/sources/bilibili/bilibili_protocol.dart';
import '../../platform_login_types.dart';

/// B 站音乐账号登录：官方网页扫码（本地生成二维码 PNG）+ 粘贴完整 Cookie 兜底。
///
/// 音乐账号凭据只保存到本机保险库 `platform_login:bilibili`，与解析页原有的
/// B 站 Cookie 互不影响；写收藏夹需要 `SESSDATA` 与 `bili_jct`，粘贴登录时
/// 缺一不可。凭据不打印、不回显。
class BilibiliLoginProvider
    implements PlatformLoginProvider, PlatformManualLoginProvider {
  BilibiliLoginProvider({
    PlatformLoginTransport? transport,
    DateTime Function()? now,
    Random? random,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _random = random ?? _createRandom();

  static const String providerId = 'bilibili';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final Random _random;
  final Map<String, _BilibiliQrSession> _qrSessions = {};

  @override
  String get id => providerId;

  @override
  String get name => 'B 站';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  String get manualLoginLabel => '粘贴 Cookie 登录';

  @override
  String get manualLoginHint =>
      '在浏览器打开 bilibili.com 登录后，复制包含 SESSDATA 和 bili_jct 的完整 Cookie 粘贴到这里';

  @override
  String get manualLoginInputHint => 'SESSDATA=...; bili_jct=...';

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: bilibiliPassportUrl('/x/passport-login/web/qrcode/generate'),
        headers: _passportHeaders(),
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', '二维码获取失败，请稍后重试');
    }
    final root = _decodeJson(response.body);
    final code = bilibiliInt(root['code']);
    if (code != null && code != 0) {
      throw const PlatformLoginException('UPSTREAM', '二维码获取失败，请稍后重试');
    }
    final data = bilibiliMap(root['data']);
    final url = bilibiliString(data?['url']);
    final qrcodeKey = bilibiliString(data?['qrcode_key']);
    if (url == null || qrcodeKey == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    final token = _randomToken();
    final expireAt = _now().add(const Duration(minutes: 3));
    _qrSessions[token] = _BilibiliQrSession(
      qrcodeKey: qrcodeKey,
      expireAt: expireAt,
    );
    return PlatformQrLogin(
      token: token,
      imageDataUrl: bilibiliQrPngDataUrl(url),
      expireAt: expireAt,
      title: 'B 站扫码登录',
      description: '打开哔哩哔哩 App 扫一扫并确认登录',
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
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: bilibiliPassportUrl('/x/passport-login/web/qrcode/poll', {
          'qrcode_key': session.qrcodeKey,
        }),
        headers: _passportHeaders(),
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final root = _decodeJsonOrNull(response.body);
    if (root == null) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final topCode = bilibiliInt(root['code']);
    if (topCode != null && topCode != 0) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final data = bilibiliMap(root['data']);
    final code = bilibiliInt(data?['code']);
    switch (code) {
      case 86101:
        return const PlatformQrStatus.waiting();
      case 86090:
        return const PlatformQrStatus.scanned();
      case 86038:
        _qrSessions.remove(token);
        return const PlatformQrStatus.expired();
      case 0:
        _qrSessions.remove(token);
        return _completeLogin(data, response);
      default:
        return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
  }

  Future<PlatformQrStatus> _completeLogin(
    Map<String, dynamic>? data,
    MusicFeedHttpResponse response,
  ) async {
    final cookies = <String, String>{};
    for (final header in response.setCookies) {
      final parsed = _parseSetCookie(header);
      cookies.addAll(parsed);
    }
    final redirect = bilibiliString(data?['url']);
    if (redirect != null) {
      for (final entry in _parseLoginUrl(redirect).entries) {
        cookies.putIfAbsent(entry.key, () => entry.value);
      }
    }
    final sessData = _cookieValue(cookies, 'SESSDATA');
    final biliJct = _cookieValue(cookies, 'bili_jct');
    if (sessData == null || biliJct == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录信息不完整，请刷新二维码重试');
    }
    var credential = BilibiliCredential(
      sessData: sessData,
      biliJct: biliJct,
      dedeUserId: _cookieValue(cookies, 'DedeUserID') ?? '',
      dedeUserIdCkMd5: _cookieValue(cookies, 'DedeUserID__ckMd5') ?? '',
      sid: _cookieValue(cookies, 'sid') ?? '',
    );
    PlatformAccountProfile profile = PlatformAccountProfile(
      id: credential.mid,
      nickname: credential.nickname,
      isVip: credential.isVip,
      vipStage: credential.vipStage,
    );
    try {
      final result = await _fetchProfileWithCredential(credential);
      credential = result.$1;
      profile = result.$2;
    } catch (_) {
      // 资料读取失败不影响已拿到的登录凭据，后续刷新资料可补齐。
    }
    return PlatformQrStatus.confirmed(
      PlatformLoginResult(
        credential: credential.toJsonString(),
        profile: profile,
      ),
    );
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
    final cookies = _parseCookieHeader(normalized);
    final sessData = _cookieValue(cookies, 'SESSDATA');
    final biliJct = _cookieValue(cookies, 'bili_jct');
    if (sessData == null || biliJct == null) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '需要粘贴包含 SESSDATA 和 bili_jct 的完整 Cookie',
      );
    }
    final credential = BilibiliCredential(
      sessData: sessData,
      biliJct: biliJct,
      dedeUserId: _cookieValue(cookies, 'DedeUserID') ?? '',
      dedeUserIdCkMd5: _cookieValue(cookies, 'DedeUserID__ckMd5') ?? '',
      sid: _cookieValue(cookies, 'sid') ?? '',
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

  @override
  Future<PlatformLoginResult> fetchProfile(
    String credential, {
    bool forceRefresh = false,
  }) async {
    final parsed = BilibiliCredential.tryParse(credential);
    if (parsed == null || !parsed.isComplete) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录状态无效，请重新扫码');
    }
    final result = await _fetchProfileWithCredential(parsed);
    return PlatformLoginResult(
      credential: result.$1.toJsonString(),
      profile: result.$2,
    );
  }

  Future<(BilibiliCredential, PlatformAccountProfile)>
  _fetchProfileWithCredential(BilibiliCredential credential) async {
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: bilibiliApiUrl('/x/web-interface/nav'),
        headers: {...bilibiliApiHeaders(), 'Cookie': credential.cookieHeader},
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status == 401 || response.status == 403) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
    }
    final root = _decodeJson(response.body);
    final code = bilibiliInt(root['code']);
    if (code == -101) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (code != null && code != 0) {
      throw const PlatformLoginException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
    }
    final data = bilibiliMap(root['data']);
    if (data == null || data['isLogin'] != true) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    final mid = bilibiliIdString(data['mid']);
    if (mid == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '账号资料不完整，请刷新资料重试');
    }
    final nickname = bilibiliString(data['uname']) ?? credential.nickname;
    final avatar = bilibiliString(data['face']) ?? credential.avatarUrl;
    final vipStatus = bilibiliInt(data['vipStatus']) ?? 0;
    final vipType = bilibiliInt(data['vipType']) ?? 0;
    final isVip = vipStatus == 1 || vipType > 0;
    final vipStage = isVip ? '大会员' : '';
    final updated = credential.copyWith(
      mid: mid,
      nickname: nickname,
      avatarUrl: avatar,
      isVip: isVip,
      vipStage: vipStage,
    );
    return (
      updated,
      PlatformAccountProfile(
        id: mid,
        nickname: nickname,
        isVip: isVip,
        vipStage: vipStage,
      ),
    );
  }

  @override
  bool acceptsCredential(String credential) {
    final parsed = BilibiliCredential.tryParse(credential);
    return parsed != null && parsed.isComplete;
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

  Map<String, String> _passportHeaders() => {
    'Accept': 'application/json',
    'User-Agent': bilibiliUserAgent,
    'Referer': 'https://www.bilibili.com/',
  };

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
      throw const PlatformLoginException('BAD_RESPONSE', 'B 站返回数据格式不正确');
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

  String _randomToken() {
    final buffer = StringBuffer();
    for (var i = 0; i < 24; i += 1) {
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

class _BilibiliQrSession {
  const _BilibiliQrSession({required this.qrcodeKey, required this.expireAt});

  final String qrcodeKey;
  final DateTime expireAt;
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

Map<String, String> _parseLoginUrl(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null) return const {};
  final result = <String, String>{};
  // 保留查询值中的百分号编码（例如 SESSDATA 的 `%2C`），避免发送含逗号的
  // 非法 Cookie 值导致登录态被平台拒绝。
  for (final part in uri.query.split('&')) {
    final index = part.indexOf('=');
    if (index <= 0) continue;
    final key = Uri.decodeQueryComponent(part.substring(0, index));
    final value = part.substring(index + 1).trim();
    if (key.isEmpty || value.isEmpty) continue;
    result[key] = value;
  }
  return result;
}

String? _cookieValue(Map<String, String> cookies, String name) {
  for (final entry in cookies.entries) {
    if (entry.key.toLowerCase() == name.toLowerCase()) {
      final value = entry.value.trim();
      return value.isEmpty ? null : value;
    }
  }
  return null;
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
