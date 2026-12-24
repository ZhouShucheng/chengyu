import { createHash } from 'node:crypto'
import { execFile } from 'node:child_process'
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

import { config } from './config.ts'
import { AppError } from './errors.ts'
import { log } from './logger.ts'
import { SerialQueue } from './serial-queue.ts'

/**
 * YouTube 签名求解：把客户端拿到的 `n` 挑战与 `signatureCipher`（`s`）换成可播放地址。
 *
 * 这一步是纯本地计算（执行 YouTube 播放器 JS），不需要访问 YouTube 的播放接口，
 * 因此可以在被 YouTube 标记的机房 IP 上使用；也不接收任何 Cookie。
 * 求解器脚本来自 `yt-dlp-ejs`（部署镜像里由 `yt-dlp[default]` 提供）。
 */

const PLAYER_HOSTS = ['www.youtube.com', 'youtube.com', 'm.youtube.com']
const MEDIA_HOST_SUFFIX = '.googlevideo.com'
const MAX_CHALLENGES = 16
const DEFAULT_SIGNATURE_PARAM = 'signature'

interface CachedSolver {
  at: number
  player: string
  /** EJS 预处理脚本：后续挑战直接复用，内存与时延都低一个数量级。 */
  preprocessed: string
  nsig: Map<string, string>
  sig: Map<string, string>
}

/** 客户端传来的 `signatureCipher`：`url` + 未解密的 `s` + 写回参数名 `sp`。 */
export interface NsigCipherRequest {
  url: string
  s: string
  sp?: string
}

export interface NsigResult {
  urls: string[]
  ciphers: string[]
  solved: number
  cached: number
}

const solverCache = new Map<string, CachedSolver>()
const MAX_CACHE = 2
// 求解器一次约 300 MB，缓存键是播放器脚本地址（改版时才变），可以放心放长。
const CACHE_TTL_MS = 6 * 60 * 60_000

/**
 * 求解器串行闸门：一次 EJS 子进程峰值约 300 MB，512 MB 的实例同时跑两个
 * 必然被 OOM 杀掉，所以只允许一个在跑，其余排队（并限量）。
 */
const solverQueue = new SerialQueue(4)

function cacheKey(jsUrl: string): string {
  return createHash('sha1').update(jsUrl).digest('hex')
}

function bundleFile(name: 'core.min.js' | 'lib.min.js'): string {
  const path = join(config.ejsSolverDir, name)
  if (!existsSync(path)) {
    throw new AppError('NSIG_UNAVAILABLE', '签名求解器未安装，请查看部署说明', 503, {
      action: 'none',
      retryable: false
    })
  }
  return path
}

export function nsigAvailable(): boolean {
  try {
    bundleFile('core.min.js')
    bundleFile('lib.min.js')
    return true
  } catch {
    return false
  }
}

/** 只允许改写 YouTube 播放器生成的媒体地址，避免变成任意 URL 代理。 */
export function isAllowedMediaUrl(raw: string): boolean {
  const uri = safeUrl(raw)
  if (!uri) return false
  const host = uri.hostname.toLowerCase()
  return host === 'googlevideo.com' || host.endsWith(MEDIA_HOST_SUFFIX)
}

export function isAllowedPlayerUrl(raw: string): boolean {
  const uri = safeUrl(raw)
  if (!uri) return false
  if (!PLAYER_HOSTS.includes(uri.hostname.toLowerCase())) return false
  return uri.pathname.startsWith('/s/player/') && uri.pathname.endsWith('.js')
}

function safeUrl(raw: string): URL | null {
  try {
    return new URL(raw)
  } catch {
    return null
  }
}

function trimCache(): void {
  while (solverCache.size > MAX_CACHE) {
    const oldest = [...solverCache.entries()].sort((a, b) => a[1].at - b[1].at)[0]
    if (!oldest) break
    solverCache.delete(oldest[0])
  }
}

