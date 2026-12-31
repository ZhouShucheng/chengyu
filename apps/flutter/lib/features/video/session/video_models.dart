import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/playback/playback_types.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';

/// 字幕字号档位。
enum VideoSubtitleSize { small, medium, large }

extension VideoSubtitleSizeLabel on VideoSubtitleSize {
  String get label => switch (this) {
    VideoSubtitleSize.small => '小',
    VideoSubtitleSize.medium => '中',
    VideoSubtitleSize.large => '大',
  };
}

/// 字幕样式：仅描边 / 半透明底块。
enum VideoSubtitleStyle { outline, box }

extension VideoSubtitleStyleLabel on VideoSubtitleStyle {
  String get label => switch (this) {
    VideoSubtitleStyle.outline => '描边',
    VideoSubtitleStyle.box => '底块',
  };
}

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
    this.id,
    this.shortSide,
    this.codec = '',
    this.bitrate = 0,
    this.sizeBytes = 0,
    this.selected = false,
  });

  final String label;

  /// 来源内部的档位 id（红果为 `720p`）。
  final String? id;
  final int? shortSide;
  final String codec;
  final int bitrate;
  final int sizeBytes;
  final bool selected;
}

/// 一条播放器时间轴标记（进度条标记点 + 列表跳转 / 重命名 / 删除）。
class VideoBookmark {
  const VideoBookmark({
    required this.id,
    required this.position,
    required this.label,
    required this.createdAt,
  });

  final String id;
  final Duration position;
  final String label;
  final DateTime createdAt;

