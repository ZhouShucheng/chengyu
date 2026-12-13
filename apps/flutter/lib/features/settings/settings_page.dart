import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/parse/self_test.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_panel.dart';
import '../themes/theme_controller.dart';
import 'account_store.dart';
import 'media_settings.dart';
import 'media_settings_panel.dart';

/// 设置页：外观、解析、账号与诊断。样式全部来自主题 token。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settings,
    required this.theme,
    required this.account,
    this.files,
  });

  final MediaSettingsStore settings;
  final ThemeController theme;
  final AccountStore account;
  final AppFiles? files;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final AppFiles _files;
  final _baseUrl = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _invite = TextEditingController();
  bool _testing = false;
  bool _accountSynced = false;
  String? _themeMessage;
  ParseSelfTestResult? _selfTest;

  @override
  void initState() {
    super.initState();
    _files = widget.files ?? createAppFiles();
    widget.account.addListener(_syncAccountFields);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncAccountFields();
    });
  }

  @override
  void dispose() {
    widget.account.removeListener(_syncAccountFields);
    _baseUrl.dispose();
    _email.dispose();
    _password.dispose();
    _invite.dispose();
    super.dispose();
  }

  void _syncAccountFields() {
    if (!mounted) return;
    if (!_accountSynced) {
      _accountSynced = true;
      _baseUrl.text = widget.account.baseUrl;
      _email.text = widget.account.email ?? '';
    }
    setState(() {});
  }

  Future<void> _saveBaseUrl() async {
    await widget.account.setBaseUrl(_baseUrl.text);
  }

  Future<void> _login() async {
    await widget.account.login(_email.text, _password.text);
    _password.clear();
  }

  Future<void> _register() async {
    await widget.account.register(_email.text, _password.text, _invite.text);
    _password.clear();
    _invite.clear();
  }

  Future<void> _logout() async {
    await widget.account.logout();
    _password.clear();
  }

  Future<void> _showThemePicker() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('选择主题', style: t.type.heading),
                SizedBox(height: t.metrics.sm),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final theme in widget.theme.themes)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () =>
                              Navigator.of(dialogContext).pop(theme.id),
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: t.metrics.md - 2,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  theme.id == widget.theme.currentId
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: t.metrics.icon,
                                  color: theme.id == widget.theme.currentId
                                      ? t.colors.accent
                                      : t.colors.muted,
                                ),
                                SizedBox(width: t.metrics.md),
                                Expanded(
                                  child: Text(theme.name, style: t.type.body),
                                ),
                                if (!widget.theme.isBuiltIn(theme.id))
                                  Text('自定义', style: t.type.caption),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.md),
                Align(
                  alignment: Alignment.centerRight,
                  child: PixelButton(
                    label: '取消',
                    onTap: () => Navigator.of(dialogContext).pop(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (selected != null) await widget.theme.select(selected);
  }

  Future<void> _installTheme() async {
    final bytes = await _files.pickFile();
    if (bytes == null) return;
    final result = await widget.theme.installBytes(bytes);
    if (!mounted) return;
    setState(() => _themeMessage = result.message);
  }

  Future<void> _installThemeJson() async {
    final raw = await _askThemeJson();
    if (raw == null || raw.trim().isEmpty) return;
    final result = await widget.theme.installJson(raw);
    if (!mounted) return;
    setState(() => _themeMessage = result.message);
  }

  Future<String?> _askThemeJson() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final t = dialogContext.tokens;
        return Dialog(
          backgroundColor: t.colors.panel,
          insetPadding: EdgeInsets.all(t.metrics.lg),
          child: PixelPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('粘贴主题 JSON', style: t.type.heading),
                SizedBox(height: t.metrics.sm),
                Text(
                  '需要 id、name 与 colors；可以先用「导出」得到一份模板。',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.sm),
                PixelTextField(
                  controller: controller,
                  hint: '{"version":1,"format":"toolbox-theme",…}',
                  minLines: 5,
                  maxLines: 9,
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: '取消',
                        expanded: true,
                        onTap: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '安装',
                        primary: true,
                        expanded: true,
                        onTap: () =>
                            Navigator.of(dialogContext).pop(controller.text),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(controller.dispose);
  }

  Future<void> _exportTheme() async {
    try {
      final bytes = await widget.theme.exportBytes();
      final support = await _files.supportDir();
      final temp = '$support/export-theme.tooltheme';
      await _files.writeBytes(temp, bytes);
      final saved = await _files.saveToDownloads(
        temp,
        '${widget.theme.current.name}.tooltheme',
      );
      await _files.deleteFile(temp);
      if (!mounted) return;
      setState(() => _themeMessage = '已导出到 $saved');
    } catch (error) {
      if (!mounted) return;
      setState(() => _themeMessage = '导出失败：$error');
    }
  }

  Future<void> _uninstallTheme() async {
    final id = widget.theme.currentId;
    if (widget.theme.isBuiltIn(id)) {
      setState(() => _themeMessage = '内置主题不能删除');
      return;
    }
    await widget.theme.uninstall(id);
    if (!mounted) return;
    setState(() => _themeMessage = '已删除自定义主题');
  }

  Future<void> _runSelfTest() async {
    setState(() {
      _testing = true;
      _selfTest = null;
    });
    final result = await runParseSelfTest();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _selfTest = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: t.metrics.pagePadding,
      children: [
        Text('设置', style: t.type.display),
        SizedBox(height: t.metrics.sm),
        Text('外观、解析、账号与数据同步；所有设置只保存在本机。', style: t.type.caption),
        SizedBox(height: t.metrics.xl),
        PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, Icons.palette_outlined, '外观'),
              SizedBox(height: t.metrics.md),
              Text('当前主题', style: t.type.label),
              SizedBox(height: t.metrics.sm),
              PixelSelect(
                value: widget.theme.current.name,
                onTap: _showThemePicker,
              ),
              SizedBox(height: t.metrics.md - 2),
              Row(
                children: [
                  Expanded(
                    child: PixelActionButton(
                      icon: Icons.add,
                      label: '新建',
                      primary: true,
                      onTap: _installThemeJson,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: PixelActionButton(
                      icon: Icons.file_upload_outlined,
                      label: '安装',
                      onTap: _installTheme,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: PixelActionButton(
                      icon: Icons.file_download_outlined,
                      label: '导出',
                      onTap: _exportTheme,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: PixelActionButton(
                      icon: Icons.delete_outline,
                      label: '删除',
                      onTap: _uninstallTheme,
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.metrics.md - 2),
              Text(
                '内置 2 套主题（像素深 / 浅）；安装的 .tooltheme 只改色板与底纹，不执行任意样式。'
                '右下角快捷按钮可循环切换主题。',
                style: t.type.caption,
              ),
              if (_themeMessage != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  _themeMessage!,
                  style: t.type.caption.copyWith(color: t.colors.success),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: t.metrics.lg),
        ListenableBuilder(
          listenable: widget.settings,
          builder: (context, _) {
            final concurrency = widget.settings.settings.downloadConcurrency;
            return PixelPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle(context, Icons.download_outlined, '下载'),
                  SizedBox(height: t.metrics.md),
                  Text('同时下载任务数', style: t.type.label),
                  SizedBox(height: t.metrics.sm),
                  PixelSegmented(
                    options: const [
                      (icon: Icons.looks_one_outlined, label: '1'),
                      (icon: Icons.looks_two_outlined, label: '2'),
                      (icon: Icons.looks_3_outlined, label: '3'),
                      (icon: Icons.looks_4_outlined, label: '4'),
                    ],
                    selected: concurrency - 1,
                    onChanged: (index) =>
                        widget.settings.setDownloadConcurrency(index + 1),
                  ),
                  SizedBox(height: t.metrics.xs),
                  Text(
                    '建议 2；可调范围 1–4。下载按网络并发，ffmpeg 合流 / 抽轨仍串行，'
                    '避免多个任务同时抢 CPU。',
                    style: t.type.caption,
                  ),
                ],
              ),
            );
          },
        ),
        SizedBox(height: t.metrics.lg),
        MediaSettingsPanel(store: widget.settings),
        SizedBox(height: t.metrics.lg),
        PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionTitle(context, Icons.person_outline, '账号与同步'),
              SizedBox(height: t.metrics.md),
              Text(
                '注册需要邀请码。登录后用 Bearer 访问云端；本机解析与下载不需要账号。',
                style: t.type.caption,
              ),
              SizedBox(height: t.metrics.md),
              Text('服务地址', style: t.type.label),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _baseUrl,
                hint: 'https://your-resolver.example.com',
                keyboardType: TextInputType.url,
                onSubmitted: (_) => _saveBaseUrl(),
              ),
              SizedBox(height: t.metrics.xs),
              Row(
                children: [
                  PixelButton(label: '保存地址', onTap: _saveBaseUrl),
                  const Spacer(),
                  Text(
                    widget.account.signedIn ? '已登录' : '未登录',
                    style: t.type.caption.copyWith(
                      color: widget.account.signedIn
                          ? t.colors.success
                          : t.colors.muted,
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              if (widget.account.signedIn) ...[
                Text(widget.account.email ?? '已登录', style: t.type.body),
                SizedBox(height: t.metrics.xs),
                Text(
                  '书签 rev ${widget.account.rev}'
                  '${widget.account.lastSyncAt == null ? '' : ' · 最近同步 ${widget.account.lastSyncAt!.toLocal().toIso8601String().replaceFirst('T', ' ').substring(0, 16)}'}',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: widget.account.busy ? '同步中…' : '立即同步书签',
                        primary: true,
                        expanded: true,
                        onTap: widget.account.busy
                            ? null
                            : widget.account.syncNow,
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '退出登录',
                        expanded: true,
                        onTap: widget.account.busy ? null : _logout,
                      ),
                    ),
                  ],
                ),
                if (widget.account.conflict != null) ...[
                  SizedBox(height: t.metrics.md),
                  Text(
                    '另一台设备有更新，请选择保留方向：',
                    style: t.type.caption.copyWith(color: t.colors.accent),
                  ),
                  SizedBox(height: t.metrics.xs),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: '用本机覆盖',
                          expanded: true,
                          onTap: widget.account.useLocal,
                        ),
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: PixelButton(
                          label: '恢复云端',
                          expanded: true,
                          onTap: widget.account.useRemote,
                        ),
                      ),
                    ],
                  ),
                ],
                SizedBox(height: t.metrics.md + 2),
                Container(height: 1, color: t.colors.shade),
                SizedBox(height: t.metrics.md + 2),
                PixelCheckbox(
                  checked: widget.account.credentialSync,
                  label: '允许把平台 Cookie 同步到云端',
                  onChanged: widget.account.supported
                      ? widget.account.setCredentialSync
                      : (_) {},
                ),
                SizedBox(height: t.metrics.xs),
                Text(
                  widget.account.supported
                      ? '默认关闭；服务端 AES-256-GCM 加密存储。上传后原始 Cookie 会离开设备。'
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
                        onTap: widget.account.supported && !widget.account.busy
                            ? widget.account.uploadCredentials
                            : null,
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: PixelButton(
                        label: '拉取云端',
                        expanded: true,
                        onTap: widget.account.supported && !widget.account.busy
                            ? widget.account.pullCredentials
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
                    onTap: widget.account.supported && !widget.account.busy
                        ? widget.account.clearCloudCredentials
                        : null,
                  ),
                ),
              ] else ...[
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
                SizedBox(height: t.metrics.sm),
                Text('邀请码（仅注册）', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelTextField(controller: _invite, hint: '注册邀请码'),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: widget.account.busy ? '登录中…' : '登录',
                        primary: true,
                        expanded: true,
                        onTap: widget.account.busy ? null : _login,
                      ),
                    ),
                    SizedBox(width: t.metrics.md),
                    Expanded(
                      child: PixelButton(
                        label: '注册',
                        expanded: true,
                        onTap: widget.account.busy ? null : _register,
                      ),
                    ),
                  ],
                ),
              ],
              if (widget.account.message != null) ...[
                SizedBox(height: t.metrics.md),
                Text(
                  widget.account.message!,
                  style: t.type.caption.copyWith(
                    color: widget.account.conflict != null
                        ? t.colors.accent
                        : t.colors.label,
                  ),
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
              _sectionTitle(context, Icons.health_and_safety_outlined, '诊断'),
              SizedBox(height: t.metrics.md),
              Text(
                '三段自检都在设备本地完成，不访问外网：QuickJS 与 parse bundle、固定样本解析链路、ffmpeg 原生执行。',
                style: t.type.caption,
              ),
              SizedBox(height: t.metrics.md + 2),
              PixelButton(
                label: _testing ? '自检中…' : '运行解析自检',
                primary: true,
                onTap: _testing ? null : _runSelfTest,
              ),
              if (_selfTest != null) ...[
                SizedBox(height: t.metrics.md),
                Text(
                  '结果：${_selfTest!.headline}',
                  style: t.type.body.copyWith(
                    color: _selfTest!.ok ? t.colors.success : t.colors.danger,
                  ),
                ),
                for (final stage in _selfTest!.stages) ...[
                  SizedBox(height: t.metrics.md - 2),
                  Text(
                    '${stage.ok ? '✓' : '✗'} ${stage.title}',
                    style: t.type.caption.copyWith(
                      color: stage.ok ? t.colors.success : t.colors.danger,
                    ),
                  ),
                  for (final line in stage.lines)
                    Text('  $line', style: t.type.caption),
                  if (stage.error != null)
                    Text(
                      '  ${stage.error}',
                      style: t.type.caption.copyWith(color: t.colors.danger),
                    ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, IconData icon, String text) {
    final t = context.tokens;
    return Row(
      children: [
        Icon(icon, size: t.metrics.iconSmall + 2, color: t.colors.label),
        SizedBox(width: t.metrics.sm),
        Text(text, style: t.type.heading),
      ],
    );
  }
}
