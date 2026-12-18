/* 成屿 PWA：应用壳预缓存 + 入口网络优先 + 静态资源缓存优先 */
const CACHE_PREFIX = 'chengyu-flutter-'
const CACHE_NAME = 'chengyu-flutter-v1'

const APP_SHELL = [
  './',
  './index.html',
  './manifest.json',
  './flutter_bootstrap.js',
  './favicon.png',
  './icons/Icon-192.png',
  './icons/Icon-512.png',
  './icons/Icon-maskable-192.png',
  './icons/Icon-maskable-512.png'
]

const NETWORK_FIRST = new Set([
  '/index.html',
  '/flutter_bootstrap.js',
  '/flutter.js',
  '/main.dart.js',
  '/version.json',
  '/manifest.json'
])

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then((cache) =>
        Promise.all(
          APP_SHELL.map((url) =>
            fetch(url, { cache: 'reload' })
              .then((response) => (response.ok ? cache.put(url, response) : undefined))
              .catch(() => undefined)
          )
        )
      )
      .then(() => self.skipWaiting())
  )
})

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter(
              (key) =>
                key !== CACHE_NAME &&
                (key.startsWith(CACHE_PREFIX) ||
                  key.startsWith('chengyu-v') ||
                  key.startsWith('toolbox-'))
            )
            .map((key) => caches.delete(key))
        )
      )
      .then(() => self.clients.claim())
  )
})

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
    event.respondWith(networkFirst(request, true))
    return
  }

  if (NETWORK_FIRST.has(url.pathname)) {
    event.respondWith(networkFirst(request, false))
    return
  }

  event.respondWith(staleWhileRevalidate(request))
})

async function networkFirst(request, navigation) {
  const cache = await caches.open(CACHE_NAME)
  try {
    const fresh = await fetch(request, { cache: 'no-store' })
    if (fresh.ok) await cache.put(request, fresh.clone())
    return fresh
  } catch {
    const cached = await cache.match(request)
    if (cached) return cached
    if (navigation) {
      const shell = (await cache.match('./index.html')) || (await cache.match('./'))
      if (shell) return shell
    }
    return Response.error()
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
  if (cached) return cached
  return (await network) || Response.error()
}
