import { execFile } from 'node:child_process'
import { randomBytes } from 'node:crypto'
import { mkdirSync } from 'node:fs'
import { readdir, rename, rm, stat } from 'node:fs/promises'
import { join } from 'node:path'
import { promisify } from 'node:util'
import { AppError, type ErrorAction } from './errors.ts'
import { nodeHost } from './host-node.ts'
import { config, paths } from './config.ts'
import {
  byteLength,
  dateTimeParts,
  DEFAULT_FILE_NAME_TEMPLATES,
  MAX_FILE_BASE_BYTES,
  renderCoverFileNameBase,
  renderFileNameBase,
  truncateUtf8,
  type FileNameFields,
  type FileNameTemplates
} from './filename.ts'
import { log } from './logger.ts'
import {
  baseWithoutExtension,
  extensionOf,
  kindLabel,
  platformLabel,
  resolutionOf
} from './labels.ts'
import { resolveCache, resolveCacheKey } from './resolve-cache.ts'
import { codecRank } from './codec.ts'
import { shortSide } from './quality.ts'
import type {
  CoverSourceKind,
  LiveInfo,
  MediaKind,
  PlatformAdapter,
  ResolvedMedia
} from './platform.ts'

const execFileAsync = promisify(execFile)

export type JobStatus = 'queued' | 'resolving' | 'downloading' | 'ready' | 'failed' | 'canceled'
export type MediaState = 'pending' | 'downloading' | 'ready' | 'failed'

export interface JobMedia {
  index: number
  kind: MediaKind
  label: string
  fileName: string
  size: number
  state: MediaState
}

export interface JobCover {
  fileName: string
  size: number
  state: 'ready' | 'failed'
  source: CoverSourceKind | null
  width: number | null
  height: number | null
}

export interface QualityNotice {
  code: 'HIGHER_CAP_FALLBACK'
  maxHeight: number
}

export interface JobError {
  code: string
  message: string
  action: ErrorAction
  retryable: boolean
  hint?: string
}

export interface JobRecord {
  id: string
  input: string
  adapter: PlatformAdapter
  maxHeight?: number
  fileNameTemplate: FileNameTemplates
  qualityNotice: QualityNotice | null
  archiveBase: string | null
  status: JobStatus
  progress: number
  createdAt: number
  updatedAt: number
  error: JobError | null
  resolved: ResolvedMedia | null
  media: JobMedia[]
  cover: JobCover | null
  fileToken: string
  dir: string
  controller: AbortController
}

export interface PublicJob {
  id: string
  status: JobStatus
  progress: number
  createdAt: number
  updatedAt: number
  error: JobError | null
  result: null | {
    platform: string
    kind: 'video' | 'images' | 'live'
    title: string
    desc?: string
    author?: string
    cover?: string
    durationMs?: number
    publishedAt?: number
    live?: LiveInfo
    qualityNotice: QualityNotice | null
    archiveBase: string | null
    media: Array<{
      index: number
      kind: MediaKind
      label: string
      fileName: string
      size: number
      state: MediaState
      url: string | null
    }>
    coverDownload: null | {
      fileName: string
      size: number
      state: 'ready' | 'failed'
      source: CoverSourceKind | null
      width: number | null
      height: number | null
      url: string | null
    }
  }
}

const jobs = new Map<string, JobRecord>()
const queue: string[] = []
const listeners = new Map<string, Set<(event: JobEvent) => void>>()
let running = false
let sweeper: ReturnType<typeof setInterval> | null = null

export type JobEvent = { job: PublicJob } | { removed: true }

export function subscribeJob(id: string, listener: (event: JobEvent) => void): () => void {
  let set = listeners.get(id)
  if (!set) {
    set = new Set()
    listeners.set(id, set)
  }
  set.add(listener)

  const job = jobs.get(id)
  if (job) listener({ job: toPublicJob(job) })

  return () => {
    const current = listeners.get(id)
    if (!current) return
    current.delete(listener)
    if (current.size === 0) listeners.delete(id)
  }
}

function emitJob(job: JobRecord) {
  const set = listeners.get(job.id)
  if (!set || set.size === 0) return
  const event: JobEvent = { job: toPublicJob(job) }
  for (const listener of set) {
    try {
      listener(event)
    } catch {
      // 单个订阅者写失败不能影响任务
    }
  }
}

