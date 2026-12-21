import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/platform_login/platform_login.dart';
import '../../capabilities/vault/vault.dart';

const String platformLoginVaultPrefix = 'platform_login:';

String platformLoginVaultKey(String providerId) =>
    '$platformLoginVaultPrefix$providerId';

/// 本机保存的一个平台登录账号：sessionid 与最近一次读取到的账号资料。
class PlatformLoginAccount {
  const PlatformLoginAccount({
    required this.sessionId,
    this.nickname = '',
    this.accountId = '',
    this.isVip = false,
    this.vipStage = '',
    this.updatedAt,
  });

  final String sessionId;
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
    String? sessionId,
    String? nickname,
    String? accountId,
    bool? isVip,
    String? vipStage,
    DateTime? updatedAt,
  }) => PlatformLoginAccount(
    sessionId: sessionId ?? this.sessionId,
    nickname: nickname ?? this.nickname,
    accountId: accountId ?? this.accountId,
    isVip: isVip ?? this.isVip,
    vipStage: vipStage ?? this.vipStage,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'nickname': nickname,
    'accountId': accountId,
    'isVip': isVip,
    'vipStage': vipStage,
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };

  static PlatformLoginAccount? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final session = map['sessionId'];
    if (session is! String || session.trim().isEmpty) return null;
    return PlatformLoginAccount(
      sessionId: session.trim(),
      nickname: map['nickname'] is String ? map['nickname'] as String : '',
      accountId: map['accountId'] is String ? map['accountId'] as String : '',
      isVip: map['isVip'] == true,
      vipStage: map['vipStage'] is String ? map['vipStage'] as String : '',
      updatedAt: DateTime.tryParse('${map['updatedAt'] ?? ''}'),
    );
  }
}

/// 通用平台登录管理：按 [PlatformLoginProvider] 展示所有平台账号，负责把
/// sessionid 存入 `CredentialVault`、读取资料、刷新资料与退出登录。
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

  String sessionFor(String providerId) =>
      _accounts[providerId]?.sessionId ?? '';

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
      _accounts[provider.id] = parsed;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// 扫码确认后保存登录态：先尝试读取账号资料，资料接口临时失败不丢登录态。
  Future<PlatformLoginAccount> completeLogin(
    String providerId,
    String sessionId,
  ) async {
    final provider = _providersById[providerId];
    if (provider == null) {
      throw const PlatformLoginException('UNKNOWN_PROVIDER', '不支持的登录平台');
    }
    final trimmed = sessionId.trim();
    if (trimmed.isEmpty || RegExp(r'[;\s\x00-\x1F\x7F]').hasMatch(trimmed)) {
      throw const PlatformLoginException('INVALID_SESSION', '登录状态无效，请重新扫码');
    }
    PlatformAccountProfile profile = const PlatformAccountProfile();
    try {
      profile = await provider.fetchProfile(trimmed);
    } on PlatformLoginException catch (error) {
      if (error.code == 'AUTH_EXPIRED' || error.code == 'INVALID_SESSION') {
        rethrow;
      }
    } catch (_) {
      // 资料读取失败时仍保存 sessionid，之后可刷新资料
    }
    final account = PlatformLoginAccount(
      sessionId: trimmed,
      nickname: profile.nickname,
      accountId: profile.id,
      isVip: profile.isVip,
      vipStage: profile.vipStage,
      updatedAt: DateTime.now(),
    );
    await _save(providerId, account);
    if (_disposed) return account;
    _accounts[providerId] = account;
    notifyListeners();
    return account;
  }

  Future<PlatformLoginAccount> refreshProfile(String providerId) async {
    final current = _accounts[providerId];
    final provider = _providersById[providerId];
    if (current == null) {
      throw const PlatformLoginException('NOT_LOGGED_IN', '尚未登录');
    }
    if (provider == null) {
      throw const PlatformLoginException('UNKNOWN_PROVIDER', '不支持的登录平台');
    }
    try {
      final profile = await provider.fetchProfile(current.sessionId);
      final next = current.copyWith(
        nickname: profile.nickname,
        accountId: profile.id,
        isVip: profile.isVip,
        vipStage: profile.vipStage,
        updatedAt: DateTime.now(),
      );
      await _save(providerId, next);
      if (_disposed) return next;
      _accounts[providerId] = next;
      notifyListeners();
      return next;
    } on PlatformLoginException catch (error) {
      if (error.code == 'AUTH_EXPIRED' || error.code == 'INVALID_SESSION') {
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
