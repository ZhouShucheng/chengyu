import '../models.dart';
import '../shared/json_utils.dart';
import 'url.dart';

const String _api = 'https://api.bilibili.com';
const int _buvidTtlMs = 6 * 60 * 60 * 1000;
const String _buvidKey = 'buvid';

final Map<MediaHost, Future<String?>> _buvidLoading =
    Map<MediaHost, Future<String?>>.identity();

/// 浏览器访问 B 站接口时都会带 buvid3 / buvid4；机房 IP 缺少这两个指纹时
/// 容易被风控返回 412。这里用官方 finger/spi 接口取匿名指纹并缓存。
Map<String, String> _browserHeaders(MediaHost host) {
  return {
    'user-agent': host.bilibiliUserAgent,
    'accept': 'application/json, text/plain, */*',
    'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8',
    'sec-ch-ua': '"Chromium";v="131", "Not_A Brand";v="24"',
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Windows"',
    'sec-fetch-dest': 'empty',
    'sec-fetch-mode': 'cors',
    'sec-fetch-site': 'same-site',
    'referer': 'https://www.bilibili.com/',
    'origin': 'https://www.bilibili.com',
  };
}

Future<String?> _requestBuvidFromSpi(MediaHost host) async {
  try {
    final response = await host.request(
      '$_api/x/frontend/finger/spi',
      init: HostRequest(headers: _browserHeaders(host), timeoutMs: 8000),
    );
    if (!response.ok) {
      response.discard();
      return null;
    }
    final payload = response.json();
    final data = asMap(asMap(payload)?['data']);
    final buvid3 = asStringOrNull(data?['b_3']);
    if (buvid3 == null || buvid3.isEmpty) return null;
    final parts = <String>['buvid3=$buvid3'];
    final buvid4 = asStringOrNull(data?['b_4']);
    if (buvid4 != null && buvid4.isNotEmpty) {
      parts.add('buvid4=$buvid4');
    }
    parts.add('b_nut=${host.now() ~/ 1000}');
    return parts.join('; ');
  } catch (_) {
    return null;
  }
}

Future<String?> _requestBuvidFromHomepage(MediaHost host) async {
  try {
    final response = await host.request(
      'https://www.bilibili.com/',
      init: HostRequest(
        headers: {
          ..._browserHeaders(host),
          'sec-fetch-site': 'none',
          'sec-fetch-mode': 'navigate',
        },
        timeoutMs: 8000,
      ),
    );
    response.discard();
    final cookies = <String>[];
    for (final entry in response.setCookie) {
      final first = entry.split(';');
      final value = first.isNotEmpty ? first[0].trim() : '';
      if (value.isNotEmpty) cookies.add(value);
    }
    return cookies.isNotEmpty ? cookies.join('; ') : null;
  } catch (_) {
    return null;
  }
}

Future<String?> _loadBuvid(MediaHost host) async {
  final value =
      (await _requestBuvidFromSpi(host)) ??
      (await _requestBuvidFromHomepage(host));
  if (value != null && value.isNotEmpty) {
    host.state.set(_buvidKey, {
      'value': value,
      'expiresAt': host.now() + _buvidTtlMs,
    });
  }
  return value;
}

Future<String?> _getBuvid(MediaHost host) {
  final cached = asMap(host.state.get(_buvidKey));
  if (cached != null) {
    final expiresAt = asIntOrNull(cached['expiresAt']) ?? 0;
    if (expiresAt > host.now()) {
      return Future<String?>.value(asStringOrNull(cached['value']));
    }
  }
  final pending = _buvidLoading[host];
  if (pending != null) return pending;
  final loading = _loadBuvid(host).whenComplete(() {
    _buvidLoading.remove(host);
  });
  _buvidLoading[host] = loading;
  return loading;
}

void resetBuvidCache(MediaHost host) {
  host.state.set(_buvidKey, null);
}

