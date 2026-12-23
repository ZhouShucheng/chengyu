import assert from 'node:assert/strict'
import { mkdtempSync, readFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { test } from 'node:test'

import { config } from '../src/config.ts'
import { AppError } from '../src/errors.ts'
import {
  buildYoutubeDlArgs,
  mapExtractorFailure,
  parseYoutubeDump,
  resolveYoutubeAudio,
  writeCookieFile
} from '../src/youtube-audio.ts'

const dump = JSON.stringify({
  id: 'jBNw6ojz_Ps',
  title: '示例曲目',
  duration: 2208.5,
  format_id: '251-1',
  protocol: 'https',
  extractor: 'youtube',
  url: 'https://rr4---sn-oj3pm5-5v.googlevideo.com/videoplayback?id=abc&expire=1798031683',
  expire_time: 1798031683,
  http_headers: {
    'User-Agent': 'Mozilla/5.0 Test',
    Referer: 'https://www.youtube.com/',
    'X-Unused': 'ignored'
  }
})

test('解析 yt-dlp 输出：取音频直链、请求头与过期时间', () => {
  const result = parseYoutubeDump('jBNw6ojz_Ps', `${'log line\n'}${dump}\n`)
  assert.equal(result.videoId, 'jBNw6ojz_Ps')
  assert.equal(result.title, '示例曲目')
  assert.equal(result.durationSec, 2209)
  assert.equal(result.formatId, '251-1')
  assert.equal(result.stream.kind, 'file')
  assert.equal(result.stream.headers['User-Agent'], 'Mozilla/5.0 Test')
  assert.equal(result.stream.headers.Referer, 'https://www.youtube.com/')
  assert.equal(result.stream.headers['X-Unused'], undefined)
  assert.equal(result.stream.expiresAt, new Date(1798031683 * 1000).toISOString())
})

test('解析 yt-dlp 输出：m3u8 标记为 HLS，缺地址或非 https 报可读错误', () => {
  const hls = parseYoutubeDump(
    'dQw4w9WgXcQ',
    JSON.stringify({
      protocol: 'm3u8_native',
      url: 'https://manifest.googlevideo.com/api/manifest/hls_playlist/expire/1/id/a/index.m3u8'
    })
  )
  assert.equal(hls.stream.kind, 'hls')

  assert.throws(
    () => parseYoutubeDump('dQw4w9WgXcQ', '{"protocol":"https"}'),
    (error: unknown) => error instanceof AppError && error.code === 'EXTRACTOR_FAILED'
  )
  assert.throws(
    () => parseYoutubeDump('dQw4w9WgXcQ', '{"url":"http://cdn.example.com/a.m4a"}'),
    (error: unknown) => error instanceof AppError && error.code === 'EXTRACTOR_FAILED'
  )
  assert.throws(
    () => parseYoutubeDump('dQw4w9WgXcQ', '{"url":"'),
    (error: unknown) => error instanceof AppError && error.code === 'EXTRACTOR_FAILED'
  )
})

test('调用参数：串行只取音频、可带 Cookie 文件与扩展参数', () => {
  const previousCookie = config.youtubeCookie
  const previousClient = config.ytdlpPlayerClient
  const previousPot = config.ytdlpPotBaseUrl
  try {
    config.youtubeCookie = ''
    config.ytdlpPlayerClient = ''
    config.ytdlpPotBaseUrl = ''
    const plain = buildYoutubeDlArgs('jBNw6ojz_Ps')
    assert.ok(plain.includes('-f'))
    assert.equal(plain[plain.indexOf('-f') + 1], 'bestaudio/best')
    assert.ok(plain.includes('-j'))
    assert.equal(plain.at(-1), 'https://www.youtube.com/watch?v=jBNw6ojz_Ps')
    assert.equal(plain.includes('--cookies'), false)

    config.youtubeCookie = 'SAPISID=sapisid-value; SID=sid-value'
    config.ytdlpPlayerClient = 'web_safari,web'
    config.ytdlpPotBaseUrl = 'http://127.0.0.1:4416'
    const full = buildYoutubeDlArgs('jBNw6ojz_Ps')
    assert.ok(full.includes('--cookies'))
    assert.ok(full.includes('youtube:player_client=web_safari,web'))
    assert.ok(full.includes('youtubepot-bgutilhttp:base_url=http://127.0.0.1:4416'))
  } finally {
    config.youtubeCookie = previousCookie
    config.ytdlpPlayerClient = previousClient
    config.ytdlpPotBaseUrl = previousPot
  }
})

test('Cookie 文件：转换为 Netscape 格式且不带引号', () => {
  const dir = mkdtempSync(join(tmpdir(), 'ytdlp-cookie-'))
  const path = join(dir, 'cookies.txt')
  writeCookieFile('SAPISID="quoted-value"; SID=plain; broken', path)
  const text = readFileSync(path, 'utf8')
  assert.ok(text.startsWith('# Netscape HTTP Cookie File'))
  assert.ok(text.includes('.youtube.com\tTRUE\t/\tTRUE\t2147483647\tSAPISID\tquoted-value'))
  assert.ok(text.includes('.youtube.com\tTRUE\t/\tTRUE\t2147483647\tSID\tplain'))
  assert.equal(text.includes('broken'), false)
})

test('错误映射：机器人校验 / 不可用 / 超时 / 其它', () => {
  assert.equal(
    mapExtractorFailure('ERROR: Sign in to confirm you are not a bot', 1).code,
    'YOUTUBE_GATED'
  )
  assert.equal(mapExtractorFailure('ERROR: Private video', 1).code, 'NO_MEDIA')
  assert.equal(mapExtractorFailure('', -1).code, 'TIMEOUT')
  assert.equal(mapExtractorFailure('ERROR: unexpected', 2).code, 'EXTRACTOR_FAILED')
})

test('解析入口：注入执行器时返回结果，未安装解析器直接报不可用', async () => {
  const previousPath = config.ytdlpPath
  try {
    config.ytdlpPath = 'yt-dlp'
    const result = await resolveYoutubeAudio(
      'jBNw6ojz_Ps',
      AbortSignal.timeout(5000),
      async () => ({ code: 0, stdout: dump, stderr: '' })
    )
    assert.equal(result.stream.kind, 'file')

    await assert.rejects(
      () =>
        resolveYoutubeAudio('jBNw6ojz_Ps', AbortSignal.timeout(5000), async () => ({
          code: 1,
          stdout: '',
          stderr: 'Sign in to confirm'
        })),
      (error: unknown) => error instanceof AppError && error.code === 'YOUTUBE_GATED'
    )

    config.ytdlpPath = '/nonexistent/yt-dlp'
    await assert.rejects(
      () => resolveYoutubeAudio('jBNw6ojz_Ps', AbortSignal.timeout(5000)),
      (error: unknown) => error instanceof AppError && error.code === 'EXTRACTOR_UNAVAILABLE'
    )
  } finally {
    config.ytdlpPath = previousPath
  }
})
