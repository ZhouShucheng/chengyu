import assert from 'node:assert/strict'
import { test } from 'node:test'

import { config } from '../src/config.ts'
import { AppError } from '../src/errors.ts'
import {
  applySolvedNsig,
  buildCipherUrl,
  isAllowedMediaUrl,
  isAllowedPlayerUrl,
  nsigAvailable,
  solveYoutubeNsig
} from '../src/youtube-nsig.ts'

test('签名服务：只允许 YouTube 播放器脚本与 googlevideo 媒体地址', () => {
  assert.equal(
    isAllowedPlayerUrl('https://www.youtube.com/s/player/abc123/player_ias.vflset/en_US/base.js'),
    true
  )
  assert.equal(isAllowedPlayerUrl('https://evil.example.com/s/player/a/base.js'), false)
  assert.equal(isAllowedPlayerUrl('http://www.youtube.com/s/player/a/base.js'), true)
  assert.equal(isAllowedPlayerUrl('https://www.youtube.com/watch?v=1'), false)

  assert.equal(isAllowedMediaUrl('https://rr1---sn-abc.googlevideo.com/videoplayback?n=1'), true)
  assert.equal(isAllowedMediaUrl('https://evil.example.com/videoplayback?n=1'), false)
  assert.equal(isAllowedMediaUrl('not a url'), false)
})

test('签名服务：用解替换 n，缺解与无 n 的地址原样保留', () => {
  const raw = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a&n=raw-value'
  const other = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=b&n=missing'
  const plain = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=c'
  const fixed = applySolvedNsig([raw, other, plain], new Map([['raw-value', 'solved-value']]))
  assert.equal(fixed[0], 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a&n=solved-value')
  assert.equal(fixed[1], other)
  assert.equal(fixed[2], plain)
})

test('签名服务：解出的 s 写回 sp 参数，缺省用 signature', () => {
  const raw = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a&n=raw'
  const built = buildCipherUrl(raw, 'signed-value')
  const uri = new URL(built)
  assert.equal(uri.searchParams.get('signature'), 'signed-value')
  assert.equal(uri.searchParams.get('n'), 'raw')
  assert.equal(uri.searchParams.get('id'), 'a')

  const custom = new URL(buildCipherUrl(raw, 'signed-value', 'sig'))
  assert.equal(custom.searchParams.get('sig'), 'signed-value')
  assert.equal(custom.searchParams.get('signature'), null)
})

test('签名服务：缺少求解器脚本时给出明确的不可用错误', async () => {
  const previousDir = config.ejsSolverDir
  try {
    config.ejsSolverDir = '/nonexistent/ejs'
    assert.equal(nsigAvailable(), false)
    await assert.rejects(
      () =>
        solveYoutubeNsig(
          'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
          ['https://rr1---sn-abc.googlevideo.com/videoplayback?n=raw'],
          [],
          AbortSignal.timeout(5000)
        ),
      (error: unknown) => error instanceof AppError && error.code === 'NSIG_UNAVAILABLE'
    )
    await assert.rejects(
      () =>
        solveYoutubeNsig(
          'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
          [],
          [
            {
              url: 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a',
              s: 'raw-challenge',
              sp: 'signature'
            }
          ],
          AbortSignal.timeout(5000)
        ),
      (error: unknown) => error instanceof AppError && error.code === 'NSIG_UNAVAILABLE'
    )
  } finally {
    config.ejsSolverDir = previousDir
  }
})

test('签名服务：拒绝不合法地址与空请求', async () => {
  await assert.rejects(
    () =>
      solveYoutubeNsig(
        'https://evil.example.com/player.js',
        ['https://rr1---sn-abc.googlevideo.com/videoplayback?n=raw'],
        [],
        AbortSignal.timeout(5000)
      ),
    (error: unknown) => error instanceof AppError && error.code === 'BAD_REQUEST'
  )
  await assert.rejects(
    () =>
      solveYoutubeNsig(
        'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
        [],
        [],
        AbortSignal.timeout(5000)
      ),
    (error: unknown) => error instanceof AppError && error.code === 'BAD_REQUEST'
  )
})

test('签名服务：没有 n / s 挑战时原样返回，不调用求解器', async () => {
  const previousDir = config.ejsSolverDir
  try {
    // 即使求解器不可用，没有挑战的请求也应该直接原样返回。
    config.ejsSolverDir = '/nonexistent/ejs'
    const plain = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=c'
    const result = await solveYoutubeNsig(
      'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
      [plain],
      [{ url: 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=d', s: '', sp: '' }],
      AbortSignal.timeout(5000)
    )
    assert.deepEqual(result.urls, [plain])
    assert.equal(result.solved, 0)
  } finally {
    config.ejsSolverDir = previousDir
  }
})
