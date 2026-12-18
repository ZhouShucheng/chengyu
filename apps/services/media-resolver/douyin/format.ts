export const VIDEO_RATIOS = ['1080p', '720p', '540p'] as const

const RATIO_HEIGHTS: Record<string, number> = {
  '1080p': 1080,
  '720p': 720,
  '540p': 540
}

function ratioHeight(ratio: string): number {
  return RATIO_HEIGHTS[ratio] ?? 0
}

export function ratioUrl(uri: string, ratio: string): string {
  return `https://aweme.snssdk.com/aweme/v1/play/?video_id=${encodeURIComponent(uri)}&ratio=${ratio}&line=0`
}

export interface DouyinQualityPlan {
  ratios: readonly string[]
  availableMaxHeight?: number
  tooLow: boolean
}

/** 根据探测到的可用档位和上限决定默认下载档位；全部高于上限时退回最低档。 */
export function planDouyinQuality(
  available: readonly string[],
  maxHeight?: number
): DouyinQualityPlan {
  if (!maxHeight || maxHeight <= 0) return { ratios: available, tooLow: false }
  const highest = available[0]
  const lowest = available[available.length - 1]
  if (!highest || !lowest) return { ratios: [], tooLow: false }

  const availableMaxHeight = ratioHeight(highest)
  if (ratioHeight(lowest) > maxHeight) {
    return { ratios: [lowest], availableMaxHeight, tooLow: true }
  }
  return {
    ratios: available.filter((ratio) => ratioHeight(ratio) <= maxHeight),
    availableMaxHeight,
    tooLow: false
  }
}

export function ratiosForMaxHeight(maxHeight?: number): readonly string[] {
  if (!maxHeight || maxHeight >= 1080) return VIDEO_RATIOS
  if (maxHeight >= 720) return VIDEO_RATIOS.slice(1)
  return VIDEO_RATIOS.slice(2)
}
