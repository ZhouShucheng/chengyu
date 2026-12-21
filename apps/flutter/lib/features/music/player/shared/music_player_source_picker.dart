import 'package:material_ui/material_ui.dart';

import '../../../../capabilities/music_feed/music_feed.dart';
import '../../../../ui/ui.dart';
import '../../session/music_recommendation_controller.dart';

/// 弹出统一样式的「推荐源」选择面板，返回选中的来源 id；取消返回 null。
Future<String?> pickMusicFeedSource(
  BuildContext context,
  MusicRecommendationController recommendations,
) {
  final t = context.tokens;
  final currentId = recommendations.currentSourceInfo.id;
  return showPixelActionSheet<String>(
    context: context,
    title: '推荐源',
    actions: [
      for (final item in MusicFeedRegistry.descriptors)
        PixelSheetAction(
          icon: item.id == MusicFeedRegistry.localSourceInfo.id
              ? t.icons.folder
              : item.id == SodaMusicFeedSource.sourceInfo.id
              ? t.icons.flame
              : t.icons.public,
          label: item.id == currentId ? '${item.name}（当前）' : item.name,
          value: item.id,
        ),
    ],
  );
}

/// 顶部「推荐源」文字按钮与「更多」面板共用：选择后立即持久化并切换加载。
Future<void> showMusicFeedSourcePicker(
  BuildContext context,
  MusicRecommendationController recommendations,
) async {
  final picked = await pickMusicFeedSource(context, recommendations);
  if (!context.mounted || picked == null) return;
  await recommendations.switchSource(picked);
}
