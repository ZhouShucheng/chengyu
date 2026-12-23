import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_feed/music_feed_charts.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import 'music_recommendation_controller.dart';

/// 榜单页的在线平台：已接入音源的公开匿名榜单。
class MusicChartPlatform {
  const MusicChartPlatform({required this.id, required this.name});

  final String id;
  final String name;
}

const List<MusicChartPlatform> musicChartPlatforms = [
  MusicChartPlatform(id: 'soda', name: '汽水音乐'),
  MusicChartPlatform(id: 'qq', name: 'QQ 音乐'),
  MusicChartPlatform(id: 'netease', name: '网易云音乐'),
  MusicChartPlatform(id: 'bilibili', name: 'B 站'),
  MusicChartPlatform(id: 'youtube', name: 'YouTube'),
];

enum MusicChartsStatus { idle, loading, ready, error }

/// 某个平台 tab 的榜单目录状态（会话内缓存，不落盘）。
class MusicChartsTabState {
  const MusicChartsTabState({
    this.status = MusicChartsStatus.idle,
    this.charts = const [],
    this.visibleCount = 0,
    this.error,
  });

  final MusicChartsStatus status;

  /// 接口返回的全量榜单目录。
  final List<MusicFeedChart> charts;

  /// 当前已展示的目录项数量（每次「查看更多」追加一批）。
  final int visibleCount;

  final String? error;

  bool get isBusy =>
      status == MusicChartsStatus.loading || status == MusicChartsStatus.idle;

  List<MusicFeedChart> get visibleCharts {
    final count = visibleCount.clamp(0, charts.length);
    return charts.sublist(0, count);
  }

  bool get hasMoreVisible => visibleCount < charts.length;

  MusicChartsTabState copyWith({
    MusicChartsStatus? status,
    List<MusicFeedChart>? charts,
    int? visibleCount,
    String? error,
    bool clearError = false,
  }) => MusicChartsTabState(
    status: status ?? this.status,
    charts: List.unmodifiable(charts ?? this.charts),
    visibleCount: visibleCount ?? this.visibleCount,
    error: clearError ? null : error ?? this.error,
  );
}

/// 上次停留的平台 tab 持久化（只存平台 id，读写失败静默降级）。
abstract interface class MusicChartsTabStore {
  Future<String?> load();

  Future<void> save(String platformId);
}

/// `<support>/music-charts-tab.json`。
class JsonMusicChartsTabStore implements MusicChartsTabStore {
  JsonMusicChartsTabStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-charts-tab.json';

  @override
  Future<String?> load() async {
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final tab = decoded['tab'];
      return tab is String && tab.trim().isNotEmpty ? tab.trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String platformId) async {
    try {
      await _files.writeText(
        await _filePath(),
        jsonEncode({'tab': platformId}),
      );
    } catch (_) {
      // 写失败不影响当前选择
    }
  }
}

/// 测试与内存场景使用。
class MemoryMusicChartsTabStore implements MusicChartsTabStore {
  MemoryMusicChartsTabStore([this.tab]);

  String? tab;

  @override
  Future<String?> load() async => tab;

  @override
  Future<void> save(String platformId) async {
    tab = platformId;
  }
}

typedef MusicChartsFetcher = Future<MusicFeedChartPage> Function(
  String sourceId,
);

typedef MusicChartTracksFetcher = Future<MusicFeedChartTrackPage> Function(
  String sourceId,
  String chartId, {
  int offset,
  int limit,
});

/// 榜单页控制器：三个平台 tab 各自加载一次全量目录，页面每次展示 / 追加
/// [pageSize] 个榜单；QQ / 网易云按平台顺序置顶核心官方榜，过滤 / 排序在能力层。
class MusicRecommendedChartsController extends ChangeNotifier {
  MusicRecommendedChartsController({
    MusicRecommendationController? recommendations,
    MusicChartsFetcher? chartsFetcher,
    MusicChartTracksFetcher? tracksFetcher,
    MusicChartsTabStore? tabStore,
    this.pageSize = 8,
  }) : _chartsFetcher = chartsFetcher ?? recommendations?.fetchCharts,
       _tracksFetcher = tracksFetcher ?? recommendations?.fetchChartTracks,
       _tabStore = tabStore ?? JsonMusicChartsTabStore();

