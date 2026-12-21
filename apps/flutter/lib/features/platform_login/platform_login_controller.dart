import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/platform_login/platform_login.dart';
import '../../capabilities/vault/vault.dart';

const String platformLoginVaultPrefix = 'platform_login:';

String platformLoginVaultKey(String providerId) =>
    '$platformLoginVaultPrefix$providerId';

/// 本机保存的一个平台登录账号：不透明凭据与最近一次读取到的账号资料。
class PlatformLoginAccount {
  const PlatformLoginAccount({
    required this.credential,
    this.nickname = '',
    this.accountId = '',
    this.isVip = false,
    this.vipStage = '',
    this.updatedAt,
  });

  final String credential;
  final String nickname;
  final String accountId;
  final bool isVip;
  final String vipStage;
  final DateTime? updatedAt;

  String get displayName {
    final name = nickname.trim();
    if (name.isNotEmpty) return name;
    final id = accountId.trim();
    return id.isEmpty ? '已登录' : id;
  }

  PlatformLoginAccount copyWith({
    String? credential,
    String? nickname,
    String? accountId,
    bool? isVip,
    String? vipStage,
    DateTime? updatedAt,
  }) => PlatformLoginAccount(
    credential: credential ?? this.credential,
    nickname: nickname ?? this.nickname,
    accountId: accountId ?? this.accountId,
    isVip: isVip ?? this.isVip,
    vipStage: vipStage ?? this.vipStage,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'credential': credential,
    'nickname': nickname,
    'accountId': accountId,
    'isVip': isVip,
    'vipStage': vipStage,
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };

  static PlatformLoginAccount? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final credential = map['credential'];
    if (credential is! String || credential.trim().isEmpty) return null;
    return PlatformLoginAccount(
      credential: credential.trim(),
      nickname: map['nickname'] is String ? map['nickname'] as String : '',
      accountId: map['accountId'] is String ? map['accountId'] as String : '',
      isVip: map['isVip'] == true,
      vipStage: map['vipStage'] is String ? map['vipStage'] as String : '',
      updatedAt: DateTime.tryParse('${map['updatedAt'] ?? ''}'),
    );
  }
}

/// 通用平台登录管理：按 [PlatformLoginProvider] 展示所有平台账号，负责把
/// 平台返回的不透明登录凭据存入 `CredentialVault`、读取资料、刷新资料与退出登录。
///
/// 与具体音乐平台、推荐源或播放器解耦；设置页「平台登录管理」、推荐源入口
/// 与推荐控制器共用同一个控制器实例。
class PlatformLoginController extends ChangeNotifier {
  PlatformLoginController({
    required this.vault,
    required List<PlatformLoginProvider> providers,
  }) : _providers = List.unmodifiable(providers),
       _providersById = {
         for (final provider in providers) provider.id: provider,
       };

  final CredentialVault vault;
  final List<PlatformLoginProvider> _providers;
  final Map<String, PlatformLoginProvider> _providersById;
  final Map<String, PlatformLoginAccount> _accounts = {};
  bool _initialized = false;
  bool _disposed = false;

  bool get vaultSupported => vault.supported;

  List<PlatformLoginProvider> get providers => _providers;

  PlatformLoginProvider? provider(String providerId) =>
      _providersById[providerId];

  bool isLoggedIn(String providerId) => _accounts.containsKey(providerId);

  PlatformLoginAccount? account(String providerId) => _accounts[providerId];

  String credentialFor(String providerId) =>
      _accounts[providerId]?.credential ?? '';

  Future<void> init() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    Map<String, String> secrets;
    try {
      secrets = await vault.loadAll();
    } catch (_) {
      secrets = const {};
    }
    if (_disposed) return;
    var changed = false;
    for (final provider in _providers) {
      final raw = secrets[platformLoginVaultKey(provider.id)];
      if (raw == null || raw.trim().isEmpty) continue;
      PlatformLoginAccount? parsed;
      try {
        parsed = PlatformLoginAccount.tryParse(jsonDecode(raw));
      } catch (_) {
        parsed = null;
      }
      if (parsed == null) continue;
      if (!provider.acceptsCredential(parsed.credential)) {
        try {
          await vault.remove(platformLoginVaultKey(provider.id));
        } catch (_) {
          // 清理旧格式凭据失败时保持未登录，下次启动再尝试
        }
        continue;
      }
      _accounts[provider.id] = parsed;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// 扫码确认并换取凭据后保存登录态。
  Future<PlatformLoginAccount> completeLogin(
    String providerId,
    PlatformLoginResult result,
  ) async {
    if (_providersById[providerId] == null) {
      throw const PlatformLoginException('UNKNOWN_PROVIDER', '不支持的登录平台');
    }
    final credential = result.credential.trim();
    if (credential.isEmpty) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录状态无效，请重新扫码');
    }
    final account = PlatformLoginAccount(
      credential: credential,
      nickname: result.profile.nickname,
      accountId: result.profile.id,
      isVip: result.profile.isVip,
      vipStage: result.profile.vipStage,
      updatedAt: DateTime.now(),
    );
    await _save(providerId, account);
    if (_disposed) return account;
    _accounts[providerId] = account;
    notifyListeners();
    return account;
  }

  Future<PlatformLoginAccount> refreshProfile(
    String providerId, {
    bool forceRefresh = false,
  }) async {
    final current = _accounts[providerId];
    final provider = _providersById[providerId];
    if (current == null) {
      throw const PlatformLoginException('NOT_LOGGED_IN', '尚未登录');
    }
    if (provider == null) {
      throw const PlatformLoginException('UNKNOWN_PROVIDER', '不支持的登录平台');
    }
    try {
      final refreshed = await provider.fetchProfile(
        current.credential,
        forceRefresh: forceRefresh,
      );
      final next = current.copyWith(
        credential: refreshed.credential,
        nickname: refreshed.profile.nickname,
        accountId: refreshed.profile.id,
        isVip: refreshed.profile.isVip,
        vipStage: refreshed.profile.vipStage,
        updatedAt: DateTime.now(),
      );
      await _save(providerId, next);
      if (_disposed) return next;
      _accounts[providerId] = next;
      notifyListeners();
      return next;
    } on PlatformLoginException catch (error) {
      if (error.code == 'AUTH_EXPIRED' || error.code == 'INVALID_CREDENTIAL') {
        await logout(providerId);
      }
      rethrow;
    }
  }

  Future<void> logout(String providerId) async {
    try {
      await vault.remove(platformLoginVaultKey(providerId));
    } catch (_) {
      // 删除失败仍清理内存状态
    }
    if (_disposed) return;
    if (_accounts.remove(providerId) != null) notifyListeners();
  }

  Future<void> _save(String providerId, PlatformLoginAccount account) async {
    if (!vault.supported) {
      throw const PlatformLoginException('UNSUPPORTED', '当前平台不支持安全保存登录状态');
    }
    await vault.save(
      platformLoginVaultKey(providerId),
      jsonEncode(account.toJson()),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    for (final provider in _providers) {
      unawaited(provider.close());
    }
    super.dispose();
  }
}
