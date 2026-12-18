import assert from 'node:assert/strict'
import { test } from 'node:test'
import { mediaPlanErrors, validateMediaPlan } from '@chengyu/contract'
import { HttpResolver, ResolverError, type MediaPlan } from '../src/index.ts'

const plan: MediaPlan = {
  planVersion: 1,
  platform: 'douyin',
  kind: 'video',
  title: '示例视频',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  archiveBase: null,
  notices: [],
  assets: [
    {
      index: 0,
      role: 'video',
      label: '1080p',
      fileName: '示例视频.mp4',
      url: 'https://cdn.example.com/video.mp4'
    }
  ]
}

test('客户端示例 MediaPlan 与契约 schema 一致', () => {
  assert.equal(validateMediaPlan(plan), true, JSON.stringify(mediaPlanErrors()))
})

test('HttpResolver 调用 /api/plan 并带上 Token', async () => {
  let called: { url: string; init?: RequestInit } | null = null
  const resolver = new HttpResolver({
    baseUrl: 'http://127.0.0.1:8787/',
    token: 'test-token',
    fetch: async (url, init) => {
      called = { url, init }
      return new Response(JSON.stringify({ plan }), {
        status: 200,
        headers: { 'content-type': 'application/json' }
      })
    }
  })

  const result = await resolver.plan({ text: '分享文案', maxHeight: 1080 })
  assert.equal(result.title, '示例视频')
  assert.equal(called?.url, 'http://127.0.0.1:8787/api/plan')
  const headers = called?.init?.headers as Record<string, string>
  assert.equal(headers.authorization, 'Bearer test-token')
  assert.equal(headers['content-type'], 'application/json')
  assert.deepEqual(JSON.parse(String(called?.init?.body)), {
    text: '分享文案',
    maxHeight: 1080
  })
})

test('服务端错误映射为 ResolverError', async () => {
  const resolver = new HttpResolver({
    baseUrl: 'http://127.0.0.1:8787',
    fetch: async () =>
      new Response(
        JSON.stringify({
          error: {
            code: 'URL_EXPIRED',
            message: '链接已过期',
            action: 'retry',
            retryable: true,
            hint: '重新解析'
          }
        }),
        { status: 422 }
      )
  })

  await assert.rejects(resolver.plan({ text: 'x' }), (error: unknown) => {
    assert.ok(error instanceof ResolverError)
    assert.equal(error.code, 'URL_EXPIRED')
    assert.equal(error.status, 422)
    assert.equal(error.action, 'retry')
    assert.equal(error.retryable, true)
    assert.equal(error.hint, '重新解析')
    return true
  })
})

test('网络失败与格式错误都有明确错误码', async () => {
  const offline = new HttpResolver({
    baseUrl: 'http://127.0.0.1:8787',
    fetch: async () => {
      throw new Error('connect refused')
    }
  })
  await assert.rejects(offline.plan({ text: 'x' }), (error: unknown) => {
    assert.ok(error instanceof ResolverError)
    assert.equal(error.code, 'NETWORK')
    return true
  })

  const invalid = new HttpResolver({
    baseUrl: 'http://127.0.0.1:8787',
    fetch: async () => new Response(JSON.stringify({ ok: true }), { status: 200 })
  })
  await assert.rejects(invalid.plan({ text: 'x' }), (error: unknown) => {
    assert.ok(error instanceof ResolverError)
    assert.equal(error.code, 'INVALID_RESPONSE')
    return true
  })
})
