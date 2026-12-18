/// 账号与同步接口：与 `packages/media-core/src/api.ts` 的语义一致。
library;

class SyncUser {
  const SyncUser({
    required this.id,
    required this.email,
    this.name,
    this.phone,
    this.scope,
  });

  final String id;
  final String email;
  final String? name;
  final String? phone;
  final String? scope;
}

class SyncSession {
  const SyncSession({required this.user, this.token, this.expiresAt});

  final SyncUser user;
  final String? token;
  final int? expiresAt;
}

class SyncEnvelope {
  const SyncEnvelope({required this.rev, required this.updatedAt, this.data});

  final int rev;
  final int updatedAt;
  final Object? data;
}

class SyncWriteResult {
  const SyncWriteResult({required this.rev, required this.updatedAt});

  final int rev;
  final int updatedAt;
}

class SyncFailure implements Exception {
  const SyncFailure({
    required this.code,
    required this.message,
    this.status,
    this.hint,
    this.retryable = false,
  });

  final String code;
  final String message;
  final int? status;
  final String? hint;
  final bool retryable;

  bool get conflict => code == 'SYNC_CONFLICT' || status == 409;
  bool get unauthorized => code == 'UNAUTHORIZED' || status == 401;

  @override
  String toString() => 'SyncFailure($code): $message';
}

abstract interface class SyncApi {
  /// 当前平台是否支持账号与同步。
  bool get supported;

  /// 是否使用同源 HttpOnly Cookie 会话（Web）；原生平台使用 Bearer Token。
  bool get cookieSession;

  /// 未配置服务地址时的默认地址；Web 为当前站点，原生为空串。
  String get defaultBaseUrl;

  /// 已登录时恢复会话（Web 通过同源 Cookie 向服务端确认）；不支持或未登录返回 null。
  Future<SyncUser?> restoreSession({required String baseUrl});

  Future<SyncSession> register({
    required String baseUrl,
    required String email,
    required String password,
    required String inviteCode,
  });

  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  });

  Future<void> logout({required String baseUrl, required String token});

  Future<SyncUser> updateProfile({
    required String baseUrl,
    required String token,
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  });

  Future<void> changePassword({
    required String baseUrl,
    required String token,
    required String currentPassword,
    required String newPassword,
  });

  Future<void> deleteAccount({
    required String baseUrl,
    required String token,
    required String currentPassword,
  });

  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  });

  Future<SyncWriteResult> saveBookmarks({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Object data,
  });

  Future<SyncEnvelope> fetchCredentials({
    required String baseUrl,
    required String token,
  });

  Future<SyncWriteResult> saveCredentials({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Map<String, String> data,
  });

  Future<void> clearCredentials({
    required String baseUrl,
    required String token,
  });
}

/// Web / 桌面等没有原生 HTTP 时抛出「不支持」。
class UnsupportedSyncApi implements SyncApi {
  const UnsupportedSyncApi();

  SyncFailure get _failure =>
      const SyncFailure(code: 'UNSUPPORTED_PLATFORM', message: '当前平台不支持账号同步');

  @override
  bool get supported => false;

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
  }) async => throw _failure;

  @override
  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  }) async => throw _failure;

  @override
  Future<void> logout({required String baseUrl, required String token}) async {
    throw _failure;
  }

  @override
  Future<SyncUser> updateProfile({
    required String baseUrl,
    required String token,
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  }) async => throw _failure;

  @override
  Future<void> changePassword({
    required String baseUrl,
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async => throw _failure;

  @override
  Future<void> deleteAccount({
    required String baseUrl,
    required String token,
    required String currentPassword,
  }) async => throw _failure;

  @override
  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  }) async => throw _failure;

  @override
  Future<SyncWriteResult> saveBookmarks({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Object data,
  }) async => throw _failure;

  @override
  Future<SyncEnvelope> fetchCredentials({
    required String baseUrl,
    required String token,
  }) async => throw _failure;

  @override
  Future<SyncWriteResult> saveCredentials({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Map<String, String> data,
  }) async => throw _failure;

  @override
  Future<void> clearCredentials({
    required String baseUrl,
    required String token,
  }) async => throw _failure;
}
