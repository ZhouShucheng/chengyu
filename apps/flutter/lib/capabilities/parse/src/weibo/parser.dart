import '../models.dart';
import 'resolve.dart';
import 'url.dart';

class _WeiboParser implements PlatformParser {
  const _WeiboParser();

  @override
  String get id => 'weibo';

  @override
  List<String> get hosts => [...weiboHosts];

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
    return resolveWeibo(input, timeout, options, host);
  }
}

final PlatformParser weiboParser = _WeiboParser();
