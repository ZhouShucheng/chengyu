import { randomBytes } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'

const appDir = resolve(import.meta.dirname, '..')

function clamp(value: number, min: number, max: number) {
  if (!Number.isFinite(value)) return min
  return Math.min(max, Math.max(min, Math.trunc(value)))
}

export const config = {
  host: process.env.HOST ?? '127.0.0.1',
  port: Number(process.env.PORT ?? 8787),
  dataDir: resolve(process.env.DATA_DIR ?? join(appDir, '../data')),
  maxFileBytes: Number(process.env.MAX_FILE_MB ?? 512) * 1024 * 1024,
  jobTtlMs: Number(process.env.JOB_TTL_MINUTES ?? 60) * 60_000,
  maxQueue: Number(process.env.MAX_QUEUE ?? 20),
  rateLimitPerMinute: Number(process.env.RATE_LIMIT_PER_MINUTE ?? 0),
  downloadConnections: clamp(Number(process.env.DOWNLOAD_CONNECTIONS ?? 4), 1, 8),
  downloadChunkMinBytes:
    clamp(Number(process.env.DOWNLOAD_CHUNK_MIN_MB ?? 4), 0, 1024) * 1024 * 1024,
  downloadRetries: clamp(Number(process.env.DOWNLOAD_RETRIES ?? 2), 0, 5),
  resolveCacheTtlMs: clamp(Number(process.env.RESOLVE_CACHE_TTL_SECONDS ?? 300), 0, 3600) * 1000,
  resolveCacheMax: clamp(Number(process.env.RESOLVE_CACHE_MAX ?? 50), 0, 200),
  resolveTimeoutMs: Number(process.env.RESOLVE_TIMEOUT_MS ?? 25_000),
  directTimeoutMs: Number(process.env.DIRECT_TIMEOUT_MS ?? 45_000),
  directProbeOrigin: process.env.DIRECT_PROBE_ORIGIN ?? 'http://127.0.0.1:5199',
  allowServerDownload:
    process.env.ALLOW_SERVER_DOWNLOAD !== '0' && process.env.ALLOW_SERVER_DOWNLOAD !== 'false',
  appMode: false,
  authEnabled: process.env.AUTH_ENABLED === '1' || process.env.AUTH_ENABLED === 'true',
  tursoUrl: process.env.TURSO_DATABASE_URL?.trim() ?? '',
  tursoToken: process.env.TURSO_AUTH_TOKEN?.trim() ?? '',
  inviteCodes: (process.env.INVITE_CODES ?? '')
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean),
  sessionTtlMs: clamp(Number(process.env.SESSION_TTL_DAYS ?? 30), 1, 365) * 24 * 60 * 60 * 1000,
  sessionCookie: process.env.SESSION_COOKIE?.trim() || 'chengyu_sid',
  cookieSecure: process.env.COOKIE_SECURE !== '0' && process.env.COOKIE_SECURE !== 'false',
  loginRateLimitPerMinute: clamp(Number(process.env.LOGIN_RATE_LIMIT_PER_MINUTE ?? 10), 0, 1000),
  trustProxy: process.env.TRUST_PROXY === '1' || process.env.TRUST_PROXY === 'true',
  syncEncryptionKey: process.env.SYNC_ENCRYPTION_KEY?.trim() ?? '',
  appDownloadUrl: process.env.APP_DOWNLOAD_URL ?? '',
  ffmpegPath: process.env.FFMPEG_PATH ?? 'ffmpeg',
  ffprobePath: process.env.FFPROBE_PATH ?? 'ffprobe',
  ytdlpPath: process.env.YTDLP_PATH ?? 'yt-dlp',
  ytdlpCookiesFile: process.env.YTDLP_COOKIES_FILE?.trim() ?? '',
  ytdlpPlayerClient: process.env.YTDLP_PLAYER_CLIENT?.trim() ?? '',
  ytdlpPotBaseUrl: process.env.YTDLP_POT_BASE_URL?.trim() ?? '',
  youtubeCookie: process.env.YOUTUBE_COOKIE?.trim() ?? '',
  youtubeExtractTimeoutMs: Number(process.env.YOUTUBE_EXTRACT_TIMEOUT_MS ?? 45_000),
  youtubeSelfTestKey: process.env.YOUTUBE_SELFTEST_KEY?.trim() ?? '',
  ejsSolverDir: process.env.EJS_SOLVER_DIR?.trim() ?? '/opt/ejs',
  nsigNodePath: process.env.NSIG_NODE_PATH?.trim() ?? process.execPath,
  nsigTimeoutMs: Number(process.env.NSIG_TIMEOUT_MS ?? 60_000),
  downloadTimeoutMs: Number(process.env.DOWNLOAD_TIMEOUT_MS ?? 10 * 60_000),
  version: '0.1.0',
  userAgent:
    'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
  bilibiliUserAgent:
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
}

export const allowedOrigins = new Set(
  (process.env.ALLOWED_ORIGINS ?? 'http://127.0.0.1:5199,http://localhost:5199')
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean)
)

export const paths = {
  tmp: join(config.dataDir, 'tmp'),
  state: join(config.dataDir, 'state'),
  token: join(config.dataDir, 'token.txt')
}

export function ensureDirs() {
  mkdirSync(paths.tmp, { recursive: true })
  mkdirSync(paths.state, { recursive: true })
}

export function loadOrCreateToken() {
  const fromEnv = process.env.RESOLVER_TOKEN?.trim()
  if (fromEnv) return fromEnv
  ensureDirs()
  if (existsSync(paths.token)) {
    const existing = readFileSync(paths.token, 'utf8').trim()
    if (existing) return existing
  }
  const token = randomBytes(32).toString('base64url')
  writeFileSync(paths.token, `${token}\n`, { mode: 0o600 })
  return token
}
