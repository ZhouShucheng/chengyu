import assert from 'node:assert/strict'
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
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

/** 用假的求解器脚本 + 假播放器请求跑完整链路，验证拼装与缓存。 */
async function withStubSolver<T>(
  body: (jsUrl: string, modes: () => string[]) => Promise<T>
): Promise<T> {
  const dir = mkdtempSync(join(tmpdir(), 'yt-nsig-test-'))
  const modeLog = join(dir, 'modes.log')
  writeFileSync(join(dir, 'lib.min.js'), 'var lib = {};\n')
  writeFileSync(
    join(dir, 'core.min.js'),
    `var jsc = { default: function (data) {
  try { module.require('node:fs').appendFileSync(${JSON.stringify(modeLog)}, data.type + '\\n'); } catch (e) {}
  var out = { responses: data.requests.map(function (request) {
    var map = {};
    request.challenges.forEach(function (challenge) {
      map[challenge] = 'solved-' + challenge;
    });
    return { data: map };
  }) };
  if (data.output_preprocessed) out.preprocessed_player = 'stub-preprocessed';
  return out;
} };
`
  )
  const previousDir = config.ejsSolverDir
  const originalFetch = globalThis.fetch
  const player = 'function solver() {}\n' + 'x'.repeat(200_000)
  config.ejsSolverDir = dir
  globalThis.fetch = (async () =>
    new Response(player, {
      status: 200,
      headers: { 'content-type': 'text/javascript' }
    })) as typeof fetch
  const modes = () => {
    try {
      return readFileSync(modeLog, 'utf8').split('\n').filter(Boolean)
    } catch {
      return []
    }
  }
  try {
    const jsUrl = `https://www.youtube.com/s/player/stub-${Date.now()}-${Math.random()}/player_ias.vflset/en_US/base.js`
    return await body(jsUrl, modes)
  } finally {
    config.ejsSolverDir = previousDir
    globalThis.fetch = originalFetch
    rmSync(dir, { recursive: true, force: true })
  }
}

test('签名服务：urls 与 ciphers 一次算完，第二次命中缓存并复用预处理脚本', async () => {
  await withStubSolver(async (jsUrl, modes) => {
    const rawUrl = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a&n=raw-n'
    const cipher = {
      url: 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=b&n=raw-n2',
      s: 'raw-signature',
      sp: 'sig'
    }
    const first = await solveYoutubeNsig(jsUrl, [rawUrl], [cipher], AbortSignal.timeout(30_000))
    // 两个 n 挑战（直链 + cipher 的原始地址）加一个 s 挑战。
    assert.equal(first.solved, 3)
    assert.equal(first.cached, 0)
    assert.match(first.urls[0], /n=solved-raw-n/)
    assert.match(first.ciphers[0], /sig=solved-raw-signature/)
    assert.match(first.ciphers[0], /n=solved-raw-n2/)
    assert.match(first.ciphers[0], /id=b/)

    const second = await solveYoutubeNsig(jsUrl, [rawUrl], [cipher], AbortSignal.timeout(30_000))
    assert.equal(second.solved, 0)
    assert.equal(second.cached, 3)
    assert.equal(second.urls[0], first.urls[0])
    assert.equal(second.ciphers[0], first.ciphers[0])

    // 新挑战：应当复用预处理脚本，而不是重新解析 3 MB 播放器。
    const fresh = 'https://rr1---sn-abc.googlevideo.com/videoplayback?id=c&n=raw-n3'
    const third = await solveYoutubeNsig(jsUrl, [fresh], [], AbortSignal.timeout(30_000))
    assert.equal(third.solved, 1)
    assert.match(third.urls[0], /n=solved-raw-n3/)
    assert.deepEqual(modes(), ['player', 'preprocessed'])
  })
})

test('签名服务：并发请求串行执行，不会互相打乱结果', async () => {
  await withStubSolver(async (jsUrl) => {
    const urls = [
      'https://rr1---sn-abc.googlevideo.com/videoplayback?id=a&n=raw-a',
      'https://rr1---sn-abc.googlevideo.com/videoplayback?id=b&n=raw-b'
    ]
    const [left, right] = await Promise.all([
      solveYoutubeNsig(jsUrl, [urls[0]], [], AbortSignal.timeout(30_000)),
      solveYoutubeNsig(jsUrl, [urls[1]], [], AbortSignal.timeout(30_000))
    ])
    assert.match(left.urls[0], /n=solved-raw-a/)
    assert.match(right.urls[0], /n=solved-raw-b/)
  })
})
