import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_auth_dialog.dart';
import 'account_dialogs.dart';
import 'account_format.dart';
import 'account_store.dart';

/// 已登录后的账号子页面：账号名、绑定邮箱 / 电话、修改密码、切换登录、退出与删除账号。
class AccountPage extends StatelessWidget {
  AccountPage({super.key, required this.account});

  final AccountStore account;
  final GlobalKey _fieldsKey = GlobalKey();
  final GlobalKey _securityKey = GlobalKey();

  Future<void> _editField(BuildContext context, AccountField field) async {
    final saved = await showAccountFieldDialog(context, account, field);
    if (!saved || !context.mounted) return;
    final message = switch (field) {
      AccountField.name => '账号名已保存',
      AccountField.email => '绑定邮箱已保存',
      AccountField.phone => '绑定电话已保存',
    };
    showPixelToast(context, message, anchorKey: _fieldsKey);
  }

  Future<void> _changePassword(BuildContext context) async {
    final changed = await showAccountPasswordDialog(context, account);
    if (changed && context.mounted) {
      showPixelToast(context, '密码已修改', anchorKey: _securityKey);
    }
  }

  Future<void> _switchAccount(BuildContext context) async {
    final switched = await showAccountAuthDialog(
      context,
      account,
      switchAccount: true,
    );
    if (switched && context.mounted) {
      showPixelToast(context, '已切换账号', anchorKey: _securityKey);
    }
  }

  Future<void> _logout(BuildContext context) async {
    await account.logout();
    if (context.mounted) Navigator.of(context).maybePop();
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final deleted = await showAccountDeleteDialog(context, account);
    if (deleted && context.mounted) Navigator.of(context).maybePop();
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
          final email = account.email?.trim() ?? '';
          final phone = account.phone?.trim() ?? '';
          return PixelPageList(
            children: [
              const PixelPageHeader(title: '账号', showBack: true),
              SizedBox(height: t.metrics.xl),
              KeyedSubtree(
                key: _fieldsKey,
                child: PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _infoTile(
                        context,
                        icon: t.icons.person,
                        label: '账号名',
                        value: name.isEmpty ? '未设置' : name,
                        onTap: () => _editField(context, AccountField.name),
                      ),
                      _infoTile(
                        context,
                        icon: t.icons.mail,
                        label: '绑定邮箱',
                        value: email.isEmpty ? '去绑定' : maskEmail(email),
                        onTap: () => _editField(context, AccountField.email),
                      ),
                      _infoTile(
                        context,
                        icon: t.icons.phone,
                        label: '绑定电话',
                        value: phone.isEmpty ? '去绑定' : maskPhone(phone),
                        onTap: () => _editField(context, AccountField.phone),
                        last: true,
                      ),
                    ],
                  ),
                ),
              ),
              if (signedIn) ...[
                SizedBox(height: t.metrics.lg),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PixelSectionTitle(
                        icon: t.icons.shield,
                        text: '登录与安全',
                        compact: true,
                      ),
                      SizedBox(height: t.metrics.md),
                      KeyedSubtree(
                        key: _securityKey,
                        child: Row(
                          key: const ValueKey('account-security-actions'),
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
                      ),
                      SizedBox(height: t.metrics.md),
                      PixelButton(
                        label: '退出登录',
                        danger: true,
                        expanded: true,
                        onTap: account.busy ? null : () => _logout(context),
                      ),
                      SizedBox(height: t.metrics.sm),
                      PixelButton(
                        label: '删除账号',
                        danger: true,
                        expanded: true,
                        onTap: account.busy
                            ? null
                            : () => _deleteAccount(context),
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

  Widget _infoTile(
    BuildContext context, {
    required ThemeIcon icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    bool last = false,
  }) {
    final t = context.tokens;
    return PixelListTile(
      last: last,
      padding: EdgeInsets.zero,
      child: PixelInfoRow(
        icon: icon,
        label: label,
        value: value,
        onTap: onTap,
        padding: t.metrics.panelPadding,
      ),
    );
  }
}