function emitRemoved(id: string) {
  const set = listeners.get(id)
  if (!set) return
  for (const listener of set) {
    try {
      listener({ removed: true })
    } catch {
      // 忽略
    }
  }
  listeners.delete(id)
}

export function createJob(
  input: string,
  adapter: PlatformAdapter,
  maxHeight?: number,
  fileNameTemplate: FileNameTemplates = DEFAULT_FILE_NAME_TEMPLATES
) {
  const id = `job_${randomBytes(8).toString('hex')}`
  const now = Date.now()
  const job: JobRecord = {
    id,
    input,
    adapter,
    maxHeight,
    fileNameTemplate,
    qualityNotice: null,
    archiveBase: null,
    status: 'queued',
    progress: 0,
    createdAt: now,
    updatedAt: now,
    error: null,
    resolved: null,
    media: [],
    cover: null,
    fileToken: randomBytes(16).toString('base64url'),
    dir: join(paths.tmp, id),
    controller: new AbortController()
  }
  jobs.set(id, job)
  mkdirSync(job.dir, { recursive: true })
  return job
}

export function getJob(id: string) {
  return jobs.get(id) ?? null
}

export function queueLength() {
  return queue.length
}

export function enqueue(job: JobRecord) {
  queue.push(job.id)
  emitJob(job)
  void pump()
}

export function cancelJob(id: string) {
  const job = jobs.get(id)
  if (!job) return false
  job.controller.abort()
  if (job.status === 'queued') {
    job.status = 'canceled'
    job.updatedAt = Date.now()
    emitJob(job)
  }
  return true
}

export async function removeJob(id: string) {
  const job = jobs.get(id)
  if (!job) return
  cancelJob(id)
  emitRemoved(id)
  jobs.delete(id)
  await rm(job.dir, { recursive: true, force: true }).catch(() => undefined)
}

export function shutdownJobs() {
  for (const job of jobs.values()) job.controller.abort()
  if (sweeper) clearInterval(sweeper)
}

export async function cleanupTmpOnStartup() {
  const entries = await readdir(paths.tmp).catch(() => [] as string[])
  for (const entry of entries) {
    await rm(join(paths.tmp, entry), { recursive: true, force: true }).catch(() => undefined)
  }
  if (entries.length > 0) log.info(`已清理 ${entries.length} 个上次遗留的临时目录`)
}

export function startSweeper() {
  if (sweeper) return
  sweeper = setInterval(() => {
    void sweep()
  }, 60_000)
  sweeper.unref()
}

async function sweep() {
  const now = Date.now()
  for (const job of jobs.values()) {
    if (['queued', 'resolving', 'downloading'].includes(job.status)) continue
    if (now - job.updatedAt > config.jobTtlMs) await removeJob(job.id)
  }
}

async function pump() {
  if (running) return
  running = true
  try {
    while (queue.length > 0) {
      const id = queue.shift()
      if (!id) continue
      const job = jobs.get(id)
      if (!job || job.status === 'canceled') continue
      await runJob(job)
    }
  } finally {
    running = false
  }
}

async function extractFrame(videoPath: string, outputPath: string, signal: AbortSignal) {
  await execFileAsync(
    config.ffmpegPath,
    ['-y', '-ss', '0.5', '-i', videoPath, '-frames:v', '1', '-q:v', '2', outputPath],
    { timeout: 30_000, signal }
  )
}

async function readMediaSize(filePath: string): Promise<{ width: number; height: number } | null> {
  try {
    const { stdout } = await execFileAsync(
      config.ffprobePath,
      [
        '-v',
        'error',
        '-select_streams',
        'v:0',
        '-show_entries',
        'stream=width,height',
        '-of',
        'csv=p=0',
        filePath
      ],
      { timeout: 15_000 }
    )
    const [rawWidth, rawHeight] = String(stdout)
      .trim()
      .split(/[,\s]+/)
    const width = Number(rawWidth)
    const height = Number(rawHeight)
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0)
      return null
    return { width, height }
  } catch {
    return null
  }
}

function fileExists(dir: string, name: string): Promise<boolean> {
  return stat(join(dir, name)).then(
    () => true,
    () => false
  )
}

