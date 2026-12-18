import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  extractInitState,
  liveAudioUrl,
  pickVideo,
  readPhoto,
  toResolvedMedia
} from '../kuaishou/share.ts'

function shareHtml(payload: unknown) {
  return `<html><script>window.INIT_STATE = ${JSON.stringify(payload)};</script></html>`
}

const videoState = {
  'tusjoh.0sftu0{u0tibsf0x0xfc': {
    result: 1,
    photo: {
      photoId: '3xq8t5ribufar4i',
      photoType: 'VIDEO',
      caption: '含 } 和 { 的文案 #测试',
      userName: '作者甲',
      duration: 9533,
      width: 720,
      height: 1280,
      coverUrls: [{ url: 'https://p23.a.yximgs.com/upic/cover.jpg' }],
      mainMvUrls: [{ url: 'https://txmov2.a.kwimgs.com/upic/720.mp4' }],
      manifest: {
        adaptationSet: [
          {
            representation: [
              {
                width: 720,
                height: 1280,
                videoCodec: 'hevc',
                qualityType: '720p',
                fileSize: 100,
                url: 'https://v23-3.kwaicdn.com/hevc-720.mp4'
              },
              {
                width: 1080,
                height: 1920,
                videoCodec: 'avc',
                qualityType: '1080p',
                fileSize: 200,
                url: 'https://v23-3.kwaicdn.com/avc-1080.mp4'
              }
            ]
          }
        ]
      }
    }
  }
}

const atlasState = {
  weird_key: {
    result: 1,
    photo: {
      photoId: '5234871758319383836',
      photoType: 'VERTICAL_ATLAS',
      caption: '自由的味道',
      userName: '作者乙',
      width: 1080,
      height: 1440,
      coverUrls: [{ url: 'https://p4.a.yximgs.com/upic/cover.jpg' }],
      mainMvUrls: [],
      ext_params: {
        atlas: {
          cdnList: [{ cdn: 'p23.a.yximgs.com' }],
          cdn: ['p2.a.yximgs.com'],
          list: ['/ufile/atlas/a_0.webp', '/ufile/atlas/a_1.webp', '/ufile/atlas/a_0.webp'],
          size: [
            { w: 1080, h: 1440 },
            { w: 1080, h: 1458 }
          ]
        }
      }
    }
  }
}

const singlePictureState = {
  photo: {
    photoId: '3x2rv2wcjtsk9km',
    photoType: 'SINGLE_PICTURE',
    caption: '只有一张图',
    userName: '作者丙',
    width: 1080,
    height: 1440,
    coverUrls: [{ url: 'https://p4.a.yximgs.com/upic/single.jpg' }]
  }
}

test('解析 INIT_STATE 里的 photo 节点', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  assert.equal(photo?.caption, '含 } 和 { 的文案 #测试')
})

test('顶层 key 被混淆也能递归找到 photo', () => {
  const photo = readPhoto(shareHtml(atlasState))
  assert.equal(photo?.photoId, '5234871758319383836')
})

test('视频优先选最高分辨率，同分辨率优先 avc', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const video = pickVideo(photo)
  assert.equal(video?.label, '1080p')
  assert.equal(video?.url, 'https://v23-3.kwaicdn.com/avc-1080.mp4')
})

test('画质上限会过滤快手 manifest 档位', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const video = pickVideo(photo, 720)
  assert.equal(video?.label, '720p')
  assert.equal(video?.url, 'https://v23-3.kwaicdn.com/hevc-720.mp4')
})

test('画质上限低于所有档位时取最低档，不直接失败', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const video = pickVideo(photo, 480)
  assert.equal(video?.label, '720p')
})

test('快手所有档位都高于上限时仍返回全部档位', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '3xq8t5ribufar4i', 480)
  assert.equal(resolved.items.length, 3)
  assert.equal(resolved.items[0]?.label, '1080p')
  assert.equal(resolved.items[1]?.label, '720p')
  assert.equal(resolved.qualityFallback, false)
})

test('快手上限高于所有档位时返回全部档位并标记兜底', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '3xq8t5ribufar4i', 2160)
  assert.equal(resolved.qualityFallback, true)
  assert.equal(resolved.items[0]?.label, '1080p')

  const exact = toResolvedMedia(photo, '3xq8t5ribufar4i', 720)
  assert.equal(exact.qualityFallback, false)
  assert.equal(exact.items[0]?.label, '1080p')
  assert.equal(exact.items[1]?.label, '720p')
})

