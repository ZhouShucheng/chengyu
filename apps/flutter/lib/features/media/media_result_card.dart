import 'package:material_ui/material_ui.dart';

import '../../capabilities/probe/probe_types.dart';
import '../../core/media/plan.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_slots.dart';
import '../../core/widgets/pixel_controls.dart';
import '../../core/widgets/pixel_layout.dart';
import '../../core/widgets/pixel_panel.dart';
import 'media_format.dart';

/// 解析结果卡：作品信息 + 下载项选择。
///
/// 单独成文件，方便 golden 覆盖「视频 / 图片 / 音频 / 封面」混合结果。
class MediaResultCard extends StatelessWidget {
  const MediaResultCard({
    super.key,
    required this.plan,
    required this.audioExtraction,
    required this.selected,
    required this.coverSelected,
    required this.submitted,
    required this.onToggle,
    required this.onCoverChanged,
    required this.onSelectAllImages,
    required this.onToggleAll,
    required this.onDownload,
    required this.onOpenTasks,
    this.coverInfo,
  });

  final MediaPlan plan;
  final bool audioExtraction;
  final Set<int> selected;
  final bool coverSelected;
  final bool submitted;
  final void Function(int index, bool value) onToggle;
  final ValueChanged<bool> onCoverChanged;
  final void Function(List<MediaAsset> images, bool selected) onSelectAllImages;
  final ValueChanged<bool> onToggleAll;
  final VoidCallback onDownload;
  final VoidCallback onOpenTasks;
  final CoverInfo? coverInfo;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final images = plan.assets
        .where((asset) => asset.role == MediaAssetRole.image)
        .toList(growable: false);
    final videos = plan.assets
        .where((asset) => asset.role == MediaAssetRole.video)
        .toList(growable: false);
    final audios = plan.assets
        .where((asset) => asset.role == MediaAssetRole.audio)
        .toList(growable: false);
    final cover = coverAssetFor(plan, info: coverInfo);
    final duration = formatDuration(plan.durationMs);
    final selectable = selectableAssets(plan, audioExtraction: audioExtraction);
    final selectedAssets = selectable
        .where((asset) => selected.contains(asset.index))
        .length;
    final selectedCount =
        selectedAssets + (coverSelected && cover != null ? 1 : 0);
    final totalSelectable = selectable.length + (cover == null ? 0 : 1);
    final allSelected = totalSelectable > 0 && selectedCount == totalSelectable;

    final selectableImages = images
        .where((image) => image.downloadUrl != null)
        .toList(growable: false);
    final selectedImages = selectableImages
        .where((image) => selected.contains(image.index))
        .length;
    final allImagesSelected =
        selectableImages.isNotEmpty &&
        selectedImages == selectableImages.length;
    final someImagesSelected = selectedImages > 0 && !allImagesSelected;

