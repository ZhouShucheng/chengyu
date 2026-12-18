import assert from 'node:assert/strict'
import { test } from 'node:test'
import type { DashStream, DynamicMajor } from '../bilibili/api.ts'
import { resolveBilibili } from '../bilibili/resolve.ts'
import { resetBuvidCache } from '../bilibili/api.ts'
import type { MediaHost } from '../src/host.ts'
import { nodeHost } from '../src/host-node.ts'
import { collectDynamicImages, pickDashAudio, pickDashVideo } from '../bilibili/resolve.ts'

function stream(overrides: Partial<DashStream>): DashStream {
  return {
    id: 1,
    baseUrl: 'https://cdn.bilivideo.com/video.m4s',
    backupUrls: [],
    bandwidth: 1000,
    width: 640,
    height: 360,
    codecid: 7,
    ...overrides
  }
}

test('DASH 视频优先最大分辨率，同分辨率优先 avc', () => {
  const best = pickDashVideo([
    stream({ width: 1920, height: 1080, bandwidth: 900, codecid: 12 }),
    stream({ width: 1920, height: 1080, bandwidth: 800, codecid: 7 }),
    stream({ width: 1280, height: 720, bandwidth: 1200, codecid: 7 })
  ])
  assert.equal(best?.width, 1920)
  assert.equal(best?.codecid, 7)
  assert.equal(best?.bandwidth, 800)
})

test('DASH 画质上限过滤高于上限的流，4K 上限保留最高档', () => {
  const streams = [
    stream({ width: 3840, height: 2160, bandwidth: 5000, codecid: 12 }),
    stream({ width: 1920, height: 1080, bandwidth: 900, codecid: 7 }),
    stream({ width: 1280, height: 720, bandwidth: 700, codecid: 7 })
  ]
  assert.equal(pickDashVideo(streams, 1080)?.height, 1080)
  assert.equal(pickDashVideo(streams, 720)?.height, 720)
  assert.equal(pickDashVideo(streams, 2160)?.height, 2160)
  assert.equal(pickDashVideo(streams)?.height, 2160)
})

test('DASH 上限低于所有流时取最低档，不直接返回 null', () => {
  const streams = [stream({ width: 1920, height: 1080 }), stream({ width: 1280, height: 720 })]
  assert.equal(pickDashVideo(streams, 480)?.height, 720)
})

test('竖屏 DASH 按短边判断画质档位', () => {
  const streams = [
    stream({ width: 1080, height: 1920, bandwidth: 900 }),
    stream({ width: 720, height: 1280, bandwidth: 600 })
  ]
  assert.equal(pickDashVideo(streams, 720)?.height, 1280)
  assert.equal(pickDashVideo(streams, 1080)?.height, 1920)
})

test('DASH 音频选最高码率', () => {
  const best = pickDashAudio([
    stream({ id: 30216, bandwidth: 43_962 }),
    stream({ id: 30280, bandwidth: 203_786 })
  ])
  assert.equal(best?.id, 30280)
})

test('动态图片过滤非 B 站域名并去重', () => {
  const major: DynamicMajor = {
    draw: {
      items: [
        { src: 'http://i0.hdslb.com/a.png', width: 100, height: 200 },
        { src: 'http://i0.hdslb.com/a.png', width: 100, height: 200 },
        { src: 'https://evil.example.com/b.png', width: 1, height: 1 }
      ]
    },
    opus: { pics: [{ url: 'https://i1.hdslb.com/c.jpg', width: 300, height: 400 }] }
  }
  const images = collectDynamicImages(major)
  assert.deepEqual(
    images.map((image) => image.url),
    ['http://i0.hdslb.com/a.png', 'https://i1.hdslb.com/c.jpg']
  )
})

test('同档位按 AVC > HEVC > AV1 选编码', () => {
  const best = pickDashVideo([
    stream({ id: 80, width: 1920, height: 1080, bandwidth: 3000, codecid: 13 }),
    stream({ id: 80, width: 1920, height: 1080, bandwidth: 2000, codecid: 12 }),
    stream({ id: 80, width: 1920, height: 1080, bandwidth: 1000, codecid: 7 })
  ])
  assert.equal(best?.codecid, 7)
})

test('更高清晰度档位优先于低档位 AVC', () => {
  const best = pickDashVideo([
    stream({ id: 116, width: 1920, height: 1080, bandwidth: 900, codecid: 12 }),
    stream({ id: 80, width: 1920, height: 1080, bandwidth: 800, codecid: 7 })
  ])
  assert.equal(best?.id, 116)
  assert.equal(best?.codecid, 12)
})

