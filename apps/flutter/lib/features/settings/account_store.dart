import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/sync/sync.dart';
import '../../capabilities/vault/vault.dart';
import '../../core/bookmarks/bookmarks.dart';
import '../bookmarks/bookmark_store.dart';
import 'media_settings.dart';

/// 账号与同步：登录、账号资料、修改密码、书签整份同步、平台 Cookie 同步。
///
/// Token 只进 Keystore；服务地址、邮箱、rev 等非敏感状态写 `<support>/account.json`。
class AccountStore extends ChangeNotifier {
  AccountStore({
    required this.files,
    required this.vault,
    required this.api,
    required this.bookmarks,
    required this.settings,
  });

  static const tokenKey = 'account-token';
  static const _cookieSessionMarker = 'cookie-session';

  final AppFiles files;
  final CredentialVault vault;
  final SyncApi api;
  final BookmarkStore bookmarks;
  final MediaSettingsStore settings;

  String baseUrl = '';
  String? email;
  String? name;
  String? phone;
  String? token;
  int rev = 0;
  int credentialRev = 0;
  DateTime? lastSyncAt;
  bool credentialSync = false;
  bool autoSync = true;

  bool busy = false;
  String? message;
  SyncEnvelope? conflict;
  Timer? _pushTimer;
  bool _disposed = false;

  bool get supported => api.supported;
  bool get cookieSession => api.cookieSession;
  bool get credentialSyncSupported => vault.supported;
  bool get signedIn => token != null && token!.isNotEmpty;
  String get statusMessage => message ?? (signedIn ? '已登录 $email' : '未登录');

