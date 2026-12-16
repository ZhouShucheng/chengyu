/**
 * 解析器与运行时的边界。
 *
 * `douyin/`、`kuaishou/`、`bilibili/` 里的解析代码只能通过这里访问网络、
 * 哈希、小状态和平台凭据，不直接 import `node:*`，这样同一份代码可以跑在
 * Node 或 Flutter 的 Dart 解析宿主上。
 */

export type MediaPlatform = 'douyin' | 'kuaishou' | 'bilibili'

export interface HostCredential {
  cookie: string
  updatedAt: number
  source: 'env' | 'file'
}

export interface HostThirdParty {
  enabled: boolean
  baseUrl: string
  apiKey: string
}

export interface HostResponseHeaders {
  get(name: string): string | null
  getSetCookie(): string[]
}

export interface HostResponse {
  status: number
  ok: boolean
  url: string
  headers: HostResponseHeaders
  text(): Promise<string>
  json<T = unknown>(): Promise<T>
  /** 丢弃响应体；探测和重定向只关心状态与头。 */
  discard(): Promise<void>
}

export interface HostRequestInit {
  method?: string
  headers?: Record<string, string>
  body?: string
  redirect?: 'follow' | 'manual'
  signal?: AbortSignal
  /** 单次请求超时，缺省用 `resolveTimeoutMs`。 */
  timeoutMs?: number
}

export interface HostState {
  get<T>(key: string): T | null
  set<T>(key: string, value: T): void
}

export interface MediaHost {
  /** 移动端页面使用的 User-Agent。 */
  readonly userAgent: string
  /** B 站桌面接口使用的 User-Agent。 */
  readonly bilibiliUserAgent: string
  readonly resolveTimeoutMs: number
  readonly directTimeoutMs: number
  readonly directProbeOrigin: string
  readonly state: HostState
  now(): number
  request(url: string, init?: HostRequestInit): Promise<HostResponse>
  hash(algorithm: 'md5' | 'sha256', value: string): string
  getCredential(platform: MediaPlatform): HostCredential | null
  getThirdParty(): HostThirdParty | null
}
