import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_store.dart';

/// 未登录时弹出的登录 / 注册窗口；[switchAccount] 用于账号页切换登录。
///
/// 返回 `true` 表示登录或注册成功；关闭窗口返回 `null`。
Future<bool> showAccountAuthDialog(
  BuildContext context,
  AccountStore account, {
  bool switchAccount = false,
}) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: switchAccount ? '切换登录' : '登录 / 注册',
    subtitle: switchAccount
        ? '登录另一个账号；本机数据保留，云端数据按账号分开。'
        : account.credentialSyncSupported
        ? '登录后可同步书签与平台 Cookie。'
        : '登录后可同步书签。',
    body: (_) =>
        _AccountAuthForm(account: account, switchAccount: switchAccount),
  );
  return result == true;
}

class _AccountAuthForm extends StatefulWidget {
  const _AccountAuthForm({required this.account, required this.switchAccount});

  final AccountStore account;
  final bool switchAccount;

  @override
  State<_AccountAuthForm> createState() => _AccountAuthFormState();
}

class _AccountAuthFormState extends State<_AccountAuthForm> {
  late final _baseUrl = TextEditingController(text: widget.account.baseUrl);
  late final _email = TextEditingController(
    text: widget.switchAccount ? '' : (widget.account.email ?? ''),
  );
  final _password = TextEditingController();
  final _invite = TextEditingController();
  bool _register = false;

  @override
  void dispose() {
    _baseUrl.dispose();
    _email.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.account.busy) return;
    FocusScope.of(context).unfocus();
    if (!widget.account.cookieSession) {
      await widget.account.setBaseUrl(_baseUrl.text);
    }
    final ok = _register
        ? await widget.account.register(
            _email.text,
            _password.text,
            _invite.text,
          )
        : widget.switchAccount
        ? await widget.account.switchAccount(_email.text, _password.text)
        : await widget.account.login(_email.text, _password.text);
    if (!mounted) return;
    if (ok) {
      _password.clear();
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.account,
      builder: (context, _) {
        final account = widget.account;
        final message = account.message;
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelSegmented(
                options: [
                  (icon: t.icons.person, label: '登录'),
                  (icon: t.icons.addLink, label: '注册'),
                ],
                selected: _register ? 1 : 0,
                onChanged: account.busy
                    ? (_) {}
                    : (index) => setState(() => _register = index == 1),
              ),
              SizedBox(height: t.metrics.md),
              if (!account.cookieSession) ...[
                Text('服务地址', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelTextField(
                  controller: _baseUrl,
                  hint: 'https://your-resolver.example.com',
                  keyboardType: TextInputType.url,
                ),
                SizedBox(height: t.metrics.sm),
              ],
              Text('邮箱', style: t.type.label),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _email,
                hint: 'you@example.com',
                keyboardType: TextInputType.emailAddress,
              ),
              SizedBox(height: t.metrics.sm),
              Text('密码', style: t.type.label),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _password,
                hint: '至少 8 位',
                obscure: true,
              ),
              if (_register) ...[
                SizedBox(height: t.metrics.sm),
                Text('邀请码', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelTextField(controller: _invite, hint: '注册邀请码'),
              ],
              if (message != null) ...[
                SizedBox(height: t.metrics.sm),
                MotionReplay(
                  playOnMount: true,
                  trigger: account.conflict == null
                      ? MotionTriggerKind.actionFail
                      : MotionTriggerKind.contentSwap,
                  signal: message,
                  child: Text(
                    message,
                    style: t.type.caption.copyWith(
                      color: account.conflict != null
                          ? t.colors.accent
                          : t.colors.label,
                    ),
                  ),
                ),
              ],
              SizedBox(height: t.metrics.md),
              Row(
                children: [
                  Expanded(
                    child: PixelButton(
                      label: '取消',
                      expanded: true,
                      onTap: account.busy
                          ? null
                          : () => Navigator.of(context).pop(),
                    ),
                  ),
                  SizedBox(width: t.metrics.md),
                  Expanded(
                    child: PixelButton(
                      label: account.busy
                          ? (_register ? '注册中…' : '登录中…')
                          : (_register ? '注册' : '登录'),
                      primary: true,
                      expanded: true,
                      onTap: account.busy ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
