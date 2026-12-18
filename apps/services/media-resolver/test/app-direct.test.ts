import assert from 'node:assert/strict'
import { test } from 'node:test'
import { buildServer } from '../src/app.ts'
import type { PlatformAdapter } from '../src/platform.ts'

const adapter: PlatformAdapter = {
  id: 'douyin',
  hosts: ['douyin.com'],
  match(input) {
    return input.includes('mock-direct')
  },
  async resolve(_input, _signal, options) {
    assert.equal(options?.direct, true, '/api/direct 必须走直链模式')
    return {
      platform: 'douyin',
      kind: 'video',
      title: '直链视频',
      author: '作者',
      items: [
        {
          index: 0,
          kind: 'video',
          label: '1080p',
          fileNameBase: 'base',
          source: 'video-id',
          direct: {
            openUrl: 'https://cdn.example.com/video.mp4',
            fetchUrl: 'https://cdn.example.com/video.mp4',
            size: 2048
          }
        },
        {
          index: 1,
          kind: 'audio',
          label: '音频（AAC_抽轨）',
          fileNameBase: 'base_音频',
          source: 'video-id',
          direct: { reason: 'AUDIO_REQUIRES_FFMPEG' }
        }
      ]
    }
  },
  download() {
    return Promise.reject(new Error('直链模式不应下载'))
  }
}

test('/api/direct 只解析并返回直链，不创建任务', async () => {
  const app = buildServer({ token: 'test-token', adapters: [adapter] })
  try {
    const response = await app.inject({
      method: 'POST',
      url: '/api/direct',
      headers: {
        authorization: 'Bearer test-token',
        'content-type': 'application/json'
      },
      payload: {
        text: 'mock-direct',
        maxHeight: 480,
        fileNameTemplate: { video: '{title}_{label}', images: '{title}_{index}' }
      }
    })

    assert.equal(response.statusCode, 200)
    const body = response.json() as {
      result?: {
        kind: string
        title: string
        items: Array<{
          kind: string
          fileName: string
          url?: string
          fetchUrl?: string
          reason?: string
          size?: number
        }>
      }
      job?: unknown
      error?: { code?: string }
    }
    assert.equal(body.error, undefined)
    assert.equal(body.job, undefined)
    assert.equal(body.result?.kind, 'video')
    assert.equal(body.result?.title, '直链视频')
    assert.equal(body.result?.items[0]?.fileName, '直链视频_1080p.mp4')
    assert.equal(body.result?.items[0]?.fetchUrl, 'https://cdn.example.com/video.mp4')
    assert.equal(body.result?.items[0]?.size, 2048)
    assert.equal(body.result?.items[1]?.reason, 'AUDIO_REQUIRES_FFMPEG')
  } finally {
    await app.close()
  }
})
