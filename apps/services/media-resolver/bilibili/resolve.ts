import { DIRECT_AUDIO_LABEL, EXTRACTED_AUDIO_LABEL } from '../src/audio.ts'
import { bilibiliCodecRank } from '../src/codec.ts'
import { buildCoverCandidates } from '../src/cover.ts'
import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'
import type { MediaSource, ResolvedMedia, ResolveOptions } from '../src/platform.ts'
import {
  BILIBILI_DIRECT_NOTICE,
  enrichBilibiliDirectImages,
  resolveBilibiliDirectStreams
} from './direct.ts'
import { filterByMaxHeight, shortSide } from '../src/quality.ts'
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

// 下载完成前用请求档位做占位，完成后用实测分辨率覆盖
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

function videoCodecOf(stream: DashStream): string | undefined {
  if (stream.codecid === 7) return 'avc'
  if (stream.codecid === 12) return 'hevc'
  if (stream.codecid === 13) return 'av1'
  const raw = (stream.codecs ?? '').toLowerCase()
  if (raw.startsWith('avc') || raw.startsWith('h264')) return 'avc'
  if (raw.startsWith('hev') || raw.startsWith('hvc') || raw.startsWith('h265')) return 'hevc'
  if (raw.startsWith('av01') || raw.startsWith('av1')) return 'av1'
  return undefined
}

function audioCodecOf(stream: DashStream): string {
  const raw = `${stream.codecs ?? ''} ${stream.mimeType ?? ''}`.toLowerCase()
  if (raw.includes('flac')) return 'flac'
  if (raw.includes('ec-3') || raw.includes('eac3')) return 'eac3'
  if (raw.includes('ac-3') || raw.includes('ac3')) return 'ac3'
  if (raw.includes('opus')) return 'opus'
  return 'aac'
}

