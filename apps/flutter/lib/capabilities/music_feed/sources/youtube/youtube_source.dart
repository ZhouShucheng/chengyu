import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../music_feed_charts.dart';
import '../../music_feed_http.dart';
import '../../music_feed_playlists.dart';
import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import '../../shared/music_feed_pool.dart';
import 'youtube_account.dart';
import 'youtube_credential.dart';
import 'youtube_diagnostics.dart';
import 'youtube_endpoints.dart';
import 'youtube_hls.dart';
import 'youtube_identity.dart';
import 'youtube_models.dart';
import 'youtube_protocol.dart';

/// YouTube 音乐公开音源。
///
/// 推荐池匿名混合主题榜单、主题新歌搜索与相关推荐；登录后优先使用账号
/// 喜欢视频 / 歌单作为种子拉相关推荐，失败或为空时回退匿名池。播放使用
/// 公开 `player` 接口提取音频直链，优先 AAC（mp4a），失败回退 Opus，登录请求
/// 失败回退匿名流；不绕过会员 / 年龄 / 地区 / 直播限制。推荐歌单使用公开
/// 播放列表搜索，榜单为内置主题榜单（公开搜索 + 相关推荐生成）。
class YoutubeMusicFeedSource
    implements
        MusicFeedSource,
        MusicFeedPlaylistSource,
        MusicFeedChartSource,
        MusicFeedPlaybackFeedback {
  YoutubeMusicFeedSource({
    MusicFeedTransport? transport,
    DateTime Function()? now,
    YoutubeIdentityStore? identityStore,
    this.youtubeCredential = '',
    this.credentialProvider,
    this.youtubeSignUrl = '',
    this.youtubeSignToken = '',
    this.timeout = const Duration(seconds: 15),
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now,
       _identityStore = identityStore ?? MemoryYoutubeIdentityStore(),
       _pool = MusicFeedPool(now: now) {
    _client = YoutubeClient(transport: _transport, timeout: timeout, now: _now);
  }

  static const sourceInfo = MusicFeedSourceInfo(
    id: 'youtube',
    name: 'YouTube',
    description: '热门音乐视频、公开播放列表与主题榜单；在线提取音频播放，登录后可同步喜欢视频与歌单',
    requiresConfig: false,
    supportsLyrics: false,
    coverHeaders: youtubeCoverHeaders,
  );

  final MusicFeedTransport _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;
  final YoutubeIdentityStore _identityStore;
  final String youtubeCredential;
  final String Function()? credentialProvider;

  /// 签名服务：负责把带未解 `n` 的媒体地址换成可播放地址（纯计算，不上传 Cookie）。
  final String youtubeSignUrl;
  final String youtubeSignToken;
  final Duration timeout;
  final MusicFeedPool _pool;
  late YoutubeClient _client;

  List<YoutubePlaylist> _playlistPool = const [];
  bool _playlistPoolLoaded = false;
  Future<void>? _playlistPoolLoading;
  Future<void>? _poolLoading;
  String _lastPoolCredentialKey = '';
  String? _visitorDataCache;
  String _loggedInSessionKey = '';
  YoutubeWebSession? _loggedInSession;
  String _tvSessionKey = '';
  YoutubeWebSession? _tvSession;
  final Map<String, YoutubeWebSession> _embedSessions = {};
  final Map<String, int> _signatureTimestamps = {};
  final Map<String, DateTime> _failedMediaUrls = {};
  final Map<String, DateTime> _failedPlaybackStages = {};
  final Map<String, String> _solvedNsig = {};
  final Map<String, String> _solvedCipher = {};
  DateTime? _signBlockedUntil;
  bool _signAuthFailed = false;
  DateTime? _lastSignWarmup;
  DateTime? _lastVisitorRefresh;
  DateTime? _playerBlockedUntil;
  String _playerBlockedKey = '';
  final Map<String, _YoutubeChartBuffer> _chartBuffers = {};

  YoutubeCredential? get _credential {
    final raw = credentialProvider?.call() ?? youtubeCredential;
    final parsed = YoutubeCredential.tryParse(raw);
    return parsed != null && parsed.isValid ? parsed : null;
  }

  String get _credentialKey {
    final credential = _credential;
    if (credential == null) return '';
    return '${credential.channelId}:${credential.cookieHeader.hashCode}';
  }

  @override
  MusicFeedSourceInfo get info => YoutubeMusicFeedSource.sourceInfo;

  Future<String?> _visitorData() async {
    if (_visitorDataCache != null) {
      return _visitorDataCache!.isEmpty ? null : _visitorDataCache;
    }
    try {
      final identity = await _identityStore.load();
      final stored = identity.visitorData.trim();
      if (stored.isNotEmpty) {
        _visitorDataCache = stored;
        _client.visitorData = stored;
        return stored;
      }
    } catch (_) {
      // 匿名身份读取失败时继续从首页获取访客标识
    }
    try {
      _lastVisitorRefresh = _now();
      await _client.refreshConfig();
      final fetched = _client.visitorData?.trim() ?? '';
      if (fetched.isNotEmpty) {
        _visitorDataCache = fetched;
        unawaited(_saveVisitorData(fetched));
        return fetched;
      }
    } catch (_) {
      // 首页配置获取失败时仍尝试公开接口
    }
    _visitorDataCache = '';
    return null;
  }

  Future<void> _saveVisitorData(String visitor) async {
    try {
      await _identityStore.saveVisitorData(visitor);
    } catch (_) {
      // 写失败不影响当前会话
    }
  }

  void _rememberVisitorData(Map<String, dynamic> root) {
    final visitor = youtubeString(
      youtubeMap(root['responseContext'])?['visitorData'],
    );
    if (visitor == null || visitor == _visitorDataCache) return;
    _visitorDataCache = visitor;
    _client.visitorData = visitor;
    unawaited(_saveVisitorData(visitor));
  }

  Future<void> _refreshAnonymousVisitorData() async {
    final now = _now();
    final last = _lastVisitorRefresh;
    if (last != null && now.difference(last) < const Duration(minutes: 10)) {
      return;
    }
    _lastVisitorRefresh = now;
    try {
      await _client.refreshConfig();
      final fetched = _client.visitorData?.trim() ?? '';
      if (fetched.isNotEmpty) {
        _visitorDataCache = fetched;
        unawaited(_saveVisitorData(fetched));
      }
    } catch (_) {
      // 首页配置获取失败时保留旧访客标识
    }
  }

  Future<YoutubeWebSession?> _webSessionFor(
    YoutubeCredential credential,
  ) async {
    final key = _credentialKey;
    final cached = _loggedInSession;
    if (cached != null && _loggedInSessionKey == key) return cached;
    final session = await _client.fetchWebSession(
      cookie: credential.cookieHeader,
      auth: true,
    );
    if (session == null) return null;
    _loggedInSession = session;
    _loggedInSessionKey = key;
    return session;
  }

  Future<YoutubeWebSession?> _embedSessionFor(
    String videoId,
    YoutubeCredential credential,
  ) async {
    final key = '$_credentialKey:$videoId';
    final cached = _embedSessions[key];
    if (cached != null) return cached;
    if (_embedSessions.length >= 12) _embedSessions.clear();
    final session = await _client.fetchEmbedSession(
      videoId,
      cookie: credential.cookieHeader,
      auth: true,
    );
    if (session == null) return null;
    _embedSessions[key] = session;
    return session;
  }

  Future<YoutubeWebSession?> _tvSessionFor(YoutubeCredential credential) async {
    final key = _credentialKey;
    final cached = _tvSession;
    if (cached != null && _tvSessionKey == key) return cached;
    final session = await _client.fetchTvSession(
      cookie: credential.cookieHeader,
      auth: true,
    );
    if (session == null) return null;
    _tvSession = session;
    _tvSessionKey = key;
    return session;
  }

  Future<int?> _signatureTimestampFor(
    String jsUrl, {
    required YoutubeClientProfile profile,
  }) async {
    final url = jsUrl.trim();
    if (url.isEmpty) return null;
    final cached = _signatureTimestamps[url];
    if (cached != null) return cached;
    final sts = await _client.fetchSignatureTimestamp(
      url,
      userAgent: profile.userAgent,
    );
    if (sts != null) _signatureTimestamps[url] = sts;
    return sts;
  }

  void _resetLoggedInSessions() {
    _loggedInSession = null;
    _loggedInSessionKey = '';
    _tvSession = null;
    _tvSessionKey = '';
    _embedSessions.clear();
  }

  Future<Map<String, dynamic>> _postPublic(
    String path,
    Map<String, dynamic> body, {
    String? cookie,
    bool auth = false,
    YoutubeClientProfile profile = youtubeWebProfile,
    String? visitorData,
    Map<String, dynamic>? clientContext,
    Map<String, dynamic>? extraContext,
    bool bootstrapLoggedIn = false,
    int sessionIndex = 0,
    String? delegatedSessionId,
    String? clientVersionOverride,
    String? apiKeyOverride,
  }) async {
    final explicitVisitor = visitorData != null;
    var visitor = visitorData ?? await _visitorData();
    Future<Map<String, dynamic>> call(String? visitorData) => _client.postJson(
      path,
      body,
      cookie: cookie,
      auth: auth,
      profile: profile,
      visitorData: visitorData,
      clientContext: clientContext,
      extraContext: extraContext,
      bootstrapLoggedIn: bootstrapLoggedIn,
      sessionIndex: sessionIndex,
      delegatedSessionId: delegatedSessionId,
      clientVersionOverride: clientVersionOverride,
      apiKeyOverride: apiKeyOverride,
    );
    try {
      final root = await call(visitor);
      if (!explicitVisitor) _rememberVisitorData(root);
      return root;
    } on MusicFeedException catch (failure) {
      if (failure.code != 'CONFIG_EXPIRED') rethrow;
      try {
        await _client.refreshConfig();
      } catch (_) {
        throw failure;
      }
      final refreshed = _client.visitorData?.trim() ?? '';
      if (refreshed.isNotEmpty && !explicitVisitor) {
        visitor = refreshed;
        _visitorDataCache = refreshed;
        unawaited(_saveVisitorData(refreshed));
      }
      final root = await call(visitor);
      if (!explicitVisitor) _rememberVisitorData(root);
      return root;
    }
  }

  Future<List<YoutubeVideo>> _searchVideos(
    String query, {
    int limitPages = 1,
  }) async {
    var root = await _postPublic('search', {'query': query});
    final result = <YoutubeVideo>[];
    final seen = <String>{};
    void addRoot(Object? node) {
      for (final video in parseYoutubeVideos(node)) {
        if (seen.add(video.videoId)) result.add(video);
      }
    }

    addRoot(root);
    var pages = 1;
    var cursor = parseYoutubeContinuation(root);
    while (cursor != null && pages < limitPages) {
      root = await _postPublic('search', {'continuation': cursor});
      addRoot(root);
      cursor = parseYoutubeContinuation(root);
      pages += 1;
    }
    return result;
  }

  Future<List<YoutubePlaylist>> _searchPlaylistsPage(
    String query, {
    String? cursor,
  }) async {
    final body = <String, dynamic>{
      'query': query,
      'params': youtubePlaylistSearchParams,
      if (cursor != null && cursor.isNotEmpty) 'continuation': cursor,
    };
    final root = await _postPublic('search', body);
    return parseYoutubePlaylists(root);
  }

  Future<List<YoutubeVideo>> _relatedVideos(String videoId) async {
    final root = await _postPublic('next', {'videoId': videoId});
    return [
      for (final video in parseYoutubeVideos(root))
        if (video.videoId != videoId) video,
    ];
  }

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async {
    await _ensurePool();
    return _pool.page(
      cursor: query.cursor,
      limit: query.limit,
      excludeIds: [...query.excludeIds, ...query.recentTrackIds],
    );
  }

  Future<void> _ensurePool() async {
    if (_pool.isFresh && _lastPoolCredentialKey == _credentialKey) return;
    final pending = _poolLoading;
    if (pending != null) return pending;
    final future = _loadPool();
    _poolLoading = future;
    try {
      await future;
    } finally {
      if (identical(_poolLoading, future)) _poolLoading = null;
    }
  }

  Future<void> _loadPool() async {
    final identity = await _identityStore.load();
    final rotation = identity.rotation;
    try {
      await _identityStore.advanceRotation();
    } catch (_) {
      // 轮换计数写入失败不影响本次加载
    }
    final credential = _credential;
    _lastPoolCredentialKey = _credentialKey;
    Object? lastError;

    var ranking = const <YoutubeVideo>[];
    try {
      final chart =
          youtubeChartDefinitions[rotation % youtubeChartDefinitions.length];
      ranking = await _searchVideos(chart.query);
    } catch (error) {
      lastError = error;
    }

    var latest = const <YoutubeVideo>[];
    try {
      final query =
          youtubeRecommendationQueries[rotation %
              youtubeRecommendationQueries.length];
      latest = await _searchVideos(query);
    } catch (error) {
      lastError ??= error;
    }

    var third = const <YoutubeVideo>[];
    if (credential != null) {
      try {
        third = await _fetchPersonalized(credential);
      } catch (error) {
        lastError ??= error;
      }
    }
    if (third.isEmpty) {
      final seeds = ranking.isNotEmpty ? ranking : latest;
      if (seeds.isNotEmpty) {
        final seed = seeds[rotation % seeds.length];
        try {
          third = await _relatedVideos(seed.videoId);
        } catch (error) {
          lastError ??= error;
        }
      }
    }

    final mixed = _mixVideos(ranking, latest, third);
    if (mixed.isEmpty) {
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
    }
    _pool.replace([
      for (final video in _rotateVideos(mixed, rotation * 9))
        video.toFeedItem(),
    ]);
  }

  Future<List<YoutubeVideo>> _fetchPersonalized(
    YoutubeCredential credential,
  ) async {
    final api = YoutubeAccountApi(
      transport: _transport,
      credential: credential,
      timeout: timeout,
      now: _now,
    );
    final seeds = <YoutubeVideo>[];
    try {
      final liked = await api.fetchLikedTracks(offset: 0, limit: 12);
      seeds.addAll(liked.videos);
    } catch (_) {
      // 喜欢视频读取失败时继续尝试歌单种子
    }
    if (seeds.length < 3) {
      try {
        final playlists = await api.fetchPlaylists();
        for (final playlist in playlists.take(2)) {
          try {
            final page = await api.fetchPlaylistTracks(
              playlist.id,
              offset: 0,
              limit: 8,
            );
            seeds.addAll(page.videos);
          } catch (_) {
            // 单个歌单读取失败不影响其余种子
          }
          if (seeds.length >= 6) break;
        }
      } catch (_) {
        // 歌单列表读取失败时仅使用已有种子
      }
    }
    final related = <YoutubeVideo>[];
    final seen = <String>{};
    for (final seed in seeds.take(3)) {
      try {
        final videos = await _relatedVideos(seed.videoId);
        for (final video in videos) {
          if (seen.add(video.videoId)) related.add(video);
        }
      } catch (_) {
        // 单条种子相关推荐失败不影响其余条目
      }
      if (related.length >= 30) break;
    }
    return related;
  }

  List<YoutubeVideo> _mixVideos(
    List<YoutubeVideo> ranking,
    List<YoutubeVideo> latest,
    List<YoutubeVideo> third,
  ) {
    final result = <YoutubeVideo>[];
    final seen = <String>{};
    void add(YoutubeVideo video) {
      if (seen.add(video.videoId)) result.add(video);
    }

    var rankingIndex = 0;
    var latestIndex = 0;
    var thirdIndex = 0;
    while (rankingIndex < ranking.length ||
        latestIndex < latest.length ||
        thirdIndex < third.length) {
      for (var i = 0; i < 2 && rankingIndex < ranking.length; i += 1) {
        add(ranking[rankingIndex]);
        rankingIndex += 1;
      }
      if (latestIndex < latest.length) {
        add(latest[latestIndex]);
        latestIndex += 1;
      }
      if (thirdIndex < third.length) {
        add(third[thirdIndex]);
        thirdIndex += 1;
      }
    }
    return result;
  }

  List<YoutubeVideo> _rotateVideos(List<YoutubeVideo> videos, int start) {
    if (videos.isEmpty) return const [];
    final offset = start % videos.length;
    if (offset == 0) return videos;
    return [...videos.sublist(offset), ...videos.sublist(0, offset)];
  }

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async {
    final videoId = trackId.trim();
    if (videoId.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '视频标识不能为空');
    }
    // 免费实例会休眠：解析播放地址的同时先把它叫醒，别等签名时才等冷启动。
    unawaited(_warmSignService());
    final credential = _credential;
    final blockKey = _credentialKey;
    if (_playerBlockedUntil != null && _playerBlockedKey != blockKey) {
      _playerBlockedUntil = null;
    }
    final blockedUntil = _playerBlockedUntil;
    if (blockedUntil != null &&
        _playerBlockedKey == blockKey &&
        blockedUntil.isAfter(_now())) {
      throw MusicFeedException(
        'AUTH_REQUIRED',
        credential != null
            ? 'YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试'
            : 'YouTube 要求登录验证，请在平台登录管理粘贴 Cookie 后重试',
      );
    }

    final anonymousVisitor = await _visitorData();
    final errors = <MusicFeedException>[];
    final accountErrors = <MusicFeedException>[];
    final probe = _YoutubePlaybackProbe();
    final stages = <String>[
      if (credential != null) ...[
        'web_creator',
        'web_embedded',
        'web_safari',
        'tv',
      ],
      'visionos',
      'ios_producer',
      'android_vr',
    ];
    final now = _now();
    _failedPlaybackStages.removeWhere(
      (_, failedAt) => now.difference(failedAt) > const Duration(minutes: 10),
    );
    bool stageFailed(String stage) =>
        _failedPlaybackStages.containsKey('$blockKey:$stage');
    // 最近失败过的阶段排到后面重试，避免每次切歌都先走已知不可用的线路。
    final orderedStages = <String>[
      ...stages.where((stage) => !stageFailed(stage)),
      ...stages.where(stageFailed),
    ];
    for (final stage in orderedStages) {
      // `STS` 过期时 YouTube 会判「需要重新加载页面」：重取会话后重试一次。
      for (var sessionRetry = 0; sessionRetry < 2; sessionRetry += 1) {
        final attempt = await _attemptForStage(
          stage,
          videoId,
          credential,
          anonymousVisitor,
        );
        if (attempt == null) break;
        var markStageFailed = false;
        var retryStage = false;
        try {
          final extraction = await _requestPlaybackCandidates(videoId, attempt);
          if (extraction.sawDrm) probe.sawDrm = true;
          if (extraction.candidates.isEmpty && !extraction.sawDrm) {
            markStageFailed = true;
          }
          final headers = _playbackHeaders(attempt.profile);
          final candidates = await _applySignatures(
            extraction.candidates,
            credential,
          );
          for (final candidate in candidates) {
            if (candidate.hls) {
              probe.hadCandidate = true;
              if (_isRecentlyFailed(candidate.url)) {
                probe.unavailable = true;
                markStageFailed = true;
                continue;
              }
              final result = await _resolveHlsPlayback(candidate.url, headers);
              if (result.playback != null) return result.playback!;
              markStageFailed = true;
              if (result.drm) probe.sawDrm = true;
              if (result.denied) probe.denied = true;
              if (result.unavailable) probe.unavailable = true;
              continue;
            }
            if (candidate.needsSign) {
              // 换不出地址就不去探测，403 只会把真实原因掩盖成网络问题。
              probe.signatureRequired = true;
              markStageFailed = true;
              continue;
            }
            probe.hadCandidate = true;
            if (_isRecentlyFailed(candidate.url)) {
              probe.unavailable = true;
              markStageFailed = true;
              continue;
            }
            final outcome = await _probeMediaUrl(candidate.url, headers);
            switch (outcome) {
              case _YoutubeProbeOutcome.playable:
                return _playbackFromUrl(candidate.url, headers);
              case _YoutubeProbeOutcome.denied:
                probe.denied = true;
                markStageFailed = true;
              case _YoutubeProbeOutcome.unavailable:
                probe.unavailable = true;
                markStageFailed = true;
            }
          }
        } on MusicFeedException catch (failure) {
          if (sessionRetry == 0 &&
              attempt.auth &&
              _isStaleSessionError(failure)) {
            _resetLoggedInSessions();
            retryStage = true;
          } else {
            if (_isTerminalPlaybackError(failure)) {
              _markPlaybackStageFailed(blockKey, stage);
              rethrow;
            }
            errors.add(failure);
            if (failure.code != 'NETWORK' && failure.code != 'TIMEOUT') {
              markStageFailed = true;
            }
            if (attempt.auth &&
                !(stage == 'web_creator' && _isOptionalLoginError(failure))) {
              accountErrors.add(failure);
            }
          }
        } finally {
          if (!retryStage && markStageFailed) {
            _markPlaybackStageFailed(blockKey, stage);
          }
        }
        if (!retryStage) break;
      }
    }

    if (credential != null) {
      final allAccountBot =
          accountErrors.isNotEmpty && accountErrors.every(_isBotCheckError);
      if (allAccountBot) {
        _resetLoggedInSessions();
        _playerBlockedUntil = _now().add(const Duration(minutes: 2));
        _playerBlockedKey = blockKey;
        throw const MusicFeedException(
          'AUTH_REQUIRED',
          'YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试',
        );
      }
    }

    if (probe.signatureRequired) {
      throw MusicFeedException(
        'SIGN_REQUIRED',
        !_signConfigured
            ? 'YouTube 播放需要先在「设置 → 平台登录管理 → YouTube」完成签名服务'
            : _signAuthFailed
            ? 'YouTube 签名服务鉴权失败，请在「平台登录管理 → YouTube」检查 Token'
            : 'YouTube 播放暂时无法完成签名计算，请稍后重试',
      );
    }
    if (probe.denied) {
      throw const MusicFeedException('UPSTREAM', 'YouTube 音频地址无法访问，请切换网络后重试');
    }
    if (probe.unavailable) {
      throw const MusicFeedException('UPSTREAM', 'YouTube 音频地址暂时不可用，请稍后重试');
    }

    if (credential != null && accountErrors.isNotEmpty) {
      final nonBot = accountErrors
          .where((failure) => !_isBotCheckError(failure))
          .toList();
      if (nonBot.isNotEmpty) throw nonBot.last;
      throw accountErrors.last;
    }

    final botChecked = errors.any(_isBotCheckError);
    if (botChecked) {
      _refreshAnonymousVisitorData();
      _playerBlockedUntil = _now().add(const Duration(minutes: 2));
      _playerBlockedKey = blockKey;
      throw const MusicFeedException(
        'AUTH_REQUIRED',
        'YouTube 要求登录验证，请稍后重试或将完整 Cookie 粘贴到平台登录管理',
      );
    }
    if (probe.sawDrm) {
      throw const MusicFeedException('UNSUPPORTED', '该视频的音频受保护，暂不支持播放');
    }
    if (errors.isNotEmpty) {
      for (final failure in errors) {
        if (failure.code == 'AUTH_REQUIRED') throw failure;
      }
      throw errors.last;
    }
    if (probe.hadCandidate) {
      throw const MusicFeedException('UPSTREAM', 'YouTube 音频地址暂时不可用，请稍后重试');
    }
    throw const MusicFeedException('UNSUPPORTED', 'YouTube 当前未返回可播放的音频，请稍后重试');
  }

  Future<_PlaybackAttempt> _buildCreatorAttempt(
    YoutubeCredential credential,
    String? anonymousVisitor,
  ) async {
    final session = await _webSessionFor(credential);
    final sessionVisitor = session?.visitorData.trim() ?? '';
    final visitor = sessionVisitor.isNotEmpty
        ? sessionVisitor
        : (anonymousVisitor ?? '');
    var sts = session?.sts;
    final jsUrl = session?.playerJsUrl.trim() ?? '';
    if (sts == null && jsUrl.isNotEmpty) {
      sts = await _signatureTimestampFor(
        jsUrl,
        profile: youtubeWebCreatorSafariProfile,
      );
    }
    return _PlaybackAttempt(
      profile: youtubeWebCreatorSafariProfile,
      cookie: credential.cookieHeader,
      auth: true,
      visitorData: visitor,
      bootstrapLoggedIn: true,
      sessionIndex: session?.sessionIndex ?? 0,
      delegatedSessionId: session?.delegatedSessionId,
      apiKeyOverride: session?.apiKey,
      sts: sts,
    );
  }

  Future<_PlaybackAttempt> _buildEmbedAttempt(
    String videoId,
    YoutubeCredential credential,
    String? anonymousVisitor,
  ) async {
    final embed = await _embedSessionFor(videoId, credential);
    // 首页登录会话补充 embed 页可能没有的多账号序号 / 委托账号 / STS。
    final web = await _webSessionFor(credential);
    final session = embed ?? web;
    final sessionVisitor = session?.visitorData.trim() ?? '';
    final visitor = sessionVisitor.isNotEmpty
        ? sessionVisitor
        : (anonymousVisitor ?? '');
    Map<String, dynamic>? context;
    if (session != null && session.webClientContext.isNotEmpty) {
      context = <String, dynamic>{
        ...session.webClientContext,
        'originalUrl': 'https://www.youtube.com/embed/$videoId?html5=1',
      };
    }
    var sts = embed?.sts;
    final embedJsUrl = embed?.playerJsUrl.trim() ?? '';
    if (sts == null && embedJsUrl.isNotEmpty) {
      sts = await _signatureTimestampFor(
        embedJsUrl,
        profile: youtubeWebEmbeddedProfile,
      );
    }
    sts ??= web?.sts;
    if (sts == null) {
      final webJsUrl = web?.playerJsUrl.trim() ?? '';
      if (webJsUrl.isNotEmpty) {
        sts = await _signatureTimestampFor(
          webJsUrl,
          profile: youtubeWebEmbeddedProfile,
        );
      }
    }
    final embedDelegated = embed?.delegatedSessionId.trim() ?? '';
    final webDelegated = web?.delegatedSessionId.trim() ?? '';
    return _PlaybackAttempt(
      profile: youtubeWebEmbeddedProfile,
      cookie: credential.cookieHeader,
      auth: true,
      visitorData: visitor,
      clientContext: context,
      extraContext: const {
        'thirdParty': {'embedUrl': 'https://www.reddit.com/'},
      },
      bootstrapLoggedIn: true,
      sessionIndex: embed?.sessionIndex ?? web?.sessionIndex ?? 0,
      delegatedSessionId: embedDelegated.isNotEmpty
          ? embedDelegated
          : (webDelegated.isNotEmpty ? webDelegated : null),
      clientVersionOverride: embed?.clientVersion ?? web?.clientVersion,
      apiKeyOverride: embed?.apiKey ?? web?.apiKey,
      sts: sts,
      encryptedHostFlags: embed?.encryptedHostFlags ?? '',
    );
  }

  Future<_PlaybackAttempt> _buildSafariAttempt(
    YoutubeCredential credential,
    String? anonymousVisitor,
  ) async {
    final session = await _webSessionFor(credential);
    final sessionVisitor = session?.visitorData.trim() ?? '';
    final visitor = sessionVisitor.isNotEmpty
        ? sessionVisitor
        : (anonymousVisitor ?? '');
    var sts = session?.sts;
    final jsUrl = session?.playerJsUrl.trim() ?? '';
    if (sts == null && jsUrl.isNotEmpty) {
      sts = await _signatureTimestampFor(
        jsUrl,
        profile: youtubeWebSafariProfile,
      );
    }
    return _PlaybackAttempt(
      profile: youtubeWebSafariProfile,
      cookie: credential.cookieHeader,
      auth: true,
      visitorData: visitor,
      clientContext: session?.webClientContext,
      bootstrapLoggedIn: true,
      sessionIndex: session?.sessionIndex ?? 0,
      delegatedSessionId: session?.delegatedSessionId,
      clientVersionOverride: session?.clientVersion,
      apiKeyOverride: session?.apiKey,
      sts: sts,
    );
  }

  Future<_PlaybackAttempt?> _buildTvAttempt(
    YoutubeCredential credential,
  ) async {
    final session = await _tvSessionFor(credential);
    if (session == null) return null;
    final web = await _webSessionFor(credential);
    final visitor = session.visitorData.trim();
    if (visitor.isEmpty) return null;
    var sts = session.sts;
    if (sts == null && session.playerJsUrl.trim().isNotEmpty) {
      sts = await _signatureTimestampFor(
        session.playerJsUrl,
        profile: youtubeTvSamsungProfile,
      );
    }
    sts ??= web?.sts;
    if (sts == null && session.playerJsUrl.trim().isEmpty) {
      final webJsUrl = web?.playerJsUrl.trim() ?? '';
      if (webJsUrl.isNotEmpty) {
        sts = await _signatureTimestampFor(
          webJsUrl,
          profile: youtubeTvSamsungProfile,
        );
      }
    }
    if (sts == null) return null;
    final context = <String, dynamic>{
      ...session.webClientContext,
      if (session.webClientContext['originalUrl'] == null)
        'originalUrl': '$youtubeOrigin/tv',
    };
    final tvDelegated = session.delegatedSessionId.trim();
    final webDelegated = web?.delegatedSessionId.trim() ?? '';
    return _PlaybackAttempt(
      profile: youtubeTvSamsungProfile,
      cookie: credential.cookieHeader,
      auth: true,
      visitorData: visitor,
      clientContext: context,
      bootstrapLoggedIn: true,
      sessionIndex: session.sessionIndex ?? web?.sessionIndex ?? 0,
      delegatedSessionId: tvDelegated.isNotEmpty
          ? tvDelegated
          : (webDelegated.isNotEmpty ? webDelegated : null),
      clientVersionOverride: session.clientVersion,
      apiKeyOverride: session.apiKey,
      sts: sts,
    );
  }

  /// 按线路 id 组装一次播放请求的身份；登录线路缺少凭据时返回 null。
  Future<_PlaybackAttempt?> _attemptForStage(
    String stage,
    String videoId,
    YoutubeCredential? credential,
    String? anonymousVisitor,
  ) async {
    switch (stage) {
      case 'web_creator':
        if (credential == null) return null;
        return _buildCreatorAttempt(credential, anonymousVisitor);
      case 'web_embedded':
        if (credential == null) return null;
        return _buildEmbedAttempt(videoId, credential, anonymousVisitor);
      case 'web_safari':
        if (credential == null) return null;
        return _buildSafariAttempt(credential, anonymousVisitor);
      case 'tv':
        if (credential == null) return null;
        return _buildTvAttempt(credential);
    }
    final profile = switch (stage) {
      'visionos' => youtubeVisionOsProfile,
      'ios_producer' => youtubeIosProducerProfile,
      _ => youtubeAndroidVrProfile,
    };
    return _PlaybackAttempt(
      profile: profile,
      visitorData: anonymousVisitor ?? '',
    );
  }

  bool _isBotCheckError(MusicFeedException failure) {
    if (failure.code != 'AUTH_REQUIRED') return false;
    final message = failure.message;
    return message.contains('机器人') || message.contains('登录验证');
  }

  /// 会话 `STS` / 播放器 JS 过期时 YouTube 返回的提示，重取会话即可恢复。
  bool _isStaleSessionError(MusicFeedException failure) {
    final message = failure.message;
    return message.contains('重新加载页面') ||
        message.toLowerCase().contains('reload');
  }

  bool _isOptionalLoginError(MusicFeedException failure) =>
      failure.code == 'AUTH_REQUIRED' && failure.message == '该视频需要登录后观看';

  void _markPlaybackStageFailed(String blockKey, String stage) {
    final now = _now();
    _failedPlaybackStages['$blockKey:$stage'] = now;
    while (_failedPlaybackStages.length > 32) {
      final oldest = _failedPlaybackStages.entries.reduce(
        (left, right) => left.value.isBefore(right.value) ? left : right,
      );
      _failedPlaybackStages.remove(oldest.key);
    }
  }

  bool _isTerminalPlaybackError(MusicFeedException failure) {
    if (failure.code != 'UNSUPPORTED') return false;
    const markers = ['直播', '会员', '年龄', '地区', '私享', '版权', '首播'];
    return markers.any(failure.message.contains);
  }

  Future<_YoutubePlaybackExtraction> _requestPlaybackCandidates(
    String videoId,
    _PlaybackAttempt attempt,
  ) async {
    final root = await _requestPlayerRoot(videoId, attempt);
    return _extractPlaybackCandidates(root, attempt.profile);
  }

  /// 原样返回 `player` 响应，供播放与诊断共用；可播放状态由调用方判断。
  Future<Map<String, dynamic>> _requestPlayerRoot(
    String videoId,
    _PlaybackAttempt attempt,
  ) {
    final playbackContext = <String, dynamic>{
      'html5Preference': 'HTML5_PREF_WANTS',
      if (attempt.encryptedHostFlags.trim().isNotEmpty)
        'encryptedHostFlags': attempt.encryptedHostFlags.trim(),
      if (attempt.sts != null) 'signatureTimestamp': attempt.sts,
    };
    return _postPublic(
      'player',
      {
        'videoId': videoId,
        'playbackContext': {'contentPlaybackContext': playbackContext},
        'contentCheckOk': true,
        'racyCheckOk': true,
      },
      cookie: attempt.cookie,
      auth: attempt.auth,
      profile: attempt.profile,
      visitorData: attempt.visitorData,
      clientContext: attempt.clientContext,
      extraContext: attempt.extraContext,
      bootstrapLoggedIn: attempt.bootstrapLoggedIn,
      sessionIndex: attempt.sessionIndex,
      delegatedSessionId: attempt.delegatedSessionId,
      clientVersionOverride: attempt.clientVersionOverride,
      apiKeyOverride: attempt.apiKeyOverride,
    );
  }

  _YoutubePlaybackExtraction _extractPlaybackCandidates(
    Map<String, dynamic> root,
    YoutubeClientProfile profile,
  ) {
    final status = youtubeMap(root['playabilityStatus']);
    final state = youtubeString(status?['status']) ?? '';
    final details = youtubeMap(root['videoDetails']);
    if (details?['isLive'] == true) {
      throw const MusicFeedException('UNSUPPORTED', '直播暂不支持播放');
    }
    if (state != 'OK') {
      throw _playabilityError(state, status, root);
    }
    final streaming = youtubeMap(root['streamingData']);
    if (streaming == null) {
      throw const MusicFeedException(
        'UNSUPPORTED',
        'YouTube 当前未返回可播放的音频，请稍后重试',
      );
    }
    final direct = <_YoutubeMediaCandidate>[];
    final hls = <_YoutubeMediaCandidate>[];
    var sawDrm = false;
    final streamingDrm =
        _hasDrmMarker(streaming['drm']) ||
        _hasDrmMarker(streaming['licenseInfos']);
    void addFormats(Object? raw) {
      final list = youtubeList(raw);
      if (list == null) return;
      for (final item in list) {
        final map = youtubeMap(item);
        if (map == null) continue;
        final mime = youtubeString(map['mimeType']) ?? '';
        final cipher = _parseSignatureCipher(map['signatureCipher']);
        final url = youtubeNormalizeMediaUrl(
          youtubeString(map['url']) ?? cipher?.url,
        );
        if (url == null) continue;
        if (streamingDrm ||
            _hasDrmMarker(map['drm']) ||
            _hasDrmMarker(map['licenseInfos'])) {
          sawDrm = true;
          continue;
        }
        if (_isHlsManifestUrl(url)) {
          hls.add(
            _YoutubeMediaCandidate(
              url: url,
              bitrate: youtubeInt(map['bitrate']) ?? 0,
              priority: 0,
              hls: true,
            ),
          );
          continue;
        }
        if (!mime.startsWith('audio/')) continue;
        final priority = mime.startsWith('audio/mp4')
            ? 3
            : mime.startsWith('audio/webm')
            ? 2
            : 1;
        direct.add(
          _YoutubeMediaCandidate(
            url: url,
            bitrate: youtubeInt(map['bitrate']) ?? 0,
            priority: priority,
            hls: false,
            signature: cipher?.challenge ?? '',
            signatureParam: cipher?.param ?? 'signature',
          ),
        );
      }
    }

    addFormats(streaming['adaptiveFormats']);
    addFormats(streaming['formats']);
    final hlsManifestUrl = youtubeNormalizeMediaUrl(
      youtubeString(streaming['hlsManifestUrl']),
    );
    if (hlsManifestUrl != null) {
      // 主清单优先；只有平台给出的具体变体地址时再按码率选择。
      hls.insert(
        0,
        _YoutubeMediaCandidate(
          url: hlsManifestUrl,
          bitrate: 1 << 30,
          priority: 0,
          hls: true,
        ),
      );
    }
    direct.sort((left, right) {
      final byPriority = right.priority.compareTo(left.priority);
      if (byPriority != 0) return byPriority;
      return right.bitrate.compareTo(left.bitrate);
    });
    hls.sort((left, right) => right.bitrate.compareTo(left.bitrate));
    final candidates = <_YoutubeMediaCandidate>[...direct, ...hls];
    if (candidates.isEmpty && !sawDrm) {
      throw const MusicFeedException(
        'UNSUPPORTED',
        'YouTube 当前未返回可播放的音频，请稍后重试',
      );
    }
    return _YoutubePlaybackExtraction(candidates: candidates, sawDrm: sawDrm);
  }

  /// `signatureCipher` 是查询串（`url=..&s=..&sp=..`），先解码再当媒体地址用。
  _YoutubeSignatureCipher? _parseSignatureCipher(Object? raw) {
    final value = youtubeString(raw) ?? '';
    if (value.trim().isEmpty) return null;
    Map<String, String> fields;
    try {
      fields = Uri.splitQueryString(value);
    } catch (_) {
      return null;
    }
    final url = (fields['url'] ?? '').trim();
    final challenge = (fields['s'] ?? '').trim();
    if (url.isEmpty || challenge.isEmpty) return null;
    final param = (fields['sp'] ?? '').trim();
    return _YoutubeSignatureCipher(
      url: url,
      challenge: challenge,
      param: param.isEmpty ? 'signature' : param,
    );
  }

  bool _isHlsManifestUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final path = uri.path.toLowerCase();
    return path.endsWith('.m3u8') || path.contains('hls_playlist');
  }

  bool _hasDrmMarker(Object? raw) {
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is List) return raw.isNotEmpty;
    if (raw is Map) return raw.isNotEmpty;
    if (raw is String) return raw.trim().isNotEmpty;
    return true;
  }

  Map<String, String> _playbackHeaders(YoutubeClientProfile profile) => {
    'User-Agent': profile.userAgent,
    'Referer': youtubeReferer,
    'Origin': youtubeOrigin,
    'Accept': '*/*',
  };

  MusicFeedPlayback _playbackFromUrl(String url, Map<String, String> headers) =>
      MusicFeedPlayback(
        streamUrl: url,
        expiresAt: _expiryFromUrl(url) ?? _now().add(const Duration(hours: 2)),
        headers: headers,
        preview: false,
      );

  /// 签名服务配置齐全（地址 + Token）。
  bool get _signConfigured =>
      youtubeSignUrl.trim().isNotEmpty && youtubeSignToken.trim().isNotEmpty;

  /// 签名服务当前可用：已配置且未被短时熔断。
  bool get _signEnabled {
    if (!_signConfigured) return false;
    final blocked = _signBlockedUntil;
    return blocked == null || !blocked.isAfter(_now());
  }

  /// 熔断签名服务；短暂失败只停一会儿，鉴权 / 求解器问题才停久一点。
  void _blockSign(Duration duration) {
    _signBlockedUntil = _now().add(duration);
  }

  /// 后台叫醒签名服务（免费实例会休眠，第一次请求要等它冷启动）。
  Future<void> _warmSignService() async {
    if (!_signConfigured) return;
    final now = _now();
    final last = _lastSignWarmup;
    if (last != null && now.difference(last) < const Duration(minutes: 10)) {
      return;
    }
    _lastSignWarmup = now;
    final base = youtubeSignUrl.trim().replaceAll(RegExp(r'/+$'), '');
    try {
      await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: '$base/api/config',
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer ${youtubeSignToken.trim()}',
          },
          timeout: const Duration(seconds: 75),
          maxBodyBytes: 256 * 1024,
        ),
      );
    } catch (_) {
      // 预热失败不影响播放；真正签名时会给出明确提示。
    }
  }

  /// 把带 `s`（`signatureCipher`）或未解 `n` 的候选统一交给签名服务换地址。
  ///
  /// 换不出来时保留原始候选：调用方看到 [needsSign] 仍然为真就跳过探测，
  /// 避免拿一个注定 403 的地址去请求。
  Future<List<_YoutubeMediaCandidate>> _applySignatures(
    List<_YoutubeMediaCandidate> candidates,
    YoutubeCredential? credential,
  ) async {
    if (!_signEnabled) return candidates;
    final pendingUrls = <String>[];
    final pendingCiphers = <_YoutubeSignatureCipher>[];
    for (final candidate in candidates) {
      if (!candidate.needsSign) continue;
      if (candidate.needsSignature) {
        if (_solvedCipher.containsKey(candidate.signature)) continue;
        pendingCiphers.add(
          _YoutubeSignatureCipher(
            url: candidate.url,
            challenge: candidate.signature,
            param: candidate.signatureParam,
          ),
        );
        continue;
      }
      if (_solvedNsig.containsKey(candidate.url)) continue;
      pendingUrls.add(candidate.url);
    }
    if (pendingUrls.isEmpty && pendingCiphers.isEmpty) {
      return _replaceSignedCandidates(candidates);
    }
    final jsUrl = await _playerJsUrl(credential);
    if (jsUrl.isEmpty) return candidates;
    // 一批少算几条：求解器内存固定，批量越大越慢，前几条足够起播。
    const limit = 4;
    final urls = pendingUrls.take(limit).toList();
    final ciphers = pendingCiphers.take(limit).toList();
    final result = await _requestSignatures(
      jsUrl,
      urls: urls,
      ciphers: ciphers,
    );
    _solvedNsig.addAll(result.urls);
    _solvedCipher.addAll(result.ciphers);
    while (_solvedNsig.length > 64) {
      _solvedNsig.remove(_solvedNsig.keys.first);
    }
    while (_solvedCipher.length > 64) {
      _solvedCipher.remove(_solvedCipher.keys.first);
    }
    if (_solvedNsig.isEmpty && _solvedCipher.isEmpty) return candidates;
    return _replaceSignedCandidates(candidates);
  }

  List<_YoutubeMediaCandidate> _replaceSignedCandidates(
    List<_YoutubeMediaCandidate> candidates,
  ) => [
    for (final candidate in candidates)
      switch (candidate) {
        _
            when candidate.needsSignature &&
                _solvedCipher.containsKey(candidate.signature) =>
          candidate.withUrl(_solvedCipher[candidate.signature]!),
        _ when !candidate.hls && _solvedNsig.containsKey(candidate.url) =>
          candidate.withUrl(_solvedNsig[candidate.url]!),
        _ => candidate,
      },
  ];

  Future<String> _playerJsUrl(YoutubeCredential? credential) async {
    if (credential == null) return '';
    try {
      final session = await _webSessionFor(credential);
      return normalizeYoutubePlayerUrl(session?.playerJsUrl);
    } catch (_) {
      return '';
    }
  }

  /// 请签名服务换出可播放地址：`urls` 返回解完 `n` 的地址，
  /// `ciphers` 返回解完 `s`（顺带 `n`）的完整地址。
  Future<_YoutubeSignatureResult> _requestSignatures(
    String jsUrl, {
    required List<String> urls,
    required List<_YoutubeSignatureCipher> ciphers,
  }) async {
    final base = youtubeSignUrl.trim().replaceAll(RegExp(r'/+$'), '');
    const empty = _YoutubeSignatureResult();
    const attempts = 2;
    for (var attempt = 1; attempt <= attempts; attempt += 1) {
      final retryable = attempt < attempts;
      try {
        final response = await _transport.send(
          MusicFeedHttpRequest(
            method: 'POST',
            url: '$base/api/youtube/nsig',
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer ${youtubeSignToken.trim()}',
            },
            body: jsonEncode({
              'jsUrl': jsUrl,
              if (urls.isNotEmpty) 'urls': urls,
              if (ciphers.isNotEmpty)
                'ciphers': [
                  for (final cipher in ciphers)
                    {
                      'url': cipher.url,
                      's': cipher.challenge,
                      'sp': cipher.param,
                    },
                ],
            }),
            // 免费实例冷启动可能要几十秒，留出比普通请求更长的余量。
            timeout: const Duration(seconds: 90),
          ),
        );
        final status = response.status;
        if (status == 401 || status == 403) {
          // Token 不对，重试没有意义。
          _signAuthFailed = true;
          _blockSign(const Duration(minutes: 10));
          return empty;
        }
        if (status < 200 || status >= 300) {
          // 5xx / 408 / 429：容器被杀或正在冷启动，稍等再试一次。
          if (retryable) {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
            continue;
          }
          _blockSign(const Duration(seconds: 20));
          return empty;
        }
        final root = youtubeMap(jsonDecode(response.body));
        if (root == null) {
          if (retryable) continue;
          _blockSign(const Duration(seconds: 20));
          return empty;
        }
        _signAuthFailed = false;
        final solvedUrls = <String, String>{};
        if (urls.isNotEmpty) {
          final list = youtubeList(root['urls']);
          if (list == null || list.length != urls.length) {
            if (retryable) continue;
            _blockSign(const Duration(seconds: 20));
            return empty;
          }
          for (var index = 0; index < urls.length; index += 1) {
            final value = youtubeString(list[index]);
            if (value != null && value.isNotEmpty && value != urls[index]) {
              solvedUrls[urls[index]] = value;
            }
          }
        }
        final solvedCiphers = <String, String>{};
        if (ciphers.isNotEmpty) {
          final list = youtubeList(root['ciphers']);
          if (list != null && list.length == ciphers.length) {
            for (var index = 0; index < ciphers.length; index += 1) {
              final value = youtubeString(list[index]);
              if (value != null && value.isNotEmpty) {
                solvedCiphers[ciphers[index].challenge] = value;
              }
            }
          }
        }
        return _YoutubeSignatureResult(
          urls: solvedUrls,
          ciphers: solvedCiphers,
        );
      } catch (_) {
        if (retryable) continue;
        _blockSign(const Duration(seconds: 20));
        return empty;
      }
    }
    return empty;
  }

  Future<_YoutubeProbeOutcome> _probeMediaUrl(
    String url,
    Map<String, String> headers, {
    String range = 'bytes=0-1023',
  }) async {
    try {
      final response = await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: url,
          headers: {...headers, 'Range': range},
          timeout: timeout,
          maxBodyBytes: 64 * 1024,
        ),
      );
      if (response.status == 200 || response.status == 206) {
        final contentType = (response.headers['content-type'] ?? '')
            .trim()
            .toLowerCase();
        if (contentType.isNotEmpty &&
            !_isPlayableMediaContentType(contentType)) {
          return _YoutubeProbeOutcome.unavailable;
        }
        final bytes = response.bodyBytes;
        final byteCount = bytes != null ? bytes.length : response.body.length;
        if (byteCount <= 0) return _YoutubeProbeOutcome.unavailable;
        return _YoutubeProbeOutcome.playable;
      }
      if (response.status == 401 ||
          response.status == 403 ||
          response.status == 404 ||
          response.status == 410) {
        return _YoutubeProbeOutcome.denied;
      }
      return _YoutubeProbeOutcome.unavailable;
    } on MusicFeedException catch (error) {
      return error.code == 'NETWORK' || error.code == 'TIMEOUT'
          ? _YoutubeProbeOutcome.unavailable
          : _YoutubeProbeOutcome.denied;
    } catch (_) {
      return _YoutubeProbeOutcome.unavailable;
    }
  }

  Future<_YoutubeProbeOutcome> _probeHlsTargets(
    String manifestUrl,
    String manifestBody,
    Map<String, String> headers,
  ) async {
    final targets = parseYoutubeHlsProbeTargets(manifestBody, manifestUrl);
    if (targets.isEmpty) return _YoutubeProbeOutcome.unavailable;
    for (final target in targets) {
      final outcome = await _probeMediaUrl(
        target.url,
        headers,
        range: target.range,
      );
      if (outcome != _YoutubeProbeOutcome.playable) return outcome;
    }
    return _YoutubeProbeOutcome.playable;
  }

  Future<_YoutubeHlsResult> _resolveHlsPlayback(
    String manifestUrl,
    Map<String, String> headers,
  ) async {
    try {
      final master = await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: manifestUrl,
          headers: headers,
          timeout: timeout,
        ),
      );
      if (master.status < 200 || master.status >= 300) {
        return _YoutubeHlsResult.failure(
          denied:
              master.status == 401 ||
              master.status == 403 ||
              master.status == 404 ||
              master.status == 410,
        );
      }
      if (youtubeHlsHasDrm(master.body)) {
        return const _YoutubeHlsResult.failure(drm: true);
      }
      if (!youtubeHlsPlayable(master.body, media: false)) {
        return const _YoutubeHlsResult.failure(unavailable: true);
      }
      final audioUrl = parseYoutubeHlsAudioUrl(master.body, manifestUrl);
      if (audioUrl == null || _isRecentlyFailed(audioUrl)) {
        return const _YoutubeHlsResult.failure(unavailable: true);
      }
      final media = await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: audioUrl,
          headers: headers,
          timeout: timeout,
        ),
      );
      if (media.status < 200 || media.status >= 300) {
        return _YoutubeHlsResult.failure(
          denied:
              media.status == 401 ||
              media.status == 403 ||
              media.status == 404 ||
              media.status == 410,
        );
      }
      if (youtubeHlsHasDrm(media.body)) {
        return const _YoutubeHlsResult.failure(drm: true);
      }
      if (!youtubeHlsPlayable(media.body, media: true)) {
        return const _YoutubeHlsResult.failure(unavailable: true);
      }
      final segmentOutcome = await _probeHlsTargets(
        audioUrl,
        media.body,
        headers,
      );
      if (segmentOutcome != _YoutubeProbeOutcome.playable) {
        return _YoutubeHlsResult.failure(
          denied: segmentOutcome == _YoutubeProbeOutcome.denied,
          unavailable: segmentOutcome == _YoutubeProbeOutcome.unavailable,
        );
      }
      return _YoutubeHlsResult(playback: _playbackFromUrl(audioUrl, headers));
    } on MusicFeedException catch (error) {
      return _YoutubeHlsResult.failure(
        denied: error.code != 'NETWORK' && error.code != 'TIMEOUT',
        unavailable: error.code == 'NETWORK' || error.code == 'TIMEOUT',
      );
    } catch (_) {
      return const _YoutubeHlsResult.failure(unavailable: true);
    }
  }

  /// 播放诊断：用当前登录状态把每条线路真实跑一遍，输出可分享的纯文本。
  ///
  /// 只记录状态码、格式数量、探测字节数与媒体域名，不含 Cookie 与完整地址。
  /// 每条线路拿到可用媒体后立即停止，避免诊断本身耗时过长。
  Future<String> diagnosePlayback() async {
    final credential = _credential;
    final anonymousVisitor = await _visitorData();
    final stages = <String>[
      if (credential != null) ...[
        'web_creator',
        'web_embedded',
        'web_safari',
        'tv',
      ],
      'visionos',
      'ios_producer',
      'android_vr',
    ];
    final results = <YoutubeDiagnosticStage>[];
    for (final target in youtubeDiagnosticTargets) {
      for (final stage in stages) {
        final result = await _diagnoseStage(
          target,
          stage,
          credential,
          anonymousVisitor,
        );
        results.add(result);
        if (result.playable) break;
      }
    }
    return formatYoutubeDiagnostic(
      now: _now(),
      loggedIn: credential != null,
      hasVisitor: (anonymousVisitor ?? '').trim().isNotEmpty,
      stages: stages,
      results: results,
      signConfigured: _signConfigured,
      signReady: _signEnabled,
      signedCount: _solvedNsig.length + _solvedCipher.length,
    );
  }

  Future<YoutubeDiagnosticStage> _diagnoseStage(
    YoutubeDiagnosticTarget target,
    String stage,
    YoutubeCredential? credential,
    String? anonymousVisitor,
  ) async {
    _PlaybackAttempt? attempt;
    try {
      attempt = await _attemptForStage(
        stage,
        target.videoId,
        credential,
        anonymousVisitor,
      );
    } catch (_) {
      return YoutubeDiagnosticStage(
        target: target,
        stage: stage,
        error: '会话获取失败',
      );
    }
    if (attempt == null) {
      return YoutubeDiagnosticStage(
        target: target,
        stage: stage,
        skipped: true,
      );
    }
    Map<String, dynamic> root;
    try {
      root = await _requestPlayerRoot(target.videoId, attempt);
    } on MusicFeedException catch (failure) {
      return YoutubeDiagnosticStage(
        target: target,
        stage: stage,
        error: failure.code,
      );
    } catch (_) {
      return YoutubeDiagnosticStage(
        target: target,
        stage: stage,
        error: 'REQUEST_FAILED',
      );
    }
    final status = youtubeMap(root['playabilityStatus']);
    final streaming = youtubeMap(root['streamingData']);
    final headers = _playbackHeaders(attempt.profile);
    var directCount = 0;
    var cipherCount = 0;
    var drmCount = 0;
    String? firstDirect;
    String? hlsUrl;
    final probes = <YoutubeDiagnosticProbe>[];
    if (streaming != null) {
      hlsUrl = youtubeNormalizeMediaUrl(
        youtubeString(streaming['hlsManifestUrl']),
      );
      for (final key in const ['adaptiveFormats', 'formats']) {
        for (final raw in youtubeList(streaming[key]) ?? const <Object>[]) {
          final map = youtubeMap(raw);
          if (map == null) continue;
          final mime = youtubeString(map['mimeType']) ?? '';
          if (_hasDrmMarker(map['drm']) || _hasDrmMarker(map['licenseInfos'])) {
            drmCount += 1;
            continue;
          }
          final url = youtubeNormalizeMediaUrl(youtubeString(map['url']));
          if (url == null) {
            if ((youtubeString(map['signatureCipher']) ?? '').isNotEmpty) {
              cipherCount += 1;
            }
            continue;
          }
          if (!mime.startsWith('audio/') || _isHlsManifestUrl(url)) continue;
          directCount += 1;
          firstDirect ??= url;
        }
      }
    }
    var signApplied = false;
    if (firstDirect != null) {
      final fixed = await _applySignatures([
        _YoutubeMediaCandidate(
          url: firstDirect,
          bitrate: 0,
          priority: 0,
          hls: false,
        ),
      ], credential);
      signApplied = fixed.first.url != firstDirect;
      firstDirect = fixed.first.url;
      // 512 KB 有界探测：既能验证可播放，也能量出真实吞吐。
      probes.add(
        await _probeDetail('直链', firstDirect, headers, range: 'bytes=0-524287'),
      );
    }
    if (hlsUrl != null) {
      probes.addAll(await _diagnoseHlsProbes(hlsUrl, headers));
    }
    return YoutubeDiagnosticStage(
      target: target,
      stage: stage,
      playability: youtubeString(status?['status']) ?? '',
      reason: (youtubeString(status?['reason']) ?? '').trim(),
      directCount: directCount,
      cipherCount: cipherCount,
      drmCount: drmCount,
      hasHls: hlsUrl != null,
      hasSts: attempt.sts != null,
      signApplied: signApplied,
      probes: probes,
    );
  }

  Future<YoutubeDiagnosticProbe> _probeDetail(
    String label,
    String url,
    Map<String, String> headers, {
    String range = 'bytes=0-1023',
  }) async {
    final stopwatch = Stopwatch()..start();
    try {
      final response = await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: url,
          headers: {...headers, 'Range': range},
          timeout: timeout,
          // 直链探测会拉 512 KB 量速度，上限太紧会被误判成响应过大。
          maxBodyBytes: 1024 * 1024,
        ),
      );
      stopwatch.stop();
      return YoutubeDiagnosticProbe(
        label: label,
        url: url,
        status: response.status,
        bytes: response.bodyBytes?.length ?? response.body.length,
        contentType: (response.headers['content-type'] ?? '').trim(),
        elapsedMs: stopwatch.elapsedMilliseconds,
      );
    } on MusicFeedException catch (failure) {
      return YoutubeDiagnosticProbe(
        label: label,
        url: url,
        error: failure.code,
      );
    } catch (_) {
      return YoutubeDiagnosticProbe(
        label: label,
        url: url,
        error: 'REQUEST_FAILED',
      );
    }
  }

  /// 逐级记录 HLS：主清单、音频子清单、初始化片段与首个音频分片。
  Future<List<YoutubeDiagnosticProbe>> _diagnoseHlsProbes(
    String manifestUrl,
    Map<String, String> headers,
  ) async {
    final probes = <YoutubeDiagnosticProbe>[];
    final master = await _fetchManifest(manifestUrl, headers, 'HLS 主清单');
    probes.add(master.probe);
    final masterBody = master.body;
    if (!master.probe.ok || masterBody == null) return probes;
    final audioUrl = parseYoutubeHlsAudioUrl(masterBody, manifestUrl);
    if (audioUrl == null) return probes;
    final audio = await _fetchManifest(audioUrl, headers, 'HLS 音频子清单');
    probes.add(audio.probe);
    final mediaBody = audio.body;
    if (!audio.probe.ok || mediaBody == null) return probes;
    final targets = parseYoutubeHlsProbeTargets(mediaBody, audioUrl);
    if (targets.isEmpty) return probes;
    probes.add(
      await _probeDetail(
        'HLS 初始化片段',
        targets.first.url,
        headers,
        range: targets.first.range,
      ),
    );
    if (targets.length > 1) {
      probes.add(
        await _probeDetail(
          'HLS 首分片',
          targets[1].url,
          headers,
          range: targets[1].range,
        ),
      );
    }
    return probes;
  }

  Future<_ManifestFetch> _fetchManifest(
    String url,
    Map<String, String> headers,
    String label,
  ) async {
    try {
      final response = await _transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: url,
          headers: headers,
          timeout: timeout,
          maxBodyBytes: youtubeHtmlMaxBytes,
        ),
      );
      return _ManifestFetch(
        probe: YoutubeDiagnosticProbe(
          label: label,
          url: url,
          status: response.status,
          bytes: response.body.length,
          contentType: (response.headers['content-type'] ?? '').trim(),
          media: false,
        ),
        body: response.body,
      );
    } on MusicFeedException catch (failure) {
      return _ManifestFetch(
        probe: YoutubeDiagnosticProbe(
          label: label,
          url: url,
          error: failure.code,
        ),
      );
    } catch (_) {
      return _ManifestFetch(
        probe: YoutubeDiagnosticProbe(
          label: label,
          url: url,
          error: 'REQUEST_FAILED',
        ),
      );
    }
  }

  @override
  void reportPlaybackFailure(String streamUrl) {
    final url = streamUrl.trim();
    if (url.isEmpty) return;
    _failedMediaUrls[_mediaUrlKey(url)] = _now();
    while (_failedMediaUrls.length > 32) {
      final oldest = _failedMediaUrls.entries.reduce(
        (left, right) => left.value.isBefore(right.value) ? left : right,
      );
      _failedMediaUrls.remove(oldest.key);
    }
  }

  bool _isRecentlyFailed(String url) {
    final now = _now();
    _failedMediaUrls.removeWhere(
      (_, failedAt) => now.difference(failedAt) > const Duration(minutes: 10),
    );
    return _failedMediaUrls.containsKey(_mediaUrlKey(url));
  }

  String _mediaUrlKey(String url) => sha1.convert(utf8.encode(url)).toString();

  MusicFeedException _playabilityError(
    String state,
    Map<String, dynamic>? status,
    Map<String, dynamic> root,
  ) {
    final reason = youtubeString(status?['reason']) ?? '';
    final lower = reason.toLowerCase();
    final details = youtubeMap(root['videoDetails']);
    if (details?['isLive'] == true ||
        lower.contains('live stream') ||
        reason.contains('直播')) {
      return const MusicFeedException('UNSUPPORTED', '直播暂不支持播放');
    }
    final isBotCheck =
        lower.contains('not a bot') ||
        lower.contains("confirm you're not a bot") ||
        lower.contains('confirm you are not a bot') ||
        lower.contains('robot') ||
        reason.contains('机器人') ||
        reason.contains('不是机器人');
    if (isBotCheck) {
      return const MusicFeedException(
        'AUTH_REQUIRED',
        'YouTube 要求登录验证，请在平台登录管理粘贴 Cookie 后重试',
      );
    }
    if (state == 'LOGIN_REQUIRED') {
      if (lower.contains('age') ||
          lower.contains('confirm your age') ||
          reason.contains('年龄')) {
        return const MusicFeedException('UNSUPPORTED', '该视频有年龄限制，暂不支持播放');
      }
      return const MusicFeedException('AUTH_REQUIRED', '该视频需要登录后观看');
    }
    if (lower.contains('playback on other') ||
        lower.contains('watch this video on youtube') ||
        reason.contains('其他网站') ||
        reason.contains('嵌入')) {
      return const MusicFeedException(
        'UNSUPPORTED',
        '仅允许在 YouTube 站内播放，请切换播放线路后重试',
      );
    }
    if (lower.contains('member') ||
        reason.contains('会员') ||
        lower.contains('sponsor')) {
      return const MusicFeedException('UNSUPPORTED', '该视频需要频道会员，暂不支持播放');
    }
    if (lower.contains('private') || reason.contains('私享')) {
      return const MusicFeedException('UNSUPPORTED', '该视频为私享视频，暂不支持播放');
    }
    if (lower.contains('country') ||
        lower.contains('region') ||
        reason.contains('地区') ||
        reason.contains('国家')) {
      return const MusicFeedException('UNSUPPORTED', '该视频在当前地区不可用');
    }
    if (lower.contains('copyright') || reason.contains('版权')) {
      return const MusicFeedException('UNSUPPORTED', '该视频已下架或存在版权限制');
    }
    if (lower.contains('premiere') ||
        lower.contains('upcoming') ||
        reason.contains('首播')) {
      return const MusicFeedException('UNSUPPORTED', '首播视频暂不支持播放');
    }
    if (state == 'ERROR') {
      return const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
    }
    return MusicFeedException(
      'UNSUPPORTED',
      reason.isNotEmpty && reason.length <= 40 ? reason : '该视频暂不支持播放',
    );
  }

  DateTime? _expiryFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final expire = int.tryParse(uri.queryParameters['expire'] ?? '');
    if (expire != null && expire > 0) {
      return DateTime.fromMillisecondsSinceEpoch(expire * 1000);
    }
    final match = RegExp(r'/expire/(\d+)').firstMatch(uri.path);
    final pathExpire = int.tryParse(match?.group(1) ?? '');
    if (pathExpire == null || pathExpire <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(pathExpire * 1000);
  }

  Future<void> _ensurePlaylistPool({required bool refresh}) async {
    if (!refresh && _playlistPoolLoaded) return;
    final pending = _playlistPoolLoading;
    if (pending != null) return pending;
    final future = _loadPlaylistPool();
    _playlistPoolLoading = future;
    try {
      await future;
    } finally {
      if (identical(_playlistPoolLoading, future)) _playlistPoolLoading = null;
    }
  }

  Future<void> _loadPlaylistPool() async {
    final identity = await _identityStore.load();
    final rotation = identity.rotation;
    try {
      await _identityStore.advanceRotation();
    } catch (_) {
      // 轮换计数写入失败不影响本次加载
    }
    final queries = <String>[];
    for (var i = 0; i < 2; i += 1) {
      queries.add(
        youtubePlaylistQueries[(rotation + i) % youtubePlaylistQueries.length],
      );
    }
    final items = <YoutubePlaylist>[];
    final seen = <String>{};
    Object? lastError;
    for (final query in queries) {
      try {
        final page = await _searchPlaylistsPage(query);
        for (final playlist in page) {
          if (seen.add(playlist.id)) items.add(playlist);
        }
      } catch (error) {
        lastError = error;
      }
    }
    if (items.isEmpty) {
      final error = lastError;
      if (error is MusicFeedException) throw error;
      throw const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
    }
    _playlistPool = List.unmodifiable(_rotatePlaylists(items, rotation * 8));
    _playlistPoolLoaded = true;
  }

  List<YoutubePlaylist> _rotatePlaylists(
    List<YoutubePlaylist> items,
    int start,
  ) {
    if (items.isEmpty) return const [];
    final offset = start % items.length;
    if (offset == 0) return items;
    return [...items.sublist(offset), ...items.sublist(0, offset)];
  }

  @override
  Future<MusicFeedPlaylistPage> fetchPlaylists({
    int offset = 0,
    int limit = 20,
  }) async {
    final size = limit.clamp(1, 20);
    await _ensurePlaylistPool(refresh: offset == 0);
    final total = _playlistPool.length;
    final start = offset.clamp(0, total);
    final end = (start + size).clamp(0, total);
    return MusicFeedPlaylistPage(
      items: [
        for (final playlist in _playlistPool.sublist(start, end))
          playlist.toPlaylist(),
      ],
      hasMore: end < total,
      nextOffset: end,
    );
  }

  @override
  Future<MusicFeedPlaylistPage> searchPlaylists(
    String query, {
    int offset = 0,
    int limit = 20,
    String? cursor,
  }) async {
    final keyword = query.trim();
    if (keyword.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入搜索关键词');
    }
    final root = await _postPublic('search', {
      'query': keyword,
      'params': youtubePlaylistSearchParams,
      if (cursor != null && cursor.isNotEmpty) 'continuation': cursor,
    });
    final items = parseYoutubePlaylists(root);
    final nextCursor = parseYoutubeContinuation(root);
    return MusicFeedPlaylistPage(
      items: [for (final playlist in items) playlist.toPlaylist()],
      hasMore: nextCursor != null,
      nextOffset: offset + items.length,
      nextCursor: nextCursor,
    );
  }

  @override
  Future<MusicFeedPlaylistTrackPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) async {
    final id = playlistId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单标识不能为空');
    }
    final root = await _postPublic('browse', {
      if (cursor != null && cursor.isNotEmpty)
        'continuation': cursor
      else
        'browseId': 'VL$id',
    });
    final videos = parseYoutubeVideos(root, includeLive: true);
    final nextCursor = parseYoutubeContinuation(root);
    return MusicFeedPlaylistTrackPage(
      items: [for (final video in videos) video.toFeedItem()],
      hasMore: nextCursor != null,
      nextOffset: offset + videos.length,
      nextCursor: nextCursor,
    );
  }

  @override
  Future<MusicFeedChartPage> fetchCharts() async {
    return MusicFeedChartPage(
      items: [
        for (final chart in youtubeChartDefinitions)
          MusicFeedChart(
            id: chart.id,
            title: chart.title,
            coverHeaders: youtubeCoverHeaders,
            description: chart.description,
          ),
      ],
    );
  }

  @override
  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  }) async {
    final definition = youtubeChartById(chartId.trim());
    if (definition == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'YouTube 榜单标识无效');
    }
    final size = limit.clamp(1, 100);
    final buffer = _chartBuffers.putIfAbsent(
      definition.id,
      _YoutubeChartBuffer.new,
    );
    if (offset == 0) {
      buffer.reset();
    }
    if (!buffer.started) {
      final root = await _postPublic('search', {'query': definition.query});
      _appendChartPage(buffer, root);
    }
    while (!buffer.exhausted &&
        buffer.videos.length < offset + size &&
        buffer.pages < 8) {
      final cursor = buffer.nextCursor;
      if (cursor == null || cursor.isEmpty) {
        buffer.exhausted = true;
        break;
      }
      final root = await _postPublic('search', {'continuation': cursor});
      _appendChartPage(buffer, root);
    }
    final total = buffer.exhausted ? buffer.videos.length : null;
    final start = offset.clamp(0, buffer.videos.length);
    final end = (start + size).clamp(0, buffer.videos.length);
    final slice = buffer.videos.sublist(start, end);
    final hasMore =
        end < buffer.videos.length ||
        (!buffer.exhausted &&
            buffer.nextCursor != null &&
            buffer.nextCursor!.isNotEmpty);
    final cover = buffer.videos.isNotEmpty
        ? buffer.videos.first.coverUrl
        : null;
    return MusicFeedChartTrackPage(
      items: [for (final video in slice) video.toFeedItem()],
      hasMore: hasMore,
      nextOffset: end,
      chart: MusicFeedChart(
        id: definition.id,
        title: definition.title,
        coverUrl: cover,
        coverHeaders: youtubeCoverHeaders,
        trackCount: total,
        description: definition.description,
      ),
    );
  }

  void _appendChartPage(_YoutubeChartBuffer buffer, Map<String, dynamic> root) {
    buffer.started = true;
    final seen = {for (final video in buffer.videos) video.videoId};
    for (final video in parseYoutubeVideos(root)) {
      if (seen.add(video.videoId)) buffer.videos.add(video);
    }
    final cursor = parseYoutubeContinuation(root);
    buffer.nextCursor = cursor;
    buffer.pages += 1;
    if (cursor == null || cursor.isEmpty) buffer.exhausted = true;
  }

  @override
  Future<void> close() async {
    _pool.clear();
    _playlistPool = const [];
    _playlistPoolLoaded = false;
    _playlistPoolLoading = null;
    _poolLoading = null;
    _visitorDataCache = null;
    _loggedInSession = null;
    _loggedInSessionKey = '';
    _tvSession = null;
    _tvSessionKey = '';
    _embedSessions.clear();
    _signatureTimestamps.clear();
    _failedMediaUrls.clear();
    _solvedNsig.clear();
    _solvedCipher.clear();
    _signBlockedUntil = null;
    _playerBlockedUntil = null;
    _playerBlockedKey = '';
    _chartBuffers.clear();
    if (_ownsTransport) await _transport.close();
  }
}

