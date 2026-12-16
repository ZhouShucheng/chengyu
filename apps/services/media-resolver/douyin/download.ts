import { rm } from 'node:fs/promises'
import { join } from 'node:path'
import { config } from '../src/config.ts'
import { AppError } from '../src/errors.ts'
import { downloadHttp, checkMediaResponse, streamToFile } from '../src/http-download.ts'
import type { ProgressFn } from '../src/platform.ts'
import { planDouyinQuality, ratioUrl, VIDEO_RATIOS } from './format.ts'
import { isDouyinMediaHost } from './url.ts'

export interface DownloadOutcome {
  fileName: string
  size: number
  label?: string
  availableMaxHeight?: number
}

const BASE_HEADERS = {
  'user-agent': config.userAgent,
  'accept-encoding': 'identity',
  referer: 'https://www.douyin.com/',
  accept: '*/*'
}

async function fetchDouyinMedia(
  source: string,
  signal: AbortSignal,
  headers: Record<string, string>,
  range?: string,
  allowedHost?: string
): Promise<Response> {
  let current: URL
  try {
    current = new URL(source)
  } catch {
    throw new AppError('DOWNLOAD_FAILED', '媒体地址不合法')
  }

  for (let hop = 0; hop < 5; hop += 1) {
    if (
      (current.protocol !== 'https:' && current.protocol !== 'http:') ||
      (!isDouyinMediaHost(current.hostname) && current.hostname !== allowedHost)
    ) {
      throw new AppError('DOWNLOAD_FAILED', '媒体域名不在白名单')
    }
    const response = await fetch(current, {
      headers: range ? { ...headers, range } : headers,
      redirect: 'manual',
      signal
    })
    if (response.status >= 300 && response.status < 400) {
      const location = response.headers.get('location')
      await response.body?.cancel().catch(() => undefined)
      if (!location) throw new AppError('DOWNLOAD_FAILED', '媒体跳转缺少地址')
      try {
        current = new URL(location, current)
      } catch {
        throw new AppError('DOWNLOAD_FAILED', '媒体跳转地址不合法')
      }
      continue
    }
    return response
  }
  throw new AppError('DOWNLOAD_FAILED', '媒体跳转次数过多')
}

function requestDouyin(allowedHost?: string) {
  return (
    url: string,
    init: { headers: Record<string, string>; signal: AbortSignal; range?: string }
  ) => fetchDouyinMedia(url, init.signal, init.headers, init.range, allowedHost)
}

export async function downloadDouyinVideo(
  uri: string,
  dir: string,
  fileNameBase: string,
  onProgress: ProgressFn,
  signal: AbortSignal,
  allowedHost?: string,
  maxHeight?: number
): Promise<DownloadOutcome> {
  if (/^https?:\/\//i.test(uri)) {
    try {
      const parsed = new URL(uri)
      if (!isDouyinMediaHost(parsed.hostname) && parsed.hostname !== allowedHost) {
        throw new AppError('DOWNLOAD_FAILED', '媒体域名不在白名单')
      }
      const fileName = `${fileNameBase}.mp4`
      const result = await downloadHttp({
        url: parsed.toString(),
        filePath: join(dir, fileName),
        headers: BASE_HEADERS,
        onProgress,
        signal,
        request: requestDouyin(allowedHost),
        expected: 'video',
        label: '实况动图'
      })
      return { fileName, size: result.size, label: '实况动图' }
    } catch (error) {
      if (signal.aborted) throw error
      if (error instanceof AppError) throw error
      throw new AppError('DOWNLOAD_FAILED', '实况动图下载失败，链接可能已过期')
    }
  }

  let lastMessage = '视频下载失败'
  let availableMaxHeight: number | undefined
  let ratios: readonly string[] = VIDEO_RATIOS

  if (maxHeight && maxHeight > 0) {
    const available: string[] = []
    for (const ratio of VIDEO_RATIOS) {
      if (await probeRatio(uri, ratio, signal, allowedHost)) available.push(ratio)
    }
    if (available.length === 0) throw new AppError('DOWNLOAD_FAILED', lastMessage)

    const plan = planDouyinQuality(available, maxHeight)
    if (plan.tooLow) {
      throw new AppError(
        'QUALITY_NOT_AVAILABLE',
        '没有这个低档位的画质，请选择更高档画质或默认',
        422
      )
    }
    availableMaxHeight = plan.availableMaxHeight
    ratios = plan.ratios
  }

  for (const ratio of ratios) {
    const url = ratioUrl(uri, ratio)
    const fileName = `${fileNameBase}_${ratio}.mp4`
    try {
      const result = await downloadHttp({
        url,
        filePath: join(dir, fileName),
        headers: BASE_HEADERS,
        onProgress,
        signal,
        request: requestDouyin(allowedHost),
        expected: 'video',
        label: '视频'
      })
      return { fileName, size: result.size, label: ratio, availableMaxHeight }
    } catch (error) {
      if (signal.aborted) throw error
      await rm(join(dir, `${fileName}.part`), { force: true }).catch(() => undefined)
      await rm(join(dir, `${fileName}.part.json`), { force: true }).catch(() => undefined)
      if (error instanceof AppError && error.code === 'TOO_LARGE') throw error
      lastMessage = error instanceof Error ? error.message : lastMessage
    }
  }

  throw new AppError('DOWNLOAD_FAILED', lastMessage)
}

async function probeRatio(
  uri: string,
  ratio: string,
  signal: AbortSignal,
  allowedHost?: string
): Promise<boolean> {
  try {
    const response = await fetchDouyinMedia(
      ratioUrl(uri, ratio),
      signal,
      BASE_HEADERS,
      undefined,
      allowedHost
    )
    const type = response.headers.get('content-type') ?? ''
    const ok = response.ok && type.startsWith('video/')
    await response.body?.cancel().catch(() => undefined)
    return ok
  } catch (error) {
    if (signal.aborted) throw error
    return false
  }
}

export async function downloadDouyinImage(
  url: string,
  dir: string,
  fileNameBase: string,
  onProgress: ProgressFn,
  signal: AbortSignal,
  allowedHost?: string
): Promise<DownloadOutcome> {
  let lastError: unknown
  for (let attempt = 0; attempt < 2; attempt += 1) {
    let fileName = ''
    try {
      const response = await fetchDouyinMedia(url, signal, BASE_HEADERS, undefined, allowedHost)
      checkMediaResponse(response, 'image', '图片')
      const type = response.headers.get('content-type') ?? ''
      const extension = type.includes('png')
        ? 'png'
        : type.includes('webp')
          ? 'webp'
          : type.includes('gif')
            ? 'gif'
            : 'jpg'
      fileName = `${fileNameBase}.${extension}`
      const size = await streamToFile(response, join(dir, fileName), onProgress, signal)
      return { fileName, size }
    } catch (error) {
      if (signal.aborted) throw error
      lastError = error
      if (fileName) await rm(join(dir, fileName), { force: true }).catch(() => undefined)
      if (error instanceof AppError && error.code === 'TOO_LARGE') throw error
      if (error instanceof AppError && error.code === 'DOWNLOAD_FAILED') throw error
      if (error instanceof AppError && error.code === 'URL_EXPIRED') throw error
    }
  }

  throw lastError instanceof AppError
    ? lastError
    : new AppError('DOWNLOAD_FAILED', '图片下载失败或链接已过期')
}
