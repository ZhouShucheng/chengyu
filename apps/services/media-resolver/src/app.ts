import { timingSafeEqual } from 'node:crypto'
import { join } from 'node:path'
import { PassThrough } from 'node:stream'
import Fastify from 'fastify'
import type { FastifyError, FastifyInstance, FastifyReply } from 'fastify'
import { allowedOrigins, config } from './config.ts'
import {
  authenticateRequest,
  bearerOf,
  changePassword,
  clearedSessionCookie,
  cookieValue,
  createSession,
  deleteAccount,
  deleteOtherSessions,
  deleteSession,
  loginUser,
  registerUser,
  requireUser,
  sessionCookie,
  updateProfile,
  type UserIdentity
} from './auth/index.ts'
import { clientIp } from './client-ip.ts'
import { decryptJson, encryptJson } from './sync/crypto.ts'
import { deleteDocument, readDocument, SYNC_LIMITS, writeDocument } from './sync/store.ts'
import {
  isCredentialPlatform,
  listCredentials,
  removeCredential,
  setCredential
} from './credentials.ts'
import { AppError, toPublicError } from './errors.ts'
import { validateFileNameTemplates } from './filename.ts'
import { toPublicDirectResult } from './direct.ts'
import { listThirdParty, removeThirdParty, setThirdParty } from './third-party-store.ts'
import { isAllowedMediaUrl, nsigAvailable, solveYoutubeNsig } from './youtube-nsig.ts'
import {
  cookieFileForDiagnostics,
  extractorAvailable,
  probeYoutubeLogin,
  probeYoutubeStream,
  resolveYoutubeAudio,
  youtubeSelfTestAllowed,
  youtubeSelfTestVideos
} from './youtube-audio.ts'
import { sendFile } from './files.ts'
import { nodeHost } from './host-node.ts'
import {
  cancelJob,
  createJob,
  enqueue,
  getJob,
  queueLength,
  removeJob,
  subscribeJob,
  toPublicJob,
  updateJobFileNameTemplate
} from './jobs.ts'
import { log } from './logger.ts'
import { rateLimit } from './rate-limit.ts'
import { toMediaPlan } from './plan.ts'
import type { PlatformAdapter } from './platform.ts'

interface ServerOptions {
  token: string
  adapters: PlatformAdapter[]
}

function isMachineOnlyPath(pathname: string) {
  return (
    pathname === '/api/credentials' ||
    pathname.startsWith('/api/credentials/') ||
    pathname === '/api/third-party' ||
    pathname === '/api/youtube/audio' ||
    pathname === '/api/youtube/nsig' ||
    pathname === '/api/resolve' ||
    pathname === '/api/jobs' ||
    pathname.startsWith('/api/jobs/')
  )
}

function safeEqual(a: string, b: string) {
  const left = Buffer.from(a)
  const right = Buffer.from(b)
  return left.length === right.length && timingSafeEqual(left, right)
}

