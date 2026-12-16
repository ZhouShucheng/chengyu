import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'
import type { ResolvedMedia, ResolveOptions } from '../src/platform.ts'
import { fetchWeiboStatus, fetchWeiboVideoInfo } from './api.ts'
import { enrichWeiboDirect } from './direct.ts'
import { resolveWeiboStatus, resolveWeiboVideoInfo } from './share.ts'
import { expandShortLink, extractUrl, isShortLink, parseWeiboLink } from './url.ts'

export async function resolveWeibo(
  input: string,
  signal: AbortSignal,
  options: ResolveOptions,
  host: MediaHost
): Promise<ResolvedMedia> {
  const extracted = extractUrl(input)
  if (!extracted) throw new AppError('INVALID_URL', '没有找到微博链接', 400)

  let target = new URL(extracted)
  if (isShortLink(target)) {
    target = await expandShortLink(target, signal, host)
  }
  const link = parseWeiboLink(target)
  if (!link) throw new AppError('INVALID_URL', '链接不是微博视频或图文页面', 400)

  const resolved =
    link.kind === 'video'
      ? resolveWeiboVideoInfo(await fetchWeiboVideoInfo(link.oid, signal, host), link.fallbackId, {
          maxHeight: options.maxHeight
        })
      : resolveWeiboStatus(await fetchWeiboStatus(link.id, signal, host), link.fallbackId, {
          maxHeight: options.maxHeight
        })

  if (options.direct || options.plan) {
    await enrichWeiboDirect(resolved, signal, host)
    if (options.direct) {
      for (const item of resolved.items) {
        if (item.kind === 'audio' && item.extractFromBase) {
          item.direct = { reason: 'AUDIO_REQUIRES_FFMPEG' }
        } else if (item.kind === 'video' || item.kind === 'image') {
          item.direct ??= { openUrl: item.source }
          if (!item.direct.fetchUrl) item.direct.reason = 'REFERER_REQUIRED'
        }
      }
    }
  }

  return resolved
}
