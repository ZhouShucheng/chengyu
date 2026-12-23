import '../../music_feed_types.dart';
import 'youtube_credential.dart';
import 'youtube_models.dart';
import 'youtube_protocol.dart';

/// YouTube 账号库客户端：读取账号资料、喜欢视频、播放列表与曲目，并执行
/// 点赞 / 取消点赞、新建歌单、加歌 / 移除曲目等写操作。
///
/// 只读与写接口都使用登录 Cookie + `SAPISIDHASH`；写失败不自动重放。凭据由
/// 控制器从保险库读取，本类不落盘、不打印。
class YoutubeAccountApi {
  YoutubeAccountApi({
    required this.transport,
    required this.credential,
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final MusicFeedTransport transport;
  final YoutubeCredential credential;
  final Duration timeout;
  final DateTime Function() _now;

  late final YoutubeClient _client = YoutubeClient(
    transport: transport,
    timeout: timeout,
    now: _now,
  );
  final Map<String, _YoutubePlaylistBuffer> _buffers = {};

  String get _cookie => credential.cookieHeader;

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      return await _client.postJson(path, body, cookie: _cookie, auth: true);
    } on MusicFeedException catch (failure) {
      if (failure.code == 'CONFIG_EXPIRED') {
        await _client.refreshConfig();
        return _client.postJson(path, body, cookie: _cookie, auth: true);
      }
      rethrow;
    }
  }

  Future<YoutubeProfile> fetchProfile() async {
    final root = await _post('account/account_menu', const {});
    final profile = parseYoutubeProfile(root);
    if (profile == null) {
      throw const MusicFeedException('BAD_RESPONSE', '账号资料不完整，请重新粘贴 Cookie');
    }
    return profile;
  }

  Future<List<YoutubePlaylist>> fetchPlaylists() async {
    final items = <YoutubePlaylist>[];
    final seen = <String>{};
    void addAll(Object? root) {
      for (final playlist in parseYoutubePlaylists(root)) {
        if (seen.add(playlist.id)) items.add(playlist);
      }
    }

    var root = await _post('browse', const {
      'browseId': 'FEplaylist_aggregation',
    });
    addAll(root);
    var cursor = parseYoutubeContinuation(root);
    var pages = 1;
    while (cursor != null && pages < 5) {
      root = await _post('browse', {'continuation': cursor});
      addAll(root);
      cursor = parseYoutubeContinuation(root);
      pages += 1;
    }
    return items;
  }

  Future<YoutubeVideoPage> fetchLikedTracks({int offset = 0, int limit = 20}) =>
      fetchPlaylistTracks('LL', offset: offset, limit: limit);

  Future<YoutubeVideoPage> fetchPlaylistTracks(
    String playlistId, {
    int offset = 0,
    int limit = 20,
  }) async {
    final id = playlistId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单标识不能为空');
    }
    final size = limit.clamp(1, 100);
    final buffer = _buffers.putIfAbsent(id, _YoutubePlaylistBuffer.new);
    if (!buffer.started) {
      final root = await _post('browse', {'browseId': 'VL$id'});
      _appendPlaylistPage(buffer, root);
    }
    while (!buffer.exhausted && buffer.videos.length < offset + size) {
      final cursor = buffer.nextCursor;
      if (cursor == null || cursor.isEmpty) {
        buffer.exhausted = true;
        break;
      }
      final root = await _post('browse', {'continuation': cursor});
      _appendPlaylistPage(buffer, root);
    }
    final start = offset.clamp(0, buffer.videos.length);
    final end = (start + size).clamp(0, buffer.videos.length);
    final slice = buffer.videos.sublist(start, end);
    final hasMore =
        end < buffer.videos.length ||
        (!buffer.exhausted &&
            buffer.nextCursor != null &&
            buffer.nextCursor!.isNotEmpty);
    return YoutubeVideoPage(videos: slice, hasMore: hasMore, nextOffset: end);
  }

  void _appendPlaylistPage(
    _YoutubePlaylistBuffer buffer,
    Map<String, dynamic> root,
  ) {
    buffer.started = true;
    final videos = parseYoutubeVideos(root);
    buffer.videos.addAll(videos);
    final cursor = parseYoutubeContinuation(root);
    buffer.nextCursor = cursor;
    if (cursor == null || cursor.isEmpty) buffer.exhausted = true;
  }

  /// 读取喜欢视频第一页 id，用于播放页补查红心状态。
  Future<Set<String>> fetchLikedIds() async {
    final page = await fetchPlaylistTracks('LL', offset: 0, limit: 100);
    return {for (final video in page.videos) video.videoId};
  }

  Future<void> setLiked(String videoId, {required bool liked}) async {
    final id = videoId.trim();
    if (id.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '视频标识不能为空');
    }
    await _post(liked ? 'like/like' : 'like/removelike', {
      'target': {'videoId': id},
    });
    _buffers.remove('LL');
  }

  Future<YoutubePlaylist> createPlaylist(String title) async {
    final name = title.trim();
    if (name.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入歌单名称');
    }
    final root = await _post('playlist/create', {
      'title': name,
      'description': '',
      'privacyStatus': 'PRIVATE',
    });
    final id = youtubeString(root['playlistId']);
    if (id == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'YouTube 返回数据格式不正确');
    }
    return YoutubePlaylist(id: id, title: name, trackCount: 0);
  }

  Future<void> addToPlaylist(String playlistId, String videoId) async {
    final id = playlistId.trim();
    final video = videoId.trim();
    if (id.isEmpty || video.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单或视频标识无效');
    }
    final root = await _post('browse/edit_playlist', {
      'playlistId': id,
      'actions': [
        {'action': 'ACTION_ADD_VIDEO', 'addedVideoId': video},
      ],
    });
    _checkEditStatus(root);
    _buffers.remove(id);
  }

  Future<void> removeFromPlaylist(
    String playlistId,
    String videoId, {
    String? setVideoId,
  }) async {
    final id = playlistId.trim();
    final video = videoId.trim();
    if (id.isEmpty || video.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '歌单或视频标识无效');
    }
    final root = await _post('browse/edit_playlist', {
      'playlistId': id,
      'actions': [
        {
          'action': 'ACTION_REMOVE_VIDEO',
          'removedVideoId': video,
          if (setVideoId != null && setVideoId.trim().isNotEmpty)
            'setVideoId': setVideoId.trim(),
        },
      ],
    });
    _checkEditStatus(root);
    _buffers.remove(id);
  }

  void _checkEditStatus(Map<String, dynamic> root) {
    final status = youtubeString(root['status']);
    if (status != null && status != 'STATUS_SUCCEEDED') {
      throw const MusicFeedException('UPSTREAM', 'YouTube 歌单操作失败，请稍后重试');
    }
  }

  void invalidate() {
    _buffers.clear();
  }
}

class _YoutubePlaylistBuffer {
  final List<YoutubeVideo> videos = [];
  String? nextCursor;
  bool exhausted = false;
  bool started = false;
}
