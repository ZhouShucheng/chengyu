import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../../music_feed/music_feed_http.dart';
import '../../../music_feed/music_feed_types.dart';
import '../../../music_feed/sources/qq/qq_credential.dart';
import '../../../music_feed/sources/qq/qq_crypto.dart';
import '../../../music_feed/sources/qq/qq_endpoints.dart';
import '../../../music_feed/sources/qq/qq_protocol.dart';
import '../../platform_login_types.dart';

/// QQ 音乐登录：QQ 扫码（ptlogin2）→ QQ 互联 OAuth code → QQ 音乐 musickey。
///
/// 二维码图片由官方 xui 通道返回 PNG，凭据只由控制器保存到本机保险库，
/// 不打印、不回显。仅支持 QQ 扫码登录；微信扫码登录留待后续接入。
class QqLoginProvider implements PlatformLoginProvider {
  QqLoginProvider({
    PlatformLoginTransport? transport,
    DateTime Function()? now,
    Random? random,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _random = random ?? _createRandom();

  static const String providerId = 'qq';

  static const _appId = '716027609';
  static const _daid = '383';
  static const _thirdAid = '100497308';
  static const _loginJumpUrl = 'https://graph.qq.com/oauth2.0/login_jump';
  static const _xloginUrl =
      'https://xui.ptlogin2.qq.com/cgi-bin/xlogin'
      '?appid=716027609&daid=383&style=33'
      '&login_text=%E7%99%BB%E5%BD%95'
      '&hide_title_bar=1&hide_border=1&target=self'
      '&s_url=https%3A%2F%2Fgraph.qq.com%2Foauth2.0%2Flogin_jump'
      '&pt_3rd_aid=100497308&theme=2&verify_theme=';
  static const _qrShowUrl = 'https://xui.ptlogin2.qq.com/ssl/ptqrshow';
  static const _qrLoginUrl = 'https://xui.ptlogin2.qq.com/ssl/ptqrlogin';
  static const _checkSigHost = 'ssl.ptlogin2.graph.qq.com';
  static const _ptuiVersion = '26111016';
  static const _qrUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/120.0.0.0 Safari/537.36';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final Random _random;
  final Map<String, _QqQrSession> _qrSessions = {};

  @override
  String get id => providerId;

  @override
  String get name => 'QQ 音乐';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final cookies = _QqCookieJar();
    // 先走官方 xlogin 页面建立登录会话；pt_login_sig 会用于后续轮询。
    final xlogin = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: _xloginUrl,
        headers: const {
          'Referer': 'https://graph.qq.com/',
          'User-Agent': _qrUserAgent,
        },
        timeout: const Duration(seconds: 15),
      ),
    );
    if (xlogin.status < 200 || xlogin.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', '二维码获取失败，请稍后重试');
    }
    cookies.merge(_setCookieHeaders(xlogin), host: 'xui.ptlogin2.qq.com');
    final loginSig = cookies.value('pt_login_sig');
    if (loginSig == null || loginSig.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }

