import assert from 'node:assert/strict'
import { test } from 'node:test'
import { mediaPlanErrors, validateMediaPlan as validate } from '../src/validate.ts'

function sample(overrides = {}) {
  return {
    planVersion: 1,
    platform: 'douyin',
    kind: 'video',
    title: '示例视频',
    author: '示例作者',
    format: 'progressive',
    requiresMerge: false,
    authRequired: false,
    archiveBase: null,
    notices: [],
    assets: [
      {
        index: 0,
        role: 'video',
        label: '1080p',
        fileName: '抖音_示例作者_示例视频_20261206_1080p.mp4',
        url: 'https://cdn.example.com/video.mp4',
        fetchUrl: null,
        size: 1024,
        width: 1080,
        height: 1920,
        codec: 'avc',
        bitrate: 2300000,
        hasAudio: true,
        headers: {}
      }
    ],
    ...overrides
  }
}

test('合法 MediaPlan 通过校验', () => {
  assert.equal(validate(sample()), true, JSON.stringify(mediaPlanErrors()))
})

test('DASH 计划带独立音轨与合流标记', () => {
  const plan = sample({
    platform: 'bilibili',
    format: 'dash',
    requiresMerge: true,
    assets: [
      {
        index: 0,
        role: 'video',
        label: '1920×1080',
        fileName: 'B站_作者_标题_20261206_1920×1080.mp4',
        url: 'https://cdn.example.com/video.m4s',
        backupUrls: ['https://cdn2.example.com/video.m4s'],
        headers: { referer: 'https://www.bilibili.com/' },
        hasAudio: false
      },
      {
        index: 1,
        role: 'audio',
        label: '音频（AAC）',
        fileName: 'B站_作者_标题_20261206_1920×1080_音频.m4a',
        url: 'https://cdn.example.com/audio.m4s',
        headers: { referer: 'https://www.bilibili.com/' }
      }
    ]
  })
  assert.equal(validate(plan), true, JSON.stringify(mediaPlanErrors()))
})

test('抽轨音频用 extractFromIndex 指向视频，url 为 null', () => {
  const plan = sample({
    assets: [
      {
        index: 0,
        role: 'video',
        label: '720p',
        fileName: '抖音_作者_标题_20261206_720p.mp4',
        url: 'https://cdn.example.com/video.mp4',
        hasAudio: true
      },
      {
        index: 1,
        role: 'audio',
        label: '音频（AAC_抽轨）',
        fileName: '抖音_作者_标题_20261206_720p_音频.m4a',
        url: null,
        extractFromIndex: 0
      }
    ]
  })
  assert.equal(validate(plan), true, JSON.stringify(mediaPlanErrors()))
})

test('缺少必填字段或未知枚举值被拒绝', () => {
  assert.equal(validate({ ...sample(), title: undefined }), false)
  assert.equal(
    validate(
      sample({
        assets: [
          {
            index: 0,
            role: 'document',
            label: 'x',
            fileName: 'x.pdf',
            url: null
          }
        ]
      })
    ),
    false
  )
  assert.equal(validate(sample({ planVersion: 2 })), false)
  assert.equal(validate(sample({ format: 'hls' })), false)
})

test('未知字段被拒绝，避免客户端与契约漂移', () => {
  assert.equal(validate(sample({ unexpected: true })), false)
})

test('负数分辨率或码率被拒绝', () => {
  const negativeWidth = sample({
    assets: [
      {
        index: 0,
        role: 'video',
        label: '1080p',
        fileName: 'x.mp4',
        url: 'https://cdn.example.com/video.mp4',
        width: -1
      }
    ]
  })
  assert.equal(validate(negativeWidth), false)
  const negativeBitrate = sample({
    assets: [
      {
        index: 0,
        role: 'audio',
        label: '音频',
        fileName: 'a.m4a',
        url: 'https://cdn.example.com/audio.m4a',
        bitrate: -1
      }
    ]
  })
  assert.equal(validate(negativeBitrate), false)
})
