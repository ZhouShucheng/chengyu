/// 空状态事件可使用的内置视觉动效素材。
///
/// 素材只能来自 App 内置清单；目录成品与主题高级配置都只存 [key]，
/// 不接受任意文件路径或外部资源。
enum MotionVisualKind {
  musicRecord(
    key: 'musicRecord',
    label: '唱片声波',
    asset: 'assets/motion/empty_music_record.json',
  );

  const MotionVisualKind({
    required this.key,
    required this.label,
    required this.asset,
  });

  final String key;
  final String label;
  final String asset;

  static MotionVisualKind? parse(String value) {
    final text = value.trim();
    for (final visual in values) {
      if (visual.key == text) return visual;
    }
    return null;
  }
}
