import assert from 'node:assert/strict'
import { test } from 'node:test'
import { enrichBaiduDirect } from '../baidu/direct.ts'
import { readBaiduData, toResolvedMedia } from '../baidu/share.ts'
import { nodeHost } from '../src/host-node.ts'
import type { ResolvedMedia } from '../src/platform.ts'

const videoPayload = {
  errno: '0',
  data: {
    id: '7559061383644706199',
    nid: 'sv_7559061383644706199',
    title: '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看',
    videoWidth: '540',
    videoHeight: '960',
    videoInfo: {
      posterImage: 'http://vd3.bdstatic.com/cover.jpg@f_auto',
      title: '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看',
      vid: '7559061383644706199',
      duration: '10',
      play_url: 'https://vd2.bdstatic.com/mda/540p.mp4?v_from_s=bdapp-resbox-hnb',
      width: '540',
      height: '960',
      clarityArr: [
        {
          key: '1080p',
          rank: 3,
          title: '蓝光',
          url: 'http://vd2.bdstatic.com/mda/1080p.mp4?v_from_s=bdapp-resbox-hnb',
          videoSize: 0.9,
          vodVideoHW: '1920$$1080'
        },
        {
          key: 'sc',
          rank: 2,
          url: 'https://vd2.bdstatic.com/mda/720p.mp4?v_from_s=bdapp-resbox-hnb',
          videoSize: 0.5,
          vodVideoHW: '1280$$720'
        },
        {
          key: 'sd',
          rank: 0,
          url: 'https://vd2.bdstatic.com/mda/540p.mp4?v_from_s=bdapp-resbox-hnb',
          videoSize: 0.4,
          vodVideoHW: '960$$540'
        }
      ]
    },
    author: {
      name: '笔筒山',
      publish_time: 1797135313
    }
  }
}

const dtPayload = {
  data: {
    nid: 'dt_5103763347339224743',
    author: { name: '热点点滴说', publish_time: 1797374030 },
    content: {
      dt: {
        title: [
          {
            type: 'text',
            content: '邳州一中校服美女火了！这才是青春该有的样子'
          }
        ],
        image_items: [
          {
            image_url: 'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc',
            hd_image_url:
              'https://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc',
            w_h_rate: 0.794,
            original: {
              width: 1080,
              height: 1360,
              size: 194994,
              url: 'http://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc'
            }
          }
        ]
      }
    }
  }
}

const newsPayload = {
  errno: '0',
  data: {
    pageInfo: {
      common: { title: '浅灰上衣搭配紧身牛仔裤，随性又凸显线条' },
      head: {
        resourcename: 'lv恋晶',
        updatetime: 1796358571000,
        attention: { name: 'lv恋晶' }
      },
      content: {
        imglist: {
          '6': {
            url: 'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg',
            width: 640,
            height: 1138,
            size: 69479,
            original: {
              url: 'https://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/resize,w_1242/watermark,text_abc',
              width: 1242,
              size: 698975
            }
          },
          '7': {
            url: 'https://pics2.baidu.com/feed/b.jpeg@f_auto?token=def&f=jpeg',
            width: 640,
            height: 1138,
            original: {
              url: 'https://pic.rmb.bdstatic.com/bjh/b.jpeg?x-bce-process=image/resize,w_1242',
              width: 1242
            }
          }
        }
      }
    }
  }
}

function pageHtml(payload: unknown, marker = 'window.jsonData') {
  return `<html><script>${marker} = ${JSON.stringify(payload)};</script></html>`
}

test('读取分享页 HTML 里的 jsonData', () => {
  const data = readBaiduData(pageHtml(videoPayload))
  assert.equal(data?.title, '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看')
  const globalData = readBaiduData(pageHtml(newsPayload, 'global.jsonData'))
  const pageInfo = globalData?.pageInfo as { common?: { title?: string } } | undefined
  assert.equal(pageInfo?.common?.title, '浅灰上衣搭配紧身牛仔裤，随性又凸显线条')
  assert.equal(readBaiduData('<html></html>'), null)
})

