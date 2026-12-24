/// YouTube 播放诊断：记录每条播放线路的请求状态与媒体探测结果。
///
/// 只保存线路名、HTTP 状态码、可播放状态、格式数量、响应字节数与媒体域名；
/// **不保存 Cookie、Authorization 或媒体地址的查询参数值**，因此输出可以直接
/// 发给他人排查，不会泄露登录凭据。
library;

/// 诊断目标：固定样本，便于对照「内容限制」与「网络 / 登录问题」。
class YoutubeDiagnosticTarget {
  const YoutubeDiagnosticTarget({required this.videoId, required this.label});

  final String videoId;
  final String label;
}

/// 一首官方音乐视频（通常会要求登录验证）与一首公开可用视频作为对照。
const List<YoutubeDiagnosticTarget> youtubeDiagnosticTargets = [
  YoutubeDiagnosticTarget(videoId: 'jBNw6ojz_Ps', label: '音乐视频（曾播放失败）'),
  YoutubeDiagnosticTarget(videoId: 'dQw4w9WgXcQ', label: '对照视频（公开可用）'),
];

/// 线路 id 与展示名。
const Map<String, String> youtubeDiagnosticStageLabels = {
  'web_creator': 'WEB_CREATOR（网页创作者）',
  'web_embedded': 'WEB_EMBEDDED（内嵌播放器）',
  'web_safari': 'WEB_SAFARI（Safari 网页）',
  'tv': 'TVHTML5（电视）',
  'visionos': 'VISIONOS（匿名）',
  'ios_producer': 'IOS_PRODUCER（匿名）',
  'android_vr': 'ANDROID_VR（匿名）',
};

/// 一次媒体探测的结果。地址只用于取域名与参数名，打印时不会输出完整地址。
class YoutubeDiagnosticProbe {
  const YoutubeDiagnosticProbe({
    required this.label,
    required this.url,
    this.status,
    this.bytes = 0,
    this.contentType = '',
    this.elapsedMs = 0,
    this.error,
    this.media = true,
  });

  final String label;
  final String url;
  final int? status;
  final int bytes;
  final String contentType;

  /// 这条探测从发起到读完字节的耗时；0 表示未计时。
  final int elapsedMs;
  final String? error;

  /// true 表示这条探测直接读的是媒体字节（直链 / 初始化片段 / 分片），
  /// false 是 HLS 清单：清单 200 不代表能播。
  final bool media;

  bool get ok => (status == 200 || status == 206) && bytes > 0;
}

/// 一条线路（客户端）在一次诊断中的完整记录。
class YoutubeDiagnosticStage {
  const YoutubeDiagnosticStage({
    required this.target,
    required this.stage,
    this.skipped = false,
    this.httpStatus,
    this.playability = '',
    this.reason = '',
    this.directCount = 0,
    this.cipherCount = 0,
    this.drmCount = 0,
    this.hasHls = false,
    this.hasSts = false,
    this.signApplied = false,
    this.error,
    this.probes = const [],
  });

  final YoutubeDiagnosticTarget target;
  final String stage;
  final bool skipped;
  final int? httpStatus;
  final String playability;
  final String reason;
  final int directCount;
  final int cipherCount;
  final int drmCount;
  final bool hasHls;

  /// 该线路的播放请求是否带上了 `STS`（签名时间戳）；缺失会被判「需要重新加载页面」。
  final bool hasSts;

  /// 本次是否通过签名服务把直链换成了可播放地址。
  final bool signApplied;

  final String? error;
  final List<YoutubeDiagnosticProbe> probes;

  /// 只有真实媒体字节（直链 / 初始化片段 / 分片）拿到 200/206 才算可播放；
  /// HLS 清单能取到不算。
  bool get playable => probes.any((probe) => probe.media && probe.ok);
}

/// 只取媒体域名，不输出路径与参数，避免把签名地址写进日志。
String youtubeMediaHost(String url) {
  final uri = Uri.tryParse(url);
  final host = uri?.host.trim() ?? '';
  return host.isEmpty ? '未知域名' : host;
}

/// 媒体地址是否带 `pot`（播放令牌）与 `n`（签名参数），只返回布尔值。
({bool pot, bool nsig}) youtubeMediaTokenFlags(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return (pot: false, nsig: false);
  return (
    pot: uri.queryParameters.containsKey('pot'),
    nsig: uri.queryParameters.containsKey('n'),
  );
}

String _stageLabel(String stage) =>
    youtubeDiagnosticStageLabels[stage] ?? stage;

