/// 同分辨率下的编码兼容性排序：AVC > HEVC > AV1 > VP9 > VP8。
int codecRank(String? codec) {
  final value = codec?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return 5;
  if (value.startsWith('avc') || value.startsWith('h264')) return 0;
  if (value.startsWith('hev') ||
      value.startsWith('hvc') ||
      value.startsWith('h265')) {
    return 1;
  }
  if (value.startsWith('av01') || value.startsWith('av1')) return 2;
  if (value.startsWith('vp9') || value.startsWith('vp09')) return 3;
  if (value.startsWith('vp8')) return 4;
  return 5;
}

int bilibiliCodecRank(int? codecid) {
  if (codecid == 7) return 0;
  if (codecid == 12) return 1;
  if (codecid == 13) return 2;
  return 5;
}
