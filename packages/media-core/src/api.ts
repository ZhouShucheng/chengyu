import { ResolverError, type FetchLike } from './client.ts'
import { joinUrl, type DirectResult, type ResolveJob, type ServerConfig } from './media.ts'
import { watchJob, type WatchHandle, type WatchJobOptions } from './job-stream.ts'
import type {
  CredentialInfo,
  FileNameTemplateInput,
  MediaPlan,
  PlanRequest,
  ThirdPartyConfig,
  ThirdPartyInfo
} from './types.ts'

export interface ResolverApiOptions {
  baseUrl: string
  token?: string
  fetch?: FetchLike
  /** 单次请求超时，默认 120 秒，兼容 Render / Koyeb 冷启动 */
  timeoutMs?: number
}

export interface HealthInfo {
  ok: boolean
  version?: string
  platforms?: string[]
  uptimeSeconds?: number
}

export interface DirectRequest {
  text: string
  maxHeight?: number
}

export interface ResolveRequest {
  text: string
  maxHeight?: number
  fileNameTemplate?: FileNameTemplateInput
}

export interface AuthUser {
  id: string
  email: string
  name?: string | null
  phone?: string | null
  scope?: 'web' | 'app'
}

export interface ProfileInput {
  name: string
  email: string
  phone: string
  currentPassword?: string
}

export interface AuthSession {
  user: AuthUser
  token?: string
  expiresAt?: number
}

export interface SyncEnvelope<T> {
  rev: number
  data: T | null
  updatedAt: number
}

export interface SyncWriteResult {
  rev: number
  updatedAt: number
}

export interface ResolverApi {
  health(signal?: AbortSignal): Promise<HealthInfo>
  config(signal?: AbortSignal): Promise<ServerConfig>
  credentials(signal?: AbortSignal): Promise<CredentialInfo[]>
  saveCredential(
    platform: 'douyin' | 'kuaishou' | 'bilibili',
    cookie: string,
    signal?: AbortSignal
  ): Promise<void>
  deleteCredential(
    platform: 'douyin' | 'kuaishou' | 'bilibili',
    signal?: AbortSignal
  ): Promise<void>
  thirdParty(signal?: AbortSignal): Promise<ThirdPartyInfo | null>
  saveThirdParty(config: ThirdPartyConfig, signal?: AbortSignal): Promise<void>
  deleteThirdParty(signal?: AbortSignal): Promise<void>
  plan(request: PlanRequest, signal?: AbortSignal): Promise<MediaPlan>
  direct(request: DirectRequest, signal?: AbortSignal): Promise<DirectResult>
  resolve(request: ResolveRequest, signal?: AbortSignal): Promise<ResolveJob>
  job(id: string, signal?: AbortSignal): Promise<ResolveJob>
  cancelJob(id: string, signal?: AbortSignal): Promise<void>
  updateFileNames(
    id: string,
    fileNameTemplate: FileNameTemplateInput,
    signal?: AbortSignal
  ): Promise<ResolveJob>
  mediaUrl(path: string | undefined | null, fileName?: string): string
  watchJob(id: string, options: WatchJobOptions): WatchHandle
  register(input: {
    email: string
    password: string
    inviteCode: string
    client?: 'web' | 'app'
  }): Promise<AuthSession>
  login(input: { email: string; password: string; client?: 'web' | 'app' }): Promise<AuthSession>
  logout(): Promise<void>
  me(): Promise<AuthUser>
  updateProfile(input: ProfileInput): Promise<AuthUser>
  changePassword(input: { currentPassword: string; newPassword: string }): Promise<void>
  deleteAccount(input: { currentPassword: string }): Promise<void>
  syncBookmarks(): Promise<SyncEnvelope<unknown>>
  saveBookmarks(input: { baseRev: number; data: unknown }): Promise<SyncWriteResult>
  syncCredentials(): Promise<SyncEnvelope<Record<string, string>>>
  saveCredentials(input: {
    baseRev: number
    data: Record<string, string>
  }): Promise<SyncWriteResult>
  clearCredentials(): Promise<void>
}

interface ErrorPayload {
  error?: {
    code?: string
    message?: string
    action?: string
    retryable?: boolean
    hint?: string
  }
}

