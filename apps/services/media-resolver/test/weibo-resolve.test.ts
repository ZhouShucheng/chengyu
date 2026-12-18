import assert from 'node:assert/strict'
import { test } from 'node:test'
import { DEFAULT_FILE_NAME_TEMPLATES } from '../src/filename.ts'
import { nodeHost } from '../src/host-node.ts'
import { toMediaPlan } from '../src/plan.ts'
import type { ResolvedMedia } from '../src/platform.ts'
import { enrichWeiboDirect } from '../weibo/direct.ts'
import { cleanWeiboText, resolveWeiboStatus, resolveWeiboVideoInfo } from '../weibo/share.ts'

const statusVideoPayload = {
  id: '5373174806220044',
  mid: '5373174806220044',
  created_at: 'Sun Dec 06 17:09:25 +0800 2026',
  text: '分享视频 <a href="https://video.weibo.com/show?fid=1034:5373110698836036">视频</a>',
  user: { id: 2610367125, screen_name: '烧妹嫣嫣' },
  pics: null,
  page_info: {
    type: 'video',
    object_type: 11,
    page_url: 'https://video.weibo.com/show?fid=1034%3A5373110698836036',
    page_title: '烧妹嫣嫣的微博视频',
    video_orientation: 'vertical',
    page_pic: {
      url: 'https://wx2.sinaimg.cn/orj480/cover.jpg',
      width: '480',
      height: '853'
    },
    media_info: {
      stream_url: 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
      stream_url_hd: 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
      duration: 15.301
    },
    urls: {
      mp4_720p_mp4:
        'https://f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
      mp4_hd_mp4:
        'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b',
      mp4_ld_mp4: 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b'
    }
  }
}

const componentPayload = {
  mid: 5373174806220044,
  id: '1034:5373110698836036',
  oid: '1034:5373110698836036',
  title: '烧妹嫣嫣的微博视频',
  author: '烧妹嫣嫣',
  nickname: '烧妹嫣嫣',
  text: '分享视频 ​',
  real_date: 1796532881,
  duration_time: 15.301,
  video_orientation: 'vertical',
  cover_image: '//wx2.sinaimg.cn/orj480/cover.jpg',
  stream_url: 'http://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
  urls: {
    '高清 720P': '//f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
    '标清 480P': '//f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b'
  }
}

const imagePayload = {
  id: '5376765628257103',
  mid: '5376765628257103',
  created_at: 'Wed Dec 16 14:58:04 +0800 2026',
  text: '第一行标题<br />正文含 &amp; 和 &lt;tag&gt;<span class="url-icon">表情</span>',
  user: { id: 5386924056, screen_name: '王玮晨' },
  pics: [
    {
      pid: 'a',
      url: 'https://wx3.sinaimg.cn/orj360/a.jpg',
      large: {
        size: 'large',
        url: 'https://wx3.sinaimg.cn/mw2000/a.jpg',
        geo: { width: '1179', height: '2006', croped: false }
      },
      original: { width: 1179, height: 2006, size: 525916 }
    },
    {
      pid: 'b',
      url: 'https://wx2.sinaimg.cn/orj360/b.jpg',
      large: {
        size: 'large',
        url: 'https://wx2.sinaimg.cn/mw2000/b.jpg',
        geo: { width: '2000', height: '2667', croped: false }
      }
    }
  ],
  page_info: { type: 'search_topic', object_type: 0 }
}

const retweetPayload = {
  created_at: 'Wed Dec 16 14:58:04 +0800 2026',
  text: '转发',
  user: { screen_name: '转发者' },
  pics: [],
  retweeted_status: {
    ...imagePayload,
    text: '原微博标题<br />原微博正文',
    user: { screen_name: '原作者' }
  }
}

test('微博视频状态选最高清晰度、保留抽轨音频与画质上限', () => {
  const resolved = resolveWeiboStatus(statusVideoPayload)
  assert.equal(resolved.platform, 'weibo')
  assert.equal(resolved.kind, 'video')
  assert.equal(resolved.title, '烧妹嫣嫣的微博视频')
  assert.equal(resolved.author, '烧妹嫣嫣')
  assert.equal(resolved.publishedAt, Date.UTC(2026, 11, 6, 9, 9, 25))
  assert.equal(resolved.durationMs, 15301)
  assert.equal(resolved.cover, 'https://wx2.sinaimg.cn/orj480/cover.jpg')
  assert.equal(resolved.qualityFallback, false)
  assert.equal(resolved.items.length, 3)
  assert.equal(resolved.items[0]?.label, '720×1280')
  assert.equal(resolved.items[1]?.label, '540×960')
  const video = resolved.items[0]
  assert.equal(video?.kind, 'video')
  assert.equal(video?.label, '720×1280')
  assert.match(video?.source ?? '', /\/u0\/hd\.mp4\?/)
  const audio = resolved.items[2]
  assert.equal(audio?.index, 2)
  assert.equal(audio?.kind, 'audio')
  assert.equal(audio?.label, '音频（AAC_抽轨）')
  assert.equal(audio?.extractFromBase, video?.fileNameBase)
  assert.equal(audio?.extractVideoSource, video?.source)
  assert.ok(resolved.coverCandidates?.some((item) => item.kind === 'origin'))

  const capped = resolveWeiboStatus(statusVideoPayload, 'weibo', { maxHeight: 540 })
  assert.equal(capped.items.length, 3)
  assert.equal(capped.items[0]?.label, '720×1280')
  assert.equal(capped.items[1]?.label, '540×960')
  assert.equal(capped.qualityFallback, false)

  const above = resolveWeiboStatus(statusVideoPayload, 'weibo', { maxHeight: 2160 })
  assert.equal(above.items[0]?.label, '720×1280')
  assert.equal(above.qualityFallback, true)

  const below = resolveWeiboStatus(statusVideoPayload, 'weibo', { maxHeight: 480 })
  assert.equal(below.items.length, 3)
  assert.equal(below.qualityFallback, false)
})