async function renameMediaFile(
  job: JobRecord,
  media: JobMedia,
  base: string,
  ext: string
): Promise<string> {
  const maxBase = MAX_FILE_BASE_BYTES - byteLength(ext)
  const trimmed = truncateUtf8(base, maxBase)
  if (!trimmed) return baseWithoutExtension(media.fileName)

  let candidate = `${trimmed}${ext}`
  let counter = 2
  while (candidate !== media.fileName && (await fileExists(job.dir, candidate))) {
    const suffix = `_${counter}`
    candidate = `${truncateUtf8(trimmed, maxBase - byteLength(suffix))}${suffix}${ext}`
    counter += 1
    if (counter > 999) break
  }
  if (candidate === media.fileName) return trimmed

  try {
    await rename(join(job.dir, media.fileName), join(job.dir, candidate))
    media.fileName = candidate
  } catch {
    return baseWithoutExtension(media.fileName)
  }
  return baseWithoutExtension(candidate)
}

interface NamingContext {
  now: ReturnType<typeof dateTimeParts>
  published: ReturnType<typeof dateTimeParts> | null
  platform: string
  kind: string
  title: string
  author?: string
}

function namingFields(
  context: NamingContext,
  media: JobMedia,
  index: number | undefined,
  resolution: string
): FileNameFields {
  return {
    title: context.title,
    author: context.author,
    platform: context.platform,
    kind: context.kind,
    index,
    label: media.label,
    resolution,
    date: context.now.date,
    time: context.now.time,
    pubdate: context.published?.date,
    pubtime: context.published?.time
  }
}

async function applyFileNameTemplates(job: JobRecord) {
  const resolved = job.resolved
  if (!resolved || job.media.length === 0) return

  const templates = job.fileNameTemplate ?? DEFAULT_FILE_NAME_TEMPLATES
  const context: NamingContext = {
    now: dateTimeParts(Date.now()),
    published: resolved.publishedAt ? dateTimeParts(resolved.publishedAt) : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author
  }

  let imageIndex = 0
  let videoIndex = 0
  let previousBase = ''
  let lastVideoBase = ''
  for (const media of job.media) {
    const ext = extensionOf(media.fileName)
    if (media.kind === 'audio') {
      const audioBaseSource = lastVideoBase || previousBase
      if (!audioBaseSource) continue
      const suffix = '_音频'
      const maxBase = MAX_FILE_BASE_BYTES - byteLength(ext)
      const audioBase = `${truncateUtf8(audioBaseSource, maxBase - byteLength(suffix))}${suffix}`
      await renameMediaFile(job, media, audioBase, ext)
      continue
    }

    const isImage = media.kind === 'image'
    if (isImage) imageIndex += 1
    else videoIndex += 1
    const template = isImage
      ? templates.images
      : resolved.kind === 'live'
        ? templates.live
        : templates.video
    const rendered = renderFileNameBase(
      template,
      namingFields(context, media, isImage ? imageIndex : videoIndex, resolutionOf(media.label)),
      MAX_FILE_BASE_BYTES - byteLength(ext)
    )
    if (!rendered) continue
    previousBase = await renameMediaFile(job, media, rendered, ext)
    if (!isImage) lastVideoBase = previousBase
  }

  if (resolved.kind === 'images') {
    const firstImage = job.media.find((media) => media.kind === 'image')
    job.archiveBase = firstImage
      ? renderFileNameBase(
          templates.images,
          namingFields(context, firstImage, undefined, resolutionOf(firstImage.label))
        ) || null
      : null
  } else {
    job.archiveBase = null
  }
}

