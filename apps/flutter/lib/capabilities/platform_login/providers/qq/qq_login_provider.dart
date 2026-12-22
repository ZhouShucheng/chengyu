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
/// 二维码图片由 ptlogin2 直接返回 PNG，凭据只由控制器保存到本机保险库，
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
  static const _u1 = 'https://graph.qq.com/oauth2.0/login_jump';
  static const _xui = 'https://xui.ptlogin2.qq.com/';
  static const _qrUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/120.0.0.0 Safari/537.36';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final Random _random;
  final Map<String, String> _qrSessions = {};

  @override
  String get id => providerId;

  @override
  String get name => 'QQ 音乐';

  @override
  PlatformLoginCategory get category => PlatformLoginCategory.music;

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final uri = Uri.parse('https://ssl.ptlogin2.qq.com/ptqrshow').replace(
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
        'u1': _u1,
      },
    );
    final response = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: uri.toString(),
        headers: const {'Referer': _xui, 'User-Agent': _qrUserAgent},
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
    final qrsig = _cookieValue(response, 'qrsig');
    if (qrsig == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    final token = _randomToken();
    _qrSessions[token] = qrsig;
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
    final qrsig = _qrSessions[token];
    if (qrsig == null) {
      return const PlatformQrStatus.expired();
    }
    final uri = Uri.parse('https://ssl.ptlogin2.qq.com/ptqrlogin').replace(
      queryParameters: {
        'u1': _u1,
        'ptqrtoken': '${qqHash33(qrsig)}',
        'ptredirect': '0',
        'h': '1',
        't': '1',
        'g': '1',
        'from_ui': '1',
        'ptlang': '2052',
        'action': '0-0-${_now().millisecondsSinceEpoch}',
        'js_ver': '20102616',
        'js_type': '1',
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
          'Referer': _xui,
          'User-Agent': _qrUserAgent,
          'Cookie': 'qrsig=$qrsig',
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
    final callback = Uri.tryParse(callbackUrl);
    final uin = callback?.queryParameters['uin'];
    final sigx = callback?.queryParameters['ptsigx'];
    if (uin == null || uin.trim().isEmpty || sigx == null || sigx.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '登录回调信息不完整，请刷新二维码重试');
    }
    final cookies = <String, String>{};

    final checkSigUri = Uri.parse('https://ssl.ptlogin2.graph.qq.com/check_sig')
        .replace(
          queryParameters: {
            'uin': uin,
            'pttype': '1',
            'service': 'ptqrlogin',
            'nodirect': '0',
            'ptsigx': sigx,
            's_url': _u1,
            'ptlang': '2052',
            'ptredirect': '100',
            'aid': _appId,
            'daid': _daid,
            'j_later': '0',
            'low_login_hour': '0',
            'regmaster': '0',
            'pt_login_type': '3',
            'pt_aid': '0',
            'pt_aaid': '16',
            'pt_light': '0',
            'pt_3rd_aid': _thirdAid,
          },
        );
    final checkResponse = await _send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: checkSigUri.toString(),
        headers: const {'Referer': _xui, 'User-Agent': _qrUserAgent},
        timeout: const Duration(seconds: 15),
        followRedirects: false,
      ),
    );
    _mergeCookies(cookies, checkResponse);
    final pSkey = cookies['p_skey'];
    if (pSkey == null || pSkey.isEmpty) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }

    final authorizeUri = Uri.parse('https://graph.qq.com/oauth2.0/authorize');
    final form = <String, String>{
      'response_type': 'code',
      'client_id': _thirdAid,
      'redirect_uri': 'https://y.qq.com/portal/wx_redirect.html?login_type=1&surl=https://y.qq.com/',
      'scope': 'get_user_info,get_app_friends',
      'state': 'state',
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
        body: Uri(queryParameters: form).query,
        timeout: const Duration(seconds: 15),
        followRedirects: false,
      ),
    );
    final location = authorizeResponse.headers['location'];
    if (location == null || location.trim().isEmpty) {
      throw const PlatformLoginException('UPSTREAM', 'QQ 授权失败，请刷新二维码重试');
    }
    final resolved = Uri.parse(authorizeUri.toString()).resolve(location);
    final code = resolved.queryParameters['code'];
    if (code == null || code.trim().isEmpty) {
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

  String? _cookieValue(MusicFeedHttpResponse response, String name) {
    for (final header in _setCookieHeaders(response)) {
      final pair = header.split(';').first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      if (pair.substring(0, index).trim() == name) {
        final value = pair.substring(index + 1).trim();
        if (value.isNotEmpty) return value;
      }
    }
    return null;
  }

  List<String> _setCookieHeaders(MusicFeedHttpResponse response) {
    if (response.setCookies.isNotEmpty) return response.setCookies;
    final raw = response.headers['set-cookie'];
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw.split(RegExp(r',\s*(?=[^;=]+=)'));
  }

  void _mergeCookies(Map<String, String> jar, MusicFeedHttpResponse response) {
    for (final header in _setCookieHeaders(response)) {
      final pair = header.split(';').first.trim();
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      final name = pair.substring(0, index).trim();
      final value = pair.substring(index + 1).trim();
      if (name.isNotEmpty) jar[name] = value;
    }
  }

  String _cookieHeader(Map<String, String> jar) =>
      jar.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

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

Random _createRandom() {
  try {
    return Random.secure();
  } catch (_) {
    return Random();
  }
}
