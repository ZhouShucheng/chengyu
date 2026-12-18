import type { MediaHost } from './host.ts'

export type MediaKind = 'video' | 'image' | 'audio'

export type LiveUnavailableReason =
  'NO_CREDENTIAL' | 'CREDENTIAL_INVALID' | 'CAPTCHA_REQUIRED' | 'MOTION_NOT_FOUND'

export interface LiveInfo {
  detected: boolean
  motionAvailable: boolean
  provider?: 'local' | 'third-party'
  reason?: LiveUnavailableReason
}

export type DirectReason =
  | 'NO_CORS'
  | 'REFERER_REQUIRED'
  | 'MERGE_REQUIRED'
  | 'LOGIN_REQUIRED'
  | 'AUDIO_REQUIRES_FFMPEG'
  | 'MOTION_REQUIRES_COOKIE'

/** 浏览器直连信息；只有 direct 模式会被填充 */
export interface DirectInfo {
  /** 新标签打开 / 播放器地址 */
  openUrl?: string
  /** 允许跨域 fetch 的地址，可保存为文件 */
  fetchUrl?: string
  /** 文件大小（字节） */
  size?: number
  reason?: DirectReason
}

export interface MediaSource {
  index: number
  kind: MediaKind
  label: string
  fileNameBase: string
  source: string
  direct?: DirectInfo
  /** 非直链模式下来自平台响应 / 估算的文件大小（字节） */
  size?: number
  allowedHost?: string
  /** 主地址失败时依次尝试的备用地址 */
  fallbackSources?: string[]
  audioSource?: string
  audioFallbackSources?: string[]
  segmentSources?: string[]
  /** source 本身就是音频流，按字节复制下载，不做抽轨 */
  audioDirect?: boolean
  /** 从同一任务里这个文件名前缀的视频抽轨，避免重复下载 */
  extractFromBase?: string
  /** 需要临时下载视频时用的地址；缺省用 source */
  extractVideoSource?: string
  /** 画质上限，仅主视频使用；缺省不限制 */
  maxHeight?: number
  /** 分辨率 / 编码 / 码率（bps）；用于结果卡选择器与默认档位 */
  width?: number
  height?: number
  codec?: string
  bitrate?: number
}

export type CoverSourceKind = 'origin' | 'frame' | 'thumb'

export interface CoverCandidate {
  kind: CoverSourceKind
  source?: string
  fileNameBase: string
}

export interface ResolvedMedia {
  platform: string
  kind: 'video' | 'images' | 'live'
  title: string
  desc?: string
  author?: string
  cover?: string
  coverCandidates?: CoverCandidate[]
  durationMs?: number
  /** 作品发布时间（毫秒） */
  publishedAt?: number
  live?: LiveInfo
  /** 画质上限高于平台最高档时，返回最高档并给出提示 */
  qualityFallback?: boolean
  /** 直链模式下给前端的补充说明 */
  directNotices?: string[]
  items: MediaSource[]
}

export interface DownloadResult {
  fileName: string
  size: number
  label?: string
  /** 本次可用的最高档短边，供 jobs 判断是否低于画质上限 */
  availableMaxHeight?: number
}

export type ProgressFn = (loaded: number, total?: number) => void

export interface ResolveOptions {
  /** 主视频高度上限；不传表示取平台最高档 */
  maxHeight?: number
  /** 直链模式：匿名解析，填充浏览器可用的直链，不准备下载 */
  direct?: boolean
  /**
   * 计划模式：生成客户端可下载的地址，允许使用平台凭据和实况探测，
   * 但不建任务、不落盘、不由服务端转发媒体字节。
   */
  plan?: boolean
}

export interface PlatformParser {
  id: string
  hosts: string[]
  match(input: string): boolean
  resolve(
    input: string,
    signal: AbortSignal,
    options: ResolveOptions | undefined,
    host: MediaHost
  ): Promise<ResolvedMedia>
}

export interface PlatformAdapter extends PlatformParser {
  download(
    item: MediaSource,
    dir: string,
    onProgress: ProgressFn,
    signal: AbortSignal
  ): Promise<DownloadResult>
}
