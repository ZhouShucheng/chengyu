import 'dart:convert';
import 'dart:math';

import '../../../files/app_files.dart';

/// 汽水公开接口使用的匿名设备身份：首次生成后保存在本机，后续复用。
///
/// 只包含随机设备参数与推荐轮换计数，不包含账号、Cookie 或 Token。
class SodaAnonymousIdentity {
  const SodaAnonymousIdentity({
    required this.deviceId,
    required this.installId,
    required this.fp,
    this.carDeviceId = '',
    this.rotation = 0,
  });

  final String deviceId;
  final String installId;
  final String fp;

  /// 车机开放平台使用的 19 位数字设备标识；为空时由 [resolvedCarDeviceId] 派生。
  final String carDeviceId;

  /// 每次重新加载推荐池递增，用于轮换发现页电台与歌单。
  final int rotation;

  String get resolvedCarDeviceId {
    if (RegExp(r'^[1-9]\d{18}$').hasMatch(carDeviceId)) return carDeviceId;
    final digits = deviceId.replaceAll(RegExp(r'\D'), '');
    final padded = digits.padLeft(16, '0');
    return '1${padded.substring(padded.length - 16)}00';
  }

  SodaAnonymousIdentity copyWith({int? rotation, String? carDeviceId}) =>
      SodaAnonymousIdentity(
        deviceId: deviceId,
        installId: installId,
        fp: fp,
        carDeviceId: carDeviceId ?? this.carDeviceId,
        rotation: rotation ?? this.rotation,
      );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'installId': installId,
    'fp': fp,
    'carDeviceId': resolvedCarDeviceId,
    'rotation': rotation,
  };

  static SodaAnonymousIdentity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final deviceId = _nonEmpty(map['deviceId']);
    final installId = _nonEmpty(map['installId']);
    if (deviceId == null || installId == null) return null;
    final fp = _nonEmpty(map['fp']) ?? deviceId;
    final carDeviceId = _nonEmpty(map['carDeviceId']) ?? '';
    final rawRotation = map['rotation'];
    final rotation = rawRotation is num && rawRotation >= 0
        ? rawRotation.toInt()
        : 0;
    return SodaAnonymousIdentity(
      deviceId: deviceId,
      installId: installId,
      fp: fp,
      carDeviceId: carDeviceId,
      rotation: rotation,
    );
  }

  static String? _nonEmpty(Object? raw) {
    if (raw is! String) return null;
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
}

abstract interface class SodaIdentityStore {
  Future<SodaAnonymousIdentity> load();

  Future<SodaAnonymousIdentity> advanceRotation();
}

/// `<support>/soda-anonymous.json`：读写失败时静默降级为内存身份。
class JsonSodaIdentityStore implements SodaIdentityStore {
  JsonSodaIdentityStore({AppFiles? files, Random? random})
    : _files = files ?? createAppFiles(),
      _random = random ?? _createRandom();

  final AppFiles _files;
  final Random _random;
  String? _path;
  SodaAnonymousIdentity? _cached;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/soda-anonymous.json';

  @override
  Future<SodaAnonymousIdentity> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final raw = await _files.readText(await _filePath());
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = SodaAnonymousIdentity.tryParse(jsonDecode(raw));
        if (parsed != null) {
          _cached = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // 读取失败时重新生成匿名身份
    }
    final deviceId = _randomNumericId(_random);
    final created = SodaAnonymousIdentity(
      deviceId: deviceId,
      installId: _randomNumericId(_random),
      fp: deviceId,
      carDeviceId: _randomCarDeviceId(_random),
    );
    _cached = created;
    await _save(created);
    return created;
  }

  @override
  Future<SodaAnonymousIdentity> advanceRotation() async {
    final current = await load();
    final next = current.copyWith(rotation: current.rotation + 1);
    _cached = next;
    await _save(next);
    return next;
  }

  Future<void> _save(SodaAnonymousIdentity identity) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(identity.toJson()));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }
}

/// 测试与默认内存场景使用。
class MemorySodaIdentityStore implements SodaIdentityStore {
  MemorySodaIdentityStore([SodaAnonymousIdentity? identity])
    : _identity =
          identity ??
          const SodaAnonymousIdentity(
            deviceId: '1000000000000001',
            installId: '1000000000000002',
            fp: '1000000000000001',
          );

  SodaAnonymousIdentity _identity;

  SodaAnonymousIdentity get identity => _identity;

  @override
  Future<SodaAnonymousIdentity> load() async => _identity;

  @override
  Future<SodaAnonymousIdentity> advanceRotation() async {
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

String _randomNumericId(Random random) {
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i += 1) {
    buffer.write(random.nextInt(10));
  }
  return buffer.toString();
}

String _randomCarDeviceId(Random random) {
  final buffer = StringBuffer()..write(1 + random.nextInt(9));
  for (var i = 0; i < 18; i += 1) {
    buffer.write(random.nextInt(10));
  }
  return buffer.toString();
}
