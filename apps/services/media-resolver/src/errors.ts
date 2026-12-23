export type ErrorCode =
  | 'INVALID_URL'
  | 'UNSUPPORTED_PLATFORM'
  | 'SHORTLINK_FAILED'
  | 'RESOLVE_FAILED'
  | 'NO_MEDIA'
  | 'QUALITY_NOT_AVAILABLE'
  | 'INVALID_TEMPLATE'
  | 'TTWID_FAILED'
  | 'DOWNLOAD_FAILED'
  | 'URL_EXPIRED'
  | 'RATE_LIMITED'
  | 'FFMPEG_FAILED'
  | 'DISK_FULL'
  | 'TOO_LARGE'
  | 'TIMEOUT'
  | 'BUSY'
  | 'UNAUTHORIZED'
  | 'AUTH_DISABLED'
  | 'EMAIL_TAKEN'
  | 'INVITE_INVALID'
  | 'SYNC_CONFLICT'
  | 'PAYLOAD_TOO_LARGE'
  | 'SERVER_DOWNLOAD_DISABLED'
  | 'NOT_FOUND'
  | 'NOT_READY'
  | 'CANCELED'
  | 'BAD_REQUEST'
  | 'EXTRACTOR_UNAVAILABLE'
  | 'EXTRACTOR_FAILED'
  | 'YOUTUBE_GATED'
  | 'NSIG_UNAVAILABLE'
  | 'NSIG_FAILED'
  | 'INTERNAL'

/** 前端可以据此显示一个「下一步做什么」的按钮。 */
export type ErrorAction =
  | 'open-settings'
  | 'open-cookie-settings'
  | 'open-quality-settings'
  | 'open-template-settings'
  | 'retry'
  | 'none'

export interface ErrorMeta {
  action: ErrorAction
  retryable: boolean
  hint?: string
}

export interface PublicError {
  code: ErrorCode
  message: string
  status: number
  action: ErrorAction
  retryable: boolean
  hint?: string
}

const ERROR_META: Record<ErrorCode, ErrorMeta> = {
  INVALID_URL: {
    action: 'none',
    retryable: false,
    hint: '重新复制完整的分享文案或网页链接后再试。'
  },
  UNSUPPORTED_PLATFORM: {
    action: 'none',
    retryable: false,
    hint: '请确认链接来自抖音、快手、B站、百度或微博等已支持的平台。'
  },
  SHORTLINK_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '确认链接完整；仍失败时可以改用网页长链接。'
  },
  RESOLVE_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '稍后重新解析；多次失败时检查平台 Cookie。'
  },
  NO_MEDIA: { action: 'none', retryable: false },
  QUALITY_NOT_AVAILABLE: {
    action: 'open-quality-settings',
    retryable: false,
    hint: '把画质上限调到更高档，或选择「最高」。'
  },
  INVALID_TEMPLATE: {
    action: 'open-template-settings',
    retryable: false,
    hint: '检查视频、图片、实况三套模板里的字段名。'
  },
  TTWID_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '稍后重试；连续失败时检查本机网络。'
  },
  DOWNLOAD_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '重新解析会换一条新的媒体链接。'
  },
  URL_EXPIRED: {
    action: 'retry',
    retryable: true,
    hint: '平台媒体链接已过期，重新解析即可获取新链接。'
  },
  RATE_LIMITED: {
    action: 'retry',
    retryable: true,
    hint: '平台暂时限流，等几十秒后重试。'
  },
  FFMPEG_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '检查磁盘剩余空间后重试。'
  },
  DISK_FULL: {
    action: 'none',
    retryable: false,
    hint: '清理本机磁盘空间后再试。'
  },
  TOO_LARGE: {
    action: 'none',
    retryable: false,
    hint: '这个文件超过服务的大小上限，无法下载。'
  },
  TIMEOUT: {
    action: 'retry',
    retryable: true,
    hint: '平台响应超时，稍后重试。'
  },
  BUSY: {
    action: 'retry',
    retryable: true,
    hint: '当前队列已满，等几秒再试。'
  },
  UNAUTHORIZED: {
    action: 'open-settings',
    retryable: false,
    hint: '请先登录，或重新填写服务 Token。'
  },
  AUTH_DISABLED: {
    action: 'open-settings',
    retryable: false,
    hint: '当前服务未开启账号功能。'
  },
  EMAIL_TAKEN: {
    action: 'none',
    retryable: false,
    hint: '换一个邮箱，或直接登录。'
  },
  INVITE_INVALID: {
    action: 'none',
    retryable: false,
    hint: '检查邀请码是否正确、是否已经被使用。'
  },
  SYNC_CONFLICT: {
    action: 'none',
    retryable: false,
    hint: '另一台设备有更新，选择用本机或云端覆盖。'
  },
  PAYLOAD_TOO_LARGE: {
    action: 'none',
    retryable: false,
    hint: '数据超过上限，清理后再试。'
  },
  SERVER_DOWNLOAD_DISABLED: {
    action: 'none',
    retryable: false,
    hint: '当前部署只提供直链解析；完整下载请使用本机服务或客户端。'
  },
  NOT_FOUND: {
    action: 'retry',
    retryable: true,
    hint: '任务已过期或被清理，重新解析即可。'
  },
  NOT_READY: { action: 'none', retryable: true },
  CANCELED: { action: 'none', retryable: false },
  BAD_REQUEST: { action: 'none', retryable: false },
  EXTRACTOR_UNAVAILABLE: {
    action: 'none',
    retryable: false,
    hint: '当前服务未安装 YouTube 解析器，需要重新部署并配置 Cookie。'
  },
  EXTRACTOR_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '稍后重试；连续失败时查看服务端日志。'
  },
  YOUTUBE_GATED: {
    action: 'open-cookie-settings',
    retryable: true,
    hint: 'YouTube 要求登录验证；在服务端配置 YouTube Cookie 后再试。'
  },
  NSIG_UNAVAILABLE: {
    action: 'none',
    retryable: false,
    hint: '当前服务未安装签名求解器，需要重新部署。'
  },
  NSIG_FAILED: {
    action: 'retry',
    retryable: true,
    hint: '稍后重试；YouTube 改版后求解器需要更新。'
  },
  INTERNAL: {
    action: 'retry',
    retryable: true,
    hint: '稍后重试；仍失败时查看服务端日志。'
  }
}

export function errorMeta(code: ErrorCode): ErrorMeta {
  return ERROR_META[code] ?? ERROR_META.INTERNAL
}

export class AppError extends Error {
  code: ErrorCode
  status: number
  action: ErrorAction
  retryable: boolean
  hint?: string

  constructor(
    code: ErrorCode,
    message: string,
    status = 502,
    options: Partial<Pick<ErrorMeta, 'action' | 'retryable' | 'hint'>> = {}
  ) {
    super(message)
    this.name = 'AppError'
    this.code = code
    this.status = status
    const meta = errorMeta(code)
    this.action = options.action ?? meta.action
    this.retryable = options.retryable ?? meta.retryable
    this.hint = options.hint ?? meta.hint
  }
}

export function toPublicError(error: unknown): PublicError {
  if (error instanceof AppError) {
    return {
      code: error.code,
      message: error.message,
      status: error.status,
      action: error.action,
      retryable: error.retryable,
      ...(error.hint ? { hint: error.hint } : {})
    }
  }
  const meta = errorMeta('INTERNAL')
  return {
    code: 'INTERNAL',
    message: '解析服务内部错误',
    status: 500,
    action: meta.action,
    retryable: meta.retryable,
    ...(meta.hint ? { hint: meta.hint } : {})
  }
}
