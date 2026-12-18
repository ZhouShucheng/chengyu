import { EXTRACTED_AUDIO_LABEL } from '../src/audio.ts'
import { buildCoverCandidates } from '../src/cover.ts'
import { AppError } from '../src/errors.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { qualityRange, shortSide } from '../src/quality.ts'
import { isWeiboMediaHost, safeBaseName, toWeiboMediaUrl } from './url.ts'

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

const MONTHS: Record<string, number> = {
  jan: 0,
  feb: 1,
  mar: 2,
  apr: 3,
  may: 4,
  jun: 5,
  jul: 6,
  aug: 7,
  sep: 8,
  oct: 9,
  nov: 10,
  dec: 11
}

/** 微博 created_at 形如 `Wed Dec 16 14:58:04 +0800 2026`。 */
function parseWeiboDate(value: unknown): number | undefined {
  if (typeof value === 'number') return timestampMs(value)
  if (typeof value !== 'string') return undefined
  const text = value.trim()
  if (!text) return undefined
  if (/^\d+$/.test(text)) return timestampMs(Number(text))
  const match =
    /^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+([+-])(\d{2})(\d{2})\s+(\d{4})$/.exec(
      text
    )
  if (!match) return undefined
  const month = MONTHS[(match[1] ?? '').toLowerCase()]
  if (month === undefined) return undefined
  const day = Number(match[2])
  const hour = Number(match[3])
  const minute = Number(match[4])
  const second = Number(match[5])
  const sign = match[6] === '-' ? -1 : 1
  const offsetMinutes = sign * (Number(match[7]) * 60 + Number(match[8]))
  const year = Number(match[9])
  const ms = Date.UTC(year, month, day, hour, minute, second) - offsetMinutes * 60_000
  return ms > 0 ? ms : undefined
}

function decodeEntities(input: string): string {
  return input.replace(/&(#x?[0-9a-f]+|[a-z]+);/gi, (match, code: string) => {
    const lower = code.toLowerCase()
    if (lower === 'amp') return '&'
    if (lower === 'lt') return '<'
    if (lower === 'gt') return '>'
    if (lower === 'quot') return '"'
    if (lower === 'apos' || lower === '#39') return "'"
    if (lower === 'nbsp') return ' '
    if (lower.startsWith('#x')) {
      const parsed = Number.parseInt(lower.slice(2), 16)
      return Number.isFinite(parsed) && parsed >= 0 && parsed <= 0x10ffff
        ? String.fromCodePoint(parsed)
        : match
    }
    if (lower.startsWith('#')) {
      const parsed = Number.parseInt(lower.slice(1), 10)
      return Number.isFinite(parsed) && parsed >= 0 && parsed <= 0x10ffff
        ? String.fromCodePoint(parsed)
        : match
    }
    return match
  })
}

export function cleanWeiboText(raw: string | undefined): string {
  if (!raw) return ''
  let text = raw.replace(/<br\s*\/?>/gi, '\n')
  text = text.replace(/<[^>]*>/g, '')
  text = decodeEntities(text)
  return text
    .replace(/[\u200b-\u200d\ufeff]/g, '')
    .replace(/[ \t]+/g, ' ')
    .replace(/\n\s*\n+/g, '\n')
    .trim()
}

function titleFromText(text: string, fallback: string): string {
  const firstLine =
    text
      .split('\n')
      .find((line) => line.trim())
      ?.trim() ?? ''
  if (!firstLine) return fallback
  return firstLine.length > 60 ? `${firstLine.slice(0, 60)}…` : firstLine
}

interface VideoChoice {
  source: string
  label: string
  width?: number
  height?: number
}

function parseVideoDims(
  source: string,
  labelHint: string | undefined,
  orientation: string | undefined
): { width?: number; height?: number } {
  try {
    const template = new URL(source).searchParams.get('template')
    const match = template ? /^(\d+)x(\d+)/i.exec(template) : null
    if (match) {
      const width = Number(match[1])
      const height = Number(match[2])
      if (width > 0 && height > 0) return { width, height }
    }
  } catch {
    // 忽略无法解析的地址，继续按标签兜底
  }
  const sideMatch = labelHint ? /(\d{3,4})\s*P/i.exec(labelHint) : null
  const side = sideMatch ? Number(sideMatch[1]) : 0
  if (side > 0) {
    if ((orientation ?? '').toLowerCase() === 'vertical') {
      return { width: side, height: Math.round((side * 16) / 9) }
    }
    return { width: Math.round((side * 16) / 9), height: side }
  }
  return {}
}

