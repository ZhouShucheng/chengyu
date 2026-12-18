import {
  findFolder,
  findFolderPath,
  findItemParent,
  hasBookmark,
  insertItemGrouped,
  mergeFolderChildren,
  type BookmarkFolder,
  type BookmarkItem
} from './bookmarks.ts'

export const TRASH_STORAGE_VERSION = 1
export const DEFAULT_TRASH_RETENTION_DAYS = 30
export const MIN_TRASH_RETENTION_DAYS = 1
export const MAX_TRASH_RETENTION_DAYS = 365
export const TRASH_DAY_MS = 24 * 60 * 60 * 1000

export interface TrashEntry {
  /** 沿用原条目 id，恢复后仍保持原来的 id */
  id: string
  /** 删除前的完整快照，文件夹包含子内容 */
  item: BookmarkItem
  /** 删除前所在的父文件夹 id */
  parentId: string
  /** 删除前所在文件夹的路径文字，根显示为「全部书签」 */
  path: string[]
  deletedAt: number
  expiresAt: number
}

export interface TrashPayload {
  version: typeof TRASH_STORAGE_VERSION
  retentionDays: number
  entries: TrashEntry[]
}

export interface RestoreTrashResult {
  restored: boolean
  merged: boolean
  skipped: boolean
  /** 原父文件夹已不存在，恢复到了「全部书签」 */
  relocated: boolean
}

export function clampTrashRetentionDays(value: unknown): number {
  const days = typeof value === 'number' ? value : Number(value)
  if (!Number.isFinite(days)) return DEFAULT_TRASH_RETENTION_DAYS
  return Math.min(MAX_TRASH_RETENTION_DAYS, Math.max(MIN_TRASH_RETENTION_DAYS, Math.round(days)))
}

/**
 * 删除前为每个顶层条目生成回收站快照。
 * 找不到的 id 会跳过，返回顺序与传入顺序一致。
 */
export function collectTrashEntries(
  root: BookmarkFolder,
  ids: string[],
  retentionDays: number,
  now: number
): TrashEntry[] {
  const days = clampTrashRetentionDays(retentionDays)
  const entries: TrashEntry[] = []

  for (const id of ids) {
    if (entries.some((entry) => entry.id === id)) continue
    const found = findItemParent(root, id)
    if (!found) continue

    const path = (findFolderPath(root, found.folder.id) ?? []).map((entry) => entry.label)
    entries.push({
      id: found.item.id,
      item: found.item,
      parentId: found.folder.id,
      path: path.length > 0 ? path : ['全部书签'],
      deletedAt: now,
      expiresAt: now + days * TRASH_DAY_MS
    })
  }

  return entries
}

export function pruneExpiredTrash(entries: TrashEntry[], now: number): TrashEntry[] {
  return entries.filter((entry) => entry.expiresAt > now)
}

export function trashRemainingDays(entry: TrashEntry, now: number): number {
  return Math.max(0, Math.ceil((entry.expiresAt - now) / TRASH_DAY_MS))
}

/**
 * 恢复到原来的父文件夹；原父文件夹不存在时恢复到「全部书签」。
 * 文件夹遇到同名文件夹时递归合并；书签遇到同名同地址时跳过。
 */
export function restoreTrashEntry(root: BookmarkFolder, entry: TrashEntry): RestoreTrashResult {
  const originalParent = findFolder(root, entry.parentId)
  const target = originalParent ?? root
  const relocated = originalParent === null
  const item = entry.item

  if (item.type === 'bookmark') {
    if (hasBookmark(target, item.url, item.title)) {
      return { restored: false, merged: false, skipped: true, relocated }
    }
    insertItemGrouped(target, item)
    return { restored: true, merged: false, skipped: false, relocated }
  }

  const existing = target.children.find(
    (child): child is BookmarkFolder => child.type === 'folder' && child.title === item.title
  )

  if (existing) {
    mergeFolderChildren(existing, item.children)
    return { restored: true, merged: true, skipped: false, relocated }
  }

  insertItemGrouped(target, item)
  return { restored: true, merged: false, skipped: false, relocated }
}

function isBookmarkItem(value: unknown): value is BookmarkItem {
  if (!value || typeof value !== 'object') return false
  const record = value as Record<string, unknown>
  if (typeof record.id !== 'string' || typeof record.title !== 'string') return false

  if (record.type === 'bookmark') return typeof record.url === 'string'
  if (record.type !== 'folder' || !Array.isArray(record.children)) return false

  return record.children.every(isBookmarkItem)
}

function readTrashEntry(value: unknown): TrashEntry | null {
  if (!value || typeof value !== 'object') return null
  const record = value as Record<string, unknown>

  if (typeof record.id !== 'string' || typeof record.parentId !== 'string') return null
  if (!isBookmarkItem(record.item)) return null
  if (!Array.isArray(record.path) || !record.path.every((part) => typeof part === 'string')) {
    return null
  }
  if (!Number.isFinite(record.deletedAt) || !Number.isFinite(record.expiresAt)) return null

  return {
    id: record.id,
    item: record.item,
    parentId: record.parentId,
    path: record.path,
    deletedAt: record.deletedAt as number,
    expiresAt: record.expiresAt as number
  }
}

export function parseStoredTrash(raw: string): TrashPayload | null {
  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch {
    return null
  }

  if (!parsed || typeof parsed !== 'object') return null
  const record = parsed as Record<string, unknown>
  if (record.version !== TRASH_STORAGE_VERSION) return null

  const entries: TrashEntry[] = []
  const seen = new Set<string>()
  if (Array.isArray(record.entries)) {
    for (const rawEntry of record.entries) {
      const entry = readTrashEntry(rawEntry)
      if (!entry || seen.has(entry.id)) continue
      seen.add(entry.id)
      entries.push(entry)
    }
  }

  return {
    version: TRASH_STORAGE_VERSION,
    retentionDays: clampTrashRetentionDays(record.retentionDays),
    entries
  }
}