function toError(status: number, payload: ErrorPayload | null): ResolverError {
  const detail = payload?.error
  return new ResolverError({
    code: detail?.code ?? `HTTP_${status}`,
    message: detail?.message ?? `解析服务返回 ${status}`,
    status,
    action: detail?.action,
    retryable: detail?.retryable ?? status >= 500,
    hint: detail?.hint
  })
}

/** 所有解析服务接口的统一客户端；界面里不再拼 /api/* 路径 */
export class HttpResolverApi implements ResolverApi {
  private readonly baseUrl: string
  private readonly token?: string
  private readonly fetchImpl: FetchLike
  private readonly timeoutMs: number

  constructor(options: ResolverApiOptions) {
    this.baseUrl = options.baseUrl.trim().replace(/\/+$/, '')
    this.token = options.token?.trim() || undefined
    this.fetchImpl = options.fetch ?? ((input, init) => fetch(input, init))
    this.timeoutMs = options.timeoutMs ?? 120_000
  }

  private async request<T>(
    path: string,
    init: RequestInit = {},
    signal?: AbortSignal,
    timeoutMs = this.timeoutMs
  ): Promise<T> {
    if (!this.baseUrl) {
      throw new ResolverError({ code: 'BAD_CONFIG', message: '没有配置解析服务地址', status: 0 })
    }

    let response: Response
    try {
      response = await this.fetchImpl(`${this.baseUrl}${path}`, {
        ...init,
        signal: signal ?? AbortSignal.timeout(timeoutMs),
        credentials: 'include',
        headers: {
          // DELETE 之类没有请求体时不要声明 JSON，否则 Fastify 会拒绝空 body
          ...(init.body === undefined ? {} : { 'content-type': 'application/json' }),
          ...(this.token ? { authorization: `Bearer ${this.token}` } : {}),
          ...(init.headers ?? {})
        }
      })
    } catch (error) {
      if (signal?.aborted) throw error
      throw new ResolverError({
        code: 'NETWORK',
        message: '连接解析服务失败，请确认服务已启动',
        status: 0,
        retryable: true
      })
    }

    const text = await response.text().catch(() => '')
    const payload = (text ? JSON.parse(text) : null) as (T & ErrorPayload) | null

    if (!response.ok || payload?.error) throw toError(response.status, payload)
    return payload as T
  }

  health(signal?: AbortSignal): Promise<HealthInfo> {
    return this.request<HealthInfo>('/health', {}, signal, Math.min(this.timeoutMs, 90_000))
  }

  config(signal?: AbortSignal): Promise<ServerConfig> {
    return this.request<ServerConfig>('/api/config', {}, signal)
  }

  async credentials(signal?: AbortSignal): Promise<CredentialInfo[]> {
    const payload = await this.request<{ credentials?: CredentialInfo[] }>(
      '/api/credentials',
      {},
      signal
    )
    return payload?.credentials ?? []
  }

  saveCredential(
    platform: 'douyin' | 'kuaishou' | 'bilibili',
    cookie: string,
    signal?: AbortSignal
  ): Promise<void> {
    return this.request<void>(
      '/api/credentials',
      { method: 'PUT', body: JSON.stringify({ platform, cookie }) },
      signal
    )
  }

  deleteCredential(
    platform: 'douyin' | 'kuaishou' | 'bilibili',
    signal?: AbortSignal
  ): Promise<void> {
    return this.request<void>(`/api/credentials/${platform}`, { method: 'DELETE' }, signal)
  }

  async thirdParty(signal?: AbortSignal): Promise<ThirdPartyInfo | null> {
    const payload = await this.request<{ thirdParty?: ThirdPartyInfo }>(
      '/api/third-party',
      {},
      signal
    )
    return payload?.thirdParty ?? null
  }

  saveThirdParty(config: ThirdPartyConfig, signal?: AbortSignal): Promise<void> {
    return this.request<void>(
      '/api/third-party',
      { method: 'PUT', body: JSON.stringify(config) },
      signal
    )
  }

  deleteThirdParty(signal?: AbortSignal): Promise<void> {
    return this.request<void>('/api/third-party', { method: 'DELETE' }, signal)
  }

  plan(request: PlanRequest, signal?: AbortSignal): Promise<MediaPlan> {
    return this.request<MediaPlan>(
      '/api/plan',
      { method: 'POST', body: JSON.stringify(request) },
      signal,
      60_000
    )
  }