function collectVideoChoices(
  urls: unknown,
  streamUrl: string | undefined,
  orientation: string | undefined
): VideoChoice[] {
  const choices: VideoChoice[] = []
  const seen = new Set<string>()
  const seenResolutions = new Set<string>()
  const add = (raw: string | undefined, hint?: string) => {
    const source = toWeiboMediaUrl(raw)
    if (!source || seen.has(source)) return
    seen.add(source)
    const dims = parseVideoDims(source, hint, orientation)
    const resolution = dimensionLabel(dims.width, dims.height)
    if (resolution && seenResolutions.has(resolution)) return
    if (resolution) seenResolutions.add(resolution)
    choices.push({
      source,
      label: resolution ?? (hint || '视频'),
      width: dims.width,
      height: dims.height
    })
  }

  const record = asRecord(urls)
  if (record) {
    for (const [key, value] of Object.entries(record)) {
      const url = asString(value) || asString(asRecord(value)?.url)
      if (url) add(url, key)
    }
  }
  add(streamUrl, '视频')
  return choices
}

interface ResolvedVideoInput {
  title: string
  desc?: string
  author?: string
  coverRaw?: string
  publishedAt?: number
  durationMs?: number
  urls: unknown
  streamUrl?: string
  orientation?: string
  fallbackId: string
  maxHeight?: number
}

function buildResolvedVideo(input: ResolvedVideoInput): ResolvedMedia {
  const choices = collectVideoChoices(input.urls, input.streamUrl, input.orientation)
  if (choices.length === 0) {
    throw new AppError('NO_MEDIA', '没有找到可下载的视频', 422)
  }

  const range = qualityRange(choices)
  choices.sort((left, right) => {
    const bySide = shortSide(right) - shortSide(left)
    if (bySide !== 0) return bySide
    return right.source.localeCompare(left.source)
  })
  const chosen = choices[0]
  if (!chosen) throw new AppError('NO_MEDIA', '没有找到可下载的视频', 422)

  const title = input.title || `微博视频 ${input.fallbackId}`
  const baseName = safeBaseName(title, `weibo_${input.fallbackId}`)
  const qualityFallback = Boolean(
    input.maxHeight && input.maxHeight > 0 && range && input.maxHeight > range.max
  )
  const cover = toWeiboMediaUrl(input.coverRaw) ?? undefined
  const items: MediaSource[] = choices.map((choice, index) => ({
    index,
    kind: 'video',
    label: choice.label,
    fileNameBase: baseName,
    source: choice.source,
    ...(choice.width !== undefined ? { width: choice.width } : {}),
    ...(choice.height !== undefined ? { height: choice.height } : {})
  }))
  items.push({
    index: choices.length,
    kind: 'audio',
    label: EXTRACTED_AUDIO_LABEL,
    fileNameBase: `${baseName}_音频`,
    source: chosen.source,
    extractFromBase: baseName,
    extractVideoSource: chosen.source
  })

  const resolved: ResolvedMedia = {
    platform: 'weibo',
    kind: 'video',
    title,
    ...(input.desc ? { desc: input.desc } : {}),
    ...(input.author ? { author: input.author } : {}),
    ...(cover ? { cover } : {}),
    ...(input.durationMs ? { durationMs: input.durationMs } : {}),
    ...(input.publishedAt ? { publishedAt: input.publishedAt } : {}),
    qualityFallback,
    items
  }
  resolved.coverCandidates = buildCoverCandidates(resolved, `${baseName}_封面`, isWeiboMediaHost, {
    origins: cover ? [cover] : []
  })
  return resolved
}

function pageInfoIsVideo(pageInfo: JsonRecord | null): boolean {
  if (!pageInfo) return false
  const type = asString(pageInfo.type).toLowerCase()
  const objectType = asString(pageInfo.object_type)
  return (
    type === 'video' ||
    objectType === '11' ||
    asRecord(pageInfo.urls) !== null ||
    asRecord(pageInfo.media_info) !== null
  )
}

function hasWeiboMedia(data: JsonRecord): boolean {
  if (asArray(data.pics).some((entry) => asRecord(entry) !== null)) return true
  const pageInfo = asRecord(data.page_info)
  if (pageInfoIsVideo(pageInfo)) return true
  return false
}

function statusVideo(
  data: JsonRecord,
  pageInfo: JsonRecord,
  maxHeight?: number,
  fallbackId = 'weibo'
): ResolvedMedia {
  const mediaInfo = asRecord(pageInfo.media_info)
  const streamUrl =
    asString(mediaInfo?.stream_url) ||
    asString(mediaInfo?.stream_url_hd) ||
    asString(pageInfo.stream_url)
  const duration = asNumber(mediaInfo?.duration) ?? asNumber(pageInfo.duration)
  const pageTitle = asString(pageInfo.page_title) || asString(pageInfo.title)
  const text = cleanWeiboText(asString(data.text))
  const title = pageTitle || titleFromText(text, `微博视频 ${fallbackId}`)
  const author = asString(asRecord(data.user)?.screen_name) || undefined
  const coverRaw =
    asString(asRecord(pageInfo.page_pic)?.url) ||
    asString(data.bmiddle_pic) ||
    asString(data.thumbnail_pic)
  return buildResolvedVideo({
    title,
    author,
    coverRaw,
    publishedAt: parseWeiboDate(data.created_at),
    durationMs: secondsMs(duration),
    urls: pageInfo.urls,
    streamUrl: streamUrl || undefined,
    orientation: asString(pageInfo.video_orientation) || undefined,
    fallbackId,
    maxHeight
  })
}

