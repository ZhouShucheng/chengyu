import '../models.dart';
import 'resolve.dart';
import 'url.dart';

final PlatformParser bilibiliParser = _BilibiliParser();

class _BilibiliParser implements PlatformParser {
  @override
  String get id => 'bilibili';

  @override
  List<String> get hosts => const ['b23.tv', 'bili2233.cn', 'bilibili.com'];

  @override
  bool matches(String input) {
    return matchBilibiliInput(input);
  }

  @override
  Future<ResolvedMedia> resolve(
    String input,
    ParseAbortSignal signal,
    ResolveOptions options,
    MediaHost host,
  ) {
    return resolveBilibili(input, signal, options, host);
  }
}
