import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  cleanOriginalImageUrl,
  extractUrl,
  isBaiduHost,
  isBaiduMediaHost,
  isShortLink,
  safeBaseName
} from '../baidu/url.ts'

test('从百度 App 分享文案提取链接', () => {
  assert.equal(
    extractUrl(
      '【穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看】https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51 ￥1.vcd://¥^ZaQ3IDtpO3^% 复制此条消息，打开「百度APP」后直接查看'
    ),
    'https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51'
  )
  assert.equal(
    extractUrl(
      'https://ml.mbd.baidu.com/r/27eoF2X0rkc?f=cp&u=9b21d544d1bea30a&urlext=%7B%22cuid%22%3A%220avEagamvf058HihlP248gaPB80HPvf3livj8guH28KQ0qqSB%22%7D'
    ),
    'https://ml.mbd.baidu.com/r/27eoF2X0rkc?f=cp&u=9b21d544d1bea30a&urlext=%7B%22cuid%22%3A%220avEagamvf058HihlP248gaPB80HPvf3livj8guH28KQ0qqSB%22%7D'
  )
  assert.equal(extractUrl('https://pan.baidu.com/s/abc'), null)
  assert.equal(extractUrl('https://example.com/27QXKgCdnMc'), null)
  assert.equal(extractUrl('https://mr.baidu.com.evil.com/r/1'), null)
  assert.equal(isBaiduHost('mr.baidu.com'), true)
  assert.equal(isBaiduHost('mr.baidu.com.evil.com'), false)
  assert.equal(isShortLink(new URL('https://mr.baidu.com/r/27QXKgCdnMc')), true)
  assert.equal(isShortLink(new URL('https://ml.mbd.baidu.com/r/27eoF2X0rkc')), true)
  assert.equal(
    isShortLink(new URL('https://mbd.baidu.com/newspage/data/videoshare?nid=sv_1')),
    false
  )
})

test('百度媒体域名白名单与干净原图地址', () => {
  for (const host of [
    'vd2.bdstatic.com',
    'vd4.bdstatic.com',
    'pic.rmb.bdstatic.com',
    'b0.bdstatic.com',
    'pics0.baidu.com',
    'f7.baidu.com'
  ]) {
    assert.equal(isBaiduMediaHost(host), true, host)
  }
  for (const host of [
    'bdstatic.com',
    'bdstatic.com.evil.com',
    'evilbdstatic.com',
    'pics0.baidu.com.evil.com',
    'pan.baidu.com'
  ]) {
    assert.equal(isBaiduMediaHost(host), false, host)
  }

  assert.equal(
    cleanOriginalImageUrl(
      'http://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc'
    ),
    'https://pic.rmb.bdstatic.com/bjh/a.jpeg'
  )
  assert.equal(
    cleanOriginalImageUrl('https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg'),
    'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg'
  )
  assert.equal(cleanOriginalImageUrl('https://evil.example.com/a.jpeg'), null)
  assert.equal(safeBaseName('   ', 'baidu_1'), 'baidu_1')
})
