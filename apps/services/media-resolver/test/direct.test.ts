import assert from 'node:assert/strict'
import { test } from 'node:test'
import { mapLimit, parseTotalSize, toPublicDirectResult } from '../src/direct.ts'
import { DEFAULT_FILE_NAME_TEMPLATES } from '../src/filename.ts'
import type { ResolvedMedia } from '../src/platform.ts'

test('从 Range 或 Content-Length 读取文件总大小', () => {
  assert.equal(parseTotalSize(new Headers({ 'content-range': 'bytes 0-0/2486698' })), 2486698)
  assert.equal(parseTotalSize(new Headers({ 'content-length': '908302' })), 908302)
  assert.equal(parseTotalSize(new Headers({})), undefined)
})

test('直链结果保留地址、大小、原因和模板文件名', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'video',
    title: '测试视频',
    author: '测试作者',
    publishedAt: Date.UTC(2026, 11, 4),
    items: [
      {
        index: 0,
        kind: 'video',
        label: '1080p',
        fileNameBase: 'video_base',
        source: 'video-id',
        width: 1080,
        height: 1920,
        codec: 'avc',
        bitrate: 2_300_000,
        direct: {
          openUrl: 'https://cdn.example.com/a.mp4',
          fetchUrl: 'https://cdn.example.com/a.mp4',
          size: 1234
        }
      },
      {
        index: 1,
        kind: 'audio',
        label: '音频（AAC_抽轨）',
        fileNameBase: 'video_base_音频',
        source: 'video-id',
        direct: { reason: 'AUDIO_REQUIRES_FFMPEG' }
      }
    ]
  }

  const result = toPublicDirectResult(resolved, DEFAULT_FILE_NAME_TEMPLATES)
  assert.equal(result.items.length, 2)
  const [video, audio] = result.items
  assert.equal(video?.kind, 'video')
  assert.equal(video?.size, 1234)
  assert.equal(video?.url, 'https://cdn.example.com/a.mp4')
  assert.equal(video?.fetchUrl, 'https://cdn.example.com/a.mp4')
  assert.equal(video?.width, 1080)
  assert.equal(video?.height, 1920)
  assert.equal(video?.codec, 'avc')
  assert.equal(video?.bitrate, 2_300_000)
  assert.match(video?.fileName ?? '', /测试视频/)
  assert.ok(video?.fileName.endsWith('.mp4'))
  assert.equal(audio?.reason, 'AUDIO_REQUIRES_FFMPEG')
  assert.ok(audio?.fileName.endsWith('_音频.m4a'))
  assert.equal(audio?.url, undefined)
  assert.equal(audio?.fetchUrl, undefined)
})

test('图文结果生成 archiveBase，并按序号命名图片', () => {
  const resolved: ResolvedMedia = {
    platform: 'kuaishou',
    kind: 'images',
    title: '测试图文',
    author: '测试作者',
    cover: 'https://cdn.example.com/cover.jpg',
    items: [1, 2].map((index) => ({
      index: index - 1,
      kind: 'image' as const,
      label: '1080×1920',
      fileNameBase: `image_${index}`,
      source: `https://cdn.example.com/${index}.jpg`,
      direct: {
        openUrl: `https://cdn.example.com/${index}.jpg`,
        fetchUrl: `https://cdn.example.com/${index}.jpg`,
        size: 2048
      }
    }))
  }

  const result = toPublicDirectResult(resolved, DEFAULT_FILE_NAME_TEMPLATES)
  assert.ok(result.archiveBase)
  assert.equal(result.items[0]?.fileName, `${result.archiveBase}_1.jpg`)
  assert.match(result.items[1]?.fileName ?? '', /_2\.jpg$/)
  assert.equal(result.items[0]?.fetchUrl, 'https://cdn.example.com/1.jpg')
})

test('直链说明原样传给前端', () => {
  const resolved: ResolvedMedia = {
    platform: 'bilibili',
    kind: 'video',
    title: 'B 站视频',
    directNotices: ['B 站 1080P 及以上需要完整版软件合流下载'],
    items: [
      {
        index: 0,
        kind: 'video',
        label: '720p',
        fileNameBase: 'video',
        source: 'https://cdn.example.com/720.mp4',
        direct: { openUrl: 'https://cdn.example.com/720.mp4', size: 100 }
      }
    ]
  }

  const result = toPublicDirectResult(resolved, DEFAULT_FILE_NAME_TEMPLATES)
  assert.deepEqual(result.notices, ['B 站 1080P 及以上需要完整版软件合流下载'])
  assert.equal(result.items[0]?.fetchUrl, undefined)
})

test('mapLimit 保持结果顺序并限制并发', async () => {
  let active = 0
  let peak = 0
  const results = await mapLimit([1, 2, 3, 4, 5], 2, async (value) => {
    active += 1
    peak = Math.max(peak, active)
    await new Promise((resolve) => setTimeout(resolve, 5))
    active -= 1
    return value * 2
  })
  assert.deepEqual(results, [2, 4, 6, 8, 10])
  assert.ok(peak <= 2, `并发超过限制：${peak}`)
})