async function loadPlayerJs(jsUrl: string, signal: AbortSignal): Promise<string> {
  const key = cacheKey(jsUrl)
  const cached = solverCache.get(key)
  const now = Date.now()
  if (cached && now - cached.at < CACHE_TTL_MS && cached.player) return cached.player
  let response: Response
  try {
    response = await fetch(jsUrl, {
      headers: { 'user-agent': config.userAgent, accept: '*/*' },
      signal
    })
  } catch (error) {
    throw new AppError('NSIG_FAILED', '服务端读取播放器脚本失败，请稍后重试', 502, {
      hint: error instanceof Error ? error.name : undefined
    })
  }
  if (!response.ok) {
    throw new AppError('NSIG_FAILED', '服务端读取播放器脚本失败，请稍后重试', 502, {
      hint: `HTTP ${response.status}`
    })
  }
  const player = await response.text()
  if (player.length < 100_000 || !player.includes('function')) {
    throw new AppError('NSIG_FAILED', '播放器脚本内容异常，请稍后重试', 502)
  }
  solverCache.set(key, {
    at: now,
    player,
    preprocessed: cached?.preprocessed ?? '',
    nsig: cached?.nsig ?? new Map(),
    sig: cached?.sig ?? new Map()
  })
  trimCache()
  return player
}

interface SolverRequests {
  n: string[]
  sig: string[]
}

type SolverInput = { mode: 'player'; source: string } | { mode: 'preprocessed'; source: string }

function buildProgram(input: SolverInput, requests: SolverRequests): string {
  const lib = readFileSync(bundleFile('lib.min.js'), 'utf8')
  const core = readFileSync(bundleFile('core.min.js'), 'utf8')
  const challenges = [
    ...(requests.n.length > 0 ? [{ type: 'n', challenges: requests.n }] : []),
    ...(requests.sig.length > 0 ? [{ type: 'sig', challenges: requests.sig }] : [])
  ]
  // 原始脚本顺带回吐预处理结果，下一次直接复用；复用时不回吐。
  const payload =
    input.mode === 'player'
      ? { type: 'player', player: input.source, requests: challenges, output_preprocessed: true }
      : { type: 'preprocessed', preprocessed_player: input.source, requests: challenges }
  // 与 yt-dlp EJS provider 相同的驱动：lib + require 垫片 + core + jsc.default
  return `${lib}
function require(name) {
  const result = (lib?.lib ?? lib)[name];
  if (!result) { throw \`Missing library: \${name}\`; }
  return result;
}
if (typeof structuredClone !== 'function') {
  function structuredClone(x) { return JSON.parse(JSON.stringify(x)); }
}
${core}
console.log('YTNSIG=' + JSON.stringify(jsc.default(${JSON.stringify(payload)})));
`
}

interface SolverOutput {
  nsig: Map<string, string>
  sig: Map<string, string>
  /** 仅原始脚本模式返回：下一次求解可直接复用。 */
  preprocessed: string
}

