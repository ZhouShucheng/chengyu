import { mapLimit, probeDirectUrl } from '../src/direct.ts'
import type { MediaHost } from '../src/host.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { isWeiboMediaHost } from './url.ts'

export function weiboProbeHeaders(host: MediaHost) {
  return {
    referer: 'https://weibo.com/',
    'user-agent': host.userAgent
  }
}

function nonZeroSize(size: number | undefined): number | undefined {
  return size && size > 0 ? size : undefined
}

/**
 * 微博媒体 CDN 校验 Referer，且不返回 `Access-Control-Allow-Origin: *`；
 * 计划模式下探测补精确大小与备用直达地址，浏览器直链模式由调用方标 reason。
 */
export async function enrichWeiboDirect(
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
        headers: weiboProbeHeaders(host),
        allowHost: isWeiboMediaHost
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
