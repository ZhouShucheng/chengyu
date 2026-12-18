/* 轻量 service worker：应用壳预缓存 + 页面网络优先 + 静态资源缓存优先 */
const CACHE_NAME = 'chengyu-v8'

const APP_SHELL = [
  './',
  './index.html',
  './manifest.webmanifest',
  './favicon.svg',
  './apple-touch-icon.png',
  './icons/icon-192.png',
  './icons/icon-512.png',
  './icons/icon-maskable-512.png'
]

self.addEventListener('install', (event) => {
  event.waitUntil(precache().then(() => self.skipWaiting()))
})

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((key) => key !== CACHE_NAME).map((key) => caches.delete(key)))
      )
      .then(() => self.clients.claim())
  )
})

/**
 * 预缓存应用壳、首页和所有懒加载分块。
 * 资源文件名带哈希，无法写死；构建产物里的 manifest.json 列出了每个入口与分块，
 * 安装时按清单抓取，避免只依赖运行时缓存导致离线打开工具页缺文件。
 */
async function precache() {
  const cache = await caches.open(CACHE_NAME)
  await cache.addAll(APP_SHELL)

  try {
    const index = await fetch('./index.html', { cache: 'reload' })
    if (index.ok) {
      const html = await index.text()
      await cache.put(
        './index.html',
        new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8' } })
      )
    }
  } catch {
    /* 首页刷新失败不影响其余预缓存 */
  }

  try {
    const manifest = await fetch('./manifest.json', { cache: 'reload' })
    if (!manifest.ok) return
    const entries = await manifest.json()
    const files = new Set(['/manifest.json'])
    for (const entry of Object.values(entries)) {
      if (typeof entry.file === 'string') files.add(`/${entry.file}`)
      for (const css of entry.css ?? []) files.add(`/${css}`)
    }
    await Promise.all(
      [...files].map(async (file) => {
        const response = await fetch(file, { cache: 'reload' })
        if (response.ok) await cache.put(file, response)
      })
    )
  } catch {
    /* 清单缺失时仍可在线使用，运行时缓存会兜底 */
  }
}

self.addEventListener('fetch', (event) => {
  const request = event.request
  if (request.method !== 'GET') return

  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return
  if (
    url.pathname.startsWith('/api/') ||
    url.pathname === '/health' ||
    url.pathname === '/bootstrap'
  ) {
    return
  }

  if (request.mode === 'navigate') {
    event.respondWith(networkFirst(request))
    return
  }

  event.respondWith(staleWhileRevalidate(request))
})

async function networkFirst(request) {
  const cache = await caches.open(CACHE_NAME)

  try {
    // 导航必须绕过 HTTP 缓存，否则发布新版本后仍可能拿到旧 index
    const fresh = await fetch(request, { cache: 'no-store' })
    if (fresh.ok) await cache.put(request, fresh.clone())
    return fresh
  } catch {
    return (await cache.match(request)) || (await cache.match('./index.html')) || Response.error()
  }
}

async function staleWhileRevalidate(request) {
  const cache = await caches.open(CACHE_NAME)
  const cached = await cache.match(request)

  const network = fetch(request)
    .then(async (response) => {
      if (response.ok) await cache.put(request, response.clone())
      return response
    })
    .catch(() => undefined)

  return cached || (await network) || Response.error()
}
