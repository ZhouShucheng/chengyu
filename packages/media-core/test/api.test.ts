import assert from 'node:assert/strict'
import { test } from 'node:test'
import { HttpResolverApi, ResolverError } from '../src/index.ts'

const calls: Array<{ url: string; init?: RequestInit }> = []
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })

function api(body: unknown, status = 200) {
  calls.length = 0
  return new HttpResolverApi({
    baseUrl: 'http://127.0.0.1:8787/',
    token: 'test-token',
    fetch: async (url, init) => {
      calls.push({ url, init })
      return json(body, status)
    }
  })
}

test('统一客户端带 Token 并规范化路径', async () => {
  const client = api({
    platforms: ['douyin'],
    maxFileMb: 512,
    jobTtlMinutes: 60,
    serverDownload: true,
    appMode: false,
    appDownloadUrl: '',
    version: '0.1.0'
  })
  const config = await client.config()
  assert.equal(config.version, '0.1.0')
  assert.equal(calls[0]?.url, 'http://127.0.0.1:8787/api/config')
  const headers = calls[0]?.init?.headers as Record<string, string>
  assert.equal(headers.authorization, 'Bearer test-token')
})

test('凭据与第三方接口走统一路径', async () => {
  const client = api({ credentials: [] })
  await client.credentials()
  await client.saveCredential('douyin', 'cookie')
  await client.deleteCredential('bilibili')
  await client.saveThirdParty({ baseUrl: '', apiKey: '', enabled: false, ack: true })
  await client.deleteThirdParty()

  assert.deepEqual(
    calls.map((item) => `${item.init?.method ?? 'GET'} ${item.url}`),
    [
      'GET http://127.0.0.1:8787/api/credentials',
      'PUT http://127.0.0.1:8787/api/credentials',
      'DELETE http://127.0.0.1:8787/api/credentials/bilibili',
      'PUT http://127.0.0.1:8787/api/third-party',
      'DELETE http://127.0.0.1:8787/api/third-party'
    ]
  )
})

test('direct / resolve / job / cancel / 改名返回 typed 数据', async () => {
  const job = {
    id: 'job_1',
    status: 'ready',
    progress: 100,
    createdAt: 1,
    updatedAt: 2,
    error: null,
    result: null
  }
  const directClient = api({
    result: { platform: 'douyin', kind: 'video', title: 'x', notices: [], items: [] }
  })
  const direct = await directClient.direct({ text: 'x' })
  assert.equal(direct.title, 'x')

  const client = api({ job })
  assert.equal((await client.resolve({ text: 'x' })).id, 'job_1')
  assert.equal((await client.job('job_1')).id, 'job_1')
  assert.equal((await client.updateFileNames('job_1', { video: '{title}' })).id, 'job_1')
  await client.cancelJob('job_1')
  assert.ok(calls.some((item) => item.url.endsWith('/api/jobs/job_1/file-names')))
  assert.ok(calls.some((item) => item.init?.method === 'DELETE'))
})

test('错误响应映射为 ResolverError', async () => {
  const client = api(
    {
      error: {
        code: 'UNAUTHORIZED',
        message: 'Token 不正确',
        action: 'open-settings',
        retryable: false,
        hint: '重新填写'
      }
    },
    401
  )
  await assert.rejects(client.job('job_1'), (error: unknown) => {
    assert.ok(error instanceof ResolverError)
    assert.equal(error.code, 'UNAUTHORIZED')
    assert.equal(error.status, 401)
    assert.equal(error.action, 'open-settings')
    return true
  })
})

test('删除账号走 DELETE /api/auth/account 并携带当前密码', async () => {
  const client = api(null)
  await client.deleteAccount({ currentPassword: 'password123' })
  assert.equal(calls.length, 1)
  assert.equal(calls[0]?.url, 'http://127.0.0.1:8787/api/auth/account')
  assert.equal(calls[0]?.init?.method, 'DELETE')
  assert.deepEqual(JSON.parse(String(calls[0]?.init?.body)), {
    currentPassword: 'password123'
  })
})

test('mediaUrl 保留签名查询参数并附加文件名', () => {
  const client = api({})
  assert.equal(
    client.mediaUrl('/api/jobs/job_1/file?index=0&token=t', '测试 视频.mp4'),
    'http://127.0.0.1:8787/api/jobs/job_1/file?index=0&token=t&name=%E6%B5%8B%E8%AF%95%20%E8%A7%86%E9%A2%91.mp4'
  )
  assert.equal(client.mediaUrl(undefined), '#')
})