async function applyCoverFileName(job: JobRecord) {
  const resolved = job.resolved
  const cover = job.cover
  if (!resolved || !cover || !cover.fileName) return

  const source = job.media.find((media) => media.kind === 'video') ?? job.media[0]
  if (!source) return

  const context: NamingContext = {
    now: dateTimeParts(Date.now()),
    published: resolved.publishedAt ? dateTimeParts(resolved.publishedAt) : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author
  }
  const ext = extensionOf(cover.fileName)
  const maxBase = MAX_FILE_BASE_BYTES - byteLength(ext)
  const base = renderCoverFileNameBase(
    namingFields(context, source, 1, resolutionOf(source.label)),
    maxBase - byteLength('_封面')
  )
  if (!base) return

  const trimmed = truncateUtf8(`${base}_封面`, maxBase)
  let candidate = `${trimmed}${ext}`
  let counter = 2
  while (candidate !== cover.fileName && (await fileExists(job.dir, candidate))) {
    const suffix = `_${counter}`
    candidate = `${truncateUtf8(trimmed, maxBase - byteLength(suffix))}${suffix}${ext}`
    counter += 1
    if (counter > 999) break
  }
  if (candidate === cover.fileName) return

  try {
    await rename(join(job.dir, cover.fileName), join(job.dir, candidate))
    cover.fileName = candidate
  } catch {
    // 封面改名失败不影响主媒体
  }
}

export async function updateJobFileNameTemplate(
  job: JobRecord,
  templates: FileNameTemplates
): Promise<void> {
  job.fileNameTemplate = templates
  if (job.status !== 'ready') return
  await applyFileNameTemplates(job)
  await applyCoverFileName(job)
  job.updatedAt = Date.now()
  emitJob(job)
}

function shortSideOfItem(item: ResolvedMedia['items'][number]): number {
  const width = item.width ?? 0
  const height = item.height ?? 0
  if (width > 0 && height > 0) return shortSide({ width, height })
  const dims = /(\d+)\s*[×x]\s*(\d+)/.exec(item.label)
  if (dims) {
    const w = Number(dims[1])
    const h = Number(dims[2])
    if (w > 0 && h > 0) return Math.min(w, h)
  }
  const p = /(\d{3,4})\s*[pP]/.exec(item.label)
  if (p) return Number(p[1])
  return 0
}

/**
 * `/api/resolve` 完整下载仍按 `maxHeight` 选一个默认视频档位与一条音频，
 * 仅用于旧客户端 / 本机下载；`/api/plan` 与 `/api/direct` 会返回全部候选。
 */
export function selectForJob(resolved: ResolvedMedia, maxHeight?: number): ResolvedMedia {
  if (resolved.kind !== 'video') return resolved
  const videos = resolved.items.filter((item) => item.kind === 'video')
  if (videos.length === 0) return resolved
  const sides = videos.map(shortSideOfItem).filter((side) => side > 0)
  const maxAvailable = sides.length > 0 ? Math.max(...sides) : 0
  const qualityFallback = Boolean(
    resolved.qualityFallback ||
    (maxHeight && maxHeight > 0 && maxAvailable > 0 && maxHeight > maxAvailable)
  )
  const known = videos.filter((item) => shortSideOfItem(item) > 0)
  const capped =
    maxHeight && maxHeight > 0 ? known.filter((item) => shortSideOfItem(item) <= maxHeight) : known
  const pool = capped.length > 0 ? capped : known.length > 0 ? known : videos
  // 全部档位都高于上限时默认选最低可用档；上限内的档位则选最高档。
  const chooseLowest = Boolean(
    maxHeight && maxHeight > 0 && capped.length === 0 && known.length > 0
  )
  const selectedVideo = [...pool].sort((left, right) => {
    const leftSide = shortSideOfItem(left)
    const rightSide = shortSideOfItem(right)
    const bySide = chooseLowest ? leftSide - rightSide : rightSide - leftSide
    if (bySide !== 0) return bySide
    const byCodec = codecRank(left.codec) - codecRank(right.codec)
    if (byCodec !== 0) return byCodec
    const byBitrate = (right.bitrate ?? 0) - (left.bitrate ?? 0)
    if (byBitrate !== 0) return byBitrate
    const bySize = (right.size ?? 0) - (left.size ?? 0)
    if (bySize !== 0) return bySize
    return left.index - right.index
  })[0]!
  const audios = resolved.items.filter((item) => item.kind === 'audio')
  const directAudios = audios.filter((item) => !item.extractFromBase || item.audioDirect)
  const audioPool = directAudios.length > 0 ? directAudios : audios
  const selectedAudio = [...audioPool].sort((left, right) => {
    const byBitrate = (right.bitrate ?? 0) - (left.bitrate ?? 0)
    if (byBitrate !== 0) return byBitrate
    const bySize = (right.size ?? 0) - (left.size ?? 0)
    if (bySize !== 0) return bySize
    return left.index - right.index
  })[0]
  const keep = new Set<number>([
    selectedVideo.index,
    ...(selectedAudio ? [selectedAudio.index] : []),
    ...resolved.items.filter((item) => item.kind === 'image').map((item) => item.index)
  ])
  return {
    ...resolved,
    ...(qualityFallback ? { qualityFallback: true } : {}),
    items: resolved.items.filter((item) => keep.has(item.index))
  }
}

