import 'baidu/parser.dart';
import 'bilibili/parser.dart';
import 'douyin/parser.dart';
import 'kuaishou/parser.dart';
import 'weibo/parser.dart';
import 'models.dart';

export 'douyin/format.dart' show ratioUrl, ratiosForMaxHeight;
export 'shared/filename.dart'
    show FileNameTemplates, defaultFileNameTemplates, validateFileNameTemplates;
export 'shared/naming.dart'
    show NamedMediaAssets, nameCoverFileName, nameMediaAssets;
export 'shared/plan.dart' show toMediaPlan;

final List<PlatformParser> parsers = [
  douyinParser,
  kuaishouParser,
  bilibiliParser,
  baiduParser,
  weiboParser,
];

PlatformParser? pickParser(List<PlatformParser> list, String input) {
  for (final parser in list) {
    if (parser.matches(input)) return parser;
  }
  return null;
}

/// 可移植解析入口：只依赖注入的 MediaHost。
Future<ResolvedMedia> parseInput(
  String input,
  ParseAbortSignal signal,
  ResolveOptions options,
  MediaHost host,
) async {
  final parser = pickParser(parsers, input);
  if (parser == null) {
    throw const ParseAppError('UNSUPPORTED_PLATFORM', '暂不支持该平台或链接格式', 400);
  }
  return parser.resolve(input, signal, options, host);
}
