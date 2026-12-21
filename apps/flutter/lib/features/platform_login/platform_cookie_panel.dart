import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import '../settings/media_settings.dart';

/// 解析平台凭据（Cookie）配置项：保存在 [MediaSettingsStore]，供解析器使用。
class PlatformCookieSpec {
  const PlatformCookieSpec({
    required this.id,
    required this.title,
    required this.help,
  });

  final String id;
  final String title;
  final String help;
}

/// 解析分类下的平台 Cookie；后续新增解析平台照此登记。
const List<PlatformCookieSpec> parsePlatformCookieSpecs = [
  PlatformCookieSpec(
    id: 'douyin',
    title: '抖音 Cookie',
    help: '可选：配置后可解析抖音实况动图。',
  ),
  PlatformCookieSpec(
    id: 'kuaishou',
    title: '快手 Cookie',
    help: '可选：配置后可解析快手实况动图。',
  ),
  PlatformCookieSpec(
    id: 'bilibili',
    title: 'B 站 Cookie（SESSDATA）',
    help: '可选：配置后可解析 1080p 及以上画质。',
  ),
];

/// 单个平台 Cookie 配置卡片：密文输入、保存与清除；已保存的值不回显。
class PlatformCookieCard extends StatefulWidget {
  const PlatformCookieCard({
    super.key,
    required this.spec,
    required this.store,
  });

  final PlatformCookieSpec spec;
  final MediaSettingsStore store;

  @override
  State<PlatformCookieCard> createState() => _PlatformCookieCardState();
}

class _PlatformCookieCardState extends State<PlatformCookieCard> {
  final TextEditingController _controller = TextEditingController();
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _show(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  Future<void> _save() async {
    if (_controller.text.trim().isEmpty) {
      _show('请先粘贴 Cookie', error: true);
      return;
    }
    try {
      await widget.store.saveCookie(widget.spec.id, _controller.text);
      _controller.clear();
      _show('已保存，下次解析生效');
    } catch (error) {
      _show('保存失败：$error', error: true);
    }
  }

  Future<void> _clear() async {
    try {
      await widget.store.removeCookie(widget.spec.id);
      _show('已删除本机凭据');
    } catch (error) {
      _show('删除失败：$error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final configured =
            widget.store.settings.cookies[widget.spec.id]?.isNotEmpty ?? false;
        return PixelPanel(
          key: ValueKey('platform-cookie-card-${widget.spec.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  PixelIcon(
                    t.icons.lock,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: Text(widget.spec.title, style: t.type.heading),
                  ),
                  SizedBox(width: t.metrics.xs),
                  PixelHelp(message: widget.spec.help),
                ],
              ),
              SizedBox(height: t.metrics.md),
              Text(
                configured ? '已配置' : '未配置',
                key: ValueKey('platform-cookie-status-${widget.spec.id}'),
                style: t.type.body.copyWith(
                  color: configured ? t.colors.success : t.colors.label,
                ),
              ),
              SizedBox(height: t.metrics.sm),
              PixelTextField(
                key: ValueKey('platform-cookie-input-${widget.spec.id}'),
                controller: _controller,
                hint: configured ? '已保存，输入新值可覆盖' : '粘贴 Cookie',
                obscure: true,
              ),
              SizedBox(height: t.metrics.sm),
              Row(
                children: [
                  PixelButton(
                    key: ValueKey('platform-cookie-save-${widget.spec.id}'),
                    label: '保存',
                    onTap: () => unawaited(_save()),
                  ),
                  SizedBox(width: t.metrics.sm),
                  PixelButton(
                    key: ValueKey('platform-cookie-clear-${widget.spec.id}'),
                    label: '清除',
                    onTap: () => unawaited(_clear()),
                  ),
                ],
              ),
              if (_message != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(
                  _message!,
                  key: ValueKey('platform-cookie-message-${widget.spec.id}'),
                  style: t.type.caption.copyWith(
                    color: _messageIsError ? t.colors.danger : t.colors.success,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
