import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../network/system_proxy.dart';
import 'sync_types.dart';

/// 设备直连云端的账号 / 同步客户端；只用 Bearer，不依赖 Cookie。
class HttpSyncApi implements SyncApi {
  const HttpSyncApi();

  static const _timeout = Duration(seconds: 30);
  static const _maxResponseBytes = 4 * 1024 * 1024;

  @override
  bool get supported => true;

  @override
  bool get cookieSession => false;

  @override
  String get defaultBaseUrl => '';

  @override
  Future<SyncUser?> restoreSession({required String baseUrl}) async => null;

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
        'client': 'app',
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
      body: {'email': email, 'password': password, 'client': 'app'},
    );
    return _session(payload);
  }

  @override
  Future<void> logout({required String baseUrl, required String token}) async {
    await _send(baseUrl, '/api/auth/logout', method: 'POST', token: token);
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
      token: token,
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
      token: token,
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
      token: token,
      body: {'currentPassword': currentPassword},
    );
  }

  @override
  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  }) async {
    final payload = await _send(baseUrl, '/api/sync/bookmarks', token: token);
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
      token: token,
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
    final payload = await _send(baseUrl, '/api/sync/credentials', token: token);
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
      token: token,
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
    await _send(
      baseUrl,
      '/api/sync/credentials',
      method: 'DELETE',
      token: token,
    );
  }

  SyncSession _session(Map<String, dynamic> payload) {
    final user = payload['user'];
    if (user is! Map) {
      throw const SyncFailure(code: 'BAD_RESPONSE', message: '账号响应缺少用户信息');
    }
    return SyncSession(
      user: _user(user),
      token: payload['token'] as String?,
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

  Future<Map<String, dynamic>> _send(
    String baseUrl,
    String path, {
    String method = 'GET',
    String? token,
    Object? body,
  }) async {
    final root = baseUrl.trim();
    if (root.isEmpty) {
      throw const SyncFailure(code: 'BAD_CONFIG', message: '请先填写服务地址');
    }
    final uri = Uri.tryParse(
      root.endsWith('/') ? '$root${path.substring(1)}' : '$root$path',
    );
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
    HttpClient? client;
    try {
      client = await createSystemHttpClient(
        uri,
        connectionTimeout: const Duration(seconds: 15),
      );
      final request = await client.openUrl(method, uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      if (token != null && token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.followRedirects = false;
      final response = await request.close().timeout(_timeout);
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_timeout)) {
        bytes.add(chunk);
        if (bytes.length > _maxResponseBytes) {
          throw const SyncFailure(code: 'BAD_RESPONSE', message: '服务响应内容过大');
        }
      }
      final text = utf8.decode(bytes.takeBytes(), allowMalformed: true);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (text.trim().isEmpty) return const {};
        final decoded = jsonDecode(text);
        return decoded is Map<String, dynamic> ? decoded : const {};
      }
      throw _failure(response.statusCode, text);
    } on SyncFailure {
      rethrow;
    } on TimeoutException {
      throw const SyncFailure(
        code: 'TIMEOUT',
        message: '服务响应超时',
        retryable: true,
      );
    } on SocketException catch (error) {
      throw SyncFailure(
        code: 'NETWORK',
        message: '无法连接服务：${error.message}',
        retryable: true,
      );
    } finally {
      client?.close(force: true);
    }
  }

  static bool _isLoopbackHost(String host) {
    final value = host.toLowerCase();
    return value == 'localhost' ||
        value == '127.0.0.1' ||
        value == '::1' ||
        value == '[::1]';
  }

  SyncFailure _failure(int status, String text) {
    String code = 'HTTP_$status';
    String message = '服务返回 $status';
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

SyncApi createSyncApi() => const HttpSyncApi();