    return PixelPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PixelThumb(
                url: plan.cover,
                headers: imageHeadersFor(plan),
                size: t.metrics.coverThumb,
                cacheWidth:
                    (t.metrics.coverThumb *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
              ),
              SizedBox(width: t.metrics.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: t.metrics.sm,
                      runSpacing: t.metrics.xs,
                      children: [
                        PixelBadge(
                          label: kindLabel(plan.kind.name),
                          icon: Icons.movie_outlined,
                        ),
                        PixelBadge(
                          label: platformLabel(plan.platform),
                          icon: Icons.public,
                        ),
                        if (duration.isNotEmpty)
                          PixelBadge(label: duration, icon: Icons.schedule),
                      ],
                    ),
                    SizedBox(height: t.metrics.sm),
                    Text(
                      plan.title,
                      style: t.type.heading,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if ((plan.author ?? '').isNotEmpty) ...[
                      SizedBox(height: t.metrics.xs),
                      Text(plan.author!, style: t.type.caption),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (plan.notices.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            for (final notice in plan.notices)
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.xs),
                child: Text(notice, style: t.type.caption),
              ),
          ],
          if (plan.requiresMerge) ...[
            SizedBox(height: t.metrics.sm),
            Text(
              audioExtraction ? '选中的视频与音频会自动合流为完整视频。' : '当前平台不支持合流，会保存两条独立流。',
              style: t.type.caption.copyWith(color: t.colors.label),
            ),
          ],
          const PixelDivider(),
          Row(
            children: [
              Expanded(
                child: Text(
                  submitted ? '已加入下载任务' : '已选 $selectedCount 项',
                  style: t.type.caption.copyWith(
                    color: submitted ? t.colors.success : t.colors.muted,
                  ),
                ),
              ),
              if (submitted)
                PixelButton(label: '查看任务', onTap: onOpenTasks)
              else ...[
                SizedBox(
                  width: t.metrics.selectAllButton,
                  child: PixelButton(
                    label: allSelected ? '全不选' : '全选',
                    onTap: totalSelectable == 0
                        ? null
                        : () => onToggleAll(!allSelected),
                  ),
                ),
                SizedBox(width: t.metrics.sm),
                PixelButton(
                  label: '开始下载',
                  primary: true,
                  onTap: selectedCount == 0 ? null : onDownload,
                ),
              ],
            ],
          ),
          if (videos.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            for (final asset in videos)
              _AssetRow(
                asset: asset,
                selected: selected.contains(asset.index),
                onChanged: asset.downloadUrl == null
                    ? null
                    : (value) => onToggle(asset.index, value),
              ),
          ],
          if (audios.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            for (final asset in audios)
              _AssetRow(
                asset: asset,
                selected: selected.contains(asset.index),
                note: asset.needsExtract && !audioExtraction ? '当前平台不支持' : null,
                onChanged:
                    (asset.downloadUrl == null &&
                        !(asset.needsExtract && audioExtraction))
                    ? null
                    : (value) => onToggle(asset.index, value),
              ),
          ],
          if (images.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            PixelCheckbox(
              checked: allImagesSelected,
              partial: someImagesSelected,
              label: '图片 ${images.length} 张',
              labelStyle: t.type.heading,
              onChanged: selectableImages.isEmpty
                  ? (_) {}
                  : (value) => onSelectAllImages(images, value),
            ),
            SizedBox(height: t.metrics.md),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: images.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: t.metrics.sm,
                crossAxisSpacing: t.metrics.sm,
              ),
              itemBuilder: (context, index) {
                final image = images[index];
                return _ImageTile(
                  asset: image,
                  selected: selected.contains(image.index),
                  onTap: image.downloadUrl == null
                      ? null
                      : () => onToggle(
                          image.index,
                          !selected.contains(image.index),
                        ),
                );
              },
            ),
          ],
          if (cover != null) ...[
            SizedBox(height: t.metrics.md),
            _AssetRow(
              asset: cover,
              selected: coverSelected,
              onChanged: onCoverChanged,
            ),
          ],
          context.uiSlots.buildColumn(
            context,
            AppSlot.resultCardFooter,
            spacing: t.metrics.md,
          ),
        ],
      ),
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({required this.asset, required this.selected, this.onTap});

  final MediaAsset asset;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final url = asset.downloadUrl;
    return PixelSelectableTile(
      selected: selected,
      onTap: onTap,
      child: url == null
          ? Icon(Icons.image_not_supported_outlined, color: t.colors.muted)
          : PixelImage(
              url: url,
              headers: asset.headers,
              // 缩略图按实际显示尺寸解码：多图时不会占满 image cache，
              // 从任务页 / 历史页返回后不需要重新下载。
              cacheWidth:
                  (MediaQuery.sizeOf(context).width /
                          3 *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
            ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  const _AssetRow({
    required this.asset,
    required this.selected,
    required this.onChanged,
    this.note,
  });

  final MediaAsset asset;
  final bool selected;
  final ValueChanged<bool>? onChanged;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return PixelCheckRow(
      label: assetSummary(asset, note: note),
      checked: selected,
      enabled: enabled,
      onChanged: (value) => onChanged?.call(value),
    );
  }
}
