import assert from 'node:assert/strict'
import { test } from 'node:test'
import { enrichDouyinDirect } from '../douyin/direct.ts'
import { nodeHost } from '../src/host-node.ts'
import type { ResolvedMedia } from '../src/platform.ts'

test('抖音 CDN 探测失败时仍返回播放地址，交给客户端跟随 302', async () => {
  const originalFetch = globalThis.fetch
  globalThis.fetch = async () => new Response('blocked', { status: 403 })
  try {
    const resolved: ResolvedMedia = {
      platform: 'douyin',
      kind: 'video',
      title: '测试',
      items: [
        {
          index: 0,
          kind: 'video',
          label: '待下载',
          fileNameBase: 'base',
          source: 'video-id'
        },
        {
          index: 1,
          kind: 'audio',
          label: '音频（AAC_抽轨）',
          fileNameBase: 'base_音频',
          source: 'video-id',
          extractFromBase: 'base'
        }
      ]
    }

    await enrichDouyinDirect(resolved, 1080, AbortSignal.timeout(2000), nodeHost)
    assert.equal(resolved.items.length, 4)
    assert.deepEqual(
      resolved.items.map((item) => item.label),
      ['1080p', '720p', '540p', '音频（AAC_抽轨）']
    )
    assert.match(resolved.items[0]?.direct?.openUrl ?? '', /aweme\/v1\/play/)
    assert.match(resolved.items[0]?.direct?.openUrl ?? '', /ratio=1080p/)
    assert.equal(resolved.items[0]?.direct?.fetchUrl, undefined)
    assert.match(resolved.items[1]?.direct?.openUrl ?? '', /ratio=720p/)
    assert.match(resolved.items[2]?.direct?.openUrl ?? '', /ratio=540p/)
    assert.equal(resolved.items[3]?.index, 3)
    assert.equal(resolved.items[3]?.direct?.reason, 'AUDIO_REQUIRES_FFMPEG')
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('抖音跟完 302 但探测失败时，仍把 CDN 地址交给设备直接下载', async () => {
  const originalFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input)
    if (url.includes('/aweme/v1/play/')) {
      return new Response(null, {
        status: 302,
        headers: { location: 'https://v5-colda.douyinvod.com/video/tos/test.mp4' }
      })
    }
    throw new Error('cdn blocked from datacenter')
  }) as typeof fetch

  try {
    const resolved: ResolvedMedia = {
      platform: 'douyin',
      kind: 'video',
      title: '测试',
      items: [
        {
          index: 0,
          kind: 'video',
          label: '待下载',
          fileNameBase: 'base',
          source: 'video-id'
        }
      ]
    }

    await enrichDouyinDirect(resolved, 1080, AbortSignal.timeout(2000), nodeHost)
    assert.equal(resolved.items[0]?.label, '1080p')
    assert.equal(
      resolved.items[0]?.direct?.fetchUrl,
      'https://v5-colda.douyinvod.com/video/tos/test.mp4'
    )
    assert.equal(resolved.items[0]?.direct?.size, undefined)
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('抖音最高档探测成功时按已探测最高档判断画质兜底', async () => {
  const originalFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input)
    if (url.includes('/aweme/v1/play/')) {
      if (url.includes('ratio=1080p')) {
        return new Response(null, {
          status: 302,
          headers: { location: 'https://v5-colda.douyinvod.com/video/tos/1080.mp4' }
        })
      }
      return new Response('unavailable', { status: 403 })
    }
    if (url === 'https://v5-colda.douyinvod.com/video/tos/1080.mp4') {
      return new Response(null, {
        status: 206,
        headers: {
          'content-type': 'video/mp4',
          'content-range': 'bytes 0-0/123456',
          'access-control-allow-origin': '*'
        }
      })
    }
    throw new Error(`unexpected fetch: ${url}`)
  }) as typeof fetch
  try {
    const resolved: ResolvedMedia = {
      platform: 'douyin',
      kind: 'video',
      title: '测试',
      items: [
        {
          index: 0,
          kind: 'video',
          label: '待下载',
          fileNameBase: 'base',
          source: 'video-id'
        }
      ]
    }
    await enrichDouyinDirect(resolved, 1080, AbortSignal.timeout(2000), nodeHost)
    assert.equal(resolved.items.length, 3)
    assert.equal(resolved.items[0]?.label, '1080p')
    assert.equal(
      resolved.items[0]?.direct?.fetchUrl,
      'https://v5-colda.douyinvod.com/video/tos/1080.mp4'
    )
    assert.equal(resolved.items[0]?.direct?.size, 123456)
    assert.equal(resolved.qualityFallback, undefined)

    const above: ResolvedMedia = {
      ...resolved,
      qualityFallback: undefined,
      items: [
        { index: 0, kind: 'video', label: '待下载', fileNameBase: 'base', source: 'video-id' }
      ]
    }
    await enrichDouyinDirect(above, 2160, AbortSignal.timeout(2000), nodeHost)
    assert.equal(above.qualityFallback, true)
  } finally {
    globalThis.fetch = originalFetch
  }
})
