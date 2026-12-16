import 'dart:convert';

import '../models.dart';
import '../shared/json_utils.dart';

Map<String, String> _statusHeaders(MediaHost host) => {
  'user-agent': host.userAgent,
  'accept': 'application/json, text/plain, */*',
  'referer': 'https://m.weibo.cn/',
  'x-requested-with': 'XMLHttpRequest',
};

/// 微博正文 / 图文接口：固定样本与真实链接都走 m.weibo.cn 的公开 JSON。
Future<Map<String, dynamic>> fetchWeiboStatus(
  String id,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final url = 'https://m.weibo.cn/statuses/show?id=${Uri.encodeComponent(id)}';
  HostResponse response;
  try {
    response = await host.request(
      url,
      init: HostRequest(headers: _statusHeaders(host), signal: signal),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  if (!response.ok) {
    response.discard();
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  dynamic decoded;
  try {
    decoded = response.json();
  } catch (_) {
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  final root = asMap(decoded);
  final data = asMap(root?['data']);
  final ok = root?['ok'] == 1 || root?['ok'] == true;
  if (!ok || data == null) {
    throw const ParseAppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422);
  }
  return data;
}

/// 微博视频专页组件接口：POST 表单 data=Component_Play_Playinfo。
Future<Map<String, dynamic>> fetchWeiboVideoInfo(
  String oid,
  ParseAbortSignal signal,
  MediaHost host,
) async {
  final page = '/show/$oid';
  final payload = jsonEncode({
    'Component_Play_Playinfo': {'oid': oid},
  });
  final body = 'data=${Uri.encodeQueryComponent(payload)}';
  final url =
      'https://h5.video.weibo.com/api/component?page=${Uri.encodeQueryComponent(page)}';

  HostResponse response;
  try {
    response = await host.request(
      url,
      init: HostRequest(
        method: 'POST',
        headers: {
          'user-agent': host.userAgent,
          'accept': 'application/json, text/plain, */*',
          'content-type': 'application/x-www-form-urlencoded',
          'origin': 'https://h5.video.weibo.com',
          'referer': 'https://h5.video.weibo.com/show/$oid',
          'PAGE-REFERER': page,
        },
        body: body,
        signal: signal,
      ),
    );
  } catch (_) {
    if (signal.aborted) rethrow;
    throw const ParseAppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422);
  }
  if (!response.ok) {
    response.discard();
    throw const ParseAppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422);
  }
  dynamic decoded;
  try {
    decoded = response.json();
  } catch (_) {
    throw const ParseAppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422);
  }
  final root = asMap(decoded);
  final code = root?['code'];
  final info = asMap(asMap(root?['data'])?['Component_Play_Playinfo']);
  if ((code != '100000' && code != 100000) || info == null) {
    throw const ParseAppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422);
  }
  return info;
}