bool _isPlayableMediaContentType(String contentType) {
  final mime = contentType.split(';').first.trim().toLowerCase();
  if (mime.isEmpty) return true;
  return mime.startsWith('audio/') ||
      mime == 'video/mp2t' ||
      mime == 'video/mp4' ||
      mime == 'application/octet-stream' ||
      mime == 'application/ogg' ||
      mime == 'application/vnd.apple.mpegurl' ||
      mime == 'application/x-mpegurl';
}

class _YoutubeMediaCandidate {
  const _YoutubeMediaCandidate({
    required this.url,
    required this.bitrate,
    required this.priority,
    required this.hls,
    this.signature = '',
    this.signatureParam = 'signature',
    this.signed = false,
  });

  final String url;
  final int bitrate;
  final int priority;
  final bool hls;

  /// `signatureCipher` 里的 `s`：需要执行播放器 JS 才能换出可播放地址。
  /// 直链与 HLS 为空；为空时 `url` 已经可以直接探测。
  final String signature;

  /// `s` 解出后写回查询串的参数名（`signatureCipher` 的 `sp`，默认 `signature`）。
  final String signatureParam;

  /// 地址已经过签名服务处理（`s` 已解密、`n` 已换值），可以直接探测。
  final bool signed;

  bool get needsSignature => !hls && signature.isNotEmpty;

