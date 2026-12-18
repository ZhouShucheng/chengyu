import 'package:material_ui/material_ui.dart';

import '../../capabilities/probe/probe_types.dart';
import '../../core/media/plan.dart';
import '../../ui/ui.dart';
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
    required this.onSelectVideo,
    required this.onSelectAudio,
    required this.onDownload,
    required this.onOpenTasks,
    required this.onDownloadCover,
    this.onClip,
    this.coverInfo,
    this.browserDownloads = false,
    this.busy = false,
    this.clipSupported = false,
  });

  final MediaPlan plan;
  final bool audioExtraction;

  /// Web 直存模式：`fetchUrl` 缺失的资源会改为新标签打开，入口文案相应降级。
  final bool browserDownloads;
  final bool busy;
  final bool clipSupported;
  final Set<int> selected;
  final bool coverSelected;
  final bool submitted;
  final void Function(int index, bool value) onToggle;
  final ValueChanged<bool> onCoverChanged;
  final void Function(List<MediaAsset> images, bool selected) onSelectAllImages;

  /// 选择视频画质；null 表示「仅音频」（不下载视频）。
  final ValueChanged<int?> onSelectVideo;
  final ValueChanged<int> onSelectAudio;
  final VoidCallback onDownload;
  final VoidCallback onOpenTasks;
  final ValueChanged<MediaAsset> onDownloadCover;
  final VoidCallback? onClip;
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
    final useSelectors = plan.kind == MediaPlanKind.video && videos.isNotEmpty;
    final audioChoices = selectableAudioVariants(
      plan,
      audioExtraction: audioExtraction,
    );
    final selectedVideo = selectedVideoAsset(plan, selected);
    final selectedAudio =
        selectedAudioAsset(plan, selected) ??
        (audioChoices.isEmpty ? null : audioChoices.first);
    final videoNote = selectedVideo == null ? null : _assetNote(selectedVideo);
    final audioNote = selectedAudio == null ? null : _assetNote(selectedAudio);
    final videoSummary = selectedVideo == null
        ? (audioChoices.isEmpty ? '无可用视频' : '仅音频')
        : _withNote(videoVariantSummary(selectedVideo), videoNote);
    final audioSummary = selectedAudio == null
        ? '无可用音频'
        : _withNote(audioVariantSummary(selectedAudio), audioNote);
    final clipEligible =
        clipSupported &&
        plan.kind != MediaPlanKind.live &&
        selectable.any(
          (asset) =>
              asset.role == MediaAssetRole.video ||
              asset.role == MediaAssetRole.audio,
        );
    final canClip =
        onClip != null &&
        !busy &&
        selectable.any(
          (asset) =>
              (asset.role == MediaAssetRole.video ||
                  asset.role == MediaAssetRole.audio) &&
              selected.contains(asset.index),
        );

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
                onTap: cover == null
                    ? null
                    : () {
                        final url = cover.downloadUrl;
                        if (url == null) return;
                        showPixelImagePreview(
                          context: context,
                          url: url,
                          headers: cover.headers,
                          title: '封面预览',
                          onDownload: () => onDownloadCover(cover),
                        );
                      },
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
                          icon: t.icons.movie,
                        ),
                        PixelBadge(
                          label: platformLabel(plan.platform),
                          icon: t.icons.public,
                        ),
                        if (duration.isNotEmpty)
                          PixelBadge(label: duration, icon: t.icons.schedule),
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
              audioExtraction
                  ? '视频会自动合入音频；音频会同时单独保存一份。'
                  : '当前平台不支持合流，会保存两条独立流。',
              style: t.type.caption.copyWith(color: t.colors.label),
            ),
          ],
          const PixelDivider(),
          if (useSelectors) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _VariantSelectorField(
                    fieldKey: const ValueKey('media-video-select'),
                    label: '视频画质',
                    value: videoSummary,
                    onTap: busy
                        ? null
                        : () => _pickVideo(context, audioChoices),
                  ),
                ),
                if (audioChoices.isNotEmpty) ...[
                  SizedBox(width: t.metrics.sm),
                  Expanded(
                    child: _VariantSelectorField(
                      fieldKey: const ValueKey('media-audio-select'),
                      label: '音频格式',
                      value: audioSummary,
                      onTap: busy
                          ? null
                          : () => _pickAudio(context, audioChoices),
                    ),
                  ),
                ],
              ],
            ),
            SizedBox(height: t.metrics.md),
          ],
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
                if (clipEligible) ...[
                  Opacity(
                    opacity: canClip ? 1 : t.metrics.disabledOpacity,
                    child: PixelIconButton(
                      icon: t.icons.cut,
                      label: '只下载其中一段',
                      onTap: canClip ? onClip : null,
                    ),
                  ),
                  SizedBox(width: t.metrics.sm),
                ],
                PixelButton(
                  label: busy ? '保存中…' : '下载',
                  primary: true,
                  onTap: selectedCount == 0 || busy ? null : onDownload,
                ),
              ],
            ],
          ),
          if (!useSelectors && videos.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            for (final asset in videos)
              _AssetRow(
                asset: asset,
                selected: selected.contains(asset.index),
                note: _assetNote(asset),
                onChanged: asset.downloadUrl == null
                    ? null
                    : (value) => onToggle(asset.index, value),
              ),
          ],
          if (!useSelectors && audios.isNotEmpty) ...[
            SizedBox(height: t.metrics.md),
            for (final asset in audios)
              _AssetRow(
                asset: asset,
                selected: selected.contains(asset.index),
                note: _assetNote(asset),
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
                  onLongPress: image.downloadUrl == null
                      ? null
                      : () => showPixelImagePreview(
                          context: context,
                          url: image.downloadUrl!,
                          headers: image.headers.isEmpty
                              ? imageHeadersFor(plan)
                              : image.headers,
                          title: '图片预览',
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
              note: _assetNote(cover),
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

  Future<void> _pickVideo(
    BuildContext context,
    List<MediaAsset> audioChoices,
  ) async {
    const audioOnlyValue = -1;
    final options = <PixelChoiceOption<int>>[
      if (audioChoices.isNotEmpty)
        PixelChoiceOption(
          value: audioOnlyValue,
          title: '仅音频',
          detail: '不下载视频，只保存所选音频',
          selected: selectedVideoAsset(plan, selected) == null,
        ),
      for (final asset in videoVariants(plan))
        PixelChoiceOption(
          value: asset.index,
          title: videoVariantTitle(asset),
          detail: _withNote(videoVariantDetail(asset), _assetNote(asset)),
          selected: selectedVideoAsset(plan, selected)?.index == asset.index,
          enabled: asset.downloadUrl != null,
        ),
    ];
    final picked = await showPixelChoiceDialog<int>(
      context: context,
      title: '选择视频画质',
      options: options,
    );
    if (picked == null) return;
    onSelectVideo(picked == audioOnlyValue ? null : picked);
  }

  Future<void> _pickAudio(
    BuildContext context,
    List<MediaAsset> audioChoices,
  ) async {
    final current = selectedAudioAsset(plan, selected);
    final picked = await showPixelChoiceDialog<int>(
      context: context,
      title: '选择音频格式',
      options: [
        for (final asset in audioChoices)
          PixelChoiceOption(
            value: asset.index,
            title: audioVariantTitle(asset),
            detail: _withNote(audioVariantDetail(asset), _assetNote(asset)),
            selected: current?.index == asset.index,
          ),
      ],
    );
    if (picked == null) return;
    onSelectAudio(picked);
  }

  static String _withNote(String summary, String? note) {
    if (note == null || note.isEmpty) return summary;
    if (summary.isEmpty) return note;
    return '$summary · $note';
  }

  String? _assetNote(MediaAsset asset) {
    if (asset.needsExtract && !audioExtraction) return '当前平台不支持';
    if (!browserDownloads) return null;
    final reason = asset.unavailableReason;
    if (reason != null) {
      return switch (reason) {
        'MERGE_REQUIRED' ||
        'AUDIO_REQUIRES_FFMPEG' ||
        'MOTION_REQUIRES_COOKIE' => '当前平台不支持',
        'REFERER_REQUIRED' => '当前平台不能直接保存',
        'NO_CORS' => '可打开链接',
        'LOGIN_REQUIRED' => '需要登录',
        _ => asset.downloadUrl == null ? '当前不可用' : '将打开链接',
      };
    }
    if (asset.downloadUrl == null) return '当前不可用';
    if (asset.fetchUrl == null) return '将打开链接';
    return null;
  }
}

class _VariantSelectorField extends StatelessWidget {
  const _VariantSelectorField({
    this.fieldKey,
    required this.label,
    required this.value,
    this.onTap,
  });

  final Key? fieldKey;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.type.caption),
        SizedBox(height: t.metrics.xs),
        PixelSelect(key: fieldKey, value: value, onTap: onTap),
      ],
    );
  }
}

class _ImageTile extends StatelessWidget {
  const _ImageTile({
    required this.asset,
    required this.selected,
    this.onTap,
    this.onLongPress,
  });

  final MediaAsset asset;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final url = asset.downloadUrl;
    return PixelSelectableTile(
      selected: selected,
      onTap: onTap,
      onLongPress: onLongPress,
      child: url == null
          ? PixelIcon(t.icons.imageBroken, color: t.colors.icon)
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
