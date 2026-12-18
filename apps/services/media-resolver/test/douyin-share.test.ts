import assert from 'node:assert/strict'
import { test } from 'node:test'
import { extractRouterData, readShareItem, toResolvedMedia } from '../douyin/share.ts'
import { planDouyinQuality, ratiosForMaxHeight } from '../douyin/format.ts'

function shareHtml(payload: unknown) {
  return `<html><script>window._ROUTER_DATA = ${JSON.stringify(payload)};</script></html>`
}

const videoHtml = shareHtml({
  loaderData: {
    'video_(id)/page': {
      videoInfoRes: {
        item_list: [
          {
            aweme_id: '7624728488368732900',
            desc: '含 } 和 { 的文案 #测试',
            create_time: 1782648326,
            author: { nickname: '作者甲' },
            video: {
              play_addr: { uri: 'v0300fg10000abc' },
              cover: { url_list: ['https://p3.douyinpic.com/cover.webp'] },
              duration: 15000,
              width: 1080,
              height: 1920
            }
          }
        ]
      }
    },
    video_layout: { layout: 'x' }
  },
  errors: null
})

const noteHtml = shareHtml({
  loaderData: {
    'note_(id)/page': {
      videoInfoRes: {
        item_list: [
          {
            aweme_id: '7643104807914401929',
            desc: '图文作品',
            author: { nickname: '作者乙' },
            images: [
              {
                url_list: ['https://p5.douyinpic.com/clean~tplv-dy-aweme-images:q75.webp'],
                download_url_list: ['https://p5.douyinpic.com/water~tplv-dy-water-v2.webp'],
                width: 1080,
                height: 1920
              },
              {
                url_list: ['https://p26.douyinpic.com/clean2~tplv-dy-aweme-images:q75.webp'],
                width: 1080,
                height: 1920
              }
            ]
          }
        ]
      }
    }
  }
})

test('解析分享页 SSR 数据', () => {
  const data = extractRouterData(videoHtml)
  assert.ok(data?.loaderData)
  assert.ok(data.loaderData['video_(id)/page'])
})

test('大括号出现在字符串里也能正确切分', () => {
  const item = readShareItem(videoHtml, 'video')
  assert.equal(item?.desc, '含 } 和 { 的文案 #测试')
})

test('视频作品映射到播放 uri', () => {
  const item = readShareItem(videoHtml, 'video')
  assert.ok(item)
  const resolved = toResolvedMedia(item, '7624728488368732900')
  assert.equal(resolved.kind, 'video')
  assert.equal(resolved.title, '含 } 和 { 的文案 #测试')
  assert.equal(resolved.author, '作者甲')
  assert.equal(resolved.durationMs, 15000)
  assert.equal(resolved.items.length, 2)
  assert.equal(resolved.items[0]?.source, 'v0300fg10000abc')
  assert.equal(resolved.items[0]?.kind, 'video')
  assert.equal(resolved.items[1]?.kind, 'audio')
  assert.equal(resolved.items[1]?.label, '音频（AAC_抽轨）')
  assert.equal(resolved.items[1]?.extractFromBase, resolved.items[0]?.fileNameBase)
  assert.equal(resolved.items[1]?.fileNameBase, `${resolved.items[0]?.fileNameBase}_音频`)
  assert.equal(resolved.cover, 'https://p3.douyinpic.com/cover.webp')
})

test('图文只使用无水印地址', () => {
  const item = readShareItem(noteHtml, 'note')
  assert.ok(item)
  const resolved = toResolvedMedia(item, '7643104807914401929')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.items.length, 2)
  assert.equal(resolved.items[0]?.label, '1080×1920')
  for (const media of resolved.items) {
    assert.equal(media.source.includes('water-v2'), false)
    assert.equal(media.source.includes('aweme-images'), true)
  }
})

test('请求 video 时也能读到 note 页面', () => {
  const item = readShareItem(noteHtml, 'video')
  assert.ok(item)
  assert.equal(item?.aweme_id, '7643104807914401929')
})

test('没有媒体地址时返回空列表', () => {
  const html = shareHtml({
    loaderData: {
      'video_(id)/page': {
        videoInfoRes: { item_list: [{ aweme_id: '1', desc: '空' }] }
      }
    }
  })
  const item = readShareItem(html, 'video')
  assert.ok(item)
  assert.equal(toResolvedMedia(item, '1').items.length, 0)
})

test('画质上限决定抖音请求档位顺序', () => {
  assert.deepEqual(ratiosForMaxHeight(undefined), ['1080p', '720p', '540p'])
  assert.deepEqual(ratiosForMaxHeight(2160), ['1080p', '720p', '540p'])
  assert.deepEqual(ratiosForMaxHeight(1080), ['1080p', '720p', '540p'])
  assert.deepEqual(ratiosForMaxHeight(720), ['720p', '540p'])
})

test('画质上限传给抖音视频与抽轨音频条目', () => {
  const item = readShareItem(videoHtml, 'video')
  assert.ok(item)
  const resolved = toResolvedMedia(item, '1', 720)
  assert.equal(resolved.items[0]?.maxHeight, 720)
  assert.equal(resolved.items[1]?.maxHeight, 720)
})

test('抖音可用档位全部高于上限时标记 tooLow 并退回最低档', () => {
  const plan = planDouyinQuality(['1080p'], 720)
  assert.equal(plan.tooLow, true)
  assert.deepEqual(plan.ratios, ['1080p'])
  assert.equal(plan.availableMaxHeight, 1080)
})

test('抖音可用档位低于上限时保留最高档并记录可用上限', () => {
  const plan = planDouyinQuality(['1080p', '720p'], 2160)
  assert.equal(plan.tooLow, false)
  assert.deepEqual(plan.ratios, ['1080p', '720p'])
  assert.equal(plan.availableMaxHeight, 1080)
})

test('抖音按上限过滤可用档位', () => {
  const plan = planDouyinQuality(['1080p', '720p'], 720)
  assert.equal(plan.tooLow, false)
  assert.deepEqual(plan.ratios, ['720p'])
  assert.equal(plan.availableMaxHeight, 1080)
})