async function runSolver(
  jsUrl: string,
  input: SolverInput,
  requests: SolverRequests,
  signal: AbortSignal
): Promise<SolverOutput> {
  const dir = mkdtempSync(join(tmpdir(), 'yt-nsig-'))
  const programPath = join(dir, 'solve.js')
  try {
    writeFileSync(programPath, buildProgram(input, requests))
    const stdout = await new Promise<string>((resolve, reject) => {
      execFile(
        config.nsigNodePath,
        ['--max-old-space-size=256', programPath],
        {
          timeout: config.nsigTimeoutMs,
          maxBuffer: 64 * 1024 * 1024,
          signal
        },
        (error, out, err) => {
          if (error) {
            reject(
              new AppError('NSIG_FAILED', '签名求解失败，请稍后重试', 502, {
                hint: String(err || error.message)
                  .trim()
                  .slice(-160)
              })
            )
            return
          }
          resolve(out ?? '')
        }
      )
    })
    const line = stdout
      .split('\n')
      .map((item) => item.trim())
      .filter((item) => item.startsWith('YTNSIG='))
      .pop()
    if (!line) {
      throw new AppError('NSIG_FAILED', '签名求解没有返回结果，请稍后重试', 502)
    }
    const parsed = JSON.parse(line.slice('YTNSIG='.length)) as {
      responses?: Array<{ data?: Record<string, string> }>
      preprocessed_player?: string
    }
    const solved = new Map<string, string>()
    for (const response of parsed.responses ?? []) {
      for (const [challenge, value] of Object.entries(response.data ?? {})) {
        if (typeof value === 'string' && value) solved.set(challenge, value)
      }
    }
    if (solved.size === 0) {
      throw new AppError('NSIG_FAILED', '签名求解没有返回结果，请稍后重试', 502)
    }
    // 两类挑战不会相同，按请求集合分开即可。
    const nsig = new Map<string, string>()
    const sig = new Map<string, string>()
    for (const challenge of requests.n) {
      const value = solved.get(challenge)
      if (value) nsig.set(challenge, value)
    }
    for (const challenge of requests.sig) {
      const value = solved.get(challenge)
      if (value) sig.set(challenge, value)
    }
    log.info(
      `YouTube 签名求解完成：n ${nsig.size} 条 / s ${sig.size} 条（${input.mode}，播放器 ${cacheKey(jsUrl).slice(0, 7)}）`
    )
    return { nsig, sig, preprocessed: parsed.preprocessed_player ?? '' }
  } finally {
    try {
      rmSync(dir, { recursive: true, force: true })
    } catch {
      // 临时目录清理失败不影响结果
    }
  }
}

/** 用已求得的解替换地址里的 `n`；缺解的条目原样保留。 */
export function applySolvedNsig(urls: string[], solved: Map<string, string>): string[] {
  return urls.map((raw) => {
    const uri = safeUrl(raw)
    const value = uri?.searchParams.get('n')
    if (!uri || !value) return raw
    const solvedValue = solved.get(value)
    if (!solvedValue) return raw
    uri.searchParams.set('n', solvedValue)
    return uri.toString()
  })
}

/** 把解出的 `s` 写回查询串（`sp` 缺省 `signature`），构造可播放地址。 */
export function buildCipherUrl(
  url: string,
  signature: string,
  param = DEFAULT_SIGNATURE_PARAM
): string {
  const uri = safeUrl(url)
  if (!uri) return url
  uri.searchParams.set(param, signature)
  return uri.toString()
}

/**
 * 把带未解 `n` / `signatureCipher` 的媒体地址换成可播放地址。
 *
 * `urls` 返回解完 `n` 的地址，`ciphers` 返回解完 `s`（顺带 `n`）的完整地址；
 * 缺解的条目原样返回，客户端按需重试。
 */
