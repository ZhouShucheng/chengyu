import '../models.dart';
import 'resolve.dart';
import 'url.dart';

class _BaiduParser implements PlatformParser {
  const _BaiduParser();

  @override
  String get id => 'baidu';

  @override
  List<String> get hosts => [...baiduHosts];

  @override
  bool matches(String input) => extractUrl(input) != null;

  @override
  Future<ResolvedMedia> resolve(
    String input,
    ParseAbortSignal signal,
    ResolveOptions options,
    MediaHost host,
  ) {
    final timeoutMs = options.direct
        ? host.directTimeoutMs
        : host.resolveTimeoutMs;
    final timeout = signal.withTimeout(timeoutMs);
    return resolveBaidu(input, timeout, options, host);
  }
}

final PlatformParser baiduParser = _BaiduParser();
