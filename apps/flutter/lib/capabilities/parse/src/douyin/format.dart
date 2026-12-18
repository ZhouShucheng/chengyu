const List<String> videoRatios = ['1080p', '720p', '540p'];

const Map<String, int> _ratioHeights = {
  '1080p': 1080,
  '720p': 720,
  '540p': 540,
};

int ratioHeightFor(String ratio) => _ratioHeights[ratio] ?? 0;
int _ratioHeight(String ratio) => ratioHeightFor(ratio);

String ratioUrl(String uri, String ratio) {
  return 'https://aweme.snssdk.com/aweme/v1/play/?video_id=${Uri.encodeComponent(uri)}&ratio=$ratio&line=0';
}

class DouyinQualityPlan {
  const DouyinQualityPlan({
    required this.ratios,
    this.availableMaxHeight,
    required this.tooLow,
  });

  final List<String> ratios;
  final int? availableMaxHeight;
  final bool tooLow;
}

/// 根据探测到的可用档位和上限决定默认下载档位；全部高于上限时退回最低档。
DouyinQualityPlan planDouyinQuality(List<String> available, [int? maxHeight]) {
  if (maxHeight == null || maxHeight <= 0) {
    return DouyinQualityPlan(
      ratios: List<String>.from(available),
      tooLow: false,
    );
  }
  final highest = available.isNotEmpty ? available.first : null;
  final lowest = available.isNotEmpty ? available.last : null;
  if (highest == null || lowest == null) {
    return const DouyinQualityPlan(ratios: [], tooLow: false);
  }

  final availableMaxHeight = _ratioHeight(highest);
  if (_ratioHeight(lowest) > maxHeight) {
    return DouyinQualityPlan(
      ratios: [lowest],
      availableMaxHeight: availableMaxHeight,
      tooLow: true,
    );
  }
  return DouyinQualityPlan(
    ratios: available
        .where((ratio) => _ratioHeight(ratio) <= maxHeight)
        .toList(),
    availableMaxHeight: availableMaxHeight,
    tooLow: false,
  );
}

List<String> ratiosForMaxHeight([int? maxHeight]) {
  if (maxHeight == null || maxHeight == 0 || maxHeight >= 1080) {
    return videoRatios;
  }
  if (maxHeight >= 720) return videoRatios.sublist(1);
  return videoRatios.sublist(2);
}
