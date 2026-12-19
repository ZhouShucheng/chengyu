import assert from 'node:assert/strict'
import { test } from 'node:test'
import { mediaPlanErrors, validateMediaPlan } from '@chengyu/contract'
import { config } from '../src/config.ts'
import { DEFAULT_FILE_NAME_TEMPLATES } from '../src/filename.ts'
import { nodeHost } from '../src/host-node.ts'
import { selectForJob } from '../src/jobs.ts'
import { toMediaPlan } from '../src/plan.ts'
import type { ResolvedMedia } from '../src/platform.ts'

/** 真实映射结果必须能通过客户端共用的契约 schema。 */
function planned(resolved: ResolvedMedia) {
  const plan = toMediaPlan(resolved, DEFAULT_FILE_NAME_TEMPLATES, nodeHost)
  assert.equal(validateMediaPlan(plan), true, JSON.stringify(mediaPlanErrors()))
  return plan
}

test('渐进式视频生成视频项和抽轨音频项', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'video',
    title: '计划视频',
    author: '作者',
    publishedAt: Date.UTC(2026, 11, 6),
    cover: 'https://cdn.example.com/cover.jpg',
    items: [
      {
        index: 0,
        kind: 'video',
        label: '1080p',
        fileNameBase: 'base',
        source: 'video-id',
        direct: {
          openUrl: 'https://cdn.example.com/play',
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
        extractFromBase: 'base',
        direct: { reason: 'AUDIO_REQUIRES_FFMPEG' }
      }
    ]
  }

  const plan = planned(resolved)
  assert.equal(plan.planVersion, 1)
  assert.equal(plan.format, 'progressive')
  assert.equal(plan.requiresMerge, false)
  assert.equal(plan.assets.length, 2)

  const [video, audio] = plan.assets
  assert.equal(video?.role, 'video')
  assert.equal(video?.url, 'https://cdn.example.com/video.mp4')
  assert.equal(video?.fetchUrl, 'https://cdn.example.com/video.mp4')
  assert.equal(video?.size, 2048)
  assert.equal(video?.hasAudio, true)
  assert.equal(video?.headers, undefined, '抖音不能带 Referer')

  assert.equal(audio?.role, 'audio')
  assert.equal(audio?.url, null)
  assert.equal(audio?.extractFromIndex, 0)
  assert.equal(audio?.unavailableReason, undefined)
  assert.ok(audio?.fileName.endsWith('_音频.m4a'))
  assert.ok(plan.coverFileName?.startsWith('抖音_作者_计划视频_'))
  assert.ok(plan.coverFileName?.endsWith('_封面.jpg'))
})

test('DASH 视频和音频分开，标记合流并带 B 站 Referer', () => {
  const resolved: ResolvedMedia = {
    platform: 'bilibili',
    kind: 'video',
    title: 'DASH 视频',
    items: [
      {
        index: 0,
        kind: 'video',
        label: '1920×1080',
        fileNameBase: 'base',
        source: 'https://cdn.example.com/video.m4s',
        fallbackSources: ['https://cdn2.example.com/video.m4s'],
        audioSource: 'https://cdn.example.com/audio.m4s',
        size: 4096,
        width: 1920,
        height: 1080,
        codec: 'avc',
        bitrate: 4_100_000
      },
      {
        index: 1,
        kind: 'audio',
        label: '音频（AAC）',
        fileNameBase: 'base_音频',
        source: 'https://cdn.example.com/audio.m4s',
        audioDirect: true,
        size: 1024,
        codec: 'aac',
        bitrate: 162_000
      }
    ]
  }

  const plan = planned(resolved)
  assert.equal(plan.format, 'dash')
  assert.equal(plan.requiresMerge, true)
  assert.equal(plan.authRequired, false)

  const [video, audio] = plan.assets
  assert.equal(video?.url, 'https://cdn.example.com/video.m4s')
  assert.deepEqual(video?.backupUrls, ['https://cdn2.example.com/video.m4s'])
  assert.equal(video?.hasAudio, false)
  assert.deepEqual(video?.headers, {
    referer: 'https://www.bilibili.com/',
    'user-agent': config.bilibiliUserAgent
  })
  assert.equal(video?.width, 1920)
  assert.equal(video?.height, 1080)
  assert.equal(video?.codec, 'avc')
  assert.equal(video?.bitrate, 4_100_000)
  assert.equal(video?.size, 4096)
  assert.equal(audio?.size, 1024)
  assert.equal(audio?.codec, 'aac')
  assert.equal(audio?.bitrate, 162_000)

  assert.equal(audio?.url, 'https://cdn.example.com/audio.m4s')
  assert.equal(audio?.extractFromIndex, undefined)
  assert.deepEqual(audio?.headers, {
    referer: 'https://www.bilibili.com/',
    'user-agent': config.bilibiliUserAgent
  })
})

test('平台直给音频保留地址，抽轨音频才指向视频', () => {
  const resolved: ResolvedMedia = {
    platform: 'kuaishou',
    kind: 'video',
    title: '快手视频',
    items: [
      {
        index: 0,
        kind: 'video',
        label: '720p',
        fileNameBase: 'base',
        source: 'https://cdn.example.com/video.mp4'
      },
      {
        index: 1,
        kind: 'audio',
        label: '音频（AAC）',
        fileNameBase: 'base_音频',
        source: 'https://cdn.example.com/audio.m4a',
        audioDirect: true,
        extractFromBase: 'base'
      }
    ]
  }

  const plan = planned(resolved)
  assert.equal(plan.assets[1]?.url, 'https://cdn.example.com/audio.m4a')
  assert.equal(plan.assets[1]?.extractFromIndex, undefined)
  assert.deepEqual(plan.assets[0]?.headers, {
    referer: 'https://www.kuaishou.com/',
    'user-agent': config.userAgent
  })
})

