export type MediaPlanKind = 'video' | 'images' | 'live'

export type MediaPlanFormat = 'progressive' | 'dash' | 'image' | 'live'

export type MediaAssetRole = 'video' | 'audio' | 'image'

export type MediaUnavailableReason =
  | 'NO_CORS'
  | 'REFERER_REQUIRED'
  | 'MERGE_REQUIRED'
  | 'LOGIN_REQUIRED'
  | 'AUDIO_REQUIRES_FFMPEG'
  | 'MOTION_REQUIRES_COOKIE'

export interface MediaPlanLive {
  detected: boolean
  motionAvailable: boolean
  provider?: 'local' | 'third-party'
  reason?: 'NO_CREDENTIAL' | 'CREDENTIAL_INVALID' | 'CAPTCHA_REQUIRED' | 'MOTION_NOT_FOUND'
}

export interface MediaPlanAsset {
  index: number
  role: MediaAssetRole
  label: string
  fileName: string
  /** 可直接交给原生下载器的地址；需要从视频抽轨时为 null */
  url: string | null
  /** 仅浏览器有意义：允许跨域 fetch 的地址 */
  fetchUrl?: string | null
  backupUrls?: string[]
  segmentUrls?: string[]
  size?: number
  width?: number
  height?: number
  codec?: string
  /** 视频 / 音频码率（bps） */
  bitrate?: number
  headers?: Record<string, string>
  /** 视频自带音轨；原生客户端可直接抽出音频 */
  hasAudio?: boolean
  /** 音频项来自这个视频项，不单独下载 */
  extractFromIndex?: number
  unavailableReason?: MediaUnavailableReason
}

export interface MediaPlan {
  planVersion: 1
  platform: string
  kind: MediaPlanKind
  title: string
  desc?: string
  author?: string
  cover?: string
  /** 封面文件名；服务端按与视频 / 音频相同的模板生成 */
  coverFileName?: string
  durationMs?: number
  publishedAt?: number
  format: MediaPlanFormat
  /** DASH 等需要把视频和音频合成一个文件 */
  requiresMerge: boolean
  /** 当前地址是否必须登录 / 凭据才能使用 */
  authRequired: boolean
  /** 地址过期时间（毫秒时间戳）；缺省表示未知 */
  expiresAt?: number
  archiveBase: string | null
  notices: string[]
  qualityFallback?: boolean
  live?: MediaPlanLive
  assets: MediaPlanAsset[]
}

export interface FileNameTemplateInput {
  video?: string
  images?: string
  live?: string
}

export interface CredentialInfo {
  platform: 'douyin' | 'kuaishou' | 'bilibili'
  configured: boolean
  source: 'env' | 'file' | null
  updatedAt: number | null
}

export interface ThirdPartyInfo {
  configured: boolean
  enabled: boolean
  ack: boolean
  host: string | null
  updatedAt: number | null
  source: 'env' | 'file' | null
}

export interface ThirdPartyConfig {
  baseUrl: string
  apiKey: string
  enabled: boolean
  ack: boolean
}

export interface PlanRequest {
  text: string
  maxHeight?: 480 | 720 | 1080 | 2160
  fileNameTemplate?: FileNameTemplateInput
}
