import 'dart:convert';
import 'dart:math' as math;

import '../../../capabilities/subtitle_online/subtitle_online.dart';
import 'video_models.dart';

const String openSubtitlesApiKeySecret =
    'video_online_subtitles_opensubtitles_api_key';
const String openSubtitlesTokenSecret =
    'video_online_subtitles_opensubtitles_token';
const String customSubtitleTokenSecret = 'video_online_subtitles_custom_token';

const String openSubtitlesApiBase = 'https://api.opensubtitles.com/api/v1';

/// 在线字幕搜索条件。
class OnlineSubtitleQuery {
  const OnlineSubtitleQuery({
    required this.title,
    this.fileName = '',
    this.languages = const ['zh'],
    this.season,
    this.episode,
    this.year,
    this.releaseTokens = const [],
  });

  final String title;
  final String fileName;
  final List<String> languages;
  final int? season;
  final int? episode;
  final int? year;
  final List<String> releaseTokens;

  String get primaryLanguage => languages.isEmpty ? 'zh' : languages.first;

  String get languageParameter {
    if (languages.length == 1 && languages.first == 'zh') {
      return 'zh-cn,zh-tw,zh';
    }
    return languages.join(',');
  }

  Map<String, String> toQueryParameters() => {
    'query': [
      title.trim(),
      if (fileName.trim().isNotEmpty && fileName.trim() != title.trim())
        fileName.trim(),
    ].where((part) => part.isNotEmpty).join(' '),
    'languages': languageParameter,
    if (season != null) 'season_number': '$season',
    if (episode != null) 'episode_number': '$episode',
    if (season != null) 'season': '$season',
    if (episode != null) 'episode': '$episode',
    if (year != null) 'year': '$year',
  };
}

OnlineSubtitleQuery buildOnlineSubtitleQuery({
  required String title,
  String? fileName,
  required VideoOnlineSubtitleSettings settings,
  int? season,
  int? episode,
  int? year,
}) {
  final sourceName = (fileName ?? '').trim().isNotEmpty
      ? fileName!.trim()
      : title.trim();
  final seasonEpisode = RegExp(r'[Ss](\d{1,2})[ ._-]*[Ee](\d{1,3})')
      .firstMatch(sourceName);
  final parsedSeason =
      season ??
      (seasonEpisode == null ? null : int.tryParse(seasonEpisode.group(1)!));
  final parsedEpisode =
      episode ??
      (seasonEpisode == null ? null : int.tryParse(seasonEpisode.group(2)!));
  final yearMatch = RegExp(r'(19|20)\d{2}').firstMatch(sourceName);
  final parsedYear = year ?? int.tryParse(yearMatch?.group(0) ?? '');
  final tokens = <String>[];
  final seen = <String>{};
  for (final raw in sourceName.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
    if (raw.length < 2) continue;
    if (RegExp(r'^(19|20)\d{2}$').hasMatch(raw)) continue;
    if (RegExp(r'^s\d{1,2}e\d{1,3}$').hasMatch(raw)) continue;
    if (RegExp(r'^\d+$').hasMatch(raw) && raw != '1080' && raw != '720') {
      continue;
    }
    if (seen.add(raw)) tokens.add(raw);
  }
  final language = settings.preferredLanguage.trim().isEmpty
      ? 'zh'
      : settings.preferredLanguage.trim();
  return OnlineSubtitleQuery(
    title: title.trim(),
    fileName: sourceName,
    languages: [language],
    season: parsedSeason,
    episode: parsedEpisode,
    year: parsedYear,
    releaseTokens: tokens,
  );
}

enum OnlineSubtitleSourceState { searching, success, failure }

class OnlineSubtitleSourceStatus {
  const OnlineSubtitleSourceStatus({
    required this.sourceId,
    required this.label,
    required this.state,
    this.message = '',
    this.count = 0,
  });

  final String sourceId;
  final String label;
  final OnlineSubtitleSourceState state;
  final String message;
  final int count;
}

class OnlineSubtitleResult {
  const OnlineSubtitleResult({
    required this.id,
    required this.sourceId,
    required this.sourceLabel,
    required this.title,
    required this.language,
    this.season,
    this.episode,
    this.year,
    this.releaseName = '',
    this.fileName = '',
    this.format = 'srt',
    this.downloads = 0,
    this.url,
    this.fileId,
  });