test('B 站匿名解析枚举全部渐进式档位并保留抽轨音频', async () => {
  const anonymousHost: MediaHost = { ...nodeHost, getCredential: () => null }
  const originalFetch = globalThis.fetch
  const qns: number[] = []
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input)
    if (url.includes('/x/frontend/finger/spi')) {
      return Response.json({ code: 0, data: { b_3: 'BUVID3', b_4: 'BUVID4' } })
    }
    if (url.includes('/x/web-interface/view')) {
      return Response.json({
        code: 0,
        data: {
          bvid: 'BV1multi',
          aid: 1,
          title: '多档位视频',
          pic: 'https://i0.hdslb.com/cover.jpg',
          duration: 60,
          pubdate: 1700000000,
          owner: { name: '作者' },
          pages: [{ cid: 456, duration: 60, dimension: { width: 1920, height: 1080 } }]
        }
      })
    }
    if (url.includes('/x/player/playurl')) {
      const qn = Number(new URL(url).searchParams.get('qn'))
      qns.push(qn)
      const quality = qn === 64 ? 64 : qn === 32 ? 32 : 16
      return Response.json({
        code: 0,
        data: {
          quality,
          durl: [
            {
              url: `https://upos-sz-mirrorcos.bilivideo.com/${quality}.m4s`,
              backup_url: [],
              size: 1000
            }
          ]
        }
      })
    }
    throw new Error(`unexpected fetch: ${url}`)
  }) as typeof fetch
  try {
    resetBuvidCache(anonymousHost)
    const resolved = await resolveBilibili(
      'https://www.bilibili.com/video/BV1multi',
      AbortSignal.timeout(5000),
      { maxHeight: 720 },
      anonymousHost
    )
    assert.deepEqual(
      qns.sort((a, b) => b - a),
      [64, 32, 16]
    )
    assert.equal(resolved.items.length, 4)
    assert.deepEqual(
      resolved.items.map((item) => item.label),
      ['720p', '480p', '360p', '音频（AAC_抽轨）']
    )
    assert.equal(resolved.items[0]?.width, 1280)
    assert.equal(resolved.items[0]?.height, 720)
    assert.equal(resolved.items[1]?.width, 853)
    assert.equal(resolved.items[1]?.height, 480)
    const audio = resolved.items[3]
    assert.equal(audio?.index, 3)
    assert.equal(audio?.kind, 'audio')
    assert.equal(audio?.extractFromBase, resolved.items[0]?.fileNameBase)
    assert.equal(audio?.source, 'https://upos-sz-mirrorcos.bilivideo.com/64.m4s')
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('B 站 DASH 列出全部音频流（AAC / E-AC-3 / FLAC）与视频档位', async () => {
  const credentialHost: MediaHost = {
    ...nodeHost,
    getCredential: (platform) =>
      platform === 'bilibili' ? { cookie: 'SESSDATA=abc', updatedAt: 0, source: 'file' } : null
  }
  const originalFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input)
    if (url.includes('/x/web-interface/view')) {
      return Response.json({
        code: 0,
        data: {
          bvid: 'BV1dashmulti',
          aid: 1,
          title: '多音轨视频',
          pic: 'https://i0.hdslb.com/cover.jpg',
          duration: 60,
          pubdate: 1700000000,
          owner: { name: '作者' },
          pages: [{ cid: 456, duration: 60, dimension: { width: 1920, height: 1080 } }]
        }
      })
    }
    if (url.includes('/x/player/playurl')) {
      const parsed = new URL(url)
      assert.equal(parsed.searchParams.get('fnval'), '16')
      assert.equal(parsed.searchParams.get('qn'), '120')
      return Response.json({
        code: 0,
        data: {
          timelength: 60000,
          dash: {
            video: [
              {
                id: 80,
                base_url: 'https://upos.bilivideo.com/v1080.m4s',
                backup_url: [],
                bandwidth: 4_000_000,
                width: 1920,
                height: 1080,
                codecid: 7
              },
              {
                id: 80,
                base_url: 'https://upos.bilivideo.com/v1080-hevc.m4s',
                backup_url: [],
                bandwidth: 3_000_000,
                width: 1920,
                height: 1080,
                codecid: 12
              }
            ],
            audio: [
              {
                id: 30280,
                base_url: 'https://upos.bilivideo.com/a192.m4s',
                backup_url: [],
                bandwidth: 192_000,
                codecs: 'mp4a.40.2',
                mimeType: 'audio/mp4'
              },
              {
                id: 30216,
                base_url: 'https://upos.bilivideo.com/a64.m4s',
                backup_url: [],
                bandwidth: 64_000,
                codecs: 'mp4a.40.2',
                mimeType: 'audio/mp4'
              }
            ],
            dolby: {
              audio: [
                {
                  id: 30250,
                  base_url: 'https://upos.bilivideo.com/a-eac3.m4s',
                  backup_url: [],
                  bandwidth: 448_000,
                  codecs: 'ec-3',
                  mimeType: 'audio/mp4'
                }
              ]
            },
            flac: {
              audio: [
                {
                  id: 30251,
                  base_url: 'https://upos.bilivideo.com/a-flac.m4s',
                  backup_url: [],
                  bandwidth: 1_500_000,
                  codecs: 'fLaC',
                  mimeType: 'audio/mp4'
                }
              ]
            }
          }
        }
      })
    }
    throw new Error(`unexpected fetch: ${url}`)
  }) as typeof fetch
  try {
    const resolved = await resolveBilibili(
      'https://www.bilibili.com/video/BV1dashmulti',
      AbortSignal.timeout(5000),
      {},
      credentialHost
    )
    const videos = resolved.items.filter((item) => item.kind === 'video')
    const audios = resolved.items.filter((item) => item.kind === 'audio')
    assert.equal(videos.length, 2)
    assert.deepEqual(
      videos.map((item) => item.codec),
      ['avc', 'hevc']
    )
    assert.equal(audios.length, 4)
    assert.deepEqual(
      audios.map((item) => [item.codec, item.bitrate]),
      [
        ['flac', 1_500_000],
        ['eac3', 448_000],
        ['aac', 192_000],
        ['aac', 64_000]
      ]
    )
    assert.ok(audios.every((item) => item.audioDirect === true))
    assert.match(audios[0]?.fileNameBase ?? '', /_音频$/)
  } finally {
    globalThis.fetch = originalFetch
  }
})
