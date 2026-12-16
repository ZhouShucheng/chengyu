import assert from 'node:assert/strict'
import { createServer } from 'node:http'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'
import { downloadWeiboImage, downloadWeiboVideo } from '../weibo/download.ts'

const root = await mkdtemp(join(tmpdir(), 'weibo-download-'))

after(async () => {
  await rm(root, { recursive: true, force: true })
})

function portOf(server: ReturnType<typeof createServer>) {
  return (server.address() as { port: number }).port
}

test('微博视频下载带 Referer 并原样保存字节', async () => {
  const body = Buffer.from('fake-mp4-bytes')
  let referer = ''
  const server = createServer((request, response) => {
    referer = String(request.headers.referer ?? '')
    if (request.url !== '/video.mp4') {
      response.writeHead(404)
      response.end()
      return
    }
    response.writeHead(200, {
      'content-type': 'video/mp4',
      'content-length': body.length
    })
    response.end(body)
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const dir = await mkdtemp(join(root, 'video-'))
  try {
    const port = portOf(server)
    const result = await downloadWeiboVideo(
      `http://127.0.0.1:${port}/video.mp4`,
      dir,
      '微博_测试_720×1280',
      () => {},
      AbortSignal.timeout(20_000),
      '127.0.0.1'
    )
    assert.equal(result.fileName, '微博_测试_720×1280.mp4')
    assert.equal(referer, 'https://weibo.com/')
    assert.deepEqual(await readFile(join(dir, result.fileName)), body)
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})

test('微博图片按内容类型命名，主地址失败时尝试备用地址', async () => {
  const body = Buffer.from('fake-image-bytes')
  let referer = ''
  const server = createServer((request, response) => {
    referer = String(request.headers.referer ?? referer)
    if (request.url !== '/fallback') {
      response.writeHead(404)
      response.end()
      return
    }
    response.writeHead(200, {
      'content-type': 'image/png',
      'content-length': body.length
    })
    response.end(body)
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const dir = await mkdtemp(join(root, 'image-'))
  try {
    const port = portOf(server)
    const result = await downloadWeiboImage(
      [`http://127.0.0.1:${port}/missing`, `http://127.0.0.1:${port}/fallback`],
      dir,
      '微博_测试_1179×2006_1',
      () => {},
      AbortSignal.timeout(20_000),
      '127.0.0.1'
    )
    assert.equal(result.fileName, '微博_测试_1179×2006_1.png')
    assert.equal(referer, 'https://weibo.com/')
    assert.deepEqual(await readFile(join(dir, result.fileName)), body)
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
  }
})

test('微博下载拒绝白名单外域名', async () => {
  const dir = await mkdtemp(join(root, 'reject-'))
  await assert.rejects(
    () =>
      downloadWeiboVideo(
        'http://127.0.0.1:1/video.mp4',
        dir,
        '测试',
        () => {},
        AbortSignal.timeout(2000)
      ),
    (error: unknown) => (error as { code?: string }).code === 'DOWNLOAD_FAILED'
  )
})
