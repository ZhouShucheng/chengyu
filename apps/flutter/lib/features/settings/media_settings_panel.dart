import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'media_settings.dart';

/// 解析设置：默认画质、文件名模板与第三方兜底。
///
/// 第三方密钥只通过 [CredentialVault] 保存；输入框不会显示已保存的明文，
/// 留空表示保持原值。平台 Cookie 在「设置 → 平台登录管理」的解析分类中配置。
class MediaSettingsPanel extends StatefulWidget {
  const MediaSettingsPanel({super.key, required this.store});

  final MediaSettingsStore store;

  @override
  State<MediaSettingsPanel> createState() => _MediaSettingsPanelState();
}

class _MediaSettingsPanelState extends State<MediaSettingsPanel> {
  final _video = TextEditingController();
  final _images = TextEditingController();
  final _live = TextEditingController();
  final _thirdUrl = TextEditingController();
  final _thirdKey = TextEditingController();
  int _quality = 0;
  bool _synced = false;
  String? _message;

  @override
  void initState() {
    super.initState();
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
    _show('已保存默认画质');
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('默认画质', style: t.type.label),
                  SizedBox(width: t.metrics.xs),
                  PixelHelp(
                    message: '解析后默认选中不超过此档的最高画质，可在结果卡中改选；平台没有对应档位时会自动选可用档。',
                  ),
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
              if (!widget.store.vaultSupported) ...[
                SizedBox(height: t.metrics.md + 2),
                const PixelDivider(spacing: false),
                SizedBox(height: t.metrics.md + 2),
                Text('当前平台不支持安全存储，第三方兜底不可用。', style: t.type.caption),
              ] else ...[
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
                      onChanged: _saveThirdParty,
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
                    onTap: () => _saveThirdParty(settings.thirdPartyEnabled),
                  ),
                ),
              ],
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
