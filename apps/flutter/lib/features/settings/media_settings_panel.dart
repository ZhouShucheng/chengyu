import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'media_settings.dart';

/// 解析设置：画质上限、文件名模板、平台 Cookie、第三方兜底。
///
/// Cookie 与第三方密钥只通过 [CredentialVault] 保存；输入框不会显示已保存的
/// 明文，只提示「已配置」，重新输入才会覆盖。
class MediaSettingsPanel extends StatefulWidget {
  const MediaSettingsPanel({super.key, required this.store});

  final MediaSettingsStore store;

  @override
  State<MediaSettingsPanel> createState() => _MediaSettingsPanelState();
}

class _MediaSettingsPanelState extends State<MediaSettingsPanel> {
  static const _platforms = [
    (id: 'douyin', label: '抖音 Cookie'),
    (id: 'kuaishou', label: '快手 Cookie'),
    (id: 'bilibili', label: 'B 站 Cookie（SESSDATA）'),
  ];

  final _video = TextEditingController();
  final _images = TextEditingController();
  final _live = TextEditingController();
  final _thirdUrl = TextEditingController();
  final _thirdKey = TextEditingController();
  final _cookieControllers = <String, TextEditingController>{};
  int _quality = 0;
  bool _synced = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    for (final platform in _platforms) {
      _cookieControllers[platform.id] = TextEditingController();
    }
    _quality = _qualityIndex(widget.store.settings.maxHeight);
    widget.store.addListener(_syncFromStore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncFromStore();
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_syncFromStore);
    _video.dispose();
    _images.dispose();
    _live.dispose();
    _thirdUrl.dispose();
    _thirdKey.dispose();
    for (final controller in _cookieControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  static int _qualityIndex(int? maxHeight) => switch (maxHeight) {
    null => 0,
    1080 => 1,
    720 => 2,
    480 => 3,
    _ => 0,
  };

  static int? _maxHeightFor(int index) => switch (index) {
    1 => 1080,
    2 => 720,
    3 => 480,
    _ => null,
  };

  void _syncFromStore() {
    final settings = widget.store.settings;
    if (_synced) {
      setState(() {});
      return;
    }
    _synced = true;
    _video.text = settings.videoTemplate;
    _images.text = settings.imagesTemplate;
    _live.text = settings.liveTemplate;
    _thirdUrl.text = settings.thirdPartyUrl;
    _quality = _qualityIndex(settings.maxHeight);
    setState(() {});
  }

  Future<void> _saveQuality(int index) async {
    setState(() => _quality = index);
    await widget.store.setMaxHeight(_maxHeightFor(index));
    _show('已保存画质上限');
  }

  Future<void> _saveTemplates() async {
    await widget.store.setTemplates(
      video: _video.text,
      images: _images.text,
      live: _live.text,
    );
    _show('已保存文件名模板');
  }

  Future<void> _saveThirdParty(bool enabled) async {
    try {
      final current = widget.store.settings;
      final key = _thirdKey.text.trim();
      await widget.store.setThirdParty(
        enabled: enabled,
        url: _thirdUrl.text.trim(),
        key: key.isEmpty ? current.thirdPartyKey : key,
      );
      _thirdKey.clear();
      _show(enabled ? '已启用第三方兜底' : '已关闭第三方兜底');
    } catch (error) {
      _show('保存失败：$error');
    }
  }

  Future<void> _saveCookie(String platform) async {
    final controller = _cookieControllers[platform]!;
    if (controller.text.trim().isEmpty) {
      _show('请先粘贴 Cookie');
      return;
    }
    try {
      await widget.store.saveCookie(platform, controller.text);
      controller.clear();
      _show('已保存，下次解析生效');
    } catch (error) {
      _show('保存失败：$error');
    }
  }

  Future<void> _clearCookie(String platform) async {
    try {
      await widget.store.removeCookie(platform);
      _show('已删除本机凭据');
    } catch (error) {
      _show('删除失败：$error');
    }
  }

  void _show(String message) {
    if (!mounted) return;
    setState(() => _message = message);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final settings = widget.store.settings;
        return PixelPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelSectionTitle(icon: t.icons.hd, text: '解析', accent: true),
              SizedBox(height: t.metrics.md),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('画质上限', style: t.type.label),
                  SizedBox(width: t.metrics.xs),
                  PixelHelp(message: '平台没有对应档位时会自动降到可用档。'),
                ],
              ),
              SizedBox(height: t.metrics.sm),
              PixelSegmented(
                options: [
                  (icon: t.icons.autoAwesome, label: '不限'),
                  (icon: t.icons.highQuality, label: '1080'),
                  (icon: t.icons.hd, label: '720'),
                  (icon: t.icons.sd, label: '480'),
                ],
                selected: _quality,
                onChanged: _saveQuality,
              ),
              SizedBox(height: t.metrics.md),
              Text('文件名模板', style: t.type.label),
              SizedBox(height: t.metrics.sm),
              _templateField(context, '视频', _video),
              SizedBox(height: t.metrics.sm),
              _templateField(context, '图片', _images),
              SizedBox(height: t.metrics.sm),
              _templateField(context, '实况', _live),
              SizedBox(height: t.metrics.xs),
              Text(
                '可用字段：{title} {author} {platform} {kind} {index} {label} '
                '{resolution} {date} {time} {pubdate} {pubtime}。留空使用默认模板。',
                style: t.type.caption,
              ),
              SizedBox(height: t.metrics.md),
              Align(
                alignment: Alignment.centerRight,
                child: PixelButton(label: '保存模板', onTap: _saveTemplates),
              ),
              SizedBox(height: t.metrics.md + 2),
              const PixelDivider(spacing: false),
              SizedBox(height: t.metrics.md + 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('平台 Cookie', style: t.type.label),
                  if (widget.store.vaultSupported) ...[
                    SizedBox(width: t.metrics.xs),
                    PixelHelp(
                      message:
                          '平台凭据（可选）：抖音 / 快手用于实况动图，'
                          'B 站用于 1080p 及以上画质；Android Keystore 加密保存，不进日志。',
                    ),
                  ],
                ],
              ),
              if (!widget.store.vaultSupported) ...[
                SizedBox(height: t.metrics.xs),
                Text('当前平台不支持安全存储，Cookie 输入会保持禁用。', style: t.type.caption),
              ],
              for (final platform in _platforms) ...[
                SizedBox(height: t.metrics.md - 2),
                Row(
                  children: [
                    Expanded(child: Text(platform.label, style: t.type.body)),
                    if (settings.cookies[platform.id]?.isNotEmpty ?? false)
                      Text(
                        '已配置',
                        style: t.type.caption.copyWith(color: t.colors.success),
                      ),
                  ],
                ),
                SizedBox(height: t.metrics.xs),
                PixelTextField(
                  controller: _cookieControllers[platform.id]!,
                  hint: settings.cookies[platform.id]?.isNotEmpty ?? false
                      ? '已保存，输入新值可覆盖'
                      : '粘贴 Cookie',
                  obscure: true,
                ),
                SizedBox(height: t.metrics.xs),
                Row(
                  children: [
                    PixelButton(
                      label: '保存',
                      onTap: widget.store.vaultSupported
                          ? () => _saveCookie(platform.id)
                          : null,
                    ),
                    SizedBox(width: t.metrics.sm),
                    PixelButton(
                      label: '清除',
                      onTap: widget.store.vaultSupported
                          ? () => _clearCookie(platform.id)
                          : null,
                    ),
                  ],
                ),
              ],
              SizedBox(height: t.metrics.md + 2),
              const PixelDivider(spacing: false),
              SizedBox(height: t.metrics.md + 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelCheckbox(
                    checked: settings.thirdPartyEnabled,
                    label: '启用第三方解析兜底',
                    labelStyle: t.type.label,
                    expandLabel: false,
                    onChanged: widget.store.vaultSupported
                        ? _saveThirdParty
                        : (_) {},
                  ),
                  SizedBox(width: t.metrics.xs),
                  PixelHelp(
                    message:
                        '启用后，本地解析失败时原始分享链接会发送到你配置的第三方服务；'
                        '只作为最后兜底，不自动过验证码。',
                  ),
                ],
              ),
              SizedBox(height: t.metrics.sm),
              Text('接口地址', style: t.type.label),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _thirdUrl,
                hint: 'https://example.com/api/resolve',
                keyboardType: TextInputType.url,
              ),
              SizedBox(height: t.metrics.sm),
              Text('接口密钥', style: t.type.label),
              SizedBox(height: t.metrics.xs),
              PixelTextField(
                controller: _thirdKey,
                hint: settings.thirdPartyKey.isNotEmpty
                    ? '已保存密钥，留空保持不变'
                    : 'Bearer 密钥',
                obscure: true,
              ),
              SizedBox(height: t.metrics.md),
              Align(
                alignment: Alignment.centerRight,
                child: PixelButton(
                  label: '保存兜底设置',
                  primary: settings.thirdPartyEnabled,
                  onTap: widget.store.vaultSupported
                      ? () => _saveThirdParty(settings.thirdPartyEnabled)
                      : null,
                ),
              ),
              if (_message != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  _message!,
                  style: t.type.caption.copyWith(color: t.colors.success),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _templateField(
    BuildContext context,
    String label,
    TextEditingController controller,
  ) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.type.caption),
        SizedBox(height: t.metrics.xs),
        PixelTextField(controller: controller, hint: '使用默认模板'),
      ],
    );
  }
}