test('图文生成图片项和 archiveBase', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'images',
    title: '图文作品',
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
        size: 4096
      }
    }))
  }

  const plan = planned(resolved)
  assert.equal(plan.format, 'image')
  assert.ok(plan.archiveBase)
  assert.equal(plan.assets.length, 2)
  assert.equal(plan.assets[0]?.role, 'image')
  assert.equal(plan.assets[0]?.width, 1080)
  assert.equal(plan.assets[0]?.height, 1920)
  assert.equal(plan.assets[0]?.size, 4096)
  assert.ok(plan.assets[0]?.fileName.startsWith(`${plan.archiveBase}_1`))
  assert.equal(plan.coverFileName, `${plan.archiveBase}_封面.jpg`)
})

test('超长标题的多张同分辨率图片保留序号且不重名', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'images',
    title: '西安出发岗什卡3天2夜，打卡人生第一座雪。'.repeat(30),
    author: '小驴爱旅游',
    publishedAt: Date.UTC(2026, 11, 17),
    cover: 'https://cdn.example.com/cover.jpg',
    items: [1, 2, 3, 4].map((index) => ({
      index: index - 1,
      kind: 'image' as const,
      label: '1344×1792',
      fileNameBase: `image_${index}`,
      source: `https://cdn.example.com/${index}.jpg`
    }))
  }

  const plan = planned(resolved)
  const names = plan.assets.map((asset) => asset.fileName)
  assert.equal(new Set(names).size, 4)
  names.forEach((name, index) => {
    assert.ok(Buffer.byteLength(name, 'utf8') <= 200)
    assert.ok(name.endsWith(`_1344×1792_${index + 1}.jpg`))
  })
  assert.ok(plan.coverFileName?.endsWith('_封面.jpg'))
  assert.ok(Buffer.byteLength(plan.coverFileName ?? '', 'utf8') <= 200)
})

test('自定义图片模板缺少序号时自动去重', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'images',
    title: '重复图片',
    items: [1, 2, 3].map((index) => ({
      index: index - 1,
      kind: 'image' as const,
      label: '1080×1920',
      fileNameBase: `image_${index}`,
      source: `https://cdn.example.com/${index}.jpg`
    }))
  }

  const plan = toMediaPlan(
    resolved,
    { ...DEFAULT_FILE_NAME_TEMPLATES, images: '{title}' },
    nodeHost
  )
  assert.deepEqual(
    plan.assets.map((asset) => asset.fileName),
    ['重复图片.jpg', '重复图片_2.jpg', '重复图片_3.jpg']
  )
})

test('实况计划保留格式、动图时长和可用性', () => {
  const resolved: ResolvedMedia = {
    platform: 'douyin',
    kind: 'live',
    title: '实况作品',
    durationMs: 3000,
    live: { detected: true, motionAvailable: true, provider: 'local' },
    items: [
      {
        index: 0,
        kind: 'video',
        label: '实况动图 1',
        fileNameBase: 'base_live1',
        source: 'https://cdn.example.com/live1.mp4',
        direct: { openUrl: 'https://cdn.example.com/live1.mp4', size: 100 }
      },
      {
        index: 1,
        kind: 'audio',
        label: '音频（AAC_抽轨）',
        fileNameBase: 'base_live1_音频',
        source: 'https://cdn.example.com/live1.mp4',
        extractFromBase: 'base_live1'
      }
    ]
  }

  const plan = planned(resolved)
  assert.equal(plan.format, 'live')
  assert.equal(plan.live?.motionAvailable, true)
  assert.equal(plan.durationMs, 3000)
  assert.equal(plan.assets[1]?.extractFromIndex, 0)
})

test('完整下载任务按上限只选一个默认视频档位和最佳音频', () => {
  const resolved: ResolvedMedia = {
    platform: 'kuaishou',
    kind: 'video',
    title: '多档位',
    items: [
      {
        index: 0,
        kind: 'video',
        label: '1080p',
        fileNameBase: 'base',
        source: 'https://cdn/1080.mp4',
        width: 1080,
        height: 1920,
        codec: 'avc'
      },
      {
        index: 1,
        kind: 'video',
        label: '720p',
        fileNameBase: 'base',
        source: 'https://cdn/720.mp4',
        width: 720,
        height: 1280,
        codec: 'avc'
      },
      {
        index: 2,
        kind: 'video',
        label: '480p',
        fileNameBase: 'base',
        source: 'https://cdn/480.mp4',
        width: 480,
        height: 854,
        codec: 'avc'
      },
      {
        index: 3,
        kind: 'audio',
        label: '音频（AAC）',
        fileNameBase: 'base_音频',
        source: 'https://cdn/a64.m4a',
        codec: 'aac',
        bitrate: 64_000,
        audioDirect: true
      },
      {
        index: 4,
        kind: 'audio',
        label: '音频（AAC）',
        fileNameBase: 'base_音频',
        source: 'https://cdn/a192.m4a',
        codec: 'aac',
        bitrate: 192_000,
        audioDirect: true
      }
    ]
  }
  const selected = selectForJob(resolved, 720)
  assert.deepEqual(
    selected.items.map((item) => item.source),
    ['https://cdn/720.mp4', 'https://cdn/a192.m4a']
  )
  const above = selectForJob(resolved, 2160)
  assert.equal(above.items[0]?.source, 'https://cdn/1080.mp4')
  assert.equal(above.qualityFallback, true)
  const below = selectForJob(resolved, 360)
  assert.deepEqual(
    below.items.map((item) => item.source),
    ['https://cdn/480.mp4', 'https://cdn/a192.m4a']
  )
  assert.equal(below.qualityFallback, undefined)
})
