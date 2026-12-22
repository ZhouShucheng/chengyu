import 'dart:convert';
import 'dart:math';

import '../../../files/app_files.dart';

/// QQ 音乐公开接口使用的匿名设备身份：首次生成后保存在本机，后续复用。
///
/// 只包含随机 `guid` 与推荐轮换计数，不包含账号、Cookie 或 Token。
class QqAnonymousIdentity {
  const QqAnonymousIdentity({required this.guid, this.rotation = 0});

  /// 请求 vkey 时使用的 10 位数字设备标识。
  final String guid;

  /// 每次重新加载推荐池递增，用于轮换歌单 / 新歌类型 / 榜单。
  final int rotation;

  QqAnonymousIdentity copyWith({int? rotation}) =>
      QqAnonymousIdentity(guid: guid, rotation: rotation ?? this.rotation);

  Map<String, dynamic> toJson() => {'guid': guid, 'rotation': rotation};

  static QqAnonymousIdentity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final guid = _nonEmpty(map['guid']);
    if (guid == null || !isUsableQqGuid(guid)) return null;
    final rawRotation = map['rotation'];
    final rotation = rawRotation is num && rawRotation >= 0
        ? rawRotation.toInt()
        : 0;
    return QqAnonymousIdentity(guid: guid, rotation: rotation);
  }

  static String? _nonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
}

/// 平台会拒绝部分测试 / 占位 `guid`（例如 `1234567890` 的匿名 vkey 返回
/// code 1000），生成或读取匿名身份时避开这些值。
const String _blockedAnonymousGuid = '1234567890';

bool isUsableQqGuid(String guid) =>
    guid.trim().isNotEmpty && guid.trim() != _blockedAnonymousGuid;

abstract interface class QqIdentityStore {
  Future<QqAnonymousIdentity> load();

  Future<QqAnonymousIdentity> advanceRotation();
}

/// `<support>/qq-anonymous.json`：读写失败时静默降级为内存身份。
class JsonQqIdentityStore implements QqIdentityStore {
  JsonQqIdentityStore({AppFiles? files, Random? random})
    : _files = files ?? createAppFiles(),
      _random = random ?? _createRandom();

  final AppFiles _files;
  final Random _random;
  String? _path;
  QqAnonymousIdentity? _cached;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/qq-anonymous.json';

  @override
  Future<QqAnonymousIdentity> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final raw = await _files.readText(await _filePath());
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = QqAnonymousIdentity.tryParse(jsonDecode(raw));
        if (parsed != null) {
          _cached = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // 读取失败时重新生成匿名身份
    }
    final created = QqAnonymousIdentity(guid: _randomGuid(_random));
    _cached = created;
    await _save(created);
    return created;
  }

  @override
  Future<QqAnonymousIdentity> advanceRotation() async {
    final current = await load();
    final next = current.copyWith(rotation: current.rotation + 1);
    _cached = next;
    await _save(next);
    return next;
  }

  Future<void> _save(QqAnonymousIdentity identity) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(identity.toJson()));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }
}

/// 测试与默认内存场景使用。
class MemoryQqIdentityStore implements QqIdentityStore {
  MemoryQqIdentityStore([QqAnonymousIdentity? identity])
    : _identity = identity ?? const QqAnonymousIdentity(guid: '10000');

  QqAnonymousIdentity _identity;

  QqAnonymousIdentity get identity => _identity;

  @override
  Future<QqAnonymousIdentity> load() async => _identity;

  @override
  Future<QqAnonymousIdentity> advanceRotation() async {
    _identity = _identity.copyWith(rotation: _identity.rotation + 1);
    return _identity;
  }
}

Random _createRandom() {
  try {
    return Random.secure();
  } catch (_) {
    return Random();
  }
}

String _randomGuid(Random random) {
  while (true) {
    final buffer = StringBuffer()..write(1 + random.nextInt(9));
    for (var i = 0; i < 9; i += 1) {
      buffer.write(random.nextInt(10));
    }
    final guid = buffer.toString();
    if (isUsableQqGuid(guid)) return guid;
  }
}
