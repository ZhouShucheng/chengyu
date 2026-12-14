import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_store.dart';

/// 已登录后的账号子页面：账号信息、书签同步、平台 Cookie 同步与退出登录。
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.account});

  final AccountStore account;

  Future<void> _logout(BuildContext context) async {
    await account.logout();
    if (context.mounted) Navigator.of(context).maybePop();
  }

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
              const PixelPageHeader(title: '账号', showBack: true),
              SizedBox(height: t.metrics.xl),
              PixelPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PixelSectionTitle(icon: t.icons.person, text: '账号信息'),
                    SizedBox(height: t.metrics.md),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            account.email ?? '已登录',
                            style: t.type.heading,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          signedIn ? '已登录' : '未登录',
                          style: t.type.caption.copyWith(
                            color: signedIn ? t.colors.success : t.colors.muted,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelField(
                      label: '服务地址',
                      value: account.baseUrl.isEmpty ? '未设置' : account.baseUrl,
                    ),
                    SizedBox(height: t.metrics.xs),
                    Text('需要更换服务地址时，请先退出登录。', style: t.type.caption),
                  ],
                ),
              ),
              if (signedIn) ...[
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
                        onChanged: account.supported
                            ? account.setCredentialSync
                            : (_) {},
                      ),
                      SizedBox(height: t.metrics.xs),
                      Text(
                        account.supported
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
                              onTap: account.supported && !account.busy
                                  ? account.uploadCredentials
                                  : null,
                            ),
                          ),
                          SizedBox(width: t.metrics.sm),
                          Expanded(
                            child: PixelButton(
                              label: '拉取云端',
                              expanded: true,
                              onTap: account.supported && !account.busy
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
                          onTap: account.supported && !account.busy
                              ? account.clearCloudCredentials
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                PixelButton(
                  label: '退出登录',
                  danger: true,
                  expanded: true,
                  onTap: account.busy ? null : () => _logout(context),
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
