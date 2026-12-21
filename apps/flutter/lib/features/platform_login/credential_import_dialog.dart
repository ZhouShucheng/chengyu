import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/platform_login/platform_login.dart';
import '../../ui/ui.dart';
import 'platform_login_controller.dart';

/// 通用平台登录态导入弹窗：粘贴平台登录 Cookie，校验成功后保存登录态；
/// 与具体平台、推荐源和音乐播放器解耦。
Future<bool> showPlatformCredentialImportDialog(
  BuildContext context, {
  required PlatformLoginProvider provider,
  required PlatformLoginController controller,
}) async {
  final result = await showPixelDialog<bool>(
    context: context,
    title: '${provider.name}导入登录态',
    body: (_) => _PlatformCredentialImportBody(
      provider: provider,
      controller: controller,
    ),
    actions: const [PixelDialogAction<bool>(label: '关闭', value: false)],
  );
  return result == true;
}

class _PlatformCredentialImportBody extends StatefulWidget {
  const _PlatformCredentialImportBody({
    required this.provider,
    required this.controller,
  });

  final PlatformLoginProvider provider;
  final PlatformLoginController controller;

  @override
  State<_PlatformCredentialImportBody> createState() =>
      _PlatformCredentialImportBodyState();
}

class _PlatformCredentialImportBodyState
    extends State<_PlatformCredentialImportBody> {
  final TextEditingController _input = TextEditingController();
  bool _importing = false;
  String? _error;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _error = null;
    });
    try {
      await widget.controller.importCredential(widget.provider.id, _input.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PlatformLoginException catch (failure) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = '导入失败，请稍后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PixelTextField(
            key: const ValueKey('platform-credential-input'),
            controller: _input,
            hint: widget.provider.importHint,
            minLines: 3,
            maxLines: 5,
            verticalAlignTop: true,
            readOnly: _importing,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          SizedBox(height: t.metrics.xs),
          Text('登录信息仅保存在本机，请勿分享给他人。', style: t.type.caption),
          if (_error != null) ...[
            SizedBox(height: t.metrics.sm),
            Text(
              _error!,
              key: const ValueKey('platform-credential-error'),
              style: t.type.caption.copyWith(color: t.colors.danger),
            ),
          ],
          SizedBox(height: t.metrics.md),
          PixelButton(
            key: const ValueKey('platform-credential-submit'),
            label: _importing ? '导入中…' : '导入',
            primary: true,
            onTap: _importing ? null : () => unawaited(_submit()),
          ),
        ],
      ),
    );
  }
}
