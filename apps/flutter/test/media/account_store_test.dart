import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/sync/sync.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/core/bookmarks/bookmarks.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/features/settings/account_store.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

void main() {
  test('登录保存 Token，书签上传后拉取云端改动', () async {
    final env = await _env();
    expect(await env.account.login('a@example.com', 'password'), isTrue);
    expect(env.account.signedIn, isTrue);
    expect(env.vault.values[AccountStore.tokenKey], 'token-app');

    env.bookmarks.addFolder('root', '开发');
    expect(await env.account.pushLocal(), isTrue);
    expect(env.account.rev, 1);

    // 另一台设备写入新版本。
    env.api.remoteRev = 2;
    env.api.remoteData = _documentWith('云端文件夹');
    expect(await env.account.syncNow(), isTrue);
    expect(
      env.bookmarks.root.children.whereType<BookmarkFolder>().single.title,
      '云端文件夹',
    );
    expect(env.account.rev, 2);
  });

  test('云端已有数据且本机从未同步时报告冲突，可选择方向', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');
    env.api.remoteRev = 3;
    env.api.remoteData = _documentWith('云端');
    env.bookmarks.addFolder('root', '本机');

    expect(await env.account.syncNow(), isFalse);
    expect(env.account.conflict, isNotNull);

    env.account.useRemote();
    expect(
      env.bookmarks.root.children.whereType<BookmarkFolder>().single.title,
      '云端',
    );
    expect(env.account.conflict, isNull);
  });

  test('Cookie 上传与拉取只走保险库和设置', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');
    await env.settings.saveCookie('bilibili', 'SESSDATA=local');

    expect(await env.account.uploadCredentials(), isTrue);
    expect(env.api.remoteCredentials['bilibili'], 'SESSDATA=local');
    expect(
      env.api.remoteCredentials.containsKey(AccountStore.tokenKey),
      isFalse,
    );

    env.api.remoteCredentials['kuaishou'] = 'kuaishou=cloud';
    expect(await env.account.pullCredentials(), isTrue);
    expect(env.vault.values['kuaishou'], 'kuaishou=cloud');
    expect(env.settings.settings.cookies['kuaishou'], 'kuaishou=cloud');

    await env.account.clearCloudCredentials();
    expect(env.api.remoteCredentials, isEmpty);
  });

  test('退出只清登录态，不删本机书签', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');
    env.bookmarks.addFolder('root', '保留');
    await env.account.logout();
    expect(env.account.signedIn, isFalse);
    expect(env.vault.values.containsKey(AccountStore.tokenKey), isFalse);
    expect(env.bookmarks.root.children, hasLength(1));
  });

  test('删除账号清空登录态与本机 Token，保留书签、设置和平台 Cookie', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');
    env.bookmarks.addFolder('root', '保留');
    await env.settings.saveCookie('bilibili', 'SESSDATA=local');
    await env.vault.save('douyin', 'douyin=local');
    env.account.rev = 3;
    env.account.credentialRev = 2;
    env.account.credentialSync = true;
    env.account.lastSyncAt = DateTime.now();

    expect(await env.account.deleteAccount('password'), isTrue);
    expect(env.account.signedIn, isFalse);
    expect(env.account.email, isNull);
    expect(env.account.rev, 0);
    expect(env.account.credentialRev, 0);
    expect(env.account.credentialSync, isFalse);
    expect(env.account.lastSyncAt, isNull);
    expect(env.api.deletedToken, 'token-app');
    expect(env.api.deletedPassword, 'password');
    expect(env.vault.values.containsKey(AccountStore.tokenKey), isFalse);
    expect(env.vault.values['douyin'], 'douyin=local');
    expect(env.settings.settings.cookies['bilibili'], 'SESSDATA=local');
    expect(env.bookmarks.root.children, hasLength(1));
    expect(env.account.message, '账号已删除，本机数据保留');
  });

  test('删除账号密码错误保留登录态与本机 Token', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');
    env.api.deleteFailure = const SyncFailure(
      code: 'UNAUTHORIZED',
      message: '当前密码不正确',
      status: 401,
    );

    expect(await env.account.deleteAccount('wrong-password'), isFalse);
    expect(env.account.signedIn, isTrue);
    expect(env.vault.values[AccountStore.tokenKey], 'token-app');
    expect(env.account.message, '当前密码不正确');
  });

  test('Cookie 会话平台的登录不落盘 Token，重启时从服务端恢复会话', () async {
    final files = _MemoryFiles();
    final vault = _FakeVault(supported: false);
    final settings = MediaSettingsStore(
      sink: JsonMediaSettingsSink(files),
      vault: vault,
    );
    await settings.init();
    final bookmarks = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await bookmarks.init();
    final api = _CookieFakeSync();
    final account = AccountStore(
      files: files,
      vault: vault,
      api: api,
      bookmarks: bookmarks,
      settings: settings,
    );
    await account.init();
    expect(account.supported, isTrue);
    expect(account.cookieSession, isTrue);
    expect(account.credentialSyncSupported, isFalse);
    expect(account.baseUrl, 'https://web.example.com');

    expect(await account.login('a@example.com', 'password'), isTrue);
    expect(account.signedIn, isTrue);
    expect(vault.values.containsKey(AccountStore.tokenKey), isFalse);

    final restored = AccountStore(
      files: files,
      vault: vault,
      api: _CookieFakeSync()
        ..restoredUser = const SyncUser(
          id: 'u1',
          email: 'a@example.com',
          name: '云端用户',
          scope: 'web',
        ),
      bookmarks: bookmarks,
      settings: settings,
    );
    await restored.init();
    expect(restored.signedIn, isTrue);
    expect(restored.email, 'a@example.com');
    expect(restored.name, '云端用户');

    expect(await restored.deleteAccount('password'), isTrue);
    expect(restored.signedIn, isFalse);
    expect(restored.email, isNull);
    expect(vault.values.containsKey(AccountStore.tokenKey), isFalse);
    expect(await restored.uploadCredentials(), isFalse);
    expect(await restored.pullCredentials(), isFalse);
    account.dispose();
    restored.dispose();
  });

  test('账号资料与密码修改更新本地状态', () async {
    final env = await _env();
    await env.account.login('a@example.com', 'password');

    expect(
      await env.account.updateProfile(
        name: '工具用户',
        email: 'a@example.com',
        phone: '+86 138 0000 0000',
      ),
      isTrue,
    );
    expect(env.account.name, '工具用户');
    expect(env.account.phone, '+86 138 0000 0000');
    expect(env.account.message, '账号资料已保存');

    expect(
      await env.account.changePassword('password', 'new-password-456'),
      isTrue,
    );
    expect(env.account.message, '密码已修改');
  });
}

