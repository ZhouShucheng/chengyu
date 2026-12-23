import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../capabilities/music_feed/music_feed.dart';
import '../../../../ui/ui.dart';
import '../../../platform_login/platform_login_page.dart';
import '../../../platform_login/qr_login_dialog.dart';
import '../../session/music_recommendation_controller.dart';

const _accountActionPrefix = '__account__:';

/// 弹出统一样式的「推荐源」选择面板：顶部「推荐源 / 登录可选」两个 tab，
/// 来源与账号分开展示；返回选中的来源 id 或账号动作，取消返回 null。
Future<String?> pickMusicFeedSource(
  BuildContext context,
  MusicRecommendationController recommendations,
) async {
  final t = context.tokens;
  final currentId = recommendations.currentSourceInfo.id;
  final login = recommendations.platformLogin;
  final sources = <PixelSheetAction<String>>[];
  final accounts = <PixelSheetAction<String>>[];
  for (final item in MusicFeedRegistry.descriptors) {
    sources.add(
      PixelSheetAction(
        icon: item.id == MusicFeedRegistry.localSourceInfo.id
            ? t.icons.folder
            : item.id == SodaMusicFeedSource.sourceInfo.id
            ? t.icons.flame
            : item.id == QqMusicFeedSource.sourceInfo.id
            ? t.icons.music
            : item.id == NeteaseMusicFeedSource.sourceInfo.id
            ? t.icons.music
            : item.id == BilibiliMusicFeedSource.sourceInfo.id
            ? t.icons.public
            : t.icons.public,
        label: item.id == currentId ? '${item.name}（当前）' : item.name,
        value: item.id,
      ),
    );
    final provider = login?.provider(item.id);
    if (provider != null) {
      final account = login!.account(item.id);
      accounts.add(
        PixelSheetAction(
          icon: t.icons.person,
          label: provider.name,
          trailing: account == null ? '未登录' : account.displayName,
          value: '$_accountActionPrefix${item.id}',
        ),
      );
    }
  }
  final tabs = <PixelSheetTab<String>>[
    PixelSheetTab(icon: t.icons.playlist, label: '推荐源', actions: sources),
    if (accounts.isNotEmpty)
      PixelSheetTab(icon: t.icons.person, label: '登录可选', actions: accounts),
  ];
  final picked = await showPixelTabbedActionSheet<String>(
    context: context,
    title: '推荐源',
    tabs: tabs,
  );
  if (picked == null || !picked.startsWith(_accountActionPrefix)) return picked;
  final providerId = picked.substring(_accountActionPrefix.length);
  if (!context.mounted || login == null) return null;
  final provider = login.provider(providerId);
  if (provider == null) return null;
  if (!login.vaultSupported) {
    showPixelToast(context, '当前平台不支持安全保存登录状态');
    return null;
  }
  if (login.isLoggedIn(provider.id)) {
    await Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => PlatformLoginPage(
          controller: login,
          settings: recommendations.settings,
        ),
      ),
    );
    return null;
  }
  final ok = await showPlatformQrLoginDialog(
    context,
    provider: provider,
    controller: login,
  );
  if (ok && context.mounted) {
    final account = login.account(provider.id);
    showPixelToast(context, '已登录：${account?.displayName ?? provider.name}');
  }
  return null;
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
