import '../models.dart';
import 'resolve.dart';
import 'url.dart';

class _DouyinParser implements PlatformParser {
  const _DouyinParser();

  @override
  String get id => 'douyin';

  @override
  List<String> get hosts => douyinHosts.toList();

  @override
  bool matches(String input) => extractUrl(input) != null;

  @override
  Future<ResolvedMedia> resolve(
    String input,
    ParseAbortSignal signal,
    ResolveOptions options,
    MediaHost host,
  ) {
    final timeout = signal.withTimeout(
      options.direct ? host.directTimeoutMs : host.resolveTimeoutMs,
    );
    return resolveDouyin(input, timeout, options, host);
  }
}

const PlatformParser douyinParser = _DouyinParser();
