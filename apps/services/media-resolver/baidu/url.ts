import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'

export const BAIDU_HOSTS = new Set([
  'mr.baidu.com',
  'ml.mbd.baidu.com',
  'mbd.baidu.com',
  'm.baidu.com',
  'baijiahao.baidu.com'
])

const SCHEME_RE = /https?:\/\/[^\s"'<>，。！？；：、（）()【】《》]+/gi
const TRAILING_RE = /[),.;!?，。！？；：、」』】》）]+$/

export function isBaiduHost(hostname: string) {
  return BAIDU_HOSTS.has(hostname.toLowerCase())
}

export function isBaiduMediaHost(hostname: string) {
  const host = hostname.toLowerCase()
  if (host.endsWith('.bdstatic.com') && host.length > '.bdstatic.com'.length) return true
  return /^(?:pics\d+|f\d+|gimg\d+)\.baidu\.com$/.test(host)
}

export function extractUrl(text: string): string | null {
  const source = text ?? ''
  for (const match of source.matchAll(SCHEME_RE)) {
    const candidate = match[0].replace(TRAILING_RE, '')
    try {
      const parsed = new URL(candidate)
      if (isBaiduHost(parsed.hostname)) return parsed.toString()
    } catch {
      // 不是合法 URL，继续尝试下一个候选
    }
  }
  return null
}

export function isShortLink(url: URL): boolean {
  const host = url.hostname.toLowerCase()
  if (host === 'mr.baidu.com' || host === 'ml.mbd.baidu.com' || host === 'm.baidu.com') {
    return true
  }
  return (
    (host === 'mbd.baidu.com' || host.endsWith('.mbd.baidu.com')) && url.pathname.startsWith('/r/')
  )
}

export async function expandShortLink(
  url: URL,
  signal: AbortSignal,
  host: MediaHost
): Promise<URL> {
  let current = url

  for (let hop = 0; hop < 6; hop += 1) {
    if (!isBaiduHost(current.hostname)) {
      throw new AppError('SHORTLINK_FAILED', '短链跳到了非百度域名')
    }
    if (!isShortLink(current)) return current

    let response
    try {
      response = await host.request(current.toString(), {
        method: 'GET',
        redirect: 'manual',
        headers: {
          'user-agent': host.userAgent,
          accept: 'text/html,application/xhtml+xml',
          'accept-language': 'zh-CN,zh;q=0.9'
        },
        signal
      })
    } catch (error) {
      if (signal.aborted) throw error
      throw new AppError('SHORTLINK_FAILED', '短链展开失败，请稍后重试')
    }
    const location = response.headers.get('location')
    await response.discard()
    if (!location) return current

    let next: URL
    try {
      next = new URL(location, current)
    } catch {
      throw new AppError('SHORTLINK_FAILED', '短链跳转地址不合法')
    }
    if (!isBaiduHost(next.hostname)) {
      throw new AppError('SHORTLINK_FAILED', '短链跳到了非百度域名')
    }
    current = next
  }

  throw new AppError('SHORTLINK_FAILED', '短链跳转次数过多')
}

export function normalizeMediaUrl(url: string) {
  return url.trim().replace(/^http:\/\//i, 'https://')
}

/**
 * 百家号 / 动态的原图地址带百度图片处理参数（水印、缩放等）。
 * 平台上原始对象不带这些参数，去掉 query 拿干净原图；只允许百度 CDN。
 */
export function cleanOriginalImageUrl(input: string | undefined | null): string | null {
  if (!input) return null
  let parsed: URL
  try {
    parsed = new URL(normalizeMediaUrl(input))
  } catch {
    return null
  }
  if (!isBaiduMediaHost(parsed.hostname)) return null
  if (parsed.hostname.endsWith('.bdstatic.com') && parsed.search) {
    return `${parsed.origin}${parsed.pathname}`
  }
  return parsed.toString()
}

export function safeBaseName(input: string, fallback: string) {
  const cleaned = (input ?? '')
    .replace(/[\\/:*?"<>|\r\n\t]+/g, ' ')
    .replace(/#+/g, '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 60)
  return cleaned || fallback
}
