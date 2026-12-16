import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_display.dart';
import '../theme/app_theme.dart';
import 'pixel_dialog.dart';

/// 图片 / 封面放大预览：支持双指缩放；传入 [onDownload] 时带下载按钮。
Future<void> showPixelImagePreview({
  required BuildContext context,
  required String url,
  Map<String, String> headers = const {},
  String title = '图片预览',
  VoidCallback? onDownload,
  String downloadLabel = '下载',
}) {
  return showPixelDialog<void>(
    context: context,
    title: title,
    body: (_) => _PixelImagePreviewBody(url: url, headers: headers),
    actions: [
      const PixelDialogAction<void>(label: '关闭'),
      if (onDownload != null)
        PixelDialogAction<void>(
          label: downloadLabel,
          primary: true,
          resolve: onDownload,
        ),
    ],
  );
}

class _PixelImagePreviewBody extends StatelessWidget {
  const _PixelImagePreviewBody({required this.url, required this.headers});

  final String url;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final previewHeight = MediaQuery.sizeOf(context).height * 0.55;
    return Container(
      width: double.infinity,
      height: previewHeight,
      clipBehavior: t.metrics.radiusThumb > 0 ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.thumbRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: SizedBox(
          width: double.infinity,
          height: previewHeight,
          child: PixelImage(url: url, headers: headers, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
