import '../../../capabilities/files/app_files.dart';

/// 在线缓存封面在 `MusicTrack.cover` 里的前缀，后面跟本地封面文件路径。
const String cachedCoverPrefix = 'cachefile:';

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

/// 在线推荐歌曲的播放信息：只保留在当前会话内，不写入本地队列快照 /
/// 最近播放 / 已下载历史；签名地址过期时由推荐控制器刷新。
class RemoteMusicInfo {
  const RemoteMusicInfo({
    required this.id,
    required this.streamUrl,
    this.sourceId = 'custom',
    this.album,
    this.expiresAt,
    this.headers = const {},
    this.preview = false,
    this.collected = false,
  });

  final String id;

  /// 音源 id：`soda` / `qq` / `netease` / `custom` 等。
  final String sourceId;
  final String streamUrl;
  final String? album;
  final DateTime? expiresAt;
  final Map<String, String> headers;

  /// true 表示平台只返回了试听片段（会员歌曲公开试听流）。
  final bool preview;

  /// 平台返回的账号收藏状态（汽水车机账号）。
  final bool collected;

  bool isExpiredAt(DateTime now) {
    final expires = expiresAt;
    if (expires == null) return false;
    return !now.isBefore(expires.subtract(const Duration(seconds: 30)));
  }

  RemoteMusicInfo copyWith({
    String? streamUrl,
    DateTime? expiresAt,
    Map<String, String>? headers,
    bool? preview,
    bool? collected,
  }) => RemoteMusicInfo(
    id: id,
    sourceId: sourceId,
    streamUrl: streamUrl ?? this.streamUrl,
    album: album,
    expiresAt: expiresAt ?? this.expiresAt,
    headers: headers ?? this.headers,
    preview: preview ?? this.preview,
    collected: collected ?? this.collected,
  );
}

/// 公共音乐播放器接收的一条曲目；不依赖下载历史、任务或本地音乐库。
///
/// 在线推荐歌曲用 [remote] 标记，其余字段（标题 / 作者 / 封面等）与本地曲目
/// 共用同一套界面与队列逻辑。
class MusicTrack {
  const MusicTrack({
    required this.title,
    this.location = const DownloadLocation.file(''),
    this.artist,
    this.album,
    this.source,
    this.fileName,
    this.duration,
    this.cover,
    this.coverHeaders = const {},
    this.filePath,
    this.remote,
  });

  final String title;
  final DownloadLocation location;
  final String? artist;

  /// 专辑名；本地音乐库可读出，下载音频与部分在线歌曲可能为空。
  final String? album;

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

  /// 在线推荐歌曲的播放信息；本地曲目为 null。
  final RemoteMusicInfo? remote;

  bool get isRemote => remote != null;

  /// 播放进度 key：同一路径 / URI 在不同来源之间共享位置；在线歌曲按 id 区分。
  String get progressKey {
    final online = remote;
    if (online != null) return 'remote:${online.sourceId}:${online.id}';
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
    if (isRemote) return remote!.album ?? remote!.id;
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

  /// 专辑名：在线推荐优先用平台返回的专辑，其次用本地标签。
  String get displayAlbum {
    final online = remote?.album?.trim() ?? '';
    if (online.isNotEmpty) return online;
    return album?.trim() ?? '';
  }

  /// 推荐流播放列表的第二行：`作者 · 专辑`，没有专辑时只显示作者。
  String get artistAlbumLine {
    final name = displayAlbum;
    return name.isEmpty ? displayArtist : '$displayArtist · $name';
  }

  MusicTrack copyWith({
    String? title,
    DownloadLocation? location,
    String? artist,
    String? album,
    String? source,
    String? fileName,
    Duration? duration,
    String? cover,
    Map<String, String>? coverHeaders,
    String? filePath,
    RemoteMusicInfo? remote,
  }) => MusicTrack(
    title: title ?? this.title,
    location: location ?? this.location,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    source: source ?? this.source,
    fileName: fileName ?? this.fileName,
    duration: duration ?? this.duration,
    cover: cover ?? this.cover,
    coverHeaders: coverHeaders ?? this.coverHeaders,
    filePath: filePath ?? this.filePath,
    remote: remote ?? this.remote,
  );

  Map<String, dynamic> toJson() => {
    'title': title,
    'location': location.toJson(),
    if ((artist ?? '').isNotEmpty) 'artist': artist,
    if ((album ?? '').isNotEmpty) 'album': album,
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
    final album = json['album'];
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
      album: album is String && album.isNotEmpty ? album : null,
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
