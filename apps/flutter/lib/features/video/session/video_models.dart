import '../../../capabilities/files/app_files.dart';

/// 竖滑播放器的画面比例。
enum VideoFitMode { contain, cover, stretch }

extension VideoFitModeLabel on VideoFitMode {
  String get label => switch (this) {
    VideoFitMode.contain => '适应',
    VideoFitMode.cover => '铺满',
    VideoFitMode.stretch => '拉伸',
  };
}

/// 竖屏整剧的三级清屏等级。
enum VideoClearLevel { full, lean, clean }

extension VideoClearLevelLabel on VideoClearLevel {
  String get label => switch (this) {
    VideoClearLevel.full => '完整',
    VideoClearLevel.lean => '精简',
    VideoClearLevel.clean => '全屏',
  };
}

/// 固定清晰度梯档；本地单文件按短边匹配其中一档。
const List<int> standardVideoQualityShortSides = [360, 480, 540, 720, 1080];

String videoQualityLabelForShortSide(int shortSide) {
  if (standardVideoQualityShortSides.contains(shortSide)) {
    return '${shortSide}P';
  }
  return '原画';
}

/// 一个可用清晰度档位；在线源接入后由来源返回多档，本轮本地只有一档。
class VideoQualityOption {
  const VideoQualityOption({
    required this.label,
    this.shortSide,
    this.selected = false,
  });

  final String label;
  final int? shortSide;
  final bool selected;
}

/// 一集。本地视频每部剧只有 1 集，多集留给在线来源。
class VideoEpisodeInfo {
  const VideoEpisodeInfo({
    required this.index,
    required this.title,
    required this.location,
    this.duration,
  });

  final int index;
  final String title;
  final DownloadLocation location;
  final Duration? duration;
}

/// 播放器与列表共用的「一部剧」。
class VideoSeries {
  const VideoSeries({
    required this.id,
    required this.title,
    required this.sourceLabel,
    required this.episodes,
    this.folder,
    this.duration = Duration.zero,
    this.width,
    this.height,
    this.sizeBytes,
    this.qualities = const [],
  });

  final String id;
  final String title;

  /// 来源标签：本地视频 / 已下载。
  final String sourceLabel;
  final String? folder;
  final Duration duration;
  final int? width;
  final int? height;
  final int? sizeBytes;

  /// 在线源真实可用的清晰度档位；为空时按本地宽高推导单一档。
  final List<VideoQualityOption> qualities;

  final List<VideoEpisodeInfo> episodes;

  int get episodeCount => episodes.isEmpty ? 1 : episodes.length;

  DownloadLocation get location => episodes.first.location;

  /// 续播 / 最近播放共用的身份键。
  String get progressKey => id;

  String get resolutionLabel {
    final w = width ?? 0;
    final h = height ?? 0;
    if (w <= 0 || h <= 0) return '';
    return '$w×$h';
  }

  String get subtitle {
    final parts = <String>[
      if ((folder ?? '').trim().isNotEmpty) folder!.trim(),
      if (duration > Duration.zero) formatVideoClock(duration),
      if (resolutionLabel.isNotEmpty) resolutionLabel,
    ];
    return parts.join(' · ');
  }

  /// 面板展示用的清晰度档位：显式档位优先，否则按短边给出一档选中值。
  List<VideoQualityOption> get qualityOptions {
    if (qualities.isNotEmpty) return qualities;
    final w = width ?? 0;
    final h = height ?? 0;
    if (w <= 0 || h <= 0) {
      return const [VideoQualityOption(label: '原画', selected: true)];
    }
    final shortSide = w < h ? w : h;
    return [
      VideoQualityOption(
        label: videoQualityLabelForShortSide(shortSide),
        shortSide: shortSide,
        selected: true,
      ),
    ];
  }
}

