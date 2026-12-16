import assert from 'node:assert/strict'
import { createServer, type Server } from 'node:http'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'
import { downloadBaiduImage, downloadBaiduVideo } from '../baidu/download.ts'

const root = await mkdtemp(join(tmpdir(), 'baidu-download-'))

after(async () => {
  await rm(root, { recursive: true, force: true })
})

async function serveFiles(files: Record<string, { body: Buffer; type: string }>): Promise<Server> {
  const server = createServer((request, response) => {
    const entry = files[request.url ?? '']
    if (!entry) {
      response.writeHead(404)
      response.end()
      return
    }
    response.writeHead(200, {
      'content-type': entry.type,
      'content-length': entry.body.length
    })
    response.end(entry.body)
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  return server
}

function portOf(server: Server) {
  return (server.address() as { port: number }).port
}

test('百度视频原样下载', async () => {
  const body = Buffer.from('fake-mp4-bytes')
  const server = await serveFiles({ '/video.mp4': { body, type: 'video/mp4' } })
  const dir = await mkdtemp(join(root, 'video-'))
  try {
    const port = portOf(server)
    const result = await downloadBaiduVideo(
      `http://127.0.0.1:${port}/video.mp4`,
      dir,
      '百度_测试_1080×1920',
      () => {},
      AbortSignal.timeout(20_000),
      '127.0.0.1'
    )
    assert.equal(result.fileName, '百度_测试_1080×1920.mp4')
    assert.deepEqual(await readFile(join(dir, result.fileName)), body)
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})

test('百度图片按内容类型命名，主地址失败时尝试备用地址', async () => {
  const body = Buffer.from('fake-image-bytes')
  const server = await serveFiles({ '/fallback': { body, type: 'image/png' } })
  const dir = await mkdtemp(join(root, 'image-'))
  try {
    const port = portOf(server)
    const result = await downloadBaiduImage(
      [`http://127.0.0.1:${port}/missing`, `http://127.0.0.1:${port}/fallback`],
      dir,
      '百度_测试_1080×1360_1',
      () => {},
      AbortSignal.timeout(20_000),
      '127.0.0.1'
    )
    assert.equal(result.fileName, '百度_测试_1080×1360_1.png')
    assert.deepEqual(await readFile(join(dir, result.fileName)), body)
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})
