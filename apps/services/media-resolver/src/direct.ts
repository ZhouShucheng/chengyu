import type { FileNameTemplates } from './filename.ts'
import type { HostResponseHeaders, MediaHost } from './host.ts'
import { nameMediaAssets } from './naming.ts'
import type { DirectReason, LiveInfo, MediaKind, MediaSource, ResolvedMedia } from './platform.ts'

export interface PublicDirectItem {
  index: number
  kind: MediaKind
  label: string
  fileName: string
  size?: number
  width?: number
  height?: number
  codec?: string
  bitrate?: number
  /** 新标签打开 / 播放器地址 */
  url?: string
  /** 允许跨域 fetch 的地址，可保存为文件 */
  fetchUrl?: string
  reason?: DirectReason
}

export interface PublicDirectResult {
  platform: string
  kind: 'video' | 'images' | 'live'
  title: string
  desc?: string
  author?: string
  cover?: string
  durationMs?: number
  publishedAt?: number
  live?: LiveInfo
  qualityFallback?: boolean
  archiveBase?: string | null
  notices: string[]
  items: PublicDirectItem[]
}

export interface DirectProbe {
  ok: boolean
  fetchable: boolean
  finalUrl: string
  size?: number
  contentType?: string
}

interface ProbeOptions {
  signal: AbortSignal
  headers?: Record<string, string>
  allowHost?: (hostname: string) => boolean
  maxHops?: number
}

/** 从 Range 响应里取出文件总大小 */
export function parseTotalSize(headers: HostResponseHeaders): number | undefined {
  const range = headers.get('content-range')
  const match = range ? /\/(\d+)\s*$/.exec(range) : null
  if (match) return Number(match[1])
  const length = headers.get('content-length')
  if (length && /^\d+$/.test(length)) return Number(length)
  return undefined
}

/**
 * 服务端只发一个 1 字节请求，确认直链可用、大小和浏览器能否跨域读取。
 * 不跟随任意域名：传入 allowHost 时逐跳校验。
 */
export async function probeDirectUrl(
  start: string,
  options: ProbeOptions,
  host: MediaHost
): Promise<DirectProbe> {
  let current = start
  const maxHops = options.maxHops ?? 5

  for (let hop = 0; hop < maxHops; hop += 1) {
    let url: URL
    try {
      url = new URL(current)
    } catch {
      return { ok: false, fetchable: false, finalUrl: current }
    }
    if (options.allowHost && !options.allowHost(url.hostname)) {
      return { ok: false, fetchable: false, finalUrl: current }
    }

    let response
    try {
      response = await host.request(url.toString(), {
        method: 'GET',
        redirect: 'manual',
        signal: options.signal,
        timeoutMs: host.directTimeoutMs,
        headers: {
          accept: '*/*',
          ...options.headers,
          origin: host.directProbeOrigin,
          range: 'bytes=0-0'
        }
      })
    } catch {
      return { ok: false, fetchable: false, finalUrl: current }
    }

    const location = response.headers.get('location')
    if (response.status >= 300 && response.status < 400 && location) {
      await response.discard()
      let next: URL
      try {
        next = new URL(location, url)
      } catch {
        return { ok: false, fetchable: false, finalUrl: current }
      }
      if (options.allowHost && !options.allowHost(next.hostname)) {
        return { ok: false, fetchable: false, finalUrl: current }
      }
      current = next.toString()
      continue
    }

    const size = parseTotalSize(response.headers)
    const fetchable = response.headers.get('access-control-allow-origin') === '*'
    const contentType = response.headers.get('content-type') ?? undefined
    await response.discard()
    return { ok: response.ok, fetchable, finalUrl: current, size, contentType }
  }

  return { ok: false, fetchable: false, finalUrl: current }
}

/** 并发受限的 map，避免一次探测几十张图片把手机拖慢 */
export async function mapLimit<T, R>(
  items: readonly T[],
  limit: number,
  fn: (item: T, index: number) => Promise<R>
): Promise<R[]> {
  const results = new Array<R>(items.length)
  let cursor = 0
  const workers = Array.from({ length: Math.min(Math.max(1, limit), items.length) }, async () => {
    while (cursor < items.length) {
      const index = cursor
      cursor += 1
      results[index] = await fn(items[index], index)
    }
  })
  await Promise.all(workers)
  return results
}

function openUrlOf(media: MediaSource): string | undefined {
  if (media.direct?.openUrl) return media.direct.openUrl
  if (media.kind === 'image' && /^https?:\/\//i.test(media.source)) return media.source
  return undefined
}

function fetchUrlOf(media: MediaSource): string | undefined {
  return media.direct?.fetchUrl
}

function reasonOf(media: MediaSource): DirectReason | undefined {
  return media.direct?.reason
}

export function toPublicDirectResult(
  resolved: ResolvedMedia,
  templates: FileNameTemplates
): PublicDirectResult {
  const named = nameMediaAssets(resolved, templates)
  const items = resolved.items.map((media) => {
    const fileName = named.names.get(media.index) ?? `${media.fileNameBase}.bin`
    const codec =
      media.codec ??
      (media.kind === 'audio' && media.label.toUpperCase().includes('AAC') ? 'aac' : undefined)
    const item: PublicDirectItem = {
      index: media.index,
      kind: media.kind,
      label: media.label,
      fileName,
      ...(media.direct?.size ? { size: media.direct.size } : {}),
      ...(media.width && media.width > 0 ? { width: media.width } : {}),
      ...(media.height && media.height > 0 ? { height: media.height } : {}),
      ...(codec ? { codec } : {}),
      ...(media.bitrate && media.bitrate > 0 ? { bitrate: media.bitrate } : {}),
      ...(openUrlOf(media) ? { url: openUrlOf(media) } : {}),
      ...(fetchUrlOf(media) ? { fetchUrl: fetchUrlOf(media) } : {}),
      ...(reasonOf(media) ? { reason: reasonOf(media) } : {})
    }
    return item
  })

  return {
    platform: resolved.platform,
    kind: resolved.kind,
    title: resolved.title,
    ...(resolved.desc ? { desc: resolved.desc } : {}),
    ...(resolved.author ? { author: resolved.author } : {}),
    ...(resolved.cover ? { cover: resolved.cover } : {}),
    ...(resolved.durationMs ? { durationMs: resolved.durationMs } : {}),
    ...(resolved.publishedAt ? { publishedAt: resolved.publishedAt } : {}),
    ...(resolved.live ? { live: resolved.live } : {}),
    ...(resolved.qualityFallback ? { qualityFallback: true } : {}),
    archiveBase: named.archiveBase,
    notices: resolved.directNotices ?? [],
    items
  }
}
