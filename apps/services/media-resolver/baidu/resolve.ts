import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'
import type { ResolvedMedia, ResolveOptions } from '../src/platform.ts'
import { enrichBaiduDirect } from './direct.ts'
import { readBaiduData, toResolvedMedia } from './share.ts'
import { expandShortLink, extractUrl, isBaiduHost, isShortLink } from './url.ts'

function pageHeaders(host: MediaHost) {
  return {
    'user-agent': host.userAgent,
    accept: 'text/html,application/xhtml+xml',
    'accept-language': 'zh-CN,zh;q=0.9'
  }
}

function fallbackIdOf(url: URL): string {
  const nid = url.searchParams.get('nid')
  if (nid) return nid
  const context = url.searchParams.get('context')
  if (context) {
    try {
      const parsed = JSON.parse(context) as { nid?: unknown }
      if (typeof parsed.nid === 'string' && parsed.nid) return parsed.nid
    } catch {
      // 忽略非法 context
    }
  }
  const articleId = url.searchParams.get('id')
  if (url.hostname === 'baijiahao.baidu.com' && articleId) return `news_${articleId}`
  return 'baidu'
}

export async function resolveBaidu(
  input: string,
  signal: AbortSignal,
  options: ResolveOptions,
  host: MediaHost
): Promise<ResolvedMedia> {
  const extracted = extractUrl(input)
  if (!extracted) throw new AppError('INVALID_URL', '没有找到百度链接', 400)

  let target = new URL(extracted)
  if (isShortLink(target)) {
    target = await expandShortLink(target, signal, host)
  }
  if (!isBaiduHost(target.hostname)) {
    throw new AppError('INVALID_URL', '链接不是百度分享页面', 400)
  }

  let response
  try {
    response = await host.request(target.toString(), {
      method: 'GET',
      headers: pageHeaders(host),
      signal
    })
  } catch (error) {
    if (signal.aborted) throw error
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  if (!response.ok) {
    await response.discard()
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  const html = await response.text()
  const data = readBaiduData(html)
  if (!data) {
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }

  const resolved = toResolvedMedia(data, fallbackIdOf(target), {
    maxHeight: options.maxHeight,
    direct: options.direct === true
  })

  if (options.direct || options.plan) {
    await enrichBaiduDirect(resolved, signal, host)
    if (options.direct) {
      for (const item of resolved.items) {
        if (item.kind === 'audio' && item.extractFromBase && !item.direct) {
          item.direct = { reason: 'AUDIO_REQUIRES_FFMPEG' }
        }
      }
    }
  }

  return resolved
}