export async function solveYoutubeNsig(
  jsUrl: string,
  urls: string[],
  ciphers: NsigCipherRequest[],
  signal: AbortSignal
): Promise<NsigResult> {
  if (!isAllowedPlayerUrl(jsUrl)) {
    throw new AppError('BAD_REQUEST', '播放器脚本地址不合法', 400)
  }
  const cipherTargets = ciphers
    .map((cipher) => ({
      url: cipher.url,
      challenge: cipher.s.trim(),
      param: cipher.sp?.trim() || DEFAULT_SIGNATURE_PARAM
    }))
    .filter((cipher) => cipher.url && cipher.challenge)
  if (urls.length === 0 && cipherTargets.length === 0) {
    throw new AppError('BAD_REQUEST', '缺少媒体地址', 400)
  }

  const challengedN = new Map<string, true>()
  for (const raw of urls) {
    if (!isAllowedMediaUrl(raw)) continue
    const value = safeUrl(raw)?.searchParams.get('n')
    if (value) challengedN.set(value, true)
  }
  for (const target of cipherTargets) {
    // 解密前的地址也带 `n`，可以提前一起算掉，省一次求解。
    const value = safeUrl(target.url)?.searchParams.get('n')
    if (value) challengedN.set(value, true)
  }
  const challengedS = new Map<string, true>()
  for (const target of cipherTargets) {
    if (target.challenge) challengedS.set(target.challenge, true)
  }
  if (challengedN.size === 0 && challengedS.size === 0) {
    return {
      urls,
      ciphers: cipherTargets.map((target) => target.url),
      solved: 0,
      cached: 0
    }
  }
  if (!nsigAvailable()) {
    throw new AppError('NSIG_UNAVAILABLE', '签名求解器未安装，请查看部署说明', 503, {
      action: 'none',
      retryable: false
    })
  }

  const key = cacheKey(jsUrl)
  const now = Date.now()
  const entry = solverCache.get(key)
  const fresh = entry && now - entry.at < CACHE_TTL_MS
  const nsigMap = fresh ? entry!.nsig : new Map<string, string>()
  const sigMap = fresh ? entry!.sig : new Map<string, string>()
  const preprocessed = fresh ? entry!.preprocessed : ''
  if (fresh) entry!.at = now
  const missingN = [...challengedN.keys()].filter((value) => !nsigMap.has(value))
  const missingS = [...challengedS.keys()].filter((value) => !sigMap.has(value))
  let solvedCount = 0
  if (missingN.length > 0 || missingS.length > 0) {
    const player = await loadPlayerJs(jsUrl, signal)
    // 串行执行，并在拿到闸门后重新确认：排队期间别的请求可能已经算完了同一批挑战。
    const solved = await solverQueue
      .run(async () => {
        if (signal.aborted) {
          throw new AppError('NSIG_FAILED', '签名求解已取消', 502, { retryable: true })
        }
        const stillN = [...challengedN.keys()].filter((value) => !nsigMap.has(value))
        const stillS = [...challengedS.keys()].filter((value) => !sigMap.has(value))
        if (stillN.length === 0 && stillS.length === 0) {
          return {
            nsig: new Map<string, string>(),
            sig: new Map<string, string>(),
            preprocessed: ''
          }
        }
        const requests = {
          n: stillN.slice(0, MAX_CHALLENGES),
          sig: stillS.slice(0, MAX_CHALLENGES)
        }
        // 已经有预处理脚本时先走复用路径：内存 ~90 MB、耗时 0.3 秒级；
        // 只有拿到原始脚本时才需要 300 MB / 1.3 秒的完整预处理。
        if (preprocessed) {
          const fast = await runSolver(
            jsUrl,
            { mode: 'preprocessed', source: preprocessed },
            requests,
            signal
          )
          const unresolved =
            requests.n.filter((value) => !fast.nsig.has(value)).length +
            requests.sig.filter((value) => !fast.sig.has(value)).length
          if (unresolved === 0) return fast
          log.warn('YouTube 预处理脚本不可用，回退到原始播放器脚本重新预处理')
        }
        return runSolver(jsUrl, { mode: 'player', source: player }, requests, signal)
      })
      .catch((error: unknown) => {
        if (error instanceof Error && error.message === 'queue_full') {
          throw new AppError('NSIG_FAILED', '签名服务繁忙，请稍后重试', 503, {
            retryable: true
          })
        }
        throw error
      })
    for (const [challenge, value] of solved.nsig) nsigMap.set(challenge, value)
    for (const [challenge, value] of solved.sig) sigMap.set(challenge, value)
    solvedCount = solved.nsig.size + solved.sig.size
    const nextPreprocessed = solved.preprocessed || preprocessed
    if (solvedCount > 0 || nextPreprocessed) {
      solverCache.set(key, {
        at: now,
        player,
        preprocessed: nextPreprocessed,
        nsig: nsigMap,
        sig: sigMap
      })
      trimCache()
    }
  }

  const fixedUrls = applySolvedNsig(urls, nsigMap)
  const fixedCiphers = cipherTargets.map((target) => {
    const signature = sigMap.get(target.challenge)
    if (!signature) return target.url
    return applySolvedNsig([buildCipherUrl(target.url, signature, target.param)], nsigMap)[0]
  })
  return {
    urls: fixedUrls,
    ciphers: fixedCiphers,
    solved: solvedCount,
    cached: challengedN.size + challengedS.size - missingN.length - missingS.length
  }
}