  final MusicChartsFetcher? _chartsFetcher;
  final MusicChartTracksFetcher? _tracksFetcher;
  final MusicChartsTabStore _tabStore;
  final int pageSize;

  final List<MusicChartsTabState> _states = [
    for (final _ in musicChartPlatforms) const MusicChartsTabState(),
  ];
  final List<int> _generations = [for (final _ in musicChartPlatforms) 0];
  int _selected = 0;
  bool _initialized = false;
  bool _disposed = false;

  int get selected => _selected;
  MusicChartsTabState stateAt(int index) => _states[index];
  MusicChartsTabState get currentState => _states[_selected];

  /// 读取上次平台 tab 并加载它的榜单目录；只执行一次。
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final saved = await _tabStore.load();
    if (_disposed) return;
    final index = musicChartPlatforms.indexWhere(
      (platform) => platform.id == saved,
    );
    if (index >= 0) _selected = index;
    notifyListeners();
    await ensureLoaded();
  }

  void selectTab(int index) {
    if (index < 0 || index >= musicChartPlatforms.length) return;
    if (_selected == index) return;
    _selected = index;
    notifyListeners();
    unawaited(_tabStore.save(musicChartPlatforms[index].id));
    unawaited(ensureLoaded());
  }

  Future<void> ensureLoaded({bool force = false}) =>
      load(_selected, force: force);

  /// 加载一个平台的榜单目录；[force] 为 true 时强制重取（错误重试）。
  Future<void> load(int index, {bool force = false}) async {
    final platform = musicChartPlatforms[index];
    final state = _states[index];
    if (state.status == MusicChartsStatus.loading) return;
    if (!force && state.status == MusicChartsStatus.ready) return;
    final fetcher = _chartsFetcher;
    if (fetcher == null) {
      _states[index] = state.copyWith(
        status: MusicChartsStatus.error,
        error: '当前版本不支持榜单。',
      );
      notifyListeners();
      return;
    }
    final generation = _generations[index] + 1;
    _generations[index] = generation;
    _states[index] = state.copyWith(
      status: MusicChartsStatus.loading,
      clearError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(platform.id);
      if (_disposed || _generations[index] != generation) return;
      final charts = page.items;
      _states[index] = MusicChartsTabState(
        status: MusicChartsStatus.ready,
        charts: charts,
        visibleCount: charts.length < pageSize ? charts.length : pageSize,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || _generations[index] != generation) return;
      _states[index] = state.copyWith(
        status: MusicChartsStatus.error,
        error: failure.message,
        charts: const [],
        visibleCount: 0,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || _generations[index] != generation) return;
      _states[index] = state.copyWith(
        status: MusicChartsStatus.error,
        error: '榜单加载失败，请稍后重试。',
        charts: const [],
        visibleCount: 0,
      );
      notifyListeners();
    }
  }

  /// 追加下一批榜单（仅从内存目录切片，不再请求网络）。
  bool showMoreCharts() {
    final index = _selected;
    final state = _states[index];
    if (state.status != MusicChartsStatus.ready || !state.hasMoreVisible) {
      return false;
    }
    final next = state.visibleCount + pageSize;
    _states[index] = state.copyWith(
      visibleCount: next > state.charts.length ? state.charts.length : next,
    );
    notifyListeners();
    return true;
  }

  /// 读取榜单歌曲的一页；详情页自行持有分页状态。
  Future<MusicFeedChartTrackPage> loadChartTracks({
    required String sourceId,
    required String chartId,
    int offset = 0,
    int limit = 100,
  }) {
    final fetcher = _tracksFetcher;
    if (fetcher == null) {
      throw const MusicFeedException('UNSUPPORTED', '当前版本不支持榜单。');
    }
    return fetcher(sourceId, chartId, offset: offset, limit: limit);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
