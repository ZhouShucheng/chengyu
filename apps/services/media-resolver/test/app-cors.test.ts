import assert from 'node:assert/strict'
import { test } from 'node:test'
import { buildServer } from '../src/app.ts'

test('CORS 预检允许 PUT，凭据和第三方配置才能跨端口保存', async () => {
  const app = buildServer({ token: 'test-token', adapters: [] })
  try {
    const response = await app.inject({
      method: 'OPTIONS',
      url: '/api/credentials',
      headers: {
        origin: 'http://127.0.0.1:5199',
        'access-control-request-method': 'PUT',
        'access-control-request-headers': 'authorization, content-type'
      }
    })

    assert.equal(response.statusCode, 204)
    assert.match(response.headers['access-control-allow-methods'] ?? '', /PUT/)
    assert.equal(response.headers['access-control-allow-origin'], 'http://127.0.0.1:5199')
  } finally {
    await app.close()
  }
})
