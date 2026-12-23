import '../../music_feed_types.dart';
import 'bilibili_credential.dart';
import 'bilibili_models.dart';
import 'bilibili_protocol.dart';

/// B 站账号库客户端：读取收藏夹 / 收藏夹曲目、查询收藏状态与执行收藏、
/// 新建收藏夹、移出曲目等写操作。
///
/// 只读与写接口都使用登录 Cookie；写操作附带 `csrf=bili_jct`，写失败不自动
/// 重放。凭据由控制器从保险库读取，本类不落盘、不打印。
class BilibiliAccountApi {
  BilibiliAccountApi({
    required this.transport,
    required this.credential,
    this.timeout = const Duration(seconds: 15),
  });

  final MusicFeedTransport transport;
  final BilibiliCredential credential;
  final Duration timeout;

  late final BilibiliClient _client = BilibiliClient(
    transport: transport,
    timeout: timeout,
  );
  final Map<String, int> _aidByBvid = {};
  String? _mid;

  static const int _pageSize = 20;

  String get _cookie => credential.cookieHeader;

  Future<String> _resolveMid() async {
    final known = _mid ?? credential.mid.trim();
    if (known.isNotEmpty) {
      _mid = known;
      return known;
    }
    final root = await _client.getJson('/x/web-interface/nav', cookie: _cookie);
    final data = bilibiliMap(root['data']);
    final mid = bilibiliIdString(data?['mid']);
    if (mid == null) {
      throw const MusicFeedException('AUTH_EXPIRED', '账号资料不完整，请刷新资料后重试');
    }
    _mid = mid;
    return mid;
  }

  Future<BilibiliFolderPage> fetchFolders() async {
    final mid = await _resolveMid();
    final root = await _client.getJson(
      '/x/v3/fav/folder/created/list-all',
      query: {'up_mid': mid},
      cookie: _cookie,
    );
    final data = root['data'];
    final rows =
        bilibiliList(bilibiliMap(data)?['list']) ??
        bilibiliList(data) ??
        const [];
    final items = <BilibiliFavoriteFolder>[];
    final seen = <String>{};
    for (final raw in rows) {
      final folder = parseBilibiliFolder(raw);
      if (folder != null && seen.add(folder.id)) items.add(folder);
    }
    return BilibiliFolderPage(
      items: items,
      hasMore: false,
      nextOffset: items.length,
    );
  }

  Future<BilibiliAccountTrackPage> fetchFolderTracks(
    BilibiliFavoriteFolder folder, {
    int offset = 0,
    int limit = _pageSize,
  }) async {
    final size = limit.clamp(1, _pageSize);
    var page = offset ~/ _pageSize + 1;
    var skip = offset % _pageSize;
    var meta = folder;
    final videos = <BilibiliVideo>[];
    final seen = <String>{};
    var hasMore = false;
    while (videos.length < size) {
      final root = await _client.getJson(
        '/x/v3/fav/resource/list',
        query: {
          'media_id': folder.id,
          'pn': '$page',
          'ps': '$_pageSize',
          'platform': 'web',
          'order': 'mtime',
          'type': '0',
          'tid': '0',
          'keyword': '',
        },
        cookie: _cookie,
      );
      final data = bilibiliMap(root['data']);
      final info = bilibiliMap(data?['info']);
      if (info != null) {
        meta = parseBilibiliFolder(info) ?? meta;
      }
      final fallbackArtist = bilibiliString(
        bilibiliMap(info?['upper'])?['name'],
      );
      final medias = bilibiliList(data?['medias']) ?? const [];
      if (medias.isEmpty) {
        hasMore = false;
        break;
      }
      final rawHasMore = bilibiliBool(data?['has_more']);
      final pageVideos = <BilibiliVideo>[];
      for (final raw in medias) {
        final video = parseBilibiliVideo(raw, fallbackArtist: fallbackArtist);
        if (video != null) {
          pageVideos.add(video);
          final aid = video.aid;
          if (aid != null) _aidByBvid[video.bvid] = aid;
        }
      }
      final start = skip < pageVideos.length ? skip : pageVideos.length;
      skip = 0;
      for (
        var i = start;
        i < pageVideos.length && videos.length < size;
        i += 1
      ) {
        final video = pageVideos[i];
        if (seen.add(video.bvid)) videos.add(video);
      }
      final total = meta.trackCount;
      final loaded = offset + videos.length;
      if (rawHasMore == false) {
        hasMore = false;
        break;
      }
      if (total != null && total > 0 && loaded >= total) {
        hasMore = false;
        break;
      }
      if (videos.length >= size) {
        hasMore = rawHasMore ?? (medias.length >= _pageSize);
        break;
      }
      if (pageVideos.isEmpty) {
        hasMore = false;
        break;
      }
      hasMore = true;
      page += 1;
    }
    return BilibiliAccountTrackPage(
      videos: videos,
      hasMore: hasMore,
      nextOffset: offset + videos.length,
      folder: meta,
    );
  }

