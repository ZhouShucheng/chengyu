import 'self_test_types.dart';

/// Web 端不加载本地解析引擎（解析走同源 `/api/direct`）。
Future<ParseSelfTestResult> runParseSelfTest() async {
  return const ParseSelfTestResult([
    SelfTestStage(title: '在线解析', ok: true, lines: ['当前平台通过在线解析服务获取直链']),
  ]);
}
