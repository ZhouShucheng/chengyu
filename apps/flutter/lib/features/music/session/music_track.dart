import '../../../capabilities/files/app_files.dart';

/// 循环模式：顺序播放 / 列表循环 / 单曲循环。
enum MusicRepeatMode { off, all, one }

extension MusicRepeatModeLabel on MusicRepeatMode {
  String get label => switch (this) {
    MusicRepeatMode.off => '顺序播放',
    MusicRepeatMode.all => '列表循环',
    MusicRepeatMode.one => '单曲循环',
  };

  MusicRepeatMode get next => switch (this) {
    MusicRepeatMode.off => MusicRepeatMode.all,
    MusicRepeatMode.all => MusicRepeatMode.one,
    MusicRepeatMode.one => MusicRepeatMode.off,
  };
}

/// 播放页单按钮切换的四档播放模式：顺序 / 列表循环 / 单曲循环 / 随机。
///
/// 随机档在会话层复用 `shuffle=true` + `repeatMode=all`（随机播完继续随机），
/// 其余三档保持 `shuffle=false` 并映射到对应的重复模式。
enum MusicPlayMode { sequential, repeatAll, repeatOne, shuffle }

extension MusicPlayModeLabel on MusicPlayMode {
  String get label => switch (this) {
    MusicPlayMode.sequential => '顺序播放',
    MusicPlayMode.repeatAll => '列表循环',
    MusicPlayMode.repeatOne => '单曲循环',
    MusicPlayMode.shuffle => '随机播放',
  };

  MusicPlayMode get next => switch (this) {
    MusicPlayMode.sequential => MusicPlayMode.repeatAll,
    MusicPlayMode.repeatAll => MusicPlayMode.repeatOne,
    MusicPlayMode.repeatOne => MusicPlayMode.shuffle,
    MusicPlayMode.shuffle => MusicPlayMode.sequential,
  };
}

/// 公共音乐播放器接收的一条曲目；不依赖下载历史、任务或本地音乐库。
class MusicTrack {
  const MusicTrack({
    required this.title,
    required this.location,
    this.artist,
    this.source,
    this.fileName,
    this.duration,
    this.cover,
    this.coverHeaders = const {},
    this.filePath,
  });

  final String title;
  final DownloadLocation location;
  final String? artist;

  /// 来源展示名（例如「抖音」「下载音频」）；可为空。
  final String? source;

  /// 实际文件名（用于曲目信息）；可为空。
  final String? fileName;

  final Duration? duration;
  final String? cover;
  final Map<String, String> coverHeaders;

  /// 同一文件的规范路径（例如本地音乐扫描出的文件）；
  /// 只用于让不同来源共享续播进度与最近播放，不直接用于展示或播放。
  final String? filePath;

  /// 播放进度 key：同一路径 / URI 在不同来源之间共享位置。
  String get progressKey {
    final path = filePath?.trim() ?? '';
    if (path.isNotEmpty) return 'file:$path';
    return '${location.kind.name}:${location.value}';
  }

  String get displayTitle {
    final value = title.trim();
    if (value.isNotEmpty) return value;
    final name = fileName?.trim() ?? '';
    if (name.isNotEmpty) return _stripExtension(name);
    final raw = location.value;
    final slash = raw.contains('/') ? raw.lastIndexOf('/') : -1;
    final tail = slash >= 0 ? raw.substring(slash + 1) : raw;
    final cleaned = _stripExtension(tail).trim();
    return cleaned.isEmpty ? '未命名音频' : cleaned;
  }

  String get displayArtist {
    final value = artist?.trim() ?? '';
    return value.isEmpty ? '未知作者' : value;
  }

  String get displaySource => source?.trim() ?? '';

  String get displayFileName {
    final name = fileName?.trim() ?? '';
    if (name.isNotEmpty) return name;
    final raw = location.value;
    if (location.isContentUri) {
      final slash = raw.lastIndexOf('/');
      final tail = slash >= 0 ? raw.substring(slash + 1) : raw;
      return tail.isEmpty ? raw : tail;
    }
    final slash = raw.lastIndexOf('/');
    final tail = slash >= 0 ? raw.substring(slash + 1) : raw;
    return tail.isEmpty ? raw : tail;
  }

  String get secondaryLine {
    final platform = displaySource;
    return platform.isEmpty ? displayArtist : '$displayArtist · $platform';
  }

  MusicTrack copyWith({
    String? title,
    DownloadLocation? location,
    String? artist,
    String? source,
    String? fileName,
    Duration? duration,
    String? cover,
    Map<String, String>? coverHeaders,
    String? filePath,
  }) => MusicTrack(
    title: title ?? this.title,
    location: location ?? this.location,
    artist: artist ?? this.artist,
    source: source ?? this.source,
    fileName: fileName ?? this.fileName,
    duration: duration ?? this.duration,
    cover: cover ?? this.cover,
    coverHeaders: coverHeaders ?? this.coverHeaders,
    filePath: filePath ?? this.filePath,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'location': location.toJson(),
    if ((artist ?? '').isNotEmpty) 'artist': artist,
    if ((source ?? '').isNotEmpty) 'source': source,
    if ((fileName ?? '').isNotEmpty) 'fileName': fileName,
    if (duration != null) 'durationMs': duration!.inMilliseconds,
    if ((cover ?? '').isNotEmpty) 'cover': cover,
    if (coverHeaders.isNotEmpty) 'coverHeaders': coverHeaders,
    if ((filePath ?? '').trim().isNotEmpty) 'filePath': filePath,
  };

  factory MusicTrack.fromJson(Map<String, dynamic> json) {
    final rawLocation = json['location'];
    if (rawLocation is! Map) {
      throw const FormatException('缺少曲目位置');
    }
    final title = json['title'];
    final artist = json['artist'];
    final source = json['source'];
    final fileName = json['fileName'];
    final durationMs = json['durationMs'];
    final cover = json['cover'];
    final rawHeaders = json['coverHeaders'];
    final filePath = json['filePath'];
    return MusicTrack(
      title: title is String ? title : '',
      location: DownloadLocation.fromJson(rawLocation.cast<String, dynamic>()),
      artist: artist is String && artist.isNotEmpty ? artist : null,
      source: source is String && source.isNotEmpty ? source : null,
      fileName: fileName is String && fileName.isNotEmpty ? fileName : null,
      duration: durationMs is num && durationMs > 0
          ? Duration(milliseconds: durationMs.toInt())
          : null,
      cover: cover is String && cover.isNotEmpty ? cover : null,
      coverHeaders: rawHeaders is Map
          ? {
              for (final entry in rawHeaders.entries)
                if (entry.key is String && entry.value is String)
                  entry.key as String: entry.value as String,
            }
          : const {},
      filePath: filePath is String && filePath.trim().isNotEmpty
          ? filePath
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MusicTrack && other.progressKey == progressKey;

  @override
  int get hashCode => progressKey.hashCode;
}

String _stripExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}
