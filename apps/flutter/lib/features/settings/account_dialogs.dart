import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'account_format.dart';
import 'account_store.dart';

/// 账号资料中可单独修改的字段。
enum AccountField { name, email, phone }

/// 单独修改账号名、绑定邮箱或绑定电话；改邮箱需要当前密码。
Future<bool> showAccountFieldDialog(
  BuildContext context,
  AccountStore account,
  AccountField field,
) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: switch (field) {
      AccountField.name => '修改账号名',
      AccountField.email => '修改绑定邮箱',
      AccountField.phone => '修改绑定电话',
    },
    body: (_) => _AccountFieldForm(account: account, field: field),
  );
  return result == true;
}

class _AccountFieldForm extends StatefulWidget {
  const _AccountFieldForm({required this.account, required this.field});

  final AccountStore account;
  final AccountField field;

  @override
  State<_AccountFieldForm> createState() => _AccountFieldFormState();
}

class _AccountFieldFormState extends State<_AccountFieldForm> {
  late final _value = TextEditingController(
    text: switch (widget.field) {
      AccountField.name => widget.account.name ?? '',
      AccountField.email => widget.account.email ?? '',
      AccountField.phone => normalizeMainlandPhone(widget.account.phone ?? ''),
    },
  );
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (widget.field == AccountField.email) {
      if (_value.text.trim().isEmpty) {
        setState(() => _error = '请输入邮箱');
        return;
      }
      if (_password.text.isEmpty) {
        setState(() => _error = '修改邮箱需要输入当前密码');
        return;
      }
    }
    if (widget.field == AccountField.phone &&
        _value.text.trim().isNotEmpty &&
        !isMainlandMobile(_value.text)) {
      setState(() => _error = '请输入 11 位手机号');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.account.updateProfile(
      name: widget.field == AccountField.name
          ? _value.text
          : widget.account.name ?? '',
      email: widget.field == AccountField.email
          ? _value.text
          : widget.account.email ?? '',
      phone: widget.field == AccountField.phone
          ? normalizeMainlandPhone(_value.text)
          : widget.account.phone ?? '',
      currentPassword: widget.field == AccountField.email
          ? _password.text
          : null,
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
    final label = switch (widget.field) {
      AccountField.name => '账号名',
      AccountField.email => '绑定邮箱',
      AccountField.phone => '绑定电话',
    };
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.type.label),
          SizedBox(height: t.metrics.xs),
          PixelTextField(
            controller: _value,
            hint: switch (widget.field) {
              AccountField.name => '显示名称',
              AccountField.email => 'you@example.com',
              AccountField.phone => '138 0000 0000',
            },
            keyboardType: switch (widget.field) {
              AccountField.name => null,
              AccountField.email => TextInputType.emailAddress,
              AccountField.phone => TextInputType.phone,
            },
          ),
          if (widget.field == AccountField.phone) ...[
            SizedBox(height: t.metrics.xs),
            Text('请输入 11 位手机号，只作为联系资料保存。', style: t.type.caption),
          ],
          if (widget.field == AccountField.email) ...[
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
            MotionReplay(
              playOnMount: true,
              trigger: MotionTriggerKind.actionFail,
              signal: _error,
              child: Text(
                _error!,
                style: t.type.caption.copyWith(color: t.colors.danger),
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

/// 删除账号：输入当前密码确认，成功后关闭并返回 `true`。
Future<bool> showAccountDeleteDialog(
  BuildContext context,
  AccountStore account,
) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: '删除账号',
    subtitle: '删除账号后无法恢复，云端书签与同步数据会被一并删除；本机数据不受影响。',
    body: (_) => _AccountDeleteForm(account: account),
  );
  return result == true;
}

class _AccountDeleteForm extends StatefulWidget {
  const _AccountDeleteForm({required this.account});

  final AccountStore account;

  @override
  State<_AccountDeleteForm> createState() => _AccountDeleteFormState();
}

class _AccountDeleteFormState extends State<_AccountDeleteForm> {
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_saving) return;
    if (_password.text.isEmpty) {
      setState(() => _error = '请输入当前密码');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.account.deleteAccount(_password.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = widget.account.message ?? '删除失败';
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
          PixelTextField(controller: _password, hint: '输入当前密码', obscure: true),
          if (_error != null) ...[
            SizedBox(height: t.metrics.sm),
            MotionReplay(
              playOnMount: true,
              trigger: MotionTriggerKind.actionFail,
              signal: _error,
              child: Text(
                _error!,
                style: t.type.caption.copyWith(color: t.colors.danger),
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
                  onTap: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                ),
              ),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: PixelButton(
                  label: _saving ? '删除中…' : '确认删除',
                  danger: true,
                  expanded: true,
                  onTap: _saving ? null : _delete,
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
            MotionReplay(
              playOnMount: true,
              trigger: MotionTriggerKind.actionFail,
              signal: _error,
              child: Text(
                _error!,
                style: t.type.caption.copyWith(color: t.colors.danger),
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
