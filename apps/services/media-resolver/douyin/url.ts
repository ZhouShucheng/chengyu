import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'

export const DOUYIN_HOSTS = new Set([
  'douyin.com',
  'www.douyin.com',
  'm.douyin.com',
  'v.douyin.com',
  'iesdouyin.com',
  'www.iesdouyin.com',
  'so.douyin.com'
])

const SCHEME_RE = /https?:\/\/[^\s"'<>，。！？；：、（）()【】《》]+/gi
const BARE_RE =
  /(?<![a-z0-9.-])((?:[a-z0-9-]+\.)*(?:douyin\.com|iesdouyin\.com)(?::\d+)?\/[^\s"'<>，。！？；：、（）()【】《》]*)/i
const TRAILING_RE = /[),.;!?，。！？；：、」』】》）]+$/

export type AwemeKind = 'video' | 'note' | 'slides' | 'unknown'

export interface AwemeTarget {
  kind: AwemeKind
  id: string
}

export function isDouyinHost(hostname: string) {
  return DOUYIN_HOSTS.has(hostname.toLowerCase())
}

const MEDIA_SUFFIXES = [
  '.douyinpic.com',
  '.douyinstatic.com',
  '.douyinvod.com',
  '.amemv.com',
  '.snssdk.com',
  '.ixigua.com',
  '.bytecdn.cn',
  '.bdcgslb.com',
  '.zjcdn.com'
]

export function isDouyinMediaHost(hostname: string) {
  const host = hostname.toLowerCase()
  return MEDIA_SUFFIXES.some((suffix) => host.endsWith(suffix) && host.length > suffix.length)
}

export function extractUrl(text: string): string | null {
  const source = text ?? ''

  for (const match of source.matchAll(SCHEME_RE)) {
    const candidate = match[0].replace(TRAILING_RE, '')
    try {
      const parsed = new URL(candidate)
      if (isDouyinHost(parsed.hostname)) return parsed.toString()
    } catch {
      // 不是合法 URL，继续尝试下一个候选
    }
  }

  const bare = BARE_RE.exec(source)
  if (bare?.[1]) {
    try {
      const parsed = new URL(`https://${bare[1].replace(TRAILING_RE, '')}`)
      if (isDouyinHost(parsed.hostname)) return parsed.toString()
    } catch {
      return null
    }
  }

  return null
}

const KIND_SEGMENTS: Record<string, AwemeKind> = {
  video: 'video',
  shipin: 'video',
  lvdetail: 'video',
  vsdetail: 'video',
  note: 'note',
  slides: 'slides'
}

export function parseAwemeTarget(url: URL): AwemeTarget | null {
  const segments = url.pathname.split('/').filter(Boolean).map(decodeURIComponent)
  for (let index = 0; index < segments.length - 1; index += 1) {
    const kind = KIND_SEGMENTS[segments[index]?.toLowerCase() ?? '']
    const id = segments[index + 1] ?? ''
    if (kind && /^\d{6,}$/.test(id)) return { kind, id }
  }

  for (const key of ['aweme_id', 'modal_id', 'vid']) {
    const value = url.searchParams.get(key) ?? ''
    if (/^\d{6,}$/.test(value)) return { kind: 'unknown', id: value }
  }

  return null
}

export async function expandShortLink(
  url: URL,
  signal: AbortSignal,
  host: MediaHost
): Promise<URL> {
  let current = url
  for (let hop = 0; hop < 6; hop += 1) {
    if (current.hostname.toLowerCase() !== 'v.douyin.com') return current

    const response = await host.request(current.toString(), {
      redirect: 'manual',
      headers: { 'user-agent': host.userAgent, accept: 'text/html,*/*' },
      signal
    })
    await response.discard()

    const location = response.headers.get('location')
    if (!location) throw new AppError('SHORTLINK_FAILED', '短链没有返回跳转地址')

    let next: URL
    try {
      next = new URL(location, current)
    } catch {
      throw new AppError('SHORTLINK_FAILED', '短链跳转地址不合法')
    }
    if (!isDouyinHost(next.hostname)) {
      throw new AppError('SHORTLINK_FAILED', '短链跳转到了非抖音域名')
    }
    current = next
  }
  throw new AppError('SHORTLINK_FAILED', '短链跳转次数过多')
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
