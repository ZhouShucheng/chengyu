import '../models.dart';
import 'resolve.dart';
import 'url.dart';

class _KuaishouParser implements PlatformParser {
  const _KuaishouParser();

  @override
  String get id => 'kuaishou';

  @override
  List<String> get hosts => [...kuaishouHosts];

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
    return resolveKuaishou(input, timeout, options, host);
  }
}

final PlatformParser kuaishouParser = _KuaishouParser();
