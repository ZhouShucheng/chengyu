import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'
import type { BilibiliTarget } from './url.ts'

const API = 'https://api.bilibili.com'
const BUVID_TTL_MS = 6 * 60 * 60 * 1000
const BUVID_KEY = 'buvid'

/**
 * 浏览器访问 B 站接口时都会带 buvid3 / buvid4；机房 IP 缺少这两个指纹时
 * 容易被风控返回 412。这里用官方 finger/spi 接口取匿名指纹并缓存。
 */
function browserHeaders(host: MediaHost): Record<string, string> {
  return {
    'user-agent': host.bilibiliUserAgent,
    accept: 'application/json, text/plain, */*',
    'accept-language': 'zh-CN,zh;q=0.9,en;q=0.8',
    'sec-ch-ua': '"Chromium";v="131", "Not_A Brand";v="24"',
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Windows"',
    'sec-fetch-dest': 'empty',
    'sec-fetch-mode': 'cors',
    'sec-fetch-site': 'same-site',
    referer: 'https://www.bilibili.com/',
    origin: 'https://www.bilibili.com'
  }
}

interface ApiEnvelope<T> {
  code?: number
  message?: string
  data?: T
}

interface BuvidState {
  value: string
  expiresAt: number
}

let buvidLoading: Promise<string | null> | null = null

async function requestBuvidFromSpi(host: MediaHost): Promise<string | null> {
  try {
    const response = await host.request(`${API}/x/frontend/finger/spi`, {
      headers: browserHeaders(host),
      timeoutMs: 8_000
    })
    if (!response.ok) {
      await response.discard()
      return null
    }
    const payload = (await response.json()) as { data?: { b_3?: string; b_4?: string } }
    const buvid3 = payload.data?.b_3
    if (!buvid3) return null
    const parts = [`buvid3=${buvid3}`]
    if (payload.data?.b_4) parts.push(`buvid4=${payload.data.b_4}`)
    parts.push(`b_nut=${Math.floor(host.now() / 1000)}`)
    return parts.join('; ')
  } catch {
    return null
  }
}

async function requestBuvidFromHomepage(host: MediaHost): Promise<string | null> {
  try {
    const response = await host.request('https://www.bilibili.com/', {
      headers: {
        ...browserHeaders(host),
        'sec-fetch-site': 'none',
        'sec-fetch-mode': 'navigate'
      },
      timeoutMs: 8_000
    })
    await response.discard()
    const cookies = response.headers
      .getSetCookie()
      .map((entry) => entry.split(';')[0]?.trim())
      .filter((entry): entry is string => Boolean(entry))
    return cookies.length > 0 ? cookies.join('; ') : null
  } catch {
    return null
  }
}

async function loadBuvid(host: MediaHost): Promise<string | null> {
  const value = (await requestBuvidFromSpi(host)) ?? (await requestBuvidFromHomepage(host))
  if (value) host.state.set<BuvidState>(BUVID_KEY, { value, expiresAt: host.now() + BUVID_TTL_MS })
  return value
}

async function getBuvid(host: MediaHost): Promise<string | null> {
  const cached = host.state.get<BuvidState>(BUVID_KEY)
  if (cached && cached.expiresAt > host.now()) return cached.value
  buvidLoading ??= loadBuvid(host).finally(() => {
    buvidLoading = null
  })
  return buvidLoading
}

export function resetBuvidCache(host: MediaHost) {
  host.state.set(BUVID_KEY, null)
}

function buildCookie(userCookie: string | undefined, buvid: string | null): string | undefined {
  // B 站的 SESSDATA 与浏览器自己的 buvid3 绑定；混入匿名指纹反而会让会话失效，
  // 所以带登录态的用户 Cookie 原样发送，只有匿名请求才补 buvid。
  if (userCookie && /sessdata=/i.test(userCookie)) return userCookie.trim()
  const merged = [userCookie?.trim(), buvid].filter((entry): entry is string => Boolean(entry))
  return merged.length > 0 ? merged.join('; ') : undefined
}

async function sendRequest(
  path: string,
  signal: AbortSignal,
  options: { cookie?: string; referer?: string; origin?: string },
  host: MediaHost
) {
  const hasSession = Boolean(options.cookie && /sessdata=/i.test(options.cookie))
  const cookie = buildCookie(options.cookie, hasSession ? null : await getBuvid(host))
  try {
    return await host.request(`${API}${path}`, {
      headers: {
        ...browserHeaders(host),
        ...(options.referer ? { referer: options.referer } : {}),
        ...(options.origin ? { origin: options.origin } : {}),
        ...(cookie ? { cookie } : {})
      },
      signal
    })
  } catch (error) {
    if (signal.aborted) throw error
    throw new AppError('RESOLVE_FAILED', 'B 站接口请求失败', 502)
  }
}