String? _buildCookie(String? userCookie, String? buvid) {
  // B 站的 SESSDATA 与浏览器自己的 buvid3 绑定；混入匿名指纹反而会让会话失效，
  // 所以带登录态的用户 Cookie 原样发送，只有匿名请求才补 buvid。
  if (userCookie != null &&
      userCookie.isNotEmpty &&
      RegExp(r'sessdata=', caseSensitive: false).hasMatch(userCookie)) {
    return userCookie.trim();
  }
  final merged = <String>[];
  final trimmed = userCookie?.trim();
  if (trimmed != null && trimmed.isNotEmpty) merged.add(trimmed);
  if (buvid != null && buvid.isNotEmpty) merged.add(buvid);
  return merged.isNotEmpty ? merged.join('; ') : null;
}

Future<HostResponse> _sendRequest(
  String path,
  ParseAbortSignal signal,
  MediaHost host, {
  String? cookie,
  String? referer,
  String? origin,
}) async {
  final hasSession =
      cookie != null &&
      cookie.isNotEmpty &&
      RegExp(r'sessdata=', caseSensitive: false).hasMatch(cookie);
  final mergedCookie = _buildCookie(
    cookie,
    hasSession ? null : await _getBuvid(host),
  );
  final headers = _browserHeaders(host);
  if (referer != null && referer.isNotEmpty) headers['referer'] = referer;
  if (origin != null && origin.isNotEmpty) headers['origin'] = origin;
  if (mergedCookie != null && mergedCookie.isNotEmpty) {
    headers['cookie'] = mergedCookie;
  }
  try {
    return await host.request(
      '$_api$path',
      init: HostRequest(headers: headers, signal: signal),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    throw const ParseAppError('RESOLVE_FAILED', 'B 站接口请求失败', 502);
  }
}

ParseAppError _mapApiError(num? code, String? message) {
  if (code == -101) {
    return const ParseAppError('RESOLVE_FAILED', 'B 站 Cookie 已失效', 422);
  }
  if (code == -403 || code == -10403) {
    return const ParseAppError('RESOLVE_FAILED', '平台限制，当前内容无法解析', 422);
  }
  if (code == -404) {
    return const ParseAppError('RESOLVE_FAILED', '作品不存在或已删除', 422);
  }
  if (code == -412) {
    return const ParseAppError('RESOLVE_FAILED', 'B 站风控校验失败，请稍后重试', 422);
  }
  return ParseAppError(
    'RESOLVE_FAILED',
    (message != null && message.isNotEmpty) ? message : 'B 站解析失败',
    422,
  );
}

Future<Object?> _getJson(
  String path,
  ParseAbortSignal signal,
  MediaHost host, {
  String? cookie,
  String? referer,
  String? origin,
}) async {
  var response = await _sendRequest(
    path,
    signal,
    host,
    cookie: cookie,
    referer: referer,
    origin: origin,
  );
  if (response.status == 412) {
    response.discard();
    resetBuvidCache(host);
    response = await _sendRequest(
      path,
      signal,
      host,
      cookie: cookie,
      referer: referer,
      origin: origin,
    );
  }

  if (!response.ok) {
    response.discard();
    throw ParseAppError('RESOLVE_FAILED', 'B 站接口返回 ${response.status}', 502);
  }

  Object? payload;
  try {
    payload = response.json();
  } catch (_) {
    throw const ParseAppError('RESOLVE_FAILED', 'B 站接口返回内容不合法', 502);
  }

  final envelope = asMap(payload);
  if (envelope == null) {
    throw const ParseAppError('RESOLVE_FAILED', 'B 站接口返回内容不合法', 502);
  }

  final rawCode = envelope['code'];
  if (rawCode != 0) {
    final rawMessage = envelope['message'];
    throw _mapApiError(
      rawCode is num ? rawCode : null,
      rawMessage is String ? rawMessage : null,
    );
  }
  if (!envelope.containsKey('data')) {
    throw const ParseAppError('RESOLVE_FAILED', 'B 站接口没有返回数据', 502);
  }
  return envelope['data'];
}

class BilibiliDimension {
  const BilibiliDimension({this.width, this.height});

  final int? width;
  final int? height;
}

class BilibiliOwner {
  const BilibiliOwner({this.name});

  final String? name;
}

class BilibiliViewPage {
  const BilibiliViewPage({
    this.cid,
    this.page,
    this.part,
    this.duration,
    this.dimension,
  });

  final int? cid;
  final int? page;
  final String? part;
  final int? duration;
  final BilibiliDimension? dimension;
}

class BilibiliView {
  const BilibiliView({
    this.bvid = '',
    this.aid = 0,
    this.title,
    this.desc,
    this.pic = '',
    this.duration = 0,
    this.pubdate,
    this.owner,
    this.pages = const [],
    this.dimension,
  });

  final String bvid;
  final int aid;
  final String? title;
  final String? desc;
  final String pic;
  final int duration;
  final int? pubdate;
  final BilibiliOwner? owner;
  final List<BilibiliViewPage> pages;
  final BilibiliDimension? dimension;
}

BilibiliDimension? _toDimension(Object? raw) {
  final map = asMap(raw);
  if (map == null) return null;
  return BilibiliDimension(
    width: asIntOrNull(map['width']),
    height: asIntOrNull(map['height']),
  );
}

BilibiliView _toView(Object? raw) {
  final data = asMap(raw);
  if (data == null) return const BilibiliView();
  final pages = <BilibiliViewPage>[];
  for (final entry in asList(data['pages'])) {
    final map = asMap(entry);
    if (map == null) continue;
    pages.add(
      BilibiliViewPage(
        cid: asIntOrNull(map['cid']),
        page: asIntOrNull(map['page']),
        part: asStringOrNull(map['part']),
        duration: asIntOrNull(map['duration']),
        dimension: _toDimension(map['dimension']),
      ),
    );
  }
  final owner = asMap(data['owner']);
  return BilibiliView(
    bvid: asString(data['bvid']),
    aid: asIntOrNull(data['aid']) ?? 0,
    title: asStringOrNull(data['title']),
    desc: asStringOrNull(data['desc']),
    pic: asString(data['pic']),
    duration: asIntOrNull(data['duration']) ?? 0,
    pubdate: asIntOrNull(data['pubdate']),
    owner: owner != null
        ? BilibiliOwner(name: asStringOrNull(owner['name']))
        : null,
    pages: pages,
    dimension: _toDimension(data['dimension']),
  );
}

Future<BilibiliView> fetchView(
  BilibiliTarget target,
  ParseAbortSignal signal,
  String? cookie,
  MediaHost host,
) async {
  final bvid = target.bvid;
  final query = (bvid != null && bvid.isNotEmpty)
      ? 'bvid=${Uri.encodeComponent(bvid)}'
      : 'aid=${Uri.encodeComponent(target.aid?.toString() ?? 'undefined')}';
  final data = await _getJson(
    '/x/web-interface/view?$query',
    signal,
    host,
    cookie: cookie,
  );
  return _toView(data);
}

class ProgressiveSegment {
  const ProgressiveSegment({
    required this.url,
    this.backups = const [],
    this.size,
  });

  final String url;
  final List<String> backups;
  final int? size;
}

class ProgressiveResult {
  const ProgressiveResult({this.quality = 0, this.segments = const []});

  final int quality;
  final List<ProgressiveSegment> segments;
}

ProgressiveResult _toProgressiveResult(Object? raw) {
  final data = asMap(raw) ?? const <String, dynamic>{};
  final segments = <ProgressiveSegment>[];
  for (final entry in asList(data['durl'])) {
    final map = asMap(entry);
    if (map == null) continue;
    final url = asStringOrNull(map['url']);
    if (url == null || url.isEmpty) continue;
    final backups = asList(map['backup_url'])
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .toList();
    segments.add(
      ProgressiveSegment(
        url: url,
        backups: backups,
        size: asIntOrNull(map['size']),
      ),
    );
  }
  if (segments.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频流', 422);
  }
  return ProgressiveResult(
    quality: asIntOrNull(data['quality']) ?? 0,
    segments: segments,
  );
}

Future<ProgressiveResult> fetchProgressive(
  String bvid,
  int cid,
  ParseAbortSignal signal,
  MediaHost host, [
  int qn = 64,
]) async {
  final data = await _getJson(
    '/x/player/playurl?bvid=${Uri.encodeComponent(bvid)}&cid=$cid&qn=$qn&fnval=1&fourk=1',
    signal,
    host,
  );
  return _toProgressiveResult(data);
}

/// B 站移动网页播放接口。返回的 CDN 地址不校验 Referer，部分节点还带 CORS，
/// 适合浏览器直接打开或 fetch；普通 fnval=1 地址只能带桌面 UA + B 站 Referer 下载。
Future<ProgressiveResult> fetchProgressiveHtml5(
  String bvid,
  int cid,
  ParseAbortSignal signal,
  MediaHost host, [
  int qn = 64,
]) async {
  final data = await _getJson(
    '/x/player/playurl?bvid=${Uri.encodeComponent(bvid)}&cid=$cid&qn=$qn&fnval=1&fourk=1&platform=html5&high_quality=1&_=${host.now()}',
    signal,
    host,
  );
  return _toProgressiveResult(data);
}

class DashStream {
  const DashStream({
    this.id = 0,
    this.baseUrl = '',
    this.backupUrls = const [],
    this.bandwidth = 0,
    this.width = 0,
    this.height = 0,
    this.codecid = 0,
    this.codecs,
    this.mimeType,
  });

  final int id;
  final String baseUrl;
  final List<String> backupUrls;
  final int bandwidth;
  final int width;
  final int height;
  final int codecid;
  final String? codecs;
  final String? mimeType;
}

class DashResult {
  const DashResult({
    this.video = const [],
    this.audio = const [],
    this.timelengthMs,
  });

  final List<DashStream> video;
  final List<DashStream> audio;

  /// 播放接口返回的时长（毫秒），配合 bandwidth 估算流文件大小。
  final int? timelengthMs;
}

DashStream? _toDashStream(Object? raw) {
  final map = asMap(raw);
  if (map == null) return null;
  final baseUrl = asStringOrNull(map['base_url'] ?? map['baseUrl']);
  if (baseUrl == null || baseUrl.isEmpty) return null;
  final backupUrls = asList(map['backup_url'])
      .whereType<String>()
      .where((value) => value.isNotEmpty)
      .toList();
  return DashStream(
    id: asIntOrNull(map['id']) ?? 0,
    baseUrl: baseUrl,
    backupUrls: backupUrls,
    bandwidth: asIntOrNull(map['bandwidth']) ?? 0,
    width: asIntOrNull(map['width']) ?? 0,
    height: asIntOrNull(map['height']) ?? 0,
    codecid: asIntOrNull(map['codecid']) ?? 0,
    codecs: asStringOrNull(map['codecs']),
    mimeType: asStringOrNull(map['mimeType'] ?? map['mime_type']),
  );
}

Future<DashResult> fetchDash(
  String bvid,
  int cid,
  ParseAbortSignal signal,
  MediaHost host, [
  String? cookie,
  int qn = 116,
]) async {
  final data = await _getJson(
    '/x/player/playurl?bvid=${Uri.encodeComponent(bvid)}&cid=$cid&qn=$qn&fnval=16&fourk=1',
    signal,
    host,
    cookie: cookie,
  );
  final envelope = asMap(data) ?? const <String, dynamic>{};
  final dash = asMap(envelope['dash']);
  final dolby = asMap(dash?['dolby']);
  final flac = asMap(dash?['flac']);

  final video = <DashStream>[];
  for (final raw in asList(dash?['video'])) {
    final stream = _toDashStream(raw);
    if (stream != null && stream.width > 0) video.add(stream);
  }
  final audio = <DashStream>[];
  for (final raw in <Object?>[
    ...asList(dash?['audio']),
    ...asList(dolby?['audio']),
    ...asList(flac?['audio']),
  ]) {
    final stream = _toDashStream(raw);
    if (stream != null) audio.add(stream);
  }

  return DashResult(
    video: video,
    audio: audio,
    timelengthMs: asIntOrNull(envelope['timelength']),
  );
}

class DynamicImage {
  const DynamicImage({this.url, this.src, this.width, this.height});

  final String? url;
  final String? src;
  final int? width;
  final int? height;
}

class DynamicDraw {
  const DynamicDraw({this.items = const []});

  final List<DynamicImage> items;
}

class DynamicOpus {
  const DynamicOpus({this.pics = const []});

  final List<DynamicImage> pics;
}

class DynamicArchive {
  const DynamicArchive({this.bvid, this.title});

  final String? bvid;
  final String? title;
}

class DynamicArticle {
  const DynamicArticle({this.title});

  final String? title;
}

class DynamicMajor {
  const DynamicMajor({
    this.type,
    this.draw,
    this.opus,
    this.archive,
    this.article,
  });

  final String? type;
  final DynamicDraw? draw;
  final DynamicOpus? opus;
  final DynamicArchive? archive;
  final DynamicArticle? article;
}

class DynamicAuthor {
  const DynamicAuthor({this.name, this.pubTs});

  final String? name;
  final int? pubTs;
}

class DynamicDesc {
  const DynamicDesc({this.text});

  final String? text;
}

class DynamicModuleDynamic {
  const DynamicModuleDynamic({this.desc, this.major});

  final DynamicDesc? desc;
  final DynamicMajor? major;
}

class DynamicModules {
  const DynamicModules({this.moduleAuthor, this.moduleDynamic});

  final DynamicAuthor? moduleAuthor;
  final DynamicModuleDynamic? moduleDynamic;
}

class DynamicItem {
  const DynamicItem({this.idStr, this.type, this.modules, this.orig});

  final String? idStr;
  final String? type;
  final DynamicModules? modules;
  final DynamicItem? orig;
}

DynamicImage _toDynamicImage(Object? raw) {
  final map = asMap(raw) ?? const <String, dynamic>{};
  return DynamicImage(
    url: asStringOrNull(map['url']),
    src: asStringOrNull(map['src']),
    width: asIntOrNull(map['width']),
    height: asIntOrNull(map['height']),
  );
}

DynamicMajor? _toDynamicMajor(Object? raw) {
  final map = asMap(raw);
  if (map == null) return null;
  final draw = asMap(map['draw']);
  final opus = asMap(map['opus']);
  final archive = asMap(map['archive']);
  final article = asMap(map['article']);
  return DynamicMajor(
    type: asStringOrNull(map['type']),
    draw: draw != null
        ? DynamicDraw(
            items: asList(draw['items']).map(_toDynamicImage).toList(),
          )
        : null,
    opus: opus != null
        ? DynamicOpus(pics: asList(opus['pics']).map(_toDynamicImage).toList())
        : null,
    archive: archive != null
        ? DynamicArchive(
            bvid: asStringOrNull(archive['bvid']),
            title: asStringOrNull(archive['title']),
          )
        : null,
    article: article != null
        ? DynamicArticle(title: asStringOrNull(article['title']))
        : null,
  );
}

DynamicItem _toDynamicItem(Object? raw) {
  final map = asMap(raw) ?? const <String, dynamic>{};
  final modules = asMap(map['modules']);
  final author = asMap(modules?['module_author']);
  final moduleDynamic = asMap(modules?['module_dynamic']);
  final desc = asMap(moduleDynamic?['desc']);
  final rawOrig = map['orig'];
  return DynamicItem(
    idStr: asStringOrNull(map['id_str']),
    type: asStringOrNull(map['type']),
    modules: modules != null
        ? DynamicModules(
            moduleAuthor: author != null
                ? DynamicAuthor(
                    name: asStringOrNull(author['name']),
                    pubTs: asIntOrNull(author['pub_ts']),
                  )
                : null,
            moduleDynamic: moduleDynamic != null
                ? DynamicModuleDynamic(
                    desc: desc != null
                        ? DynamicDesc(text: asStringOrNull(desc['text']))
                        : null,
                    major: _toDynamicMajor(moduleDynamic['major']),
                  )
                : null,
          )
        : null,
    orig: rawOrig != null ? _toDynamicItem(rawOrig) : null,
  );
}

Future<DynamicItem> fetchDynamic(
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final data = await _getJson(
    '/x/polymer/web-dynamic/v1/detail?id=${Uri.encodeComponent(id)}',
    signal,
    host,
    referer: 'https://t.bilibili.com/$id',
  );
  final map = asMap(data) ?? const <String, dynamic>{};
  final rawItem = map['item'];
  if (rawItem == null || rawItem == false || rawItem == 0 || rawItem == '') {
    throw const ParseAppError('RESOLVE_FAILED', '动态不存在或已删除', 422);
  }
  final parsed = asMap(rawItem);
  if (parsed == null) {
    throw const ParseAppError('RESOLVE_FAILED', '动态不存在或已删除', 422);
  }
  return _toDynamicItem(parsed);
}
