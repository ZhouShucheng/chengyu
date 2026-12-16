import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 尚未开发模块的占位页；后续直接替换模块构造器里的真实页面。
class ComingSoonPage extends StatelessWidget {
  const ComingSoonPage({super.key, required this.title, required this.icon});

  final String title;
  final ThemeIcon icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: PixelEmptyState(icon: icon, message: '$title即将推出'),
    );
  }
}