  final String id;
  final String sourceId;
  final String sourceLabel;
  final String title;
  final String language;
  final int? season;
  final int? episode;
  final int? year;
  final String releaseName;
  final String fileName;
  final String format;
  final int downloads;
  final String? url;
  final String? fileId;

  String get displayLabel {
    final parts = <String>[
      if (language.trim().isNotEmpty) language.trim(),
      if (season != null && episode != null)
        'S${season!.toString().padLeft(2, '0')}E${episode!.toString().padLeft(2, '0')}',
      if (year != null) '$year',
      if (fileName.trim().isNotEmpty) fileName.trim(),
    ];
    return parts.isEmpty ? title : parts.join(' · ');
  }
}

class OnlineSubtitleSearchOutcome {
  const OnlineSubtitleSearchOutcome({
    required this.results,
    required this.statuses,
  });

  final List<OnlineSubtitleResult> results;
  final List<OnlineSubtitleSourceStatus> statuses;
}

class OnlineSubtitleException implements Exception {
  const OnlineSubtitleException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 在线字幕搜索：OpenSubtitles 官方接口 + 用户自定义 HTTPS JSON 源。
///
/// 只在用户主动点击时发起请求；不内置密钥，不记录完整查询 URL / Token。
class OnlineSubtitleSearchService {
  OnlineSubtitleSearchService({SubtitleHttpTransport? transport})
    : _transport = transport ?? createSubtitleHttpTransport(),
      _ownsTransport = transport == null;

  final SubtitleHttpTransport _transport;
  final bool _ownsTransport;

  Future<void> close() async {
    if (_ownsTransport) await _transport.close();
  }

  Future<OnlineSubtitleSearchOutcome> search({
    required OnlineSubtitleQuery query,
    required VideoOnlineSubtitleSettings settings,
    required Map<String, String> secrets,
  }) async {
    final tasks = <_SourceTask>[];
    if (settings.openSubtitlesEnabled) {
      tasks.add(
        _SourceTask(
          id: 'opensubtitles',
          label: 'OpenSubtitles',
          run: () => _searchOpenSubtitles(query, secrets),
        ),
      );
    }
    if (settings.hasCustomSource) {
      final uri = Uri.tryParse(settings.customSourceUrl);
      final label = settings.customSourceName.trim().isEmpty
          ? (uri?.host.isNotEmpty == true ? uri!.host : '自定义源')
          : settings.customSourceName.trim();
      tasks.add(
        _SourceTask(
          id: 'custom',
          label: label,
          run: () => _searchCustomSource(query, settings, secrets),
        ),
      );
    }
    if (tasks.isEmpty) {
      return const OnlineSubtitleSearchOutcome(results: [], statuses: []);
    }
    final statuses = <OnlineSubtitleSourceStatus>[];
    final results = <OnlineSubtitleResult>[];
    final outcomes = await Future.wait(
      tasks.map((task) async {
        try {
          final found = await task.run().timeout(const Duration(seconds: 16));
          return (task: task, results: found, error: null as String?);
        } on OnlineSubtitleException catch (error) {
          return (
            task: task,
            results: const <OnlineSubtitleResult>[],
            error: error.message,
          );
        } on SubtitleHttpException catch (error) {
          return (
            task: task,
            results: const <OnlineSubtitleResult>[],
            error: error.message,
          );
        } catch (_) {
          return (
            task: task,
            results: const <OnlineSubtitleResult>[],
            error: '请求失败',
          );
        }
      }),
    );
    for (final outcome in outcomes) {
      if (outcome.error != null) {
        statuses.add(
          OnlineSubtitleSourceStatus(
            sourceId: outcome.task.id,
            label: outcome.task.label,
            state: OnlineSubtitleSourceState.failure,
            message: outcome.error!,
          ),
        );
      } else {
        statuses.add(
          OnlineSubtitleSourceStatus(
            sourceId: outcome.task.id,
            label: outcome.task.label,
            state: OnlineSubtitleSourceState.success,
            count: outcome.results.length,
          ),
        );
        results.addAll(outcome.results);
      }
    }
    sortOnlineSubtitleResults(results, query);
    return OnlineSubtitleSearchOutcome(
      results: List<OnlineSubtitleResult>.unmodifiable(results),
      statuses: List<OnlineSubtitleSourceStatus>.unmodifiable(statuses),
    );
  }

