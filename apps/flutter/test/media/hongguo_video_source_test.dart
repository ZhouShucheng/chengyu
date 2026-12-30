import 'package:chengyu_app/capabilities/video_feed/sources/hongguo/hongguo_api.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openhongguo/openhongguo.dart';

void main() {
  test('推荐分页映射并过滤已出现条目', () async {
    final api = _FakeApi();
    final source = HongguoVideoFeedSource(
      apiFactory: () async => api,
      preparer: _FakePreparer(),
      supported: true,
    );

    final page = await source.fetchRecommendations(
      const VideoFeedQuery(limit: 2, excludeIds: ['s1']),
    );

    expect(page.items.map((item) => item.id), ['s2', 's3']);
    expect(page.items.first.sourceId, 'hongguo');
    expect(page.items.first.totalEpisodes, 30);
    expect(page.nextCursor, 'cursor-1');
    expect(page.hasMore, isTrue);
    await source.close();
  });

  test('搜索、详情与分集映射', () async {
    final api = _FakeApi();
    final source = HongguoVideoFeedSource(
      apiFactory: () async => api,
      preparer: _FakePreparer(),
      supported: true,
    );

    final search = await source.search('测试');
    expect(search.items.single.title, '测试短剧');
    final detail = await source.fetchSeries('s1');
    expect(detail.totalEpisodes, 2);
    expect(detail.episodes.map((item) => item.title), ['第1集', '第2集']);
    expect(detail.episodes.first.location, isNull);
    await source.close();
  });

  test('播放解析选 720P、带内容密钥预处理并返回分集表', () async {
    final api = _FakeApi();
    final preparer = _FakePreparer();
    final source = HongguoVideoFeedSource(
      apiFactory: () async => api,
      preparer: preparer,
      supported: true,
    );

    final playback = await source.resolvePlayback('s1', 0);

    expect(playback.location?.value, '/tmp/hongguo-clear.mp4');
    expect(playback.totalEpisodes, 2);
    expect(playback.episodes?.length, 2);
    expect(playback.qualities.map((item) => item.label), [
      '360P',
      '720P',
      '1080P',
    ]);
    expect(playback.qualities.where((item) => item.selected).single.id, '720p');
    expect(preparer.request?.keyHex, '00112233445566778899aabbccddeeff');
    expect(preparer.request?.url, 'https://cdn.example/720.mp4');
    await source.close();
  });

  test('可在请求中指定清晰度', () async {
    final api = _FakeApi();
    final preparer = _FakePreparer();
    final source = HongguoVideoFeedSource(
      apiFactory: () async => api,
      preparer: preparer,
      supported: true,
    );

    final playback = await source.resolvePlayback('s1', 1, qualityId: '1080p');

    expect(preparer.request?.url, 'https://cdn.example/1080.mp4');
    expect(
      playback.qualities.where((item) => item.selected).single.id,
      '1080p',
    );
    await source.close();
  });

  test('未支持平台直接返回可读错误', () async {
    final source = HongguoVideoFeedSource(
      apiFactory: () async => _FakeApi(),
      preparer: _FakePreparer(),
      supported: false,
    );

    expect(
      () => source.search('测试'),
      throwsA(
        isA<VideoFeedException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED_PLATFORM',
        ),
      ),
    );
    await source.close();
  });

  test('同档位重复流按编码去重并释放预处理器', () async {
    final api = _FakeApi(duplicate720: true);
    final preparer = _FakePreparer();
    final source = HongguoVideoFeedSource(
      apiFactory: () async => api,
      preparer: preparer,
      supported: true,
    );

    final playback = await source.resolvePlayback('s1', 0);
    expect(
      playback.qualities.where((item) => item.shortSide == 720),
      hasLength(1),
    );
    expect(
      playback.qualities.where((item) => item.shortSide == 720).single.codec,
      'avc1',
    );
    await source.close();
    expect(preparer.disposed, isTrue);
  });
}

class _FakePreparer implements RemoteVideoPreparer {
  RemoteVideoRequest? request;
  bool disposed = false;

  @override
  bool get supported => true;

  @override
  Future<PreparedRemoteVideo> prepare(RemoteVideoRequest request) async {
    this.request = request;
    request.onProgress?.call(1);
    return const PreparedRemoteVideo(
      path: '/tmp/hongguo-clear.mp4',
      sizeBytes: 1234,
    );
  }

  @override
  void dispose() {
    disposed = true;
  }

  @override
  Future<void> clear() async {}
}

class _FakeApi implements HongguoApi {
  _FakeApi({this.duplicate720 = false});

  final bool duplicate720;
  @override
  Future<PagedResult<SeriesSummary>> discover(DiscoverOptions options) async {
    return const PagedResult(
      items: [
        SeriesSummary(id: 's1', title: '第一部', episodeCount: 40),
        SeriesSummary(id: 's2', title: '第二部', episodeCount: 30),
        SeriesSummary(id: 's3', title: '第三部', episodeCount: 20),
      ],
      cursor: 'cursor-1',
      hasMore: true,
    );
  }

  @override
  Future<PagedResult<SeriesSummary>> search(
    String query,
    SearchOptions options,
  ) async {
    return const PagedResult(
      items: [SeriesSummary(id: 's1', title: '测试短剧', episodeCount: 2)],
      cursor: '4',
      hasMore: true,
    );
  }

  @override
  Future<Series> getSeries(String seriesId) async {
    return const Series(
      id: 's1',
      title: '测试短剧',
      description: '简介',
      coverUrl: 'https://img.example/cover.jpg',
      episodeCount: 2,
    );
  }

  @override
  Future<PagedResult<Episode>> listEpisodes(
    String seriesId,
    EpisodeOptions options,
  ) async {
    return const PagedResult(
      items: [
        Episode(id: 'e1', number: 1, title: '第1集', playable: true),
        Episode(id: 'e2', number: 2, title: '第2集', playable: true),
      ],
      hasMore: false,
    );
  }

  @override
  Future<PlaybackResult> resolvePlayback(String episodeId) async {
    return PlaybackResult(
      playback: Playback(
        episodeId: 'e1',
        protected: true,
        durationSeconds: 83,
        streams: [
          const VideoStream(
            definition: '360p',
            width: 642,
            height: 360,
            codec: 'bytevc1',
            url: 'https://cdn.example/360.mp4',
            protected: true,
            encryption: 'cenc-aes-ctr',
          ),
          const VideoStream(
            definition: '720p',
            width: 1282,
            height: 720,
            codec: 'bytevc1',
            url: 'https://cdn.example/720.mp4',
            protected: true,
            encryption: 'cenc-aes-ctr',
          ),
          if (duplicate720)
            const VideoStream(
              definition: '720p',
              width: 1282,
              height: 720,
              codec: 'avc1',
              url: 'https://cdn.example/720-avc.mp4',
              protected: true,
              encryption: 'cenc-aes-ctr',
            ),
          const VideoStream(
            definition: '1080p',
            width: 1924,
            height: 1080,
            codec: 'bytevc1',
            url: 'https://cdn.example/1080.mp4',
            protected: true,
            encryption: 'cenc-aes-ctr',
          ),
        ],
      ),
      contentKey: const ContentKey(key: '00112233445566778899aabbccddeeff'),
    );
  }

  @override
  Future<ShortRanking> shortRank(ShortRankQuery query) async =>
      const ShortRanking();

  @override
  Future<List<FilterRow>> shortFilterPanel(String genre) async => const [];

  @override
  Future<ShortFilterPage> shortFilter(ShortFilterQuery query) async =>
      const ShortFilterPage();

  @override
  Future<void> close() async {}
}
