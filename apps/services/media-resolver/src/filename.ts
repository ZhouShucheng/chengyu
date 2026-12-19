import { AppError } from './errors.ts'

export const FILE_NAME_TOKENS = [
  'title',
  'author',
  'platform',
  'kind',
  'index',
  'label',
  'resolution',
  'date',
  'time',
  'pubdate',
  'pubtime'
] as const

export type FileNameToken = (typeof FILE_NAME_TOKENS)[number]

export interface FileNameTemplates {
  video: string
  images: string
  live: string
}

export const DEFAULT_FILE_NAME_TEMPLATES: FileNameTemplates = {
  video: '{platform}_{author}_{title}_{pubdate}_{resolution}',
  images: '{platform}_{author}_{title}_{pubdate}_{resolution}_{index}',
  live: '{platform}_{author}_{title}_{pubdate}_{resolution}_live{index}'
}

export const COVER_FILE_TEMPLATE = '{platform}_{author}_{title}_{pubdate}_封面'
export const MAX_TEMPLATE_LENGTH = 200
export const MAX_FILE_BASE_BYTES = 200

const TOKEN_RE = /\{([^{}]*)\}/g
const ILLEGAL_CHARS = /[\\/:*?"<>|]/g

function stripControl(value: string): string {
  return Array.from(value)
    .filter((char) => {
      const code = char.codePointAt(0) ?? 0
      return code >= 0x20 && code !== 0x7f
    })
    .join('')
}

export interface FileNameFields {
  title: string
  author?: string
  platform: string
  kind: string
  index?: number
  label?: string
  resolution?: string
  date?: string
  time?: string
  pubdate?: string
  pubtime?: string
}

function formatNumber(value?: number) {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? String(value) : ''
}

function sanitizeBase(value: string): string {
  return stripControl(value)
    .replace(ILLEGAL_CHARS, ' ')
    .replace(/_+/g, '_')
    .replace(/-{2,}/g, '-')
    .replace(/\s+/g, ' ')
    .replace(/^[\s._-]+|[\s._-]+$/g, '')
}

function sanitizePart(value: string): string {
  return stripControl(value).replace(ILLEGAL_CHARS, ' ').replace(/\s+/g, ' ').trim()
}

export function validateFileNameTemplates(input: unknown): FileNameTemplates {
  if (input === undefined || input === null) return { ...DEFAULT_FILE_NAME_TEMPLATES }
  if (typeof input !== 'object') {
    throw new AppError('INVALID_TEMPLATE', '文件名模板格式不正确', 400)
  }

  const record = input as Record<string, unknown>
  const result = { ...DEFAULT_FILE_NAME_TEMPLATES }
  for (const key of ['video', 'images', 'live'] as const) {
    const value = record[key]
    if (value === undefined) continue
    if (typeof value !== 'string') {
      throw new AppError('INVALID_TEMPLATE', '文件名模板必须是文本', 400)
    }
    result[key] = validateTemplateString(value)
  }
  return result
}

export function validateTemplateString(value: string): string {
  const trimmed = value.trim()
  if (!trimmed) {
    throw new AppError('INVALID_TEMPLATE', '文件名模板不能为空', 400)
  }
  if (trimmed.length > MAX_TEMPLATE_LENGTH) {
    throw new AppError('INVALID_TEMPLATE', `文件名模板不能超过 ${MAX_TEMPLATE_LENGTH} 个字符`, 400)
  }

  let unknown = ''
  trimmed.replace(TOKEN_RE, (_match, name: string) => {
    if (!(FILE_NAME_TOKENS as readonly string[]).includes(name)) unknown = name
    return ''
  })
  if (unknown || /[{}]/.test(trimmed.replace(TOKEN_RE, ''))) {
    throw new AppError(
      'INVALID_TEMPLATE',
      `文件名模板里有不支持的字段${unknown ? ` {${unknown}}` : ''}`,
      400
    )
  }
  return trimmed
}

function tokenValue(fields: FileNameFields, token: string): string {
  switch (token) {
    case 'title':
      return fields.title
    case 'author':
      return fields.author ?? ''
    case 'platform':
      return fields.platform
    case 'kind':
      return fields.kind
    case 'index':
      return formatNumber(fields.index)
    case 'label':
      return fields.label ?? ''
    case 'resolution':
      return fields.resolution ?? ''
    case 'date':
      return fields.date ?? ''
    case 'time':
      return fields.time ?? ''
    case 'pubdate':
      return fields.pubdate ?? ''
    case 'pubtime':
      return fields.pubtime ?? ''
    default:
      return ''
  }
}

function renderRaw(template: string, fields: FileNameFields): string {
  return template.replace(TOKEN_RE, (_match, token: string) => tokenValue(fields, token))
}

export function byteLength(value: string): number {
  let bytes = 0
  for (const char of value) {
    const code = char.codePointAt(0) ?? 0
    if (code <= 0x7f) bytes += 1
    else if (code <= 0x7ff) bytes += 2
    else if (code <= 0xffff) bytes += 3
    else bytes += 4
  }
  return bytes
}

export function truncateUtf8(value: string, maxBytes: number): string {
  if (maxBytes <= 0) return ''
  if (byteLength(value) <= maxBytes) return value
  let used = 0
  let result = ''
  for (const char of value) {
    const size = byteLength(char)
    if (used + size > maxBytes) break
    used += size
    result += char
  }
  return result
}

function cleanFields(fields: FileNameFields): FileNameFields {
  return {
    ...fields,
    title: sanitizePart(fields.title),
    author: sanitizePart(fields.author ?? ''),
    label: sanitizePart(fields.label ?? ''),
    resolution: sanitizePart(fields.resolution ?? ''),
    platform: sanitizePart(fields.platform),
    kind: sanitizePart(fields.kind)
  }
}

/** 渲染文件名主体（不含扩展名），标题过长时优先截断标题，保留模板其余部分 */
export function renderFileNameBase(
  template: string,
  input: FileNameFields,
  maxBytes = MAX_FILE_BASE_BYTES
): string {
  const fields = cleanFields(input)
  const full = sanitizeBase(renderRaw(template, fields))
  if (byteLength(full) <= maxBytes) return full

  const slots = (template.match(/\{title\}/g) ?? []).length
  if (slots > 0) {
    const withoutTitle = sanitizeBase(renderRaw(template, { ...fields, title: '' }))
    let available = maxBytes - byteLength(withoutTitle)
    while (available > 0) {
      const truncatedTitle = truncateUtf8(fields.title, Math.floor(available / slots))
      const candidate = sanitizeBase(renderRaw(template, { ...fields, title: truncatedTitle }))
      const bytes = byteLength(candidate)
      if (candidate && bytes <= maxBytes) return candidate
      const excess = bytes - maxBytes
      available -= excess > 0 ? excess : 1
    }
  }

  return truncateUtf8(full, maxBytes)
}

export function renderCoverFileNameBase(
  fields: FileNameFields,
  maxBytes = MAX_FILE_BASE_BYTES - 7
): string {
  const template = COVER_FILE_TEMPLATE.replace('_封面', '')
  return renderFileNameBase(template, fields, maxBytes)
}

export function dateTimeParts(timestamp: number): { date: string; time: string } {
  const date = new Date(timestamp)
  const pad = (value: number) => String(value).padStart(2, '0')
  return {
    date: `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}`,
    time: `${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`
  }
}
