import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/platform_login/platform_login.dart';
import '../../ui/ui.dart';
import 'credential_import_dialog.dart';
import 'platform_login_controller.dart';

/// 设置 →「平台登录管理」：统一查看 App 内所有平台的登录账号，并可在这里
/// 导入登录态、刷新资料或退出登录。具体平台由 [PlatformLoginRegistry] 提供。
class PlatformLoginPage extends StatefulWidget {
  const PlatformLoginPage({super.key, required this.controller});

  final PlatformLoginController controller;

  @override
  State<PlatformLoginPage> createState() => _PlatformLoginPageState();
}

class _PlatformLoginPageState extends State<PlatformLoginPage> {
  String? _message;
  bool _messageIsError = false;
  String? _busyProvider;

  void _show(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  Future<void> _import(PlatformLoginProvider provider) async {
    if (!widget.controller.vaultSupported) {
      _show('当前平台不支持安全保存登录状态', error: true);
      return;
    }
    setState(() => _message = null);
    final ok = await showPlatformCredentialImportDialog(
      context,
      provider: provider,
      controller: widget.controller,
    );
    if (!mounted || !ok) return;
    _show('${provider.name}登录成功');
  }

  Future<void> _refresh(PlatformLoginProvider provider) async {
    if (_busyProvider != null) return;
    setState(() {
      _busyProvider = provider.id;
      _message = null;
    });
    try {
      final account = await widget.controller.refreshProfile(provider.id);
      if (!mounted) return;
      _show('账号资料已更新：${account.displayName}');
    } on PlatformLoginException catch (failure) {
      if (!mounted) return;
      _show(failure.message, error: true);
    } catch (_) {
      if (!mounted) return;
      _show('账号资料刷新失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busyProvider = null);
    }
  }

  Future<void> _logout(PlatformLoginProvider provider) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '退出登录',
      subtitle: '退出后将从本机移除 ${provider.name} 的登录状态。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(
          label: '退出登录',
          value: true,
          primary: true,
          danger: true,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.logout(provider.id);
    if (!mounted) return;
    _show('已退出 ${provider.name} 登录');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          const PixelPageHeader(title: '平台登录管理', showBack: true),
          SizedBox(height: t.metrics.lg),
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final providers = widget.controller.providers;
              if (providers.isEmpty) {
                return PixelPanel(child: Text('暂无可登录平台', style: t.type.body));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < providers.length; i += 1) ...[
                    _buildProviderPanel(context, providers[i]),
                    if (i != providers.length - 1)
                      SizedBox(height: t.metrics.lg),
                  ],
                ],
              );
            },
          ),
          if (_message != null) ...[
            SizedBox(height: t.metrics.md),
            Text(
              _message!,
              key: const ValueKey('platform-login-message'),
              style: t.type.caption.copyWith(
                color: _messageIsError ? t.colors.danger : t.colors.success,
              ),
            ),
          ],
          SizedBox(height: t.metrics.xl),
        ],
      ),
    );
  }

  Widget _buildProviderPanel(
    BuildContext context,
    PlatformLoginProvider provider,
  ) {
    final t = context.tokens;
    final account = widget.controller.account(provider.id);
    final loggedIn = account != null;
    final busy = _busyProvider == provider.id;
    return PixelPanel(
      key: ValueKey('platform-login-panel-${provider.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(
                t.icons.person,
                size: t.metrics.icon,
                color: t.colors.icon,
              ),
              SizedBox(width: t.metrics.sm),
              Expanded(child: Text(provider.name, style: t.type.heading)),
            ],
          ),
          SizedBox(height: t.metrics.md),
          Text(
            loggedIn ? '已登录：${account.displayName}' : '未登录',
            key: ValueKey('platform-login-status-${provider.id}'),
            style: t.type.body,
          ),
          if (loggedIn && account.accountId.trim().isNotEmpty) ...[
            SizedBox(height: t.metrics.xs),
            Text('账号 ID：${account.accountId}', style: t.type.caption),
          ],
          if (loggedIn && account.isVip) ...[
            SizedBox(height: t.metrics.xs),
            Text('会员账号', style: t.type.caption),
          ],
          SizedBox(height: t.metrics.md),
          Wrap(
            spacing: t.metrics.sm,
            runSpacing: t.metrics.sm,
            children: [
              if (!loggedIn)
                PixelButton(
                  key: ValueKey('platform-login-${provider.id}'),
                  label: '导入登录态',
                  primary: true,
                  onTap: widget.controller.vaultSupported
                      ? () => unawaited(_import(provider))
                      : null,
                )
              else ...[
                PixelButton(
                  key: ValueKey('platform-login-refresh-${provider.id}'),
                  label: busy ? '刷新中…' : '刷新资料',
                  onTap: busy ? null : () => unawaited(_refresh(provider)),
                ),
                PixelButton(
                  key: ValueKey('platform-login-logout-${provider.id}'),
                  label: '退出登录',
                  danger: true,
                  onTap: busy ? null : () => unawaited(_logout(provider)),
                ),
              ],
            ],
          ),
          if (!widget.controller.vaultSupported) ...[
            SizedBox(height: t.metrics.sm),
            Text('当前平台不支持安全保存登录状态。', style: t.type.caption),
          ],
        ],
      ),
    );
  }
}