async function getJson<T>(
  path: string,
  signal: AbortSignal,
  options: { cookie?: string; referer?: string; origin?: string },
  host: MediaHost
): Promise<T> {
  let response = await sendRequest(path, signal, options, host)
  if (response.status === 412) {
    await response.discard()
    resetBuvidCache(host)
    response = await sendRequest(path, signal, options, host)
  }

  if (!response.ok) {
    await response.discard()
    throw new AppError('RESOLVE_FAILED', `B 站接口返回 ${response.status}`, 502)
  }

  let payload: ApiEnvelope<T>
  try {
    payload = (await response.json()) as ApiEnvelope<T>
  } catch {
    throw new AppError('RESOLVE_FAILED', 'B 站接口返回内容不合法', 502)
  }

  if (payload.code !== 0) {
    throw mapApiError(payload.code ?? -1, payload.message)
  }
  if (payload.data === undefined) {
    throw new AppError('RESOLVE_FAILED', 'B 站接口没有返回数据', 502)
  }
  return payload.data
}

function mapApiError(code: number, message?: string): AppError {
  if (code === -101) return new AppError('RESOLVE_FAILED', 'B 站 Cookie 已失效', 422)
  if (code === -403 || code === -10403) {
    return new AppError('RESOLVE_FAILED', '平台限制，当前内容无法解析', 422)
  }
  if (code === -404) return new AppError('RESOLVE_FAILED', '作品不存在或已删除', 422)
  if (code === -412) return new AppError('RESOLVE_FAILED', 'B 站风控校验失败，请稍后重试', 422)
  return new AppError('RESOLVE_FAILED', message || 'B 站解析失败', 422)
}

export interface BilibiliViewPage {
  cid: number
  page?: number
  part?: string
  duration?: number
  dimension?: { width?: number; height?: number }
}

export interface BilibiliView {
  bvid: string
  aid: number
  title: string
  desc?: string
  pic: string
  duration: number
  pubdate?: number
  owner?: { name?: string }
  pages?: BilibiliViewPage[]
  dimension?: { width?: number; height?: number }
}

export async function fetchView(
  target: Extract<BilibiliTarget, { kind: 'video' }>,
  signal: AbortSignal,
  cookie: string | undefined,
  host: MediaHost
): Promise<BilibiliView> {
  const query = target.bvid
    ? `bvid=${encodeURIComponent(target.bvid)}`
    : `aid=${encodeURIComponent(String(target.aid))}`
  return getJson<BilibiliView>(`/x/web-interface/view?${query}`, signal, { cookie }, host)
}

export interface ProgressiveSegment {
  url: string
  backups: string[]
  size?: number
}

export interface ProgressiveResult {
  quality: number
  segments: ProgressiveSegment[]
}

interface PlayUrlDurl {
  url?: string
  backup_url?: string[]
  size?: number
}

export async function fetchProgressive(
  bvid: string,
  cid: number,
  signal: AbortSignal,
  host: MediaHost,
  qn = 64
): Promise<ProgressiveResult> {
  const data = await getJson<{ quality?: number; durl?: PlayUrlDurl[] }>(
    `/x/player/playurl?bvid=${encodeURIComponent(bvid)}&cid=${cid}&qn=${qn}&fnval=1&fourk=1`,
    signal,
    {},
    host
  )
  return toProgressiveResult(data)
}

/**
 * B 站移动网页播放接口。返回的 CDN 地址不校验 Referer，部分节点还带 CORS，
 * 适合浏览器直接打开或 fetch；普通 fnval=1 地址只能带桌面 UA + B 站 Referer 下载。
 */
export async function fetchProgressiveHtml5(
  bvid: string,
  cid: number,
  signal: AbortSignal,
  host: MediaHost,
  qn = 64
): Promise<ProgressiveResult> {
  const data = await getJson<{ quality?: number; durl?: PlayUrlDurl[] }>(
    `/x/player/playurl?bvid=${encodeURIComponent(bvid)}&cid=${cid}&qn=${qn}&fnval=1&fourk=1&platform=html5&high_quality=1&_=${host.now()}`,
    signal,
    {},
    host
  )
  return toProgressiveResult(data)
}