  Future<List<OnlineSubtitleResult>> _searchOpenSubtitles(
    OnlineSubtitleQuery query,
    Map<String, String> secrets,
  ) async {
    final apiKey = (secrets[openSubtitlesApiKeySecret] ?? '').trim();
    if (apiKey.isEmpty) {
      throw const OnlineSubtitleException('未配置 OpenSubtitles API Key');
    }
    final uri = Uri.parse('$openSubtitlesApiBase/subtitles').replace(
      queryParameters: {
        ...query.toQueryParameters(),
        'order_by': 'download_count',
        'order_direction': 'desc',
      },
    );
    final headers = <String, String>{
      'Api-Key': apiKey,
      'Accept': 'application/json',
      'User-Agent': 'chengyu/1.0',
    };
    final token = (secrets[openSubtitlesTokenSecret] ?? '').trim();
    if (token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
    final response = await _transport.send(
      SubtitleHttpRequest(method: 'GET', url: uri.toString(), headers: headers),
    );
    if (response.status != 200) {
      throw OnlineSubtitleException('HTTP ${response.status}');
    }
    final Map<String, Object?> root;
    try {
      final decoded = jsonDecode(utf8.decode(response.bytes));
      if (decoded is! Map) throw const FormatException();
      root = decoded.cast<String, Object?>();
    } catch (_) {
      throw const OnlineSubtitleException('返回数据无效');
    }
    final data = root['data'];
    if (data is! List) return const [];
    final results = <OnlineSubtitleResult>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final attrsRaw = raw['attributes'];
      if (attrsRaw is! Map) continue;
      final attrs = attrsRaw.cast<String, Object?>();
      final featureRaw = attrs['feature_details'];
      final feature = featureRaw is Map
          ? featureRaw.cast<String, Object?>()
          : const <String, Object?>{};
      final filesRaw = attrs['files'];
      Map<String, Object?>? file;
      if (filesRaw is List) {
        for (final item in filesRaw) {
          if (item is Map) {
            file = item.cast<String, Object?>();
            break;
          }
        }
      }
      final fileId = file?['file_id'] ?? attrs['file_id'];
      if (fileId == null) continue;
      final fileName = '${file?['file_name'] ?? ''}'.trim();
      final language = '${attrs['language'] ?? ''}'.trim();
      final title = '${feature['title'] ?? attrs['movie_name'] ?? query.title}'
          .trim();
      final result = OnlineSubtitleResult(
        id: 'opensubtitles:$fileId',
        sourceId: 'opensubtitles',
        sourceLabel: 'OpenSubtitles',
        title: title,
        language: language,
        season: _readInt(feature['season_number'] ?? attrs['season_number']),
        episode: _readInt(feature['episode_number'] ?? attrs['episode_number']),
        year: _readInt(feature['year'] ?? attrs['year']),
        releaseName: '${attrs['release'] ?? ''}'.trim(),
        fileName: fileName,
        format: _extensionOf(fileName, fallback: 'srt'),
        downloads: _readInt(attrs['download_count']) ?? 0,
        fileId: '$fileId',
      );
      results.add(result);
    }
    return results;
  }