String _stamp(DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
}

String _yesNo(bool value) => value ? '有' : '无';

String _probeLine(YoutubeDiagnosticProbe probe) {
  final flags = youtubeMediaTokenFlags(probe.url);
  final where = youtubeMediaHost(probe.url);
  final tokens = 'pot=${_yesNo(flags.pot)} / n=${_yesNo(flags.nsig)}';
  if (probe.error != null) {
    return '    · ${probe.label} @$where（$tokens）：请求失败（${probe.error}）';
  }
  final type = probe.contentType.isEmpty ? '未知类型' : probe.contentType;
  final speed = probe.elapsedMs > 0 && probe.bytes > 0
      ? '，${(probe.elapsedMs / 1000).toStringAsFixed(1)} 秒'
            '（${(probe.bytes / 1024 / (probe.elapsedMs / 1000)).round()} KB/s）'
      : '';
  return '    · ${probe.label} @$where（$tokens）：'
      'HTTP ${probe.status}，${probe.bytes} 字节，$type$speed';
}

/// 生成可直接分享的诊断文本。
String formatYoutubeDiagnostic({
  required DateTime now,
  required bool loggedIn,
  required bool hasVisitor,
  required List<String> stages,
  required List<YoutubeDiagnosticStage> results,
  bool signConfigured = false,
  bool signReady = false,
  int signedCount = 0,
}) {
  final signState = !signConfigured
      ? '未配置'
      : signReady
      ? '已配置（本次解 $signedCount 条）'
      : '已配置（临时停用中）';
  final buffer = StringBuffer()
    ..writeln('YouTube 播放诊断 ${_stamp(now)}')
    ..writeln('登录状态：${loggedIn ? '已登录' : '未登录'}')
    ..writeln('访客标识：${_yesNo(hasVisitor)}')
    ..writeln('签名服务：$signState')
    ..writeln('尝试线路：${stages.map(_stageLabel).join(' / ')}')
    ..writeln();

  final order = <String>[];
  final grouped = <String, List<YoutubeDiagnosticStage>>{};
  for (final result in results) {
    final key = result.target.videoId;
    final bucket = grouped.putIfAbsent(key, () {
      order.add(key);
      return [];
    });
    bucket.add(result);
  }

  for (final key in order) {
    final bucket = grouped[key]!;
    buffer.writeln('【${bucket.first.target.label}｜$key】');
    for (final result in bucket) {
      final label = _stageLabel(result.stage);
      if (result.skipped) {
        buffer.writeln('- $label：未取得会话，跳过');
        continue;
      }
      if (result.error != null) {
        buffer.writeln('- $label：player 请求失败（${result.error}）');
        continue;
      }
      final hasHls = result.hasHls ? '有' : '无';
      // `player` 非 2xx 会以异常形式返回（上面已单独记录），走到这里的都是 2xx。
      final http = result.httpStatus?.toString() ?? '2xx';
      buffer
        ..writeln(
          '- $label：player HTTP $http，'
          '可播放状态 ${result.playability.isEmpty ? '未知' : result.playability}'
          '${result.reason.isEmpty ? '' : '，原因：${result.reason}'}',
        )
        ..writeln(
          '    音频直链 ${result.directCount}，仅签名 ${result.cipherCount}，'
          '受保护 ${result.drmCount}，HLS 主清单 $hasHls',
        )
        ..writeln(
          '    STS ${_yesNo(result.hasSts)}'
          '${result.signApplied ? '，直链已换签名' : ''}',
        );
      for (final probe in result.probes) {
        buffer.writeln(_probeLine(probe));
      }
      buffer.writeln(result.playable ? '    结论：该线路可播放' : '    结论：该线路不可播放');
    }
    buffer.writeln();
  }

  final usable = <String>[];
  final blocked = <String>[];
  for (final key in order) {
    final bucket = grouped[key]!;
    final target = bucket.first.target;
    final hit = bucket.where((result) => result.playable).toList();
    if (hit.isEmpty) {
      blocked.add('${target.label} 无');
    } else {
      usable.add('${target.label} → ${_stageLabel(hit.first.stage)}');
    }
  }
  buffer
    ..writeln('汇总：')
    ..writeln('  可用线路：${usable.isEmpty ? '无' : usable.join('；')}')
    ..writeln('  不可用：${blocked.isEmpty ? '无' : blocked.join('；')}')
    ..writeln('（诊断只记录状态码与字节数，不含 Cookie 或完整地址）');
  return buffer.toString();
}