  String get nsigChallenge {
    if (hls) return '';
    return Uri.tryParse(url)?.queryParameters['n'] ?? '';
  }

  bool get needsNsig => nsigChallenge.isNotEmpty;

  /// 是否还需要签名服务（`s` 解密或未解 `n`）。
  bool get needsSign => !hls && !signed && (needsSignature || needsNsig);

  _YoutubeMediaCandidate withUrl(String value) => _YoutubeMediaCandidate(
    url: value,
    bitrate: bitrate,
    priority: priority,
    hls: hls,
    signature: '',
    signatureParam: signatureParam,
    signed: true,
  );
}

class _YoutubePlaybackExtraction {
  const _YoutubePlaybackExtraction({
    required this.candidates,
    required this.sawDrm,
  });

  final List<_YoutubeMediaCandidate> candidates;
  final bool sawDrm;
}

enum _YoutubeProbeOutcome { playable, denied, unavailable }

/// 诊断用：一次清单请求的探测结果与响应体。
class _ManifestFetch {
  const _ManifestFetch({required this.probe, this.body});

  final YoutubeDiagnosticProbe probe;
  final String? body;
}

class _YoutubePlaybackProbe {
  bool hadCandidate = false;
  bool sawDrm = false;
  bool denied = false;
  bool unavailable = false;

