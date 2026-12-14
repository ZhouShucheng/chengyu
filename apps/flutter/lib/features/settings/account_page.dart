import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_auth_dialog.dart';
import 'account_dialogs.dart';
import 'account_store.dart';

/// 已登录后的账号子页面：账号名、绑定邮箱 / 电话、修改密码、切换登录与退出。
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.account});

  final AccountStore account;

  Future<void> _editProfile(BuildContext context) async {
    final saved = await showAccountProfileDialog(context, account);
    if (saved && context.mounted) showPixelToast(context, '账号资料已保存');
  }

  Future<void> _changePassword(BuildContext context) async {
    final changed = await showAccountPasswordDialog(context, account);
    if (changed && context.mounted) showPixelToast(context, '密码已修改');
  }

  Future<void> _switchAccount(BuildContext context) async {
    final switched = await showAccountAuthDialog(
      context,
      account,
      switchAccount: true,
    );
    if (switched && context.mounted) showPixelToast(context, '已切换账号');
  }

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
          final name = account.name?.trim() ?? '';
          final phone = account.phone?.trim() ?? '';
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
                    PixelField(
                      label: '账号名',
                      value: name.isEmpty ? '未设置' : name,
                    ),
                    SizedBox(height: t.metrics.sm),
                    PixelField(label: '绑定邮箱', value: account.email ?? '未绑定'),
                    SizedBox(height: t.metrics.sm),
                    PixelField(
                      label: '绑定电话',
                      value: phone.isEmpty ? '未绑定' : phone,
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelButton(
                      label: '修改资料',
                      primary: true,
                      expanded: true,
                      onTap: signedIn ? () => _editProfile(context) : null,
                    ),
                  ],
                ),
              ),
              if (signedIn) ...[
                SizedBox(height: t.metrics.lg),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PixelSectionTitle(icon: t.icons.shield, text: '登录与安全'),
                      SizedBox(height: t.metrics.md),
                      Row(
                        children: [
                          Expanded(
                            child: PixelButton(
                              label: '修改密码',
                              expanded: true,
                              onTap: account.busy
                                  ? null
                                  : () => _changePassword(context),
                            ),
                          ),
                          SizedBox(width: t.metrics.sm),
                          Expanded(
                            child: PixelButton(
                              label: '切换登录',
                              expanded: true,
                              onTap: account.busy
                                  ? null
                                  : () => _switchAccount(context),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: t.metrics.md),
                      PixelButton(
                        label: '退出登录',
                        danger: true,
                        expanded: true,
                        onTap: account.busy ? null : () => _logout(context),
                      ),
                    ],
                  ),
                ),
              ],
              if (account.message != null) ...[
                SizedBox(height: t.metrics.md),
                Text(account.message!, style: t.type.caption),
              ],
            ],
          );
        },
      ),
    );
  }
}
