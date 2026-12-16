import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  extractUrl,
  isShortLink,
  isWeiboHost,
  isWeiboMediaHost,
  parseWeiboLink,
  safeBaseName,
  toWeiboMediaUrl
} from '../weibo/url.ts'

test('从微博 App 分享文案提取链接并识别短链', () => {
  assert.equal(
    extractUrl(
      '【视频】https://video.weibo.com/show?fid=1034:5373110698836036 分享视频 复制此链接，打开微博查看'
    ),
    'https://video.weibo.com/show?fid=1034:5373110698836036'
  )
  assert.equal(
    extractUrl('https://weibo.com/5386924056/5376765628257103?refer_flag=1001030103_'),
    'https://weibo.com/5386924056/5376765628257103?refer_flag=1001030103_'
  )
  assert.equal(extractUrl('https://t.cn/AXHoFTgT'), 'https://t.cn/AXHoFTgT')
  assert.equal(extractUrl('https://example.com/5386924056/5376765628257103'), null)
  assert.equal(extractUrl('https://weibo.com.evil.com/1/abc'), null)
  assert.equal(extractUrl('https://pan.baidu.com/s/abc'), null)
  assert.equal(isWeiboHost('video.weibo.com'), true)
  assert.equal(isWeiboHost('weibo.com.evil.com'), false)
  assert.equal(isShortLink(new URL('https://t.cn/AXHoFTgT')), true)
  assert.equal(isShortLink(new URL('https://weibo.com/1/abc')), false)
})

test('识别微博视频页、状态页与 alphanumeric mblogid', () => {
  assert.deepEqual(
    parseWeiboLink(new URL('https://video.weibo.com/show?fid=1034:5373110698836036')),
    {
      kind: 'video',
      oid: '1034:5373110698836036',
      fallbackId: '5373110698836036'
    }
  )
  assert.deepEqual(parseWeiboLink(new URL('https://h5.video.weibo.com/show/1034:123456')), {
    kind: 'video',
    oid: '1034:123456',
    fallbackId: '123456'
  })
  assert.deepEqual(parseWeiboLink(new URL('https://weibo.com/tv/show/1034:123456')), {
    kind: 'video',
    oid: '1034:123456',
    fallbackId: '123456'
  })
  assert.deepEqual(
    parseWeiboLink(new URL('https://m.weibo.cn/s/video/index?object_id=1042151:123456')),
    { kind: 'video', oid: '1042151:123456', fallbackId: '123456' }
  )
  assert.deepEqual(parseWeiboLink(new URL('https://weibo.com/5386924056/5376765628257103')), {
    kind: 'status',
    id: '5376765628257103',
    fallbackId: '5376765628257103'
  })
  assert.deepEqual(parseWeiboLink(new URL('https://weibo.com/5386924056/Rwd1wyE35')), {
    kind: 'status',
    id: 'Rwd1wyE35',
    fallbackId: 'Rwd1wyE35'
  })
  assert.deepEqual(parseWeiboLink(new URL('https://m.weibo.cn/status/5376765628257103')), {
    kind: 'status',
    id: '5376765628257103',
    fallbackId: '5376765628257103'
  })
  assert.deepEqual(parseWeiboLink(new URL('https://m.weibo.cn/detail/Rwd1wyE35')), {
    kind: 'status',
    id: 'Rwd1wyE35',
    fallbackId: 'Rwd1wyE35'
  })
  assert.deepEqual(
    parseWeiboLink(new URL('https://weibo.com/u/5386924056?layerid=5376765628257103')),
    {
      kind: 'status',
      id: '5376765628257103',
      fallbackId: '5376765628257103'
    }
  )
  assert.deepEqual(
    parseWeiboLink(new URL('https://weibo.com/5386924056?layerid=5376765628257103')),
    {
      kind: 'status',
      id: '5376765628257103',
      fallbackId: '5376765628257103'
    }
  )
  assert.equal(parseWeiboLink(new URL('https://weibo.com/5386924056')), null)
  assert.equal(parseWeiboLink(new URL('https://weibo.com/ttarticle/p/show?id=1')), null)
  assert.equal(parseWeiboLink(new URL('https://t.cn/AXHoFTgT')), null)
  assert.equal(parseWeiboLink(new URL('https://video.weibo.com/show?fid=1034')), null)
})

test('微博媒体域名白名单与协议补全', () => {
  for (const host of [
    'wx1.sinaimg.cn',
    'wx2.sinaimg.cn',
    'tva1.sinaimg.cn',
    'f.video.weibocdn.com',
    'f1.video.weibocdn.com'
  ]) {
    assert.equal(isWeiboMediaHost(host), true, host)
  }
  for (const host of [
    'sinaimg.cn',
    'sinaimg.cn.evil.com',
    'evilweibocdn.com',
    'weibocdn.com',
    'f.video.weibocdn.com.evil.com',
    'weibo.com'
  ]) {
    assert.equal(isWeiboMediaHost(host), false, host)
  }

  assert.equal(
    toWeiboMediaUrl('//wx2.sinaimg.cn/mw2000/a.jpg?token=1'),
    'https://wx2.sinaimg.cn/mw2000/a.jpg?token=1'
  )
  assert.equal(
    toWeiboMediaUrl('http://f.video.weibocdn.com/u0/a.mp4?ab=,1-2&ssig=abc%2Fd'),
    'https://f.video.weibocdn.com/u0/a.mp4?ab=,1-2&ssig=abc%2Fd'
  )
  assert.equal(toWeiboMediaUrl('https://evil.example.com/a.jpg'), null)
  assert.equal(toWeiboMediaUrl('javascript:alert(1)'), null)
  assert.equal(safeBaseName('   ', 'weibo_1'), 'weibo_1')
})
