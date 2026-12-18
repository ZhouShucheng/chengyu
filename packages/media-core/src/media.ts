export const DEFAULT_BASE_URL = 'http://127.0.0.1:8787'

export type JobStatus = 'queued' | 'resolving' | 'downloading' | 'ready' | 'failed' | 'canceled'

export type JobKind = 'video' | 'images' | 'live'

export interface LiveInfo {
  detected: boolean
  motionAvailable: boolean
  provider?: 'local' | 'third-party'
  reason?: 'NO_CREDENTIAL' | 'CREDENTIAL_INVALID' | 'CAPTCHA_REQUIRED' | 'MOTION_NOT_FOUND'
}

export interface QualityNotice {
  code: 'HIGHER_CAP_FALLBACK'
  maxHeight: number
}

export interface MediaItem {
  index: number
  kind: 'video' | 'image' | 'audio'
  label: string
  fileName: string
  size: number
  state: 'pending' | 'downloading' | 'ready' | 'failed'
  url: string | null
}

export interface CoverDownload {
  fileName: string
  size: number
  state: 'ready' | 'failed'
  source?: 'origin' | 'frame' | 'thumb' | null
  width?: number | null
  height?: number | null
  url: string | null
}

export interface JobResult {
  platform: string
  kind: JobKind
  title: string
  desc?: string
  author?: string
  cover?: string
  durationMs?: number
  publishedAt?: number
  live?: LiveInfo
  qualityNotice?: QualityNotice | null
  archiveBase?: string | null
  media: MediaItem[]
  coverDownload?: CoverDownload | null
}

export type ErrorAction =
  | 'open-settings'
  | 'open-cookie-settings'
  | 'open-quality-settings'
  | 'open-template-settings'
  | 'retry'
  | 'start-service'
  | 'none'

export type DirectReason =
  | 'NO_CORS'
  | 'REFERER_REQUIRED'
  | 'MERGE_REQUIRED'
  | 'LOGIN_REQUIRED'
  | 'AUDIO_REQUIRES_FFMPEG'
  | 'MOTION_REQUIRES_COOKIE'

export interface DirectItem {
  index: number
  kind: 'video' | 'image' | 'audio'
  label: string
  fileName: string
  size?: number
  width?: number
  height?: number
  codec?: string
  bitrate?: number
  url?: string
  fetchUrl?: string
  reason?: DirectReason
}

export interface DirectResult {
  platform: string
  kind: 'video' | 'images' | 'live'
  title: string
  desc?: string
  author?: string
  cover?: string
  durationMs?: number
  publishedAt?: number
  live?: LiveInfo
  qualityFallback?: boolean
  archiveBase?: string | null
  notices: string[]
  items: DirectItem[]
}

export interface ServerConfig {
  platforms: string[]
  maxFileMb: number
  jobTtlMinutes: number
  serverDownload: boolean
  appMode: boolean
  appDownloadUrl: string
  authEnabled?: boolean
  version: string
}

export interface JobError {
  code: string
  message: string
  action?: ErrorAction
  retryable?: boolean
  hint?: string
}

export interface ResolveJob {
  id: string
  status: JobStatus
  progress: number
  createdAt: number
  updatedAt: number
  error: JobError | null
  result: JobResult | null
}

export function normalizeBaseUrl(value: string): string | null {
  const trimmed = value.trim()
  if (!trimmed) return null
  const hasScheme = /^[a-z][a-z0-9+.-]*:\/\//i.test(trimmed)
  if (hasScheme && !/^https?:\/\//i.test(trimmed)) return null
  const withScheme = hasScheme ? trimmed : `http://${trimmed}`
  try {
    const parsed = new URL(withScheme)
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return null
    return `${parsed.origin}${parsed.pathname.replace(/\/+$/, '')}`
  } catch {
    return null
  }
}

export function joinUrl(baseUrl: string, path: string): string {
  if (/^https?:\/\//i.test(path)) return path
  return `${baseUrl.replace(/\/+$/, '')}${path.startsWith('/') ? path : `/${path}`}`
}

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) return '0 B'
  const units = ['B', 'KB', 'MB', 'GB']
  let value = bytes
  let unit = 0
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024
    unit += 1
  }
  return `${value >= 100 || unit === 0 ? Math.round(value) : value.toFixed(1)} ${units[unit]}`
}

