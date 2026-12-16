import { DIRECT_AUDIO_LABEL, EXTRACTED_AUDIO_LABEL } from '../src/audio.ts'
import { bilibiliCodecRank } from '../src/codec.ts'
import { buildCoverCandidates } from '../src/cover.ts'
import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'
import type { MediaSource, ResolvedMedia, ResolveOptions } from '../src/platform.ts'
import {
  BILIBILI_DIRECT_NOTICE,
  enrichBilibiliDirectImages,
  resolveBilibiliDirectStream
} from './direct.ts'
import { filterByMaxHeight, qualityRange, shortSide } from '../src/quality.ts'
import {
  fetchDash,
  fetchDynamic,
  fetchProgressive,
  fetchView,
  type DashStream,
  type DynamicImage,
  type DynamicMajor
} from './api.ts'
import {
  expandShortLink,
  extractUrl,
  isBilibiliImageHost,
  normalizeMediaUrl,
  parseTarget,
  safeBaseName,
  type BilibiliTarget
} from './url.ts'

function dimensionLabel(item: { width?: number; height?: number } | undefined) {
  if (!item?.width || !item.height) return null
  return `${item.width}×${item.height}`
}

// 下载完成前用请求档位做占位，完成后 jobs.ts 会用 ffprobe 的实测分辨率覆盖
function qualityLabel(qn: number) {
  const labels: Record<number, string> = {
    16: '360p',
    32: '480p',
    64: '720p',
    74: '720p60',
    80: '1080p',
    112: '1080p+',
    116: '1080p60',
    120: '4K'
  }
  return labels[qn] ?? `清晰度 ${qn}`
}

const QN_HEIGHTS: Record<number, number> = {
  16: 360,
  32: 480,
  64: 720,
  74: 720,
  80: 1080,
  112: 1080,
  116: 1080,
  120: 2160
}

function qnHeight(qn: number): number {
  return QN_HEIGHTS[qn] ?? 0
}

function estimateDashSize(bandwidth: number, durationMs?: number): number | undefined {
  if (bandwidth <= 0 || !durationMs || durationMs <= 0) return undefined
  const bytes = Math.round((bandwidth * durationMs) / 8000)
  return bytes > 0 ? bytes : undefined
}

export function pickDashVideo(streams: DashStream[], maxHeight?: number): DashStream | null {
  const usable = streams.filter((stream) => stream.baseUrl && stream.width > 0 && stream.height > 0)
  if (usable.length === 0) return null

  const pool = filterByMaxHeight(usable, maxHeight)

  return (
    [...pool].sort((left, right) => {
      const bySide = shortSide(right) - shortSide(left)
      if (bySide !== 0) return bySide

      // 清晰度档位（qn）不同时优先更高档，例如 1080p60 高于 1080p30
      const byQuality = right.id - left.id
      if (byQuality !== 0) return byQuality

      const byCodec = bilibiliCodecRank(left.codecid) - bilibiliCodecRank(right.codecid)
      if (byCodec !== 0) return byCodec

      return right.bandwidth - left.bandwidth
    })[0] ?? null
  )
}

function dashQn(maxHeight?: number) {
  if (!maxHeight || maxHeight >= 2160) return 120
  if (maxHeight >= 1080) return 116
  return 74
}

function progressiveQn(maxHeight?: number) {
  return maxHeight && maxHeight <= 720 ? 64 : 80
}

export function pickDashAudio(streams: DashStream[]): DashStream | null {
  return (
    streams
      .filter((stream) => stream.baseUrl)
      .sort((left, right) => right.bandwidth - left.bandwidth)[0] ?? null
  )
}

export function collectDynamicImages(major: DynamicMajor | undefined): DynamicImage[] {
  const all = [...(major?.draw?.items ?? []), ...(major?.opus?.pics ?? [])]
  const seen = new Set<string>()
  const images: DynamicImage[] = []
  for (const image of all) {
    const url = (image.url ?? image.src)?.trim()
    if (!url) continue
    try {
      if (!isBilibiliImageHost(new URL(url).hostname)) continue
    } catch {
      continue
    }
    if (seen.has(url)) continue
    seen.add(url)
    images.push({ url, width: image.width, height: image.height })
  }
  return images
}