test('微博组件视频页解析标题、作者、封面与多档清晰度', () => {
  const resolved = resolveWeiboVideoInfo(componentPayload, '5373110698836036')
  assert.equal(resolved.platform, 'weibo')
  assert.equal(resolved.kind, 'video')
  assert.equal(resolved.title, '烧妹嫣嫣的微博视频')
  assert.equal(resolved.author, '烧妹嫣嫣')
  assert.equal(resolved.publishedAt, 1796532881000)
  assert.equal(resolved.durationMs, 15301)
  assert.equal(resolved.cover, 'https://wx2.sinaimg.cn/orj480/cover.jpg')
  assert.equal(resolved.items.length, 3)
  assert.equal(resolved.items[0]?.label, '720×1280')
  assert.equal(
    resolved.items[0]?.source,
    'https://f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a'
  )
  assert.equal(resolved.items[1]?.label, '540×960')
  assert.equal(resolved.items[2]?.kind, 'audio')

  const capped = resolveWeiboVideoInfo(componentPayload, '5373110698836036', { maxHeight: 540 })
  assert.equal(capped.items.length, 3)
  assert.equal(capped.items[0]?.label, '720×1280')
  assert.equal(capped.items[1]?.label, '540×960')
})

test('微博图文取最大尺寸原图、保留缩略图备用地址并支持转发回退', () => {
  const resolved = resolveWeiboStatus(imagePayload)
  assert.equal(resolved.platform, 'weibo')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.title, '第一行标题')
  assert.equal(resolved.desc, '第一行标题\n正文含 & 和 <tag>表情')
  assert.equal(resolved.author, '王玮晨')
  assert.equal(resolved.publishedAt, Date.UTC(2026, 11, 16, 6, 58, 4))
  assert.equal(resolved.cover, 'https://wx3.sinaimg.cn/mw2000/a.jpg')
  assert.equal(resolved.items.length, 2)
  const first = resolved.items[0]
  assert.equal(first?.kind, 'image')
  assert.equal(first?.label, '1179×2006')
  assert.equal(first?.source, 'https://wx3.sinaimg.cn/mw2000/a.jpg')
  assert.deepEqual(first?.fallbackSources, ['https://wx3.sinaimg.cn/orj360/a.jpg'])
  assert.equal(first?.size, 525916)
  assert.equal(resolved.items[1]?.label, '2000×2667')
  assert.equal(resolved.items[1]?.size, undefined)

  const retweeted = resolveWeiboStatus(retweetPayload)
  assert.equal(retweeted.kind, 'images')
  assert.equal(retweeted.author, '原作者')
  assert.equal(retweeted.title, '原微博标题')
  assert.equal(retweeted.items.length, 2)

  assert.throws(
    () => resolveWeiboStatus({ text: '纯文字没有图片', pics: [] }),
    (error: unknown) => (error as { code?: string }).code === 'NO_MEDIA'
  )
})