async function runJob(job: JobRecord) {
  const signal = job.controller.signal
  let cacheKey: string | null = null
  try {
    job.status = 'resolving'
    job.updatedAt = Date.now()
    emitJob(job)

    cacheKey = resolveCacheKey(job.adapter.id, job.input, job.maxHeight)
    let resolved = resolveCache.get(cacheKey)
    if (resolved) {
      log.info(`任务 ${job.id} 命中解析缓存（${job.adapter.id}）`)
    } else {
      resolved = await job.adapter.resolve(
        job.input,
        signal,
        {
          maxHeight: job.maxHeight
        },
        nodeHost
      )
      if (resolved.items.length > 0) resolveCache.set(cacheKey, resolved)
    }
    resolved = selectForJob(resolved, job.maxHeight)
    if (resolved.items.length === 0) throw new AppError('NO_MEDIA', '没有找到可下载的内容', 422)

    job.resolved = resolved
    if (resolved.qualityFallback && job.maxHeight) {
      job.qualityNotice = { code: 'HIGHER_CAP_FALLBACK', maxHeight: job.maxHeight }
    }
    job.media = resolved.items.map((item) => ({
      index: item.index,
      kind: item.kind,
      label: item.label,
      fileName: item.fileNameBase,
      size: 0,
      state: 'pending'
    }))
    job.status = 'downloading'
    job.progress = 0
    job.updatedAt = Date.now()
    emitJob(job)

    const totalItems = resolved.items.length
    let finished = 0

    for (const item of resolved.items) {
      throwIfAborted(signal)
      const media = job.media.find((entry) => entry.index === item.index)
      if (!media) continue
      media.state = 'downloading'
      emitJob(job)

      const result = await job.adapter.download(
        item,
        job.dir,
        (loaded, total) => {
          media.size = loaded
          if (total && total > 0) {
            const current = Math.min(0.99, loaded / total)
            job.progress = Math.min(99, Math.round(((finished + current) / totalItems) * 100))
          }
          job.updatedAt = Date.now()
          emitJob(job)
        },
        signal
      )

      media.state = 'ready'
      media.fileName = result.fileName
      media.size = result.size
      if (result.label) media.label = result.label
      if (
        media.kind === 'video' &&
        !job.qualityNotice &&
        job.maxHeight &&
        result.availableMaxHeight &&
        result.availableMaxHeight < job.maxHeight
      ) {
        job.qualityNotice = { code: 'HIGHER_CAP_FALLBACK', maxHeight: job.maxHeight }
      }
      if (media.kind === 'video') {
        const size = await readMediaSize(join(job.dir, result.fileName))
        if (size) {
          media.label = `${size.width}×${size.height}`
          const dot = result.fileName.lastIndexOf('.')
          const base = dot > 0 ? result.fileName.slice(0, dot) : result.fileName
          const extension = dot > 0 ? result.fileName.slice(dot) : ''
          const renamed = `${base.replace(/_\d+p$/i, '')}_${size.width}×${size.height}${extension}`
          if (renamed !== result.fileName) {
            await rename(join(job.dir, result.fileName), join(job.dir, renamed))
            media.fileName = renamed
          }
        }
      }
      finished += 1
      job.progress = Math.min(99, Math.round((finished / totalItems) * 100))
      job.updatedAt = Date.now()
      emitJob(job)
    }

    await applyFileNameTemplates(job)
    emitJob(job)

    const candidates = resolved.coverCandidates ?? []
    for (const candidate of candidates) {
      throwIfAborted(signal)
      try {
        if (candidate.kind === 'frame') {
          const video = job.media.find((media) => media.kind === 'video' && media.state === 'ready')
          if (!video) continue
          const fileName = `${candidate.fileNameBase}.jpg`
          await extractFrame(join(job.dir, video.fileName), join(job.dir, fileName), signal)
          const size = await readMediaSize(join(job.dir, fileName))
          job.cover = {
            fileName,
            size: (await stat(join(job.dir, fileName))).size,
            state: 'ready',
            source: 'frame',
            width: size?.width ?? null,
            height: size?.height ?? null
          }
          break
        }

        if (!candidate.source) continue
        const cover = await job.adapter.download(
          {
            index: -1,
            kind: 'image',
            label: '封面',
            fileNameBase: candidate.fileNameBase,
            source: candidate.source
          },
          job.dir,
          () => {},
          signal
        )
        const measured = await readMediaSize(join(job.dir, cover.fileName))
        job.cover = {
          fileName: cover.fileName,
          size: cover.size,
          state: 'ready',
          source: candidate.kind,
          width: measured?.width ?? null,
          height: measured?.height ?? null
        }
        break
      } catch (error) {
        if (signal.aborted) throw error
      }
    }
    if (candidates.length > 0 && !job.cover) {
      job.cover = {
        fileName: '',
        size: 0,
        state: 'failed',
        source: null,
        width: null,
        height: null
      }
    }

    await applyCoverFileName(job)

    job.status = 'ready'
    job.progress = 100
    job.updatedAt = Date.now()
    emitJob(job)
    log.info(`任务 ${job.id} 完成：${job.resolved.title.slice(0, 40)}`)
  } catch (error) {
    if (signal.aborted) {
      job.status = 'canceled'
      job.error = {
        code: 'CANCELED',
        message: '任务已取消',
        action: 'none',
        retryable: false
      }
    } else {
      const appError =
        error instanceof AppError
          ? error
          : (error as Error)?.name === 'TimeoutError'
            ? new AppError('TIMEOUT', '平台响应超时', 504)
            : new AppError('INTERNAL', '解析失败，请稍后重试')
      job.status = 'failed'
      if (
        cacheKey &&
        ['DOWNLOAD_FAILED', 'URL_EXPIRED', 'RATE_LIMITED', 'FFMPEG_FAILED'].includes(appError.code)
      ) {
        resolveCache.delete(cacheKey)
      }
      job.error = {
        code: appError.code,
        message: appError.message,
        action: appError.action,
        retryable: appError.retryable,
        ...(appError.hint ? { hint: appError.hint } : {})
      }
      log.warn(`任务 ${job.id} 失败：${appError.code} ${appError.message}`)
    }
    job.updatedAt = Date.now()
    emitJob(job)
  }
}