  Future<List<OnlineSubtitleResult>> _searchCustomSource(
    OnlineSubtitleQuery query,
    VideoOnlineSubtitleSettings settings,
    Map<String, String> secrets,
  ) async {
    final base = Uri.tryParse(settings.customSourceUrl);
    if (base == null || base.scheme != 'https' || base.host.isEmpty) {
      throw const OnlineSubtitleException('自定义源必须是 HTTPS 地址');
    }
    final uri = base.replace(
      queryParameters: {...base.queryParameters, ...query.toQueryParameters()},
    );
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'chengyu/1.0',
    };
    final token = (secrets[customSubtitleTokenSecret] ?? '').trim();
    if (token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
    final response = await _transport.send(
      SubtitleHttpRequest(method: 'GET', url: uri.toString(), headers: headers),
    );
    if (response.status != 200) {
      throw OnlineSubtitleException('HTTP ${response.status}');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bytes));
    } catch (_) {
      throw const OnlineSubtitleException('返回数据无效');
    }
    final rawItems = switch (decoded) {
      List() => decoded,
      Map() => decoded['results'] ?? decoded['data'] ?? decoded['subtitles'],
      _ => null,
    };
    if (rawItems is! List) return const [];
    final results = <OnlineSubtitleResult>[];
    var index = 0;
    for (final item in rawItems) {
      index += 1;
      if (item is! Map) continue;
      final map = item.cast<String, Object?>();
      final rawUrl = '${map['url'] ?? map['download_url'] ?? ''}'.trim();
      final downloadUri = Uri.tryParse(rawUrl);
      if (downloadUri == null ||
          downloadUri.scheme != 'https' ||
          downloadUri.host != base.host) {
        continue;
      }
      final fileName =
          '${map['file_name'] ?? map['filename'] ?? map['release'] ?? ''}'
              .trim();
      final formatRaw = '${map['format'] ?? map['ext'] ?? ''}'
          .trim()
          .toLowerCase();
      final format = formatRaw.isNotEmpty
          ? formatRaw.replaceFirst('.', '')
          : _extensionOf(
              fileName,
              fallback: _extensionOf(downloadUri.path, fallback: 'srt'),
            );
      if (!const ['srt', 'ass', 'ssa', 'vtt'].contains(format)) continue;
      results.add(
        OnlineSubtitleResult(
          id: 'custom:${map['id'] ?? index}:$rawUrl',
          sourceId: 'custom',
          sourceLabel: settings.customSourceName.trim().isEmpty
              ? base.host
              : settings.customSourceName.trim(),
          title: '${map['title'] ?? query.title}'.trim(),
          language: '${map['language'] ?? map['lang'] ?? ''}'.trim(),
          season: _readInt(map['season'] ?? map['season_number']),
          episode: _readInt(map['episode'] ?? map['episode_number']),
          year: _readInt(map['year']),
          releaseName: '${map['release'] ?? map['release_name'] ?? ''}'.trim(),
          fileName: fileName,
          format: format,
          downloads: _readInt(map['downloads'] ?? map['download_count']) ?? 0,
          url: downloadUri.toString(),
        ),
      );
    }
    return results;
  }

  /// 下载选中的字幕并校验大小 / 扩展名；返回原始字节。
  Future<List<int>> download(
    OnlineSubtitleResult result, {
    required VideoOnlineSubtitleSettings settings,
    required Map<String, String> secrets,
  }) async {
    List<int> bytes;
    if (result.sourceId == 'opensubtitles') {
      final apiKey = (secrets[openSubtitlesApiKeySecret] ?? '').trim();
      if (apiKey.isEmpty) {
        throw const OnlineSubtitleException('未配置 OpenSubtitles API Key');
      }
      final fileId = int.tryParse(result.fileId ?? '');
      if (fileId == null) {
        throw const OnlineSubtitleException('字幕文件标识无效');
      }
      final headers = <String, String>{
        'Api-Key': apiKey,
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'User-Agent': 'chengyu/1.0',
      };
      final token = (secrets[openSubtitlesTokenSecret] ?? '').trim();
      if (token.isNotEmpty) headers['Authorization'] = 'Bearer $token';
      final linkResponse = await _transport.send(
        SubtitleHttpRequest(
          method: 'POST',
          url: '$openSubtitlesApiBase/download',
          headers: headers,
          body: jsonEncode({'file_id': fileId}),
        ),
      );
      if (linkResponse.status != 200) {
        throw OnlineSubtitleException('下载链接获取失败（HTTP ${linkResponse.status}）');
      }
      final decoded = jsonDecode(utf8.decode(linkResponse.bytes));
      final link = decoded is Map ? '${decoded['link'] ?? ''}'.trim() : '';
      final linkUri = Uri.tryParse(link);
      if (linkUri == null || linkUri.scheme != 'https') {
        throw const OnlineSubtitleException('下载链接无效');
      }
      final download = await _transport.send(
        SubtitleHttpRequest(
          method: 'GET',
          url: link,
          headers: const {'User-Agent': 'chengyu/1.0'},
        ),
      );
      if (download.status != 200) {
        throw OnlineSubtitleException('字幕下载失败（HTTP ${download.status}）');
      }
      bytes = download.bytes;
    } else {
      final base = Uri.tryParse(settings.customSourceUrl);
      final url = Uri.tryParse(result.url ?? '');
      if (base == null ||
          url == null ||
          url.scheme != 'https' ||
          url.host != base.host) {
        throw const OnlineSubtitleException('字幕地址不在自定义源域名内');
      }
      final customToken = (secrets[customSubtitleTokenSecret] ?? '').trim();
      final response = await _transport.send(
        SubtitleHttpRequest(
          method: 'GET',
          url: url.toString(),
          headers: {
            'Accept': '*/*',
            'User-Agent': 'chengyu/1.0',
            if (customToken.isNotEmpty) 'Authorization': 'Bearer $customToken',
          },
        ),
      );
      if (response.status != 200) {
        throw OnlineSubtitleException('字幕下载失败（HTTP ${response.status}）');
      }
      bytes = response.bytes;
    }
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
      throw const OnlineSubtitleException('字幕文件为空或过大');
    }
    if (!const [
      'srt',
      'ass',
      'ssa',
      'vtt',
    ].contains(result.format.toLowerCase())) {
      throw const OnlineSubtitleException('不支持的字幕格式');
    }
    return bytes;
  }

  int? _readInt(Object? raw) {
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  String _extensionOf(String value, {required String fallback}) {
    final clean = value.split('?').first.trim();
    final dot = clean.lastIndexOf('.');
    if (dot < 0 || dot == clean.length - 1) return fallback;
    final ext = clean.substring(dot + 1).toLowerCase();
    return const ['srt', 'ass', 'ssa', 'vtt'].contains(ext) ? ext : fallback;
  }
}