async function resolveVideo(
  target: Extract<BilibiliTarget, { kind: 'video' }>,
  dynamicText: string | undefined,
  signal: AbortSignal,
  host: MediaHost,
  maxHeight?: number,
  direct = false
): Promise<ResolvedMedia> {
  const credential = direct ? null : host.getCredential('bilibili')
  const view = await fetchView(target, signal, credential?.cookie, host)
  const pages = view.pages ?? []
  if (pages.length > 0 && target.page > pages.length) {
    throw new AppError('INVALID_URL', '视频没有这个分 P', 400)
  }
  const page = pages[target.page - 1] ?? pages[0]
  const cid = page?.cid
  if (!cid) throw new AppError('RESOLVE_FAILED', '没有找到视频分 P', 422)

  const title = view.title?.trim() || `B 站视频 ${view.bvid}`
  const desc = dynamicText ?? view.desc?.trim()
  const author = view.owner?.name?.trim() || undefined
  const cover = view.pic ? normalizeMediaUrl(view.pic) : undefined
  const baseName = safeBaseName(title, `bilibili_${view.bvid}`)
  const durationMs = view.duration > 0 ? view.duration * 1000 : undefined

  let item: MediaSource | null = null
  let audioItem: MediaSource | null = null
  let qualityFallback = false
  let dashQualityTooLow = false
  if (direct) {
    const stream = await resolveBilibiliDirectStream(view.bvid, cid, maxHeight, signal, host)
    if (stream) {
      const height = qnHeight(stream.quality)
      qualityFallback = Boolean(maxHeight && height > 0 && maxHeight > height)
      item = {
        index: 0,
        kind: 'video',
        label: qualityLabel(stream.quality),
        fileNameBase: baseName,
        source: stream.url,
        direct: {
          openUrl: stream.url,
          ...(stream.probe.fetchable ? { fetchUrl: stream.url } : {}),
          ...(stream.probe.size ? { size: stream.probe.size } : {})
        }
      }
      audioItem = {
        index: 1,
        kind: 'audio',
        label: EXTRACTED_AUDIO_LABEL,
        fileNameBase: `${baseName}_音频`,
        source: stream.url,
        direct: { reason: 'AUDIO_REQUIRES_FFMPEG' },
        extractFromBase: baseName
      }
    } else {
      item = {
        index: 0,
        kind: 'video',
        label: '720p',
        fileNameBase: baseName,
        source: '',
        direct: { reason: 'REFERER_REQUIRED' }
      }
      audioItem = {
        index: 1,
        kind: 'audio',
        label: EXTRACTED_AUDIO_LABEL,
        fileNameBase: `${baseName}_音频`,
        source: '',
        direct: { reason: 'AUDIO_REQUIRES_FFMPEG' },
        extractFromBase: baseName
      }
    }
  } else if (credential) {
    try {
      const dash = await fetchDash(
        view.bvid,
        cid,
        signal,
        host,
        credential.cookie,
        dashQn(maxHeight)
      )
      const usable = dash.video.filter(
        (stream) => stream.baseUrl && stream.width > 0 && stream.height > 0
      )
      const range = qualityRange(usable)
      if (maxHeight && range && range.min > maxHeight) {
        dashQualityTooLow = true
      } else {
        const video = pickDashVideo(usable, maxHeight)
        const audio = pickDashAudio(dash.audio)
        if (video && audio) {
          qualityFallback = Boolean(maxHeight && range && maxHeight > range.max)
          const dashDurationMs = dash.timelengthMs ?? durationMs
          const videoSize = estimateDashSize(video.bandwidth, dashDurationMs)
          const audioSize = estimateDashSize(audio.bandwidth, dashDurationMs)
          item = {
            index: 0,
            kind: 'video',
            label: `${video.width}×${video.height}`,
            fileNameBase: baseName,
            source: normalizeMediaUrl(video.baseUrl),
            ...(video.backupUrls.length
              ? { fallbackSources: video.backupUrls.map(normalizeMediaUrl) }
              : {}),
            audioSource: normalizeMediaUrl(audio.baseUrl),
            ...(audio.backupUrls.length
              ? { audioFallbackSources: audio.backupUrls.map(normalizeMediaUrl) }
              : {}),
            ...(videoSize ? { size: videoSize } : {})
          }
          audioItem = {
            index: 1,
            kind: 'audio',
            label: DIRECT_AUDIO_LABEL,
            fileNameBase: `${baseName}_音频`,
            source: normalizeMediaUrl(audio.baseUrl),
            ...(audio.backupUrls.length
              ? { fallbackSources: audio.backupUrls.map(normalizeMediaUrl) }
              : {}),
            audioDirect: true,
            ...(audioSize ? { size: audioSize } : {})
          }
        }
      }
    } catch (error) {
      if (signal.aborted) throw error
    }
  }

  if (dashQualityTooLow) {
    throw new AppError('QUALITY_NOT_AVAILABLE', '没有这个低档位的画质，请选择更高档画质或默认', 422)
  }

  if (!item && !direct) {
    const progressive = await fetchProgressive(
      view.bvid,
      cid,
      signal,
      host,
      progressiveQn(maxHeight)
    )
    const primary = progressive.segments[0]
    const height = qnHeight(progressive.quality)
    const totalSize = progressive.segments.reduce((sum, segment) => sum + (segment.size ?? 0), 0)
    qualityFallback = Boolean(maxHeight && height > 0 && maxHeight > height)
    item = {
      index: 0,
      kind: 'video',
      label: qualityLabel(progressive.quality),
      fileNameBase: baseName,
      source: normalizeMediaUrl(primary.url),
      ...(primary.backups.length
        ? { fallbackSources: primary.backups.map(normalizeMediaUrl) }
        : {}),
      ...(progressive.segments.length > 1
        ? { segmentSources: progressive.segments.map((segment) => normalizeMediaUrl(segment.url)) }
        : {}),
      ...(totalSize > 0 ? { size: totalSize } : {})
    }
    audioItem = {
      index: 1,
      kind: 'audio',
      label: EXTRACTED_AUDIO_LABEL,
      fileNameBase: `${baseName}_音频`,
      source: normalizeMediaUrl(primary.url),
      extractFromBase: baseName
    }
  }

  if (!item) throw new AppError('RESOLVE_FAILED', '没有找到视频流', 422)

  const resolved: ResolvedMedia = {
    platform: 'bilibili',
    kind: 'video',
    title,
    desc: desc || undefined,
    author,
    cover,
    durationMs,
    publishedAt: view.pubdate && view.pubdate > 0 ? view.pubdate * 1000 : undefined,
    qualityFallback,
    items: audioItem ? [item, audioItem] : [item]
  }

  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    `${baseName}_封面`,
    isBilibiliImageHost,
    cover ? { origins: [cover], thumb: cover } : {}
  )

  if (direct) resolved.directNotices = [BILIBILI_DIRECT_NOTICE]

  return resolved
}