Map<String, dynamic> _documentWith(String folder) => {
  'version': 1,
  'sort': 'newest',
  'root': {
    'type': 'folder',
    'id': 'root',
    'title': '全部书签',
    'children': [
      {
        'type': 'folder',
        'id': 'cloud-folder',
        'title': folder,
        'children': <Object?>[],
      },
    ],
  },
};

Future<
  ({
    AccountStore account,
    _FakeSync api,
    _FakeVault vault,
    MediaSettingsStore settings,
    BookmarkStore bookmarks,
  })
>
_env() async {
  final files = _MemoryFiles();
  final vault = _FakeVault();
  final settings = MediaSettingsStore(
    sink: JsonMediaSettingsSink(files),
    vault: vault,
  );
  await settings.init();
  final bookmarks = BookmarkStore(
    sink: _MemoryBookmarkSink(),
    trashSink: _MemoryTrashSink(),
  );
  await bookmarks.init();
  final api = _FakeSync();
  final account = AccountStore(
    files: files,
    vault: vault,
    api: api,
    bookmarks: bookmarks,
    settings: settings,
  );
  await account.init();
  await account.setBaseUrl('https://cloud.example.com');
  return (
    account: account,
    api: api,
    vault: vault,
    settings: settings,
    bookmarks: bookmarks,
  );
}

class _FakeSync implements SyncApi {
  int remoteRev = 0;
  Object? remoteData;
  Map<String, String> remoteCredentials = {};
  SyncFailure? deleteFailure;
  String? deletedToken;
  String? deletedPassword;

  @override
  bool get supported => true;

  @override
  bool get cookieSession => false;

  @override
  String get defaultBaseUrl => '';