function dimensionsForSide(
  side: number,
  refWidth?: number,
  refHeight?: number
): { width: number; height: number } {
  if (side <= 0) return { width: 0, height: 0 }
  const width = refWidth ?? 0
  const height = refHeight ?? 0
  if (width > 0 && height > 0) {
    if (height > width) return { width: side, height: Math.round((side * height) / width) }
    return { width: Math.round((side * width) / height), height: side }
  }
  return { width: Math.round((side * 16) / 9), height: side }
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

function buildDashMedia(
  dash: Awaited<ReturnType<typeof fetchDash>>,
  baseName: string,
  durationMs?: number
): MediaSource[] | null {
  const seenVideos = new Set<string>()
  const videos = dash.video
    .filter((stream) => stream.baseUrl && stream.width > 0 && stream.height > 0)
    .filter((stream) => {
      const key = normalizeMediaUrl(stream.baseUrl)
      if (seenVideos.has(key)) return false
      seenVideos.add(key)
      return true
    })
    .sort((left, right) => {
      const bySide = shortSide(right) - shortSide(left)
      if (bySide !== 0) return bySide
      const byQuality = right.id - left.id
      if (byQuality !== 0) return byQuality
      const byCodec = bilibiliCodecRank(left.codecid) - bilibiliCodecRank(right.codecid)
      if (byCodec !== 0) return byCodec
      return right.bandwidth - left.bandwidth
    })
  if (videos.length === 0) return null

  const seenAudios = new Set<string>()
  const audios = dash.audio
    .filter((stream) => stream.baseUrl)
    .filter((stream) => {
      const key = normalizeMediaUrl(stream.baseUrl)
      if (seenAudios.has(key)) return false
      seenAudios.add(key)
      return true
    })
    .sort((left, right) => right.bandwidth - left.bandwidth)
  if (audios.length === 0) return null

  const dashDurationMs = dash.timelengthMs ?? durationMs
  const defaultAudio = audios[0]!
  const defaultAudioUrl = normalizeMediaUrl(defaultAudio.baseUrl)
  const items: MediaSource[] = []
  videos.forEach((stream, index) => {
    items.push({
      index,
      kind: 'video',
      label: `${stream.width}×${stream.height}`,
      fileNameBase: baseName,
      source: normalizeMediaUrl(stream.baseUrl),
      ...(stream.backupUrls.length
        ? { fallbackSources: stream.backupUrls.map(normalizeMediaUrl) }
        : {}),
      audioSource: defaultAudioUrl,
      ...(defaultAudio.backupUrls.length
        ? { audioFallbackSources: defaultAudio.backupUrls.map(normalizeMediaUrl) }
        : {}),
      ...(estimateDashSize(stream.bandwidth, dashDurationMs)
        ? { size: estimateDashSize(stream.bandwidth, dashDurationMs) }
        : {}),
      width: stream.width,
      height: stream.height,
      ...(videoCodecOf(stream) ? { codec: videoCodecOf(stream) } : {}),
      ...(stream.bandwidth > 0 ? { bitrate: stream.bandwidth } : {})
    })
  })
  audios.forEach((stream, offset) => {
    const size = estimateDashSize(stream.bandwidth, dashDurationMs)
    items.push({
      index: videos.length + offset,
      kind: 'audio',
      label: DIRECT_AUDIO_LABEL,
      fileNameBase: `${baseName}_音频`,
      source: normalizeMediaUrl(stream.baseUrl),
      ...(stream.backupUrls.length
        ? { fallbackSources: stream.backupUrls.map(normalizeMediaUrl) }
        : {}),
      audioDirect: true,
      ...(size ? { size } : {}),
      codec: audioCodecOf(stream),
      ...(stream.bandwidth > 0 ? { bitrate: stream.bandwidth } : {})
    })
  })
  return items
}

async function buildProgressiveVariants(
  bvid: string,
  cid: number,
  baseName: string,
  signal: AbortSignal,
  host: MediaHost,
  refWidth?: number,
  refHeight?: number
): Promise<MediaSource[]> {
  const byQuality = new Map<number, Awaited<ReturnType<typeof fetchProgressive>>>()
  let firstError: unknown
  for (const qn of [64, 32, 16]) {
    try {
      const result = await fetchProgressive(bvid, cid, signal, host, qn)
      const quality = result.quality > 0 ? result.quality : qn
      if (!byQuality.has(quality)) byQuality.set(quality, result)
    } catch (error) {
      if (signal.aborted) throw error
      firstError ??= error
    }
  }
  if (byQuality.size === 0 && firstError) throw firstError
  const entries = [...byQuality.entries()].sort((left, right) => right[0] - left[0])
  const items: MediaSource[] = []
  for (const [quality, progressive] of entries) {
    const primary = progressive.segments[0]
    if (!primary) continue
    const totalSize = progressive.segments.reduce((sum, segment) => sum + (segment.size ?? 0), 0)
    const side = qnHeight(quality) > 0 ? qnHeight(quality) : qnHeight(progressive.quality)
    const dims = dimensionsForSide(side, refWidth, refHeight)
    items.push({
      index: items.length,
      kind: 'video',
      label: qualityLabel(quality > 0 ? quality : progressive.quality),
      fileNameBase: baseName,
      source: normalizeMediaUrl(primary.url),
      ...(primary.backups.length
        ? { fallbackSources: primary.backups.map(normalizeMediaUrl) }
        : {}),
      ...(progressive.segments.length > 1
        ? { segmentSources: progressive.segments.map((segment) => normalizeMediaUrl(segment.url)) }
        : {}),
      ...(totalSize > 0 ? { size: totalSize } : {}),
      ...(dims.width > 0 ? { width: dims.width } : {}),
      ...(dims.height > 0 ? { height: dims.height } : {})
    })
  }
  if (items.length === 0) return []
  const first = entries[0]?.[1].segments[0]
  if (first) {
    items.push({
      index: items.length,
      kind: 'audio',
      label: EXTRACTED_AUDIO_LABEL,
      fileNameBase: `${baseName}_音频`,
      source: normalizeMediaUrl(first.url),
      ...(first.backups.length ? { fallbackSources: first.backups.map(normalizeMediaUrl) } : {}),
      extractFromBase: baseName,
      extractVideoSource: normalizeMediaUrl(first.url)
    })
  }
  return items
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
  const refWidth = page?.dimension?.width ?? view.dimension?.width
  const refHeight = page?.dimension?.height ?? view.dimension?.height

  let items: MediaSource[] | null = null
  if (direct) {
    const streams = await resolveBilibiliDirectStreams(view.bvid, cid, signal, host)
    if (streams.length > 0) {
      const videos: MediaSource[] = streams.map((stream, index) => {
        const side = qnHeight(stream.quality)
        const dims = dimensionsForSide(side, refWidth, refHeight)
        return {
          index,
          kind: 'video',
          label: qualityLabel(stream.quality),
          fileNameBase: baseName,
          source: stream.url,
          direct: {
            openUrl: stream.url,
            ...(stream.probe.fetchable ? { fetchUrl: stream.url } : {}),
            ...(stream.probe.size ? { size: stream.probe.size } : {})
          },
          ...(dims.width > 0 ? { width: dims.width } : {}),
          ...(dims.height > 0 ? { height: dims.height } : {})
        }
      })
      const firstUrl = streams[0]!.url
      videos.push({
        index: videos.length,
        kind: 'audio',
        label: EXTRACTED_AUDIO_LABEL,
        fileNameBase: `${baseName}_音频`,
        source: firstUrl,
        direct: { reason: 'AUDIO_REQUIRES_FFMPEG' },
        extractFromBase: baseName,
        extractVideoSource: firstUrl
      })
      items = videos
    } else {
      items = [
        {
          index: 0,
          kind: 'video',
          label: '720p',
          fileNameBase: baseName,
          source: '',
          direct: { reason: 'REFERER_REQUIRED' }
        },
        {
          index: 1,
          kind: 'audio',
          label: EXTRACTED_AUDIO_LABEL,
          fileNameBase: `${baseName}_音频`,
          source: '',
          direct: { reason: 'AUDIO_REQUIRES_FFMPEG' },
          extractFromBase: baseName
        }
      ]
    }
  } else {
    if (credential) {
      try {
        const dash = await fetchDash(view.bvid, cid, signal, host, credential.cookie, 120)
        const dashItems = buildDashMedia(dash, baseName, durationMs)
        if (dashItems) items = dashItems
      } catch (error) {
        if (signal.aborted) throw error
      }
    }
    if (!items) {
      const progressive = await buildProgressiveVariants(
        view.bvid,
        cid,
        baseName,
        signal,
        host,
        refWidth,
        refHeight
      )
      if (progressive.length > 0) items = progressive
    }
  }

  if (!items || items.length === 0) {
    throw new AppError('RESOLVE_FAILED', '没有找到视频流', 422)
  }

  let maxAvailable = 0
  for (const item of items) {
    if (item.kind !== 'video') continue
    const width = item.width ?? 0
    const height = item.height ?? 0
    if (width <= 0 || height <= 0) continue
    const side = Math.min(width, height)
    if (side > maxAvailable) maxAvailable = side
  }
  const qualityFallback = Boolean(maxHeight && maxAvailable > 0 && maxHeight > maxAvailable)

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
    items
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