function imageDims(
  entry: JsonRecord,
  full: JsonRecord | null
): { width?: number; height?: number } {
  const geo = asRecord(full?.geo) ?? asRecord(entry.geo)
  let width = asNumber(geo?.width)
  let height = asNumber(geo?.height)
  if (!width || !height) {
    const original = asRecord(entry.original)
    width = width ?? asNumber(original?.width)
    height = height ?? asNumber(original?.height)
  }
  return width && height ? { width, height } : {}
}

function statusImages(data: JsonRecord, pics: unknown[], fallbackId: string): ResolvedMedia {
  const text = cleanWeiboText(asString(data.text))
  const title = titleFromText(text, `微博图文 ${fallbackId}`)
  const baseName = safeBaseName(title, `weibo_${fallbackId}`)
  const author = asString(asRecord(data.user)?.screen_name) || undefined
  const seen = new Set<string>()
  const items: MediaSource[] = []

  for (const raw of pics) {
    if (items.length >= 40) break
    const entry = asRecord(raw)
    if (!entry) continue
    const full =
      asRecord(entry.large) ??
      asRecord(entry.largest) ??
      asRecord(entry.mw2000) ??
      asRecord(entry.original)
    const fullUrl =
      asString(full?.url) ||
      asString(entry.bmiddle_pic) ||
      asString(entry.thumbnail_pic) ||
      asString(entry.url)
    const source = toWeiboMediaUrl(fullUrl)
    if (!source || seen.has(source)) continue
    seen.add(source)

    const thumb = toWeiboMediaUrl(asString(entry.url))
    const backups = thumb && thumb !== source ? [thumb] : undefined
    const dims = imageDims(entry, full)
    const original = asRecord(entry.original)
    const sizeValue = asNumber(original?.size) ?? asNumber(full?.size)
    const size = sizeValue && sizeValue > 0 ? sizeValue : undefined
    items.push({
      index: items.length,
      kind: 'image',
      label: dimensionLabel(dims.width, dims.height) ?? `图片 ${items.length + 1}`,
      fileNameBase: `${baseName}_${items.length + 1}`,
      source,
      ...(backups ? { fallbackSources: backups } : {}),
      ...(size ? { size } : {})
    })
  }

  if (items.length === 0) {
    throw new AppError('NO_MEDIA', '没有找到可下载的图片', 422)
  }

  return {
    platform: 'weibo',
    kind: 'images',
    title,
    ...(text ? { desc: text } : {}),
    ...(author ? { author } : {}),
    cover: items[0]?.source,
    ...(parseWeiboDate(data.created_at) ? { publishedAt: parseWeiboDate(data.created_at) } : {}),
    items
  }
}

export function resolveWeiboStatus(
  data: JsonRecord,
  fallbackId = 'weibo',
  options: { maxHeight?: number } = {}
): ResolvedMedia {
  let holder = data
  for (let depth = 0; depth < 4 && !hasWeiboMedia(holder); depth += 1) {
    const retweeted = asRecord(holder.retweeted_status)
    if (!retweeted) break
    holder = retweeted
  }

  const pageInfo = asRecord(holder.page_info)
  if (pageInfo && pageInfoIsVideo(pageInfo)) {
    return statusVideo(holder, pageInfo, options.maxHeight, fallbackId)
  }
  const pics = asArray(holder.pics)
  if (pics.length > 0) return statusImages(holder, pics, fallbackId)
  throw new AppError('NO_MEDIA', '没有找到可下载的视频或图片', 422)
}

export function resolveWeiboVideoInfo(
  info: JsonRecord,
  fallbackId = 'weibo',
  options: { maxHeight?: number } = {}
): ResolvedMedia {
  const text = cleanWeiboText(asString(info.text))
  const title = asString(info.title) || titleFromText(text, `微博视频 ${fallbackId}`)
  const author =
    asString(info.author) ||
    asString(info.nickname) ||
    asString(asRecord(info.user)?.screen_name) ||
    undefined
  return buildResolvedVideo({
    title,
    author,
    coverRaw: asString(info.cover_image),
    publishedAt: timestampMs(asNumber(info.real_date)),
    durationMs: secondsMs(asNumber(info.duration_time)),
    urls: info.urls,
    streamUrl: asString(info.stream_url) || undefined,
    orientation: asString(info.video_orientation) || undefined,
    fallbackId,
    maxHeight: options.maxHeight
  })
}
