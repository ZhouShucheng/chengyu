import { EXTRACTED_AUDIO_LABEL } from '../src/audio.ts'
import { buildCoverCandidates } from '../src/cover.ts'
import { AppError } from '../src/errors.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { filterByMaxHeight, qualityRange, shortSide } from '../src/quality.ts'
import { cleanOriginalImageUrl, isBaiduMediaHost, normalizeMediaUrl, safeBaseName } from './url.ts'

type JsonRecord = Record<string, unknown>

function asRecord(value: unknown): JsonRecord | null {
  return value && typeof value === 'object' && !Array.isArray(value) ? (value as JsonRecord) : null
}

function asArray(value: unknown): unknown[] {
  return Array.isArray(value) ? value : []
}

function asString(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

function asNumber(value: unknown): number | undefined {
  if (typeof value === 'number' && Number.isFinite(value)) return value
  if (typeof value === 'string' && value.trim()) {
    const parsed = Number(value)
    if (Number.isFinite(parsed)) return parsed
  }
  return undefined
}

function jsonObjectAt(text: string, start: number): string | null {
  let depth = 0
  let inString = false
  let escaped = false
  for (let index = start; index < text.length; index += 1) {
    const char = text[index]
    if (inString) {
      if (escaped) escaped = false
      else if (char === '\\') escaped = true
      else if (char === '"') inString = false
      continue
    }
    if (char === '"') inString = true
    else if (char === '{') depth += 1
    else if (char === '}') {
      depth -= 1
      if (depth === 0) return text.slice(start, index + 1)
    }
  }
  return null
}

/** 从分享页 HTML 里取出 `window.jsonData` / `global.jsonData` 对应的 JSON。 */
export function extractJsonData(html: string): JsonRecord | null {
  for (const marker of ['global.jsonData', 'window.jsonData']) {
    let from = 0
    while (from < html.length) {
      const index = html.indexOf(marker, from)
      if (index < 0) break
      from = index + marker.length
      let cursor = from
      while (cursor < html.length && /\s/.test(html[cursor] ?? '')) cursor += 1
      if (html[cursor] !== '=') continue
      cursor += 1
      while (cursor < html.length && /\s/.test(html[cursor] ?? '')) cursor += 1
      if (html[cursor] !== '{') continue
      const raw = jsonObjectAt(html, cursor)
      if (!raw) continue
      try {
        const parsed = JSON.parse(raw)
        if (asRecord(parsed)) return parsed as JsonRecord
      } catch {
        // 继续找下一个 marker
      }
    }
  }
  return null
}

export function readBaiduData(html: string): JsonRecord | null {
  const payload = extractJsonData(html)
  return payload ? asRecord(payload.data) : null
}

function timestampMs(value: number | undefined): number | undefined {
  if (!value || value <= 0) return undefined
  return value < 1_000_000_000_000 ? Math.round(value * 1000) : Math.round(value)
}

function secondsMs(value: number | undefined): number | undefined {
  if (!value || value <= 0) return undefined
  return Math.round(value * 1000)
}

function dimensionLabel(width?: number, height?: number): string | null {
  if (!width || !height || width <= 0 || height <= 0) return null
  return `${Math.round(width)}×${Math.round(height)}`
}

function allowedMediaUrl(raw: string | undefined | null): string | null {
  if (!raw) return null
  const normalized = normalizeMediaUrl(raw)
  try {
    const parsed = new URL(normalized)
    return isBaiduMediaHost(parsed.hostname) ? parsed.toString() : null
  } catch {
    return null
  }
}

interface BaiduVideoChoice {
  source: string
  label: string
  width?: number
  height?: number
  size?: number
}

function parseVideoDims(raw: unknown): { width: number; height: number } | null {
  const text = asString(raw)
  const match = /^(\d+)\$\$(\d+)$/.exec(text) ?? /^(\d+)[^\d]+(\d+)$/.exec(text)
  if (!match) return null
  const width = Number(match[1])
  const height = Number(match[2])
  if (!width || !height) return null
  return { width, height }
}

function resolveVideo(data: JsonRecord, fallbackId: string, maxHeight?: number): ResolvedMedia {
  const videoInfo = asRecord(data.videoInfo)
  if (!videoInfo) throw new AppError('NO_MEDIA', '没有找到可下载的视频', 422)

  const pageWidth = asNumber(data.videoWidth) ?? asNumber(videoInfo.width)
  const pageHeight = asNumber(data.videoHeight) ?? asNumber(videoInfo.height)
  const vertical =
    data.isVertical === true ||
    data.isVertical === '1' ||
    (pageWidth !== undefined && pageHeight !== undefined && pageHeight > pageWidth)

  const orient = (width?: number, height?: number) => {
    if (!width || !height) return null
    if (vertical && width > height) return { width: height, height: width }
    return { width, height }
  }

  const choices: BaiduVideoChoice[] = []
  const seen = new Set<string>()
  for (const raw of asArray(videoInfo.clarityArr)) {
    const entry = asRecord(raw)
    if (!entry) continue
    const source = allowedMediaUrl(asString(entry.url))
    if (!source || seen.has(source)) continue
    seen.add(source)
    const dims = orient(
      parseVideoDims(entry.vodVideoHW)?.width ?? pageWidth,
      parseVideoDims(entry.vodVideoHW)?.height ?? pageHeight
    )
    const sizeMb = asNumber(entry.videoSize)
    const size = sizeMb && sizeMb > 0 ? Math.round(sizeMb * 1024 * 1024) : undefined
    choices.push({
      source,
      label: dimensionLabel(dims?.width, dims?.height) ?? (asString(entry.name) || '视频'),
      width: dims?.width,
      height: dims?.height,
      size
    })
  }

  const playSource = allowedMediaUrl(asString(videoInfo.play_url))
  if (playSource && !seen.has(playSource)) {
    const dims =
      orient(asNumber(videoInfo.width), asNumber(videoInfo.height)) ?? orient(pageWidth, pageHeight)
    choices.push({
      source: playSource,
      label: dimensionLabel(dims?.width, dims?.height) ?? '视频',
      width: dims?.width,
      height: dims?.height
    })
    seen.add(playSource)
  }

  if (choices.length === 0) {
    throw new AppError('NO_MEDIA', '没有找到可下载的视频', 422)
  }

  const range = qualityRange(choices)
  if (maxHeight && range && range.min > maxHeight) {
    throw new AppError('QUALITY_NOT_AVAILABLE', '没有这个低档位的画质，请选择更高档画质或默认', 422)
  }
  const pool = filterByMaxHeight(choices, maxHeight)
  pool.sort((left, right) => {
    const bySide = shortSide(right) - shortSide(left)
    if (bySide !== 0) return bySide
    return (right.size ?? 0) - (left.size ?? 0)
  })
  const chosen = pool[0]
  if (!chosen) throw new AppError('NO_MEDIA', '没有找到可下载的视频', 422)

  const title = asString(data.title) || asString(videoInfo.title) || `百度视频 ${fallbackId}`
  const authorRec = asRecord(data.author)
  const author = asString(authorRec?.name) || undefined
  const publishedAt = timestampMs(asNumber(authorRec?.publish_time) ?? asNumber(data.publish_time))
  const durationMs = secondsMs(asNumber(videoInfo.duration))
  const rawCover = allowedMediaUrl(asString(videoInfo.posterImage))
  const cover = rawCover ?? undefined
  const baseName = safeBaseName(title, `baidu_${fallbackId}`)
  const qualityFallback = Boolean(maxHeight && range && maxHeight > range.max)

  const resolved: ResolvedMedia = {
    platform: 'baidu',
    kind: 'video',
    title,
    author,
    cover,
    durationMs,
    publishedAt,
    qualityFallback,
    items: [
      {
        index: 0,
        kind: 'video',
        label: chosen.label,
        fileNameBase: baseName,
        source: chosen.source,
        ...(chosen.size ? { size: chosen.size } : {})
      },
      {
        index: 1,
        kind: 'audio',
        label: EXTRACTED_AUDIO_LABEL,
        fileNameBase: `${baseName}_音频`,
        source: chosen.source,
        extractFromBase: baseName,
        extractVideoSource: chosen.source
      }
    ]
  }

  resolved.coverCandidates = buildCoverCandidates(resolved, `${baseName}_封面`, isBaiduMediaHost, {
    origins: cover ? [cover] : []
  })
  return resolved
}

function parseImageDims(record: JsonRecord): { width: number; height: number } | null {
  const original = asRecord(record.original)
  const width = asNumber(original?.width)
  const height = asNumber(original?.height)
  if (width && height) return { width, height }
  // 动态接口的 w_h_rate 是宽高比；没有原图尺寸时用固定宽度补齐标签。
  const rate = asNumber(record.w_h_rate)
  if (rate && rate > 0) return { width: 1080, height: Math.round(1080 / rate) }
  return null
}

function resolveDynamicImages(
  data: JsonRecord,
  fallbackId: string,
  direct: boolean
): ResolvedMedia {
  const dt = asRecord(asRecord(data.content)?.dt)
  if (!dt) throw new AppError('NO_MEDIA', '没有找到可下载的图片', 422)

  const titleParts = asArray(dt.title)
    .map((entry) => asString(asRecord(entry)?.content))
    .filter(Boolean)
  const endCard = asRecord(data.playEndCard)
  const title =
    titleParts.join('').trim() ||
    asString(endCard?.title) ||
    asString(data.meta_title) ||
    `百度动态 ${fallbackId}`
  const authorRec = asRecord(data.author)
  const author = asString(authorRec?.name) || undefined
  const publishedAt = timestampMs(asNumber(authorRec?.publish_time))
  const baseName = safeBaseName(title, `baidu_${fallbackId}`)

  const seen = new Set<string>()
  const items: MediaSource[] = []
  for (const raw of asArray(dt.image_items)) {
    if (items.length >= 40) break
    const entry = asRecord(raw)
    if (!entry) continue
    const corsUrl = allowedMediaUrl(asString(entry.image_url))
    const fullUrl =
      cleanOriginalImageUrl(asString(entry.hd_image_url)) ??
      cleanOriginalImageUrl(asString(asRecord(entry.original)?.url)) ??
      corsUrl
    const source = direct ? (corsUrl ?? fullUrl) : (fullUrl ?? corsUrl)
    if (!source || seen.has(source)) continue
    seen.add(source)
    const backups = corsUrl && corsUrl !== source ? [corsUrl] : undefined
    const dims = parseImageDims(entry)
    const original = asRecord(entry.original)
    const size = asNumber(original?.size)
    items.push({
      index: items.length,
      kind: 'image',
      label: dimensionLabel(dims?.width, dims?.height) ?? `图片 ${items.length + 1}`,
      fileNameBase: `${baseName}_${items.length + 1}`,
      source,
      ...(backups ? { fallbackSources: backups } : {}),
      ...(size && size > 0 ? { size } : {})
    })
  }

  if (items.length === 0) throw new AppError('NO_MEDIA', '没有找到可下载的图片', 422)

  return {
    platform: 'baidu',
    kind: 'images',
    title,
    desc: titleParts.join('').trim() || undefined,
    author,
    cover: items[0]?.source,
    publishedAt,
    items
  }
}

function resolveNewsImages(data: JsonRecord, fallbackId: string, direct: boolean): ResolvedMedia {
  const pageInfo = asRecord(data.pageInfo)
  if (!pageInfo) throw new AppError('NO_MEDIA', '没有找到可下载的图片', 422)
  const content = asRecord(pageInfo.content)
  const head = asRecord(pageInfo.head)
  const common = asRecord(pageInfo.common)
  const favorite = asRecord(common?.favorite)
  const attention = asRecord(head?.attention)

  const title = asString(common?.title) || asString(favorite?.title) || `百度图文 ${fallbackId}`
  const author =
    asString(attention?.name) ||
    asString(head?.resourcename) ||
    asString(favorite?.source) ||
    undefined
  const publishedAt = timestampMs(
    asNumber(head?.updatetime) ?? asNumber(common?.publish_time) ?? asNumber(head?.publishtime)
  )
  const baseName = safeBaseName(title, `baidu_${fallbackId}`)

  const rawImages = Array.isArray(content?.imglist)
    ? content.imglist
    : asRecord(content?.imglist)
      ? Object.values(asRecord(content?.imglist) ?? {})
      : []
  const seen = new Set<string>()
  const items: MediaSource[] = []
  for (const raw of rawImages) {
    if (items.length >= 40) break
    const entry = asRecord(raw)
    if (!entry) continue
    const original = asRecord(entry.original)
    const corsUrl = allowedMediaUrl(asString(entry.url))
    const originalUrl = cleanOriginalImageUrl(asString(original?.url))
    const source = direct ? (corsUrl ?? originalUrl) : (originalUrl ?? corsUrl)
    if (!source || seen.has(source)) continue
    seen.add(source)
    const backups = corsUrl && corsUrl !== source ? [corsUrl] : undefined

    const originalWidth = asNumber(original?.width)
    const originalHeight = asNumber(original?.height)
    const imgWidth = asNumber(entry.width)
    const imgHeight = asNumber(entry.height)
    let dims: { width: number; height: number } | null = null
    if (originalWidth && originalHeight) {
      dims = { width: originalWidth, height: originalHeight }
    } else if (originalWidth && imgWidth && imgHeight) {
      dims = { width: originalWidth, height: Math.round((originalWidth * imgHeight) / imgWidth) }
    } else if (imgWidth && imgHeight) {
      dims = { width: imgWidth, height: imgHeight }
    }
    const size = asNumber(original?.size) ?? asNumber(entry.size)
    items.push({
      index: items.length,
      kind: 'image',
      label: dimensionLabel(dims?.width, dims?.height) ?? `图片 ${items.length + 1}`,
      fileNameBase: `${baseName}_${items.length + 1}`,
      source,
      ...(backups ? { fallbackSources: backups } : {}),
      ...(size && size > 0 ? { size } : {})
    })
  }

  if (items.length === 0) throw new AppError('NO_MEDIA', '没有找到可下载的图片', 422)

  return {
    platform: 'baidu',
    kind: 'images',
    title,
    author,
    cover: items[0]?.source,
    publishedAt,
    items
  }
}

export function toResolvedMedia(
  data: JsonRecord,
  fallbackId = 'baidu',
  options: { maxHeight?: number; direct?: boolean } = {}
): ResolvedMedia {
  const direct = options.direct === true
  if (asRecord(data.pageInfo)) return resolveNewsImages(data, fallbackId, direct)
  if (asRecord(asRecord(data.content)?.dt)) return resolveDynamicImages(data, fallbackId, direct)
  if (asRecord(data.videoInfo)) return resolveVideo(data, fallbackId, options.maxHeight)
  throw new AppError('NO_MEDIA', '没有找到可下载的视频或图片', 422)
}