class _SourceTask {
  const _SourceTask({required this.id, required this.label, required this.run});

  final String id;
  final String label;
  final Future<List<OnlineSubtitleResult>> Function() run;
}

/// 排序：语言 > 季集 > 年份 > 片源 token 重合度 > 下载量。
void sortOnlineSubtitleResults(
  List<OnlineSubtitleResult> results,
  OnlineSubtitleQuery query,
) {
  int score(OnlineSubtitleResult result) {
    var total = 0;
    final lang = result.language.toLowerCase();
    final preferred = query.languages
        .map((item) => item.toLowerCase())
        .toList();
    if (preferred.isNotEmpty) {
      if (lang == preferred.first ||
          lang.startsWith('${preferred.first}-') ||
          preferred.first.startsWith('$lang-')) {
        total += 1000;
      } else if (preferred.any(
        (item) =>
            lang == item ||
            lang.startsWith('$item-') ||
            item.startsWith('$lang-'),
      )) {
        total += 500;
      }
    }
    final season = query.season;
    final episode = query.episode;
    if (season != null || episode != null) {
      final seasonMatch = season == null || result.season == season;
      final episodeMatch = episode == null || result.episode == episode;
      if (seasonMatch && episodeMatch) {
        total += 300;
      } else if (seasonMatch) {
        total += 80;
      } else if (result.season != null) {
        total -= 50;
      }
    }
    if (query.year != null && result.year != null) {
      if (result.year == query.year) {
        total += 180;
      } else {
        total -= 20;
      }
    }
    if (query.releaseTokens.isNotEmpty) {
      final releaseTokens = result.releaseName
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((token) => token.length >= 2)
          .toSet();
      final fileTokens = result.fileName
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((token) => token.length >= 2)
          .toSet();
      final overlap = query.releaseTokens
          .where(
            (token) =>
                releaseTokens.contains(token) || fileTokens.contains(token),
          )
          .length;
      total += overlap * 30;
    }
    final downloads = result.downloads;
    if (downloads > 0) {
      total += math.min(20, math.log(downloads + 1).round());
    }
    return total;
  }

  results.sort((a, b) {
    final byScore = score(b).compareTo(score(a));
    if (byScore != 0) return byScore;
    final byDownloads = b.downloads.compareTo(a.downloads);
    if (byDownloads != 0) return byDownloads;
    return a.displayLabel.compareTo(b.displayLabel);
  });
}
