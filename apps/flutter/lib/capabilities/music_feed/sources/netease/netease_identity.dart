import 'dart:convert';

import '../../../files/app_files.dart';

/// 网易云音乐匿名推荐使用的本机轮换状态。
///
/// 只包含推荐轮换计数，不包含账号、Cookie、Token 或设备签名参数。
class NeteaseAnonymousIdentity {
  const NeteaseAnonymousIdentity({this.rotation = 0});

  /// 每次重新加载推荐池递增，用于轮换榜单与推荐池起点。
  final int rotation;

  NeteaseAnonymousIdentity copyWith({int? rotation}) =>
      NeteaseAnonymousIdentity(rotation: rotation ?? this.rotation);

  Map<String, dynamic> toJson() => {'rotation': rotation};

  static NeteaseAnonymousIdentity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final rawRotation = map['rotation'];
    final rotation = rawRotation is num && rawRotation >= 0
        ? rawRotation.toInt()
        : 0;
    return NeteaseAnonymousIdentity(rotation: rotation);
  }
}

abstract interface class NeteaseIdentityStore {
  Future<NeteaseAnonymousIdentity> load();

  Future<NeteaseAnonymousIdentity> advanceRotation();
}

/// `<support>/netease-anonymous.json`：读写失败时静默降级为内存状态。
class JsonNeteaseIdentityStore implements NeteaseIdentityStore {
  JsonNeteaseIdentityStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;
  NeteaseAnonymousIdentity? _cached;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/netease-anonymous.json';

  @override
  Future<NeteaseAnonymousIdentity> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final raw = await _files.readText(await _filePath());
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = NeteaseAnonymousIdentity.tryParse(jsonDecode(raw));
        if (parsed != null) {
          _cached = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // 读取失败时从轮换计数 0 开始
    }
    const created = NeteaseAnonymousIdentity();
    _cached = created;
    await _save(created);
    return created;
  }

  @override
  Future<NeteaseAnonymousIdentity> advanceRotation() async {
    final current = await load();
    final next = current.copyWith(rotation: current.rotation + 1);
    _cached = next;
    await _save(next);
    return next;
  }

  Future<void> _save(NeteaseAnonymousIdentity identity) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(identity.toJson()));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }
}

/// 测试与默认内存场景使用。
class MemoryNeteaseIdentityStore implements NeteaseIdentityStore {
  MemoryNeteaseIdentityStore([NeteaseAnonymousIdentity? identity])
    : _identity = identity ?? const NeteaseAnonymousIdentity();

  NeteaseAnonymousIdentity _identity;

  NeteaseAnonymousIdentity get identity => _identity;

  @override
  Future<NeteaseAnonymousIdentity> load() async => _identity;

  @override
  Future<NeteaseAnonymousIdentity> advanceRotation() async {
    _identity = _identity.copyWith(rotation: _identity.rotation + 1);
    return _identity;
  }
}