async function resolveDynamic(
  id: string,
  signal: AbortSignal,
  host: MediaHost,
  maxHeight?: number,
  direct = false
): Promise<ResolvedMedia> {
  const detail = await fetchDynamic(id, signal, host)
  const outerText = detail.modules?.module_dynamic?.desc?.text?.trim() ?? ''
  const author = detail.modules?.module_author?.name?.trim() || undefined
  const item = detail.type === 'DYNAMIC_TYPE_FORWARD' && detail.orig ? detail.orig : detail
  const publishedAt = item.modules?.module_author?.pub_ts
    ? item.modules.module_author.pub_ts * 1000
    : undefined
  const major = item.modules?.module_dynamic?.major

  if (major?.archive?.bvid) {
    return resolveVideo(
      { kind: 'video', bvid: major.archive.bvid, page: 1 },
      outerText || undefined,
      signal,
      host,
      maxHeight,
      direct
    )
  }

  const images = collectDynamicImages(major)
  if (images.length === 0) {
    throw new AppError('NO_MEDIA', '这条动态没有可下载的媒体', 422)
  }

  const title = outerText
    ? outerText.slice(0, 60)
    : author
      ? `${author}的 B 站动态`
      : `B 站动态 ${id}`
  const baseName = safeBaseName(title, `bilibili_${id}`)

  const items: MediaSource[] = []
  images.slice(0, 40).forEach((image, index) => {
    const source = (image.url ?? image.src) ? normalizeMediaUrl(image.url ?? image.src ?? '') : ''
    if (!source) return
    items.push({
      index,
      kind: 'image',
      label: dimensionLabel(image) ?? `图片 ${index + 1}`,
      fileNameBase: `${baseName}_${index + 1}`,
      source
    })
  })

  const resolved: ResolvedMedia = {
    platform: 'bilibili',
    kind: 'images',
    title,
    desc: outerText || undefined,
    author,
    cover: items[0]?.source,
    publishedAt,
    items
  }

  if (direct) await enrichBilibiliDirectImages(resolved, signal, host)

  return resolved
}

export async function resolveBilibili(
  input: string,
  signal: AbortSignal,
  options: ResolveOptions,
  host: MediaHost
): Promise<ResolvedMedia> {
  const extracted = extractUrl(input)
  if (!extracted) throw new AppError('UNSUPPORTED_PLATFORM', '没有找到 B 站链接', 400)

  const expanded = await expandShortLink(new URL(extracted), signal, host)
  const target = parseTarget(expanded)
  if (!target) throw new AppError('INVALID_URL', '链接里没有视频或动态 ID', 400)

  if (target.kind === 'dynamic')
    return resolveDynamic(target.id, signal, host, options.maxHeight, options.direct)
  return resolveVideo(target, undefined, signal, host, options.maxHeight, options.direct)
}
