/* global fetch, Headers, Response, AbortSignal, URL */
/**
 * Cloudflare Pages 边缘函数（高级模式）：成屿 Web 同源代理与抖音直链 302 转发。
 *
 * 抖音的播放接口第一跳 302 没有 CORS，浏览器没法直接 fetch；云上解析服务
 * （Render 新加坡）有时连这一跳都到不了。这里用 Cloudflare 边缘跟一次 302，
 * 只把最终 CDN 地址和大小返回给浏览器，媒体字节仍然由设备直连 CDN 下载。
 */

const PLAY_HOSTS = new Set([
  'aweme.snssdk.com',
  'api.amemv.com',
  'api3-normal-c-lf.amemv.com',
  'api-hl.amemv.com'
])

const MEDIA_SUFFIXES = [
  '.douyinvod.com',
  '.douyinpic.com',
  '.douyinstatic.com',
  '.zjcdn.com',
  '.bdcgslb.com',
  '.amemv.com',
  '.snssdk.com',
  '.bytecdn.cn',
  '.ixigua.com'
]

const USER_AGENT =
  'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'

function isPlayHost(hostname) {
  return PLAY_HOSTS.has(hostname.toLowerCase())
}

function isMediaHost(hostname) {
  const host = hostname.toLowerCase()
  return MEDIA_SUFFIXES.some((suffix) => host.endsWith(suffix) && host.length > suffix.length)
}

function json(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store'
    }
  })
}

async function resolve(target) {
  let current = target
  for (let hop = 0; hop < 5; hop += 1) {
    let response
    try {
      response = await fetch(current, {
        redirect: 'manual',
        headers: {
          'user-agent': USER_AGENT,
          accept: '*/*',
          range: 'bytes=0-0'
        },
        signal: AbortSignal.timeout(10_000)
      })
    } catch (error) {
      return { ok: false, reason: 'FETCH_FAILED', detail: String(error?.message ?? error) }
    }

    const location = response.headers.get('location')
    if (response.status >= 300 && response.status < 400 && location) {
      await response.body?.cancel().catch(() => undefined)
      let next
      try {
        next = new URL(location, current)
      } catch {
        return { ok: false, reason: 'BAD_REDIRECT' }
      }
      if (!isMediaHost(next.hostname)) return { ok: false, reason: 'HOST_NOT_ALLOWED' }
      current = next.toString()
      continue
    }

    const sizeHeader = response.headers.get('content-range')
    const sizeMatch = sizeHeader ? /\/(\d+)\s*$/.exec(sizeHeader) : null
    const length = Number(response.headers.get('content-length') ?? 0)
    const size = sizeMatch ? Number(sizeMatch[1]) : length > 0 ? length : undefined
    const contentType = response.headers.get('content-type') ?? undefined
    const fetchable = response.headers.get('access-control-allow-origin') === '*'
    const ok = response.ok && fetchable && Boolean(contentType?.startsWith('video/'))
    await response.body?.cancel().catch(() => undefined)
    return ok
      ? { ok: true, url: current, size, contentType }
      : { ok: false, reason: 'NOT_DOWNLOADABLE', status: response.status, contentType }
  }
  return { ok: false, reason: 'TOO_MANY_REDIRECTS' }
}

/**
 * 同源代理：浏览器只访问 pages.dev，Cookie 是第一方；Worker 把 /api/* 和
 * /health 转发到解析服务。静态资源仍由 env.ASSETS 提供。
 *
 * 后端地址从部署环境变量 RESOLVER_BASE_URL 读取，代码里不写死任何解析服务域名。
 */
async function proxyToResolver(request, env) {
  if (!env.RESOLVER_BASE_URL) {
    return json(
      {
        error: {
          code: 'RESOLVER_NOT_CONFIGURED',
          message: '解析服务地址未配置',
          action: 'none',
          retryable: false
        }
      },
      500
    )
  }

  let target
  try {
    target = new URL(env.RESOLVER_BASE_URL)
  } catch {
    return json(
      {
        error: {
          code: 'RESOLVER_NOT_CONFIGURED',
          message: '解析服务地址无效',
          action: 'none',
          retryable: false
        }
      },
      500
    )
  }
  if (target.protocol !== 'https:' && target.protocol !== 'http:') {
    return json(
      {
        error: {
          code: 'RESOLVER_NOT_CONFIGURED',
          message: '解析服务地址无效',
          action: 'none',
          retryable: false
        }
      },
      500
    )
  }

  const incoming = new URL(request.url)
  target.pathname = incoming.pathname
  target.search = incoming.search

  const clientIp = request.headers.get('cf-connecting-ip')
  const headers = new Headers(request.headers)
  headers.delete('host')
  if (clientIp) headers.set('x-forwarded-for', clientIp)

  const init = {
    method: request.method,
    headers,
    redirect: 'manual'
  }
  if (request.method !== 'GET' && request.method !== 'HEAD') init.body = request.body

  const upstream = await fetch(target.toString(), init)
  const out = new Headers()
  for (const [key, value] of upstream.headers) {
    if (key.toLowerCase() !== 'set-cookie') out.set(key, value)
  }
  for (const cookie of upstream.headers.getSetCookie()) {
    out.append('set-cookie', cookie)
  }
  return new Response(upstream.body, { status: upstream.status, headers: out })
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    if (url.pathname === '/api/edge-redirect') {
      if (request.method !== 'GET') return json({ ok: false, reason: 'METHOD' }, 405)

      const raw = url.searchParams.get('url')
      if (!raw) return json({ ok: false, reason: 'MISSING_URL' }, 400)

      let target
      try {
        target = new URL(raw)
      } catch {
        return json({ ok: false, reason: 'BAD_URL' }, 400)
      }
      if (target.protocol !== 'https:' || !isPlayHost(target.hostname)) {
        return json({ ok: false, reason: 'HOST_NOT_ALLOWED' }, 400)
      }

      return json(await resolve(target.toString()))
    }

    if (url.pathname.startsWith('/api/') || url.pathname === '/health') {
      return proxyToResolver(request, env)
    }

    return env.ASSETS.fetch(request)
  }
}