function throwIfAborted(signal: AbortSignal) {
  if (signal.aborted) throw new DOMException('aborted', 'AbortError')
}

export function toPublicJob(job: JobRecord): PublicJob {
  return {
    id: job.id,
    status: job.status,
    progress: job.progress,
    createdAt: job.createdAt,
    updatedAt: job.updatedAt,
    error: job.error,
    result: job.resolved
      ? {
          platform: job.resolved.platform,
          kind: job.resolved.kind,
          title: job.resolved.title,
          desc: job.resolved.desc,
          author: job.resolved.author,
          cover: job.resolved.cover,
          durationMs: job.resolved.durationMs,
          publishedAt: job.resolved.publishedAt,
          live: job.resolved.live,
          qualityNotice: job.qualityNotice,
          archiveBase: job.archiveBase,
          media: job.media.map((media) => ({
            index: media.index,
            kind: media.kind,
            label: media.label,
            fileName: media.fileName,
            size: media.size,
            state: media.state,
            url:
              job.status === 'ready' && media.state === 'ready'
                ? `/api/jobs/${job.id}/file?index=${media.index}&token=${job.fileToken}`
                : null
          })),
          coverDownload: job.cover
            ? {
                fileName: job.cover.fileName,
                size: job.cover.size,
                state: job.cover.state,
                source: job.cover.source,
                width: job.cover.width,
                height: job.cover.height,
                url:
                  job.status === 'ready' && job.cover.state === 'ready'
                    ? `/api/jobs/${job.id}/cover?token=${job.fileToken}`
                    : null
              }
            : null
        }
      : null
  }
}

export function findMedia(job: JobRecord, index: number, fileName: string) {
  return job.media.find((media) => media.index === index && media.fileName === fileName) ?? null
}