  Future<void> init() async {
    try {
      final raw = await files.readText(await _statePath());
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          baseUrl = '${decoded['baseUrl'] ?? ''}';
          email = decoded['email'] as String?;
          name = decoded['name'] as String?;
          phone = decoded['phone'] as String?;
          rev = (decoded['rev'] as num?)?.toInt() ?? 0;
          credentialRev = (decoded['credentialRev'] as num?)?.toInt() ?? 0;
          credentialSync = decoded['credentialSync'] == true;
          autoSync = decoded['autoSync'] != false;
          lastSyncAt = DateTime.tryParse('${decoded['lastSyncAt'] ?? ''}');
        }
      }
    } catch (_) {
      // 状态损坏时按未登录处理；后续仍会尝试恢复会话
    }
    if (baseUrl.trim().isEmpty) baseUrl = api.defaultBaseUrl;
    if (api.cookieSession) {
      // Web 会话在 HttpOnly Cookie 里，重启后向同源服务确认是否仍然登录。
      try {
        final user = await api.restoreSession(baseUrl: baseUrl);
        if (user != null) {
          token = _cookieSessionMarker;
          email = user.email;
          name = user.name ?? name;
          phone = user.phone ?? phone;
        } else {
          token = null;
        }
      } catch (_) {
        token = null;
      }
    } else {
      try {
        final values = await vault.loadAll();
        token = values[tokenKey];
        if (token == null || token!.isEmpty) token = null;
      } catch (_) {
        // 保险库不可用时仍可匿名浏览本机数据
        token = null;
      }
    }
    bookmarks.onChanged = _onBookmarksChanged;
    if (!_disposed) notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    baseUrl = value.trim();
    await _persist();
    notifyListeners();
  }

  void _ensureBaseUrl() {
    if (baseUrl.trim().isEmpty && api.cookieSession) {
      baseUrl = api.defaultBaseUrl;
    }
  }

  Future<bool> login(String value, String password) async {
    _ensureBaseUrl();
    if (baseUrl.isEmpty) {
      _fail('请先填写服务地址');
      return false;
    }
    return _runAuth(
      () =>
          api.login(baseUrl: baseUrl, email: value.trim(), password: password),
    );
  }

  Future<bool> register(
    String value,
    String password,
    String inviteCode,
  ) async {
    _ensureBaseUrl();
    if (baseUrl.isEmpty) {
      _fail('请先填写服务地址');
      return false;
    }
    return _runAuth(
      () => api.register(
        baseUrl: baseUrl,
        email: value.trim(),
        password: password,
        inviteCode: inviteCode.trim(),
      ),
    );
  }

  Future<bool> _runAuth(Future<SyncSession> Function() action) async {
    busy = true;
    message = null;
    notifyListeners();
    try {
      final session = await action();
      if (api.cookieSession) {
        token = _cookieSessionMarker;
      } else {
        token = session.token ?? token;
        if (token != null) await vault.save(tokenKey, token!);
      }
      email = session.user.email;
      name = session.user.name;
      phone = session.user.phone;
      rev = 0;
      lastSyncAt = null;
      conflict = null;
      await _persist();
      _ok('已登录 ${session.user.email}');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('登录失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    final current = token;
    if (current != null) {
      try {
        await api.logout(baseUrl: baseUrl, token: current);
      } catch (_) {
        // 本地退出优先，网络失败不保留登录态
      }
    }
    await vault.remove(tokenKey);
    token = null;
    email = null;
    name = null;
    phone = null;
    rev = 0;
    conflict = null;
    await _persist();
    _ok('已退出账号，本机数据保留');
  }

  /// 用另一个账号覆盖当前登录态；新账号登录失败时保留旧登录态。
  Future<bool> switchAccount(String value, String password) async {
    final previousToken = token;
    final ok = await login(value, password);
    if (ok && previousToken != null && previousToken != token) {
      try {
        await api.logout(baseUrl: baseUrl, token: previousToken);
      } catch (_) {
        // 旧会话清理失败不影响新登录态
      }
    }
    return ok;
  }

  Future<bool> updateProfile({
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  }) async {
    final current = token;
    if (current == null) {
      _fail('请先登录');
      return false;
    }
    busy = true;
    message = null;
    notifyListeners();
    try {
      final user = await api.updateProfile(
        baseUrl: baseUrl,
        token: current,
        name: name,
        email: email,
        phone: phone,
        currentPassword: currentPassword,
      );
      this.name = user.name;
      this.email = user.email;
      this.phone = user.phone;
      await _persist();
      _ok('账号资料已保存');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('保存失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final current = token;
    if (current == null) {
      _fail('请先登录');
      return false;
    }
    busy = true;
    message = null;
    notifyListeners();
    try {
      await api.changePassword(
        baseUrl: baseUrl,
        token: current,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      _ok('密码已修改');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('修改失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// 删除云端账号并清理本机登录态；本机书签、设置与平台 Cookie 保留。
  Future<bool> deleteAccount(String currentPassword) async {
    final current = token;
    if (current == null) {
      _fail('请先登录');
      return false;
    }
    busy = true;
    message = null;
    notifyListeners();
    try {
      await api.deleteAccount(
        baseUrl: baseUrl,
        token: current,
        currentPassword: currentPassword,
      );
      _pushTimer?.cancel();
      _pushTimer = null;
      try {
        await vault.remove(tokenKey);
      } catch (_) {
        // 服务端账号已删除；本机安全存储清理失败不阻断退出登录态
      }
      token = null;
      email = null;
      name = null;
      phone = null;
      rev = 0;
      credentialRev = 0;
      credentialSync = false;
      lastSyncAt = null;
      conflict = null;
      await _persist();
      _ok('账号已删除，本机数据保留');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('删除失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _onBookmarksChanged() {
    if (!signedIn || !autoSync || rev == 0 || conflict != null) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 2), () {
      unawaited(pushLocal());
    });
  }

  Future<bool> pushLocal({int? baseRev}) async {
    final current = token;
    if (current == null) return false;
    busy = true;
    message = null;
    notifyListeners();
    try {
      final result = await api.saveBookmarks(
        baseUrl: baseUrl,
        token: current,
        baseRev: baseRev ?? rev,
        data: _document(),
      );
      rev = result.rev;
      lastSyncAt = DateTime.now();
      conflict = null;
      await _persist();
      _ok('书签已上传（rev ${result.rev}）');
      return true;
    } on SyncFailure catch (failure) {
      if (failure.conflict) {
        await _loadConflict();
      } else {
        _fail(failure.message);
      }
      return false;
    } catch (error) {
      _fail('同步失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> syncNow() async {
    final current = token;
    if (current == null) {
      _fail('请先登录');
      return false;
    }
    if (conflict != null) {
      _fail('请先处理同步冲突');
      return false;
    }
    busy = true;
    message = null;
    notifyListeners();
    try {
      final remote = await api.fetchBookmarks(baseUrl: baseUrl, token: current);
      if (remote.data == null) {
        busy = false;
        return await pushLocal(baseRev: remote.rev);
      }
      if (_same(remote.data, _document())) {
        rev = remote.rev;
        lastSyncAt = DateTime.now();
        await _persist();
        _ok('书签已是最新（rev ${remote.rev}）');
        return true;
      }
      if (rev == 0) {
        conflict = remote;
        _fail('云端已有书签；请选择用本机覆盖或恢复云端');
        return false;
      }
      if (remote.rev != rev) {
        _applyRemote(remote);
        _ok('已拉取云端书签（rev ${remote.rev}）');
        return true;
      }
      busy = false;
      return await pushLocal(baseRev: rev);
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('同步失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> _loadConflict() async {
    final current = token;
    if (current == null) return;
    try {
      conflict = await api.fetchBookmarks(baseUrl: baseUrl, token: current);
      _fail('另一台设备已有更新；请选择保留方向');
    } catch (error) {
      _fail('读取云端副本失败：$error');
    }
  }

  /// 冲突时用本机覆盖云端。
  Future<void> useLocal() async {
    final remote = conflict;
    if (remote == null) return;
    conflict = null;
    await pushLocal(baseRev: remote.rev);
  }

  /// 冲突时用云端覆盖本机。
  void useRemote() {
    final remote = conflict;
    if (remote == null) return;
    _applyRemote(remote);
    conflict = null;
    _ok('已用云端书签覆盖本机');
  }

  void _applyRemote(SyncEnvelope remote) {
    final data = remote.data;
    final root = data is Map ? parseStoredBookmarks(data['root']) : null;
    if (root != null) {
      final sort = _sortModeFrom(data);
      unawaited(bookmarks.replaceFromRemote(root, sort));
      rev = remote.rev;
      lastSyncAt = DateTime.now();
      unawaited(_persist());
    }
  }

  BookmarkSortMode _sortModeFrom(Object? data) {
    if (data is Map) {
      final sort = data['sort'];
      for (final mode in BookmarkSortMode.values) {
        if (mode.name == sort) return mode;
      }
    }
    return bookmarks.sortMode;
  }

  Map<String, dynamic> _document() => {
    'version': 1,
    'sort': bookmarks.sortMode.name,
    'root': bookmarks.root.toJson(),
  };

  bool _same(Object? remote, Map<String, dynamic> local) {
    try {
      return jsonEncode(remote) == jsonEncode(local);
    } catch (_) {
      return false;
    }
  }

  Future<bool> uploadCredentials() async {
    final current = token;
    if (current == null) return false;
    if (!vault.supported) {
      _fail('当前平台不支持安全存储，Cookie 同步不可用');
      return false;
    }
    busy = true;
    notifyListeners();
    try {
      final all = await vault.loadAll();
      const platforms = {'douyin', 'kuaishou', 'bilibili'};
      final cookies = <String, String>{
        for (final entry in all.entries)
          if (platforms.contains(entry.key) && entry.value.isNotEmpty)
            entry.key: entry.value,
      };
      final result = await api.saveCredentials(
        baseUrl: baseUrl,
        token: current,
        baseRev: credentialRev,
        data: cookies,
      );
      credentialRev = result.rev;
      await _persist();
      _ok('平台 Cookie 已上传');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('上传失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> pullCredentials() async {
    final current = token;
    if (current == null) return false;
    if (!vault.supported) {
      _fail('当前平台不支持安全存储，Cookie 同步不可用');
      return false;
    }
    busy = true;
    notifyListeners();
    try {
      final remote = await api.fetchCredentials(
        baseUrl: baseUrl,
        token: current,
      );
      final data = remote.data;
      if (data is Map) {
        const platforms = {'douyin', 'kuaishou', 'bilibili'};
        for (final entry in data.entries) {
          final platform = '${entry.key}';
          final value = '${entry.value}';
          if (!platforms.contains(platform) || value.isEmpty) continue;
          await vault.save(platform, value);
          await settings.saveCookie(platform, value);
        }
      }
      credentialRev = remote.rev;
      await _persist();
      _ok('已拉取云端 Cookie');
      return true;
    } on SyncFailure catch (failure) {
      _fail(failure.message);
      return false;
    } catch (error) {
      _fail('拉取失败：$error');
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> clearCloudCredentials() async {
    final current = token;
    if (current == null) return;
    busy = true;
    notifyListeners();
    try {
      await api.clearCredentials(baseUrl: baseUrl, token: current);
      credentialRev = 0;
      credentialSync = false;
      await _persist();
      _ok('已删除云端 Cookie 副本，本机保留');
    } on SyncFailure catch (failure) {
      _fail(failure.message);
    } catch (error) {
      _fail('删除失败：$error');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> setCredentialSync(bool value) async {
    credentialSync = value;
    await _persist();
    notifyListeners();
  }

  void _ok(String value) {
    message = value;
    notifyListeners();
  }

  void _fail(String value) {
    message = value;
    notifyListeners();
  }

  Future<String> _statePath() async =>
      '${await files.supportDir()}/account.json';

  Future<void> _persist() async {
    try {
      await files.writeText(
        await _statePath(),
        jsonEncode({
          'version': 1,
          'baseUrl': baseUrl,
          'email': email,
          'name': name,
          'phone': phone,
          'rev': rev,
          'credentialRev': credentialRev,
          'credentialSync': credentialSync,
          'autoSync': autoSync,
          'lastSyncAt': lastSyncAt?.toIso8601String(),
        }),
      );
    } catch (_) {
      // 状态保存失败不影响登录态
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pushTimer?.cancel();
    if (bookmarks.onChanged == _onBookmarksChanged) {
      bookmarks.onChanged = null;
    }
    super.dispose();
  }
}
