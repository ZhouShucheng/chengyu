import { spawn } from 'node:child_process'
import { mkdir, readFile } from 'node:fs/promises'
import { createServer } from 'node:http'
import { chromium } from 'playwright'

const BASE_URL = process.env.SMOKE_URL ?? 'http://127.0.0.1:4173'
const SHOT_DIR = process.env.SMOKE_SHOT_DIR ?? '/tmp/opencode'
const PREVIEW_PORT = new URL(BASE_URL).port || '4173'

const BOOKMARKS_HTML = `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE>
<H1>Bookmarks</H1>
<DL><p>
    <DT><H3>工作</H3>
    <DL><p>
        <DT><A HREF="https://example.com/a">示例 A</A>
        <DT><A HREF="https://example.com/b">示例 B</A>
    </DL><p>
    <DT><A HREF="https://example.com/root">根书签</A>
</DL><p>`

const BOOKMARKS_WITH_NEW_HTML = `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE>
<H1>Bookmarks</H1>
<DL><p>
    <DT><H3>工作</H3>
    <DL><p>
        <DT><A HREF="https://example.com/a">示例 A</A>
        <DT><A HREF="https://example.com/b">示例 B</A>
        <DT><A HREF="https://example.com/d">示例 D</A>
    </DL><p>
    <DT><A HREF="https://example.com/root">根书签</A>
    <DT><A HREF="https://example.com/c">示例 C</A>
</DL><p>`

const BATCH_IMPORT_A_HTML = `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE>
<H1>Bookmarks</H1>
<DL><p>
    <DT><H3>批量甲</H3>
    <DL><p>
        <DT><A HREF="https://batch.example.com/a">批量书签 A</A>
    </DL><p>
    <DT><A HREF="https://batch.example.com/root">批量根书签</A>
</DL><p>`

const BATCH_IMPORT_B_HTML = `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE>
<H1>Bookmarks</H1>
<DL><p>
    <DT><H3>批量乙</H3>
    <DL><p>
        <DT><A HREF="https://batch.example.com/b">批量书签 B</A>
    </DL><p>
    <DT><H3>批量甲</H3>
    <DL><p>
        <DT><A HREF="https://batch.example.com/a">批量书签 A</A>
        <DT><A HREF="https://batch.example.com/a2">批量书签 A2</A>
    </DL><p>
</DL><p>`

const BATCH_IMPORT_C_HTML = `<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE>
<H1>Bookmarks</H1>
<DL><p>
    <DT><H3>批量丙</H3>
    <DL><p>
        <DT><A HREF="https://batch.example.com/c">批量书签 C</A>
    </DL><p>
</DL><p>`

const MEDIA_MOCK_TOKEN = 'smoke-token'
const authMock = { signedIn: false, email: '', rev: 0, data: null }
const mediaMock = {
  deletes: 0,
  mode: 'video',
  readyAt: 0,
  slow: false,
  offline: false,
  thirdParty: false,
  maxHeight: null,
  qualityFallback: false,
  fileNameTemplate: null,
  eventsBroken: false,
  eventConnections: 0,
  resolveCalls: 0,
  directCalls: 0,
  credentials: { douyin: false, kuaishou: false, bilibili: false }
}
const LONG_TITLE =
  '这是一个非常长的标题用于测试展开按钮和完整文案复制，包含很多内容，确保在窄屏和桌面都会被截断，需要点击展开才能看到全部文字。后面还有更多补充说明：海边日落、城市夜景、雨后晚霞、旅行记录和拍摄花絮。'
const IMAGE_ARCHIVE_BASE = '抖音_测试作者_冒烟测试图文_20261204_1080×1920'
const MOCK_COVER =
  "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='300' height='400'%3E%3Crect width='300' height='400' fill='%236366f1'/%3E%3C/svg%3E"
let mediaMockServer = null
let MEDIA_MOCK_URL = ''

function mockMediaJob() {
  const now = Date.now()
  const ready = mediaMock.readyAt > 0 && now >= mediaMock.readyAt
  const downloading = mediaMock.readyAt > 0 && !ready && now >= mediaMock.readyAt - 1100
  const status = ready ? 'ready' : downloading ? 'downloading' : 'queued'
  const media =
    mediaMock.mode === 'live' || mediaMock.mode === 'live-third-party'
      ? [
          {
            index: 0,
            kind: 'image',
            label: '1660×2142',
            fileName: '冒烟实况_1.webp',
            size: 2048,
            state: 'ready',
            url: '/api/jobs/job_mock/file?index=0&token=file-token'
          },
          {
            index: 1,
            kind: 'video',
            label: '实况动图 1',
            fileName: '冒烟实况_live1.mp4',
            size: 1048576,
            state: 'ready',
            url: '/api/jobs/job_mock/file?index=1&token=file-token'
          },
          {
            index: 2,
            kind: 'audio',
            label: '音频（AAC_抽轨）',
            fileName: '冒烟实况_live1_音频.m4a',
            size: 32768,
            state: 'ready',
            url: '/api/jobs/job_mock/file?index=2&token=file-token'
          }
        ]
      : mediaMock.mode === 'live-unavailable'
        ? [
            {
              index: 0,
              kind: 'image',
              label: '1660×2142',
              fileName: '冒烟实况_1.webp',
              size: 2048,
              state: 'ready',
              url: '/api/jobs/job_mock/file?index=0&token=file-token'
            }
          ]
        : mediaMock.mode === 'images'
          ? [
              {
                index: 0,
                kind: 'image',
                label: '图片 1',
                fileName: '冒烟图片_1.webp',
                size: 2048,
                state: 'ready',
                url: '/api/jobs/job_mock/file?index=0&token=file-token'
              },
              {
                index: 1,
                kind: 'image',
                label: '图片 2',
                fileName: '冒烟图片_2.webp',
                size: 4096,
                state: 'ready',
                url: '/api/jobs/job_mock/file?index=1&token=file-token'
              }
            ]
          : mediaMock.mode === 'audio'
            ? [
                {
                  index: 0,
                  kind: 'video',
                  label: '720×922',
                  fileName: '冒烟测试视频_720×922.mp4',
                  size: 1048576,
                  state: 'ready',
                  url: '/api/jobs/job_mock/file?index=0&token=file-token'
                },
                {
                  index: 1,
                  kind: 'audio',
                  label: '音频（AAC_抽轨）',
                  fileName: '冒烟测试视频_音频.m4a',
                  size: 65536,
                  state: 'ready',
                  url: '/api/jobs/job_mock/file?index=1&token=file-token'
                }
              ]
            : [
                {
                  index: 0,
                  kind: 'video',
                  label: '720×922',
                  fileName: '冒烟测试视频_720×922.mp4',
                  size: 1048576,
                  state: 'ready',
                  url: '/api/jobs/job_mock/file?index=0&token=file-token'
                }
              ]

  return {
    id: 'job_mock',
    status,
    progress: ready ? 100 : downloading ? 42 : 0,
    createdAt: Date.now() - 5000,
    updatedAt: Date.now(),
    error: null,
    result: ready
      ? {
          platform: 'douyin',
          kind:
            mediaMock.mode === 'live' || mediaMock.mode === 'live-third-party'
              ? 'live'
              : mediaMock.mode === 'live-unavailable'
                ? 'images'
                : mediaMock.mode === 'audio'
                  ? 'video'
                  : mediaMock.mode === 'long-title'
                    ? 'video'
                    : mediaMock.mode,
          title:
            mediaMock.mode === 'images'
              ? '冒烟测试图文'
              : mediaMock.mode === 'audio'
                ? '冒烟测试音频'
                : mediaMock.mode === 'long-title'
                  ? LONG_TITLE
                  : mediaMock.mode.startsWith('live')
                    ? '冒烟测试实况'
                    : '冒烟测试视频',
          desc: '',
          author: '测试作者',
          cover: MOCK_COVER,
          durationMs: mediaMock.mode === 'images' ? undefined : 65000,
          live: mediaMock.mode.startsWith('live')
            ? {
                detected: true,
                motionAvailable: mediaMock.mode !== 'live-unavailable',
                provider: mediaMock.mode === 'live-third-party' ? 'third-party' : undefined,
                reason: mediaMock.mode === 'live-unavailable' ? 'NO_CREDENTIAL' : undefined
              }
            : undefined,
          qualityNotice: mediaMock.qualityFallback
            ? { code: 'HIGHER_CAP_FALLBACK', maxHeight: 2160 }
            : undefined,
          archiveBase: mediaMock.mode === 'images' ? IMAGE_ARCHIVE_BASE : null,
          media,
          coverDownload:
            mediaMock.mode === 'images'
              ? null
              : {
                  fileName: '冒烟封面.webp',
                  size: 2048,
                  state: 'ready',
                  source: mediaMock.mode.startsWith('live') ? 'frame' : 'origin',
                  width: mediaMock.mode.startsWith('live') ? 720 : 1080,
                  height: mediaMock.mode.startsWith('live') ? 922 : 1384,
                  url: '/api/jobs/job_mock/cover?token=file-token'
                }
        }
      : null
  }
}