export function buildServer(options: ServerOptions): FastifyInstance {
  const app = Fastify({ logger: false, bodyLimit: 32 * 1024 })
  const startedAt = Date.now()

  // DELETE 等请求允许带 JSON 头但没有请求体，按空对象处理
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (_request, body, done) => {
    const text = typeof body === 'string' ? body : ''
    if (!text.trim()) {
      done(null, {})
      return
    }
    try {
      done(null, JSON.parse(text))
    } catch {
      done(Object.assign(new Error('请求体不是合法 JSON'), { statusCode: 400 }), undefined)
    }
  })

  app.addHook('onRequest', async (request, reply) => {
    const origin = request.headers.origin
    if (origin && allowedOrigins.has(origin)) {
      reply.header('access-control-allow-origin', origin)
      reply.header('vary', 'origin')
      reply.header('access-control-allow-headers', 'authorization, content-type')
      reply.header('access-control-allow-methods', 'GET, POST, PUT, DELETE, OPTIONS')
      reply.header(
        'access-control-expose-headers',
        'content-disposition, content-length, accept-ranges, content-range'
      )
      reply.header('access-control-allow-credentials', 'true')
    }
    if (request.method === 'OPTIONS') return reply.code(204).send()
  })

  app.addHook('preHandler', async (request, reply) => {
    if (request.method === 'OPTIONS') return
    const pathname = (request.url ?? '').split('?')[0]
    if (pathname === '/health') return
    if (!pathname.startsWith('/api/')) return
    if (config.rateLimitPerMinute > 0) {
      const limit = rateLimit(clientIp(request.headers, request.ip), config.rateLimitPerMinute)
      if (!limit.allowed) {
        throw new AppError(
          'RATE_LIMITED',
          `请求太频繁，请 ${limit.retryAfterSeconds} 秒后再试`,
          429
        )
      }
    }
    if (
      !config.allowServerDownload &&
      (pathname === '/api/resolve' || pathname.startsWith('/api/jobs'))
    ) {
      throw new AppError(
        'SERVER_DOWNLOAD_DISABLED',
        '当前部署只提供直链解析，完整下载请使用本机服务或客户端',
        403
      )
    }
    if (/^\/api\/jobs\/[^/]+\/(?:file|cover)$/.test(pathname)) return
    if (pathname === '/api/config' || pathname.startsWith('/api/auth/')) return
    // 部署自检用独立短密钥校验，避免把主 Token 写进浏览器地址栏。
    if (pathname === '/api/youtube/selftest') return

    const machineToken = safeEqual(bearerOf(request.headers.authorization), options.token)
    if (config.authEnabled) {
      // 迁移期保留机器 Token，方便脚本和旧客户端；同步接口仍要求登录。
      if (machineToken) return
      const user = await authenticateRequest(request)
      if (user) {
        if (isMachineOnlyPath(pathname)) {
          return reply.code(403).send({
            error: {
              code: 'UNAUTHORIZED',
              message: '该接口仅限本机服务 Token'
            }
          })
        }
        request.user = user
        return
      }
      return reply.code(401).send({ error: { code: 'UNAUTHORIZED', message: '请先登录' } })
    }

    if (machineToken) return
    return reply.code(401).send({ error: { code: 'UNAUTHORIZED', message: '缺少或错误的 Token' } })
  })

  app.setErrorHandler((error: FastifyError, _request, reply) => {
    if (error.validation) {
      const info = toPublicError(new AppError('BAD_REQUEST', '请求参数不合法', 400))
      return reply.code(400).send({
        error: {
          code: info.code,
          message: info.message,
          action: info.action,
          retryable: info.retryable,
          ...(info.hint ? { hint: info.hint } : {})
        }
      })
    }
    if (
      error.statusCode === 400 ||
      error.code === 'FST_ERR_CTP_EMPTY_JSON_BODY' ||
      error.code === 'FST_ERR_CTP_INVALID_MEDIA_TYPE'
    ) {
      const info = toPublicError(new AppError('BAD_REQUEST', '请求体不合法', 400))
      return reply.code(400).send({
        error: {
          code: info.code,
          message: info.message,
          action: info.action,
          retryable: info.retryable,
          ...(info.hint ? { hint: info.hint } : {})
        }
      })
    }
    if (error.statusCode === 413 || error.code === 'FST_ERR_CTP_BODY_TOO_LARGE') {
      const info = toPublicError(new AppError('PAYLOAD_TOO_LARGE', '请求体过大', 413))
      return reply.code(413).send({
        error: {
          code: info.code,
          message: info.message,
          action: info.action,
          retryable: info.retryable,
          ...(info.hint ? { hint: info.hint } : {})
        }
      })
    }
    const info = toPublicError(error)
    if (info.code === 'INTERNAL') log.error(error)
    return reply.code(info.status).send({
      error: {
        code: info.code,
        message: info.message,
        action: info.action,
        retryable: info.retryable,
        ...(info.hint ? { hint: info.hint } : {})
      }
    })
  })

  app.get('/health', async () => ({
    ok: true,
    version: config.version,
    platforms: options.adapters.map((adapter) => adapter.id),
    uptimeSeconds: Math.round((Date.now() - startedAt) / 1000)
  }))

  app.get('/api/config', async () => ({
    platforms: options.adapters.map((adapter) => adapter.id),
    maxFileMb: Math.round(config.maxFileBytes / 1024 / 1024),
    jobTtlMinutes: Math.round(config.jobTtlMs / 60_000),
    serverDownload: config.allowServerDownload,
    appMode: config.appMode,
    appDownloadUrl: config.appDownloadUrl,
    authEnabled: config.authEnabled,
    version: config.version
  }))

  function assertAuthEnabled() {
    if (!config.authEnabled) {
      throw new AppError('AUTH_DISABLED', '当前服务未开启账号功能', 403)
    }
  }

  async function requireSessionUser(request: Parameters<typeof authenticateRequest>[0]) {
    const user = await authenticateRequest(request)
    if (!user) throw new AppError('UNAUTHORIZED', '请先登录', 401)
    return user
  }

  function limitLoginAttempts(key: string) {
    if (config.loginRateLimitPerMinute <= 0) return
    const limit = rateLimit(key, config.loginRateLimitPerMinute)
    if (!limit.allowed) {
      throw new AppError('RATE_LIMITED', `尝试太频繁，请 ${limit.retryAfterSeconds} 秒后再试`, 429)
    }
  }

  async function startSession(
    user: UserIdentity,
    userAgent: string | undefined,
    reply: FastifyReply,
    scope: 'web' | 'app'
  ) {
    const session = await createSession(user.id, userAgent, scope)
    if (scope === 'web') reply.header('set-cookie', sessionCookie(session.token))
    return { user: { ...user, scope }, token: session.token, expiresAt: session.expiresAt }
  }

  app.post<{ Body: { email: string; password: string; inviteCode: string; client?: string } }>(
    '/api/auth/register',
    {
      schema: {
        body: {
          type: 'object',
          required: ['email', 'password', 'inviteCode'],
          additionalProperties: false,
          properties: {
            email: { type: 'string', maxLength: 254 },
            password: { type: 'string', minLength: 8, maxLength: 200 },
            inviteCode: { type: 'string', minLength: 1, maxLength: 200 },
            client: { type: 'string', enum: ['web', 'app'] }
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      limitLoginAttempts(`register:${clientIp(request.headers, request.ip)}`)
      const user = await registerUser({
        email: request.body.email,
        password: request.body.password,
        inviteCode: request.body.inviteCode
      })
      const scope = request.body.client === 'app' ? 'app' : 'web'
      return startSession(user, request.headers['user-agent'], reply, scope)
    }
  )

  app.post<{ Body: { email: string; password: string; client?: string } }>(
    '/api/auth/login',
    {
      schema: {
        body: {
          type: 'object',
          required: ['email', 'password'],
          additionalProperties: false,
          properties: {
            email: { type: 'string', maxLength: 254 },
            password: { type: 'string', maxLength: 200 },
            client: { type: 'string', enum: ['web', 'app'] }
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      limitLoginAttempts(`login:${clientIp(request.headers, request.ip)}`)
      const user = await loginUser(request.body.email, request.body.password)
      if (!user) {
        throw new AppError('UNAUTHORIZED', '邮箱或密码不正确', 401)
      }
      const scope = request.body.client === 'app' ? 'app' : 'web'
      return startSession(user, request.headers['user-agent'], reply, scope)
    }
  )

  app.delete<{ Body: { currentPassword: string } }>(
    '/api/auth/account',
    {
      schema: {
        body: {
          type: 'object',
          required: ['currentPassword'],
          additionalProperties: false,
          properties: {
            currentPassword: { type: 'string', minLength: 1, maxLength: 200 }
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      const user = await requireSessionUser(request)
      limitLoginAttempts(`delete:${clientIp(request.headers, request.ip)}`)
      await deleteAccount(user.id, request.body.currentPassword)
      reply.header('set-cookie', clearedSessionCookie())
      return reply.code(204).send()
    }
  )

  app.post('/api/auth/logout', async (request, reply) => {
    const token =
      bearerOf(request.headers.authorization) ||
      cookieValue(request.headers.cookie, config.sessionCookie)
    if (config.authEnabled && token) await deleteSession(token)
    reply.header('set-cookie', clearedSessionCookie())
    return reply.code(204).send()
  })

  app.get('/api/auth/me', async (request) => {
    assertAuthEnabled()
    const user = await authenticateRequest(request)
    if (!user) throw new AppError('UNAUTHORIZED', '请先登录', 401)
    return { user }
  })

  app.put<{
    Body: {
      name: string
      email: string
      phone: string
      currentPassword?: string
    }
  }>(
    '/api/auth/profile',
    {
      schema: {
        body: {
          type: 'object',
          required: ['name', 'email', 'phone'],
          additionalProperties: false,
          properties: {
            name: { type: 'string', maxLength: 40 },
            email: { type: 'string', minLength: 1, maxLength: 254 },
            phone: { type: 'string', maxLength: 32 },
            currentPassword: { type: 'string', maxLength: 200 }
          }
        }
      }
    },
    async (request) => {
      assertAuthEnabled()
      const user = await requireSessionUser(request)
      const updated = await updateProfile(user.id, request.body)
      return { user: { ...updated, scope: user.scope } }
    }
  )

  app.post<{ Body: { currentPassword: string; newPassword: string } }>(
    '/api/auth/password',
    {
      schema: {
        body: {
          type: 'object',
          required: ['currentPassword', 'newPassword'],
          additionalProperties: false,
          properties: {
            currentPassword: { type: 'string', minLength: 1, maxLength: 200 },
            newPassword: { type: 'string', minLength: 8, maxLength: 200 }
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      const user = await requireSessionUser(request)
      limitLoginAttempts(`password:${clientIp(request.headers, request.ip)}`)
      await changePassword(user.id, request.body.currentPassword, request.body.newPassword)
      const token =
        bearerOf(request.headers.authorization) ||
        cookieValue(request.headers.cookie, config.sessionCookie)
      if (token) await deleteOtherSessions(user.id, token)
      return reply.code(204).send()
    }
  )

  function syncConflict(reply: FastifyReply, rev: number) {
    return reply.code(409).send({
      error: {
        code: 'SYNC_CONFLICT',
        message: '另一台设备有更新',
        action: 'none',
        retryable: false
      },
      rev
    })
  }

  function requireAppUser(request: Parameters<typeof requireUser>[0]) {
    const user = requireUser(request)
    if (user.scope !== 'app') {
      throw new AppError('UNAUTHORIZED', '该接口仅对 App 开放', 403)
    }
    return user
  }

  app.get('/api/sync/bookmarks', async (request) => {
    assertAuthEnabled()
    const user = requireUser(request)
    const doc = await readDocument(user.id, 'bookmarks')
    if (!doc) return { rev: 0, data: null, updatedAt: 0 }
    return { rev: doc.rev, data: JSON.parse(doc.payload) as unknown, updatedAt: doc.updatedAt }
  })

  app.put<{ Body: { baseRev: number; data: unknown } }>(
    '/api/sync/bookmarks',
    {
      bodyLimit: SYNC_LIMITS.bookmarks + 4096,
      schema: {
        body: {
          type: 'object',
          required: ['baseRev', 'data'],
          additionalProperties: false,
          properties: {
            baseRev: { type: 'integer', minimum: 0 },
            data: {}
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      const user = requireUser(request)
      const size = Buffer.byteLength(JSON.stringify(request.body.data))
      if (size > SYNC_LIMITS.bookmarks) {
        throw new AppError('PAYLOAD_TOO_LARGE', '书签数据超过 1 MB', 413)
      }
      const result = await writeDocument(
        user.id,
        'bookmarks',
        JSON.stringify(request.body.data),
        request.body.baseRev
      )
      if (!result.ok) return syncConflict(reply, result.rev)
      return { rev: result.rev, updatedAt: result.updatedAt }
    }
  )

  app.get('/api/sync/credentials', async (request) => {
    assertAuthEnabled()
    const user = requireAppUser(request)
    const doc = await readDocument(user.id, 'credentials')
    if (!doc) return { rev: 0, data: null, updatedAt: 0 }
    return {
      rev: doc.rev,
      data: decryptJson<unknown>(doc.payload),
      updatedAt: doc.updatedAt
    }
  })

  app.put<{ Body: { baseRev: number; data: Record<string, string> } }>(
    '/api/sync/credentials',
    {
      bodyLimit: SYNC_LIMITS.credentials + 4096,
      schema: {
        body: {
          type: 'object',
          required: ['baseRev', 'data'],
          additionalProperties: false,
          properties: {
            baseRev: { type: 'integer', minimum: 0 },
            data: {
              type: 'object',
              additionalProperties: false,
              properties: {
                douyin: { type: 'string', maxLength: 16_384 },
                kuaishou: { type: 'string', maxLength: 16_384 },
                bilibili: { type: 'string', maxLength: 16_384 }
              }
            }
          }
        }
      }
    },
    async (request, reply) => {
      assertAuthEnabled()
      const user = requireAppUser(request)
      const data = Object.fromEntries(
        Object.entries(request.body.data).filter(([, value]) => typeof value === 'string' && value)
      )
      const size = Buffer.byteLength(JSON.stringify(data))
      if (size > SYNC_LIMITS.credentials) {
        throw new AppError('PAYLOAD_TOO_LARGE', 'Cookie 数据超过 64 KB', 413)
      }
      const result = await writeDocument(
        user.id,
        'credentials',
        encryptJson(data),
        request.body.baseRev
      )
      if (!result.ok) return syncConflict(reply, result.rev)
      return { rev: result.rev, updatedAt: result.updatedAt }
    }
  )

  app.delete('/api/sync/credentials', async (request, reply) => {
    assertAuthEnabled()
    const user = requireAppUser(request)
    await deleteDocument(user.id, 'credentials')
    return reply.code(204).send()
  })

  app.get('/api/credentials', async () => ({ credentials: listCredentials() }))

  app.put<{ Body: { platform: string; cookie: string } }>(
    '/api/credentials',
    {
      schema: {
        body: {
          type: 'object',
          required: ['platform', 'cookie'],
          additionalProperties: false,
          properties: {
            platform: { type: 'string', enum: ['douyin', 'kuaishou', 'bilibili'] },
            cookie: { type: 'string', minLength: 1, maxLength: 16_384 }
          }
        }
      }
    },
    async (request, reply) => {
      const { platform, cookie } = request.body
      if (!isCredentialPlatform(platform)) {
        throw new AppError('BAD_REQUEST', '不支持的平台', 400)
      }
      try {
        setCredential(platform, cookie)
      } catch {
        throw new AppError('BAD_REQUEST', '凭据格式不合法', 400)
      }
      return reply.code(204).send()
    }
  )

  app.delete<{ Params: { platform: string } }>(
    '/api/credentials/:platform',
    {
      schema: {
        params: {
          type: 'object',
          required: ['platform'],
          additionalProperties: false,
          properties: { platform: { type: 'string', enum: ['douyin', 'kuaishou', 'bilibili'] } }
        }
      }
    },
    async (request, reply) => {
      const { platform } = request.params
      if (!isCredentialPlatform(platform)) {
        throw new AppError('BAD_REQUEST', '不支持的平台', 400)
      }
      removeCredential(platform)
      return reply.code(204).send()
    }
  )

  app.get('/api/third-party', async () => ({ thirdParty: listThirdParty() }))

  app.put<{
    Body: { baseUrl: string; apiKey: string; enabled: boolean; ack: boolean }
  }>(
    '/api/third-party',
    {
      schema: {
        body: {
          type: 'object',
          required: ['baseUrl', 'apiKey', 'enabled', 'ack'],
          additionalProperties: false,
          properties: {
            baseUrl: { type: 'string', maxLength: 2048 },
            apiKey: { type: 'string', maxLength: 4096 },
            enabled: { type: 'boolean' },
            ack: { type: 'boolean' }
          }
        }
      }
    },
    async (request, reply) => {
      try {
        setThirdParty(request.body)
      } catch (error) {
        throw new AppError(
          'BAD_REQUEST',
          error instanceof Error ? error.message : '第三方配置不合法',
          400
        )
      }
      return reply.code(204).send()
    }
  )

  app.delete('/api/third-party', async (_request, reply) => {
    removeThirdParty()
    return reply.code(204).send()
  })

  app.post<{
    Body: {
      text?: string
      maxHeight?: number
      fileNameTemplate?: { video?: string; images?: string; live?: string }
    }
  }>(
    '/api/direct',
    {
      schema: {
        body: {
          type: 'object',
          required: ['text'],
          additionalProperties: false,
          properties: {
            text: { type: 'string', minLength: 1, maxLength: 2000 },
            maxHeight: { type: 'integer', enum: [480, 720, 1080, 2160] },
            fileNameTemplate: {
              type: 'object',
              additionalProperties: false,
              properties: {
                video: { type: 'string', maxLength: 200 },
                images: { type: 'string', maxLength: 200 },
                live: { type: 'string', maxLength: 200 }
              }
            }
          }
        }
      }
    },
    async (request) => {
      const text = request.body.text?.trim() ?? ''
      if (!text) throw new AppError('BAD_REQUEST', '请粘贴分享文案或链接', 400)

      const adapter = options.adapters.find((candidate) => candidate.match(text))
      if (!adapter) {
        throw new AppError('UNSUPPORTED_PLATFORM', '暂不支持该平台或链接格式', 400)
      }

      const templates = validateFileNameTemplates(request.body.fileNameTemplate)
      const resolved = await adapter.resolve(
        text,
        AbortSignal.timeout(config.directTimeoutMs),
        {
          maxHeight: request.body.maxHeight,
          direct: true
        },
        nodeHost
      )
      return { result: toPublicDirectResult(resolved, templates) }
    }
  )

  app.post<{
    Body: {
      text?: string
      maxHeight?: number
      fileNameTemplate?: { video?: string; images?: string; live?: string }
    }
  }>(
    '/api/plan',
    {
      schema: {
        body: {
          type: 'object',
          required: ['text'],
          additionalProperties: false,
          properties: {
            text: { type: 'string', minLength: 1, maxLength: 2000 },
            maxHeight: { type: 'integer', enum: [480, 720, 1080, 2160] },
            fileNameTemplate: {
              type: 'object',
              additionalProperties: false,
              properties: {
                video: { type: 'string', maxLength: 200 },
                images: { type: 'string', maxLength: 200 },
                live: { type: 'string', maxLength: 200 }
              }
            }
          }
        }
      }
    },
    async (request) => {
      const text = request.body.text?.trim() ?? ''
      if (!text) throw new AppError('BAD_REQUEST', '请粘贴分享文案或链接', 400)

      const adapter = options.adapters.find((candidate) => candidate.match(text))
      if (!adapter) {
        throw new AppError('UNSUPPORTED_PLATFORM', '暂不支持该平台或链接格式', 400)
      }

      const templates = validateFileNameTemplates(request.body.fileNameTemplate)
      const resolved = await adapter.resolve(
        text,
        AbortSignal.timeout(config.directTimeoutMs),
        {
          maxHeight: request.body.maxHeight,
          plan: true
        },
        nodeHost
      )
      return { plan: toMediaPlan(resolved, templates, nodeHost) }
    }
  )

  /**
   * YouTube 音乐音频解析：只返回可播放地址与请求头，不转发媒体字节。
   *
   * 客户端拿不到可直接播放的音频时（YouTube 对音乐内容要求 poToken / 签名），
   * 由服务端外部解析器补上这部分能力。
   */
  app.post<{ Body: { videoId?: string } }>(
    '/api/youtube/audio',
    {
      schema: {
        body: {
          type: 'object',
          required: ['videoId'],
          additionalProperties: false,
          properties: {
            videoId: { type: 'string', pattern: '^[A-Za-z0-9_-]{11}$' }
          }
        }
      }
    },
    async (request) => {
      const videoId = request.body.videoId?.trim() ?? ''
      if (!videoId) throw new AppError('BAD_REQUEST', '缺少视频标识', 400)
      const result = await resolveYoutubeAudio(
        videoId,
        AbortSignal.timeout(config.youtubeExtractTimeoutMs)
      )
      return {
        video: {
          id: result.videoId,
          title: result.title,
          durationSec: result.durationSec,
          formatId: result.formatId,
          protocol: result.protocol
        },
        stream: result.stream
      }
    }
  )

  /**
   * YouTube 签名求解：客户端把带未解 `n`（或 `signatureCipher` 的 `s`）的媒体地址
   * 发来，服务端执行播放器 JS 换出可播放地址。纯计算，不访问播放接口，也不需要 Cookie。
   */
  app.post<{
    Body: {
      jsUrl?: string
      urls?: string[]
      ciphers?: Array<{ url?: string; s?: string; sp?: string }>
    }
  }>(
    '/api/youtube/nsig',
    {
      schema: {
        body: {
          type: 'object',
          required: ['jsUrl'],
          additionalProperties: false,
          properties: {
            jsUrl: { type: 'string', minLength: 1, maxLength: 2048 },
            urls: {
              type: 'array',
              maxItems: 8,
              items: { type: 'string', minLength: 1, maxLength: 4096 }
            },
            ciphers: {
              type: 'array',
              maxItems: 8,
              items: {
                type: 'object',
                required: ['url', 's'],
                additionalProperties: false,
                properties: {
                  url: { type: 'string', minLength: 1, maxLength: 4096 },
                  s: { type: 'string', minLength: 1, maxLength: 1024 },
                  sp: { type: 'string', maxLength: 32 }
                }
              }
            }
          }
        }
      }
    },
    async (request) => {
      const jsUrl = request.body.jsUrl?.trim() ?? ''
      const urls = (request.body.urls ?? []).map((item) => item.trim()).filter(Boolean)
      const ciphers = (request.body.ciphers ?? [])
        .map((cipher) => ({
          url: cipher.url?.trim() ?? '',
          s: cipher.s?.trim() ?? '',
          sp: cipher.sp?.trim() ?? ''
        }))
        .filter((cipher) => cipher.url && cipher.s)
      if (!jsUrl || (urls.length === 0 && ciphers.length === 0)) {
        throw new AppError('BAD_REQUEST', '缺少播放器脚本地址或媒体地址', 400)
      }
      const disallowed = [...urls, ...ciphers.map((cipher) => cipher.url)].find(
        (item) => !isAllowedMediaUrl(item)
      )
      if (disallowed) {
        throw new AppError('BAD_REQUEST', '只接受 YouTube 媒体地址', 400)
      }
      return solveYoutubeNsig(
        jsUrl,
        urls,
        ciphers,
        AbortSignal.timeout(config.nsigTimeoutMs + 15_000)
      )
    }
  )

  /** 部署自检：解析固定样本并做一次小 Range 探测，结果不含完整地址。 */
  app.get<{ Querystring: { video?: string; key?: string } }>(
    '/api/youtube/selftest',
    async (request, reply) => {
      if (!youtubeSelfTestAllowed(request.query.key)) {
        return reply.code(404).send({
          error: { code: 'NOT_FOUND', message: '未开启部署自检' }
        })
      }
      const available = extractorAvailable()
      const single = (request.query.video ?? '').trim()
      const ids = single ? [single] : [youtubeSelfTestVideos.music, youtubeSelfTestVideos.control]
      const results: Array<Record<string, unknown>> = []
      for (const videoId of ids) {
        try {
          const resolved = await resolveYoutubeAudio(
            videoId,
            AbortSignal.timeout(config.youtubeExtractTimeoutMs)
          )
          const probe = await probeYoutubeStream(resolved.stream, AbortSignal.timeout(15_000))
          results.push({
            videoId,
            ok: true,
            kind: resolved.stream.kind,
            host: new URL(resolved.stream.url).host,
            expiresAt: resolved.stream.expiresAt ?? null,
            probe
          })
        } catch (error) {
          const publicError = toPublicError(error)
          results.push({
            videoId,
            ok: false,
            code: publicError.code,
            message: publicError.message,
            detail: publicError.hint ?? null
          })
        }
      }
      let loggedIn: boolean | null = null
      if (available) {
        try {
          loggedIn = await probeYoutubeLogin(AbortSignal.timeout(15_000))
        } catch {
          loggedIn = null
        }
      }
      return {
        extractor: {
          available,
          cookies: cookieFileForDiagnostics(),
          loggedIn
        },
        nsig: { available: nsigAvailable() },
        results
      }
    }
  )

  app.post<{
    Body: {
      text?: string
      maxHeight?: number
      fileNameTemplate?: { video?: string; images?: string; live?: string }
    }
  }>(
    '/api/resolve',
    {
      schema: {
        body: {
          type: 'object',
          required: ['text'],
          additionalProperties: false,
          properties: {
            text: { type: 'string', minLength: 1, maxLength: 2000 },
            maxHeight: { type: 'integer', enum: [480, 720, 1080, 2160] },
            fileNameTemplate: {
              type: 'object',
              additionalProperties: false,
              properties: {
                video: { type: 'string', maxLength: 200 },
                images: { type: 'string', maxLength: 200 },
                live: { type: 'string', maxLength: 200 }
              }
            }
          }
        }
      }
    },
    async (request, reply) => {
      const text = request.body.text?.trim() ?? ''
      if (!text) throw new AppError('BAD_REQUEST', '请粘贴分享文案或链接', 400)

      const adapter = options.adapters.find((candidate) => candidate.match(text))
      if (!adapter) {
        throw new AppError('UNSUPPORTED_PLATFORM', '暂不支持该平台或链接格式', 400)
      }
      if (queueLength() >= config.maxQueue) {
        throw new AppError('BUSY', '任务队列已满，请稍后再试', 429)
      }

      const fileNameTemplate = validateFileNameTemplates(request.body.fileNameTemplate)
      const job = createJob(text, adapter, request.body.maxHeight, fileNameTemplate)
      enqueue(job)
      return reply.code(202).send({ job: toPublicJob(job) })
    }
  )

  app.get<{ Params: { id: string } }>('/api/jobs/:id', async (request) => {
    const job = getJob(request.params.id)
    if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)
    return { job: toPublicJob(job) }
  })

  app.put<{
    Params: { id: string }
    Body: { fileNameTemplate?: { video?: string; images?: string; live?: string } }
  }>(
    '/api/jobs/:id/file-names',
    {
      schema: {
        params: {
          type: 'object',
          required: ['id'],
          properties: { id: { type: 'string' } }
        },
        body: {
          type: 'object',
          required: ['fileNameTemplate'],
          additionalProperties: false,
          properties: {
            fileNameTemplate: {
              type: 'object',
              additionalProperties: false,
              properties: {
                video: { type: 'string', maxLength: 200 },
                images: { type: 'string', maxLength: 200 },
                live: { type: 'string', maxLength: 200 }
              }
            }
          }
        }
      }
    },
    async (request) => {
      const job = getJob(request.params.id)
      if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)
      const templates = validateFileNameTemplates(request.body.fileNameTemplate)
      await updateJobFileNameTemplate(job, templates)
      return { job: toPublicJob(job) }
    }
  )

  app.get<{ Params: { id: string } }>('/api/jobs/:id/events', async (request, reply) => {
    const job = getJob(request.params.id)
    if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)

    const stream = new PassThrough()
    let finished = false
    let heartbeat: ReturnType<typeof setInterval> | null = null
    let unsubscribe: (() => void) | null = null

    const cleanup = () => {
      finished = true
      if (heartbeat) {
        clearInterval(heartbeat)
        heartbeat = null
      }
      unsubscribe?.()
      unsubscribe = null
    }
    const finish = () => {
      if (finished) return
      finished = true
      cleanup()
      stream.end()
    }
    const write = (event: unknown) => {
      if (finished) return
      stream.write(`${JSON.stringify(event)}\n`)
    }

    unsubscribe = subscribeJob(job.id, (event) => {
      write(event)
      if ('removed' in event) finish()
      if ('job' in event && ['ready', 'failed', 'canceled'].includes(event.job.status)) finish()
    })

    if (!finished) {
      heartbeat = setInterval(() => {
        if (finished) return
        stream.write('\n')
      }, 15_000)
      heartbeat.unref()
    }

    request.raw.on('close', cleanup)
    stream.on('close', cleanup)

    reply.header('content-type', 'application/x-ndjson; charset=utf-8')
    reply.header('cache-control', 'no-cache, no-transform')
    reply.header('x-accel-buffering', 'no')
    return reply.send(stream)
  })

  app.delete<{ Params: { id: string } }>('/api/jobs/:id', async (request, reply) => {
    const job = getJob(request.params.id)
    if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)
    cancelJob(job.id)
    await removeJob(job.id)
    return reply.code(204).send()
  })

  app.get<{ Params: { id: string }; Querystring: { index?: string; token?: string } }>(
    '/api/jobs/:id/file',
    async (request, reply) => {
      const job = getJob(request.params.id)
      if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)

      const provided = request.query.token ?? bearerOf(request.headers.authorization)
      if (!safeEqual(provided, job.fileToken) && !safeEqual(provided, options.token)) {
        throw new AppError('UNAUTHORIZED', '下载链接无效或已过期', 401)
      }
      if (job.status !== 'ready') {
        throw new AppError('NOT_READY', '文件尚未就绪', 409)
      }

      const index = Number(request.query.index ?? '0')
      const media = job.media.find((entry) => entry.index === index)
      if (!media || media.state !== 'ready') throw new AppError('NOT_FOUND', '文件不存在', 404)

      return sendFile(reply, join(job.dir, media.fileName), media.fileName, request.headers.range)
    }
  )

  app.get<{ Params: { id: string }; Querystring: { token?: string } }>(
    '/api/jobs/:id/cover',
    async (request, reply) => {
      const job = getJob(request.params.id)
      if (!job) throw new AppError('NOT_FOUND', '任务不存在或已过期', 404)

      const provided = request.query.token ?? bearerOf(request.headers.authorization)
      if (!safeEqual(provided, job.fileToken) && !safeEqual(provided, options.token)) {
        throw new AppError('UNAUTHORIZED', '下载链接无效或已过期', 401)
      }
      if (job.status !== 'ready' || !job.cover || job.cover.state !== 'ready') {
        throw new AppError('NOT_FOUND', '文件不存在', 404)
      }

      return sendFile(
        reply,
        join(job.dir, job.cover.fileName),
        job.cover.fileName,
        request.headers.range
      )
    }
  )

  return app
}