    final uri = Uri.parse(_qrShowUrl).replace(
      queryParameters: {
        'appid': _appId,
        'e': '2',
        'l': 'M',
        's': '3',
        'd': '72',
        'v': '4',
        't': '0.${_random.nextInt(1000000000)}',
        'daid': _daid,
        'pt_3rd_aid': _thirdAid,
        'u1': _loginJumpUrl,
      },
    );
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: uri.toString(),
        headers: {
          'Referer': _xloginUrl,
          'User-Agent': _qrUserAgent,
          'Cookie': cookies.headerFor('xui.ptlogin2.qq.com'),
        },
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', '二维码获取失败，请稍后重试');
    }
    final bytes = response.bodyBytes;
    if (bytes == null || bytes.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    cookies.merge(_setCookieHeaders(response), host: 'xui.ptlogin2.qq.com');
    final qrsig = cookies.value('qrsig');
    if (qrsig == null || qrsig.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    final token = _randomToken();
    _qrSessions[token] = _QqQrSession(
      qrsig: qrsig,
      loginSig: loginSig,
      cookies: cookies.copy(),
    );
    return PlatformQrLogin(
      token: token,
      imageDataUrl: 'data:image/png;base64,${base64Encode(bytes)}',
      expireAt: _now().add(const Duration(minutes: 2)),
      title: 'QQ 扫码登录',
      description: '打开手机 QQ 扫一扫并确认登录',
    );
  }

  @override
  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login) async {
    final token = login.token.trim();
    final session = _qrSessions[token];
    if (session == null) {
      return const PlatformQrStatus.expired();
    }
    final uri = Uri.parse(_qrLoginUrl).replace(
      queryParameters: {
        'u1': _loginJumpUrl,
        'ptqrtoken': '${qqHash33(session.qrsig)}',
        'ptredirect': '0',
        'h': '1',
        't': '1',
        'g': '1',
        'from_ui': '1',
        'ptlang': '2052',
        'action': '0-0-${_now().millisecondsSinceEpoch}',
        'js_ver': _ptuiVersion,
        'js_type': '1',
        'login_sig': session.loginSig,
        'pt_uistyle': '40',
        'aid': _appId,
        'daid': _daid,
        'pt_3rd_aid': _thirdAid,
        'has_onekey': '1',
      },
    );
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: uri.toString(),
        headers: {
          'Referer': _xloginUrl,
          'User-Agent': _qrUserAgent,
          'Cookie': session.cookies.headerFor('xui.ptlogin2.qq.com'),
        },
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    final parts = _parsePtuiCb(response.body);
    if (parts == null || parts.isEmpty) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    switch (parts.first) {
      case '66':
        return const PlatformQrStatus.waiting();
      case '67':
        return const PlatformQrStatus.scanned();
      case '65':
        _qrSessions.remove(token);
        return const PlatformQrStatus.expired();
      case '68':
        _qrSessions.remove(token);
        return const PlatformQrStatus.cancelled();
      case '0':
        final callbackUrl = parts.length > 2 ? parts[2] : '';
        try {
          final result = await _finishLogin(callbackUrl);
          _qrSessions.remove(token);
          return PlatformQrStatus.confirmed(result);
        } on PlatformLoginException {
          _qrSessions.remove(token);
          rethrow;
        } catch (_) {
          _qrSessions.remove(token);
          throw const PlatformLoginException('UPSTREAM', 'QQ 音乐登录失败，请刷新二维码重试');
        }
      default:
        final message = parts.length > 4 && parts[4].trim().isNotEmpty
            ? parts[4].trim()
            : '扫码登录失败，请刷新二维码重试';
        return PlatformQrStatus.failed(message);
    }
  }

  Future<PlatformLoginResult> _finishLogin(String callbackUrl) async {
    final callback = Uri.tryParse(callbackUrl.trim());
    if (callback == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录回调信息不完整，请刷新二维码重试');
    }
    final uin = callback.queryParameters['uin']?.trim();
    final sigx = callback.queryParameters['ptsigx']?.trim();
    if (callback.scheme != 'https' ||
        callback.host != _checkSigHost ||
        callback.path != '/check_sig' ||
        uin == null ||
        uin.isEmpty ||
        sigx == null ||
        sigx.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录回调信息不完整，请刷新二维码重试');
    }
    final cookies = <String, String>{};

    final checkResponse = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: callback.toString(),
        headers: const {'Referer': _xloginUrl, 'User-Agent': _qrUserAgent},
        timeout: const Duration(seconds: 15),
        followRedirects: false,
      ),
    );
    if (checkResponse.status < 200 || checkResponse.status >= 400) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }
    _mergeCookies(cookies, checkResponse);

    final jumpLocation = checkResponse.headers['location']?.trim();
    if (jumpLocation != null && jumpLocation.isNotEmpty) {
      final jumpUri = callback.resolve(jumpLocation);
      if (jumpUri.scheme != 'https' ||
          jumpUri.host != 'graph.qq.com' ||
          jumpUri.path != '/oauth2.0/login_jump') {
        throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
      }
      final jumpResponse = await _send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: jumpUri.toString(),
          headers: {
            'Referer': _xloginUrl,
            'User-Agent': _qrUserAgent,
            'Cookie': _cookieHeader(cookies),
          },
          timeout: const Duration(seconds: 15),
          followRedirects: false,
        ),
      );
      if (jumpResponse.status < 200 || jumpResponse.status >= 400) {
        throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
      }
      _mergeCookies(cookies, jumpResponse);
    }

    final pSkey = cookies['p_skey'];
    if (pSkey == null || pSkey.isEmpty) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }

    final authorizeState = _randomToken();
    final authorizeUri = Uri.parse('https://graph.qq.com/oauth2.0/authorize');
    final form = <String, String>{
      'response_type': 'code',
      'client_id': _thirdAid,
      'redirect_uri': 'https://y.qq.com/portal/wx_redirect.html?login_type=1&surl=https://y.qq.com/',
      'scope': 'get_user_info,get_app_friends',
      'state': authorizeState,
      'switch': '',
      'from_ptlogin': '1',
      'src': '1',
      'update_auth': '1',
      'openapi': '1010_1030',
      'g_tk': '${qqHash33(pSkey, init: 5381)}',
      'auth_time': '${_now().millisecondsSinceEpoch}',
      'ui': _randomUuid(),
    };
    final authorizeResponse = await _send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: authorizeUri.toString(),
        headers: {
          'Referer': 'https://graph.qq.com/',
          'User-Agent': _qrUserAgent,
          'Content-Type': 'application/x-www-form-urlencoded',
          'Cookie': _cookieHeader(cookies),
        },
        body: _formEncode(form),
        timeout: const Duration(seconds: 15),
        followRedirects: false,
      ),
    );
    if (authorizeResponse.status < 300 || authorizeResponse.status >= 400) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }
    final location = authorizeResponse.headers['location']?.trim();
    if (location == null || location.isEmpty) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }
    final resolved = authorizeUri.resolve(location);
    if (resolved.scheme != 'https' ||
        resolved.host != 'y.qq.com' ||
        resolved.path != '/portal/wx_redirect.html') {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }
    final code = resolved.queryParameters['code']?.trim();
    if (code == null ||
        code.isEmpty ||
        resolved.queryParameters['state'] != authorizeState) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }

    final loginData = await _postMusicu(
      module: 'QQConnectLogin.LoginServer',
      method: 'QQLogin',
      param: {'code': code},
      commOverrides: const {'tmeLoginType': '2'},
    );
    final musicId =
        qqIdString(loginData['musicid']) ?? qqIdString(loginData['uin']);
    final musicKey =
        qqString(loginData['musickey']) ?? qqString(loginData['qm_keyst']);
    if (musicId == null || musicKey == null) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 音乐登录失败，请刷新二维码重试');
    }
    final loginType = musicKey.startsWith('W_X') ? 1 : 2;
    var credential = QqCredential(
      uin: musicId,
      musicKey: musicKey,
      loginType: loginType,
    );
    var profile = PlatformAccountProfile(id: musicId);
    try {
      final result = await _fetchProfileWithCredential(credential);
      credential = result.$1;
      profile = result.$2;
    } catch (_) {
      // 资料读取失败不影响已经拿到的登录凭据
    }
    return PlatformLoginResult(
      credential: credential.toJsonString(),
      profile: profile,
    );
  }

  @override
  Future<PlatformLoginResult> fetchProfile(
    String credential, {
    bool forceRefresh = false,
  }) async {
    final parsed = QqCredential.tryParse(credential);
    if (parsed == null || !parsed.isValid) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录状态无效，请重新扫码');
    }
    final result = await _fetchProfileWithCredential(parsed);
    return PlatformLoginResult(
      credential: result.$1.toJsonString(),
      profile: result.$2,
    );
  }

  Future<(QqCredential, PlatformAccountProfile)> _fetchProfileWithCredential(
    QqCredential credential,
  ) async {
    final uri =
        Uri.parse(
          'https://c.y.qq.com/rsc/fcgi-bin/fcg_get_profile_homepage.fcg',
        ).replace(
          queryParameters: {
            'format': 'json',
            'cid': '205360838',
            'userid': credential.uin,
            'reqfrom': '1',
          },
        );
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: uri.toString(),
        headers: {
          'Accept': 'application/json',
          'Referer': qqMusicReferer,
          'User-Agent': qqMusicUserAgent,
          'Cookie': credential.cookieHeader,
        },
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status == 401 || response.status == 403) {
      throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    Map<String, dynamic> root;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) throw const FormatException('invalid profile json');
      root = decoded.cast<String, dynamic>();
    } catch (_) {
      throw const PlatformLoginException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    final code = qqInt(root['code']);
    if (code != null && code != 0) {
      if (code == 1000 || code == 1001 || code == 301) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      throw const PlatformLoginException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    final creator = qqMap(qqMap(root['data'])?['creator']);
    final nickname = qqString(creator?['nick']) ?? '';
    final avatar = qqString(creator?['headpic']) ?? '';
    final isVip =
        creator?['isVip'] == 1 ||
        creator?['isVip'] == true ||
        creator?['vip'] == 1 ||
        creator?['vip'] == true;
    final updated = credential.copyWith(
      nickname: nickname,
      avatarUrl: avatar,
      isVip: isVip,
      vipStage: isVip ? 'QQ 音乐会员' : '',
    );
    return (
      updated,
      PlatformAccountProfile(
        id: credential.uin,
        nickname: nickname,
        isVip: isVip,
        vipStage: isVip ? 'QQ 音乐会员' : '',
      ),
    );
  }

  Future<Map<String, dynamic>> _postMusicu({
    required String module,
    required String method,
    required Map<String, dynamic> param,
    Map<String, dynamic>? commOverrides,
  }) async {
    final comm = <String, dynamic>{
      'ct': 20,
      'cv': 2276,
      'platform': 'wk_v17',
      'uin': '0',
      'g_tk': 5381,
      'g_tk_new_20200303': 5381,
      'needNewCode': 1,
      'notice': 0,
      'format': 'json',
      'inCharset': 'utf-8',
      'outCharset': 'utf-8',
      ...?commOverrides,
    };
    final payload = {
      'comm': comm,
      'req_0': {'module': module, 'method': method, 'param': param},
    };
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: qqMusicGateway,
        headers: const {
          'Accept': 'application/json',
          'Referer': qqMusicReferer,
          'User-Agent': qqMusicUserAgent,
          'Content-Type': 'application/json; charset=utf-8',
        },
        body: jsonEncode(payload),
        timeout: const Duration(seconds: 15),
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
    }
    Map<String, dynamic> root;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) throw const FormatException('invalid login json');
      root = decoded.cast<String, dynamic>();
    } catch (_) {
      throw const PlatformLoginException('BAD_RESPONSE', 'QQ 音乐返回数据格式不正确');
    }
    final outer = qqInt(root['code']);
    final block = qqMap(root['req_0']);
    final code = qqInt(block?['code']);
    if ((outer != null && outer != 0) || (code != null && code != 0)) {
      throw PlatformLoginException(
        'UPSTREAM',
        'QQ 音乐登录失败（${code ?? outer}），请稍后重试',
      );
    }
    return qqMap(block?['data']) ?? const <String, dynamic>{};
  }

  Future<MusicFeedHttpResponse> _send(MusicFeedHttpRequest request) async {
    try {
      return await _transport.send(request);
    } on MusicFeedException catch (error) {
      if (error.code == 'TIMEOUT') {
        throw PlatformLoginException('NETWORK', '请求超时，请检查网络后重试');
      }
      throw PlatformLoginException('NETWORK', '网络请求失败，请检查网络后重试');
    } catch (_) {
      throw const PlatformLoginException('NETWORK', '网络请求失败，请检查网络后重试');
    }
  }

  void _mergeCookies(Map<String, String> jar, MusicFeedHttpResponse response) {
    for (final header in _setCookieHeaders(response)) {
      final segments = header.split(';');
      if (segments.isEmpty) continue;
      final pair = segments.first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      final name = pair.substring(0, index).trim();
      final value = pair.substring(index + 1).trim();
      if (name.isEmpty || value.isEmpty) continue;
      var expired = false;
      for (final segment in segments.skip(1)) {
        final attribute = segment.trim().toLowerCase();
        if (attribute == 'max-age=0' || attribute.startsWith('max-age=-')) {
          expired = true;
          break;
        }
      }
      if (expired) continue;
      jar[name] = value;
    }
  }

  String _cookieHeader(Map<String, String> jar) =>
      jar.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

  /// 表单编码保留空值（例如 `switch=`）；`Uri(queryParameters:)` 会把空值
  /// 编码成只有键名，QQ OAuth authorize 可能因此跳回登录页。
  String _formEncode(Map<String, String> form) => form.entries
      .map(
        (entry) =>
            '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}',
      )
      .join('&');

  List<String>? _parsePtuiCb(String text) {
    final start = text.indexOf('ptuiCB(');
    if (start < 0) return null;
    final begin = start + 'ptuiCB('.length;
    final end = text.lastIndexOf(')');
    if (end <= begin) return null;
    final body = text.substring(begin, end);
    final parts = <String>[];
    final buffer = StringBuffer();
    var inQuote = false;
    for (var i = 0; i < body.length; i += 1) {
      final char = body[i];
      if (char == "'") {
        inQuote = !inQuote;
        continue;
      }
      if (char == ',' && !inQuote) {
        parts.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }
      buffer.write(char);
    }
    parts.add(buffer.toString().trim());
    return parts;
  }

  String _randomToken() {
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i += 1) {
      buffer.write(_random.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }

  String _randomUuid() {
    final hex = _randomToken();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  @override
  bool acceptsCredential(String credential) {
    final parsed = QqCredential.tryParse(credential);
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
}

class _QqQrSession {
  const _QqQrSession({
    required this.qrsig,
    required this.loginSig,
    required this.cookies,
  });

  final String qrsig;
  final String loginSig;
  final _QqCookieJar cookies;
}

/// QQ ptlogin 会话 Cookie 的最小实现：按域名保存并过滤，不落盘。
class _QqCookieJar {
  final Map<String, ({String value, String domain})> _cookies = {};

  void merge(List<String> headers, {required String host}) {
    final normalizedHost = host.toLowerCase();
    for (final header in headers) {
      final segments = header.split(';');
      if (segments.isEmpty) continue;
      final pair = segments.first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      final name = pair.substring(0, index).trim();
      final value = pair.substring(index + 1).trim();
      if (name.isEmpty || value.isEmpty) continue;
      var expired = false;
      for (final segment in segments.skip(1)) {
        final attribute = segment.trim().toLowerCase();
        if (attribute == 'max-age=0' || attribute.startsWith('max-age=-')) {
          expired = true;
          break;
        }
      }
      if (expired) continue;
      var domain = normalizedHost;
      for (final segment in segments.skip(1)) {
        final trimmed = segment.trim();
        if (trimmed.toLowerCase().startsWith('domain=')) {
          final raw = trimmed.substring(7).trim().toLowerCase();
          if (raw.isNotEmpty) {
            domain = raw.startsWith('.') ? raw.substring(1) : raw;
          }
        }
      }
      _cookies[name] = (value: value, domain: domain);
    }
  }

  String? value(String name) {
    final entry = _cookies[name];
    if (entry == null || entry.value.isEmpty) return null;
    return entry.value;
  }

  String headerFor(String host) {
    final normalized = host.toLowerCase();
    final parts = <String>[];
    for (final entry in _cookies.entries) {
      final domain = entry.value.domain;
      final matches = normalized == domain || normalized.endsWith('.$domain');
      if (matches && entry.value.value.isNotEmpty) {
        parts.add('${entry.key}=${entry.value.value}');
      }
    }
    return parts.join('; ');
  }

  _QqCookieJar copy() {
    final copy = _QqCookieJar();
    copy._cookies.addAll(_cookies);
    return copy;
  }
}

List<String> _setCookieHeaders(MusicFeedHttpResponse response) {
  if (response.setCookies.isNotEmpty) return response.setCookies;
  final raw = response.headers['set-cookie'];
  if (raw == null || raw.trim().isEmpty) return const [];
  return raw.split(RegExp(r',\s*(?=[^;=]+=)'));
}

Random _createRandom() {
  try {
    return Random.secure();
  } catch (_) {
    return Random();
  }
}