function toProgressiveResult(data: { quality?: number; durl?: PlayUrlDurl[] }): ProgressiveResult {
  const segments: ProgressiveSegment[] = []
  for (const entry of data.durl ?? []) {
    if (!entry.url) continue
    segments.push({
      url: entry.url,
      backups: (entry.backup_url ?? []).filter((url) => typeof url === 'string' && Boolean(url)),
      ...(typeof entry.size === 'number' && entry.size > 0 ? { size: entry.size } : {})
    })
  }
  if (segments.length === 0) {
    throw new AppError('NO_MEDIA', '没有找到可下载的视频流', 422)
  }
  return { quality: data.quality ?? 0, segments }
}

interface RawDashStream {
  id?: number
  base_url?: string
  baseUrl?: string
  backup_url?: string[]
  bandwidth?: number
  width?: number
  height?: number
  codecid?: number
  codecs?: string
  mimeType?: string
  mime_type?: string
}

export interface DashStream {
  id: number
  baseUrl: string
  backupUrls: string[]
  bandwidth: number
  width: number
  height: number
  codecid: number
  codecs?: string
  mimeType?: string
}

export interface DashResult {
  video: DashStream[]
  audio: DashStream[]
  /** 播放接口返回的时长（毫秒），配合 bandwidth 估算流文件大小 */
  timelengthMs?: number
}

function toDashStream(stream: RawDashStream): DashStream | null {
  const baseUrl = stream.base_url ?? stream.baseUrl
  if (!baseUrl) return null
  return {
    id: stream.id ?? 0,
    baseUrl,
    backupUrls: (stream.backup_url ?? []).filter((url) => typeof url === 'string' && Boolean(url)),
    bandwidth: stream.bandwidth ?? 0,
    width: stream.width ?? 0,
    height: stream.height ?? 0,
    codecid: stream.codecid ?? 0,
    ...(stream.codecs ? { codecs: stream.codecs } : {}),
    ...(stream.mimeType || stream.mime_type
      ? { mimeType: stream.mimeType ?? stream.mime_type }
      : {})
  }
}

export async function fetchDash(
  bvid: string,
  cid: number,
  signal: AbortSignal,
  host: MediaHost,
  cookie?: string,
  qn = 116
): Promise<DashResult> {
  const data = await getJson<{
    timelength?: number
    dash?: {
      video?: RawDashStream[]
      audio?: RawDashStream[]
      dolby?: { audio?: RawDashStream[] }
      flac?: { audio?: RawDashStream[] }
    }
  }>(
    `/x/player/playurl?bvid=${encodeURIComponent(bvid)}&cid=${cid}&qn=${qn}&fnval=16&fourk=1`,
    signal,
    { cookie },
    host
  )

  const video = (data.dash?.video ?? [])
    .map(toDashStream)
    .filter((stream): stream is DashStream => stream !== null && stream.width > 0)
  const audio = [
    ...(data.dash?.audio ?? []),
    ...(data.dash?.dolby?.audio ?? []),
    ...(data.dash?.flac?.audio ?? [])
  ]
    .map(toDashStream)
    .filter((stream): stream is DashStream => stream !== null)

  return {
    video,
    audio,
    ...(typeof data.timelength === 'number' ? { timelengthMs: data.timelength } : {})
  }
}

export interface DynamicImage {
  url?: string
  src?: string
  width?: number
  height?: number
}

export interface DynamicMajor {
  type?: string
  draw?: { items?: DynamicImage[] }
  opus?: { pics?: DynamicImage[] }
  archive?: { bvid?: string; title?: string }
  article?: { title?: string }
}

export interface DynamicItem {
  id_str?: string
  type?: string
  modules?: {
    module_author?: { name?: string; pub_ts?: number }
    module_dynamic?: {
      desc?: { text?: string }
      major?: DynamicMajor
    }
  }
  orig?: DynamicItem
}

export async function fetchDynamic(
  id: string,
  signal: AbortSignal,
  host: MediaHost
): Promise<DynamicItem> {
  const data = await getJson<{ item?: DynamicItem }>(
    `/x/polymer/web-dynamic/v1/detail?id=${encodeURIComponent(id)}`,
    signal,
    { referer: `https://t.bilibili.com/${id}` },
    host
  )
  if (!data.item) throw new AppError('RESOLVE_FAILED', '动态不存在或已删除', 422)
  return data.item
}
