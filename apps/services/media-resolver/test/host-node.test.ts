import assert from 'node:assert/strict'
import { createServer } from 'node:http'
import { test } from 'node:test'
import { nodeHost } from '../src/host-node.ts'

test('单次请求超时覆盖响应体读取', async () => {
  const server = createServer((_request, response) => {
    response.writeHead(200, { 'content-type': 'text/plain' })
    response.write('partial')
    // 故意不结束响应体，模拟平台发完头后卡住。
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const port = (server.address() as { port: number }).port
  try {
    const response = await nodeHost.request(`http://127.0.0.1:${port}/slow`, {
      timeoutMs: 150
    })
    await assert.rejects(
      () => response.text(),
      (error: unknown) => (error as Error)?.name === 'TimeoutError'
    )
  } finally {
    server.closeAllConnections()
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})