export type Platform = 'douyin' | 'kuaishou' | 'bilibili' | 'baidu' | 'weibo'

const PLATFORM_PATTERNS: Array<[Platform, RegExp]> = [
  ['douyin', /(?:^|[^a-z0-9-])(?:[a-z0-9-]+\.)*(?:douyin\.com|iesdouyin\.com)/i],
  [
    'kuaishou',
    /(?:^|[^a-z0-9-])(?:[a-z0-9-]+\.)*(?:kuaishou\.com|chenzhongtech\.com|gifshow\.com)/i
  ],
  ['bilibili', /(?:^|[^a-z0-9-])(?:[a-z0-9-]+\.)*(?:bilibili\.com|b23\.tv|bili2233\.cn)/i],
  ['baidu', /(?:^|[^a-z0-9-])(?:(?:mr|m|baijiahao)\.baidu\.com|(?:ml\.)?mbd\.baidu\.com)/i],
  ['weibo', /(?:^|[^a-z0-9-])(?:[a-z0-9-]+\.)*(?:weibo\.com|weibo\.cn)/i]
]

export function detectPlatform(text: string): Platform | null {
  const value = text.trim()
  if (!value) return null
  for (const [platform, pattern] of PLATFORM_PATTERNS) {
    if (pattern.test(value)) return platform
  }
  return null
}

export interface MetaLineInput {
  author?: string
  durationMs?: number
  size?: number
  label?: string
  count?: number
}

export function formatMetaLine(parts: MetaLineInput): string {
  const items = [parts.author ? `@${parts.author}` : '未知作者']
  if (parts.count && parts.count > 1) items.push(`${parts.count} 张`)
  const duration = formatDuration(parts.durationMs)
  if (duration) items.push(`时长 ${duration}`)
  if (parts.size && parts.size > 0) items.push(formatBytes(parts.size))
  if (parts.label && /^\d+×\d+$/.test(parts.label)) items.push(parts.label)
  return items.join(' · ')
}

export function formatDuration(ms?: number): string {
  if (!ms || !Number.isFinite(ms) || ms <= 0) return ''
  const total = Math.round(ms / 1000)
  const hours = Math.floor(total / 3600)
  const minutes = Math.floor((total % 3600) / 60)
  const seconds = total % 60
  const mm = hours > 0 ? String(minutes).padStart(2, '0') : String(minutes)
  return hours > 0
    ? `${hours}:${mm}:${String(seconds).padStart(2, '0')}`
    : `${mm}:${String(seconds).padStart(2, '0')}`
}

const ERROR_HINTS: Record<string, string> = {
  UNSUPPORTED_PLATFORM: '暂不支持这个平台或链接格式，请确认链接来自已支持的平台',
  INVALID_URL: '链接里没有找到作品 ID，请重新复制完整的分享文案',
  SHORTLINK_FAILED: '短链展开失败，请确认链接完整或改用长链接',
  RESOLVE_FAILED: '作品不存在、已删除，或平台暂时无法解析',
  NO_MEDIA: '解析成功，但没有可下载的视频或图片',
  TTWID_FAILED: '平台访问标识获取失败，请稍后重试',
  DOWNLOAD_FAILED: '媒体下载失败，链接可能已过期，请重新解析',
  URL_EXPIRED: '下载链接已过期，请重新解析',
  RATE_LIMITED: '平台暂时限流，请稍后重试',
  FFMPEG_FAILED: '音视频处理失败，请检查磁盘空间后重试',
  DISK_FULL: '磁盘空间不足，请清理后重试',
  QUALITY_NOT_AVAILABLE: '没有这个低档位的画质，请选择更高档画质或默认',
  INVALID_TEMPLATE: '文件名模板里有不支持的字段，请在设置里检查',
  TOO_LARGE: '文件超过大小上限，已停止下载',
  TIMEOUT: '平台响应超时，请稍后重试',
  BUSY: '任务队列已满，请稍等几秒再试',
  UNAUTHORIZED: 'Token 不正确：只粘贴值本身，不要带 Bearer 前缀或 RESOLVER_TOKEN 字样',
  NOT_FOUND: '任务或文件已过期，请重新解析',
  NOT_READY: '文件还没准备好，请稍等几秒',
  BAD_REQUEST: '请求参数不合法',
  CANCELED: '任务已取消',
  INTERNAL: '解析服务内部错误，请查看服务端日志'
}