test('没有 manifest 时退回 mainMvUrls', () => {
  const html = shareHtml({
    photo: {
      photoId: '3x0000000000000',
      photoType: 'VIDEO',
      caption: '普通视频',
      width: 720,
      height: 1280,
      mainMvUrls: [{ url: 'https://txmov2.a.kwimgs.com/upic/720.mp4' }]
    }
  })
  const photo = readPhoto(html)
  assert.ok(photo)
  const video = pickVideo(photo)
  assert.equal(video?.url, 'https://txmov2.a.kwimgs.com/upic/720.mp4')
  assert.equal(video?.label, '720×1280')
})

test('manifest 为空时用 photoUrl 兜底', () => {
  const photo = readPhoto(
    shareHtml({
      photo: {
        photoId: '3x0000000000000',
        photoType: 'VIDEO',
        caption: 'photoUrl 兜底',
        width: 1080,
        height: 1920,
        photoUrl: 'https://v23-3.kwaicdn.com/upic/live.mp4'
      }
    })
  )
  assert.ok(photo)
  const video = pickVideo(photo)
  assert.equal(video?.url, 'https://v23-3.kwaicdn.com/upic/live.mp4')
  assert.equal(video?.label, '1080×1920')
})

test('非白名单媒体地址被忽略', () => {
  const html = shareHtml({
    photo: {
      photoId: '3x0000000000000',
      photoType: 'VIDEO',
      caption: '坏地址',
      manifest: {
        adaptationSet: [
          { representation: [{ width: 1080, height: 1920, url: 'https://evil.com/x.mp4' }] }
        ]
      },
      mainMvUrls: [{ url: 'https://evil.com/y.mp4' }]
    }
  })
  const photo = readPhoto(html)
  assert.ok(photo)
  assert.equal(pickVideo(photo), null)
})

test('视频映射为可下载媒体', () => {
  const photo = readPhoto(shareHtml(videoState))
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '3xq8t5ribufar4i')
  assert.equal(resolved.platform, 'kuaishou')
  assert.equal(resolved.kind, 'video')
  assert.equal(resolved.title, '含 } 和 { 的文案 #测试')
  assert.equal(resolved.author, '作者甲')
  assert.equal(resolved.durationMs, 9533)
  assert.equal(resolved.cover, 'https://p6.a.yximgs.com/upic/cover.jpg')
  assert.equal(resolved.items.length, 3)
  assert.equal(resolved.items[0]?.source, 'https://v23-3.kwaicdn.com/avc-1080.mp4')
  assert.equal(resolved.items[0]?.label, '1080p')
  assert.equal(resolved.items[0]?.codec, 'avc')
  assert.equal(resolved.items[0]?.width, 1080)
  assert.equal(resolved.items[0]?.height, 1920)
  assert.equal(resolved.items[1]?.label, '720p')
  assert.equal(resolved.items[1]?.codec, 'hevc')
  assert.equal(resolved.items[2]?.index, 2)
  assert.equal(resolved.items[2]?.kind, 'audio')
  assert.equal(resolved.items[2]?.label, '音频（AAC_抽轨）')
  assert.equal(resolved.items[2]?.extractFromBase, resolved.items[0]?.fileNameBase)
  assert.equal(resolved.items[2]?.fileNameBase, `${resolved.items[0]?.fileNameBase}_音频`)
})

test('有声轨时音频走平台直链', () => {
  const photo = readPhoto(
    shareHtml({
      photo: {
        photoId: '3xsoundtrack',
        photoType: 'VIDEO',
        caption: '测试音轨',
        mainMvUrls: [{ url: 'https://v23-3.kwaicdn.com/video.mp4' }],
        soundTrack: { audioUrls: [{ url: 'https://hw.a.yximgs.com/bs2/audio.m4a' }] }
      }
    })
  )
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '3xsoundtrack')
  const audio = resolved.items[1]
  assert.equal(audio?.kind, 'audio')
  assert.equal(audio?.label, '音频（AAC）')
  assert.equal(audio?.source, 'https://hw.a.yximgs.com/bs2/audio.m4a')
  assert.equal(audio?.audioDirect, true)
  assert.equal(audio?.extractVideoSource, 'https://v23-3.kwaicdn.com/video.mp4')
})

