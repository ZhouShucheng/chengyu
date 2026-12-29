import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';

/// 视频解析入口：粘贴分享文案 / 链接，交给在线来源解析。
///
/// 本轮只有本地来源，红果短剧还没接通，所以这里只做识别与明确的空态；
/// 接入后把 [VideoParsePage] 换成真正的解析调用，页面结构与入口不变。
class VideoParsePage extends StatefulWidget {
  const VideoParsePage({super.key});

  @override
  State<VideoParsePage> createState() => _VideoParsePageState();
}

class _VideoParsePageState extends State<VideoParsePage> {
  static const List<String> _dramaHosts = [
    'novelquickapp.com',
    'hongguoduanju.com',
  ];

  final TextEditingController _controller = TextEditingController();
  String? _message;
  bool _recognized = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _parse() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() {
        _message = '先把分享链接或整段分享文案粘进来。';
        _recognized = false;
      });
      return;
    }
    final lower = text.toLowerCase();
    final isDrama = _dramaHosts.any(lower.contains);
    setState(() {
      _recognized = isDrama;
      _message = isDrama
          ? '识别到红果短剧链接，但还没有接通在线视频源，暂时只能看本地视频。'
          : '暂时只支持红果短剧的分享链接；其他平台的链接请到「解析」页。';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          PixelPageHeader(title: '解析', showBack: true),
          SizedBox(height: t.metrics.md),
          Text(
            '粘贴红果短剧 App 里复制的分享文案，直接识别整部剧。',
            style: t.type.caption.copyWith(color: t.colors.label),
          ),
          SizedBox(height: t.metrics.md),
          PixelTextField(
            controller: _controller,
            hint: '粘贴分享链接或整段文案',
            minLines: 3,
            maxLines: 5,
            verticalAlignTop: true,
          ),
          SizedBox(height: t.metrics.md),
          PixelButton(label: '解析', expanded: true, onTap: _parse),
          if (_message != null) ...[
            SizedBox(height: t.metrics.lg),
            PixelPanel(
              tone: _recognized
                  ? PixelPanelTone.accent
                  : PixelPanelTone.neutral,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PixelIcon(
                    _recognized ? t.icons.checkCircle : t.icons.info,
                    size: t.metrics.icon,
                    color: t.colors.icon,
                  ),
                  SizedBox(width: t.metrics.sm),
                  Expanded(child: Text(_message!, style: t.type.body)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
