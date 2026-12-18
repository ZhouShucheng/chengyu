import assert from 'node:assert/strict'
import { readFile, stat } from 'node:fs/promises'
import { join } from 'node:path'
import vm from 'node:vm'
import { build } from 'esbuild'

const root = new URL('..', import.meta.url).pathname
const outfile = join(root, 'dist/parse-bundle.mjs')
const iifeFile = join(root, 'dist/parse-bundle.js')

/** 固定样本：不访问平台，只验证 bundle 与源码输出一致。 */
function fakeHost() {
  return {
    userAgent: 'test-ua',
    bilibiliUserAgent: 'test-bilibili-ua',
    resolveTimeoutMs: 25_000,
    directTimeoutMs: 45_000,
    directProbeOrigin: 'http://127.0.0.1:5199',
    state: {
      get: () => null,
      set: () => undefined
    },
    now: () => 1_700_000_000_000,
    hash: () => 'stub',
    getCredential: () => null,
    getThirdParty: () => null,
    async request(url) {
      if (url.includes('/x/web-interface/view')) {
        return jsonResponse({
          code: 0,
          data: {
            bvid: 'BV1test',
            aid: 1,
            title: '固定样本',
            pic: '',
            duration: 60,
            pubdate: 1_700_000_000,
            owner: { name: '作者' },
            pages: [{ cid: 123, duration: 60, dimension: { width: 1920, height: 1080 } }]
          }
        })
      }
      if (url.includes('/x/player/playurl')) {
        return jsonResponse({
          code: 0,
          data: {
            quality: 64,
            durl: [{ url: 'https://upos-sz-mirrorcos.bilivideo.com/sample.m4s', backup_url: [] }]
          }
        })
      }
      throw new Error(`unexpected request: ${url}`)
    }
  }
}

function jsonResponse(payload) {
  return {
    status: 200,
    ok: true,
    url: 'https://api.bilibili.com/test',
    headers: {
      get: () => null,
      getSetCookie: () => []
    },
    async text() {
      return JSON.stringify(payload)
    },
    async json() {
      return payload
    },
    async discard() {}
  }
}

await build({
  entryPoints: [join(root, 'src/parse-entry.ts')],
  bundle: true,
  platform: 'neutral',
  format: 'esm',
  target: 'es2022',
  outfile,
  logLevel: 'silent'
})

await build({
  entryPoints: [join(root, 'src/parse-entry.ts')],
  bundle: true,
  platform: 'neutral',
  format: 'iife',
  globalName: 'ChengyuParse',
  target: 'es2022',
  outfile: iifeFile,
  logLevel: 'silent'
})

const text = await readFile(outfile, 'utf8')
for (const forbidden of ['node:', 'require(', 'process.', '__dirname', '__filename', 'Buffer.']) {
  assert.equal(text.includes(forbidden), false, `bundle 不应包含 ${forbidden}`)
}

const size = (await stat(outfile)).size
assert.ok(size <= 2 * 1024 * 1024, `bundle 太大：${size} 字节`)
const iifeSize = (await stat(iifeFile)).size
assert.ok(iifeSize <= 2 * 1024 * 1024, `IIFE bundle 太大：${iifeSize} 字节`)

const bundle = await import(`${outfile}?t=${Date.now()}`)
const source = await import(join(root, 'src/parse-entry.ts'))

const input = 'https://www.bilibili.com/video/BV1test'
const fromSource = await source.parseInput(input, AbortSignal.timeout(5_000), {}, fakeHost())
const fromBundle = await bundle.parseInput(input, AbortSignal.timeout(5_000), {}, fakeHost())
assert.deepEqual(fromBundle, fromSource)

const planFromSource = source.toMediaPlan(
  fromSource,
  source.DEFAULT_FILE_NAME_TEMPLATES,
  fakeHost()
)
const planFromBundle = bundle.toMediaPlan(
  fromBundle,
  bundle.DEFAULT_FILE_NAME_TEMPLATES,
  fakeHost()
)
assert.deepEqual(planFromBundle, planFromSource)

// WebView / JSC 没有 Node 的 Buffer；在无 Buffer 的上下文里跑命名路径，
// 防止 bundle 再次把 Node 全局带进文件名生成。
const iifeText = await readFile(iifeFile, 'utf8')
const sandbox = vm.createContext({ console })
vm.runInContext(iifeText, sandbox)
const sample = {
  platform: 'bilibili',
  kind: 'video',
  title: '固定样本',
  author: '作者',
  publishedAt: 1_700_000_000_000,
  cover: 'https://i0.hdslb.com/sample.jpg',
  items: [
    {
      index: 0,
      kind: 'video',
      label: '1920×1080',
      fileNameBase: 'base',
      source: 'https://example.com/video.m4a'
    }
  ]
}
const named = sandbox.ChengyuParse.nameMediaAssets(
  sample,
  sandbox.ChengyuParse.DEFAULT_FILE_NAME_TEMPLATES
)
assert.ok(named.names.get(0))
const coverName = sandbox.ChengyuParse.nameCoverFileName(sample)
assert.ok(coverName?.endsWith('_封面.jpg'))

console.log(
  `parse bundle ${(size / 1024).toFixed(1)} KB，IIFE ${(iifeSize / 1024).toFixed(1)} KB，固定样本与源码一致`
)
