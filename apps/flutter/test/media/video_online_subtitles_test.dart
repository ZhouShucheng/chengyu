import 'dart:convert';

import 'package:chengyu_app/capabilities/subtitle_online/subtitle_online.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_online_subtitles.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransport implements SubtitleHttpTransport {
  final List<SubtitleHttpRequest> requests = [];
  Future<SubtitleHttpResponse> Function(SubtitleHttpRequest request)? handler;
  bool closed = false;

  @override
  Future<SubtitleHttpResponse> send(SubtitleHttpRequest request) async {
    requests.add(request);
    final callback = handler;
    if (callback == null) return const SubtitleHttpResponse(status: 404);
    return callback(request);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

SubtitleHttpResponse _json(int status, Object body) =>
    SubtitleHttpResponse(status: status, bytes: utf8.encode(jsonEncode(body)));

void main() {
  test('查询构建：片名、S/E、年份、片源 token 与语言', () {
    final settings = const VideoOnlineSubtitleSettings(preferredLanguage: 'en');
    final query = buildOnlineSubtitleQuery(
      title: '测试剧',
      fileName: 'Test.Show.S02E03.2024.1080p.WEB-DL.x264.mkv',
      settings: settings,
    );
    expect(query.season, 2);
    expect(query.episode, 3);
    expect(query.year, 2024);
    expect(query.languages, ['en']);
    expect(query.releaseTokens, contains('test'));
    expect(query.releaseTokens, contains('web'));
    expect(query.releaseTokens, isNot(contains('1080')));
    expect(query.toQueryParameters()['languages'], 'en');
    expect(query.toQueryParameters()['season_number'], '2');
    expect(query.toQueryParameters()['episode_number'], '3');
    expect(query.toQueryParameters()['year'], '2024');
    expect(query.toQueryParameters()['query'], contains('测试剧'));

    final zh = buildOnlineSubtitleQuery(
      title: '电影',
      fileName: 'movie.2023.mkv',
      settings: const VideoOnlineSubtitleSettings(),
    );
    expect(zh.toQueryParameters()['languages'], 'zh-cn,zh-tw,zh');
  });

  test('OpenSubtitles 官方接口搜索解析与鉴权头，失败来源不阻塞自定义源', () async {
    final transport = _FakeTransport();
    transport.handler = (request) async {
      if (request.url.startsWith(openSubtitlesApiBase)) {
        expect(request.headers['Api-Key'], 'key-1');
        expect(request.headers['Authorization'], 'Bearer tok-1');
        expect(request.headers['User-Agent'], isNotNull);
        return _json(200, {
          'data': [
            {
              'attributes': {
                'language': 'zh-cn',
                'release': 'Show.S01E02.WEB-DL',
                'download_count': 120,
                'feature_details': {
                  'title': '测试剧',
                  'season_number': 1,
                  'episode_number': 2,
                  'year': 2024,
                },
                'files': [
                  {'file_id': 77, 'file_name': 'show.s01e02.srt'},
                ],
              },
            },
            // 缺少 file_id 的条目忽略
            {
              'attributes': {'language': 'zh'},
            },
          ],
        });
      }
      return _json(200, {
        'results': [
          {
            'id': 1,
            'title': '测试剧',
            'language': 'zh',
            'season': 1,
            'episode': 2,
            'year': 2024,
            'release': 'Show.S01E02.WEB-DL',
            'file_name': 'custom.srt',
            'format': 'srt',
            'downloads': 999,
            'url': 'https://sub.example.com/files/custom.srt',
          },
          // 跨域地址被过滤
          {
            'id': 2,
            'file_name': 'bad.srt',
            'url': 'https://evil.example.com/bad.srt',
          },
          // 非 https 被过滤
          {
            'id': 3,
            'file_name': 'insecure.srt',
            'url': 'http://sub.example.com/insecure.srt',
          },
          // 不支持格式被过滤
          {
            'id': 4,
            'file_name': 'readme.txt',
            'format': 'txt',
            'url': 'https://sub.example.com/readme.txt',
          },
        ],
      });
    };
    final service = OnlineSubtitleSearchService(transport: transport);
    addTearDown(service.close);
    final query = OnlineSubtitleQuery(
      title: '测试剧',
      fileName: 'Show.S01E02.WEB-DL.mkv',
      languages: const ['zh-cn'],
      season: 1,
      episode: 2,
      year: 2024,
      releaseTokens: const ['show', 'web', 'dl'],
    );
    final settings = const VideoOnlineSubtitleSettings(
      preferredLanguage: 'zh-cn',
      customSourceName: '自定义源',
      customSourceUrl: 'https://sub.example.com/api/search?type=movie',
    );
    final outcome = await service.search(
      query: query,
      settings: settings,
      secrets: const {
        openSubtitlesApiKeySecret: 'key-1',
        openSubtitlesTokenSecret: 'tok-1',
        customSubtitleTokenSecret: 'custom-tok',
      },
    );
    expect(outcome.statuses, hasLength(2));
    expect(
      outcome.statuses.every(
        (status) => status.state == OnlineSubtitleSourceState.success,
      ),
      isTrue,
    );
    expect(outcome.results.map((result) => result.fileName).toSet(), {
      'show.s01e02.srt',
      'custom.srt',
    });
    final customRequest = transport.requests.last;
    expect(customRequest.headers['Authorization'], 'Bearer custom-tok');
    expect(customRequest.url, contains('type=movie'));
    expect(customRequest.url, contains('season_number=1'));
    expect(transport.requests.first.headers['Api-Key'], 'key-1');
    final openResult = outcome.results.singleWhere(
      (result) => result.sourceId == 'opensubtitles',
    );
    expect(openResult.sourceId, 'opensubtitles');
    expect(openResult.fileId, '77');
    expect(openResult.format, 'srt');
  });

  test('缺少 API Key 时官方源失败，自定义源仍可返回；无源返回空状态', () async {
    final transport = _FakeTransport();
    transport.handler = (request) async => _json(200, [
      {
        'id': 'a',
        'file_name': 'sub.vtt',
        'url': 'https://sub.example.com/sub.vtt',
      },
    ]);
    final service = OnlineSubtitleSearchService(transport: transport);
    final query = const OnlineSubtitleQuery(title: '测试');
    final customOnly = await service.search(
      query: query,
      settings: const VideoOnlineSubtitleSettings(
        customSourceUrl: 'https://sub.example.com/search',
      ),
      secrets: const {},
    );
    expect(customOnly.statuses, hasLength(2));
    final openStatus = customOnly.statuses.singleWhere(
      (status) => status.sourceId == 'opensubtitles',
    );
    expect(openStatus.state, OnlineSubtitleSourceState.failure);
    expect(openStatus.message, contains('API Key'));
    expect(
      customOnly.statuses
          .singleWhere((status) => status.sourceId == 'custom')
          .state,
      OnlineSubtitleSourceState.success,
    );

    final both = await service.search(
      query: query,
      settings: const VideoOnlineSubtitleSettings(
        openSubtitlesEnabled: false,
        customSourceUrl: 'https://sub.example.com/search',
      ),
      secrets: const {},
    );
    expect(both.statuses.single.label, 'sub.example.com');
    expect(both.results.single.fileName, 'sub.vtt');

    final none = await service.search(
      query: query,
      settings: const VideoOnlineSubtitleSettings(openSubtitlesEnabled: false),
      secrets: const {},
    );
    expect(none.statuses, isEmpty);
    expect(none.results, isEmpty);
  });

  test('排序优先级：语言 > 季集 > 年份 > 片源 token > 下载量', () {
    OnlineSubtitleResult r({
      required String id,
      String language = 'zh',
      int? season,
      int? episode,
      int? year,
      String release = '',
      int downloads = 0,
    }) => OnlineSubtitleResult(
      id: id,
      sourceId: 'custom',
      sourceLabel: 'x',
      title: 't',
      language: language,
      season: season,
      episode: episode,
      year: year,
      releaseName: release,
      downloads: downloads,
    );
    final results = [
      r(id: 'wrong-lang', language: 'fr', season: 1, episode: 2, year: 2024),
      r(
        id: 'match-ep',
        season: 1,
        episode: 2,
        year: 2024,
        release: 'show web dl',
        downloads: 10,
      ),
      r(
        id: 'wrong-ep',
        season: 1,
        episode: 9,
        year: 2024,
        release: 'show web dl',
      ),
      r(id: 'lang-popular', language: 'zh-cn', downloads: 50000),
    ];
    final query = const OnlineSubtitleQuery(
      title: 't',
      languages: ['zh'],
      season: 1,
      episode: 2,
      year: 2024,
      releaseTokens: ['show', 'web', 'dl'],
    );
    sortOnlineSubtitleResults(results, query);
    expect(results.map((result) => result.id).toList(), [
      'match-ep',
      'wrong-ep',
      'lang-popular',
      'wrong-lang',
    ]);
  });

  test('OpenSubtitles 与自定义源下载校验及大小限制', () async {
    final transport = _FakeTransport();
    transport.handler = (request) async {
      if (request.method == 'POST') {
        expect(request.url, '$openSubtitlesApiBase/download');
        expect(jsonDecode(request.body!), {'file_id': 77});
        return _json(200, {'link': 'https://cdn.example.com/file.srt'});
      }
      if (request.url == 'https://cdn.example.com/file.srt') {
        return SubtitleHttpResponse(
          status: 200,
          bytes: utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nok\n'),
        );
      }
      if (request.url == 'https://sub.example.com/files/custom.srt') {
        expect(request.headers['Authorization'], 'Bearer custom-tok');
        return SubtitleHttpResponse(status: 200, bytes: utf8.encode('custom'));
      }
      if (request.url == 'https://sub.example.com/empty.srt') {
        return const SubtitleHttpResponse(status: 200, bytes: []);
      }
      if (request.url == 'https://sub.example.com/redirect.srt') {
        return const SubtitleHttpResponse(status: 302);
      }
      return const SubtitleHttpResponse(status: 404);
    };
    final service = OnlineSubtitleSearchService(transport: transport);
    final settings = const VideoOnlineSubtitleSettings(
      openSubtitlesEnabled: false,
      customSourceUrl: 'https://sub.example.com/search',
    );
    final secrets = const {
      openSubtitlesApiKeySecret: 'key-1',
      customSubtitleTokenSecret: 'custom-tok',
    };
    final openResult = const OnlineSubtitleResult(
      id: 'opensubtitles:77',
      sourceId: 'opensubtitles',
      sourceLabel: 'OpenSubtitles',
      title: 't',
      language: 'zh',
      fileId: '77',
    );
    final openBytes = await service.download(
      openResult,
      settings: settings,
      secrets: secrets,
    );
    expect(utf8.decode(openBytes), contains('ok'));

    final customResult = const OnlineSubtitleResult(
      id: 'custom:1',
      sourceId: 'custom',
      sourceLabel: 'custom',
      title: 't',
      language: 'zh',
      url: 'https://sub.example.com/files/custom.srt',
    );
    expect(
      utf8.decode(
        await service.download(
          customResult,
          settings: settings,
          secrets: secrets,
        ),
      ),
      'custom',
    );
    for (final url in [
      'https://evil.example.com/file.srt',
      'http://sub.example.com/file.srt',
    ]) {
      await expectLater(
        service.download(
          OnlineSubtitleResult(
            id: 'bad',
            sourceId: 'custom',
            sourceLabel: 'custom',
            title: 't',
            language: 'zh',
            url: url,
          ),
          settings: settings,
          secrets: secrets,
        ),
        throwsA(isA<OnlineSubtitleException>()),
      );
    }
    await expectLater(
      service.download(
        const OnlineSubtitleResult(
          id: 'empty',
          sourceId: 'custom',
          sourceLabel: 'custom',
          title: 't',
          language: 'zh',
          url: 'https://sub.example.com/empty.srt',
        ),
        settings: settings,
        secrets: secrets,
      ),
      throwsA(isA<OnlineSubtitleException>()),
    );
    await expectLater(
      service.download(
        const OnlineSubtitleResult(
          id: 'badfmt',
          sourceId: 'custom',
          sourceLabel: 'custom',
          title: 't',
          language: 'zh',
          format: 'txt',
          url: 'https://sub.example.com/redirect.srt',
        ),
        settings: settings,
        secrets: secrets,
      ),
      throwsA(isA<OnlineSubtitleException>()),
    );
  });

  test('自定义源 URL 非 HTTPS 时在偏好层丢弃', () {
    final settings = const VideoOnlineSubtitleSettings().copyWith(
      customSourceUrl: 'http://example.com/a',
    );
    expect(settings.customSourceUrl, isEmpty);
    final https = settings.copyWith(customSourceUrl: ' https://example.com/a ');
    expect(https.customSourceUrl, 'https://example.com/a');
  });
}
