import { defineStore } from 'pinia'
import { computed, ref, watch } from 'vue'
import { ResolverError, type SyncEnvelope } from '@chengyu/media-core'
import { useAuthStore } from './auth'
import { useBookmarksStore } from './bookmarks'
import {
  BOOKMARK_SYNC_STORAGE_KEY,
  bookmarkDocument,
  hasBookmarkDocument,
  isEmptyBookmarks,
  parseSyncSettings,
  sameBookmarkData,
  serializeSyncSettings
} from '../utils/bookmark-sync'

const PUSH_DELAY_MS = 1500

export interface SyncConflictState {
  remote: SyncEnvelope<unknown>
  /** 首次开启同步时发现云端已有书签；此时还没启用，等用户选择 */
  enabling: boolean
}

export type BookmarkSyncStatus = 'off' | 'idle' | 'syncing' | 'synced' | 'error' | 'conflict'

function readSettings() {
  try {
    return parseSyncSettings(localStorage.getItem(BOOKMARK_SYNC_STORAGE_KEY))
  } catch {
    return parseSyncSettings(null)
  }
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : '同步失败，请稍后重试'
}

export const useBookmarkSyncStore = defineStore('bookmark-sync', () => {
  const auth = useAuthStore()
  const bookmarks = useBookmarksStore()

  const initial = readSettings()
  const enabled = ref(initial.enabled)
  const rev = ref(initial.rev)
  const lastSyncAt = ref(initial.lastSyncAt)
  const status = ref<BookmarkSyncStatus>(initial.enabled ? 'idle' : 'off')
  const error = ref('')
  const conflict = ref<SyncConflictState | null>(null)
  const dirty = ref(false)
  const initialized = ref(false)

  const applying = ref(false)
  let pushTimer: number | undefined
  let initializing: Promise<void> | null = null

  const signedIn = computed(() => auth.signedIn)
  const active = computed(() => enabled.value && auth.signedIn)
  const syncing = computed(() => status.value === 'syncing')

  function persistSettings() {
    try {
      localStorage.setItem(
        BOOKMARK_SYNC_STORAGE_KEY,
        serializeSyncSettings({
          enabled: enabled.value,
          rev: rev.value,
          lastSyncAt: lastSyncAt.value
        })
      )
    } catch {
      /* 隐私模式下忽略；本次会话仍然生效 */
    }
  }

  function setStatus(next: BookmarkSyncStatus) {
    status.value = next
  }

  function fail(cause: unknown) {
    error.value = messageOf(cause)
    setStatus('error')
  }

  function applyRemote(remote: SyncEnvelope<unknown>) {
    if (!hasBookmarkDocument(remote.data)) {
      throw new Error('云端书签数据格式无法识别')
    }
    applying.value = true
    const ok = (() => {
      try {
        return bookmarks.replaceRoot(remote.data)
      } finally {
        applying.value = false
      }
    })()
    if (!ok) throw new Error('云端书签数据无法写入本机')
    rev.value = remote.rev
    lastSyncAt.value = remote.updatedAt || Date.now()
    dirty.value = false
    persistSettings()
  }

  async function pushLocal(baseRev = rev.value, silent = false): Promise<boolean> {
    if (!silent) error.value = ''
    setStatus('syncing')
    try {
      const result = await auth.client().saveBookmarks({
        baseRev,
        data: bookmarkDocument(bookmarks.root)
      })
      rev.value = result.rev
      lastSyncAt.value = result.updatedAt
      dirty.value = false
      persistSettings()
      setStatus('synced')
      return true
    } catch (cause) {
      if (cause instanceof ResolverError && cause.code === 'SYNC_CONFLICT') {
        try {
          const remote = await auth.client().syncBookmarks()
          conflict.value = { remote, enabling: false }
          setStatus('conflict')
        } catch (nested) {
          fail(nested)
        }
        return false
      }
      fail(cause)
      return false
    }
  }

  function schedulePush() {
    if (pushTimer !== undefined) window.clearTimeout(pushTimer)
    pushTimer = window.setTimeout(() => {
      pushTimer = undefined
      if (!active.value || conflict.value) return
      void pushLocal()
    }, PUSH_DELAY_MS)
  }

  bookmarks.onPersist(() => {
    if (applying.value) return
    dirty.value = true
    if (!active.value || conflict.value) return
    schedulePush()
  })

  async function syncNow(): Promise<void> {
    if (!enabled.value) return
    if (!auth.signedIn && !(await auth.refresh())) return
    if (conflict.value) return
    error.value = ''
    setStatus('syncing')
    try {
      const remote = await auth.client().syncBookmarks()
      const remoteHasData = hasBookmarkDocument(remote.data)
      const localDoc = bookmarkDocument(bookmarks.root)

      if (remoteHasData && sameBookmarkData(remote.data, localDoc)) {
        rev.value = remote.rev
        dirty.value = false
        persistSettings()
        setStatus('synced')
        return
      }

      // 从没对齐过版本、云端又有数据时，不擅自覆盖本机
      const neverSynced = rev.value === 0 && lastSyncAt.value === 0
      if (remoteHasData && (neverSynced || dirty.value)) {
        conflict.value = { remote, enabling: false }
        setStatus('conflict')
        return
      }

      if (remoteHasData && remote.rev !== rev.value) {
        applyRemote(remote)
        setStatus('synced')
        return
      }

      if (!remoteHasData && !isEmptyBookmarks(bookmarks.root)) {
        await pushLocal(remote.rev)
        return
      }

      rev.value = remote.rev
      dirty.value = false
      persistSettings()
      setStatus('synced')
    } catch (cause) {
      fail(cause)
    }
  }

  async function init(): Promise<void> {
    if (initializing) return initializing
    initializing = (async () => {
      await auth.init()
      if (auth.authEnabled !== false) await auth.refresh()
      initialized.value = true
      if (!enabled.value) {
        setStatus('off')
        return
      }
      if (!auth.signedIn) {
        setStatus('idle')
        return
      }
      await syncNow()
    })()
    await initializing
  }

  /**
   * 开启同步。云端已有书签且本机也不为空时先不启用，
   * 交给 conflict 里的两个按钮决定覆盖方向。
   */
  async function enable(): Promise<boolean> {
    // 页面可能停留很久：先向服务端确认一次 Cookie 会话再决定是否提示登录
    if (!auth.signedIn) await auth.refresh()
    if (!auth.signedIn) {
      error.value = '请先登录账号'
      setStatus('idle')
      return false
    }
    error.value = ''
    conflict.value = null
    setStatus('syncing')
    try {
      const remote = await auth.client().syncBookmarks()
      if (hasBookmarkDocument(remote.data) && !isEmptyBookmarks(bookmarks.root)) {
        conflict.value = { remote, enabling: true }
        setStatus('conflict')
        return false
      }
      enabled.value = true
      rev.value = remote.rev
      persistSettings()
      if (hasBookmarkDocument(remote.data)) {
        applyRemote(remote)
        setStatus('synced')
      } else if (isEmptyBookmarks(bookmarks.root)) {
        dirty.value = false
        lastSyncAt.value = Date.now()
        persistSettings()
        setStatus('synced')
      } else {
        dirty.value = true
        await pushLocal(remote.rev)
      }
      return true
    } catch (cause) {
      fail(cause)
      return false
    }
  }

  function disable(): void {
    if (pushTimer !== undefined) {
      window.clearTimeout(pushTimer)
      pushTimer = undefined
    }
    enabled.value = false
    conflict.value = null
    dirty.value = false
    error.value = ''
    persistSettings()
    setStatus('off')
  }

  /** choice=remote 用云端覆盖本机；choice=local 用本机覆盖云端。 */
  async function resolveConflict(choice: 'remote' | 'local'): Promise<void> {
    const current = conflict.value
    if (!current) return
    error.value = ''
    if (current.enabling) {
      enabled.value = true
      persistSettings()
    }
    conflict.value = null

    if (choice === 'remote') {
      try {
        applyRemote(current.remote)
        setStatus('synced')
      } catch (cause) {
        fail(cause)
      }
      return
    }

    dirty.value = true
    await pushLocal(current.remote.rev)
  }

  function dismissConflict(): void {
    // 关闭弹窗不等于放弃冲突：保持 conflict 状态，下次打开还能继续选择
    if (conflict.value?.enabling) {
      enabled.value = false
      persistSettings()
    }
  }

  /** 用户选择暂不同步：清掉冲突并关闭同步，保留本机数据。 */
  function discardConflict(): void {
    conflict.value = null
    dirty.value = false
    enabled.value = false
    error.value = ''
    persistSettings()
    setStatus('off')
  }

  watch(
    () => auth.signedIn,
    (signed) => {
      if (!signed) {
        conflict.value = null
        error.value = ''
        setStatus(enabled.value ? 'idle' : 'off')
        return
      }
      if (initialized.value && enabled.value) void syncNow()
    }
  )

  return {
    enabled,
    rev,
    lastSyncAt,
    status,
    error,
    conflict,
    signedIn,
    active,
    syncing,
    initialized,
    init,
    enable,
    disable,
    syncNow,
    resolveConflict,
    dismissConflict,
    discardConflict
  }
})
