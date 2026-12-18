import { DIRECT_AUDIO_LABEL, EXTRACTED_AUDIO_LABEL } from '../src/audio.ts'
import { codecRank } from '../src/codec.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { qualityRange, shortSide } from '../src/quality.ts'
import { isKuaishouMediaHost, preferredImageUrl, safeBaseName } from './url.ts'

export interface KuaishouCdn {
  cdn?: string
}

interface KuaishouAtlas {
  list?: string[]
  cdnList?: KuaishouCdn[]
  cdn?: string[]
  size?: Array<{ w?: number; h?: number }>
}

interface KuaishouRepresentation {
  hidden?: boolean
  url?: string
  backupUrl?: string[]
  width?: number
  height?: number
  fileSize?: number
  videoCodec?: string
  qualityType?: string
}

interface KuaishouManifest {
  adaptationSet?: Array<{ representation?: KuaishouRepresentation[] }>
}

export interface KuaishouPhoto {
  photoId?: string
  caption?: string
  photoType?: string
  duration?: number | null
  width?: number
  height?: number
  userName?: string
  timestamp?: number
}

export interface KuaishouPhotoNode extends KuaishouPhoto {
  coverUrls?: Array<{ url?: string }>
  webpCoverUrls?: Array<{ url?: string }>
  coverUrl?: string
  photoUrl?: string
  mainMvUrls?: Array<{ url?: string }>
  manifest?: KuaishouManifest | null
  soundTrack?: { audioUrls?: Array<{ url?: string }> }
  singlePicture?: boolean
  ext_params?: {
    atlas?: KuaishouAtlas
    single?: { music?: string; musicCdnList?: Array<{ cdn?: string }> }
    video?: number
  }
}

type UnknownRecord = Record<string, unknown>

export function extractInitState(html: string): UnknownRecord | null {
  const marker = html.indexOf('window.INIT_STATE')
  if (marker < 0) return null

  const brace = html.indexOf('{', marker)
  if (brace < 0) return null

  const json = sliceJsonObject(html, brace)
  if (!json) return null

  try {
    return JSON.parse(json) as UnknownRecord
  } catch {
    return null
  }
}

function sliceJsonObject(source: string, start: number) {
  let depth = 0
  let inString = false
  let escaped = false

  for (let index = start; index < source.length; index += 1) {
    const char = source[index]

    if (inString) {
      if (escaped) escaped = false
      else if (char === '\\') escaped = true
      else if (char === '"') inString = false
      continue
    }

    if (char === '"') {
      inString = true
      continue
    }
    if (char === '{') depth += 1
    else if (char === '}') {
      depth -= 1
      if (depth === 0) return source.slice(start, index + 1)
    }
  }

  return ''
}

function isPhotoNode(value: unknown): value is KuaishouPhotoNode {
  if (!value || typeof value !== 'object') return false
  const node = value as UnknownRecord
  return (
    typeof node.photoId === 'string' &&
    (typeof node.photoType === 'string' || typeof node.caption === 'string')
  )
}

export function findPhotoNode(value: unknown, depth = 0): KuaishouPhotoNode | null {
  if (!value || typeof value !== 'object' || depth > 12) return null
  if (isPhotoNode(value)) return value

  const children = Array.isArray(value) ? value : Object.values(value)
  for (const child of children) {
    const found = findPhotoNode(child, depth + 1)
    if (found) return found
  }

  return null
}

export function readPhoto(html: string): KuaishouPhotoNode | null {
  const state = extractInitState(html)
  if (!state) return null
  return findPhotoNode(state)
}

function allowedMediaUrl(value: string | undefined): string | null {
  if (!value) return null
  try {
    const url = new URL(value)
    return isKuaishouMediaHost(url.hostname) ? url.toString() : null
  } catch {
    return null
  }
}

function firstAllowedMediaUrl(values: Array<string | undefined>): string | null {
  for (const value of values) {
    const url = allowedMediaUrl(value)
    if (url) return url
  }
  return null
}

function dimensionLabel(width?: number, height?: number): string | null {
  if (!width || !height) return null
  return `${width}×${height}`
}

function publishedAtFrom(timestamp?: number): number | undefined {
  if (!timestamp || !Number.isFinite(timestamp) || timestamp <= 0) return undefined
  return timestamp > 1e12 ? timestamp : timestamp * 1000
}