  /// 有候选需要签名服务，但这次没能换出可播放地址。
  bool signatureRequired = false;
}

/// `signatureCipher` 解析结果：`url` 是未解密的媒体地址，`challenge` 是 `s`。
class _YoutubeSignatureCipher {
  const _YoutubeSignatureCipher({
    required this.url,
    required this.challenge,
    required this.param,
  });

  final String url;
  final String challenge;
  final String param;
}

class _YoutubeSignatureResult {
  const _YoutubeSignatureResult({
    this.urls = const {},
    this.ciphers = const {},
  });

  /// 原始地址 → 解完 `n` 的地址。
  final Map<String, String> urls;

  /// `s` 挑战 → 解完 `s`（顺带 `n`）的完整地址。
  final Map<String, String> ciphers;
}

class _YoutubeHlsResult {
  const _YoutubeHlsResult({this.playback})
    : drm = false,
      denied = false,
      unavailable = false;

  const _YoutubeHlsResult.failure({
    this.drm = false,
    this.denied = false,
    this.unavailable = false,
  }) : playback = null;

  final MusicFeedPlayback? playback;
  final bool drm;
  final bool denied;
  final bool unavailable;
}

class _PlaybackAttempt {
  const _PlaybackAttempt({
    required this.profile,
    this.cookie = '',
    this.auth = false,
    this.visitorData = '',
    this.clientContext,
    this.extraContext,
    this.bootstrapLoggedIn = false,
    this.sessionIndex = 0,
    this.delegatedSessionId,
    this.clientVersionOverride,
    this.apiKeyOverride,
    this.sts,
    this.encryptedHostFlags = '',
  });

  final YoutubeClientProfile profile;
  final String cookie;
  final bool auth;
  final String visitorData;
  final Map<String, dynamic>? clientContext;
  final Map<String, dynamic>? extraContext;
  final bool bootstrapLoggedIn;
  final int sessionIndex;
  final String? delegatedSessionId;
  final String? clientVersionOverride;
  final String? apiKeyOverride;
  final int? sts;
  final String encryptedHostFlags;
}

class _YoutubeChartBuffer {
  final List<YoutubeVideo> videos = [];
  String? nextCursor;
  bool exhausted = false;
  bool started = false;
  int pages = 0;

  void reset() {
    videos.clear();
    nextCursor = null;
    exhausted = false;
    started = false;
    pages = 0;
  }
}
