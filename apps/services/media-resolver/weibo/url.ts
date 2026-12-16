import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'

export const WEIBO_HOSTS = new Set([
  'weibo.com',
  'www.weibo.com',
  'm.weibo.cn',
  'video.weibo.com',
  'h5.video.weibo.com',
  't.cn'
])

const SCHEME_RE = /https?:\/\/[^\s"'<>，。！？；：、（）()【】《》￥]+/gi
const TRAILING_RE = /[),.;!?，。！？；：、」』】》）]+$/
const OID_RE = /^\d+:\d+$/
const STATUS_ID_RE = /^[0-9A-Za-z]{5,32}$/

export type WeiboLink =
  | { kind: 'video'; oid: string; fallbackId: string }
  | { kind: 'status'; id: string; fallbackId: string }

export function isWeiboHost(hostname: string) {
  return WEIBO_HOSTS.has(hostname.toLowerCase())
}

export function isWeiboMediaHost(hostname: string) {
  const host = hostname.toLowerCase()
  if (host.endsWith('.sinaimg.cn') && host.length > '.sinaimg.cn'.length) return true
  if (host.endsWith('.weibocdn.com') && host.length > '.weibocdn.com'.length) return true
  return false
}

export function isShortLink(url: URL) {
  return url.hostname.toLowerCase() === 't.cn'
}

export function extractUrl(text: string): string | null {
  const source = text ?? ''
  for (const match of source.matchAll(SCHEME_RE)) {
    const candidate = match[0].replace(TRAILING_RE, '')
    try {
      const parsed = new URL(candidate)
      if (isWeiboHost(parsed.hostname)) return parsed.toString()
    } catch {
      // 不是合法 URL，继续尝试下一个候选
    }
  }
  return null
}

function normalizedLink(url: URL): URL {
  let current = url
  if (current.protocol === 'http:' && isWeiboHost(current.hostname)) {
    current = new URL(current.toString())
    current.protocol = 'https:'
  }
  return current
}

export async function expandShortLink(
  url: URL,
  signal: AbortSignal,
  host: MediaHost
): Promise<URL> {
  let current = normalizedLink(url)

  for (let hop = 0; hop < 6; hop += 1) {
    if (!isWeiboHost(current.hostname)) {
      throw new AppError('SHORTLINK_FAILED', '短链跳到了非微博域名')
    }
    if (!isShortLink(current)) return normalizedLink(current)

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
    if (!location) throw new AppError('SHORTLINK_FAILED', '短链展开失败，请稍后重试')

    let next: URL
    try {
      next = new URL(location, current)
    } catch {
      throw new AppError('SHORTLINK_FAILED', '短链跳转地址不合法')
    }
    if (!isWeiboHost(next.hostname)) {
      throw new AppError('SHORTLINK_FAILED', '短链跳到了非微博域名')
    }
    current = normalizedLink(next)
  }

  throw new AppError('SHORTLINK_FAILED', '短链跳转次数过多')
}

function safeDecode(value: string): string {
  try {
    return decodeURIComponent(value)
  } catch {
    return value
  }
}

function oidOf(value: string | null | undefined): string | null {
  if (!value) return null
  const cleaned = safeDecode(value.trim())
  return OID_RE.test(cleaned) ? cleaned : null
}

function statusIdOf(value: string | null | undefined): string | null {
  if (!value) return null
  const cleaned = safeDecode(value.trim())
  return STATUS_ID_RE.test(cleaned) ? cleaned : null
}

function videoLink(oid: string): WeiboLink {
  const fallbackId = oid.split(':')[1] || oid.replace(':', '_')
  return { kind: 'video', oid, fallbackId }
}

function statusLink(id: string): WeiboLink {
  return { kind: 'status', id, fallbackId: id }
}

export function parseWeiboLink(url: URL): WeiboLink | null {
  const host = url.hostname.toLowerCase()
  const segments = url.pathname
    .split('/')
    .filter(Boolean)
    .map((part) => safeDecode(part))

  if (host === 'video.weibo.com') {
    const oid =
      oidOf(url.searchParams.get('fid')) ?? (segments[0] === 'show' ? oidOf(segments[1]) : null)
    return oid ? videoLink(oid) : null
  }

  if (host === 'h5.video.weibo.com') {
    let oid: string | null = null
    if (segments[0] === 'show') oid = oidOf(segments[1])
    else if (segments[0] === 'tv' && segments[1] === 'show') oid = oidOf(segments[2])
    oid ??= oidOf(url.searchParams.get('fid')) ?? oidOf(url.searchParams.get('object_id'))
    return oid ? videoLink(oid) : null
  }

  if (host === 'weibo.com' || host === 'www.weibo.com') {
    if (segments[0] === 'tv' && segments[1] === 'show') {
      const oid = oidOf(segments[2])
      if (oid) return videoLink(oid)
    }
    if (segments[0] === 'detail') {
      const id = statusIdOf(segments[1])
      if (id) return statusLink(id)
    }
    if (segments[0] === 'status') {
      const id = statusIdOf(segments[1])
      if (id) return statusLink(id)
    }
    const layerId = url.searchParams.get('layerid') ?? url.searchParams.get('mid') ?? null
    if ((segments.length <= 1 || segments[0] === 'u') && layerId) {
      const id = statusIdOf(layerId)
      if (id) return statusLink(id)
    }
    if (segments.length >= 2 && /^\d+$/.test(segments[0] ?? '')) {
      const id = statusIdOf(segments[1])
      if (id) return statusLink(id)
    }
    return null
  }

  if (host === 'm.weibo.cn') {
    if (segments[0] === 'status' || segments[0] === 'detail') {
      const id = statusIdOf(segments[1])
      if (id) return statusLink(id)
    }
    if (segments[0] === 'statuses' && segments[1] === 'show') {
      const id = statusIdOf(url.searchParams.get('id'))
      if (id) return statusLink(id)
    }
    if (segments[0] === 's' && segments[1] === 'video' && segments[2] === 'index') {
      const oid = oidOf(url.searchParams.get('object_id')) ?? oidOf(url.searchParams.get('fid'))
      if (oid) return videoLink(oid)
    }
    return null
  }

  return null
}

/** 校验媒体地址并补全协议；保留原始查询串和签名，不重新编码。 */
export function toWeiboMediaUrl(input: string | undefined | null): string | null {
  if (!input) return null
  let raw = input.trim()
  if (!raw) return null
  if (raw.startsWith('//')) raw = `https:${raw}`
  else if (/^http:\/\//i.test(raw)) raw = raw.replace(/^http:\/\//i, 'https://')
  try {
    const parsed = new URL(raw)
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') return null
    if (!isWeiboMediaHost(parsed.hostname)) return null
    return raw
  } catch {
    return null
  }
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
