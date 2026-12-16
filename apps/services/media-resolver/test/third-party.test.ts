import assert from 'node:assert/strict'
import { createServer } from 'node:http'
import { test } from 'node:test'
import { extractThirdPartyVideoUrl, fetchThirdPartyMotion, hostOf } from '../src/third-party.ts'
import { getThirdPartyConfig, listThirdParty } from '../src/third-party-store.ts'
import { nodeHost } from '../src/host-node.ts'

function rememberEnv(keys: string[]) {
  const saved = new Map(keys.map((key) => [key, process.env[key]]))
  return () => {
    for (const [key, value] of saved) {
      if (value === undefined) delete process.env[key]
      else process.env[key] = value
    }
  }
}

test('第三方 API 配置只从环境变量读取时不落盘', () => {
  const restore = rememberEnv(['THIRD_PARTY_API_URL', 'THIRD_PARTY_API_KEY', 'THIRD_PARTY_ENABLED'])
  try {
    process.env.THIRD_PARTY_API_URL = 'https://api.example.com/parse'
    process.env.THIRD_PARTY_API_KEY = 'secret-key'
    process.env.THIRD_PARTY_ENABLED = '1'
    const config = getThirdPartyConfig()
    assert.equal(config?.enabled, true)
    assert.equal(config?.baseUrl, 'https://api.example.com/parse')
    assert.equal(listThirdParty().source, 'env')
    assert.equal(listThirdParty().host, 'api.example.com')

    delete process.env.THIRD_PARTY_API_URL
    assert.equal(getThirdPartyConfig(), null)
  } finally {
    restore()
  }
})

test('从常见响应结构里提取视频地址，优先视频字段', () => {
  assert.equal(
    extractThirdPartyVideoUrl({
      data: {
        cover: 'https://img.example.com/a.webp',
        video_url: 'https://cdn.example.com/live.mp4'
      }
    }),
    'https://cdn.example.com/live.mp4'
  )
  assert.equal(
    extractThirdPartyVideoUrl({
      urls: ['https://cdn.example.com/a.mp4', 'https://img.example.com/a.jpg']
    }),
    'https://cdn.example.com/a.mp4'
  )
  assert.equal(extractThirdPartyVideoUrl({ text: 'no url here' }), null)
})

test('第三方 API 返回内容经过域名校验后才可用', async () => {
  const restore = rememberEnv(['THIRD_PARTY_API_URL', 'THIRD_PARTY_API_KEY', 'THIRD_PARTY_ENABLED'])
  const server = createServer((_request, response) => {
    response.writeHead(200, { 'content-type': 'application/json' })
    response.end(
      JSON.stringify({
        video: 'https://provider.example.com/motion.mp4',
        cover: 'https://img.example.com/a.jpg'
      })
    )
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const port = (server.address() as { port: number }).port

  try {
    process.env.THIRD_PARTY_API_URL = `http://127.0.0.1:${port}/parse`
    process.env.THIRD_PARTY_API_KEY = 'key'
    process.env.THIRD_PARTY_ENABLED = '1'

    const rejected = await fetchThirdPartyMotion(
      'https://v.douyin.com/x/',
      'douyin',
      () => false,
      AbortSignal.timeout(5000),
      nodeHost
    )
    assert.equal(rejected, null)

    const accepted = await fetchThirdPartyMotion(
      'https://v.douyin.com/x/',
      'douyin',
      (host) => host === 'provider.example.com',
      AbortSignal.timeout(5000),
      nodeHost
    )
    assert.equal(accepted?.source, 'https://provider.example.com/motion.mp4')
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
    restore()
  }
})

test('host 解析', () => {
  assert.equal(hostOf('https://api.example.com/parse'), 'api.example.com')
  assert.equal(hostOf('not a url'), null)
})

test('环境变量只配置 URL 时不会复用文件里的 API 密钥', () => {
  const restore = rememberEnv(['THIRD_PARTY_API_URL', 'THIRD_PARTY_API_KEY', 'THIRD_PARTY_ENABLED'])
  try {
    process.env.THIRD_PARTY_API_URL = 'https://api.example.com/parse'
    delete process.env.THIRD_PARTY_API_KEY
    delete process.env.THIRD_PARTY_ENABLED
    assert.equal(getThirdPartyConfig(), null)
    assert.equal(listThirdParty().configured, false)
  } finally {
    restore()
  }
})
