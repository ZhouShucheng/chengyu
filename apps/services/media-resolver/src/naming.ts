import {
  byteLength,
  dateTimeParts,
  MAX_FILE_BASE_BYTES,
  renderCoverFileNameBase,
  renderFileNameBase,
  truncateUtf8,
  type FileNameFields,
  type FileNameTemplates
} from './filename.ts'
import { kindLabel, platformLabel, resolutionOf } from './labels.ts'
import type { DirectInfo, MediaSource, ResolvedMedia } from './platform.ts'

function imageExtension(url?: string): string {
  const match = /\.(jpe?g|png|webp|gif|avif)(?:[?#]|$)/i.exec(url ?? '')
  if (!match) return '.jpg'
  return `.${match[1].toLowerCase().replace('jpeg', 'jpg')}`
}

function extensionFor(media: MediaSource, direct: DirectInfo | undefined): string {
  if (media.kind === 'image')
    return imageExtension(direct?.fetchUrl ?? direct?.openUrl ?? media.source)
  if (media.kind === 'audio') return '.m4a'
  return '.mp4'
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
  media: MediaSource,
  index: number | undefined
): FileNameFields {
  return {
    title: context.title,
    author: context.author,
    platform: context.platform,
    kind: context.kind,
    index,
    label: media.label,
    resolution: resolutionOf(media.label),
    date: context.now.date,
    time: context.now.time,
    pubdate: context.published?.date,
    pubtime: context.published?.time
  }
}

function fileNameFor(
  templates: FileNameTemplates,
  context: NamingContext,
  media: MediaSource,
  index: number | undefined,
  extension: string
): string {
  const template =
    media.kind === 'image'
      ? templates.images
      : context.kind === '实况'
        ? templates.live
        : templates.video
  const maxBase = MAX_FILE_BASE_BYTES - byteLength(extension)
  const base = renderFileNameBase(template, namingFields(context, media, index), maxBase)
  const cleaned = truncateUtf8(base || media.fileNameBase, maxBase)
  return `${cleaned || media.fileNameBase}${extension}`
}

function dedupeFileName(fileName: string, used: Set<string>): string {
  if (!used.has(fileName)) {
    used.add(fileName)
    return fileName
  }
  const dot = fileName.lastIndexOf('.')
  const base = dot > 0 ? fileName.slice(0, dot) : fileName
  const ext = dot > 0 ? fileName.slice(dot) : ''
  const maxBase = MAX_FILE_BASE_BYTES - byteLength(ext)
  let counter = 2
  while (true) {
    const suffix = `_${counter}`
    const candidate = `${truncateUtf8(base, maxBase - byteLength(suffix))}${suffix}${ext}`
    if (!used.has(candidate)) {
      used.add(candidate)
      return candidate
    }
    counter += 1
  }
}

export interface NamedMediaAssets {
  /** 按 `media.index` 取文件名，调用方不再按数组下标配对 */
  names: Map<number, string>
  /** 图文压缩包的公共文件名；非图文为 null */
  archiveBase: string | null
  /** 封面文件名；没有封面时为 null */
  coverFileName: string | null
}

/**
 * 直链结果和 MediaPlan 共用的文件名映射。
 * 只做命名，不生成接口结构；/api/direct 与 /api/plan 都从这里取名字。
 */
export function nameMediaAssets(
  resolved: ResolvedMedia,
  templates: FileNameTemplates
): NamedMediaAssets {
  const context: NamingContext = {
    now: dateTimeParts(Date.now()),
    published: resolved.publishedAt ? dateTimeParts(resolved.publishedAt) : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author
  }

  const names = new Map<number, string>()
  const usedNames = new Set<string>()
  let imageIndex = 0
  let videoIndex = 0
  let firstVideoBase = ''
  const videoBaseBySource = new Map<string, string>()

  for (const media of resolved.items) {
    const isImage = media.kind === 'image'
    if (isImage) imageIndex += 1
    else videoIndex += 1

    const extension = extensionFor(media, media.direct)
    let fileName = fileNameFor(
      templates,
      context,
      media,
      isImage ? imageIndex : videoIndex,
      extension
    )
    if (media.kind === 'audio') {
      const sourceBase = media.extractFromBase
        ? videoBaseBySource.get(media.extractFromBase)
        : undefined
      const base = sourceBase ?? firstVideoBase
      if (base) {
        const suffix = '_音频'
        const maxBase = MAX_FILE_BASE_BYTES - byteLength(extension)
        const trimmedBase = truncateUtf8(base, maxBase - byteLength(suffix))
        fileName = `${trimmedBase}${suffix}${extension}`
      }
    }

    fileName = dedupeFileName(fileName, usedNames)

    if (media.kind !== 'image' && media.kind !== 'audio') {
      const base = fileName.replace(extension, '')
      firstVideoBase ||= base
      if (!videoBaseBySource.has(media.fileNameBase)) {
        videoBaseBySource.set(media.fileNameBase, base)
      }
    }

    names.set(media.index, fileName)
  }

  const firstItem = resolved.items[0]
  const archiveBase =
    resolved.kind === 'images' && firstItem
      ? renderFileNameBase(templates.images, namingFields(context, firstItem, undefined)) || null
      : null

  let coverFileName = resolved.cover
    ? resolved.kind === 'images' && firstItem
      ? imageCoverName(templates, context, firstItem, resolved.cover)
      : coverNameFor(context, resolved)
    : null
  if (coverFileName) coverFileName = dedupeFileName(coverFileName, usedNames)

  return { names, archiveBase, coverFileName }
}

function imageCoverName(
  templates: FileNameTemplates,
  context: NamingContext,
  firstItem: MediaSource,
  coverUrl: string
): string | null {
  const extension = imageExtension(coverUrl)
  const maxBase = MAX_FILE_BASE_BYTES - byteLength('_封面') - byteLength(extension)
  const base = renderFileNameBase(
    templates.images,
    namingFields(context, firstItem, undefined),
    maxBase
  )
  return base ? `${base}_封面${extension}` : null
}

/** 视频 / 实况的封面名，使用与服务端下载一致的模板。 */
function coverNameFor(context: NamingContext, resolved: ResolvedMedia): string | null {
  if (!resolved.cover) return null
  const source = resolved.items.find((media) => media.kind === 'video') ?? resolved.items[0]
  if (!source) return null
  const extension = imageExtension(resolved.cover)
  const base = renderCoverFileNameBase(
    namingFields(context, source, 1),
    MAX_FILE_BASE_BYTES - byteLength('_封面') - byteLength(extension)
  )
  if (!base) return null
  return `${base}_封面${extension}`
}

/** 封面文件名；纯视频 / 实况结果才有，图文返回 null。 */
export function nameCoverFileName(resolved: ResolvedMedia): string | null {
  if (resolved.kind === 'images' || !resolved.cover) return null
  const context: NamingContext = {
    now: dateTimeParts(Date.now()),
    published: resolved.publishedAt ? dateTimeParts(resolved.publishedAt) : null,
    platform: platformLabel(resolved.platform),
    kind: kindLabel(resolved.kind),
    title: resolved.title,
    author: resolved.author
  }
  return coverNameFor(context, resolved)
}
