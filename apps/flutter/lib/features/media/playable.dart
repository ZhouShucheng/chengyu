import '../../capabilities/files/app_files.dart';

/// 下载历史里可回放的成品类型。
enum MediaPlayableKind { video, audio, image }

/// 一条可回放的成品：类型、保存后的文件名与实际访问位置。
class MediaPlayable {
  const MediaPlayable({
    required this.kind,
    required this.name,
    required this.location,
  });

  final MediaPlayableKind kind;
  final String name;
  final DownloadLocation location;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'name': name,
    'location': location.toJson(),
  };

  factory MediaPlayable.fromJson(Map<String, dynamic> json) {
    final kind = switch (json['kind']) {
      'video' => MediaPlayableKind.video,
      'audio' => MediaPlayableKind.audio,
      'image' => MediaPlayableKind.image,
      final other => throw FormatException('未知的可回放类型: $other'),
    };
    final name = json['name'];
    if (name is! String || name.isEmpty) {
      throw const FormatException('缺少成品文件名');
    }
    final rawLocation = json['location'];
    if (rawLocation is! Map) {
      throw const FormatException('缺少成品位置');
    }
    return MediaPlayable(
      kind: kind,
      name: name,
      location: DownloadLocation.fromJson(rawLocation.cast<String, dynamic>()),
    );
  }
}

/// 解析历史里保存的可回放列表；旧记录没有该字段或单条损坏时忽略。
List<MediaPlayable> mediaPlayablesFromJson(Object? raw) {
  if (raw is! List) return const [];
  final result = <MediaPlayable>[];
  for (final item in raw) {
    if (item is! Map) continue;
    try {
      result.add(MediaPlayable.fromJson(item.cast<String, dynamic>()));
    } catch (_) {
      // 跳过损坏条目，不影响其他成品
    }
  }
  return result;
}
