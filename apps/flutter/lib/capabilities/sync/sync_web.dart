import 'dart:async';
import 'dart:convert';

import '../web/web_http.dart';
import 'sync_types.dart';

/// Web 端账号与同步：使用同源 HttpOnly Cookie（`chengyu_sid`），不把会话 Token
/// 写进 localStorage / OPFS。业务层仍按同一套 SyncApi 接口调用。
class CookieSyncApi implements SyncApi {
  const CookieSyncApi();

  static const _timeout = Duration(seconds: 30);
  static const _maxResponseChars = 4 * 1024 * 1024;

  @override
  bool get supported => true;

  @override
  bool get cookieSession => true;

  @override
  String get defaultBaseUrl {
    try {
      return Uri.base.origin;
    } catch (_) {
      return '';
    }
  }

  @override
  Future<SyncUser?> restoreSession({required String baseUrl}) async {
    try {
      final payload = await _send(baseUrl, '/api/auth/me');
      final user = payload['user'];
      if (user is! Map) return null;
      return _user(user);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SyncSession> register({
    required String baseUrl,
    required String email,
    required String password,
    required String inviteCode,
  }) async {
    final payload = await _send(
      baseUrl,
      '/api/auth/register',
      method: 'POST',
      body: {
        'email': email,
        'password': password,
        'inviteCode': inviteCode,
        'client': 'web',
      },
    );
    return _session(payload);
  }

  @override
  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  }) async {
    final payload = await _send(
      baseUrl,
      '/api/auth/login',
      method: 'POST',
      body: {'email': email, 'password': password, 'client': 'web'},
    );
    return _session(payload);
  }

  @override
  Future<void> logout({required String baseUrl, required String token}) async {
    await _send(baseUrl, '/api/auth/logout', method: 'POST');
  }

  @override
  Future<SyncUser> updateProfile({
    required String baseUrl,
    required String token,
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  }) async {
    final payload = await _send(
      baseUrl,
      '/api/auth/profile',
      method: 'PUT',
      body: {
        'name': name,
        'email': email,
        'phone': phone,
        if (currentPassword != null && currentPassword.isNotEmpty)
          'currentPassword': currentPassword,
      },
    );
    final user = payload['user'];
    if (user is! Map) {
      throw const SyncFailure(code: 'BAD_RESPONSE', message: '账号响应缺少用户信息');
    }
    return _user(user);
  }

  @override
  Future<void> changePassword({
    required String baseUrl,
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {
    await _send(
      baseUrl,
      '/api/auth/password',
      method: 'POST',
      body: {'currentPassword': currentPassword, 'newPassword': newPassword},
    );
  }

  @override
  Future<void> deleteAccount({
    required String baseUrl,
    required String token,
    required String currentPassword,
  }) async {
    await _send(
      baseUrl,
      '/api/auth/account',
      method: 'DELETE',
      body: {'currentPassword': currentPassword},
    );
  }

  @override
  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  }) async {
    final payload = await _send(baseUrl, '/api/sync/bookmarks');
    return SyncEnvelope(
      rev: (payload['rev'] as num?)?.toInt() ?? 0,
      updatedAt: (payload['updatedAt'] as num?)?.toInt() ?? 0,
      data: payload['data'],
    );
  }