/** 实况单图即使没有动图轨，也常带 soundtrack / ext_params.single.music */
export function liveAudioUrl(photo: KuaishouPhotoNode): string | null {
  const direct = firstAllowedMediaUrl((photo.soundTrack?.audioUrls ?? []).map((entry) => entry.url))
  if (direct) return direct

  const music = photo.ext_params?.single?.music
  if (!music) return null
  if (/^https?:\/\//i.test(music)) return firstAllowedMediaUrl([music])

  for (const entry of photo.ext_params?.single?.musicCdnList ?? []) {
    if (!entry.cdn) continue
    const candidate = `https://${entry.cdn}${music.startsWith('/') ? '' : '/'}${music}`
    try {
      if (!isKuaishouMediaHost(new URL(candidate).hostname)) continue
    } catch {
      continue
    }
    return candidate
  }
  return null
}

function pickCover(photo: KuaishouPhotoNode): string | undefined {
  const entries = [...(photo.coverUrls ?? []), ...(photo.webpCoverUrls ?? [])]
  for (const entry of entries) {
    if (!entry?.url) continue
    const url = preferredImageUrl(entry.url)
    if (url) return url
  }
  return undefined
}

export interface VideoChoice {
  url: string
  label: string
  availableMaxHeight?: number
  availableMinHeight?: number
  width?: number
  height?: number
  codec?: string
  size?: number
}

function fallbackVideoChoice(photo: KuaishouPhotoNode): VideoChoice | null {
  const fallback = firstAllowedMediaUrl([
    photo.photoUrl,
    ...(photo.mainMvUrls ?? []).map((item) => item.url)
  ])
  if (!fallback) return null
  return {
    url: fallback,
    label: dimensionLabel(photo.width, photo.height) ?? '视频',
    width: photo.width,
    height: photo.height
  }
}

/** 列出 manifest 中的全部视频档位（含不同编码），按清晰度 / 编码优先级排序。 */
export function collectVideoChoices(photo: KuaishouPhotoNode): VideoChoice[] {
  const representations: Array<KuaishouRepresentation & { url: string }> = []
  const seenUrls = new Set<string>()

  for (const set of photo.manifest?.adaptationSet ?? []) {
    for (const representation of set.representation ?? []) {
      if (representation.hidden) continue
      const url = firstAllowedMediaUrl([representation.url, ...(representation.backupUrl ?? [])])
      if (!url || seenUrls.has(url)) continue
      seenUrls.add(url)
      representations.push({ ...representation, url })
    }
  }

  if (representations.length === 0) {
    const fallback = fallbackVideoChoice(photo)
    return fallback ? [fallback] : []
  }

  const range = qualityRange(representations)
  const sorted = [...representations].sort((left, right) => {
    const bySide = shortSide(right) - shortSide(left)
    if (bySide !== 0) return bySide
    const byCodec = codecRank(left.videoCodec) - codecRank(right.videoCodec)
    if (byCodec !== 0) return byCodec
    return (right.fileSize ?? 0) - (left.fileSize ?? 0)
  })

  return sorted.map((item) => ({
    url: item.url,
    label: item.qualityType?.trim() || dimensionLabel(item.width, item.height) || '视频',
    ...(range ? { availableMaxHeight: range.max, availableMinHeight: range.min } : {}),
    ...(item.width !== undefined ? { width: item.width } : {}),
    ...(item.height !== undefined ? { height: item.height } : {}),
    ...(item.videoCodec ? { codec: item.videoCodec } : {}),
    ...(item.fileSize !== undefined ? { size: item.fileSize } : {})
  }))
}

export function pickVideo(photo: KuaishouPhotoNode, maxHeight?: number): VideoChoice | null {
  const choices = collectVideoChoices(photo)
  if (choices.length === 0) return null
  if (!maxHeight || maxHeight <= 0) return choices[0] ?? null
  const capped = choices.filter((choice) => {
    const side = choice.width && choice.height ? shortSide(choice) : 0
    return side > 0 && side <= maxHeight
  })
  if (capped.length > 0) return capped[0] ?? null
  const known = choices.filter((choice) => choice.width && choice.height && shortSide(choice) > 0)
  if (known.length === 0) return choices[0] ?? null
  const minSide = Math.min(...known.map((choice) => shortSide(choice)))
  return known.find((choice) => shortSide(choice) === minSide) ?? choices[0] ?? null
}

function atlasImageUrl(path: string, atlas: KuaishouAtlas | undefined): string | null {
  if (/^https?:\/\//i.test(path)) return preferredImageUrl(path)

  const hosts = [...(atlas?.cdnList ?? []).map((item) => item.cdn), ...(atlas?.cdn ?? [])].filter(
    (host): host is string => typeof host === 'string' && host.length > 0
  )

  for (const host of hosts) {
    const source = `https://${host}${path.startsWith('/') ? '' : '/'}${path}`
    try {
      if (!isKuaishouMediaHost(new URL(source).hostname)) continue
    } catch {
      continue
    }
    const url = preferredImageUrl(source)
    if (url) return url
  }

  return null
}

export function toResolvedMedia(
  photo: KuaishouPhotoNode,
  fallbackId: string,
  maxHeight?: number
): ResolvedMedia {
  const caption = photo.caption?.trim() ?? ''
  const author = photo.userName?.trim() || undefined
  const title = caption || (author ? `${author}的快手作品` : `快手作品 ${fallbackId}`)
  const publishedAt = publishedAtFrom(photo.timestamp)
  const baseName = safeBaseName(title, `kuaishou_${fallbackId}`)
  const cover = pickCover(photo)
  const atlas = photo.ext_params?.atlas
  const seen = new Set<string>()
  const imagePaths = (atlas?.list ?? [])
    .filter((path) => typeof path === 'string' && path.trim().length > 0)
    .filter((path) => {
      if (seen.has(path)) return false
      seen.add(path)
      return true
    })
    .slice(0, 40)

  if (imagePaths.length > 0) {
    const items: MediaSource[] = []
    imagePaths.forEach((path, index) => {
      const source = atlasImageUrl(path, atlas)
      if (!source) return
      const size = atlas?.size?.[index]
      items.push({
        index,
        kind: 'image',
        label: dimensionLabel(size?.w, size?.h) ?? `图片 ${index + 1}`,
        fileNameBase: `${baseName}_${index + 1}`,
        source
      })
    })

    return {
      platform: 'kuaishou',
      kind: 'images',
      title,
      desc: caption || undefined,
      author,
      cover,
      publishedAt,
      items
    }
  }

  if (photo.photoType === 'SINGLE_PICTURE') {
    const source = cover
    if (source) {
      return {
        platform: 'kuaishou',
        kind: 'images',
        title,
        desc: caption || undefined,
        author,
        cover,
        publishedAt,
        items: [
          {
            index: 0,
            kind: 'image',
            label: dimensionLabel(photo.width, photo.height) ?? '图片 1',
            fileNameBase: baseName,
            source
          }
        ]
      }
    }
  }

  const videos = collectVideoChoices(photo)
  if (videos.length === 0) {
    return {
      platform: 'kuaishou',
      kind: 'video',
      title,
      desc: caption || undefined,
      author,
      cover,
      publishedAt,
      items: []
    }
  }

  const directAudio = firstAllowedMediaUrl(
    (photo.soundTrack?.audioUrls ?? []).map((entry) => entry.url)
  )

  const durationMs =
    typeof photo.duration === 'number' && photo.duration > 0
      ? photo.duration
      : typeof photo.ext_params?.video === 'number' && photo.ext_params.video > 0
        ? photo.ext_params.video
        : undefined

  let maxAvailable = 0
  for (const item of videos) {
    if (!item.width || !item.height) continue
    const side = shortSide(item)
    if (side > maxAvailable) maxAvailable = side
  }
  const qualityFallback = Boolean(maxHeight && maxAvailable > 0 && maxHeight > maxAvailable)

  const first = videos[0]!
  const items: MediaSource[] = videos.map((video, index) => ({
    index,
    kind: 'video',
    label: video.label,
    fileNameBase: baseName,
    source: video.url,
    ...(video.width !== undefined ? { width: video.width } : {}),
    ...(video.height !== undefined ? { height: video.height } : {}),
    ...(video.codec ? { codec: video.codec } : {}),
    ...(video.size !== undefined ? { size: video.size } : {})
  }))
  items.push({
    index: videos.length,
    kind: 'audio',
    label: directAudio ? DIRECT_AUDIO_LABEL : EXTRACTED_AUDIO_LABEL,
    fileNameBase: `${baseName}_音频`,
    source: directAudio ?? first.url,
    ...(directAudio ? { audioDirect: true } : {}),
    extractFromBase: baseName,
    extractVideoSource: first.url
  })

  return {
    platform: 'kuaishou',
    kind: 'video',
    title,
    desc: caption || undefined,
    author,
    cover,
    durationMs,
    publishedAt,
    qualityFallback,
    items
  }
}
