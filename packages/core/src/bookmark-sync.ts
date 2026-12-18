import type { BookmarkFolder } from './bookmarks.ts'

export const BOOKMARK_SYNC_STORAGE_KEY = 'json-toolbox:bookmark-sync'

export interface BookmarkSyncSettings {
  /** 用户是否允许把书签同步到账号 */
  enabled: boolean
  /** 最近一次与服务端对齐的版本号 */
  rev: number
  /** 最近一次成功同步的时间戳 */
  lastSyncAt: number
}

export const EMPTY_SYNC_SETTINGS: BookmarkSyncSettings = { enabled: false, rev: 0, lastSyncAt: 0 }

export function parseSyncSettings(raw: string | null): BookmarkSyncSettings {
  if (!raw) return { ...EMPTY_SYNC_SETTINGS }
  try {
    const parsed = JSON.parse(raw) as Partial<BookmarkSyncSettings>
    return {
      enabled: parsed.enabled === true,
      rev: typeof parsed.rev === 'number' && parsed.rev > 0 ? Math.trunc(parsed.rev) : 0,
      lastSyncAt:
        typeof parsed.lastSyncAt === 'number' && parsed.lastSyncAt > 0
          ? Math.trunc(parsed.lastSyncAt)
          : 0
    }
  } catch {
    return { ...EMPTY_SYNC_SETTINGS }
  }
}

export function serializeSyncSettings(settings: BookmarkSyncSettings): string {
  return JSON.stringify(settings)
}

/** 发给服务端的完整文档形状，和 localStorage 里的一致。 */
export function bookmarkDocument(root: BookmarkFolder): { version: 1; root: BookmarkFolder } {
  return { version: 1, root }
}

export function isEmptyBookmarks(root: BookmarkFolder): boolean {
  return root.children.length === 0
}

/** 只做结构比较：书签顺序也算改动，避免用户调整顺序后不触发同步。 */
export function sameBookmarkData(a: unknown, b: unknown): boolean {
  if (a === b) return true
  try {
    return JSON.stringify(a) === JSON.stringify(b)
  } catch {
    return false
  }
}

/** 服务端返回的 data 必须带 root（校验交给 parseStoredBookmarks）。 */
export function hasBookmarkDocument(data: unknown): data is { version?: number; root: unknown } {
  return Boolean(data && typeof data === 'object' && 'root' in (data as Record<string, unknown>))
}