/// 收藏 / 最近播放里存的一条，带有简易续播信息。
class VideoCollectionEntry {
  const VideoCollectionEntry({
    required this.id,
    required this.title,
    required this.sourceLabel,
    required this.location,
    this.folder,
    this.duration = Duration.zero,
    this.width,
    this.height,
    this.episodeIndex = 0,
    this.position = Duration.zero,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String sourceLabel;
  final DownloadLocation location;
  final String? folder;
  final Duration duration;
  final int? width;
  final int? height;

  /// 从 0 开始的集下标；本地视频固定 0。
  final int episodeIndex;
  final Duration position;
  final DateTime updatedAt;

  VideoCollectionEntry copyWith({
    Duration? position,
    int? episodeIndex,
    DateTime? updatedAt,
  }) {
    return VideoCollectionEntry(
      id: id,
      title: title,
      sourceLabel: sourceLabel,
      location: location,
      folder: folder,
      duration: duration,
      width: width,
      height: height,
      episodeIndex: episodeIndex ?? this.episodeIndex,
      position: position ?? this.position,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  VideoSeries toSeries() {
    return VideoSeries(
      id: id,
      title: title,
      sourceLabel: sourceLabel,
      folder: folder,
      duration: duration,
      width: width,
      height: height,
      episodes: [
        VideoEpisodeInfo(
          index: episodeIndex,
          title: title,
          location: location,
          duration: duration,
        ),
      ],
    );
  }

  factory VideoCollectionEntry.fromSeries(
    VideoSeries series, {
    Duration position = Duration.zero,
    int episodeIndex = 0,
    DateTime? updatedAt,
  }) {
    return VideoCollectionEntry(
      id: series.id,
      title: series.title,
      sourceLabel: series.sourceLabel,
      location: series.location,
      folder: series.folder,
      duration: series.duration,
      width: series.width,
      height: series.height,
      episodeIndex: episodeIndex,
      position: position,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'source': sourceLabel,
    'kind': location.kind.name,
    'value': location.value,
    if (folder != null) 'folder': folder,
    'durationMs': duration.inMilliseconds,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    'episode': episodeIndex,
    'positionMs': position.inMilliseconds,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  static VideoCollectionEntry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final value = '${raw['value'] ?? ''}'.trim();
    if (id.isEmpty || value.isEmpty) return null;
    final kind = raw['kind'] == DownloadLocationKind.file.name
        ? DownloadLocationKind.file
        : DownloadLocationKind.contentUri;
    final durationMs = raw['durationMs'];
    final positionMs = raw['positionMs'];
    final updated = raw['updatedAt'];
    final width = raw['width'];
    final height = raw['height'];
    final episode = raw['episode'];
    final folder = raw['folder'];
    return VideoCollectionEntry(
      id: id,
      title: '${raw['title'] ?? ''}'.trim().isEmpty
          ? '未命名视频'
          : '${raw['title']}'.trim(),
      sourceLabel: '${raw['source'] ?? ''}'.trim().isEmpty
          ? '本地视频'
          : '${raw['source']}'.trim(),
      location: DownloadLocation(kind: kind, value: value),
      folder: folder is String && folder.trim().isNotEmpty ? folder : null,
      duration: Duration(
        milliseconds: durationMs is num ? durationMs.toInt() : 0,
      ),
      width: width is num ? width.toInt() : null,
      height: height is num ? height.toInt() : null,
      episodeIndex: episode is num ? episode.toInt().clamp(0, 100000) : 0,
      position: Duration(
        milliseconds: positionMs is num ? positionMs.toInt() : 0,
      ),
      updatedAt: updated is num
          ? DateTime.fromMillisecondsSinceEpoch(updated.toInt())
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class VideoCollection {
  const VideoCollection({
    this.favorites = const <VideoCollectionEntry>[],
    this.recent = const <VideoCollectionEntry>[],
  });

  final List<VideoCollectionEntry> favorites;
  final List<VideoCollectionEntry> recent;

  bool isFavorite(String id) => favorites.any((entry) => entry.id == id);

  VideoCollectionEntry? favorite(String id) {
    for (final entry in favorites) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  VideoCollection copyWith({
    List<VideoCollectionEntry>? favorites,
    List<VideoCollectionEntry>? recent,
  }) {
    return VideoCollection(
      favorites: favorites ?? this.favorites,
      recent: recent ?? this.recent,
    );
  }
}

/// 播放器与视频 tab 的用户偏好。
class VideoPrefs {
  /// v2：默认画面比例改为铺满；旧版默认的「适应」读取时迁移为铺满。
  static const int currentVersion = 2;

  const VideoPrefs({
    this.sourceId = 'local',
    this.speed = 1,
    this.fit = VideoFitMode.cover,
    this.sleepTimerMinutes = 0,
  });

  final String sourceId;
  final double speed;
  final VideoFitMode fit;

  /// 定时关闭分钟数；0 表示关闭。
  final int sleepTimerMinutes;

  VideoPrefs copyWith({
    String? sourceId,
    double? speed,
    VideoFitMode? fit,
    int? sleepTimerMinutes,
  }) {
    return VideoPrefs(
      sourceId: sourceId ?? this.sourceId,
      speed: speed ?? this.speed,
      fit: fit ?? this.fit,
      sleepTimerMinutes: sleepTimerMinutes ?? this.sleepTimerMinutes,
    );
  }

  Map<String, Object?> toJson() => {
    'version': currentVersion,
    'sourceId': sourceId,
    'speed': speed,
    'fit': fit.name,
    'sleepTimerMinutes': sleepTimerMinutes,
  };

  /// 旧版存过 `surface: home`，视频 tab 现在永远从推荐流进入，
  /// 首页是推荐流上的二级页；旧字段直接忽略。
  /// 旧版（v1）的默认画面比例是「适应」，统一迁移为「铺满」；
  /// 升级后用户再手动选「适应」会以 v2 保存并保留。
  static VideoPrefs fromJson(Object? raw) {
    if (raw is! Map) return const VideoPrefs();
    final version = raw['version'];
    var fit = VideoFitMode.values.firstWhere(
      (value) => value.name == raw['fit'],
      orElse: () => VideoFitMode.cover,
    );
    if ((version is! num || version < currentVersion) &&
        fit == VideoFitMode.contain) {
      fit = VideoFitMode.cover;
    }
    final speed = raw['speed'];
    final timer = raw['sleepTimerMinutes'];
    final sourceId = '${raw['sourceId'] ?? 'local'}'.trim();
    return VideoPrefs(
      sourceId: sourceId.isEmpty ? 'local' : sourceId,
      speed: speed is num ? speed.toDouble().clamp(0.5, 3.0) : 1,
      fit: fit,
      sleepTimerMinutes: timer is num ? timer.toInt().clamp(0, 600) : 0,
    );
  }
}

/// 秒数格式化成 `3:12` / `1:02:03`。
String formatVideoClock(Duration value) {
  final total = value.inSeconds;
  if (total <= 0) return '0:00';
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final mm = hours > 0 ? minutes.toString().padLeft(2, '0') : '$minutes';
  return hours > 0
      ? '$hours:$mm:${seconds.toString().padLeft(2, '0')}'
      : '$mm:${seconds.toString().padLeft(2, '0')}';
}
