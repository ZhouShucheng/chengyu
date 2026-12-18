import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_store.dart';

/// 同步与备份子页面：书签同步与平台 Cookie 同步。
class SyncBackupPage extends StatelessWidget {
  const SyncBackupPage({super.key, required this.account});

  final AccountStore account;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: account,
        builder: (context, _) {
          final signedIn = account.signedIn;
          final lastSync = account.lastSyncAt;
          return PixelPageList(
            children: [
              const PixelPageHeader(title: '同步与备份', showBack: true),
              SizedBox(height: t.metrics.xl),
              PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PixelSectionTitle(icon: t.icons.backup, text: '云端服务'),
                    SizedBox(height: t.metrics.md),
                    PixelField(
                      label: '服务地址',
                      value: account.baseUrl.isEmpty ? '未设置' : account.baseUrl,
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text(
                      account.cookieSession
                          ? '使用当前站点的登录状态。'
                          : '更换服务地址请先退出账号，再重新登录。',
                      style: t.type.caption,
                    ),
                  ],
                ),
              ),
              if (!signedIn) ...[
                SizedBox(height: t.metrics.lg),
                PixelEmptyState(icon: t.icons.backup, message: '登录后可以使用同步与备份。'),
              ] else ...[
                SizedBox(height: t.metrics.lg),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PixelSectionTitle(icon: t.icons.bookmarks, text: '书签同步'),
                      SizedBox(height: t.metrics.md),
                      Text('本机书签与云端保持同步。', style: t.type.caption),
                      if (lastSync != null) ...[
                        SizedBox(height: t.metrics.xs),
                        Text(
                          'rev ${account.rev} · 最近同步 ${_formatTime(lastSync)}',
                          style: t.type.caption,
                        ),
                      ],
                      SizedBox(height: t.metrics.md),
                      PixelButton(
                        label: account.busy ? '同步中…' : '立即同步书签',
                        primary: true,
                        expanded: true,
                        onTap: account.busy ? null : account.syncNow,
                      ),
                      if (account.conflict != null) ...[
                        SizedBox(height: t.metrics.md),
                        Text(
                          '另一台设备有更新，请选择保留方向：',
                          style: t.type.caption.copyWith(
                            color: t.colors.accent,
                          ),
                        ),
                        SizedBox(height: t.metrics.xs),
                        Row(
                          children: [
                            Expanded(
                              child: PixelButton(
                                label: '用本机覆盖',
                                expanded: true,
                                onTap: account.useLocal,
                              ),
                            ),
                            SizedBox(width: t.metrics.sm),
                            Expanded(
                              child: PixelButton(
                                label: '恢复云端',
                                expanded: true,
                                onTap: account.useRemote,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PixelSectionTitle(
                        icon: t.icons.public,
                        text: '平台 Cookie 同步',
                      ),
                      SizedBox(height: t.metrics.md),
                      PixelCheckbox(
                        checked: account.credentialSync,
                        label: '允许把平台 Cookie 同步到云端',
                        labelStyle: t.type.label,
                        onChanged: account.credentialSyncSupported
                            ? account.setCredentialSync
                            : (_) {},
                      ),
                      SizedBox(height: t.metrics.xs),
                      Text(
                        account.credentialSyncSupported
                            ? '默认关闭；开启后平台 Cookie 会离开设备并保存到云端。'
                            : '当前平台不支持安全存储，Cookie 同步不可用。',
                        style: t.type.caption,
                      ),
                      SizedBox(height: t.metrics.sm),
                      Row(
                        children: [
                          Expanded(
                            child: PixelButton(
                              label: '上传本机 Cookie',
                              expanded: true,
                              onTap:
                                  account.credentialSyncSupported &&
                                      !account.busy
                                  ? account.uploadCredentials
                                  : null,
                            ),
                          ),
                          SizedBox(width: t.metrics.sm),
                          Expanded(
                            child: PixelButton(
                              label: '拉取云端',
                              expanded: true,
                              onTap:
                                  account.credentialSyncSupported &&
                                      !account.busy
                                  ? account.pullCredentials
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: t.metrics.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: PixelButton(
                          label: '删除云端 Cookie 副本',
                          onTap:
                              account.credentialSyncSupported && !account.busy
                              ? account.clearCloudCredentials
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (account.message != null) ...[
                SizedBox(height: t.metrics.md),
                Text(
                  account.message!,
                  style: t.type.caption.copyWith(
                    color: account.conflict != null
                        ? t.colors.accent
                        : t.colors.label,
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _formatTime(DateTime time) =>
      time.toLocal().toIso8601String().replaceFirst('T', ' ').substring(0, 16);
}
