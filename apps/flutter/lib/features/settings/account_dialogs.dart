import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_store.dart';

/// 修改账号名、绑定邮箱与绑定电话；改邮箱时需要当前密码。
Future<bool> showAccountProfileDialog(
  BuildContext context,
  AccountStore account,
) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: '修改账号资料',
    body: (_) => _AccountProfileForm(account: account),
  );
  return result == true;
}

class _AccountProfileForm extends StatefulWidget {
  const _AccountProfileForm({required this.account});

  final AccountStore account;

  @override
  State<_AccountProfileForm> createState() => _AccountProfileFormState();
}

class _AccountProfileFormState extends State<_AccountProfileForm> {
  late final _name = TextEditingController(text: widget.account.name ?? '');
  late final _email = TextEditingController(text: widget.account.email ?? '');
  late final _phone = TextEditingController(text: widget.account.phone ?? '');
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email.addListener(_onEmailChanged);
  }

  @override
  void dispose() {
    _email.removeListener(_onEmailChanged);
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  void _onEmailChanged() => setState(() {});

  bool get _emailChanged =>
      _email.text.trim().toLowerCase() !=
      (widget.account.email ?? '').trim().toLowerCase();

  Future<void> _save() async {
    if (_saving) return;
    if (_emailChanged && _password.text.isEmpty) {
      setState(() => _error = '修改邮箱需要输入当前密码');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.account.updateProfile(
      name: _name.text,
      email: _email.text,
      phone: _phone.text,
      currentPassword: _emailChanged ? _password.text : null,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = widget.account.message ?? '保存失败';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('账号名', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(controller: _name, hint: '显示名称'),
          SizedBox(height: t.metrics.sm),
          Text('绑定邮箱', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(
            controller: _email,
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
          ),
          SizedBox(height: t.metrics.sm),
          Text('绑定电话', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(
            controller: _phone,
            hint: '+86 138 0000 0000',
            keyboardType: TextInputType.phone,
          ),
          SizedBox(height: t.metrics.xs),
          Text('电话只作为联系资料保存，不会发送验证码。', style: t.type.caption),
          if (_emailChanged) ...[
            SizedBox(height: t.metrics.sm),
            Text('当前密码', style: t.type.label),
            SizedBox(height: t.metrics.xs),
            PixelTextField(
              controller: _password,
              hint: '修改邮箱需要验证',
              obscure: true,
            ),
          ],
          if (_error != null) ...[
            SizedBox(height: t.metrics.sm),
            Text(
              _error!,
              style: t.type.caption.copyWith(color: t.colors.danger),
            ),
          ],
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  label: '取消',
                  expanded: true,
                  onTap: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                ),
              ),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: PixelButton(
                  label: _saving ? '保存中…' : '保存',
                  primary: true,
                  expanded: true,
                  onTap: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 修改密码：校验当前密码与两次新密码。
Future<bool> showAccountPasswordDialog(
  BuildContext context,
  AccountStore account,
) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: '修改密码',
    body: (_) => _AccountPasswordForm(account: account),
  );
  return result == true;
}

class _AccountPasswordForm extends StatefulWidget {
  const _AccountPasswordForm({required this.account});

  final AccountStore account;

  @override
  State<_AccountPasswordForm> createState() => _AccountPasswordFormState();
}

class _AccountPasswordFormState extends State<_AccountPasswordForm> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_current.text.isEmpty) {
      setState(() => _error = '请输入当前密码');
      return;
    }
    if (_next.text.length < 8) {
      setState(() => _error = '新密码至少 8 位');
      return;
    }
    if (_next.text != _confirm.text) {
      setState(() => _error = '两次输入的新密码不一致');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.account.changePassword(_current.text, _next.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = widget.account.message ?? '修改失败';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('当前密码', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(controller: _current, hint: '输入当前密码', obscure: true),
          SizedBox(height: t.metrics.sm),
          Text('新密码', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(controller: _next, hint: '至少 8 位', obscure: true),
          SizedBox(height: t.metrics.sm),
          Text('确认新密码', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(controller: _confirm, hint: '再次输入新密码', obscure: true),
          if (_error != null) ...[
            SizedBox(height: t.metrics.sm),
            Text(
              _error!,
              style: t.type.caption.copyWith(color: t.colors.danger),
            ),
          ],
          SizedBox(height: t.metrics.md),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  label: '取消',
                  expanded: true,
                  onTap: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                ),
              ),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: PixelButton(
                  label: _saving ? '修改中…' : '修改密码',
                  primary: true,
                  expanded: true,
                  onTap: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
