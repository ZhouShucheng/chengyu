import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'
import { paths } from './config.ts'

export interface ThirdPartyRecord {
  enabled: boolean
  baseUrl: string
  apiKey: string
  ack: boolean
  updatedAt: number
}

export interface ThirdPartyInfo {
  configured: boolean
  enabled: boolean
  ack: boolean
  host: string | null
  updatedAt: number | null
  source: 'env' | 'file' | null
}

interface ThirdPartyFile {
  enabled?: boolean
  baseUrl?: string
  apiKey?: string
  ack?: boolean
  updatedAt?: number
}

const FILE = join(paths.state, 'third-party.json')
let cache: ThirdPartyFile | null = null

function readFile(): ThirdPartyFile {
  if (cache) return cache
  try {
    if (!existsSync(FILE)) {
      cache = {}
      return cache
    }
    const parsed = JSON.parse(readFileSync(FILE, 'utf8')) as ThirdPartyFile
    cache = parsed && typeof parsed === 'object' ? parsed : {}
  } catch {
    cache = {}
  }
  return cache
}

function writeFile(data: ThirdPartyFile) {
  mkdirSync(paths.state, { recursive: true })
  const temp = `${FILE}.${process.pid}.tmp`
  writeFileSync(temp, `${JSON.stringify(data, null, 2)}\n`, { mode: 0o600 })
  renameSync(temp, FILE)
  cache = data
}

function validBaseUrl(value: string): boolean {
  try {
    const url = new URL(value)
    if (url.username || url.password) return false
    if (url.protocol === 'https:') return true
    return (
      url.protocol === 'http:' && (url.hostname === '127.0.0.1' || url.hostname === 'localhost')
    )
  } catch {
    return false
  }
}

export function hostOf(value: string): string | null {
  try {
    return new URL(value).hostname.toLowerCase()
  } catch {
    return null
  }
}

export function getThirdPartyConfig(): ThirdPartyRecord | null {
  const stored = readFile()
  const envUrl = process.env.THIRD_PARTY_API_URL?.trim() ?? ''
  const envKey = process.env.THIRD_PARTY_API_KEY?.trim() ?? ''
  const envEnabled = process.env.THIRD_PARTY_ENABLED?.trim().toLowerCase()
  const hasEnvCredentials = Boolean(envUrl || envKey)

  // 环境变量与文件配置不交叉拼接：避免把文件里的密钥发给环境变量指定的另一个服务。
  const baseUrl = hasEnvCredentials ? envUrl : stored.baseUrl || ''
  const apiKey = hasEnvCredentials ? envKey : stored.apiKey || ''
  if (!baseUrl || !apiKey || !validBaseUrl(baseUrl)) return null
  const envConfigured = Boolean(envUrl && envKey)

  const enabled =
    envEnabled === '1' || envEnabled === 'true'
      ? true
      : envEnabled === '0' || envEnabled === 'false'
        ? false
        : envConfigured
          ? true
          : Boolean(stored.enabled)

  const ack = envConfigured ? true : Boolean(stored.ack)

  return {
    enabled: enabled && ack,
    baseUrl,
    apiKey,
    ack,
    updatedAt: typeof stored.updatedAt === 'number' ? stored.updatedAt : 0
  }
}

export function listThirdParty(): ThirdPartyInfo {
  const config = getThirdPartyConfig()
  const envComplete = Boolean(
    process.env.THIRD_PARTY_API_URL?.trim() && process.env.THIRD_PARTY_API_KEY?.trim()
  )
  const source = envComplete ? 'env' : config ? 'file' : null
  return {
    configured: Boolean(config),
    enabled: Boolean(config?.enabled),
    ack: Boolean(config?.ack),
    host: config ? hostOf(config.baseUrl) : null,
    updatedAt: config?.updatedAt || null,
    source
  }
}

export function setThirdParty(input: {
  baseUrl: string
  apiKey: string
  enabled: boolean
  ack: boolean
}) {
  const stored = readFile()
  const baseUrl = input.baseUrl.trim() || stored.baseUrl || ''
  const apiKey = input.apiKey.trim() || stored.apiKey || ''
  if (!validBaseUrl(baseUrl)) throw new Error('第三方 API 地址不合法')
  if (!apiKey) throw new Error('请填写第三方 API 密钥')
  if (input.enabled && !input.ack) throw new Error('请先确认已知晓隐私风险')

  writeFile({
    enabled: input.enabled,
    baseUrl,
    apiKey,
    ack: input.ack,
    updatedAt: Date.now()
  })
}

export function removeThirdParty() {
  writeFile({})
}