  @override
  Future<SyncWriteResult> saveBookmarks({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Object data,
  }) async {
    final payload = await _send(
      baseUrl,
      '/api/sync/bookmarks',
      method: 'PUT',
      body: {'baseRev': baseRev, 'data': data},
    );
    return SyncWriteResult(
      rev: (payload['rev'] as num?)?.toInt() ?? baseRev + 1,
      updatedAt: (payload['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<SyncEnvelope> fetchCredentials({
    required String baseUrl,
    required String token,
  }) async {
    final payload = await _send(baseUrl, '/api/sync/credentials');
    return SyncEnvelope(
      rev: (payload['rev'] as num?)?.toInt() ?? 0,
      updatedAt: (payload['updatedAt'] as num?)?.toInt() ?? 0,
      data: payload['data'],
    );
  }

  @override
  Future<SyncWriteResult> saveCredentials({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Map<String, String> data,
  }) async {
    final payload = await _send(
      baseUrl,
      '/api/sync/credentials',
      method: 'PUT',
      body: {'baseRev': baseRev, 'data': data},
    );
    return SyncWriteResult(
      rev: (payload['rev'] as num?)?.toInt() ?? baseRev + 1,
      updatedAt: (payload['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<void> clearCredentials({
    required String baseUrl,
    required String token,
  }) async {
    await _send(baseUrl, '/api/sync/credentials', method: 'DELETE');
  }

  SyncSession _session(Map<String, dynamic> payload) {
    final user = payload['user'];
    if (user is! Map) {
      throw const SyncFailure(code: 'BAD_RESPONSE', message: '账号响应缺少用户信息');
    }
    return SyncSession(
      user: _user(user),
      // Web 会话保存在 HttpOnly Cookie，不暴露给 Dart 侧持久化。
      expiresAt: (payload['expiresAt'] as num?)?.toInt(),
    );
  }

  SyncUser _user(Map<dynamic, dynamic> user) => SyncUser(
    id: '${user['id']}',
    email: '${user['email']}',
    name: user['name'] == null ? null : '${user['name']}',
    phone: user['phone'] == null ? null : '${user['phone']}',
    scope: user['scope'] as String?,
  );

  String _resolveUrl(String baseUrl, String path) {
    final root = baseUrl.trim();
    if (root.isEmpty) return path;
    final uri = Uri.tryParse(root);
    if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) {
      throw const SyncFailure(
        code: 'BAD_CONFIG',
        message: '服务地址必须是 http(s) 链接',
      );
    }
    if (uri.isScheme('http') && !_isLoopbackHost(uri.host)) {
      throw const SyncFailure(
        code: 'BAD_CONFIG',
        message: '服务地址必须使用 https（仅本机调试允许 http）',
      );
    }
    final origin = Uri.base.origin;
    if (root == origin || '$root/' == origin || '$root/' == '$origin/') {
      return path;
    }
    final trimmed = root.endsWith('/')
        ? root.substring(0, root.length - 1)
        : root;
    return '$trimmed$path';
  }

  static bool _isLoopbackHost(String host) {
    final value = host.toLowerCase();
    return value == 'localhost' ||
        value == '127.0.0.1' ||
        value == '::1' ||
        value == '[::1]';
  }

  Future<Map<String, dynamic>> _send(
    String baseUrl,
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    final url = _resolveUrl(baseUrl, path);
    WebHttpResult response;
    try {
      response = await webFetchJson(
        url: url,
        method: method,
        jsonBody: body,
        withCredentials: true,
        timeout: _timeout,
      );
    } on TimeoutException {
      throw const SyncFailure(
        code: 'TIMEOUT',
        message: '服务响应超时',
        retryable: true,
      );
    } catch (_) {
      throw const SyncFailure(
        code: 'NETWORK',
        message: '无法连接服务',
        retryable: true,
      );
    }
    if (response.body.length > _maxResponseChars) {
      throw const SyncFailure(code: 'BAD_RESPONSE', message: '服务响应内容过大');
    }
    if (response.status >= 200 && response.status < 300) {
      if (response.body.trim().isEmpty) return const {};
      try {
        final decoded = jsonDecode(response.body);
        return decoded is Map<String, dynamic> ? decoded : const {};
      } catch (_) {
        return const {};
      }
    }
    throw _failure(response.status, response.body);
  }

  SyncFailure _failure(int status, String text) {
    var code = 'HTTP_$status';
    var message = '服务返回 $status';
    String? hint;
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map) {
        final detail = decoded['error'] is Map ? decoded['error'] : decoded;
        if (detail is Map) {
          code = '${detail['code'] ?? code}';
          message = '${detail['message'] ?? message}';
          hint = detail['hint'] as String?;
        }
      }
    } catch (_) {
      // 非 JSON 错误体沿用状态码
    }
    return SyncFailure(
      code: status == 409 ? 'SYNC_CONFLICT' : code,
      message: message,
      status: status,
      hint: hint,
      retryable: status >= 500,
    );
  }
}

SyncApi createSyncApi() => const CookieSyncApi();