async function startMediaMock() {
  const server = createServer(async (request, response) => {
    const origin = request.headers.origin
    const cors = {
      ...(origin
        ? {
            'access-control-allow-origin': origin,
            'access-control-allow-credentials': 'true',
            vary: 'origin'
          }
        : {}),
      'access-control-allow-headers': 'authorization, content-type',
      'access-control-allow-methods': 'GET, POST, PUT, DELETE, OPTIONS'
    }
    const sendJson = (status, body) => {
      response.writeHead(status, { 'content-type': 'application/json', ...cors })
      response.end(JSON.stringify(body))
    }

    if (request.method === 'OPTIONS') {
      response.writeHead(204, cors)
      response.end()
      return
    }

    const url = new URL(request.url ?? '/', 'http://127.0.0.1')

    if (url.pathname === '/health') {
      if (mediaMock.offline) {
        sendJson(503, { ok: false })
        return
      }
      sendJson(200, { ok: true, version: '0.1.0-mock', platforms: ['douyin'], uptimeSeconds: 1 })
      return
    }
    if (url.pathname === '/api/config') {
      sendJson(200, {
        platforms: ['douyin', 'kuaishou', 'bilibili'],
        maxFileMb: 512,
        jobTtlMinutes: 60,
        serverDownload: true,
        authEnabled: true,
        version: '0.1.0-mock'
      })
      return
    }
    if (url.pathname === '/api/auth/me') {
      if (!authMock.signedIn) {
        sendJson(401, { error: { code: 'UNAUTHORIZED', message: '请先登录' } })
        return
      }
      sendJson(200, { user: { id: 'u1', email: authMock.email, scope: 'web' } })
      return
    }
    if (url.pathname === '/api/auth/login' || url.pathname === '/api/auth/register') {
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      let body
      try {
        body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
      } catch {
        body = {}
      }
      authMock.signedIn = true
      authMock.email = String(body.email ?? 'smoke@example.com')
      response.setHeader('set-cookie', 'smoke_sid=1; Path=/; SameSite=Lax')
      sendJson(200, {
        user: { id: 'u1', email: authMock.email, scope: 'web' },
        token: 'smoke-session',
        expiresAt: Date.now() + 60_000
      })
      return
    }
    if (url.pathname === '/api/auth/logout') {
      authMock.signedIn = false
      response.setHeader('set-cookie', 'smoke_sid=; Path=/; Max-Age=0')
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname === '/api/sync/bookmarks') {
      if (!authMock.signedIn) {
        sendJson(401, { error: { code: 'UNAUTHORIZED', message: '请先登录' } })
        return
      }
      if (request.method === 'GET') {
        sendJson(200, { rev: authMock.rev, data: authMock.data, updatedAt: Date.now() })
        return
      }
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      let body
      try {
        body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
      } catch {
        body = {}
      }
      if (Number(body.baseRev) !== authMock.rev) {
        sendJson(409, {
          error: { code: 'SYNC_CONFLICT', message: '另一台设备有更新' },
          rev: authMock.rev
        })
        return
      }
      authMock.data = body.data
      authMock.rev += 1
      sendJson(200, { rev: authMock.rev, updatedAt: Date.now() })
      return
    }
    if (url.pathname === '/api/sync/credentials') {
      sendJson(403, { error: { code: 'UNAUTHORIZED', message: '该接口仅对 App 开放' } })
      return
    }
    if (url.pathname === '/__state') {
      sendJson(200, {
        deletes: mediaMock.deletes,
        maxHeight: mediaMock.maxHeight,
        fileNameTemplate: mediaMock.fileNameTemplate,
        eventConnections: mediaMock.eventConnections,
        resolveCalls: mediaMock.resolveCalls,
        directCalls: mediaMock.directCalls,
        authRev: authMock.rev,
        authSignedIn: authMock.signedIn,
        authBookmarkCount: Array.isArray(authMock.data?.root?.children)
          ? authMock.data.root.children.length
          : 0
      })
      return
    }
    if (url.pathname === '/api/credentials' && request.method === 'GET') {
      sendJson(200, {
        credentials: [
          {
            platform: 'douyin',
            configured: mediaMock.credentials.douyin,
            updatedAt: mediaMock.credentials.douyin ? Date.now() : null,
            source: mediaMock.credentials.douyin ? 'file' : null
          },
          {
            platform: 'kuaishou',
            configured: mediaMock.credentials.kuaishou,
            updatedAt: mediaMock.credentials.kuaishou ? Date.now() : null,
            source: mediaMock.credentials.kuaishou ? 'file' : null
          },
          {
            platform: 'bilibili',
            configured: mediaMock.credentials.bilibili,
            updatedAt: mediaMock.credentials.bilibili ? Date.now() : null,
            source: mediaMock.credentials.bilibili ? 'file' : null
          }
        ]
      })
      return
    }
    if (url.pathname === '/api/credentials' && request.method === 'PUT') {
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      try {
        const body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
        if (
          body.platform === 'douyin' ||
          body.platform === 'kuaishou' ||
          body.platform === 'bilibili'
        ) {
          mediaMock.credentials[body.platform] = true
        }
      } catch {
        // mock 忽略坏请求体
      }
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname.startsWith('/api/credentials/') && request.method === 'DELETE') {
      const platform = url.pathname.split('/').pop()
      if (platform === 'douyin' || platform === 'kuaishou' || platform === 'bilibili') {
        mediaMock.credentials[platform] = false
      }
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname === '/api/third-party' && request.method === 'GET') {
      sendJson(200, {
        thirdParty: {
          configured: mediaMock.thirdParty,
          enabled: mediaMock.thirdParty,
          ack: mediaMock.thirdParty,
          host: mediaMock.thirdParty ? 'api.example.com' : null,
          updatedAt: mediaMock.thirdParty ? Date.now() : null,
          source: mediaMock.thirdParty ? 'file' : null
        }
      })
      return
    }
    if (url.pathname === '/api/third-party' && request.method === 'PUT') {
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      try {
        const body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
        mediaMock.thirdParty = Boolean(body.enabled && body.ack)
      } catch {
        mediaMock.thirdParty = false
      }
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname === '/api/third-party' && request.method === 'DELETE') {
      mediaMock.thirdParty = false
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname === '/api/direct' && request.method === 'POST') {
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      const body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
      const text = String(body.text ?? '')
      mediaMock.directCalls += 1
      const fileUrl = `${MEDIA_MOCK_URL}/api/direct/file?token=file-token`

      if (text.includes('直链图文')) {
        sendJson(200, {
          result: {
            platform: 'douyin',
            kind: 'images',
            title: '冒烟测试图文直链',
            author: '测试作者',
            cover: MOCK_COVER,
            archiveBase: '抖音_测试作者_冒烟测试图文直链',
            notices: [],
            items: [1, 2, 3].map((value, index) => ({
              index,
              kind: 'image',
              label: '1080×1920',
              fileName: `冒烟直链_${value}.jpg`,
              size: 64,
              url: MOCK_COVER,
              fetchUrl: MOCK_COVER
            }))
          }
        })
        return
      }

      sendJson(200, {
        result: {
          platform: 'douyin',
          kind: 'video',
          title: '冒烟测试直链视频',
          author: '测试作者',
          cover: MOCK_COVER,
          durationMs: 12_000,
          notices: ['B 站 1080P 及以上需要完整版软件合流下载'],
          items: [
            {
              index: 0,
              kind: 'video',
              label: '1080p',
              fileName: '冒烟直链.mp4',
              size: 11,
              url: fileUrl,
              fetchUrl: fileUrl
            },
            {
              index: 1,
              kind: 'audio',
              label: '音频（AAC_抽轨）',
              fileName: '冒烟直链_音频.m4a',
              reason: 'AUDIO_REQUIRES_FFMPEG'
            }
          ]
        }
      })
      return
    }
    if (url.pathname === '/api/direct/file') {
      const body = Buffer.from('mock-direct')
      response.writeHead(200, {
        'content-type': 'video/mp4',
        'content-length': String(body.length),
        ...cors
      })
      response.end(body)
      return
    }
    if (url.pathname === '/api/resolve' && request.method === 'POST') {
      mediaMock.resolveCalls += 1
      const chunks = []
      for await (const chunk of request) chunks.push(chunk)
      const body = JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')
      const text = String(body.text ?? '')
      mediaMock.maxHeight = typeof body.maxHeight === 'number' ? body.maxHeight : null
      mediaMock.fileNameTemplate = body.fileNameTemplate ?? null
      mediaMock.qualityFallback = text.includes('画质兜底')
      mediaMock.eventsBroken = text.includes('事件降级')
      if (text.includes('低画质')) {
        sendJson(422, {
          error: {
            code: 'QUALITY_NOT_AVAILABLE',
            message: '没有这个低档位的画质，请选择更高档画质或默认',
            action: 'open-quality-settings',
            retryable: false,
            hint: '把画质上限调到更高档，或选择「最高」。'
          }
        })
        return
      }
      if (text.includes('bad')) {
        sendJson(400, {
          error: {
            code: 'UNSUPPORTED_PLATFORM',
            message: '暂不支持这个平台或链接格式，请确认是抖音 / 快手分享链接',
            action: 'none',
            retryable: false
          }
        })
        return
      }
      mediaMock.mode = text.includes('第三方实况')
        ? 'live-third-party'
        : text.includes('实况不可用')
          ? 'live-unavailable'
          : text.includes('实况')
            ? 'live'
            : text.includes('长标题')
              ? 'long-title'
              : text.includes('音频')
                ? 'audio'
                : text.includes('图文')
                  ? 'images'
                  : 'video'
      mediaMock.slow = text.includes('慢解析')
      mediaMock.readyAt = Date.now() + (mediaMock.slow ? 20_000 : 1600)
      sendJson(202, { job: mockMediaJob() })
      return
    }
    if (url.pathname === '/api/jobs/job_mock/events') {
      if (mediaMock.eventsBroken) {
        sendJson(500, { error: { code: 'INTERNAL', message: 'mock 事件流不可用' } })
        return
      }
      mediaMock.eventConnections += 1
      response.writeHead(200, {
        'content-type': 'application/x-ndjson; charset=utf-8',
        'cache-control': 'no-cache, no-transform',
        connection: 'keep-alive',
        ...cors
      })
      let closed = false
      let timer = null
      const send = () => {
        if (closed) return
        const job = mockMediaJob()
        response.write(JSON.stringify({ job }) + '\n')
        if (['ready', 'failed', 'canceled'].includes(job.status)) {
          closed = true
          if (timer) clearInterval(timer)
          response.end()
        }
      }
      send()
      timer = setInterval(send, 200)
      request.on('close', () => {
        closed = true
        if (timer) clearInterval(timer)
      })
      return
    }
    if (url.pathname === '/api/jobs/job_mock' && request.method === 'GET') {
      sendJson(200, { job: mockMediaJob() })
      return
    }
    if (url.pathname === '/api/jobs/job_mock' && request.method === 'DELETE') {
      mediaMock.deletes += 1
      mediaMock.readyAt = 0
      response.writeHead(204, cors)
      response.end()
      return
    }
    if (url.pathname === '/api/jobs/job_mock/file' && request.method === 'GET') {
      response.writeHead(200, {
        'content-type': 'video/mp4',
        'content-disposition': 'attachment; filename="mock.mp4"',
        ...cors
      })
      response.end('mock')
      return
    }

    sendJson(404, { error: { code: 'NOT_FOUND', message: 'mock not found' } })
  })

  await new Promise((resolve, reject) => {
    server.once('error', reject)
    server.listen(0, '127.0.0.1', resolve)
  })
  const address = server.address()
  const port = typeof address === 'object' && address ? address.port : 0
  MEDIA_MOCK_URL = `http://127.0.0.1:${port}`
  mediaMockServer = server
}

function stopMediaMock() {
  mediaMockServer?.close()
  mediaMockServer = null
}

let preview = null

async function isUp() {
  try {
    const response = await fetch(BASE_URL, { signal: AbortSignal.timeout(1500) })
    return response.ok
  } catch {
    return false
  }
}

async function ensurePreview() {
  if (await isUp()) return

  console.log('预览服务未运行，正在启动 vite preview…')
  preview = spawn(
    'pnpm',
    ['exec', 'vite', 'preview', '--host', '127.0.0.1', '--port', PREVIEW_PORT, '--strictPort'],
    { stdio: 'ignore' }
  )

  const deadline = Date.now() + 30_000
  while (Date.now() < deadline) {
    if (await isUp()) return
    await new Promise((resolve) => setTimeout(resolve, 500))
  }

  throw new Error('预览服务启动超时，请先执行 pnpm build')
}

function assert(condition, message) {
  if (!condition) throw new Error(message)
}

function textOf(value) {
  return JSON.stringify(value)
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')
}

const moveTreeRow = (dialog, title) =>
  dialog.locator('.move-tree-row').filter({
    has: page.locator('.move-tree-title', { hasText: new RegExp(`^${escapeRegExp(title)}$`) })
  })

await ensurePreview()
await startMediaMock()
await mkdir(SHOT_DIR, { recursive: true })

const browser = await chromium.launch({
  headless: true,
  args: ['--no-sandbox', '--disable-dev-shm-usage']
})

const page = await browser.newPage({ viewport: { width: 1280, height: 900 } })
const consoleErrors = []
let ignoreExpectedHttpErrors = false

page.on('console', (message) => {
  if (message.type() !== 'error') return
  const text = message.text()
  if (
    ignoreExpectedHttpErrors &&
    /Failed to load resource: the server responded with a status of (400|422|500|503)/.test(text)
  ) {
    return
  }
  consoleErrors.push(text)
})
page.on('pageerror', (error) => consoleErrors.push(error.message))

