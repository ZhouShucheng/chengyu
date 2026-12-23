import 'dart:convert';

import '../../../files/app_files.dart';

/// B 站公开接口使用的匿名指纹与推荐轮换计数：只保存随机 / 平台下发的
/// `buvid3` / `buvid4` 与轮换计数，不包含账号、Cookie 或 Token。
class BilibiliAnonymousIdentity {
  const BilibiliAnonymousIdentity({
    this.buvid3 = '',
    this.buvid4 = '',
    this.rotation = 0,
  });

  final String buvid3;
  final String buvid4;

  /// 每次重新加载推荐池 / 推荐歌单递增，用于轮换候选。
  final int rotation;

  bool get hasBuvid => buvid3.trim().isNotEmpty;

  BilibiliAnonymousIdentity copyWith({
    String? buvid3,
    String? buvid4,
    int? rotation,
  }) => BilibiliAnonymousIdentity(
    buvid3: buvid3 ?? this.buvid3,
    buvid4: buvid4 ?? this.buvid4,
    rotation: rotation ?? this.rotation,
  );

  Map<String, dynamic> toJson() => {
    'buvid3': buvid3,
    'buvid4': buvid4,
    'rotation': rotation,
  };

  static BilibiliAnonymousIdentity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final rawRotation = map['rotation'];
    final rotation = rawRotation is num && rawRotation >= 0
        ? rawRotation.toInt()
        : 0;
    return BilibiliAnonymousIdentity(
      buvid3: _string(map['buvid3']) ?? '',
      buvid4: _string(map['buvid4']) ?? '',
      rotation: rotation,
    );
  }
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

abstract interface class BilibiliIdentityStore {
  Future<BilibiliAnonymousIdentity> load();

  Future<BilibiliAnonymousIdentity> advanceRotation();

  Future<void> saveBuvid({required String buvid3, required String buvid4});
}

/// `<support>/bilibili-anonymous.json`：读写失败时静默降级为内存身份。
class JsonBilibiliIdentityStore implements BilibiliIdentityStore {
  JsonBilibiliIdentityStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;
  BilibiliAnonymousIdentity? _cached;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/bilibili-anonymous.json';

  @override
  Future<BilibiliAnonymousIdentity> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final raw = await _files.readText(await _filePath());
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = BilibiliAnonymousIdentity.tryParse(jsonDecode(raw));
        if (parsed != null) {
          _cached = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // 读取失败时重新生成匿名身份
    }
    const created = BilibiliAnonymousIdentity();
    _cached = created;
    return created;
  }

  @override
  Future<BilibiliAnonymousIdentity> advanceRotation() async {
    final current = await load();
    final next = current.copyWith(rotation: current.rotation + 1);
    _cached = next;
    await _save(next);
    return next;
  }

  @override
  Future<void> saveBuvid({
    required String buvid3,
    required String buvid4,
  }) async {
    final current = await load();
    final next = current.copyWith(buvid3: buvid3, buvid4: buvid4);
    _cached = next;
    await _save(next);
  }

  Future<void> _save(BilibiliAnonymousIdentity identity) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(identity.toJson()));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }
}

/// 测试与默认内存场景使用。
class MemoryBilibiliIdentityStore implements BilibiliIdentityStore {
  MemoryBilibiliIdentityStore([
    BilibiliAnonymousIdentity identity = const BilibiliAnonymousIdentity(
      buvid3: 'test-buvid3',
      buvid4: 'test-buvid4',
    ),
  ]) : _identity = identity;

  BilibiliAnonymousIdentity _identity;

  BilibiliAnonymousIdentity get identity => _identity;

  @override
  Future<BilibiliAnonymousIdentity> load() async => _identity;

  @override
  Future<BilibiliAnonymousIdentity> advanceRotation() async {
    _identity = _identity.copyWith(rotation: _identity.rotation + 1);
    return _identity;
  }

  @override
  Future<void> saveBuvid({
    required String buvid3,
    required String buvid4,
  }) async {
    _identity = _identity.copyWith(buvid3: buvid3, buvid4: buvid4);
  }
}