  VideoBookmark copyWith({String? label, Duration? position}) {
    return VideoBookmark(
      id: id,
      position: position ?? this.position,
      label: label ?? this.label,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'positionMs': position.inMilliseconds,
    'label': label,
    'createdAt': createdAt.millisecondsSinceEpoch,
  };

  static VideoBookmark? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final positionMs = raw['positionMs'];
    if (id.isEmpty || positionMs is! num || positionMs < 0) return null;
    final position = Duration(milliseconds: positionMs.toInt());
    final rawLabel = '${raw['label'] ?? ''}'.trim();
    final created = raw['createdAt'];
    return VideoBookmark(
      id: id,
      position: position,
      label: rawLabel.isEmpty ? '标记 ${formatVideoClock(position)}' : rawLabel,
      createdAt: created is num
          ? DateTime.fromMillisecondsSinceEpoch(created.toInt())
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// 一集。本地视频每部剧只有 1 集，多集留给在线来源。
class VideoEpisodeInfo {
  const VideoEpisodeInfo({
    required this.index,
    required this.title,
    this.location,
    this.duration,
    this.episodeId,
  });

  final int index;
  final String title;

  /// 本地位置；在线来源在播放时才准备成本地缓存。
  final DownloadLocation? location;
  final Duration? duration;

  /// 在线来源的分集 id。
  final String? episodeId;
}

/// 播放器与列表共用的「一部剧」。
class VideoSeries {
  const VideoSeries({
    required this.id,
    required this.title,
    required this.sourceLabel,
    required this.episodes,
    this.sourceId = 'local',
    this.folder,
    this.duration = Duration.zero,
    this.width,
    this.height,
    this.sizeBytes,
    this.coverUrl,
    this.description,
    this.totalEpisodes,
    this.qualities = const [],
  });

  final String id;
  final String title;

  /// 来源 id：本地为 `local`，红果为 `hongguo`。
  final String sourceId;

  /// 来源标签：本地视频 / 已下载 / 红果短剧。
  final String sourceLabel;
  final String? folder;
  final Duration duration;
  final int? width;
  final int? height;
  final int? sizeBytes;

  /// 在线封面地址（本地缩略图仍走 VideoThumb）。
  final String? coverUrl;
  final String? description;

  /// 在线来源在分集表加载前的总集数。
  final int? totalEpisodes;

  /// 在线源真实可用的清晰度档位；为空时按本地宽高推导单一档。
  final List<VideoQualityOption> qualities;

  final List<VideoEpisodeInfo> episodes;

  bool get isRemote => sourceId != 'local';

  int get episodeCount {
    if (episodes.isNotEmpty) return episodes.length;
    final total = totalEpisodes;
    return total != null && total > 0 ? total : 1;
  }

  DownloadLocation? get location =>
      episodes.isEmpty ? null : episodes.first.location;

  VideoSeries copyWith({
    List<VideoEpisodeInfo>? episodes,
    List<VideoQualityOption>? qualities,
    int? totalEpisodes,
    Duration? duration,
    int? width,
    int? height,
    int? sizeBytes,
    String? coverUrl,
    String? description,
  }) {
    return VideoSeries(
      id: id,
      title: title,
      sourceId: sourceId,
      sourceLabel: sourceLabel,
      folder: folder,
      duration: duration ?? this.duration,
      width: width ?? this.width,
      height: height ?? this.height,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      coverUrl: coverUrl ?? this.coverUrl,
      description: description ?? this.description,
      totalEpisodes: totalEpisodes ?? this.totalEpisodes,
      qualities: qualities ?? this.qualities,
      episodes: episodes ?? this.episodes,
    );
  }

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
    this.sourceId = 'local',
    this.location,
    this.folder,
    this.duration = Duration.zero,
    this.width,
    this.height,
    this.coverUrl,
    this.description,
    this.totalEpisodes,
    this.episodeIndex = 0,
    this.position = Duration.zero,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String sourceId;
  final String sourceLabel;

  /// 本地位置；在线来源为空。
  final DownloadLocation? location;
  final String? folder;
  final Duration duration;
  final int? width;
  final int? height;
  final String? coverUrl;
  final String? description;
  final int? totalEpisodes;

  /// 从 0 开始的集下标；本地视频固定 0。
  final int episodeIndex;
  final Duration position;
  final DateTime updatedAt;

  bool get isRemote => sourceId != 'local';

  VideoCollectionEntry copyWith({
    Duration? position,
    int? episodeIndex,
    DateTime? updatedAt,
  }) {
    return VideoCollectionEntry(
      id: id,
      title: title,
      sourceId: sourceId,
      sourceLabel: sourceLabel,
      location: location,
      folder: folder,
      duration: duration,
      width: width,
      height: height,
      coverUrl: coverUrl,
      description: description,
      totalEpisodes: totalEpisodes,
      episodeIndex: episodeIndex ?? this.episodeIndex,
      position: position ?? this.position,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  VideoSeries toSeries() {
    final local = location;
    return VideoSeries(
      id: id,
      title: title,
      sourceId: sourceId,
      sourceLabel: sourceLabel,
      folder: folder,
      duration: duration,
      width: width,
      height: height,
      coverUrl: coverUrl,
      description: description,
      totalEpisodes: totalEpisodes,
      episodes: local == null
          ? const []
          : [
              VideoEpisodeInfo(
                index: episodeIndex,
                title: title,
                location: local,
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
      sourceId: series.sourceId,
      sourceLabel: series.sourceLabel,
      location: series.location,
      folder: series.folder,
      duration: series.duration,
      width: series.width,
      height: series.height,
      coverUrl: series.coverUrl,
      description: series.description,
      totalEpisodes: series.totalEpisodes,
      episodeIndex: episodeIndex,
      position: position,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'sourceId': sourceId,
    'source': sourceLabel,
    if (location != null) 'kind': location!.kind.name,
    if (location != null) 'value': location!.value,
    if (folder != null) 'folder': folder,
    'durationMs': duration.inMilliseconds,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (coverUrl != null) 'coverUrl': coverUrl,
    if (description != null) 'description': description,
    if (totalEpisodes != null) 'totalEpisodes': totalEpisodes,
    'episode': episodeIndex,
    'positionMs': position.inMilliseconds,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  static VideoCollectionEntry? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final value = '${raw['value'] ?? ''}'.trim();
    final sourceId = '${raw['sourceId'] ?? 'local'}'.trim();
    if (id.isEmpty || (value.isEmpty && sourceId == 'local')) return null;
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
    final total = raw['totalEpisodes'];
    final cover = raw['coverUrl'];
    final description = raw['description'];
    return VideoCollectionEntry(
      id: id,
      title: '${raw['title'] ?? ''}'.trim().isEmpty
          ? '未命名视频'
          : '${raw['title']}'.trim(),
      sourceId: sourceId.isEmpty ? 'local' : sourceId,
      sourceLabel: '${raw['source'] ?? ''}'.trim().isEmpty
          ? '本地视频'
          : '${raw['source']}'.trim(),
      location: value.isEmpty
          ? null
          : DownloadLocation(kind: kind, value: value),
      folder: folder is String && folder.trim().isNotEmpty ? folder : null,
      duration: Duration(
        milliseconds: durationMs is num ? durationMs.toInt() : 0,
      ),
      width: width is num ? width.toInt() : null,
      height: height is num ? height.toInt() : null,
      coverUrl: cover is String && cover.trim().isNotEmpty ? cover : null,
      description: description is String && description.trim().isNotEmpty
          ? description
          : null,
      totalEpisodes: total is num ? total.toInt() : null,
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

/// 双击手势动作：左 / 中 / 右三个区域分别可配置。
enum VideoDoubleTapAction { none, seekBackward, togglePlay, seekForward }

extension VideoDoubleTapActionLabel on VideoDoubleTapAction {
  String get label => switch (this) {
    VideoDoubleTapAction.none => '无动作',
    VideoDoubleTapAction.seekBackward => '快退',
    VideoDoubleTapAction.togglePlay => '播放/暂停',
    VideoDoubleTapAction.seekForward => '快进',
  };
}

/// 播放器手势设置：双击区域动作与秒数、长按无级变速。
class VideoGestureSettings {
  const VideoGestureSettings({
    this.leftAction = VideoDoubleTapAction.seekBackward,
    this.centerAction = VideoDoubleTapAction.togglePlay,
    this.rightAction = VideoDoubleTapAction.seekForward,
    this.seekSeconds = 10,
    this.longPressVariableSpeed = true,
    this.longPressMinSpeed = 0.2,
    this.longPressMaxSpeed = 4.0,
  });

  static const List<int> seekSecondOptions = [5, 10, 15, 30];

  final VideoDoubleTapAction leftAction;
  final VideoDoubleTapAction centerAction;
  final VideoDoubleTapAction rightAction;
  final int seekSeconds;
  final bool longPressVariableSpeed;
  final double longPressMinSpeed;
  final double longPressMaxSpeed;

  VideoGestureSettings copyWith({
    VideoDoubleTapAction? leftAction,
    VideoDoubleTapAction? centerAction,
    VideoDoubleTapAction? rightAction,
    int? seekSeconds,
    bool? longPressVariableSpeed,
    double? longPressMinSpeed,
    double? longPressMaxSpeed,
  }) {
    final nextMin = (longPressMinSpeed ?? this.longPressMinSpeed)
        .clamp(0.2, 2.0)
        .toDouble();
    final nextMax = (longPressMaxSpeed ?? this.longPressMaxSpeed)
        .clamp(1.0, 4.0)
        .toDouble();
    return VideoGestureSettings(
      leftAction: leftAction ?? this.leftAction,
      centerAction: centerAction ?? this.centerAction,
      rightAction: rightAction ?? this.rightAction,
      seekSeconds: (seekSeconds ?? this.seekSeconds).clamp(1, 60),
      longPressVariableSpeed:
          longPressVariableSpeed ?? this.longPressVariableSpeed,
      longPressMinSpeed: nextMin,
      longPressMaxSpeed: nextMax < nextMin ? nextMin : nextMax,
    );
  }

  Map<String, Object?> toJson() => {
    'leftAction': leftAction.name,
    'centerAction': centerAction.name,
    'rightAction': rightAction.name,
    'seekSeconds': seekSeconds,
    'longPressVariableSpeed': longPressVariableSpeed,
    'longPressMinSpeed': longPressMinSpeed,
    'longPressMaxSpeed': longPressMaxSpeed,
  };

  static VideoDoubleTapAction _action(
    Object? raw,
    VideoDoubleTapAction fallback,
  ) {
    for (final value in VideoDoubleTapAction.values) {
      if (value.name == raw) return value;
    }
    return fallback;
  }

  static VideoGestureSettings fromJson(Object? raw) {
    if (raw is! Map) return const VideoGestureSettings();
    const defaults = VideoGestureSettings();
    final seconds = raw['seekSeconds'];
    final min = raw['longPressMinSpeed'];
    final max = raw['longPressMaxSpeed'];
    return VideoGestureSettings.fromValidated(
      leftAction: _action(raw['leftAction'], defaults.leftAction),
      centerAction: _action(raw['centerAction'], defaults.centerAction),
      rightAction: _action(raw['rightAction'], defaults.rightAction),
      seekSeconds: seconds is num ? seconds.toInt() : defaults.seekSeconds,
      longPressVariableSpeed: raw['longPressVariableSpeed'] is bool
          ? raw['longPressVariableSpeed'] as bool
          : defaults.longPressVariableSpeed,
      longPressMinSpeed: min is num
          ? min.toDouble()
          : defaults.longPressMinSpeed,
      longPressMaxSpeed: max is num
          ? max.toDouble()
          : defaults.longPressMaxSpeed,
    );
  }

  static VideoGestureSettings fromValidated({
    VideoDoubleTapAction leftAction = VideoDoubleTapAction.seekBackward,
    VideoDoubleTapAction centerAction = VideoDoubleTapAction.togglePlay,
    VideoDoubleTapAction rightAction = VideoDoubleTapAction.seekForward,
    int seekSeconds = 10,
    bool longPressVariableSpeed = true,
    double longPressMinSpeed = 0.2,
    double longPressMaxSpeed = 4.0,
  }) {
    return const VideoGestureSettings().copyWith(
      leftAction: leftAction,
      centerAction: centerAction,
      rightAction: rightAction,
      seekSeconds: seekSeconds,
      longPressVariableSpeed: longPressVariableSpeed,
      longPressMinSpeed: longPressMinSpeed,
      longPressMaxSpeed: longPressMaxSpeed,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoGestureSettings &&
      other.leftAction == leftAction &&
      other.centerAction == centerAction &&
      other.rightAction == rightAction &&
      other.seekSeconds == seekSeconds &&
      other.longPressVariableSpeed == longPressVariableSpeed &&
      other.longPressMinSpeed == longPressMinSpeed &&
      other.longPressMaxSpeed == longPressMaxSpeed;

  @override
  int get hashCode => Object.hash(
    leftAction,
    centerAction,
    rightAction,
    seekSeconds,
    longPressVariableSpeed,
    longPressMinSpeed,
    longPressMaxSpeed,
  );
}

/// 播放器 HUD 四槽：右上 / 右下快捷区、更多菜单与隐藏。
enum VideoHudSlot { topRight, bottomRight, menu, hidden }

extension VideoHudSlotLabel on VideoHudSlot {
  String get label => switch (this) {
    VideoHudSlot.topRight => '右上',
    VideoHudSlot.bottomRight => '右下',
    VideoHudSlot.menu => '更多菜单',
    VideoHudSlot.hidden => '隐藏',
  };
}

/// 可编排的播放器工具控件池（返回 / 播放 / 菜单等核心键固定，不在此列）。
enum VideoHudControl {
  speed,
  quality,
  audioTrack,
  subtitles,
  fit,
  filter,
  equalizer,
  decoder,
  clear,
  sleep,
  lock,
  mute,
  mirror,
  zoomReset,
  ambient,
  addBookmark,
  bookmarks,
  brightness,
  volume,
  pip,
  playbackMode,
  abLoop,
  chapters,
  screenshot,
  backgroundPlayback,
  subtitleStyle,
  onlineSubtitles,
  info,
  landscape,
  hudLayout,
  gestureSettings,
  settingsBackup,
}

extension VideoHudControlLabel on VideoHudControl {
  String get label => switch (this) {
    VideoHudControl.speed => '倍速',
    VideoHudControl.quality => '清晰度',
    VideoHudControl.audioTrack => '音轨',
    VideoHudControl.subtitles => '字幕',
    VideoHudControl.fit => '画面比例',
    VideoHudControl.filter => '画面滤镜',
    VideoHudControl.equalizer => '均衡器',
    VideoHudControl.decoder => '解码器',
    VideoHudControl.clear => '清屏播放',
    VideoHudControl.sleep => '定时关闭',
    VideoHudControl.lock => '屏幕锁定',
    VideoHudControl.mute => '静音',
    VideoHudControl.mirror => '镜像画面',
    VideoHudControl.zoomReset => '缩放复位',
    VideoHudControl.ambient => '氛围模式',
    VideoHudControl.addBookmark => '添加标记',
    VideoHudControl.bookmarks => '播放标记',
    VideoHudControl.brightness => '亮度',
    VideoHudControl.volume => '音量',
    VideoHudControl.pip => '画中画',
    VideoHudControl.playbackMode => '播放模式',
    VideoHudControl.abLoop => 'A-B 循环',
    VideoHudControl.chapters => '章节',
    VideoHudControl.screenshot => '截图',
    VideoHudControl.backgroundPlayback => '后台播放',
    VideoHudControl.subtitleStyle => '字幕样式',
    VideoHudControl.onlineSubtitles => '在线字幕',
    VideoHudControl.info => '文件信息',
    VideoHudControl.landscape => '横屏全屏',
    VideoHudControl.hudLayout => 'HUD 编排',
    VideoHudControl.gestureSettings => '手势设置',
    VideoHudControl.settingsBackup => '设置备份',
  };
}

/// 「更多」工具面板的分类页签；顺序即页签展示顺序。
enum VideoMoreTab { play, picture, subtitles, tools }

extension VideoMoreTabLabel on VideoMoreTab {
  String get label => switch (this) {
    VideoMoreTab.play => '播放',
    VideoMoreTab.picture => '画面',
    VideoMoreTab.subtitles => '字幕',
    VideoMoreTab.tools => '工具',
  };
}

/// 固定分组：每个控件只属于一个页签；页签内仍按 `hud.menu` 顺序排列。
VideoMoreTab videoMoreTabForControl(VideoHudControl control) =>
    switch (control) {
      VideoHudControl.speed ||
      VideoHudControl.quality ||
      VideoHudControl.audioTrack ||
      VideoHudControl.decoder ||
      VideoHudControl.playbackMode ||
      VideoHudControl.abLoop ||
      VideoHudControl.sleep ||
      VideoHudControl.backgroundPlayback => VideoMoreTab.play,
      VideoHudControl.fit ||
      VideoHudControl.filter ||
      VideoHudControl.equalizer ||
      VideoHudControl.brightness ||
      VideoHudControl.volume ||
      VideoHudControl.mirror ||
      VideoHudControl.zoomReset ||
      VideoHudControl.ambient ||
      VideoHudControl.clear ||
      VideoHudControl.landscape => VideoMoreTab.picture,
      VideoHudControl.subtitles ||
      VideoHudControl.subtitleStyle ||
      VideoHudControl.onlineSubtitles => VideoMoreTab.subtitles,
      VideoHudControl.lock ||
      VideoHudControl.mute ||
      VideoHudControl.pip ||
      VideoHudControl.addBookmark ||
      VideoHudControl.bookmarks ||
      VideoHudControl.chapters ||
      VideoHudControl.screenshot ||
      VideoHudControl.info ||
      VideoHudControl.hudLayout ||
      VideoHudControl.gestureSettings ||
      VideoHudControl.settingsBackup => VideoMoreTab.tools,
    };

bool _sameControlList(List<VideoHudControl> a, List<VideoHudControl> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// HUD 控件四槽编排；未知控件读取时丢弃，缺失的新控件自动补进更多菜单。
class VideoHudArrangement {
  const VideoHudArrangement({
    this.topRight = const <VideoHudControl>[],
    this.bottomRight = const <VideoHudControl>[],
    this.menu = defaultMenu,
    this.hidden = const <VideoHudControl>[],
  });

  static const List<VideoHudControl> defaultMenu = [
    VideoHudControl.speed,
    VideoHudControl.quality,
    VideoHudControl.audioTrack,
    VideoHudControl.subtitles,
    VideoHudControl.fit,
    VideoHudControl.filter,
    VideoHudControl.equalizer,
    VideoHudControl.decoder,
    VideoHudControl.clear,
    VideoHudControl.sleep,
    VideoHudControl.lock,
    VideoHudControl.mute,
    VideoHudControl.mirror,
    VideoHudControl.zoomReset,
    VideoHudControl.ambient,
    VideoHudControl.addBookmark,
    VideoHudControl.bookmarks,
    VideoHudControl.brightness,
    VideoHudControl.volume,
    VideoHudControl.pip,
    VideoHudControl.playbackMode,
    VideoHudControl.abLoop,
    VideoHudControl.chapters,
    VideoHudControl.screenshot,
    VideoHudControl.backgroundPlayback,
    VideoHudControl.subtitleStyle,
    VideoHudControl.onlineSubtitles,
    VideoHudControl.info,
    VideoHudControl.landscape,
    VideoHudControl.hudLayout,
    VideoHudControl.gestureSettings,
    VideoHudControl.settingsBackup,
  ];

  static const VideoHudArrangement defaults = VideoHudArrangement();

  final List<VideoHudControl> topRight;
  final List<VideoHudControl> bottomRight;
  final List<VideoHudControl> menu;
  final List<VideoHudControl> hidden;

  List<VideoHudControl> controlsFor(VideoHudSlot slot) => switch (slot) {
    VideoHudSlot.topRight => topRight,
    VideoHudSlot.bottomRight => bottomRight,
    VideoHudSlot.menu => menu,
    VideoHudSlot.hidden => hidden,
  };

  VideoHudSlot slotOf(VideoHudControl control) {
    for (final slot in VideoHudSlot.values) {
      if (controlsFor(slot).contains(control)) return slot;
    }
    return VideoHudSlot.menu;
  }

  VideoHudArrangement _withSlot(
    VideoHudSlot slot,
    List<VideoHudControl> items,
  ) {
    return VideoHudArrangement(
      topRight: slot == VideoHudSlot.topRight ? items : topRight,
      bottomRight: slot == VideoHudSlot.bottomRight ? items : bottomRight,
      menu: slot == VideoHudSlot.menu ? items : menu,
      hidden: slot == VideoHudSlot.hidden ? items : hidden,
    );
  }

  VideoHudArrangement moveTo(VideoHudControl control, VideoHudSlot slot) {
    if (slotOf(control) == slot) return this;
    List<VideoHudControl> without(List<VideoHudControl> source) => [
      for (final item in source)
        if (item != control) item,
    ];
    var next = VideoHudArrangement(
      topRight: without(topRight),
      bottomRight: without(bottomRight),
      menu: without(menu),
      hidden: without(hidden),
    );
    next = next._withSlot(slot, [...next.controlsFor(slot), control]);
    return next;
  }

  VideoHudArrangement reorder(
    VideoHudSlot slot,
    VideoHudControl control,
    int delta,
  ) {
    final items = List<VideoHudControl>.of(controlsFor(slot));
    final index = items.indexOf(control);
    if (index < 0) return this;
    final target = index + delta;
    if (target < 0 || target >= items.length) return this;
    final moved = items.removeAt(index);
    items.insert(target, moved);
    return _withSlot(slot, items);
  }

  Map<String, Object?> toJson() => {
    'topRight': [for (final control in topRight) control.name],
    'bottomRight': [for (final control in bottomRight) control.name],
    'menu': [for (final control in menu) control.name],
    'hidden': [for (final control in hidden) control.name],
  };

  static VideoHudControl? _parseControl(Object? raw) {
    if (raw is! String) return null;
    for (final control in VideoHudControl.values) {
      if (control.name == raw) return control;
    }
    return null;
  }

  static VideoHudArrangement fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    final seen = <VideoHudControl>{};
    List<VideoHudControl> read(String key) {
      final result = <VideoHudControl>[];
      final source = raw[key];
      if (source is List) {
        for (final item in source) {
          final control = _parseControl(item);
          if (control == null || !seen.add(control)) continue;
          result.add(control);
        }
      }
      return result;
    }

    final topRight = read('topRight');
    final bottomRight = read('bottomRight');
    final menu = read('menu');
    final hidden = read('hidden');
    final missing = [
      for (final control in VideoHudControl.values)
        if (!seen.contains(control)) control,
    ];
    return VideoHudArrangement(
      topRight: topRight,
      bottomRight: bottomRight,
      menu: [...menu, ...missing],
      hidden: hidden,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoHudArrangement &&
      _sameControlList(other.topRight, topRight) &&
      _sameControlList(other.bottomRight, bottomRight) &&
      _sameControlList(other.menu, menu) &&
      _sameControlList(other.hidden, hidden);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(topRight),
    Object.hashAll(bottomRight),
    Object.hashAll(menu),
    Object.hashAll(hidden),
  );
}

/// 播放模式：顺序 / 列表循环 / 单集循环 / 随机。
enum VideoPlaybackMode { sequence, listLoop, singleLoop, shuffle }

extension VideoPlaybackModeLabel on VideoPlaybackMode {
  String get label => switch (this) {
    VideoPlaybackMode.sequence => '顺序播放',
    VideoPlaybackMode.listLoop => '列表循环',
    VideoPlaybackMode.singleLoop => '单集循环',
    VideoPlaybackMode.shuffle => '随机播放',
  };
}

/// 字幕颜色选项（实际颜色由播放器主题 token 提供）。
enum VideoSubtitleColor { white, yellow, cyan, green, pink }

extension VideoSubtitleColorLabel on VideoSubtitleColor {
  String get label => switch (this) {
    VideoSubtitleColor.white => '白色',
    VideoSubtitleColor.yellow => '黄色',
    VideoSubtitleColor.cyan => '青色',
    VideoSubtitleColor.green => '绿色',
    VideoSubtitleColor.pink => '粉色',
  };
}

/// 外挂字幕编码；自动模式按 BOM / UTF-8 / 本地代码页探测。
enum VideoSubtitleEncoding {
  auto,
  utf8,
  utf16Le,
  utf16Be,
  gb18030,
  big5,
  latin1,
}

extension VideoSubtitleEncodingLabel on VideoSubtitleEncoding {
  String get label => switch (this) {
    VideoSubtitleEncoding.auto => '自动',
    VideoSubtitleEncoding.utf8 => 'UTF-8',
    VideoSubtitleEncoding.utf16Le => 'UTF-16LE',
    VideoSubtitleEncoding.utf16Be => 'UTF-16BE',
    VideoSubtitleEncoding.gb18030 => 'GB18030',
    VideoSubtitleEncoding.big5 => 'Big5',
    VideoSubtitleEncoding.latin1 => 'Latin-1',
  };
}

/// 字幕外观与时间轴校准偏好；默认值保持原有字幕样式不变。
class VideoSubtitleStyleSettings {
  const VideoSubtitleStyleSettings({
    this.color = VideoSubtitleColor.white,
    this.outlineWidth = 0,
    this.shadowOpacity = 0,
    this.bottomOffset = 0,
    this.scale = 1,
    this.bold = false,
    this.fontFamily = '',
    this.delayMs = 0,
    this.speed = 1,
    this.encoding = VideoSubtitleEncoding.auto,
  });

  final VideoSubtitleColor color;
  final double outlineWidth;
  final double shadowOpacity;
  final double bottomOffset;
  final double scale;
  final bool bold;
  final String fontFamily;
  final int delayMs;
  final double speed;
  final VideoSubtitleEncoding encoding;

  VideoSubtitleStyleSettings copyWith({
    VideoSubtitleColor? color,
    double? outlineWidth,
    double? shadowOpacity,
    double? bottomOffset,
    double? scale,
    bool? bold,
    String? fontFamily,
    int? delayMs,
    double? speed,
    VideoSubtitleEncoding? encoding,
  }) {
    return VideoSubtitleStyleSettings(
      color: color ?? this.color,
      outlineWidth: (outlineWidth ?? this.outlineWidth)
          .clamp(0.0, 4.0)
          .toDouble(),
      shadowOpacity: (shadowOpacity ?? this.shadowOpacity)
          .clamp(0.0, 1.0)
          .toDouble(),
      bottomOffset: (bottomOffset ?? this.bottomOffset)
          .clamp(0.0, 120.0)
          .toDouble(),
      scale: (scale ?? this.scale).clamp(0.75, 1.5).toDouble(),
      bold: bold ?? this.bold,
      fontFamily: (fontFamily ?? this.fontFamily).trim(),
      delayMs: (delayMs ?? this.delayMs).clamp(-5000, 5000),
      speed: (speed ?? this.speed).clamp(0.5, 1.5).toDouble(),
      encoding: encoding ?? this.encoding,
    );
  }

  Map<String, Object?> toJson() => {
    'color': color.name,
    'outlineWidth': outlineWidth,
    'shadowOpacity': shadowOpacity,
    'bottomOffset': bottomOffset,
    'scale': scale,
    'bold': bold,
    'fontFamily': fontFamily,
    'delayMs': delayMs,
    'speed': speed,
    'encoding': encoding.name,
  };

  static VideoSubtitleStyleSettings fromJson(Object? raw) {
    if (raw is! Map) return const VideoSubtitleStyleSettings();
    double read(String key, double fallback) {
      final value = raw[key];
      return value is num && value.isFinite ? value.toDouble() : fallback;
    }

    final color = VideoSubtitleColor.values.firstWhere(
      (value) => value.name == raw['color'],
      orElse: () => VideoSubtitleColor.white,
    );
    final encoding = VideoSubtitleEncoding.values.firstWhere(
      (value) => value.name == raw['encoding'],
      orElse: () => VideoSubtitleEncoding.auto,
    );
    final delay = raw['delayMs'];
    final font = raw['fontFamily'];
    return const VideoSubtitleStyleSettings().copyWith(
      color: color,
      outlineWidth: read('outlineWidth', 0),
      shadowOpacity: read('shadowOpacity', 0),
      bottomOffset: read('bottomOffset', 0),
      scale: read('scale', 1),
      bold: raw['bold'] == true,
      fontFamily: font is String ? font : '',
      delayMs: delay is num ? delay.toInt() : 0,
      speed: read('speed', 1),
      encoding: encoding,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoSubtitleStyleSettings &&
      other.color == color &&
      other.outlineWidth == outlineWidth &&
      other.shadowOpacity == shadowOpacity &&
      other.bottomOffset == bottomOffset &&
      other.scale == scale &&
      other.bold == bold &&
      other.fontFamily == fontFamily &&
      other.delayMs == delayMs &&
      other.speed == speed &&
      other.encoding == encoding;

  @override
  int get hashCode => Object.hash(
    color,
    outlineWidth,
    shadowOpacity,
    bottomOffset,
    scale,
    bold,
    fontFamily,
    delayMs,
    speed,
    encoding,
  );
}

/// 在线字幕偏好；不含任何密钥 / Token（它们存凭据保险库）。
class VideoOnlineSubtitleSettings {
  const VideoOnlineSubtitleSettings({
    this.preferredLanguage = 'zh',
    this.openSubtitlesEnabled = true,
    this.customSourceName = '',
    this.customSourceUrl = '',
  });

  final String preferredLanguage;
  final bool openSubtitlesEnabled;
  final String customSourceName;
  final String customSourceUrl;

  bool get hasCustomSource => customSourceUrl.isNotEmpty;

  VideoOnlineSubtitleSettings copyWith({
    String? preferredLanguage,
    bool? openSubtitlesEnabled,
    String? customSourceName,
    String? customSourceUrl,
  }) {
    final url = (customSourceUrl ?? this.customSourceUrl).trim();
    return VideoOnlineSubtitleSettings(
      preferredLanguage: (preferredLanguage ?? this.preferredLanguage).trim(),
      openSubtitlesEnabled: openSubtitlesEnabled ?? this.openSubtitlesEnabled,
      customSourceName: (customSourceName ?? this.customSourceName).trim(),
      customSourceUrl: url.startsWith('https://') ? url : '',
    );
  }

  Map<String, Object?> toJson() => {
    'preferredLanguage': preferredLanguage,
    'openSubtitlesEnabled': openSubtitlesEnabled,
    'customSourceName': customSourceName,
    'customSourceUrl': customSourceUrl,
  };

  static VideoOnlineSubtitleSettings fromJson(Object? raw) {
    if (raw is! Map) return const VideoOnlineSubtitleSettings();
    final language = '${raw['preferredLanguage'] ?? 'zh'}'.trim();
    final name = '${raw['customSourceName'] ?? ''}'.trim();
    final url = '${raw['customSourceUrl'] ?? ''}'.trim();
    return VideoOnlineSubtitleSettings(
      preferredLanguage: language.isEmpty ? 'zh' : language,
      openSubtitlesEnabled: raw['openSubtitlesEnabled'] != false,
      customSourceName: name,
      customSourceUrl: url.startsWith('https://') ? url : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoOnlineSubtitleSettings &&
      other.preferredLanguage == preferredLanguage &&
      other.openSubtitlesEnabled == openSubtitlesEnabled &&
      other.customSourceName == customSourceName &&
      other.customSourceUrl == customSourceUrl;

  @override
  int get hashCode => Object.hash(
    preferredLanguage,
    openSubtitlesEnabled,
    customSourceName,
    customSourceUrl,
  );
}

/// 自定义滤镜预设。
class VideoFilterPreset {
  const VideoFilterPreset({
    required this.id,
    required this.label,
    required this.settings,
  });

  final String id;
  final String label;
  final VideoFilterSettings settings;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'settings': settings.toJson(),
  };

  static VideoFilterPreset? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final label = '${raw['label'] ?? ''}'.trim();
    if (id.isEmpty || label.isEmpty) return null;
    return VideoFilterPreset(
      id: id,
      label: label,
      settings: VideoFilterSettings.fromJson(raw['settings']),
    );
  }
}

/// 自定义均衡器预设（五段）。
class VideoEqualizerPreset {
  const VideoEqualizerPreset({
    required this.id,
    required this.label,
    required this.bands,
  });

  final String id;
  final String label;
  final List<double> bands;

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'bands': List<double>.of(bands),
  };

  static VideoEqualizerPreset? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final label = '${raw['label'] ?? ''}'.trim();
    if (id.isEmpty || label.isEmpty) return null;
    final rawBands = raw['bands'];
    final bands = rawBands is List
        ? VideoEqualizerSettings.normalizeBands(rawBands.whereType<num>())
        : const <double>[0, 0, 0, 0, 0];
    return VideoEqualizerPreset(id: id, label: label, bands: bands);
  }
}

const List<VideoFilterPreset> builtInVideoFilterPresets = [
  VideoFilterPreset(
    id: 'original',
    label: '原画',
    settings: VideoFilterSettings.neutral,
  ),
  VideoFilterPreset(
    id: 'bright',
    label: '明亮',
    settings: VideoFilterSettings(
      brightness: 0.12,
      contrast: 0.05,
      saturation: 0.08,
    ),
  ),
  VideoFilterPreset(
    id: 'soft',
    label: '柔和',
    settings: VideoFilterSettings(
      brightness: -0.05,
      contrast: -0.12,
      saturation: -0.15,
    ),
  ),
  VideoFilterPreset(
    id: 'vivid',
    label: '鲜艳',
    settings: VideoFilterSettings(
      brightness: 0.02,
      contrast: 0.10,
      saturation: 0.35,
    ),
  ),
  VideoFilterPreset(
    id: 'film',
    label: '胶片',
    settings: VideoFilterSettings(
      brightness: -0.03,
      contrast: 0.15,
      saturation: -0.1,
      gamma: 0.12,
    ),
  ),
  VideoFilterPreset(
    id: 'mono',
    label: '黑白',
    settings: VideoFilterSettings(saturation: -1, contrast: 0.12),
  ),
  VideoFilterPreset(
    id: 'night',
    label: '夜景',
    settings: VideoFilterSettings(brightness: 0.08, contrast: 0.12, gamma: 0.2),
  ),
  VideoFilterPreset(
    id: 'sharp',
    label: '清晰锐化',
    settings: VideoFilterSettings(sharpen: 0.5, contrast: 0.06),
  ),
];

const List<VideoEqualizerPreset> builtInVideoEqualizerPresets = [
  VideoEqualizerPreset(id: 'flat', label: '标准', bands: [0, 0, 0, 0, 0]),
  VideoEqualizerPreset(
    id: 'pop',
    label: '流行',
    bands: [0.15, 0.2, 0.05, 0.15, 0.25],
  ),
  VideoEqualizerPreset(
    id: 'rock',
    label: '摇滚',
    bands: [0.35, 0.15, -0.1, 0.2, 0.3],
  ),
  VideoEqualizerPreset(
    id: 'jazz',
    label: '爵士',
    bands: [0.2, 0.1, 0.05, 0.15, 0.2],
  ),
  VideoEqualizerPreset(
    id: 'vocal',
    label: '人声',
    bands: [-0.15, 0.0, 0.35, 0.25, 0.05],
  ),
  VideoEqualizerPreset(
    id: 'bass',
    label: '重低音',
    bands: [0.5, 0.35, 0.1, 0, -0.05],
  ),
];

/// 播放器与视频 tab 的用户偏好。
class VideoPrefs {
  /// v3：加入手势、HUD 四槽、播放模式、后台播放、字幕样式与在线字幕设置、自定义预设。
  static const int currentVersion = 3;

  const VideoPrefs({
    this.sourceId = 'local',
    this.speed = 1,
    this.fit = VideoFitMode.cover,
    this.sleepTimerMinutes = 0,
    this.muted = false,
    this.mirror = false,
    this.ambientMode = false,
    this.subtitleSize = VideoSubtitleSize.medium,
    this.subtitleStyle = VideoSubtitleStyle.outline,
    this.subtitleOptions = const VideoSubtitleStyleSettings(),
    this.videoFilter = VideoFilterSettings.neutral,
    this.equalizer = const VideoEqualizerSettings(),
    this.decoderPreference = VideoDecoderPreference.auto,
    this.gesture = const VideoGestureSettings(),
    this.hud = VideoHudArrangement.defaults,
    this.playbackMode = VideoPlaybackMode.sequence,
    this.backgroundPlayback = false,
    this.customFilterPresets = const <VideoFilterPreset>[],
    this.customEqualizerPresets = const <VideoEqualizerPreset>[],
    this.onlineSubtitles = const VideoOnlineSubtitleSettings(),
    this.moreToolsTab = VideoMoreTab.play,
    this.videoCacheLimitMb = defaultRemoteVideoCacheLimitMb,
  });

  final String sourceId;
  final double speed;
  final VideoFitMode fit;

  /// 定时关闭分钟数；0 表示关闭。
  final int sleepTimerMinutes;

  /// 播放器级静音开关（不改动系统媒体音量）。
  final bool muted;

  /// 水平镜像画面。
  final bool mirror;

  /// 氛围模式：画面背景叠加模糊封面与取色渐变。
  final bool ambientMode;

  /// 字幕字号与样式（只影响 Flutter 字幕浮层渲染）。
  final VideoSubtitleSize subtitleSize;
  final VideoSubtitleStyle subtitleStyle;
  final VideoSubtitleStyleSettings subtitleOptions;

  /// 画面滤镜 / 均衡器 / 解码器偏好。
  final VideoFilterSettings videoFilter;
  final VideoEqualizerSettings equalizer;
  final VideoDecoderPreference decoderPreference;

  /// 手势与 HUD 编排。
  final VideoGestureSettings gesture;
  final VideoHudArrangement hud;

  /// 播放模式 / 后台播放 / 自定义预设 / 在线字幕偏好。
  final VideoPlaybackMode playbackMode;
  final bool backgroundPlayback;
  final List<VideoFilterPreset> customFilterPresets;
  final List<VideoEqualizerPreset> customEqualizerPresets;
  final VideoOnlineSubtitleSettings onlineSubtitles;

  /// 「更多」工具面板上次停留的分类页签。
  final VideoMoreTab moreToolsTab;

  /// 在线视频磁盘缓存上限（MB）；默认 3 GB（3072 MB），0 表示关闭。
  final int videoCacheLimitMb;

  VideoPrefs copyWith({
    String? sourceId,
    double? speed,
    VideoFitMode? fit,
    int? sleepTimerMinutes,
    bool? muted,
    bool? mirror,
    bool? ambientMode,
    VideoSubtitleSize? subtitleSize,
    VideoSubtitleStyle? subtitleStyle,
    VideoSubtitleStyleSettings? subtitleOptions,
    VideoFilterSettings? videoFilter,
    VideoEqualizerSettings? equalizer,
    VideoDecoderPreference? decoderPreference,
    VideoGestureSettings? gesture,
    VideoHudArrangement? hud,
    VideoPlaybackMode? playbackMode,
    bool? backgroundPlayback,
    List<VideoFilterPreset>? customFilterPresets,
    List<VideoEqualizerPreset>? customEqualizerPresets,
    VideoOnlineSubtitleSettings? onlineSubtitles,
    VideoMoreTab? moreToolsTab,
    int? videoCacheLimitMb,
  }) {
    return VideoPrefs(
      sourceId: sourceId ?? this.sourceId,
      speed: speed ?? this.speed,
      fit: fit ?? this.fit,
      sleepTimerMinutes: sleepTimerMinutes ?? this.sleepTimerMinutes,
      muted: muted ?? this.muted,
      mirror: mirror ?? this.mirror,
      ambientMode: ambientMode ?? this.ambientMode,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleStyle: subtitleStyle ?? this.subtitleStyle,
      subtitleOptions: subtitleOptions ?? this.subtitleOptions,
      videoFilter: videoFilter ?? this.videoFilter,
      equalizer: equalizer ?? this.equalizer,
      decoderPreference: decoderPreference ?? this.decoderPreference,
      gesture: gesture ?? this.gesture,
      hud: hud ?? this.hud,
      playbackMode: playbackMode ?? this.playbackMode,
      backgroundPlayback: backgroundPlayback ?? this.backgroundPlayback,
      customFilterPresets: customFilterPresets ?? this.customFilterPresets,
      customEqualizerPresets:
          customEqualizerPresets ?? this.customEqualizerPresets,
      onlineSubtitles: onlineSubtitles ?? this.onlineSubtitles,
      moreToolsTab: moreToolsTab ?? this.moreToolsTab,
      videoCacheLimitMb: videoCacheLimitMb ?? this.videoCacheLimitMb,
    );
  }

  Map<String, Object?> toJson() => {
    'version': currentVersion,
    'sourceId': sourceId,
    'speed': speed,
    'fit': fit.name,
    'sleepTimerMinutes': sleepTimerMinutes,
    'muted': muted,
    'mirror': mirror,
    'ambientMode': ambientMode,
    'subtitleSize': subtitleSize.name,
    'subtitleStyle': subtitleStyle.name,
    'subtitleOptions': subtitleOptions.toJson(),
    'videoFilter': videoFilter.toJson(),
    'equalizer': equalizer.toJson(),
    'decoderPreference': decoderPreference.name,
    'gesture': gesture.toJson(),
    'hud': hud.toJson(),
    'playbackMode': playbackMode.name,
    'backgroundPlayback': backgroundPlayback,
    'customFilterPresets': [
      for (final preset in customFilterPresets) preset.toJson(),
    ],
    'customEqualizerPresets': [
      for (final preset in customEqualizerPresets) preset.toJson(),
    ],
    'onlineSubtitles': onlineSubtitles.toJson(),
    'moreToolsTab': moreToolsTab.name,
    'videoCacheLimitMb': videoCacheLimitMb,
  };

  /// 旧版存过 `surface: home`，视频 tab 现在永远从推荐流进入，
  /// 首页是推荐流上的二级页；旧字段直接忽略。
  /// 旧版（v1）的默认画面比例是「适应」，统一迁移为「铺满」；
  /// v2 及以后用户手动选「适应」会原样保留。
  static VideoPrefs fromJson(Object? raw) {
    if (raw is! Map) return const VideoPrefs();
    final version = raw['version'];
    var fit = VideoFitMode.values.firstWhere(
      (value) => value.name == raw['fit'],
      orElse: () => VideoFitMode.cover,
    );
    if ((version is! num || version < 2) && fit == VideoFitMode.contain) {
      fit = VideoFitMode.cover;
    }
    final speed = raw['speed'];
    final timer = raw['sleepTimerMinutes'];
    final sourceId = '${raw['sourceId'] ?? 'local'}'.trim();
    final subtitleSize = VideoSubtitleSize.values.firstWhere(
      (value) => value.name == raw['subtitleSize'],
      orElse: () => VideoSubtitleSize.medium,
    );
    final subtitleStyle = VideoSubtitleStyle.values.firstWhere(
      (value) => value.name == raw['subtitleStyle'],
      orElse: () => VideoSubtitleStyle.outline,
    );
    final decoderPreference = VideoDecoderPreference.values.firstWhere(
      (value) => value.name == raw['decoderPreference'],
      orElse: () => VideoDecoderPreference.auto,
    );
    final playbackMode = VideoPlaybackMode.values.firstWhere(
      (value) => value.name == raw['playbackMode'],
      orElse: () => VideoPlaybackMode.sequence,
    );
    final moreToolsTab = VideoMoreTab.values.firstWhere(
      (value) => value.name == raw['moreToolsTab'],
      orElse: () => VideoMoreTab.play,
    );
    final rawCacheLimit = raw['videoCacheLimitMb'];
    final videoCacheLimitMb = rawCacheLimit is num
        ? rawCacheLimit.toInt().clamp(0, maxRemoteVideoCacheLimitMb)
        : defaultRemoteVideoCacheLimitMb;
    List<T> parsePresets<T>(Object? source, T? Function(Object?) parser) {
      final result = <T>[];
      final seen = <String>{};
      if (source is! List) return result;
      for (final item in source) {
        final parsed = parser(item);
        if (parsed == null) continue;
        final id = switch (parsed) {
          VideoFilterPreset preset => preset.id,
          VideoEqualizerPreset preset => preset.id,
          _ => '',
        };
        if (id.isEmpty || !seen.add(id)) continue;
        result.add(parsed);
      }
      return result;
    }

    return VideoPrefs(
      sourceId: sourceId.isEmpty ? 'local' : sourceId,
      speed: speed is num ? speed.toDouble().clamp(0.5, 3.0) : 1,
      fit: fit,
      sleepTimerMinutes: timer is num ? timer.toInt().clamp(0, 600) : 0,
      muted: raw['muted'] == true,
      mirror: raw['mirror'] == true,
      ambientMode: raw['ambientMode'] == true,
      subtitleSize: subtitleSize,
      subtitleStyle: subtitleStyle,
      subtitleOptions: VideoSubtitleStyleSettings.fromJson(
        raw['subtitleOptions'],
      ),
      videoFilter: VideoFilterSettings.fromJson(raw['videoFilter']),
      equalizer: VideoEqualizerSettings.fromJson(raw['equalizer']),
      decoderPreference: decoderPreference,
      gesture: VideoGestureSettings.fromJson(raw['gesture']),
      hud: VideoHudArrangement.fromJson(raw['hud']),
      playbackMode: playbackMode,
      backgroundPlayback: raw['backgroundPlayback'] == true,
      customFilterPresets: parsePresets(
        raw['customFilterPresets'],
        VideoFilterPreset.tryParse,
      ),
      customEqualizerPresets: parsePresets(
        raw['customEqualizerPresets'],
        VideoEqualizerPreset.tryParse,
      ),
      onlineSubtitles: VideoOnlineSubtitleSettings.fromJson(
        raw['onlineSubtitles'],
      ),
      moreToolsTab: moreToolsTab,
      videoCacheLimitMb: videoCacheLimitMb,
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
