import { mapLimit, probeDirectUrl } from '../src/direct.ts'
import type { MediaHost } from '../src/host.ts'
import type { MediaSource, ResolvedMedia } from '../src/platform.ts'
import { VIDEO_RATIOS, ratioUrl } from './format.ts'
import { isDouyinMediaHost } from './url.ts'

const RATIO_HEIGHTS: Record<string, number> = {
  '1080p': 1080,
  '720p': 720,
  '540p': 540
}

const HTTP_RE = /^https?:\/\//i

function videoVariant(
  original: MediaSource,
  index: number,
  ratio: string,
  direct: NonNullable<MediaSource['direct']>
): MediaSource {
  return {
    index,
    kind: 'video',
    label: ratio,
    fileNameBase: original.fileNameBase,
    source: original.source,
    direct,
    ...(original.maxHeight !== undefined ? { maxHeight: original.maxHeight } : {})
  }
}

/**
 * 抖音播放地址必须先由服务端跟到最终 CDN：
 * 播放接口的 302 没有 CORS，浏览器无法直接 fetch；最终 CDN 带 ACAO *，
 * 但它拒绝任何 Referer，前端要用 referrerPolicy: 'no-referrer'。
 *
 * 同时探测 1080p / 720p / 540p 三个档位，把全部可用档位作为结果卡的画质选项。
 */
export async function enrichDouyinDirect(
  resolved: ResolvedMedia,
  maxHeight: number | undefined,
  signal: AbortSignal,
  host: MediaHost
): Promise<void> {
  const originalVideo = resolved.items.find((item) => item.kind === 'video')
  const originalAudios = resolved.items.filter((item) => item.kind === 'audio')
  if (originalVideo && !HTTP_RE.test(originalVideo.source)) {
    const probes = await mapLimit(VIDEO_RATIOS, 3, (ratio) =>
      probeDirectUrl(
        ratioUrl(originalVideo.source, ratio),
        {
          signal,
          headers: { 'user-agent': host.userAgent },
          allowHost: isDouyinMediaHost
        },
        host
      )
    )

    const videos: MediaSource[] = []
    let highestVerifiedHeight = 0
    VIDEO_RATIOS.forEach((ratio, index) => {
      const playUrl = ratioUrl(originalVideo.source, ratio)
      const probe = probes[index]!
      const verified = probe.ok && Boolean(probe.contentType?.startsWith('video/'))
      const redirected = probe.finalUrl !== playUrl
      if (verified) {
        highestVerifiedHeight = Math.max(highestVerifiedHeight, RATIO_HEIGHTS[ratio] ?? 0)
      }
      videos.push(
        videoVariant(originalVideo, index, ratio, {
          openUrl: playUrl,
          ...(verified
            ? probe.fetchable
              ? { fetchUrl: probe.finalUrl }
              : {}
            : redirected
              ? { fetchUrl: probe.finalUrl }
              : {}),
          ...(verified && probe.size && probe.size > 0 ? { size: probe.size } : {})
        })
      )
    })

    if (highestVerifiedHeight > 0 && maxHeight && highestVerifiedHeight < maxHeight) {
      resolved.qualityFallback = true
    }

    const rebuilt: MediaSource[] = [...videos]
    originalAudios.forEach((audio, offset) => {
      rebuilt.push({
        ...audio,
        index: videos.length + offset
      })
    })
    resolved.items = rebuilt
  }

  const images = resolved.items.filter((item) => item.kind === 'image')
  const probes = await mapLimit(images, 4, (item) =>
    probeDirectUrl(
      item.source,
      {
        signal,
        headers: { 'user-agent': host.userAgent },
        allowHost: isDouyinMediaHost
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

  for (const audio of resolved.items) {
    if (audio.kind === 'audio' && !audio.direct) {
      audio.direct = { reason: 'AUDIO_REQUIRES_FFMPEG' }
    }
  }
}
