import { mapLimit, probeDirectUrl } from '../src/direct.ts'
import type { MediaHost } from '../src/host.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { isBaiduMediaHost } from './url.ts'

function nonZeroSize(size: number | undefined): number | undefined {
  return size && size > 0 ? size : undefined
}

/** 视频 / 图片都开放匿名直链且带 CORS；探测确认可用并补齐精确大小。 */
export async function enrichBaiduDirect(
  resolved: ResolvedMedia,
  signal: AbortSignal,
  host: MediaHost
): Promise<void> {
  const media = resolved.items.filter(
    (item) => (item.kind === 'video' || item.kind === 'image') && item.source
  )
  const probes = await mapLimit(media, 3, (item: MediaSource) =>
    probeDirectUrl(
      item.source,
      {
        signal,
        headers: { 'user-agent': host.userAgent },
        allowHost: isBaiduMediaHost
      },
      host
    )
  )

  media.forEach((item, index) => {
    const probe = probes[index]
    if (!probe?.ok) return
    item.direct = {
      openUrl: item.source,
      ...(probe.fetchable ? { fetchUrl: probe.finalUrl } : {}),
      ...(nonZeroSize(probe.size) ? { size: nonZeroSize(probe.size) } : {})
    }
  })
}
