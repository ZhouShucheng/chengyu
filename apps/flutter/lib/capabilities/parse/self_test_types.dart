/// 自检的一段结果。每段独立成功，便于定位是引擎、解析链路还是计划映射的问题。
class SelfTestStage {
  const SelfTestStage({
    required this.title,
    required this.ok,
    this.lines = const [],
    this.error,
  });

  final String title;
  final bool ok;
  final List<String> lines;
  final String? error;
}

class ParseSelfTestResult {
  const ParseSelfTestResult(this.stages);

  final List<SelfTestStage> stages;

  bool get ok => stages.every((stage) => stage.ok);

  String get headline => ok ? '通过' : '失败';

  /// 第一处失败的原因，用于面板顶部的红色提示。
  String? get error {
    for (final stage in stages) {
      if (!stage.ok) return stage.error ?? '${stage.title}未通过';
    }
    return null;
  }
}