const ERROR_ACTIONS: Record<string, ErrorAction> = {
  UNAUTHORIZED: 'open-settings',
  INVALID_TEMPLATE: 'open-template-settings',
  QUALITY_NOT_AVAILABLE: 'open-quality-settings',
  DOWNLOAD_FAILED: 'retry',
  URL_EXPIRED: 'retry',
  RATE_LIMITED: 'retry',
  FFMPEG_FAILED: 'retry',
  SHORTLINK_FAILED: 'retry',
  RESOLVE_FAILED: 'retry',
  TTWID_FAILED: 'retry',
  TIMEOUT: 'retry',
  BUSY: 'retry',
  NOT_FOUND: 'retry',
  INTERNAL: 'retry'
}

const RETRYABLE_CODES = new Set([
  'DOWNLOAD_FAILED',
  'URL_EXPIRED',
  'RATE_LIMITED',
  'FFMPEG_FAILED',
  'SHORTLINK_FAILED',
  'RESOLVE_FAILED',
  'TTWID_FAILED',
  'TIMEOUT',
  'BUSY',
  'NOT_FOUND',
  'NOT_READY',
  'INTERNAL'
])

export function errorHint(code?: string): string {
  if (!code) return '解析失败，请稍后重试'
  return ERROR_HINTS[code] ?? '解析失败，请稍后重试'
}

export interface ErrorNotice {
  code: string
  message: string
  action: ErrorAction
  retryable: boolean
  hint?: string
}

/** 统一服务端 error 与本地网络错误，补上默认 action / retryable。 */
export function normalizeError(
  error?: JobError | null,
  fallback = '解析失败，请稍后重试'
): ErrorNotice {
  const code = error?.code ?? 'INTERNAL'
  const action: ErrorAction = error?.action ?? ERROR_ACTIONS[code] ?? 'none'
  return {
    code,
    message: error?.message || errorHint(code) || fallback,
    action,
    retryable: error?.retryable ?? RETRYABLE_CODES.has(code),
    ...(error?.hint ? { hint: error.hint } : {})
  }
}

export function liveHint(live?: LiveInfo): string {
  if (!live || live.motionAvailable) return ''
  switch (live.reason) {
    case 'NO_CREDENTIAL':
      return '这是实况动图作品，但未配置平台凭据，目前只能下载静态原图；有音轨时会一并提供音频下载。'
    case 'CREDENTIAL_INVALID':
      return '实况动图凭据已失效，请在设置里更新后重新解析。'
    case 'CAPTCHA_REQUIRED':
      return '请先在本机浏览器打开该作品并完成验证，再更新凭据重新解析。'
    case 'MOTION_NOT_FOUND':
      return '平台没有提供这条作品的动图视频，目前只能下载静态原图；有音轨时会一并提供音频下载。'
    default:
      return '这是实况动图作品，目前只能下载静态原图；有音轨时会一并提供音频下载。'
  }
}

export function thirdPartyHint(live?: LiveInfo): string {
  return live?.provider === 'third-party'
    ? '该动图由你配置的第三方服务补充，分享链接已发送给该服务。'
    : ''
}

export function describeJob(job: ResolveJob): string {
  switch (job.status) {
    case 'queued':
      return '已加入队列…'
    case 'resolving':
      return '正在解析分享页…'
    case 'downloading':
      return '正在下载…'
    case 'ready':
      return '解析完成'
    case 'failed':
      return errorHint(job.error?.code)
    case 'canceled':
      return '任务已取消'
    default:
      return ''
  }
}

export function isBusy(job: ResolveJob | null): boolean {
  return job?.status === 'queued' || job?.status === 'resolving' || job?.status === 'downloading'
}