  direct(request: DirectRequest, signal?: AbortSignal): Promise<DirectResult> {
    return this.request<{ result: DirectResult }>(
      '/api/direct',
      { method: 'POST', body: JSON.stringify(request) },
      signal,
      60_000
    ).then((payload) => payload.result)
  }

  resolve(request: ResolveRequest, signal?: AbortSignal): Promise<ResolveJob> {
    return this.request<{ job: ResolveJob }>(
      '/api/resolve',
      { method: 'POST', body: JSON.stringify(request) },
      signal
    ).then((payload) => payload.job)
  }

  job(id: string, signal?: AbortSignal): Promise<ResolveJob> {
    return this.request<{ job: ResolveJob }>(`/api/jobs/${id}`, {}, signal).then(
      (payload) => payload.job
    )
  }

  cancelJob(id: string, signal?: AbortSignal): Promise<void> {
    return this.request<void>(`/api/jobs/${id}`, { method: 'DELETE' }, signal)
  }

  updateFileNames(
    id: string,
    fileNameTemplate: FileNameTemplateInput,
    signal?: AbortSignal
  ): Promise<ResolveJob> {
    return this.request<{ job: ResolveJob }>(
      `/api/jobs/${id}/file-names`,
      { method: 'PUT', body: JSON.stringify({ fileNameTemplate }) },
      signal
    ).then((payload) => payload.job)
  }

  register(input: {
    email: string
    password: string
    inviteCode: string
    client?: 'web' | 'app'
  }): Promise<AuthSession> {
    return this.request<AuthSession>(
      '/api/auth/register',
      { method: 'POST', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  login(input: { email: string; password: string; client?: 'web' | 'app' }): Promise<AuthSession> {
    return this.request<AuthSession>(
      '/api/auth/login',
      { method: 'POST', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  logout(): Promise<void> {
    return this.request<void>('/api/auth/logout', { method: 'POST' }, undefined, 30_000)
  }

  me(): Promise<AuthUser> {
    return this.request<{ user: AuthUser }>('/api/auth/me', {}, undefined, 30_000).then(
      (payload) => payload.user
    )
  }

  updateProfile(input: ProfileInput): Promise<AuthUser> {
    return this.request<{ user: AuthUser }>(
      '/api/auth/profile',
      { method: 'PUT', body: JSON.stringify(input) },
      undefined,
      30_000
    ).then((payload) => payload.user)
  }

  changePassword(input: { currentPassword: string; newPassword: string }): Promise<void> {
    return this.request<void>(
      '/api/auth/password',
      { method: 'POST', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  deleteAccount(input: { currentPassword: string }): Promise<void> {
    return this.request<void>(
      '/api/auth/account',
      { method: 'DELETE', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  syncBookmarks(): Promise<SyncEnvelope<unknown>> {
    return this.request<SyncEnvelope<unknown>>('/api/sync/bookmarks', {}, undefined, 30_000)
  }

  saveBookmarks(input: { baseRev: number; data: unknown }): Promise<SyncWriteResult> {
    return this.request<SyncWriteResult>(
      '/api/sync/bookmarks',
      { method: 'PUT', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  syncCredentials(): Promise<SyncEnvelope<Record<string, string>>> {
    return this.request<SyncEnvelope<Record<string, string>>>(
      '/api/sync/credentials',
      {},
      undefined,
      30_000
    )
  }

  saveCredentials(input: {
    baseRev: number
    data: Record<string, string>
  }): Promise<SyncWriteResult> {
    return this.request<SyncWriteResult>(
      '/api/sync/credentials',
      { method: 'PUT', body: JSON.stringify(input) },
      undefined,
      30_000
    )
  }

  clearCredentials(): Promise<void> {
    return this.request<void>('/api/sync/credentials', { method: 'DELETE' }, undefined, 30_000)
  }

  mediaUrl(path: string | undefined | null, fileName?: string): string {
    if (!path) return '#'
    const url = joinUrl(this.baseUrl, path)
    if (!fileName) return url
    const separator = url.includes('?') ? '&' : '?'
    return `${url}${separator}name=${encodeURIComponent(fileName)}`
  }

  watchJob(id: string, options: WatchJobOptions): WatchHandle {
    return watchJob(this.baseUrl, this.token ?? '', id, options)
  }
}