test('实况单图从 soundTrack 取音频', () => {
  const photo = readPhoto(
    shareHtml({
      photo: {
        photoId: '3xliveaudio',
        photoType: 'SINGLE_PICTURE',
        caption: '实况',
        soundTrack: { audioUrls: [{ url: 'https://hw.a.yximgs.com/bs2/live.m4a' }] }
      }
    })
  )
  assert.ok(photo)
  assert.equal(liveAudioUrl(photo), 'https://hw.a.yximgs.com/bs2/live.m4a')
})

test('图集去重、按尺寸标注并换到可用 CDN', () => {
  const photo = readPhoto(shareHtml(atlasState))
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '5234871758319383836')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.items.length, 2)
  assert.equal(resolved.items[0]?.label, '1080×1440')
  assert.equal(resolved.items[1]?.label, '1080×1458')
  assert.equal(resolved.items[0]?.source, 'https://p6.a.yximgs.com/ufile/atlas/a_0.webp')
  assert.equal(resolved.items[1]?.source, 'https://p6.a.yximgs.com/ufile/atlas/a_1.webp')
  assert.equal(resolved.items[0]?.fileNameBase, '自由的味道_1')
})

test('单图作品映射为一张图片', () => {
  const photo = readPhoto(shareHtml(singlePictureState))
  assert.ok(photo)
  const resolved = toResolvedMedia(photo, '3x2rv2wcjtsk9km')
  assert.equal(resolved.kind, 'images')
  assert.equal(resolved.items.length, 1)
  assert.equal(resolved.items[0]?.kind, 'image')
  assert.equal(resolved.items[0]?.label, '1080×1440')
  assert.equal(resolved.items[0]?.source, 'https://p6.a.yximgs.com/upic/single.jpg')
})

test('没有媒体地址时返回空列表', () => {
  const photo = readPhoto(
    shareHtml({ photo: { photoId: '3x0000000000000', photoType: 'VIDEO', caption: '空' } })
  )
  assert.ok(photo)
  assert.equal(toResolvedMedia(photo, '3x0000000000000').items.length, 0)
})

test('空 INIT_STATE 或坏 JSON 不抛错', () => {
  assert.deepEqual(extractInitState('<script>window.INIT_STATE = {};</script>'), {})
  assert.equal(extractInitState('<script>window.INIT_STATE = {bad};</script>'), null)
  assert.equal(readPhoto('<script>window.INIT_STATE = {};</script>'), null)
})

test('同分辨率按 AVC > HEVC > AV1 选编码', () => {
  const photo = readPhoto(
    shareHtml({
      photo: {
        photoId: '3xcodec0000000',
        photoType: 'VIDEO',
        caption: '编码优先级',
        manifest: {
          adaptationSet: [
            {
              representation: [
                {
                  width: 1080,
                  height: 1920,
                  videoCodec: 'av1',
                  fileSize: 300,
                  url: 'https://v23-3.kwaicdn.com/av1-1080.mp4'
                },
                {
                  width: 1080,
                  height: 1920,
                  videoCodec: 'hevc',
                  fileSize: 200,
                  url: 'https://v23-3.kwaicdn.com/hevc-1080.mp4'
                },
                {
                  width: 1080,
                  height: 1920,
                  videoCodec: 'avc',
                  fileSize: 100,
                  url: 'https://v23-3.kwaicdn.com/avc-1080.mp4'
                }
              ]
            }
          ]
        }
      }
    })
  )
  assert.ok(photo)
  assert.equal(pickVideo(photo)?.url, 'https://v23-3.kwaicdn.com/avc-1080.mp4')
})

test('分辨率优先于编码：低分辨率 AVC 不压过高分辨率 HEVC', () => {
  const photo = readPhoto(
    shareHtml({
      photo: {
        photoId: '3xcodec0000001',
        photoType: 'VIDEO',
        caption: '分辨率优先',
        manifest: {
          adaptationSet: [
            {
              representation: [
                {
                  width: 1920,
                  height: 1080,
                  videoCodec: 'hevc',
                  url: 'https://v23-3.kwaicdn.com/hevc-1080.mp4'
                },
                {
                  width: 1280,
                  height: 720,
                  videoCodec: 'avc',
                  url: 'https://v23-3.kwaicdn.com/avc-720.mp4'
                }
              ]
            }
          ]
        }
      }
    })
  )
  assert.ok(photo)
  assert.equal(pickVideo(photo)?.url, 'https://v23-3.kwaicdn.com/hevc-1080.mp4')
})
