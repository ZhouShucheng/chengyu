import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'media_settings.dart';
import 'media_settings_panel.dart';

/// 解析设置子页面：默认画质、文件名模板、平台 Cookie、第三方兜底。
class MediaSettingsPage extends StatelessWidget {
  const MediaSettingsPage({super.key, required this.store});

  final MediaSettingsStore store;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '解析', showBack: true),
          SizedBox(height: t.metrics.xl),
          MediaSettingsPanel(store: store),
        ],
      ),
    );
  }
}
