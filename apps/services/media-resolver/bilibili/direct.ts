import { mapLimit, probeDirectUrl, type DirectProbe } from '../src/direct.ts'
import type { MediaHost } from '../src/host.ts'
import type { ResolvedMedia } from '../src/platform.ts'
import { fetchProgressiveHtml5, type ProgressiveResult } from './api.ts'
import { isBilibiliImageHost, isBilibiliVideoHost } from './url.ts'

export const BILIBILI_DIRECT_NOTICE = 'B 站 1080P 及以上需要完整版软件合流下载'

export interface BilibiliDirectStream {
  url: string
  quality: number
  probe: DirectProbe
}

async function probeSegment(
  segment: ProgressiveResult,
  signal: AbortSignal,
  host: MediaHost
): Promise<DirectProbe | null> {
  const primary = segment.segments[0]
  if (!primary) return null
  const candidates = [primary.url, ...primary.backups]
  let fallback: DirectProbe | null = null
  for (const candidate of candidates) {
    const probe = await probeDirectUrl(
      candidate,
      {
        signal,
        headers: { 'user-agent': host.userAgent },
        allowHost: isBilibiliVideoHost
      },
      host
    )
    if (!probe.ok) continue
    if (probe.fetchable) return { ...probe, finalUrl: candidate }
    fallback ??= { ...probe, finalUrl: candidate }
  }
  return fallback
}

/**
 * html5 播放接口会在多个 CDN 节点间轮换，只有部分节点带 CORS。
 * 重试几次拿一个能 fetch 的地址；拿不到就返回第一个可打开的地址。
 */
export async function resolveBilibiliDirectStream(
  bvid: string,
  cid: number,
  maxHeight: number | undefined,
  signal: AbortSignal,
  host: MediaHost
): Promise<BilibiliDirectStream | null> {
  const qn = maxHeight && maxHeight <= 480 ? 32 : 64
  let navigable: BilibiliDirectStream | null = null

  for (let attempt = 0; attempt < 4; attempt += 1) {
    let progressive: ProgressiveResult
    try {
      progressive = await fetchProgressiveHtml5(bvid, cid, signal, host, qn)
    } catch (error) {
      if (signal.aborted) throw error
      continue
    }
    const probe = await probeSegment(progressive, signal, host)
    if (!probe) continue
    const stream: BilibiliDirectStream = {
      url: probe.finalUrl,
      quality: progressive.quality,
      probe
    }
    if (probe.fetchable) return stream
    navigable ??= stream
  }

  return navigable
}

export async function enrichBilibiliDirectImages(
  resolved: ResolvedMedia,
  signal: AbortSignal,
  host: MediaHost
): Promise<void> {
  const images = resolved.items.filter((item) => item.kind === 'image')
  const probes = await mapLimit(images, 4, (item) =>
    probeDirectUrl(
      item.source,
      {
        signal,
        headers: { 'user-agent': host.userAgent },
        allowHost: isBilibiliImageHost
      },
      host
    )
  )
  images.forEach((item, index) => {
    const probe = probes[index]
    if (!probe?.ok) return
    item.direct = {
      openUrl: item.source,
      ...(probe.fetchable ? { fetchUrl: probe.finalUrl } : {}),
      ...(probe.size ? { size: probe.size } : {})
    }
  })
}

/** 枚举渐进式可用档位（720p / 480p / 360p），每个档位挑一个可 fetch 或可打开的地址。 */
export async function resolveBilibiliDirectStreams(
  bvid: string,
  cid: number,
  signal: AbortSignal,
  host: MediaHost
): Promise<BilibiliDirectStream[]> {
  const results: BilibiliDirectStream[] = []
  const seenQualities = new Set<number>()
  for (const qn of [64, 32, 16]) {
    let navigable: BilibiliDirectStream | null = null
    for (let attempt = 0; attempt < 4; attempt += 1) {
      let progressive: ProgressiveResult
      try {
        progressive = await fetchProgressiveHtml5(bvid, cid, signal, host, qn)
      } catch (error) {
        if (signal.aborted) throw error
        continue
      }
      const probe = await probeSegment(progressive, signal, host)
      if (!probe) continue
      const quality = progressive.quality > 0 ? progressive.quality : qn
      const stream: BilibiliDirectStream = {
        url: probe.finalUrl,
        quality,
        probe
      }
      if (probe.fetchable) {
        navigable = stream
        break
      }
      navigable ??= stream
    }
    if (navigable && !seenQualities.has(navigable.quality)) {
      seenQualities.add(navigable.quality)
      results.push(navigable)
    }
  }
  const heights: Record<number, number> = {
    16: 360,
    32: 480,
    64: 720,
    74: 720,
    80: 1080,
    112: 1080,
    116: 1080,
    120: 2160
  }
  results.sort((left, right) => (heights[right.quality] ?? 0) - (heights[left.quality] ?? 0))
  return results
}
