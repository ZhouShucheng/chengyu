import { DEFAULT_BASE_URL, normalizeBaseUrl } from '@chengyu/media-core/media'

/**
 * 默认走同源：线上由 Cloudflare Worker 把 /api/* 转发到解析服务，
 * 本地开发由 Vite 代理，Cookie 会话才是第一方。
 * 需要指向其他地址时用 VITE_RESOLVER_BASE_URL 覆盖。
 */
const buildBaseUrl = normalizeBaseUrl(import.meta.env.VITE_RESOLVER_BASE_URL ?? '')
export const FALLBACK_BASE_URL =
  buildBaseUrl ?? (typeof window !== 'undefined' ? window.location.origin : DEFAULT_BASE_URL)

const LOCAL_HOSTS = new Set(['127.0.0.1', 'localhost', '[::1]'])

/** 判断地址是否指向本机，用于决定要不要显示启动命令。 */
export function isLocalServiceUrl(value: string): boolean {
  try {
    return LOCAL_HOSTS.has(new URL(value).hostname)
  } catch {
    return false
  }
}
