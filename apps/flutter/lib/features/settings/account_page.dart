import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_auth_dialog.dart';
import 'account_dialogs.dart';
import 'account_store.dart';

/// 已登录后的账号子页面：账号名、绑定邮箱 / 电话、修改密码、切换登录与退出。
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.account});

  final AccountStore account;

  Future<void> _editField(BuildContext context, AccountField field) async {
    final saved = await showAccountFieldDialog(context, account, field);
    if (!saved || !context.mounted) return;
    final message = switch (field) {
      AccountField.name => '账号名已保存',
      AccountField.email => '绑定邮箱已保存',
      AccountField.phone => '绑定电话已保存',
    };
    showPixelToast(context, message);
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
          final email = account.email?.trim() ?? '';
          final phone = account.phone?.trim() ?? '';
          return PixelPageList(
            children: [
              const PixelPageHeader(title: '账号', showBack: true),
              SizedBox(height: t.metrics.xl),
              PixelPanel(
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
                      value: email.isEmpty ? '去绑定' : _maskEmail(email),
                      onTap: () => _editField(context, AccountField.email),
                    ),
                    _infoTile(
                      context,
                      icon: t.icons.phone,
                      label: '绑定电话',
                      value: phone.isEmpty ? '去绑定' : _maskPhone(phone),
                      onTap: () => _editField(context, AccountField.phone),
                      last: true,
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
                      PixelSectionTitle(
                        icon: t.icons.shield,
                        text: '登录与安全',
                        compact: true,
                      ),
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

  static String _maskEmail(String value) {
    final at = value.indexOf('@');
    if (at <= 0) return value;
    final local = value.substring(0, at);
    final domain = value.substring(at);
    if (local.length <= 8) {
      if (local.length < 3) return '${'*' * local.length}$domain';
      return '${local[0]}'
          '${'*' * (local.length - 2)}'
          '${local[local.length - 1]}$domain';
    }
    return '${local.substring(0, 4)}'
        '${'*' * (local.length - 8)}'
        '${local.substring(local.length - 4)}$domain';
  }

  static String _maskPhone(String value) {
    final digits = value.replaceAll(RegExp(r'\s'), '');
    if (digits.length <= 2) return '*' * digits.length;
    final head = digits.length >= 6 ? 3 : 1;
    final tail = digits.length >= 6 ? 2 : 1;
    if (digits.length <= head + tail) return '*' * digits.length;
    return '${digits.substring(0, head)}'
        '${'*' * (digits.length - head - tail)}'
        '${digits.substring(digits.length - tail)}';
  }
}