  /// 查询当前账号是否已收藏该视频（任意收藏夹）；接口失败返回 null。
  Future<bool?> fetchFavoriteRelation(String bvid) async {
    final root = await _client.getJson(
      '/x/web-interface/archive/relation',
      query: {'bvid': bvid},
      cookie: _cookie,
    );
    final data = bilibiliMap(root['data']);
    if (data == null) return null;
    return bilibiliBool(data['favorite']) ?? bilibiliBool(data['fav']);
  }

  Future<void> setFavorite({
    required String bvid,
    required String folderId,
    required bool favorite,
    int? aid,
  }) async {
    _requireWritable();
    final resolvedAid = await _resolveAid(bvid, aid);
    await _client.postForm('/x/v3/fav/resource/deal', {
      'rid': '$resolvedAid',
      'type': '2',
      'platform': 'web',
      'csrf': credential.biliJct.trim(),
      if (favorite) 'add_media_ids': folderId else 'del_media_ids': folderId,
    }, cookie: _cookie);
  }

  Future<void> removeFromFolder({
    required String folderId,
    required String bvid,
    int? aid,
  }) async {
    _requireWritable();
    final resolvedAid = await _resolveAid(bvid, aid);
    await _client.postForm('/x/v3/fav/resource/deal', {
      'rid': '$resolvedAid',
      'type': '2',
      'platform': 'web',
      'del_media_ids': folderId,
      'csrf': credential.biliJct.trim(),
    }, cookie: _cookie);
  }

  Future<BilibiliFavoriteFolder> createFolder(String title) async {
    _requireWritable();
    final name = title.trim();
    if (name.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入收藏夹名称');
    }
    final root = await _client.postForm('/x/v3/fav/folder/add', {
      'title': name,
      'privacy': '0',
      'csrf': credential.biliJct.trim(),
    }, cookie: _cookie);
    final data = bilibiliMap(root['data']);
    final parsed = parseBilibiliFolder(data);
    if (parsed != null) {
      return parsed.copyWith(trackCount: parsed.trackCount ?? 0);
    }
    final id =
        bilibiliIdString(data?['id']) ??
        bilibiliIdString(data?['fid']) ??
        bilibiliIdString(data?['media_id']) ??
        bilibiliIdString(root['data']);
    if (id == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'B 站返回数据格式不正确');
    }
    return BilibiliFavoriteFolder(id: id, title: name, trackCount: 0);
  }

  Future<int> _resolveAid(String bvid, int? known) async {
    if (known != null && known > 0) {
      _aidByBvid[bvid] = known;
      return known;
    }
    final cached = _aidByBvid[bvid];
    if (cached != null && cached > 0) return cached;
    final root = await _client.getJson(
      '/x/web-interface/view',
      query: {'bvid': bvid},
      cookie: _cookie,
    );
    final data = bilibiliMap(root['data']);
    final aid = bilibiliInt(data?['aid']);
    if (aid == null || aid <= 0) {
      throw const MusicFeedException('UNSUPPORTED', '暂时无法获取视频信息');
    }
    _aidByBvid[bvid] = aid;
    return aid;
  }

  void _requireWritable() {
    if (!credential.isComplete) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态不完整，请重新扫码');
    }
  }
}
