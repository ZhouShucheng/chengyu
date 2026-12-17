import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 解析结果卡的通用加载轮廓：封面、标题 / 作者条与底部操作行。
///
/// 不展示平台细节或真实文案，仅用于等待解析结果时占位；外观由特殊位置动画
/// 的「解析中卡片」循环成品驱动。
class MediaResultSkeleton extends StatelessWidget {
  const MediaResultSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: '正在解析',
      container: true,
      child: PixelPanel(
        child: PixelSkeleton(
          operation: MotionOperation.parseLoading,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PixelSkeletonBlock(
                    width: t.metrics.coverThumb,
                    height: t.metrics.coverThumb,
                    borderRadius: t.metrics.thumbRadius,
                  ),
                  SizedBox(width: t.metrics.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            PixelSkeletonBlock(
                              width: t.metrics.selectAllButton,
                              height: t.metrics.iconSmall,
                            ),
                            SizedBox(width: t.metrics.sm),
                            PixelSkeletonBlock(
                              width: t.metrics.historyThumb,
                              height: t.metrics.iconSmall,
                            ),
                          ],
                        ),
                        SizedBox(height: t.metrics.sm),
                        PixelSkeletonBlock(height: t.metrics.icon),
                        SizedBox(height: t.metrics.xs),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: 0.72,
                          child: PixelSkeletonBlock(height: t.metrics.icon),
                        ),
                        SizedBox(height: t.metrics.xs),
                        FractionallySizedBox(
                          alignment: Alignment.centerLeft,
                          widthFactor: 0.38,
                          child: PixelSkeletonBlock(
                            height: t.metrics.iconSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              Row(
                children: [
                  Expanded(
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: 0.45,
                      child: PixelSkeletonBlock(height: t.metrics.iconSmall),
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                  PixelSkeletonBlock(
                    width: t.metrics.selectAllButton,
                    height: t.metrics.buttonHeight,
                  ),
                  SizedBox(width: t.metrics.sm),
                  PixelSkeletonBlock(
                    width: t.metrics.selectAllButton,
                    height: t.metrics.buttonHeight,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
