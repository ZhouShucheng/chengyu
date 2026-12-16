import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { config, paths } from './config.ts'
import { getCredential, type CredentialPlatform } from './credentials.ts'
import { AppError } from './errors.ts'
import type {
  HostCredential,
  HostRequestInit,
  HostResponse,
  HostResponseHeaders,
  HostState,
  HostThirdParty,
  MediaHost,
  MediaPlatform
} from './host.ts'
import { getThirdPartyConfig } from './third-party-store.ts'

function wrapHeaders(headers: Headers): HostResponseHeaders {
  return {
    get(name) {
      return headers.get(name)
    },
    getSetCookie() {
      const read = (headers as Headers & { getSetCookie?: () => string[] }).getSetCookie?.()
      return read ?? []
    }
  }
}

const MAX_RESPONSE_BYTES = 8 * 1024 * 1024

async function readLimitedText(response: Response, maxBytes: number): Promise<string> {
  if (!response.body) return ''
  const reader = response.body.getReader()
  const chunks: Uint8Array[] = []
  let total = 0
  try {
    while (true) {
      const { done, value } = await reader.read()
      if (done) break
      if (!value?.byteLength) continue
      total += value.byteLength
      if (total > maxBytes) {
        await reader.cancel().catch(() => undefined)
        throw new AppError('RESOLVE_FAILED', '平台响应内容过大', 502)
      }
      chunks.push(value)
    }
  } finally {
    reader.releaseLock()
  }
  return new TextDecoder().decode(Buffer.concat(chunks))
}

function wrapResponse(
  response: Response,
  onDone: () => void,
  maxBytes = MAX_RESPONSE_BYTES
): HostResponse {
  let done = false
  const finish = () => {
    if (done) return
    done = true
    onDone()
  }
  const text = async () => {
    try {
      return await readLimitedText(response, maxBytes)
    } finally {
      finish()
    }
  }
  return {
    status: response.status,
    ok: response.ok,
    url: response.url,
    headers: wrapHeaders(response.headers),
    text,
    json: async <T>() => JSON.parse(await text()) as T,
    async discard() {
      try {
        await response.body?.cancel()
      } catch {
        // 已消费或已关闭，无需处理
      } finally {
        finish()
      }
    }
  }
}

/** 键名只允许简单标识符，防止状态文件写到 state 目录之外。 */
function statePath(key: string): string {
  if (!/^[a-z0-9][a-z0-9-]*$/i.test(key)) throw new Error(`非法的状态键：${key}`)
  return join(paths.state, `${key}.json`)
}

const state: HostState = {
  get<T>(key: string): T | null {
    try {
      const file = statePath(key)
      if (!existsSync(file)) return null
      return JSON.parse(readFileSync(file, 'utf8')) as T
    } catch {
      return null
    }
  },
  set<T>(key: string, value: T): void {
    try {
      const file = statePath(key)
      mkdirSync(paths.state, { recursive: true })
      const temp = `${file}.${process.pid}.tmp`
      writeFileSync(temp, `${JSON.stringify(value)}\n`, { mode: 0o600 })
      renameSync(temp, file)
    } catch {
      // 状态写不进去不影响本次请求
    }
  }
}

export const nodeHost: MediaHost = {
  userAgent: config.userAgent,
  bilibiliUserAgent: config.bilibiliUserAgent,
  resolveTimeoutMs: config.resolveTimeoutMs,
  directTimeoutMs: config.directTimeoutMs,
  directProbeOrigin: config.directProbeOrigin,
  state,
  now: () => Date.now(),
  async request(url: string, init: HostRequestInit = {}) {
    const controller = new AbortController()
    const timeoutMs = init.timeoutMs ?? config.resolveTimeoutMs
    const timer = setTimeout(
      () => controller.abort(new DOMException('请求超时', 'TimeoutError')),
      timeoutMs
    )
    let timerCleared = false
    const clearTimer = () => {
      if (timerCleared) return
      timerCleared = true
      clearTimeout(timer)
    }
    const signals = [init.signal, controller.signal].filter((signal): signal is AbortSignal =>
      Boolean(signal)
    )
    let response: Response
    try {
      response = await fetch(url, {
        method: init.method ?? 'GET',
        headers: init.headers,
        body: init.body,
        redirect: init.redirect ?? 'follow',
        signal: signals.length > 1 ? AbortSignal.any(signals) : signals[0]
      })
    } catch (error) {
      clearTimer()
      throw error
    }
    return wrapResponse(response, clearTimer)
  },
  hash(algorithm, value) {
    return createHash(algorithm).update(value).digest('hex').toLowerCase()
  },
  getCredential(platform: MediaPlatform): HostCredential | null {
    return getCredential(platform as CredentialPlatform)
  },
  getThirdParty(): HostThirdParty | null {
    return getThirdPartyConfig()
  }
}
