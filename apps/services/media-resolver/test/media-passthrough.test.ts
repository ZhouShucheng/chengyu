import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { createServer } from 'node:http'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'
import { downloadDouyinImage } from '../douyin/download.ts'
import { AppError } from '../src/errors.ts'
import { downloadKuaishouVideo } from '../kuaishou/download.ts'

function fixture(size: number) {
  const buffer = Buffer.alloc(size)
  for (let index = 0; index < size; index += 1) {
    buffer[index] = (index * 37 + 11) % 256
  }
  return buffer
}

function sha256(buffer: Buffer) {
  return createHash('sha256').update(buffer).digest('hex')
}

test('图片和视频下载原样保存 CDN 字节，不做转码或二次压缩', async () => {
  const image = fixture(64 * 1024)
  const video = fixture(96 * 1024)
  const server = createServer((request, response) => {
    if (request.url === '/image.webp') {
      response.writeHead(200, {
        'content-type': 'image/webp',
        'content-length': String(image.length)
      })
      response.end(image)
      return
    }
    if (request.url === '/video.mp4') {
      response.writeHead(200, {
        'content-type': 'video/mp4',
        'content-length': String(video.length)
      })
      response.end(video)
      return
    }
    response.writeHead(404)
    response.end()
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const port = (server.address() as { port: number }).port
  const dir = await mkdtemp(join(tmpdir(), 'media-passthrough-'))

  try {
    const imageOut = await downloadDouyinImage(
      `http://127.0.0.1:${port}/image.webp`,
      dir,
      'fixture-image',
      () => {},
      AbortSignal.timeout(5000),
      '127.0.0.1'
    )
    const savedImage = await readFile(join(dir, imageOut.fileName))
    assert.equal(imageOut.size, image.length)
    assert.equal(savedImage.length, image.length)
    assert.equal(sha256(savedImage), sha256(image))

    const videoOut = await downloadKuaishouVideo(
      `http://127.0.0.1:${port}/video.mp4`,
      dir,
      'fixture-video',
      () => {},
      AbortSignal.timeout(5000),
      '127.0.0.1'
    )
    const savedVideo = await readFile(join(dir, videoOut.fileName))
    assert.equal(videoOut.size, video.length)
    assert.equal(savedVideo.length, video.length)
    assert.equal(sha256(savedVideo), sha256(video))
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
    await rm(dir, { recursive: true, force: true })
  }
})

test('抖音下载逐跳校验跳转域名，不允许跳到白名单外', async () => {
  const server = createServer((request, response) => {
    if (request.url === '/redirect') {
      response.writeHead(302, { location: `http://localhost:${port}/evil.webp` })
      response.end()
      return
    }
    response.writeHead(200, { 'content-type': 'image/webp' })
    response.end('evil')
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const port = (server.address() as { port: number }).port
  const dir = await mkdtemp(join(tmpdir(), 'media-passthrough-redirect-'))
  try {
    await assert.rejects(
      () =>
        downloadDouyinImage(
          `http://127.0.0.1:${port}/redirect`,
          dir,
          'redirect-image',
          () => {},
          AbortSignal.timeout(5000),
          '127.0.0.1'
        ),
      (error: unknown) => error instanceof AppError && error.code === 'DOWNLOAD_FAILED'
    )
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()))
    await rm(dir, { recursive: true, force: true })
  }
})
