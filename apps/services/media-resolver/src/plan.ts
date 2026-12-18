import type { MediaPlan, MediaPlanAsset, MediaPlanFormat, MediaPlanLive } from '@chengyu/media-core'
import type { FileNameTemplates } from './filename.ts'
import type { MediaHost } from './host.ts'
import { nameMediaAssets } from './naming.ts'
import type { MediaSource, ResolvedMedia } from './platform.ts'

function bilibiliHeaders(host: MediaHost): Record<string, string> {
  return {
    referer: 'https://www.bilibili.com/',
    'user-agent': host.bilibiliUserAgent
  }
}

function kuaishouHeaders(host: MediaHost): Record<string, string> {
  return {
    referer: 'https://www.kuaishou.com/',
    'user-agent': host.userAgent
  }
}

function weiboHeaders(host: MediaHost): Record<string, string> {
  return {
    referer: 'https://weibo.com/',
    'user-agent': host.userAgent
  }
}

function isHttp(value: string | undefined): value is string {
  return Boolean(value && /^https?:\/\//i.test(value))
}

function headersFor(platform: string, host: MediaHost): Record<string, string> | undefined {
  if (platform === 'bilibili') return bilibiliHeaders(host)
  if (platform === 'kuaishou') return kuaishouHeaders(host)
  if (platform === 'weibo') return weiboHeaders(host)
  // 抖音最终 CDN 拒绝任何 Referer，必须保持空。
  return undefined
}

function dimensionsOf(label: string): { width?: number; height?: number } {
  const match = /^(\d+)×(\d+)$/.exec(label)
  if (!match) return {}
  return { width: Number(match[1]), height: Number(match[2]) }
}

function formatOf(resolved: ResolvedMedia): MediaPlanFormat {
  if (resolved.kind === 'images') return 'image'
  if (resolved.kind === 'live') return 'live'
  if (resolved.items.some((item) => item.kind === 'video' && item.audioSource)) return 'dash'
  return 'progressive'
}

function urlOf(media: MediaSource): string | null {
  if (media.kind === 'audio' && media.extractFromBase && !media.audioDirect) return null
  const direct = media.direct
  if (direct?.fetchUrl) return direct.fetchUrl
  if (direct?.openUrl) return direct.openUrl
  return isHttp(media.source) ? media.source : null
}

function extractIndex(resolved: ResolvedMedia, media: MediaSource): number | undefined {
  if (!media.extractFromBase || media.audioDirect) return undefined
  return resolved.items.find(
    (item) => item.kind === 'video' && item.fileNameBase === media.extractFromBase
  )?.index
}

function assetOf(
  resolved: ResolvedMedia,
  media: MediaSource,
  fileName: string,
  size: number | undefined,
  format: MediaPlanFormat,
  host: MediaHost
): MediaPlanAsset {
  const base: MediaPlanAsset = {
    index: media.index,
    role: media.kind,
    label: media.label,
    fileName,
    url: urlOf(media)
  }

  if (media.direct?.reason) base.unavailableReason = media.direct.reason
  if (size) base.size = size
  if (media.direct?.fetchUrl) base.fetchUrl = media.direct.fetchUrl

  const headers = headersFor(resolved.platform, host)
  if (headers) base.headers = headers

  const backups = (media.fallbackSources ?? []).filter(isHttp)
  if (backups.length > 0) base.backupUrls = backups

  const segments = (media.segmentSources ?? []).filter(isHttp)
  if (segments.length > 0) base.segmentUrls = segments

  if (media.kind === 'image' || media.kind === 'video') {
    const dims = dimensionsOf(media.label)
    const width = media.width ?? dims.width
    const height = media.height ?? dims.height
    if (width !== undefined) Object.assign(base, { width })
    if (height !== undefined) Object.assign(base, { height })
  }

  if (media.kind === 'video') {
    base.hasAudio = format !== 'dash' && !media.audioSource
  }

  const codec =
    media.codec ??
    (media.kind === 'audio' && media.label.toUpperCase().includes('AAC') ? 'aac' : undefined)
  if (codec) base.codec = codec
  if (media.bitrate !== undefined && media.bitrate > 0) base.bitrate = media.bitrate

  if (media.kind === 'audio' && media.extractFromBase && !media.audioDirect) {
    const from = extractIndex(resolved, media)
    if (from !== undefined) base.extractFromIndex = from
    delete base.unavailableReason
  }

  return base
}

/** 把内部解析结果转换成客户端共用的 MediaPlan */
export function toMediaPlan(
  resolved: ResolvedMedia,
  templates: FileNameTemplates,
  host: MediaHost
): MediaPlan {
  const named = nameMediaAssets(resolved, templates)
  const format = formatOf(resolved)

  const assets = resolved.items.map((media) => {
    const fileName = named.names.get(media.index) ?? `${media.fileNameBase}.bin`
    return assetOf(resolved, media, fileName, media.direct?.size ?? media.size, format, host)
  })

  const plan: MediaPlan = {
    planVersion: 1,
    platform: resolved.platform,
    kind: resolved.kind,
    title: resolved.title,
    format,
    requiresMerge: format === 'dash',
    authRequired: false,
    archiveBase: named.archiveBase,
    notices: resolved.directNotices ?? [],
    assets
  }

  if (resolved.desc) plan.desc = resolved.desc
  if (resolved.author) plan.author = resolved.author
  if (resolved.cover) plan.cover = resolved.cover
  if (named.coverFileName) plan.coverFileName = named.coverFileName
  if (resolved.durationMs) plan.durationMs = resolved.durationMs
  if (resolved.publishedAt) plan.publishedAt = resolved.publishedAt
  if (resolved.qualityFallback) plan.qualityFallback = true
  if (resolved.live) plan.live = resolved.live as MediaPlanLive

  return plan
}