test('百度视频选最高清晰度、按竖屏修正分辨率并保留抽轨音频项', () => {
  const data = readBaiduData(pageHtml(videoPayload))
  assert.ok(data)
  const resolved = toResolvedMedia(data, 'sv_7559')
  assert.equal(resolved.platform, 'baidu')
  assert.equal(resolved.kind, 'video')
  assert.equal(resolved.title, '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看')
  assert.equal(resolved.author, '笔筒山')
  assert.equal(resolved.publishedAt, 1797135313000)
  assert.equal(resolved.durationMs, 10000)
  assert.equal(resolved.cover, 'https://vd3.bdstatic.com/cover.jpg@f_auto')
  assert.equal(resolved.qualityFallback, false)
  assert.equal(resolved.items.length, 4)
  assert.deepEqual(
    resolved.items.map((item) => item.label),
    ['1080×1920', '720×1280', '540×960', '音频（AAC_抽轨）']
  )
  const video = resolved.items[0]
  assert.equal(video?.kind, 'video')
  assert.equal(video?.label, '1080×1920')
  assert.equal(video?.width, 1080)
  assert.equal(video?.height, 1920)
  assert.equal(video?.source, 'https://vd2.bdstatic.com/mda/1080p.mp4?v_from_s=bdapp-resbox-hnb')
  assert.equal(video?.size, Math.round(0.9 * 1024 * 1024))
  assert.equal(resolved.items[1]?.label, '720×1280')
  assert.equal(resolved.items[2]?.label, '540×960')
  const audio = resolved.items[3]
  assert.equal(audio?.index, 3)
  assert.equal(audio?.kind, 'audio')
  assert.equal(audio?.label, '音频（AAC_抽轨）')
  assert.equal(audio?.extractFromBase, video?.fileNameBase)
  assert.equal(audio?.extractVideoSource, video?.source)
  assert.ok(resolved.coverCandidates?.some((item) => item.kind === 'origin'))
})

test('百度视频返回全部清晰度，画质上限只影响默认选中', () => {
  const data = readBaiduData(pageHtml(videoPayload))
  assert.ok(data)
  const capped = toResolvedMedia(data, 'sv_7559', { maxHeight: 720 })
  assert.equal(capped.items.length, 4)
  assert.deepEqual(
    capped.items.slice(0, 3).map((item) => item.label),
    ['1080×1920', '720×1280', '540×960']
  )
  assert.equal(capped.qualityFallback, false)

  const low = toResolvedMedia(data, 'sv_7559', { maxHeight: 480 })
  assert.equal(low.items.length, 4)
  assert.equal(low.qualityFallback, false)

  const above = toResolvedMedia(data, 'sv_7559', { maxHeight: 2160 })
  assert.equal(above.items[0]?.label, '1080×1920')
  assert.equal(above.qualityFallback, true)
})

test('百度动态图文取无水印原图，直链模式改用 CORS 图片', () => {
  const data = readBaiduData(pageHtml(dtPayload))
  assert.ok(data)
  const resolved = toResolvedMedia(data, 'dt_5103')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.title, '邳州一中校服美女火了！这才是青春该有的样子')
  assert.equal(resolved.author, '热点点滴说')
  assert.equal(resolved.publishedAt, 1797374030000)
  assert.equal(resolved.cover, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg')
  const image = resolved.items[0]
  assert.equal(image?.kind, 'image')
  assert.equal(image?.source, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg')
  assert.equal(image?.label, '1080×1360')
  assert.equal(image?.size, 194994)
  assert.deepEqual(image?.fallbackSources, [
    'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc'
  ])

  const direct = toResolvedMedia(data, 'dt_5103', { direct: true })
  assert.equal(
    direct.items[0]?.source,
    'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc'
  )
  assert.equal(direct.items[0]?.fallbackSources, undefined)
})

test('百度资讯图文兼容 imglist 对象并推导原图尺寸', () => {
  const data = readBaiduData(pageHtml(newsPayload, 'global.jsonData'))
  assert.ok(data)
  const resolved = toResolvedMedia(data, 'news_1032')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.author, 'lv恋晶')
  assert.equal(resolved.publishedAt, 1796358571000)
  assert.equal(resolved.items.length, 2)
  const first = resolved.items[0]
  assert.equal(first?.source, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg')
  assert.equal(first?.label, '1242×2208')
  assert.equal(first?.size, 698975)
  assert.deepEqual(first?.fallbackSources, [
    'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg'
  ])
  assert.equal(resolved.items[1]?.source, 'https://pic.rmb.bdstatic.com/bjh/b.jpeg')
})

test('直链探测补齐视频与图片的精确大小和 CORS 地址', async () => {
  const originalFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request) => {
    const url = String(input)
    const isVideo = url.includes('.mp4')
    return new Response(null, {
      status: 206,
      headers: {
        'content-type': isVideo ? 'video/mp4' : 'image/jpeg',
        'content-range': isVideo ? 'bytes 0-0/920020' : 'bytes 0-0/142275',
        'access-control-allow-origin': '*'
      }
    })
  }) as typeof fetch
  try {
    const resolved: ResolvedMedia = {
      platform: 'baidu',
      kind: 'video',
      title: '测试',
      items: [
        {
          index: 0,
          kind: 'video',
          label: '1080×1920',
          fileNameBase: 'base',
          source: 'https://vd2.bdstatic.com/video.mp4'
        }
      ]
    }
    await enrichBaiduDirect(resolved, AbortSignal.timeout(2000), nodeHost)
    assert.equal(resolved.items[0]?.direct?.openUrl, 'https://vd2.bdstatic.com/video.mp4')
    assert.equal(resolved.items[0]?.direct?.fetchUrl, 'https://vd2.bdstatic.com/video.mp4')
    assert.equal(resolved.items[0]?.direct?.size, 920020)
  } finally {
    globalThis.fetch = originalFetch
  }
})