  @override
  Future<SyncUser?> restoreSession({required String baseUrl}) async => null;

  @override
  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  }) async {
    if (password.length < 8) {
      throw const SyncFailure(
        code: 'BAD_CREDENTIALS',
        message: '邮箱或密码错误',
        status: 401,
      );
    }
    return const SyncSession(
      user: SyncUser(id: 'u1', email: 'a@example.com', scope: 'app'),
      token: 'token-app',
    );
  }

  @override
  Future<SyncSession> register({
    required String baseUrl,
    required String email,
    required String password,
    required String inviteCode,
  }) => login(baseUrl: baseUrl, email: email, password: password);

  @override
  Future<void> logout({required String baseUrl, required String token}) async {}

  @override
  Future<SyncUser> updateProfile({
    required String baseUrl,
    required String token,
    required String name,
    required String email,
    required String phone,
    String? currentPassword,
  }) async => SyncUser(
    id: 'u1',
    email: email,
    name: name.isEmpty ? null : name,
    phone: phone.isEmpty ? null : phone,
    scope: 'app',
  );

  @override
  Future<void> changePassword({
    required String baseUrl,
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {}

  @override
  Future<void> deleteAccount({
    required String baseUrl,
    required String token,
    required String currentPassword,
  }) async {
    final failure = deleteFailure;
    if (failure != null) throw failure;
    deletedToken = token;
    deletedPassword = currentPassword;
  }

  @override
  Future<SyncEnvelope> fetchBookmarks({
    required String baseUrl,
    required String token,
  }) async => SyncEnvelope(rev: remoteRev, updatedAt: 1, data: remoteData);

  @override
  Future<SyncWriteResult> saveBookmarks({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Object data,
  }) async {
    if (baseRev != remoteRev) {
      throw const SyncFailure(
        code: 'SYNC_CONFLICT',
        message: '冲突',
        status: 409,
      );
    }
    remoteRev += 1;
    remoteData = data;
    return SyncWriteResult(rev: remoteRev, updatedAt: 2);
  }

  @override
  Future<SyncEnvelope> fetchCredentials({
    required String baseUrl,
    required String token,
  }) async =>
      SyncEnvelope(rev: 1, updatedAt: 1, data: Map.of(remoteCredentials));

  @override
  Future<SyncWriteResult> saveCredentials({
    required String baseUrl,
    required String token,
    required int baseRev,
    required Map<String, String> data,
  }) async {
    remoteCredentials = Map.of(data);
    return const SyncWriteResult(rev: 1, updatedAt: 1);
  }

  @override
  Future<void> clearCredentials({
    required String baseUrl,
    required String token,
  }) async {
    remoteCredentials = {};
  }
}

class _CookieFakeSync extends _FakeSync {
  SyncUser? restoredUser;

  @override
  bool get cookieSession => true;

  @override
  String get defaultBaseUrl => 'https://web.example.com';

  @override
  Future<SyncUser?> restoreSession({required String baseUrl}) async =>
      restoredUser;

  @override
  Future<SyncSession> login({
    required String baseUrl,
    required String email,
    required String password,
  }) async => SyncSession(
    user: SyncUser(id: 'u1', email: email, scope: 'web'),
  );
}

class _FakeVault implements CredentialVault {
  _FakeVault({this.supported = true});

  final Map<String, String> values = {};
  @override
  final bool supported;

  @override
  Future<Map<String, String>> loadAll() async => Map.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/account';

  @override
  Future<String> downloadsDir() async => '/tmp/account/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    files[path] = base64Encode(bytes);
  }

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}

class _MemoryBookmarkSink implements BookmarkSink {
  BookmarkFolder? root;
  BookmarkSortMode sort = BookmarkSortMode.newest;

  @override
  Future<({BookmarkFolder root, BookmarkSortMode sort})?> load() async {
    final root = this.root;
    return root == null ? null : (root: root, sort: sort);
  }

  @override
  Future<void> save(BookmarkFolder root, BookmarkSortMode sort) async {
    this.root = root;
    this.sort = sort;
  }
}

class _MemoryTrashSink implements BookmarkTrashSink {
  @override
  Future<List<BookmarkTrashEntry>> load() async => const [];

  @override
  Future<void> save(List<BookmarkTrashEntry> entries) async {}
}
