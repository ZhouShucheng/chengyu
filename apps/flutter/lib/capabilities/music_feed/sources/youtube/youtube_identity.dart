import 'dart:convert';

import '../../../files/app_files.dart';

/// YouTube 匿名接口使用的 `visitorData` 与推荐轮换计数：只保存平台下发的
/// 匿名访客标识与轮换计数，不包含账号、Cookie 或 Token。
class YoutubeAnonymousIdentity {
  const YoutubeAnonymousIdentity({this.visitorData = '', this.rotation = 0});

  final String visitorData;

  /// 每次重新加载推荐池 / 推荐歌单递增，用于轮换候选。
  final int rotation;

  YoutubeAnonymousIdentity copyWith({String? visitorData, int? rotation}) =>
      YoutubeAnonymousIdentity(
        visitorData: visitorData ?? this.visitorData,
        rotation: rotation ?? this.rotation,
      );

  Map<String, dynamic> toJson() => {
    'visitorData': visitorData,
    'rotation': rotation,
  };

  static YoutubeAnonymousIdentity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final rawRotation = map['rotation'];
    final rotation = rawRotation is num && rawRotation >= 0
        ? rawRotation.toInt()
        : 0;
    final visitor = map['visitorData'];
    return YoutubeAnonymousIdentity(
      visitorData: visitor is String ? visitor.trim() : '',
      rotation: rotation,
    );
  }
}

abstract interface class YoutubeIdentityStore {
  Future<YoutubeAnonymousIdentity> load();

  Future<YoutubeAnonymousIdentity> advanceRotation();

  Future<void> saveVisitorData(String visitorData);
}

/// `<support>/youtube-anonymous.json`：读写失败时静默降级为内存身份。
class JsonYoutubeIdentityStore implements YoutubeIdentityStore {
  JsonYoutubeIdentityStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;
  YoutubeAnonymousIdentity? _cached;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/youtube-anonymous.json';

  @override
  Future<YoutubeAnonymousIdentity> load() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final raw = await _files.readText(await _filePath());
      if (raw != null && raw.trim().isNotEmpty) {
        final parsed = YoutubeAnonymousIdentity.tryParse(jsonDecode(raw));
        if (parsed != null) {
          _cached = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // 读取失败时使用默认匿名身份
    }
    const created = YoutubeAnonymousIdentity();
    _cached = created;
    return created;
  }

  @override
  Future<YoutubeAnonymousIdentity> advanceRotation() async {
    final current = await load();
    final next = current.copyWith(rotation: current.rotation + 1);
    _cached = next;
    await _save(next);
    return next;
  }

  @override
  Future<void> saveVisitorData(String visitorData) async {
    final current = await load();
    if (current.visitorData == visitorData) return;
    final next = current.copyWith(visitorData: visitorData);
    _cached = next;
    await _save(next);
  }

  Future<void> _save(YoutubeAnonymousIdentity identity) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(identity.toJson()));
    } catch (_) {
      // 写失败不影响当前会话
    }
  }
}

/// 测试与默认内存场景使用。
class MemoryYoutubeIdentityStore implements YoutubeIdentityStore {
  MemoryYoutubeIdentityStore([
    YoutubeAnonymousIdentity identity = const YoutubeAnonymousIdentity(
      visitorData: 'test-visitor',
    ),
  ]) : _identity = identity;

  YoutubeAnonymousIdentity _identity;

  YoutubeAnonymousIdentity get identity => _identity;

  @override
  Future<YoutubeAnonymousIdentity> load() async => _identity;

  @override
  Future<YoutubeAnonymousIdentity> advanceRotation() async {
    _identity = _identity.copyWith(rotation: _identity.rotation + 1);
    return _identity;
  }

  @override
  Future<void> saveVisitorData(String visitorData) async {
    _identity = _identity.copyWith(visitorData: visitorData);
  }
}