try {
  await page.goto(BASE_URL, { waitUntil: 'load' })
  await page.getByRole('heading', { name: '常用小工具，打开即用' }).waitFor()
  assert((await page.title()) === '成屿', `首页标题异常：${await page.title()}`)
  const jsonCard = page.getByRole('link', { name: /JSON 格式化/ })
  const bookmarksCard = page.getByRole('link', { name: /书签管理/ })
  assert((await jsonCard.count()) === 1, '首页没有 JSON 工具卡片')
  assert((await bookmarksCard.count()) === 1, '首页没有书签工具卡片')
  assert(
    (await jsonCard.getAttribute('href')) === '#/json',
    `JSON 卡片链接异常：${await jsonCard.getAttribute('href')}`
  )
  assert(
    (await bookmarksCard.getAttribute('href')) === '#/bookmarks',
    `书签卡片链接异常：${await bookmarksCard.getAttribute('href')}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-home.png`, fullPage: true })
  console.log('✓ 首页加载，工具卡片正常')
  console.log(`  首页截图：${SHOT_DIR}/smoke-home.png`)

  await jsonCard.click()
  await page.getByRole('heading', { level: 1, name: 'JSON 格式化' }).waitFor()
  assert((await page.title()).includes('JSON 格式化'), `工具页标题异常：${await page.title()}`)
  assert(
    (await page.getByRole('link', { name: '全部工具' }).count()) === 1,
    '工具页缺少返回首页链接'
  )
  console.log('✓ 进入 JSON 工具页')

  const input = page.getByLabel('JSON 输入')
  const output = page.getByLabel('JSON 输出')
  const status = page.getByRole('status')
  const formatButton = page.getByRole('button', { name: '格式化', exact: true })
  const minifyButton = page.getByRole('button', { name: '压缩', exact: true })
  const validateButton = page.getByRole('button', { name: '校验', exact: true })
  const sampleButton = page.getByRole('button', { name: '示例', exact: true })

  await input.fill('{"b":2,"a":{"d":4,"c":3}}')
  await page.getByRole('checkbox', { name: '按键名排序' }).check()
  await formatButton.click()

  await output.waitFor()
  const formatted = await output.textContent()
  assert(
    formatted === '{\n  "a": {\n    "c": 3,\n    "d": 4\n  },\n  "b": 2\n}',
    `格式化/排序结果不正确：${textOf(formatted)}`
  )
  assert((await status.textContent()).includes('格式化完成'), '状态条没有显示格式化完成')
  assert((await formatButton.getAttribute('aria-pressed')) === 'true', '格式化按钮没有高亮')
  assert((await minifyButton.getAttribute('aria-pressed')) === 'false', '压缩按钮不应高亮')
  console.log('✓ 格式化 + 按键名排序，格式化按钮高亮')

  await minifyButton.click()
  const minified = await output.textContent()
  assert(minified === '{"b":2,"a":{"d":4,"c":3}}', `压缩结果不正确：${textOf(minified)}`)
  assert((await minifyButton.getAttribute('aria-pressed')) === 'true', '压缩按钮没有高亮')
  assert((await formatButton.getAttribute('aria-pressed')) === 'false', '格式化按钮不应再高亮')
  console.log('✓ 压缩，高亮切到压缩')

  await input.fill('{\n  "a": 1,\n  "b": }\n')
  await validateButton.click()
  const errorStatus = await status.textContent()
  assert(errorStatus.includes('第 3 行第 8 列'), `错误定位不正确：${textOf(errorStatus)}`)
  assert((await validateButton.getAttribute('aria-pressed')) === 'true', '校验按钮没有高亮')
  assert((await minifyButton.getAttribute('aria-pressed')) === 'false', '压缩按钮不应再高亮')
  await output.waitFor({ state: 'detached' })
  console.log('✓ 错误定位 3:8，旧输出已清空，高亮切到校验')

  await page.getByRole('button', { name: '关闭提示' }).click()
  assert(
    (await status.getAttribute('class'))?.includes('status-idle'),
    '关闭提示后状态条没有回到就绪'
  )
  console.log('✓ 提示可以关闭')

  await sampleButton.click()
  await output.waitFor()
  const sample = await output.textContent()
  assert(sample.includes('"features"'), '示例内容没有出现在输出区')
  console.log('✓ 示例数据')

  await page.waitForTimeout(600)
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { name: 'JSON 格式化' }).waitFor()
  const restored = await page.getByLabel('JSON 输入').inputValue()
  assert(restored.includes('"features"'), '刷新后草稿没有恢复')
  console.log('✓ 刷新后草稿恢复')

  const themeButton = page.getByRole('button', { name: /切换主题/ })
  const beforeTheme = await page.evaluate(() => localStorage.getItem('json-toolbox:theme'))
  await themeButton.click()
  const afterTheme = await page.evaluate(() => localStorage.getItem('json-toolbox:theme'))
  assert(afterTheme !== beforeTheme, `主题设置没有变化：${textOf(beforeTheme)}`)
  assert(['light', 'dark'].includes(afterTheme), `主题值异常：${textOf(afterTheme)}`)
  const dataTheme = await page.evaluate(() => document.documentElement.dataset.theme)
  assert(['light', 'dark'].includes(dataTheme), `data-theme 异常：${textOf(dataTheme)}`)
  console.log(`✓ 主题切换（${beforeTheme} → ${afterTheme}，实际 ${dataTheme}）`)

  await formatButton.click()
  await page.getByLabel('JSON 输出').waitFor()
  console.log('✓ 刷新后可重新格式化')

  const sw = await page.evaluate(async () => {
    if (!('serviceWorker' in navigator)) return { supported: false }
    const registration = await Promise.race([
      navigator.serviceWorker.ready,
      new Promise((resolve) => setTimeout(() => resolve(null), 10_000))
    ])
    return {
      supported: true,
      active: Boolean(registration?.active),
      scope: registration?.scope ?? null
    }
  })
  assert(sw.supported, '浏览器不支持 Service Worker')
  assert(sw.active, 'Service Worker 未激活（离线能力不可用）')
  console.log(`✓ Service Worker 已激活：${sw.scope}`)

  await page.screenshot({ path: `${SHOT_DIR}/smoke-desktop.png`, fullPage: true })
  console.log(`  桌面截图：${SHOT_DIR}/smoke-desktop.png`)

  await page.setViewportSize({ width: 390, height: 844 })
  await page.waitForTimeout(300)

  await input.fill('{ "a": }')
  await validateButton.click()
  await page.waitForTimeout(200)
  const popup = await page.evaluate(() => {
    const layer = document.querySelector('.status-layer')
    const card = document.querySelector('.status')
    const backdrop = document.querySelector('.status-backdrop')
    if (!layer || !card) return null
    const cardRect = card.getBoundingClientRect()
    const backdropRect = backdrop?.getBoundingClientRect() ?? null
    return {
      layerPosition: getComputedStyle(layer).position,
      cardDisplay: getComputedStyle(card).display,
      cardTop: cardRect.top,
      cardBottom: cardRect.bottom,
      cardCenter: (cardRect.top + cardRect.bottom) / 2,
      hasBackdrop: Boolean(backdrop),
      backdropTop: backdropRect?.top ?? -1,
      backdropBottom: backdropRect?.bottom ?? -1,
      viewport: window.innerHeight
    }
  })
  assert(popup?.layerPosition === 'fixed', `手机端提示不是固定弹窗：${textOf(popup)}`)
  assert(popup?.hasBackdrop, '手机端提示缺少遮罩')
  assert(popup?.cardDisplay !== 'none', '手机端提示没有显示')
  assert(
    popup !== null && popup.cardTop >= 0 && popup.cardBottom <= popup.viewport,
    '手机端提示超出视口'
  )
  assert(
    popup !== null && Math.abs(popup.cardCenter - popup.viewport / 2) < popup.viewport * 0.12,
    '手机端提示没有显示在视口中央'
  )
  assert(
    popup !== null && popup.backdropTop <= 0 && popup.backdropBottom >= popup.viewport - 1,
    '遮罩没有铺满视口'
  )
  console.log('✓ 手机端提示为居中弹窗，带遮罩且位于视口内')

  await page.screenshot({ path: `${SHOT_DIR}/smoke-mobile.png` })
  console.log(`  手机截图：${SHOT_DIR}/smoke-mobile.png`)

  await page.locator('.status-backdrop').click({ position: { x: 8, y: 8 } })
  await page.waitForTimeout(100)
  const dismissed = await page.evaluate(() => ({
    idle: document.querySelector('.status')?.className.includes('status-idle') ?? false,
    backdrop: Boolean(document.querySelector('.status-backdrop'))
  }))
  assert(dismissed.idle && !dismissed.backdrop, '点击遮罩后手机端弹窗没有关闭')
  console.log('✓ 点击遮罩可关闭手机端弹窗')

  const layout = await page.evaluate(() => {
    const editors = document.querySelector('.editors')
    return {
      columns: editors ? getComputedStyle(editors).gridTemplateColumns.split(' ').length : 0,
      scrollWidth: document.documentElement.scrollWidth,
      innerWidth: window.innerWidth
    }
  })
  assert(layout.columns === 1, `手机宽度下编辑区不是单列：${layout.columns} 列`)
  assert(layout.scrollWidth <= layout.innerWidth + 1, '手机宽度出现横向滚动')
  console.log('✓ 手机宽度单列布局，无横向溢出')

  await page.locator('.brand').click()
  await page.getByRole('heading', { level: 1, name: '常用小工具，打开即用' }).waitFor()
  const homeLayout = await page.evaluate(() => ({
    scrollWidth: document.documentElement.scrollWidth,
    innerWidth: window.innerWidth
  }))
  assert(homeLayout.scrollWidth <= homeLayout.innerWidth + 1, '手机首页出现横向滚动')
  await page.screenshot({ path: `${SHOT_DIR}/smoke-home-mobile.png` })
  console.log('✓ 手机首页卡片无横向溢出')
  console.log(`  手机首页截图：${SHOT_DIR}/smoke-home-mobile.png`)

  await bookmarksCard.click()
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  assert((await page.getByText('还没有书签').count()) === 1, '书签页初始状态异常')
  console.log('✓ 进入书签管理')

  const bookmarksFile = page.locator('.bookmarks-view input[type="file"]')
  await bookmarksFile.setInputFiles({
    name: 'bookmarks.html',
    mimeType: 'text/html',
    buffer: Buffer.from(BOOKMARKS_HTML)
  })
  await page.getByRole('status').filter({ hasText: '已导入 3 个书签' }).waitFor()
  await page.waitForTimeout(200)
  const noticeOverlay = await page.evaluate(() => {
    const notice = document.querySelector('.bookmark-notice')
    const header = document.querySelector('.app-header')
    const panel = document.querySelector('.bookmark-panel')
    if (!notice || !header || !panel) return null
    const noticeRect = notice.getBoundingClientRect()
    const headerRect = header.getBoundingClientRect()
    return {
      position: getComputedStyle(notice).position,
      centerOffset: Math.abs(noticeRect.left + noticeRect.width / 2 - window.innerWidth / 2),
      top: noticeRect.top,
      bottom: noticeRect.bottom,
      headerTop: headerRect.top,
      headerBottom: headerRect.bottom,
      panelTop: panel.getBoundingClientRect().top
    }
  })
  assert(noticeOverlay?.position === 'fixed', '书签提示不是固定悬浮定位')
  assert(noticeOverlay.centerOffset < 2, `书签提示没有水平居中：${textOf(noticeOverlay)}`)
  assert(
    noticeOverlay.top < noticeOverlay.headerBottom &&
      noticeOverlay.bottom > noticeOverlay.headerTop,
    `书签提示没有覆盖在顶栏上：${textOf(noticeOverlay)}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-notice.png` })
  await page.getByRole('button', { name: '关闭提示' }).click()
  await page.waitForTimeout(40)
  const panelTopAfterDismiss = await page
    .locator('.bookmark-panel')
    .evaluate((el) => el.getBoundingClientRect().top)
  assert(
    Math.abs(panelTopAfterDismiss - noticeOverlay.panelTop) < 1,
    '提示出现或消失时页面高度发生了跳动'
  )
  console.log('✓ 书签提示悬浮在顶栏上，不占页面高度')
  let bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作', '根书签']),
    `导入后根目录顺序异常：${textOf(bookmarkNames)}`
  )
  console.log('✓ 导入浏览器书签，文件夹与顺序正确')

  await page.getByRole('button', { name: /^工作/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['示例 A', '示例 B']),
    `文件夹内容顺序异常：${textOf(bookmarkNames)}`
  )
  assert(
    (await page.getByRole('button', { name: '全部书签' }).count()) === 1,
    '文件夹里缺少面包屑返回'
  )
  console.log('✓ 进入文件夹，面包屑与内容正常')

  await bookmarksFile.setInputFiles({
    name: 'bookmarks-again.html',
    mimeType: 'text/html',
    buffer: Buffer.from(BOOKMARKS_WITH_NEW_HTML)
  })
  const importDialog = page.getByRole('dialog')
  await importDialog.waitFor()
  const importDialogText = await importDialog.textContent()
  assert(
    importDialogText.includes('发现 3 个重复书签'),
    `重复弹窗数量异常：${textOf(importDialogText)}`
  )
  assert(importDialogText.includes('还会导入 2 个新书签'), '重复弹窗没有说明新增数量')
  console.log('✓ 重复导入弹出提示，列出重复数量')

  await importDialog.getByRole('button', { name: '跳过重复项导入' }).click()
  await page.getByRole('status').filter({ hasText: '已导入 2 个书签，跳过 3 个重复项' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作', '根书签', '示例 C']),
    `跳过重复后顺序异常：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: /^工作/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['示例 A', '示例 B', '示例 D']),
    `同名文件夹没有合并书签：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: '全部书签' }).click()
  console.log('✓ 跳过重复项导入，同名文件夹合并书签且不重复建文件夹')

  const [download] = await Promise.all([
    page.waitForEvent('download'),
    page.getByRole('button', { name: '导出 HTML' }).click()
  ])
  assert(
    /^bookmarks-\d{4}-\d{2}-\d{2}\.html$/.test(download.suggestedFilename()),
    `导出文件名异常：${download.suggestedFilename()}`
  )
  const downloadPath = await download.path()
  assert(downloadPath, '导出没有生成文件')
  const exported = await readFile(downloadPath, 'utf8')
  assert(exported.includes('>工作</H3>'), '导出文件缺少文件夹')
  assert(exported.indexOf('示例 A') < exported.indexOf('示例 B'), '导出后书签顺序变化')
  assert(exported.indexOf('示例 B') < exported.indexOf('示例 D'), '导出后合并的书签丢失')
  assert(exported.indexOf('示例 D') < exported.indexOf('根书签'), '导出后根目录顺序变化')
  assert(exported.indexOf('根书签') < exported.indexOf('示例 C'), '导出后新书签顺序变化')
  console.log('✓ 导出 HTML，保留文件夹结构与排序')

  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作', '根书签', '示例 C']),
    `刷新后书签没有恢复：${textOf(bookmarkNames)}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks.png` })
  console.log('✓ 书签数据持久化')
  console.log(`  书签截图：${SHOT_DIR}/smoke-bookmarks.png`)

  await page.getByRole('button', { name: '添加书签', exact: true }).click()
  const editorDialog = page.getByRole('dialog')
  await editorDialog.getByLabel('书签名称').fill('手动书签')
  await editorDialog.getByLabel('地址').fill('example.com/manual')
  await editorDialog.getByRole('button', { name: '添加', exact: true }).click()
  await page.getByRole('status').filter({ hasText: '已添加「手动书签」' }).waitFor()
  assert(
    (await page.getByRole('link', { name: /手动书签/ }).count()) === 1,
    '手动添加的书签没有出现在列表里'
  )
  assert(
    (await page.locator('.bookmark-actions').count()) === 0,
    '普通模式下不应该显示行内操作按钮'
  )
  const manualRow = page.locator('.bookmark-row').filter({ hasText: '手动书签' })
  await manualRow.locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '修改' }).click()
  const manualEditDialog = page.getByRole('dialog')
  await manualEditDialog.getByLabel('书签名称').waitFor()
  await manualEditDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(350)
  await page.getByRole('button', { name: '管理', exact: true }).click()
  assert(
    (await page.getByRole('button', { name: /^编辑 / }).count()) === 0,
    '管理模式下仍然显示铅笔编辑按钮'
  )
  await page.getByRole('checkbox', { name: '选择 手动书签' }).check()
  await page.getByRole('button', { name: '删除选中' }).click()
  const deleteBatchDialog = page.getByRole('dialog')
  await deleteBatchDialog.getByRole('button', { name: '删除', exact: true }).click()
  await page.getByRole('status').filter({ hasText: '已删除 1 项' }).waitFor()
  assert((await page.getByRole('link', { name: /手动书签/ }).count()) === 0, '删除后书签仍在列表里')
  await page.getByRole('button', { name: '完成' }).click()
  console.log('✓ 手动添加，三点菜单修改，管理模式下批量删除书签')

  await page.getByRole('button', { name: '新建文件夹', exact: true }).click()
  const folderDialog = page.getByRole('dialog')
  await folderDialog.getByLabel('文件夹名称').fill('工作')
  await folderDialog.getByRole('button', { name: '添加', exact: true }).click()
  await folderDialog.getByText('这个位置已经有同名文件夹').waitFor()
  await folderDialog.getByRole('button', { name: '取消' }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作', '根书签', '示例 C']),
    `同名文件夹被重复创建：${textOf(bookmarkNames)}`
  )
  console.log('✓ 同一父级不能新建同名文件夹')

  await page.evaluate(() => {
    const key = 'json-toolbox:bookmarks'
    const stored = JSON.parse(localStorage.getItem(key) ?? '{}')
    const folder = stored.root.children.find((item) => item.title === '工作')
    const clone = JSON.parse(JSON.stringify(folder))
    let counter = 0
    const reassign = (item) => {
      counter += 1
      item.id = `legacy-${counter}`
      if (item.type === 'folder') item.children.forEach(reassign)
    }
    reassign(clone)
    stored.root.children.push(clone)
    localStorage.setItem(key, JSON.stringify(stored))
  })
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作', '根书签', '示例 C']),
    `旧数据里的同名文件夹没有被合并：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: /^工作/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['示例 A', '示例 B', '示例 D', '示例 A', '示例 B', '示例 D']),
    `旧同名文件夹内容没有并入：${textOf(bookmarkNames)}`
  )
  console.log('✓ 加载时合并旧数据里的同名文件夹')

  await page.getByRole('button', { name: '全部书签' }).click()
  await page.getByRole('button', { name: '管理', exact: true }).click()
  await page.getByRole('button', { name: '全选当前文件夹' }).click()
  await page.getByText('已选 3 项').waitFor()
  await page.getByRole('button', { name: '取消全选' }).click()
  await page.getByText('已选 0 项').waitFor()
  await page.getByRole('checkbox', { name: '选择 根书签' }).check()
  await page.getByText('已选 1 项').waitFor()
  await page.getByRole('checkbox', { name: '选择 示例 C' }).check()
  await page.getByText('已选 2 项').waitFor()
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-select.png` })
  await page.getByRole('button', { name: '移动到…' }).click()
  const batchDialog = page.getByRole('dialog')
  const batchMoveButton = batchDialog.getByRole('button', { name: '移动', exact: true })
  assert(await batchMoveButton.isDisabled(), '未选择目标文件夹时移动按钮应该禁用')
  assert(
    ((await batchDialog.innerText()) ?? '').includes('请选择目标文件夹'),
    '移动弹窗没有提示先选择目标文件夹'
  )
  await moveTreeRow(batchDialog, '工作').click()
  assert(
    ((await batchDialog.innerText()) ?? '').includes('目标：全部书签 / 工作'),
    '移动弹窗没有显示完整的目标路径'
  )
  assert(!(await batchMoveButton.isDisabled()), '选择了目标文件夹后移动按钮仍然禁用')
  await batchMoveButton.click()
  await page.getByRole('status').filter({ hasText: '已移动 2 项到「工作」' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['工作']),
    `批量移动后根目录异常：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: '完成' }).click()
  await page.getByRole('button', { name: /^工作/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) ===
      textOf(['示例 A', '示例 B', '示例 D', '示例 A', '示例 B', '示例 D', '根书签', '示例 C']),
    `批量移动后的文件夹内容异常：${textOf(bookmarkNames)}`
  )
  console.log('✓ 管理模式下多选、全选并批量移动书签')

  await page.getByRole('button', { name: '全部书签' }).click()

  const addBookmark = async (title, url) => {
    await page
      .locator('.bookmark-tools')
      .getByRole('button', { name: '添加书签', exact: true })
      .click()
    const dialog = page.getByRole('dialog')
    await dialog.getByLabel('书签名称').fill(title)
    await dialog.getByLabel('地址').fill(url)
    await dialog.getByRole('button', { name: '添加', exact: true }).click()
    await page
      .getByRole('status')
      .filter({ hasText: `已添加「${title}」` })
      .waitFor()
    await page.waitForTimeout(40)
  }

  const addFolder = async (title) => {
    await page
      .locator('.bookmark-tools')
      .getByRole('button', { name: '新建文件夹', exact: true })
      .click()
    const dialog = page.getByRole('dialog')
    await dialog.getByLabel('文件夹名称').fill(title)
    await dialog.getByRole('button', { name: '添加', exact: true }).click()
    await page
      .getByRole('status')
      .filter({ hasText: `已新建文件夹「${title}」` })
      .waitFor()
    await page.waitForTimeout(40)
  }

  await addFolder('测试排序')
  await page.getByRole('button', { name: /^测试排序/ }).click()
  await addBookmark('B', 'example.com/sort-b')
  await addBookmark('A', 'example.com/sort-a')
  await addBookmark('C', 'example.com/sort-c')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['C', 'A', 'B']),
    `新书签没有按默认的最新排序插入：${textOf(bookmarkNames)}`
  )

  await addFolder('Zeta')
  await addFolder('Alpha')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'C', 'A', 'B']),
    `文件夹没有按最新排序置顶：${textOf(bookmarkNames)}`
  )

  const toolLabels = (await page.locator('.bookmark-tools .btn').allTextContents()).map((text) =>
    text.trim()
  )
  assert(
    textOf(toolLabels) ===
      textOf(['新建文件夹', '添加书签', '搜索', '按最新排序', '回收站', '管理']),
    `工具栏按钮顺序异常：${textOf(toolLabels)}`
  )
  assert(
    (await page.locator('.sort-label').innerText()) === '按最新排序',
    '排序控件默认没有显示「按最新排序」'
  )

  const sortBy = async (label) => {
    await page.locator('.sort-trigger').click()
    await page.getByRole('menuitem', { name: label, exact: true }).click()
    await page.waitForTimeout(40)
  }

  const dismissNotice = async () => {
    const close = page.getByRole('button', { name: '关闭提示' })
    if ((await close.count()) > 0) await close.click()
    await page.waitForTimeout(40)
  }

  await dismissNotice()
  await sortBy('按名称排序')
  assert(
    (await page.locator('.sort-label').innerText()) === '按名称排序',
    '排序控件没有显示当前排序方式'
  )
  assert((await page.locator('.bookmark-notice').count()) === 0, '切换排序后不应再弹出提示')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'A', 'B', 'C']),
    `名称排序异常：${textOf(bookmarkNames)}`
  )

  await sortBy('按最新排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'C', 'A', 'B']),
    `最新优先排序异常：${textOf(bookmarkNames)}`
  )

  await sortBy('按最旧排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'B', 'A', 'C']),
    `最旧优先排序异常：${textOf(bookmarkNames)}`
  )
  console.log('✓ 文件夹置顶，文件夹与书签分别按名称、新到旧、旧到新排序，切换排序不弹提示')

  await page.getByRole('button', { name: '管理', exact: true }).click()
  await page.locator('.bookmark-grip').first().waitFor()
  assert(
    (await page.locator('.bookmark-grip').count()) === 5,
    '管理模式下文件夹和书签都应显示拖动把手'
  )
  assert(
    (await page.locator('.lucide-grip-horizontal-icon').count()) === 5 &&
      (await page.locator('.lucide-grip-vertical-icon').count()) === 0,
    '管理模式的拖动把手不是横排六点'
  )
  assert((await page.locator('.bookmark-chevron').count()) === 0, '管理模式下文件夹仍显示进入箭头')
  assert(
    (await page.getByRole('button', { name: '移动 Zeta' }).count()) === 0,
    '文件夹行不应再有单独的移动按钮'
  )
  assert(
    (await page.getByRole('button', { name: '删除 Zeta' }).count()) === 0,
    '文件夹行不应再有单独的删除按钮'
  )
  assert(
    (await page.locator('.bookmark-actions button').count()) === 0 &&
      (await page.locator('.lucide-pencil').count()) === 0,
    '管理模式下每行不应再有铅笔编辑按钮'
  )

  const originalViewport = page.viewportSize()
  await page.setViewportSize({ width: 390, height: 420 })
  await page.evaluate(() => window.scrollTo(0, 0))
  await page.waitForTimeout(120)
  const mobileLayout = await page.evaluate(() => {
    const rectOf = (selector) => {
      const el = document.querySelector(selector)
      if (!el) return null
      const rect = el.getBoundingClientRect()
      return { top: rect.top, bottom: rect.bottom }
    }
    return {
      tools: rectOf('.bookmark-tools'),
      dock: rectOf('.manage-dock'),
      breadcrumb: rectOf('.breadcrumb'),
      firstRow: rectOf('.bookmark-row')
    }
  })
  assert(
    mobileLayout.tools && mobileLayout.dock && mobileLayout.breadcrumb && mobileLayout.firstRow,
    `手机端布局元素缺失：${textOf(mobileLayout)}`
  )
  assert(
    mobileLayout.tools.bottom <= mobileLayout.dock.top + 1 &&
      mobileLayout.dock.bottom <= mobileLayout.breadcrumb.top + 1 &&
      mobileLayout.breadcrumb.bottom <= mobileLayout.firstRow.top + 1,
    `手机端「全部书签」路径没有紧贴第一个条目：${textOf(mobileLayout)}`
  )

  const toolBoxes = await page.locator('.bookmark-tools .btn').evaluateAll((elements) =>
    elements.map((element) => {
      const rect = element.getBoundingClientRect()
      return {
        text: (element.textContent ?? '').trim(),
        x: rect.x,
        y: rect.y,
        width: rect.width
      }
    })
  )
  assert(toolBoxes.length === 6, `手机端工具栏按钮数量异常：${textOf(toolBoxes)}`)
  const toolRowOne = toolBoxes.slice(0, 3)
  const toolRowTwo = toolBoxes.slice(3)
  assert(
    toolRowOne.every(
      (box) =>
        Math.abs(box.y - toolRowOne[0].y) < 1 && Math.abs(box.width - toolRowOne[0].width) < 1
    ) &&
      toolRowTwo.every(
        (box) =>
          Math.abs(box.y - toolRowTwo[0].y) < 1 && Math.abs(box.width - toolRowTwo[0].width) < 1
      ) &&
      toolRowTwo[0].y > toolRowOne[0].y + 1 &&
      toolRowOne[0].x < toolRowOne[1].x &&
      toolRowOne[1].x < toolRowOne[2].x,
    `手机端工具栏没有按三列两行平分：${textOf(toolBoxes)}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-mobile-manage.png` })
  console.log('✓ 手机端工具栏在上，路径在管理工具栏之后、第一个条目之前')
  const stickyDock = await page.evaluate(async () => {
    window.scrollTo(0, document.documentElement.scrollHeight)
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))
    const dock = document.querySelector('.manage-dock')
    const breadcrumb = document.querySelector('.breadcrumb')
    const header = document.querySelector('.app-header')
    if (!dock || !breadcrumb || !header) return null
    const dockRect = dock.getBoundingClientRect()
    const breadcrumbRect = breadcrumb.getBoundingClientRect()
    const headerRect = header.getBoundingClientRect()
    return {
      scrollY: window.scrollY,
      dockTop: dockRect.top,
      dockBottom: dockRect.bottom,
      breadcrumbTop: breadcrumbRect.top,
      breadcrumbBottom: breadcrumbRect.bottom,
      headerBottom: headerRect.bottom,
      viewportHeight: window.innerHeight
    }
  })
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-sticky.png` })
  await page.setViewportSize(originalViewport ?? { width: 390, height: 844 })
  await page.evaluate(() => window.scrollTo(0, 0))
  await page.waitForTimeout(120)
  assert(stickyDock && stickyDock.scrollY > 50, '页面没有滚动，无法验证置顶效果')
  assert(
    stickyDock !== null &&
      Math.abs(stickyDock.dockTop - stickyDock.headerBottom) < 2 &&
      stickyDock.dockBottom > 0,
    `管理工具栏没有吸附在顶栏下方：${textOf(stickyDock)}`
  )
  assert(
    stickyDock !== null &&
      Math.abs(stickyDock.breadcrumbTop - stickyDock.dockBottom) < 2 &&
      stickyDock.breadcrumbBottom <= stickyDock.viewportHeight,
    `路径没有紧接在管理工具栏下方并保持可见：${textOf(stickyDock)}`
  )
  console.log('✓ 管理模式工具栏和路径滚动时整体吸附在顶栏下方')
  console.log(`  置顶截图：${SHOT_DIR}/smoke-bookmarks-sticky.png`)

  const cRow = page.locator('.bookmark-row').filter({
    has: page.locator('.bookmark-name', { hasText: /^C$/ })
  })
  const bRow = page.locator('.bookmark-row').filter({
    has: page.locator('.bookmark-name', { hasText: /^B$/ })
  })
  await cRow.scrollIntoViewIfNeeded()
  await page.waitForTimeout(80)
  const cBox = await cRow.boundingBox()
  const bBox = await bRow.boundingBox()
  assert(cBox && bBox, '找不到用于拖动排序的书签行')
  await page.mouse.move(cBox.x + cBox.width / 2, cBox.y + cBox.height / 2)
  await page.mouse.down()
  await page.waitForTimeout(650)
  await page.mouse.move(bBox.x + bBox.width / 2, bBox.y + 4, { steps: 6 })
  await page.waitForTimeout(120)
  await page.mouse.up()
  await page.waitForTimeout(120)
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'C', 'B', 'A']),
    `长按拖动排序异常：${textOf(bookmarkNames)}`
  )
  console.log('✓ 管理模式长按拖动书签，只改变当前排序方式的顺序')

  await dismissNotice()
  await sortBy('按最新排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'C', 'A', 'B']),
    `拖动后切换排序影响了「按最新」的顺序：${textOf(bookmarkNames)}`
  )
  await dismissNotice()

  const alphaFolderRow = page.locator('.bookmark-row').filter({
    has: page.locator('.bookmark-name', { hasText: /^Alpha$/ })
  })
  const zetaFolderRow = page.locator('.bookmark-row').filter({
    has: page.locator('.bookmark-name', { hasText: /^Zeta$/ })
  })
  await alphaFolderRow.scrollIntoViewIfNeeded()
  await page.waitForTimeout(80)
  const alphaBox = await alphaFolderRow.boundingBox()
  const zetaBox = await zetaFolderRow.boundingBox()
  assert(alphaBox && zetaBox, '找不到用于拖动排序的文件夹行')
  await page.mouse.move(alphaBox.x + alphaBox.width / 2, alphaBox.y + alphaBox.height / 2)
  await page.mouse.down()
  await page.waitForTimeout(650)
  await page.mouse.move(zetaBox.x + zetaBox.width / 2, zetaBox.y + zetaBox.height - 4, { steps: 6 })
  await page.waitForTimeout(120)
  await page.mouse.up()
  await page.waitForTimeout(120)
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'C', 'A', 'B']),
    `长按拖动文件夹排序异常：${textOf(bookmarkNames)}`
  )
  await dismissNotice()
  console.log('✓ 管理模式下长按拖动文件夹，文件夹之间互换顺序')

  await sortBy('按名称排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'A', 'B', 'C']),
    `文件夹拖动影响了「按名称」的顺序：${textOf(bookmarkNames)}`
  )
  await dismissNotice()

  await sortBy('按最旧排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'C', 'B', 'A']),
    `切回「按最旧」没有恢复拖动后的书签顺序：${textOf(bookmarkNames)}`
  )
  await dismissNotice()

  await page.getByRole('checkbox', { name: '选择 B', exact: true }).check()
  await page.getByRole('checkbox', { name: '选择 A', exact: true }).check()
  await page.getByText('已选 2 项').waitFor()
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-manage.png` })
  await page.getByRole('button', { name: '删除选中' }).click()
  const batchDelete = page.getByRole('dialog')
  await batchDelete.getByRole('button', { name: '删除', exact: true }).click()
  await page.getByRole('status').filter({ hasText: '已删除 2 项' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'C']),
    `批量删除后内容异常：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: '完成' }).click()
  assert((await page.locator('.bookmark-actions').count()) === 0, '退出管理后仍显示行内操作按钮')
  assert((await page.locator('.bookmark-chevron').count()) > 0, '退出管理后文件夹进入箭头没有恢复')
  console.log('✓ 长按拖动调整顺序，批量删除选中书签')
  await dismissNotice()

  const mobileViewport = page.viewportSize()
  await page.setViewportSize({ width: 1280, height: 360 })
  await page.waitForTimeout(200)
  await page.evaluate(() => window.scrollTo(0, 0))
  const desktopTop = await page.evaluate(() => {
    const rectOf = (selector) => {
      const el = document.querySelector(selector)
      return el ? el.getBoundingClientRect() : null
    }
    return {
      breadcrumb: rectOf('.breadcrumb'),
      firstRow: rectOf('.bookmark-row')
    }
  })
  assert(
    desktopTop.breadcrumb && desktopTop.firstRow,
    `桌面端路径或列表缺失：${textOf(desktopTop)}`
  )
  assert(
    desktopTop.breadcrumb.bottom <= desktopTop.firstRow.top + 1,
    `桌面端「全部书签」路径没有紧贴第一个条目：${textOf(desktopTop)}`
  )

  const desktopSticky = await page.evaluate(async () => {
    window.scrollTo(0, document.documentElement.scrollHeight)
    await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))
    const breadcrumb = document.querySelector('.breadcrumb')
    const header = document.querySelector('.app-header')
    if (!breadcrumb || !header) return null
    const breadcrumbRect = breadcrumb.getBoundingClientRect()
    const headerRect = header.getBoundingClientRect()
    return {
      scrollY: window.scrollY,
      breadcrumbTop: breadcrumbRect.top,
      breadcrumbBottom: breadcrumbRect.bottom,
      headerBottom: headerRect.bottom,
      viewportHeight: window.innerHeight
    }
  })
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-sticky-plain.png` })
  assert(desktopSticky && desktopSticky.scrollY > 50, '桌面端页面没有滚动，无法验证路径吸附')
  assert(
    Math.abs(desktopSticky.breadcrumbTop - desktopSticky.headerBottom) < 2 &&
      desktopSticky.breadcrumbBottom <= desktopSticky.viewportHeight,
    `桌面端路径没有吸附在顶栏下方：${textOf(desktopSticky)}`
  )
  console.log('✓ 桌面端路径紧贴列表上方，滚动时吸附在顶栏下方')
  console.log(`  桌面置顶截图：${SHOT_DIR}/smoke-bookmarks-sticky-plain.png`)

  await page.setViewportSize(mobileViewport ?? { width: 390, height: 844 })
  await page.evaluate(() => window.scrollTo(0, 0))
  await page.waitForTimeout(120)

  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  assert(
    (await page.locator('.sort-label').innerText()) === '按最旧排序',
    '刷新后没有记住当前排序方式'
  )
  await page.getByRole('button', { name: /^测试排序/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta', 'Alpha', 'C']),
    `刷新后拖动顺序复位：${textOf(bookmarkNames)}`
  )
  await sortBy('按名称排序')
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'Zeta', 'C']),
    `刷新后「按名称」顺序异常：${textOf(bookmarkNames)}`
  )
  await dismissNotice()
  console.log('✓ 刷新后恢复当前排序方式与各排序记住的顺序')

  await page.getByRole('button', { name: '管理', exact: true }).click()
  await page.getByRole('checkbox', { name: '选择 Zeta' }).check()
  await page.getByText('已选 1 项').waitFor()
  await page.getByRole('button', { name: '移动到…' }).click()
  const folderMoveDialog = page.getByRole('dialog')
  await folderMoveDialog.locator('.move-tree').waitFor()
  assert(
    (await folderMoveDialog.locator('.move-tree-row[aria-expanded="false"]').count()) === 0,
    '移动弹窗打开时没有展开所有文件夹'
  )
  assert(
    (await moveTreeRow(folderMoveDialog, '全部书签').getAttribute('aria-expanded')) === 'true' &&
      (await moveTreeRow(folderMoveDialog, '测试排序').getAttribute('aria-expanded')) === 'true',
    '移动弹窗没有自动展开从根到当前文件夹的路径'
  )
  const blockedRow = moveTreeRow(folderMoveDialog, 'Zeta')
  assert(
    (await blockedRow.getAttribute('aria-disabled')) === 'true',
    '移动文件夹时自身在目标树里没有被标记为不可选'
  )
  assert(
    ((await blockedRow.innerText()) ?? '').includes('不可选'),
    '移动文件夹时自身没有显示「不可选」提示'
  )
  await moveTreeRow(folderMoveDialog, '测试排序').locator('.move-tree-toggle').click()
  assert(
    (await moveTreeRow(folderMoveDialog, 'Alpha').count()) === 0,
    '收起文件夹后子文件夹仍然显示在目标树里'
  )
  await moveTreeRow(folderMoveDialog, '测试排序').locator('.move-tree-toggle').click()
  assert(
    (await moveTreeRow(folderMoveDialog, 'Alpha').count()) === 1,
    '展开文件夹后没有显示子文件夹'
  )
  await moveTreeRow(folderMoveDialog, 'Alpha').click()
  assert(
    ((await folderMoveDialog.innerText()) ?? '').includes('目标：全部书签 / 测试排序 / Alpha'),
    '目标树选中后没有显示完整路径'
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-move-picker.png` })
  const tallDialog = await folderMoveDialog.boundingBox()
  const viewport = page.viewportSize()
  assert(tallDialog && viewport, '移动弹窗没有显示')
  assert(
    tallDialog.height > viewport.height * 0.8 &&
      tallDialog.y >= 0 &&
      tallDialog.y + tallDialog.height <= viewport.height,
    `手机端移动弹窗高度异常：${textOf({ tallDialog, viewport })}`
  )
  await folderMoveDialog.getByRole('button', { name: '移动', exact: true }).click()
  await page.getByRole('status').filter({ hasText: '已移动 1 项到「Alpha」' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Alpha', 'C']),
    `批量移动文件夹后内容异常：${textOf(bookmarkNames)}`
  )
  await dismissNotice()
  console.log('✓ 管理模式勾选文件夹并批量移动，目标里排除自身')

  await page.getByRole('button', { name: '完成' }).click()
  await page.getByRole('button', { name: /^Alpha/ }).click()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['Zeta']),
    `移动后的文件夹没有出现在目标里：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: '管理', exact: true }).click()
  await page.getByRole('checkbox', { name: '选择 Zeta' }).check()
  await page.getByRole('button', { name: '删除选中' }).click()
  const folderDeleteDialog = page.getByRole('dialog')
  assert(
    ((await folderDeleteDialog.textContent()) ?? '').includes('文件夹会连同里面的内容'),
    '删除文件夹时没有提示内容会一起删除'
  )
  await folderDeleteDialog.getByRole('button', { name: '删除', exact: true }).click()
  await page.getByRole('status').filter({ hasText: '已删除 1 项' }).waitFor()
  assert((await page.getByText('这个文件夹还是空的').count()) === 1, '删除文件夹后空文件夹状态异常')
  console.log('✓ 管理模式勾选文件夹并批量删除，连同内容一起删除')

  await page.evaluate(() => {
    const link = (id, title) => ({
      type: 'bookmark',
      id,
      title,
      url: `https://example.com/${id}`,
      addDate: 1_700_000_000_000
    })
    const rootChildren = [
      {
        type: 'folder',
        id: 'many',
        title: '多条目',
        addDate: 1_700_000_000_001,
        children: Array.from({ length: 15 }, (_, index) => link(`m${index}`, `多 ${index}`))
      },
      {
        type: 'folder',
        id: 'few',
        title: '少条目',
        addDate: 1_700_000_000_002,
        children: [link('f0', '少 0')]
      },
      ...Array.from({ length: 18 }, (_, index) => link(`r${index}`, `根条目 ${index}`))
    ]
    const root = { type: 'folder', id: 'root', title: '全部书签', children: rootChildren }
    localStorage.setItem('json-toolbox:bookmarks', JSON.stringify({ version: 1, root }))
  })
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  await page.setViewportSize({ width: 390, height: 844 })
  await page.waitForTimeout(200)
  await page.context().grantPermissions(['clipboard-read', 'clipboard-write'])

  const menuLabels = async () =>
    (await page.locator('.row-menu [role="menuitem"]').allTextContents()).map((text) => text.trim())

  assert(
    (await page.locator('.bookmark-more').count()) ===
      (await page.locator('.bookmark-row').count()),
    '普通模式下不是每一行都有三点按钮'
  )

  await page.evaluate(() => window.scrollTo(0, 120))
  await page.waitForTimeout(150)
  const upperMore = page.locator('.bookmark-row').first().locator('.bookmark-more')
  const upperTrigger = await upperMore.boundingBox()
  await upperMore.click()
  await page.waitForTimeout(120)
  const downMenu = await page.locator('.row-menu').boundingBox()
  assert(upperTrigger && downMenu, '上半屏的三点菜单没有弹出')
  assert(
    downMenu.y >= upperTrigger.y + upperTrigger.height - 1,
    `屏幕上半部分的三点菜单没有向下弹出：${textOf({ upperTrigger, downMenu })}`
  )
  assert(
    textOf(await menuLabels()) === textOf(['选择', '修改', '移动到…', '删除']),
    `文件夹菜单选项异常：${textOf(await menuLabels())}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-row-menu-down.png` })
  await page.keyboard.press('Escape')
  await page.waitForTimeout(80)
  assert((await page.locator('.row-menu').count()) === 0, 'Esc 没有关闭三点菜单')

  const lowerMore = page.locator('.bookmark-row').nth(7).locator('.bookmark-more')
  const lowerTrigger = await lowerMore.boundingBox()
  await lowerMore.click()
  await page.waitForTimeout(120)
  const upMenu = await page.locator('.row-menu').boundingBox()
  assert(lowerTrigger && upMenu, '下半屏的三点菜单没有弹出')
  assert(
    upMenu.y + upMenu.height <= lowerTrigger.y + 1,
    `屏幕下半部分的三点菜单没有向上弹出：${textOf({ lowerTrigger, upMenu })}`
  )
  assert((await menuLabels()).includes('复制链接'), '书签菜单缺少复制链接')
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-row-menu-up.png` })
  await page.getByRole('menuitem', { name: '选择' }).click()
  await page.waitForTimeout(250)
  assert(
    (await page.getByRole('button', { name: '退出管理' }).count()) === 1,
    '点菜单里的选择没有自动打开管理模式'
  )
  assert(
    (await page.locator('.selection-count').innerText()).includes('已选 1 项'),
    '点菜单里的选择没有选中这一项'
  )
  assert(
    (await page.locator('.bookmark-actions button').count()) === 0 &&
      (await page.locator('.lucide-pencil').count()) === 0,
    '管理模式下仍然显示铅笔编辑按钮'
  )
  assert(
    (await page.locator('.lucide-grip-horizontal-icon').count()) ===
      (await page.locator('.bookmark-row').count()),
    '管理模式的拖动把手不是横排六点'
  )

  const urlBeforeManageClick = page.url()
  await page
    .locator('.bookmark-row')
    .filter({ hasText: '多条目' })
    .locator('.bookmark-main')
    .click()
  await page.waitForTimeout(150)
  assert(
    (await page.locator('.crumb-current').innerText()) === '全部书签',
    '管理模式下点击文件夹进入了子目录'
  )
  assert(
    (await page.locator('.selection-count').innerText()).includes('已选 2 项'),
    '管理模式下点击文件夹没有切换勾选'
  )
  await page.locator('a.bookmark-main').first().click()
  await page.waitForTimeout(150)
  assert(page.url() === urlBeforeManageClick, '管理模式下点击书签打开了链接')
  assert(
    (await page.locator('.selection-count').innerText()).includes('已选 3 项'),
    '管理模式下点击书签没有切换勾选'
  )
  await page.getByRole('button', { name: '退出管理' }).click()
  await page.waitForTimeout(250)

  await lowerMore.click()
  await page.waitForTimeout(120)
  await page.getByRole('menuitem', { name: '复制链接' }).click()
  await page.getByRole('status').filter({ hasText: '链接已复制' }).waitFor()
  await page.getByRole('button', { name: '关闭提示' }).click()
  await page.waitForTimeout(400)

  await lowerMore.click()
  await page.getByRole('menuitem', { name: '修改' }).click()
  const rowEditDialog = page.getByRole('dialog')
  await rowEditDialog.getByLabel('书签名称').waitFor()
  assert(
    ((await rowEditDialog.innerText()) ?? '').includes('编辑书签'),
    '三点菜单的修改没有打开编辑弹窗'
  )
  await rowEditDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(400)

  await lowerMore.click()
  await page.getByRole('menuitem', { name: '移动到…' }).click()
  const rowMoveDialog = page.getByRole('dialog')
  assert(
    ((await rowMoveDialog.innerText()) ?? '').includes('根条目 5'),
    '三点菜单的移动到没有带上当前项'
  )
  const rowMoveButton = rowMoveDialog.getByRole('button', { name: '移动', exact: true })
  assert(await rowMoveButton.isDisabled(), '单项移动弹窗打开时移动按钮应该禁用')
  assert(
    (await rowMoveDialog.locator('.move-tree-row').count()) >= 3,
    '单项移动弹窗的目标树没有显示文件夹层级'
  )
  await rowMoveDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(400)

  await lowerMore.click()
  await page.getByRole('menuitem', { name: '删除' }).click()
  const rowDeleteDialog = page.getByRole('dialog')
  assert(
    ((await rowDeleteDialog.innerText()) ?? '').includes('根条目 5'),
    '三点菜单的删除没有带上当前项'
  )
  await rowDeleteDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(400)
  console.log('✓ 行内三点菜单按屏幕位置上下弹出，选择自动进入管理模式')

  const pinScroll = () =>
    page.evaluate(() => {
      const sticky = document.querySelector('.bookmark-sticky')
      const header = document.querySelector('.app-header')
      if (!sticky || !header) return 0
      sticky.style.position = 'static'
      const top = sticky.getBoundingClientRect().top + window.scrollY
      sticky.style.position = ''
      return Math.max(0, Math.ceil(top - header.offsetHeight))
    })

  const readSticky = () =>
    page.evaluate(() => {
      const rectOf = (selector) => {
        const el = document.querySelector(selector)
        return el ? el.getBoundingClientRect() : null
      }
      const body = document.querySelector('.bookmark-body')
      return {
        scrollY: window.scrollY,
        headerBottom: rectOf('.app-header')?.bottom ?? 0,
        stickyTop: rectOf('.bookmark-sticky')?.top ?? 0,
        breadcrumbBottom: rectOf('.breadcrumb')?.bottom ?? 0,
        firstTop: rectOf('.bookmark-row')?.top ?? 0,
        tailSpace: body ? Number.parseFloat(getComputedStyle(body).paddingBottom) : 0
      }
    })

  const folderRow = (title) =>
    page.locator('.bookmark-row').filter({
      has: page.locator('.bookmark-name', { hasText: new RegExp(`^${title}$`) })
    })

  await page.evaluate(() => window.scrollTo(0, 0))
  await page.waitForTimeout(120)
  const rootPinY = await pinScroll()
  await page.evaluate((y) => window.scrollTo(0, y), rootPinY)
  await page.waitForTimeout(150)
  let navState = await readSticky()
  assert(
    Math.abs(navState.stickyTop - navState.headerBottom) < 2,
    `根目录滚动后没有吸顶：${textOf(navState)}`
  )

  await folderRow('少条目').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  navState = await readSticky()
  assert(
    Math.abs(navState.stickyTop - navState.headerBottom) < 2,
    `进入短文件夹后路径没有保持吸顶：${textOf(navState)}`
  )
  assert(
    navState.firstTop >= navState.breadcrumbBottom - 1 &&
      navState.firstTop <= navState.headerBottom + 120,
    `短文件夹第一个条目没有紧贴路径下方：${textOf(navState)}`
  )
  assert(navState.tailSpace > 0, `短文件夹没有补足留白，无法保持吸顶：${textOf(navState)}`)
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-short-folder.png` })

  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(300)
  navState = await readSticky()
  assert(
    Math.abs(navState.scrollY - rootPinY) < 2,
    `返回根目录后没有恢复原来的滚动位置：${textOf(navState)}`
  )
  assert(
    Math.abs(navState.stickyTop - navState.headerBottom) < 2,
    `返回根目录后吸顶状态没有恢复：${textOf(navState)}`
  )
  assert(navState.tailSpace === 0, `返回根目录后仍保留多余留白：${textOf(navState)}`)
  console.log('✓ 进入短文件夹仍保持吸顶，返回父目录恢复滚动位置')

  await folderRow('多条目').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  await page.evaluate(() => window.scrollTo(0, 500))
  await page.waitForTimeout(150)
  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(300)
  navState = await readSticky()
  assert(
    Math.abs(navState.scrollY - rootPinY) < 2,
    `子文件夹里的滚动影响了父目录的显示位置：${textOf(navState)}`
  )
  assert(
    Math.abs(navState.stickyTop - navState.headerBottom) < 2,
    `子文件夹滚动后返回父目录，吸顶状态异常：${textOf(navState)}`
  )
  console.log('✓ 子文件夹滚动不影响父目录的显示位置')

  await page.evaluate(() => window.scrollTo(0, 0))
  await page.waitForTimeout(150)
  await folderRow('少条目').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  navState = await readSticky()
  assert(navState.scrollY === 0, `从顶部进入子文件夹没有从第一项开始：${textOf(navState)}`)
  assert(
    navState.headerBottom <= navState.firstTop,
    `从顶部进入子文件夹，第一个条目被顶栏遮住：${textOf(navState)}`
  )
  assert(navState.tailSpace === 0, `从顶部进入子文件夹时多留了空白：${textOf(navState)}`)

  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(300)
  await page.setViewportSize({ width: 1280, height: 500 })
  await page.waitForTimeout(200)
  await page.evaluate(() => window.scrollTo(0, 0))
  const desktopPinY = await pinScroll()
  await page.evaluate((y) => window.scrollTo(0, y), desktopPinY)
  await page.waitForTimeout(150)
  await folderRow('少条目').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  navState = await readSticky()
  assert(
    Math.abs(navState.stickyTop - navState.headerBottom) < 2,
    `桌面端进入短文件夹后路径没有保持吸顶：${textOf(navState)}`
  )
  console.log('✓ 桌面端进入短文件夹同样保持路径吸顶')

  await page.setViewportSize({ width: 390, height: 844 })
  await page.evaluate(() => {
    const link = (id, title, url) => ({
      type: 'bookmark',
      id,
      title,
      url,
      addDate: 1_700_000_000_000
    })
    const folder = (id, title, children) => ({
      type: 'folder',
      id,
      title,
      addDate: 1_700_000_000_001,
      children
    })
    const root = folder('root', '全部书签', [
      folder('work', '工作', [
        folder('proj', '项目 A', [link('deep', '深层书签', 'https://example.com/deep?x=1')]),
        link('weekly', '周报', 'https://work.example.com/weekly')
      ]),
      link('life', '生活书签', 'https://life.example.com'),
      link('note', '项目笔记', 'https://note.example.com')
    ])
    localStorage.setItem('json-toolbox:bookmarks', JSON.stringify({ version: 1, root }))
  })
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  await page.waitForTimeout(250)
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-toolbar.png` })

  const searchButton = page.getByRole('button', { name: '搜索', exact: true })
  const openSearchDialog = async () => {
    await searchButton.click()
    const dialog = page.getByRole('dialog')
    await dialog.getByLabel('搜索书签').waitFor()
    return dialog
  }
  const searchRow = (title) =>
    page.locator('.search-result-row').filter({
      has: page.locator('.search-result-title', {
        hasText: new RegExp(`^${escapeRegExp(title)}$`)
      })
    })

  let searchDialog = await openSearchDialog()
  assert(
    ((await searchDialog.innerText()) ?? '').includes('输入关键词'),
    '搜索弹窗打开时没有显示输入提示'
  )
  assert(
    await searchDialog.getByRole('button', { name: '跳转' }).isDisabled(),
    '没有选中结果时跳转按钮应该禁用'
  )

  await searchDialog.getByLabel('搜索书签').fill('书签')
  await page.waitForTimeout(120)
  assert(
    (await page.locator('.search-summary').innerText()) === '找到 2 项',
    `书签名称搜索结果数量异常：${await page.locator('.search-summary').innerText()}`
  )
  assert(
    textOf(await page.locator('.search-result-path').allTextContents()) ===
      textOf(['全部书签 / 工作 / 项目 A', '全部书签']),
    `搜索结果没有显示所在文件夹路径：${textOf(await page.locator('.search-result-path').allTextContents())}`
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-search.png` })

  await searchDialog.getByLabel('搜索书签').fill('工作')
  await page.waitForTimeout(120)
  assert((await searchRow('工作').count()) === 1, '按文件夹名搜索没有找到文件夹')
  await searchRow('工作').locator('.bookmark-more').click()
  await page.waitForTimeout(120)
  assert(
    textOf(await menuLabels()) === textOf(['选择', '修改', '移动到…', '删除']),
    `搜索结果里的文件夹菜单异常：${textOf(await menuLabels())}`
  )
  const searchMenuZ = await page
    .locator('.row-menu')
    .evaluate((element) => getComputedStyle(element).zIndex)
  assert(Number(searchMenuZ) > 90, `搜索结果的菜单被弹窗遮住：z-index ${searchMenuZ}`)
  await page.keyboard.press('Escape')
  await page.waitForTimeout(100)

  await searchDialog.getByLabel('搜索书签').fill('work.example.com')
  await page.waitForTimeout(120)
  assert(
    (await searchRow('周报').count()) === 1 &&
      (await searchRow('周报').innerText()).includes('全部书签 / 工作'),
    '按书签链接搜索没有匹配到对应书签'
  )

  await searchDialog.getByLabel('搜索书签').fill('深层书签')
  await page.waitForTimeout(120)
  await searchRow('深层书签').locator('.bookmark-more').click()
  await page.waitForTimeout(120)
  assert((await menuLabels()).includes('复制链接'), '搜索结果里的书签菜单缺少复制链接')
  await page.getByRole('menuitem', { name: '复制链接' }).click()
  await page.waitForTimeout(250)
  assert(
    (await page.locator('.search-status').innerText()) === '链接已复制',
    '搜索弹窗里复制链接没有显示成功提示'
  )
  assert(
    (await page.evaluate(() => navigator.clipboard.readText())) === 'https://example.com/deep?x=1',
    '搜索弹窗复制链接内容异常'
  )

  await searchRow('深层书签').locator('.search-result-main').click()
  await searchRow('深层书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '修改' }).click()
  await page.waitForTimeout(350)
  assert((await page.locator('.search-picker').count()) === 1, '从搜索打开修改时搜索弹窗不应该关闭')
  const searchDialogLayer = page
    .locator('.search-picker')
    .locator('xpath=ancestor::div[contains(@class, "dialog-layer")]')
  assert(
    (await searchDialogLayer.getAttribute('aria-hidden')) === 'true' &&
      (await searchDialogLayer.getAttribute('inert')) !== null,
    '操作弹窗打开时下层搜索弹窗没有变为不可交互'
  )
  const searchEditDialog = page.getByRole('dialog', { name: '编辑书签' })
  await searchEditDialog.getByLabel('书签名称').waitFor()
  assert(
    (await searchEditDialog.getByLabel('书签名称').inputValue()) === '深层书签',
    '搜索结果的修改没有带上当前书签'
  )
  await page.keyboard.press('Escape')
  await page.waitForTimeout(350)
  assert(
    (await searchEditDialog.count()) === 0 && (await page.locator('.search-picker').count()) === 1,
    '按 Esc 应该只关闭操作弹窗，保留搜索弹窗'
  )
  assert(
    (await page.getByLabel('搜索书签').inputValue()) === '深层书签' &&
      (await page.locator('.search-result-row.is-selected').count()) === 1,
    '关闭操作弹窗后搜索关键词或选中项丢失'
  )

  await searchRow('深层书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '修改' }).click()
  await page.waitForTimeout(300)
  await page.getByRole('dialog', { name: '编辑书签' }).getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(350)
  assert(
    (await page.locator('.search-picker').count()) === 1 &&
      (await page.getByLabel('搜索书签').inputValue()) === '深层书签',
    '取消修改后没有回到原来的搜索页'
  )

  await searchRow('深层书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '移动到…' }).click()
  await page.waitForTimeout(350)
  const searchMoveDialog = page.getByRole('dialog', { name: '移动项目' })
  assert(
    ((await searchMoveDialog.innerText()) ?? '').includes('深层书签') &&
      (await page.locator('.search-picker').count()) === 1,
    '搜索结果的移动到没有带上当前书签或关闭了搜索弹窗'
  )
  await searchMoveDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(350)
  assert((await page.locator('.search-picker').count()) === 1, '取消移动后没有回到原来的搜索页')

  await searchRow('深层书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '删除' }).click()
  await page.waitForTimeout(350)
  const searchDeleteDialog = page.getByRole('dialog', { name: '删除项目' })
  assert(
    ((await searchDeleteDialog.innerText()) ?? '').includes('深层书签') &&
      (await page.locator('.search-picker').count()) === 1,
    '搜索结果的删除没有带上当前书签或关闭了搜索弹窗'
  )
  await searchDeleteDialog.getByRole('button', { name: '取消' }).click()
  await page.waitForTimeout(350)
  assert((await page.locator('.search-picker').count()) === 1, '取消删除后没有回到原来的搜索页')

  await searchDialog.getByLabel('搜索书签').fill('工作')
  await page.waitForTimeout(120)
  await searchRow('工作').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '选择' }).click()
  await page.waitForTimeout(500)
  assert(
    (await page.locator('.breadcrumb').innerText()).includes('全部书签'),
    '搜索结果的「选择」没有回到所在文件夹'
  )
  assert(
    (await page.locator('.selection-count').innerText()).includes('已选 1 项') &&
      (await page.locator('.bookmark-row.is-selected').count()) === 1,
    '搜索结果的「选择」没有选中对应文件夹'
  )
  await page.getByRole('button', { name: '退出管理' }).click()
  await page.waitForTimeout(250)

  searchDialog = await openSearchDialog()
  await searchDialog.getByLabel('搜索书签').fill('深层书签')
  await page.waitForTimeout(120)
  await searchRow('深层书签').locator('.search-result-main').click()
  assert(
    !(await searchDialog.getByRole('button', { name: '跳转' }).isDisabled()),
    '选中搜索结果后跳转按钮仍然禁用'
  )
  assert(
    ((await page.locator('.search-jump-path').innerText()) ?? '').includes(
      '全部书签 / 工作 / 项目 A'
    ),
    '搜索结果没有显示完整跳转路径'
  )
  await searchDialog.getByRole('button', { name: '跳转' }).click()
  await page.waitForTimeout(700)
  assert((await page.locator('.search-picker').count()) === 0, '跳转后搜索弹窗没有关闭')
  const jumpedBreadcrumb = await page.locator('.breadcrumb').innerText()
  assert(
    jumpedBreadcrumb.includes('工作') && jumpedBreadcrumb.includes('项目 A'),
    `书签跳转没有定位到所在文件夹：${jumpedBreadcrumb}`
  )
  const locatedRow = page.locator('.bookmark-row.is-located')
  assert(
    (await locatedRow.count()) === 1 && (await locatedRow.innerText()).includes('深层书签'),
    '书签跳转后没有高亮对应行'
  )
  const locatedBox = await locatedRow.boundingBox()
  assert(
    locatedBox && locatedBox.y >= 0 && locatedBox.y + locatedBox.height <= 844,
    `跳转后的书签不在视口内：${textOf(locatedBox)}`
  )

  searchDialog = await openSearchDialog()
  await searchDialog.getByLabel('搜索书签').fill('项目')
  await page.waitForTimeout(120)
  assert(
    textOf(await page.locator('.search-result-title').allTextContents()) ===
      textOf(['项目 A', '项目笔记']),
    `搜索结果没有把文件夹排在书签前面：${textOf(await page.locator('.search-result-title').allTextContents())}`
  )
  await searchRow('项目 A').locator('.search-result-main').click()
  assert(
    ((await page.locator('.search-jump-path').innerText()) ?? '').includes(
      '进入：全部书签 / 工作 / 项目 A'
    ),
    '文件夹搜索结果的跳转提示异常'
  )
  await searchDialog.getByRole('button', { name: '跳转' }).click()
  await page.waitForTimeout(600)
  assert(
    ((await page.locator('.breadcrumb').innerText()) ?? '').includes('项目 A') &&
      (await page.locator('.bookmark-name').allTextContents()).includes('深层书签'),
    '文件夹搜索结果跳转后没有进入该文件夹'
  )

  searchDialog = await openSearchDialog()
  await searchDialog.getByLabel('搜索书签').fill('不存在xyz')
  await page.waitForTimeout(120)
  assert(
    (await page.locator('.search-summary').innerText()) === '找到 0 项' &&
      ((await searchDialog.innerText()) ?? '').includes('没有找到匹配的内容'),
    '搜索无结果时状态异常'
  )

  await searchDialog.getByLabel('搜索书签').fill('周报')
  await page.waitForTimeout(120)
  await searchRow('周报').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '移动到…' }).click()
  const searchMoveConfirm = page.getByRole('dialog', { name: '移动项目' })
  await searchMoveConfirm.locator('.move-tree').waitFor()
  await moveTreeRow(searchMoveConfirm, '全部书签').click()
  await searchMoveConfirm.getByRole('button', { name: '移动', exact: true }).click()
  await page.waitForTimeout(450)
  assert(
    (await page.locator('.search-picker').count()) === 1 &&
      textOf(await page.locator('.search-result-path').allTextContents()) === textOf(['全部书签']),
    '移动完成后没有回到搜索页或结果路径没有更新'
  )
  assert(
    ((await page.locator('.search-status').innerText()) ?? '').includes('已移动 1 项'),
    '移动完成后搜索页没有显示操作结果'
  )

  await searchDialog.getByLabel('搜索书签').fill('生活书签')
  await page.waitForTimeout(120)
  await searchRow('生活书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '删除' }).click()
  await page
    .getByRole('dialog', { name: '删除项目' })
    .getByRole('button', { name: '删除', exact: true })
    .click()
  await page.waitForTimeout(450)
  assert(
    (await page.locator('.search-picker').count()) === 1 &&
      (await page.locator('.search-summary').innerText()) === '找到 0 项',
    '删除完成后没有回到搜索页或结果没有刷新'
  )
  assert(
    ((await page.locator('.search-status').innerText()) ?? '').includes('已删除 1 项') &&
      (await searchDialog.getByRole('button', { name: '跳转' }).isDisabled()),
    '删除完成后搜索页状态或跳转按钮异常'
  )

  await searchDialog.getByLabel('搜索书签').fill('工作')
  await page.waitForTimeout(120)
  await searchRow('工作').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '修改' }).click()
  const renameDialog = page.getByRole('dialog', { name: '重命名文件夹' })
  await renameDialog.getByLabel('文件夹名称').fill('职业')
  await renameDialog.getByRole('button', { name: '保存' }).click()
  await page.waitForTimeout(450)
  assert(
    (await page.locator('.search-picker').count()) === 1 &&
      (await page.locator('.search-summary').innerText()) === '找到 0 项',
    '改名后不再匹配的结果没有从搜索列表消失'
  )
  assert(
    ((await page.locator('.search-status').innerText()) ?? '').includes('文件夹已重命名'),
    '改名完成后搜索页没有显示操作结果'
  )

  await searchDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(250)
  console.log('✓ 搜索弹窗匹配文件夹、书签名和链接，结果可跳转并复用三点菜单')
  console.log('✓ 从搜索打开修改 / 移动 / 删除，完成或取消后仍回到原来的搜索页')

  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(300)

  const openTrashDialog = async () => {
    await page.getByRole('button', { name: '回收站', exact: true }).click()
    const dialog = page.getByRole('dialog', { name: '回收站' })
    await dialog.waitFor()
    await page.waitForTimeout(250)
    assert(
      (await page.evaluate(() => document.activeElement?.classList.contains('dialog-card'))) ===
        true,
      '打开回收站时焦点没有落在弹窗上（不应自动聚焦保留天数输入框）'
    )
    return dialog
  }
  const trashRow = (title) =>
    page.locator('.trash-row').filter({
      has: page.locator('.trash-title', {
        hasText: new RegExp(`^${escapeRegExp(title)}$`)
      })
    })
  const deleteRow = async (title) => {
    await folderRow(title).locator('.bookmark-more').click()
    await page.getByRole('menuitem', { name: '删除' }).click()
    await page
      .getByRole('dialog', { name: '删除项目' })
      .getByRole('button', { name: '删除', exact: true })
      .click()
    await page.waitForTimeout(350)
  }

  let trashDialog = await openTrashDialog()
  assert(
    (await trashRow('生活书签').count()) === 1 &&
      ((await trashRow('生活书签').innerText()) ?? '').includes('全部书签') &&
      ((await trashRow('生活书签').locator('.trash-expiry').innerText()) ?? '').includes('30 天'),
    '删除的书签没有进入回收站，或原路径 / 默认保留期限异常'
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-trash.png` })

  const retentionInput = page.getByLabel('回收站保留天数')
  await retentionInput.fill('7')
  await retentionInput.dispatchEvent('change')
  await page.waitForTimeout(250)
  assert(
    ((await page.locator('.trash-status').innerText()) ?? '').includes('7 天') &&
      ((await trashRow('生活书签').locator('.trash-expiry').innerText()) ?? '').includes('30 天'),
    '修改保留期限没有生效，或影响了已经删除的条目'
  )

  await trashRow('生活书签').getByRole('button', { name: '恢复' }).click()
  await page.waitForTimeout(350)
  assert(
    ((await page.locator('.trash-status').innerText()) ?? '').includes('已恢复 1 项') &&
      (await trashRow('生活书签').count()) === 0,
    '从回收站恢复后条目仍在回收站或状态异常'
  )
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(300)
  assert(
    (await page.locator('.bookmark-name').allTextContents()).includes('生活书签'),
    '恢复的书签没有回到全部书签'
  )

  // 清掉之前测试里删除、还留在回收站的条目
  trashDialog = await openTrashDialog()
  const remainingTrash = await page.locator('.trash-row').count()
  assert(remainingTrash >= 1, '清空回收站前应该还有之前删除的条目')
  await trashDialog.getByRole('button', { name: '清空', exact: true }).click()
  await page.waitForTimeout(250)
  const clearDialog = page.getByRole('dialog', { name: '清空回收站' })
  assert(
    ((await clearDialog.innerText()) ?? '').includes(`全部 ${remainingTrash} 项`),
    '清空回收站确认数量异常'
  )
  await clearDialog.getByRole('button', { name: '清空', exact: true }).click()
  await page.waitForTimeout(300)
  assert(
    (await page.locator('.trash-empty').count()) === 1 &&
      ((await page.locator('.trash-status').innerText()) ?? '').includes(
        `已永久删除 ${remainingTrash} 项`
      ),
    '清空回收站后仍有条目'
  )
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-trash-empty.png` })
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(250)

  await deleteRow('职业')
  trashDialog = await openTrashDialog()
  assert(
    (await trashRow('职业').count()) === 1 &&
      ((await trashRow('职业').innerText()) ?? '').includes('文件夹 · 1 个书签') &&
      ((await trashRow('职业').innerText()) ?? '').includes('全部书签'),
    '删除的文件夹没有连同内容一起进入回收站'
  )
  assert(
    ((await trashRow('职业').locator('.trash-expiry').innerText()) ?? '').includes('7 天'),
    '之后删除的条目没有使用新的保留期限'
  )
  await trashRow('职业').getByRole('button', { name: '恢复' }).click()
  await page.waitForTimeout(350)
  assert(
    ((await page.locator('.trash-status').innerText()) ?? '').includes('已恢复 1 项') &&
      (await trashRow('职业').count()) === 0,
    '从回收站恢复文件夹失败'
  )
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(300)
  await folderRow('职业').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  assert(
    (await page.locator('.bookmark-name').allTextContents()).includes('项目 A'),
    '恢复文件夹后丢失了子文件夹'
  )

  await folderRow('项目 A').locator('.bookmark-main').click()
  await page.waitForTimeout(300)
  await folderRow('深层书签').locator('.bookmark-more').click()
  await page.getByRole('menuitem', { name: '删除' }).click()
  const deleteDialog = page.getByRole('dialog', { name: '删除项目' })
  assert(
    ((await deleteDialog.innerText()) ?? '').includes('回收站'),
    '删除确认没有说明可以到回收站恢复'
  )
  await deleteDialog.getByRole('button', { name: '删除', exact: true }).click()
  await page.waitForTimeout(350)

  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(300)
  await deleteRow('职业')

  trashDialog = await openTrashDialog()
  assert(
    (await trashRow('深层书签').count()) === 1 &&
      ((await trashRow('深层书签').innerText()) ?? '').includes('全部书签 / 职业 / 项目 A'),
    '删除的书签没有记录原路径'
  )
  await trashRow('深层书签').getByRole('button', { name: '恢复' }).click()
  await page.waitForTimeout(350)
  assert(
    ((await page.locator('.trash-status').innerText()) ?? '').includes('原文件夹已不存在'),
    '原文件夹已删除时恢复没有提示回到全部书签'
  )
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(300)
  assert(
    (await page.locator('.bookmark-name').allTextContents()).includes('深层书签'),
    '原文件夹已删除时书签没有恢复到全部书签'
  )

  trashDialog = await openTrashDialog()
  await trashRow('职业').getByRole('button', { name: '永久删除' }).click()
  await page.waitForTimeout(250)
  const purgeDialog = page.getByRole('dialog', { name: '永久删除' })
  assert(
    ((await purgeDialog.innerText()) ?? '').includes('无法恢复'),
    '永久删除确认没有提示无法恢复'
  )
  await purgeDialog.getByRole('button', { name: '永久删除', exact: true }).click()
  await page.waitForTimeout(300)
  assert(
    (await trashRow('职业').count()) === 0 &&
      ((await page.locator('.trash-status').innerText()) ?? '').includes('已永久删除 1 项'),
    '永久删除后条目仍在回收站'
  )
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(250)

  await page.evaluate(() => {
    const day = 86_400_000
    localStorage.setItem(
      'json-toolbox:bookmark-trash',
      JSON.stringify({
        version: 1,
        retentionDays: 7,
        entries: [
          {
            id: 'expired',
            item: {
              type: 'bookmark',
              id: 'expired',
              title: '过期书签',
              url: 'https://expired.example.com'
            },
            parentId: 'root',
            path: ['全部书签'],
            deletedAt: Date.now() - 10 * day,
            expiresAt: Date.now() - day
          }
        ]
      })
    )
  })
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  await page.waitForTimeout(300)
  trashDialog = await openTrashDialog()
  assert(
    (await page.locator('.trash-empty').count()) === 1 &&
      (await page.locator('.trash-expiry').count()) === 0,
    '启动时没有自动清理过期条目'
  )
  await trashDialog.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(200)
  console.log('✓ 删除进入回收站，可恢复、永久删除、清空，修改期限只影响新条目，过期自动清理')

  // 批量导入：一次选择多个书签文件，跨文件同名文件夹合并、重复只导入一次
  await page.evaluate(() => localStorage.removeItem('json-toolbox:bookmarks'))
  await page.reload({ waitUntil: 'load' })
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  await page.waitForTimeout(300)
  assert((await page.getByText('还没有书签').count()) === 1, '清空书签后没有回到空状态')

  await bookmarksFile.setInputFiles([
    {
      name: 'batch-a.html',
      mimeType: 'text/html',
      buffer: Buffer.from(BATCH_IMPORT_A_HTML)
    },
    {
      name: 'batch-b.html',
      mimeType: 'text/html',
      buffer: Buffer.from(BATCH_IMPORT_B_HTML)
    }
  ])
  const batchImportDialog = page.getByRole('dialog')
  await batchImportDialog.waitFor()
  const batchDialogText = (await batchImportDialog.innerText()) ?? ''
  assert(batchDialogText.includes('发现 1 个重复书签'), `批量导入重复数量异常：${batchDialogText}`)
  assert(batchDialogText.includes('还会导入 4 个新书签'), '批量导入没有合并跨文件重复项')
  assert(batchDialogText.includes('共读取 2 个文件'), '批量导入没有说明读取的文件数')

  await batchImportDialog.getByRole('button', { name: '跳过重复项导入' }).click()
  await page
    .getByRole('status')
    .filter({ hasText: '已从 2 个文件导入 4 个书签，跳过 1 个重复项' })
    .waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['批量甲', '批量乙', '批量根书签']),
    `批量导入后根目录顺序异常：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: /^批量甲/ }).click()
  await page.waitForTimeout(250)
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    textOf(bookmarkNames) === textOf(['批量书签 A', '批量书签 A2']),
    `跨文件同名文件夹没有合并：${textOf(bookmarkNames)}`
  )
  await page.getByRole('button', { name: '全部书签' }).click()
  await page.waitForTimeout(250)
  await page.screenshot({ path: `${SHOT_DIR}/smoke-bookmarks-import-batch.png` })
  console.log('✓ 一次导入多个文件，跨文件同名文件夹合并，重复书签只导入一次')

  // 部分文件解析失败时继续导入可用文件，并在提示里说明跳过数量
  await bookmarksFile.setInputFiles([
    {
      name: 'batch-c.html',
      mimeType: 'text/html',
      buffer: Buffer.from(BATCH_IMPORT_C_HTML)
    },
    {
      name: 'broken.html',
      mimeType: 'text/html',
      buffer: Buffer.from('<html><body>没有书签</body></html>')
    }
  ])
  await page.getByRole('status').filter({ hasText: '已导入 1 个书签，1 个文件未能读取' }).waitFor()
  bookmarkNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    bookmarkNames.includes('批量丙'),
    `部分文件失败时可用文件没有导入：${textOf(bookmarkNames)}`
  )
  console.log('✓ 部分文件解析失败时继续导入可用文件，并提示未读取的文件数')

  // 视频直链：设置、直链视频、直链图文、离线提示
  await page.goto(`${BASE_URL}/#/media`)
  await page.getByRole('heading', { level: 1, name: '视频直链' }).waitFor()
  await page.locator('.media-service').getByRole('button', { name: '设置', exact: true }).click()
  const settingsDialog = page.getByRole('dialog', { name: '解析服务' })
  await settingsDialog.waitFor()
  const mediaBaseInput = settingsDialog.getByRole('textbox', { name: '服务地址' })
  await mediaBaseInput.fill(MEDIA_MOCK_URL)
  await settingsDialog.getByRole('textbox', { name: '访问 Token' }).fill(MEDIA_MOCK_TOKEN)
  assert((await settingsDialog.getByLabel('画质上限').inputValue()) === '0', '画质上限默认应为最高')
  await settingsDialog.getByLabel('画质上限').selectOption('720')
  await settingsDialog.getByRole('button', { name: '保存设置' }).click()
  await page.getByText('解析服务已连接 · v0.1.0-mock').waitFor()
  console.log('✓ 视频直链：设置服务地址与 Token 后连接成功，画质默认最高并可下调')

  // 账号与书签同步：登录后开启同步，首次上传与改动自动推送
  await page.goto(`${BASE_URL}/#/bookmarks`)
  await page.getByRole('heading', { level: 1, name: '书签管理' }).waitFor()
  await page.getByRole('button', { name: '登录或注册' }).click()
  const settingsPanel = page.getByRole('dialog', { name: '设置' })
  await settingsPanel.waitFor()
  await settingsPanel.getByRole('textbox', { name: '邮箱' }).fill('smoke@example.com')
  await settingsPanel.getByLabel('密码').fill('password123')
  await settingsPanel.locator('.account-submit').click()
  await page.getByRole('button', { name: /账号 smoke@example\.com/ }).waitFor()

  const syncSection = settingsPanel.getByRole('region', { name: '数据同步' })
  await syncSection.waitFor()
  assert(
    ((await syncSection.innerText()) ?? '').includes('smoke@example.com'),
    '同步设置没有显示当前账号'
  )
  await syncSection.getByRole('checkbox', { name: '同步书签' }).check()
  await syncSection.getByText(/已同步/).waitFor()
  const afterEnable = await (await page.request.get(`${MEDIA_MOCK_URL}/__state`)).json()
  assert(afterEnable.authRev === 1, `开启同步后没有上传书签：rev=${afterEnable.authRev}`)
  assert(afterEnable.authBookmarkCount > 0, '上传的书签内容为空')
  await settingsPanel.getByRole('button', { name: '关闭', exact: true }).click()

  await page.getByRole('button', { name: '添加书签', exact: true }).click()
  const addDialog = page.getByRole('dialog', { name: '添加书签' })
  await addDialog.getByLabel('书签名称').fill('同步测试书签')
  await addDialog.getByLabel('地址').fill('https://sync.example.com')
  await addDialog.getByRole('button', { name: '添加', exact: true }).click()
  await page.waitForTimeout(2400)
  const afterPush = await (await page.request.get(`${MEDIA_MOCK_URL}/__state`)).json()
  assert(afterPush.authRev === 2, `书签改动没有自动上传：rev=${afterPush.authRev}`)
  assert(
    afterPush.authBookmarkCount === afterEnable.authBookmarkCount + 1,
    '自动上传的书签数量不对'
  )
  console.log('✓ 账号登录与书签云同步：首次上传、改动自动推送')

  // 模拟另一台设备写入：本机再改动时进入冲突，选择用云端覆盖
  const remoteDoc = {
    version: 1,
    root: {
      id: 'root',
      title: '书签栏',
      type: 'folder',
      children: [
        {
          id: 'remote-1',
          title: '云端书签',
          type: 'bookmark',
          url: 'https://cloud.example.com'
        }
      ]
    }
  }
  const remoteWrite = await page.request.put(`${MEDIA_MOCK_URL}/api/sync/bookmarks`, {
    data: { baseRev: 2, data: remoteDoc }
  })
  assert(remoteWrite.ok(), '模拟另一台设备写入失败')

  await page.getByRole('button', { name: '添加书签', exact: true }).click()
  const conflictAddDialog = page.getByRole('dialog', { name: '添加书签' })
  await conflictAddDialog.getByLabel('书签名称').fill('冲突测试书签')
  await conflictAddDialog.getByLabel('地址').fill('https://conflict.example.com')
  await conflictAddDialog.getByRole('button', { name: '添加', exact: true }).click()
  await page.waitForTimeout(2200)

  await page.locator('.app-actions button[aria-label="设置"]').click()
  const conflictSettings = page.getByRole('dialog', { name: '设置' })
  await conflictSettings.waitFor()
  const conflictSection = conflictSettings.getByRole('region', { name: '数据同步' })
  await conflictSection.getByText(/云端已有一份书签/).waitFor()
  await conflictSection.getByRole('button', { name: '用云端覆盖本机' }).click()
  await conflictSection.getByText(/已同步/).waitFor()
  await conflictSettings.getByRole('button', { name: '关闭', exact: true }).click()
  await page.waitForTimeout(300)
  const conflictNames = await page.locator('.bookmark-name').allTextContents()
  assert(
    conflictNames.includes('云端书签'),
    `冲突选择云端后没有更新本机书签：${textOf(conflictNames)}`
  )
  assert(!conflictNames.includes('冲突测试书签'), '冲突选择云端后本机改动仍残留')
  console.log('✓ 书签同步冲突：检测到另一台设备的更新，可手动选择云端覆盖本机')

  await page.goto(`${BASE_URL}/#/media`)
  await page.getByRole('heading', { level: 1, name: '视频直链' }).waitFor()
  await page.getByText('解析服务已连接 · v0.1.0-mock').waitFor()
  const shareInput = page.getByRole('textbox', { name: '分享文案' })
  const beforeDirect = await (await page.request.get(`${MEDIA_MOCK_URL}/__state`)).json()
  await shareInput.fill('直链视频 https://v.douyin.com/mock-direct/')
  await page.getByRole('button', { name: '获取直链', exact: true }).click()
  await page.getByRole('heading', { level: 2, name: '冒烟测试直链视频' }).waitFor()
  await page.getByText('浏览器直连平台，文件不经过解析服务').waitFor()
  await page.getByText('B 站 1080P 及以上需要完整版软件合流下载').waitFor()
  assert(
    (await page.getByRole('button', { name: '保存文件', exact: true }).count()) === 1,
    '直链视频应有保存按钮'
  )
  assert((await page.getByText('抽音频需要完整版软件').count()) === 1, '抖音抽音频应提示完整版')

  const directVideoDownloadPromise = page.waitForEvent('download')
  await page.getByRole('button', { name: '保存文件', exact: true }).click()
  const directVideoDownload = await directVideoDownloadPromise
  assert(
    directVideoDownload.suggestedFilename() === '冒烟直链.mp4',
    `直链保存文件名异常：${directVideoDownload.suggestedFilename()}`
  )

  const afterDirect = await (await page.request.get(`${MEDIA_MOCK_URL}/__state`)).json()
  assert(afterDirect.directCalls === beforeDirect.directCalls + 1, '直链模式没有调用 /api/direct')
  assert(afterDirect.resolveCalls === beforeDirect.resolveCalls, '直链模式不应创建完整下载任务')
  console.log('✓ 直链模式：只解析直链，浏览器保存文件，不创建服务端任务')

  await page.getByRole('button', { name: '清空结果', exact: true }).click()
  await page
    .getByRole('heading', { level: 2, name: '冒烟测试直链视频' })
    .waitFor({ state: 'hidden' })

  await shareInput.fill('直链图文 https://v.douyin.com/mock-direct-note/')
  await page.getByRole('button', { name: '获取直链', exact: true }).click()
  await page.getByRole('heading', { level: 2, name: '冒烟测试图文直链' }).waitFor()
  assert((await page.locator('.direct-thumb').count()) === 3, '直链图文应显示 3 张图片')
  const directZipDownloadPromise = page.waitForEvent('download')
  await page.getByRole('button', { name: '下载选中 (3)', exact: true }).click()
  const directZipDownload = await directZipDownloadPromise
  assert(
    directZipDownload.suggestedFilename().endsWith('.zip'),
    `图片打包文件名异常：${directZipDownload.suggestedFilename()}`
  )
  console.log('✓ 直链图文：逐张按钮与一键 ZIP 由浏览器完成')

  mediaMock.offline = true
  await page.getByRole('button', { name: '检查' }).click()
  await page.getByText('解析服务未启动').waitFor()
  assert(
    ((await page.locator('.media-command').innerText()) ?? '').includes('pnpm start'),
    '服务离线时没有给出启动命令'
  )
  console.log('✓ 服务离线时提示启动命令')
  await page.waitForTimeout(300)
  // 离线检查本来就会产生 503 / 连接失败日志，清零后再做最终断言。
  consoleErrors.length = 0

  assert(consoleErrors.length === 0, `浏览器控制台报错：\n${consoleErrors.join('\n')}`)
  console.log('✓ 无控制台报错')

  console.log('\nUI 冒烟测试全部通过。')
} finally {
  await browser.close()
  stopMediaMock()
  preview?.kill('SIGTERM')
}