test('微博直链探测携带 Referer，补大小但不伪造 CORS 地址', async () => {
  const originalFetch = globalThis.fetch
  const seenHeaders: Array<Record<string, string>> = []
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input)
    assert.ok(
      url.startsWith('https://f.video.weibocdn.com/') || url.startsWith('https://wx3.sinaimg.cn/')
    )
    seenHeaders.push(init?.headers as Record<string, string>)
    const isVideo = url.includes('.mp4')
    return new Response(null, {
      status: 206,
      headers: {
        'content-type': isVideo ? 'video/mp4' : 'image/jpeg',
        'content-range': isVideo ? 'bytes 0-0/1859803' : 'bytes 0-0/525916',
        'access-control-allow-origin': 'https://weibo.com'
      }
    })
  }) as typeof fetch
  try {
    const resolved: ResolvedMedia = {
      platform: 'weibo',
      kind: 'images',
      title: '测试',
      items: [
        {
          index: 0,
          kind: 'image',
          label: '1179×2006',
          fileNameBase: 'base_1',
          source: 'https://wx3.sinaimg.cn/mw2000/a.jpg'
        }
      ]
    }
    await enrichWeiboDirect(resolved, AbortSignal.timeout(2000), nodeHost)
    assert.equal(resolved.items[0]?.direct?.openUrl, 'https://wx3.sinaimg.cn/mw2000/a.jpg')
    assert.equal(resolved.items[0]?.direct?.fetchUrl, undefined)
    assert.equal(resolved.items[0]?.direct?.size, 525916)
    assert.equal(seenHeaders[0]?.referer, 'https://weibo.com/')
    assert.ok(seenHeaders[0]?.['user-agent'])
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('微博计划映射添加 Referer 请求头，短链和接口链路可解析', async () => {
  const originalFetch = globalThis.fetch
  const requests: Array<{ url: string; method: string; headers: Headers; body?: string }> = []
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input)
    const headers = new Headers(init?.headers)
    const method = init?.method ?? 'GET'
    const body = typeof init?.body === 'string' ? init.body : undefined
    requests.push({ url, method, headers, body })
    if (url === 'https://t.cn/AXHoFTgT') {
      return new Response(null, {
        status: 302,
        headers: { location: 'https://weibo.com/12345/Abcdef123' }
      })
    }
    if (url.startsWith('https://m.weibo.cn/statuses/show?')) {
      return new Response(JSON.stringify({ ok: 1, data: imagePayload }), {
        status: 200,
        headers: { 'content-type': 'application/json' }
      })
    }
    if (url.startsWith('https://h5.video.weibo.com/api/component?')) {
      return new Response(
        JSON.stringify({ code: '100000', data: { Component_Play_Playinfo: componentPayload } }),
        { status: 200, headers: { 'content-type': 'application/json' } }
      )
    }
    if (url.startsWith('https://wx3.sinaimg.cn/') || url.startsWith('https://wx2.sinaimg.cn/')) {
      return new Response(null, {
        status: 206,
        headers: {
          'content-type': 'image/jpeg',
          'content-range': 'bytes 0-0/525916',
          'access-control-allow-origin': 'https://weibo.com'
        }
      })
    }
    if (url.startsWith('https://f.video.weibocdn.com/')) {
      return new Response(null, {
        status: 206,
        headers: {
          'content-type': 'video/mp4',
          'content-range': 'bytes 0-0/1859803',
          'access-control-allow-origin': 'https://weibo.com'
        }
      })
    }
    throw new Error(`unexpected request: ${method} ${url}`)
  }) as typeof fetch
  try {
    const { resolveWeibo } = await import('../weibo/resolve.ts')
    const images = await resolveWeibo(
      'https://t.cn/AXHoFTgT',
      AbortSignal.timeout(3000),
      { plan: true },
      nodeHost
    )
    assert.equal(images.platform, 'weibo')
    assert.equal(images.kind, 'images')
    assert.equal(images.items[0]?.direct?.size, 525916)
    const shortReq = requests.find((item) => item.url === 'https://t.cn/AXHoFTgT')
    assert.equal(shortReq?.method, 'GET')
    const statusReq = requests.find((item) =>
      item.url.startsWith('https://m.weibo.cn/statuses/show?')
    )
    assert.equal(statusReq?.headers.get('x-requested-with'), 'XMLHttpRequest')
    assert.equal(statusReq?.headers.get('referer'), 'https://m.weibo.cn/')

    const plan = toMediaPlan(images, DEFAULT_FILE_NAME_TEMPLATES, nodeHost)
    assert.equal(plan.platform, 'weibo')
    assert.deepEqual(plan.assets[0]?.headers, {
      referer: 'https://weibo.com/',
      'user-agent': nodeHost.userAgent
    })

    const video = await resolveWeibo(
      'https://video.weibo.com/show?fid=1034:5373110698836036',
      AbortSignal.timeout(3000),
      { plan: true },
      nodeHost
    )
    assert.equal(video.kind, 'video')
    assert.equal(video.items[0]?.direct?.size, 1859803)
    const compReq = requests.find((item) =>
      item.url.startsWith('https://h5.video.weibo.com/api/component?')
    )
    assert.equal(compReq?.method, 'POST')
    assert.equal(compReq?.headers.get('PAGE-REFERER'), '/show/1034:5373110698836036')
    assert.equal(
      compReq?.headers.get('referer'),
      'https://h5.video.weibo.com/show/1034:5373110698836036'
    )
    assert.match(compReq?.body ?? '', /Component_Play_Playinfo/)
    const videoPlan = toMediaPlan(video, DEFAULT_FILE_NAME_TEMPLATES, nodeHost)
    assert.equal(videoPlan.assets.length, 3)
    assert.equal(videoPlan.assets[0]?.role, 'video')
    assert.equal(videoPlan.assets[1]?.role, 'video')
    assert.equal(videoPlan.assets[2]?.url, null)
    assert.equal(videoPlan.assets[2]?.extractFromIndex, 0)
    assert.deepEqual(videoPlan.assets[0]?.headers, {
      referer: 'https://weibo.com/',
      'user-agent': nodeHost.userAgent
    })
  } finally {
    globalThis.fetch = originalFetch
  }
})

test('微博正文里超出 Unicode 范围的实体不会抛异常', () => {
  assert.equal(cleanWeiboText('&#x110000; &#99999999; 正常'), '&#x110000; &#99999999; 正常')
})
