export interface BookmarkLink {
  type: 'bookmark'
  id: string
  title: string
  url: string
  addDate?: number
  lastModified?: number
}

export type BookmarkSortMode = 'newest' | 'oldest' | 'title'

export type BookmarkOrder = Partial<Record<BookmarkSortMode, string[]>>

export const BOOKMARK_SORT_MODES: BookmarkSortMode[] = ['newest', 'oldest', 'title']

export interface BookmarkFolder {
  type: 'folder'
  id: string
  title: string
  addDate?: number
  lastModified?: number
  personalToolbar?: boolean
  /** 每种排序方式各自记住的完整顺序（文件夹在前、书签在后） */
  orders?: BookmarkOrder
  children: BookmarkItem[]
}

export type BookmarkItem = BookmarkFolder | BookmarkLink

export interface NodeOptions {
  addDate?: number
  lastModified?: number
  personalToolbar?: boolean
}

export type ParseBookmarksResult =
  | { ok: true; root: BookmarkFolder; bookmarkCount: number; folderCount: number }
  | { ok: false; error: string }

export interface ImportAnalysis {
  duplicateIds: Set<string>
  duplicates: BookmarkLink[]
  totalBookmarkCount: number
  newBookmarkCount: number
}

export interface FolderOption {
  id: string
  label: string
}

export interface BookmarkSearchResult {
  item: BookmarkItem
  /** 条目所在文件夹的 id（文件夹结果是它的父文件夹） */
  parentId: string
  /** 从根到所在文件夹的标题路径，根显示为「全部书签」 */
  path: string[]
}

const SAFE_PROTOCOLS = /^(https?|ftp|file|mailto):/i
const TAG_RE = /<(?:"[^"]*"|'[^']*'|[^'">])*>/g

let fallbackId = 0

function createId(): string {
  if (typeof globalThis.crypto?.randomUUID === 'function') {
    return globalThis.crypto.randomUUID()
  }
  fallbackId += 1
  return `bookmark-${Date.now().toString(36)}-${fallbackId}`
}

export function createRootFolder(): BookmarkFolder {
  return { type: 'folder', id: 'root', title: '全部书签', children: [] }
}

export function createFolder(title: string, options: NodeOptions = {}): BookmarkFolder {
  return {
    type: 'folder',
    id: createId(),
    title: title.trim() || '未命名文件夹',
    addDate: options.addDate,
    lastModified: options.lastModified,
    personalToolbar: options.personalToolbar,
    children: []
  }
}

export function createBookmark(
  title: string,
  url: string,
  options: NodeOptions = {}
): BookmarkLink {
  return {
    type: 'bookmark',
    id: createId(),
    title: title.trim() || url,
    url,
    addDate: options.addDate,
    lastModified: options.lastModified
  }
}

export function normalizeUrl(input: string): string | null {
  const value = input.trim()
  if (!value) return null
  if (/^(javascript|data|vbscript):/i.test(value)) return null
  const candidate = /^[a-z][a-z0-9+.-]*:/i.test(value) ? value : `https://${value}`
  try {
    return new URL(candidate).href
  } catch {
    return null
  }
}

export function isSafeBookmarkUrl(url: string): boolean {
  return SAFE_PROTOCOLS.test(url.trim())
}

function decodeEntities(value: string): string {
  const named: Record<string, string> = {
    amp: '&',
    lt: '<',
    gt: '>',
    quot: '"',
    apos: "'",
    nbsp: ' '
  }

  return value.replace(/&(#x?[0-9a-f]+|[a-z][a-z0-9]*);/gi, (match, entity: string) => {
    const lower = entity.toLowerCase()
    if (lower.startsWith('#x')) {
      const code = Number.parseInt(lower.slice(2), 16)
      return code >= 0 && code <= 0x10ffff ? String.fromCodePoint(code) : match
    }
    if (lower.startsWith('#')) {
      const code = Number.parseInt(lower.slice(1), 10)
      return code >= 0 && code <= 0x10ffff ? String.fromCodePoint(code) : match
    }
    return named[lower] ?? match
  })
}

function parseAttributes(source: string): Record<string, string> {
  const attributes: Record<string, string> = {}
  const pattern = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/g
  let match: RegExpExecArray | null

  while ((match = pattern.exec(source))) {
    const value = match[2] ?? match[3] ?? match[4] ?? ''
    attributes[match[1].toLowerCase()] = decodeEntities(value)
  }

  return attributes
}

function parseTimestamp(value: string | undefined): number | undefined {
  if (!value) return undefined
  const parsed = Number.parseInt(value, 10)
  return Number.isFinite(parsed) ? parsed : undefined
}

function cleanText(fragment: string): string {
  return decodeEntities(fragment.replace(/<[^>]*>/g, ''))
    .replace(/[\r\n\t]+/g, ' ')
    .trim()
}

function readElementText(
  source: string,
  start: number,
  tagName: string
): { text: string; end: number } {
  const closing = new RegExp(`</${tagName}\\s*>`, 'ig')
  closing.lastIndex = start
  const match = closing.exec(source)

  if (!match) {
    const nextTag = source.indexOf('<', start)
    const end = nextTag === -1 ? source.length : nextTag
    return { text: cleanText(source.slice(start, end)), end }
  }

  return {
    text: cleanText(source.slice(start, match.index)),
    end: match.index + match[0].length
  }
}

/** 解析 Chrome / Edge / Firefox / Safari 导出的 Netscape 书签 HTML */
export function parseBookmarksHtml(html: string): ParseBookmarksResult {
  const root = createRootFolder()
  const stack: BookmarkFolder[] = [root]
  const source = html.replace(/<!--[\s\S]*?-->/g, '')

  let pendingFolder: BookmarkFolder | null = null
  let bookmarkCount = 0
  let folderCount = 0

  TAG_RE.lastIndex = 0
  let match: RegExpExecArray | null

  while ((match = TAG_RE.exec(source))) {
    const tag = match[0]
    const nameMatch = /^<\s*(\/?)\s*([a-zA-Z][\w:-]*)/.exec(tag)
    if (!nameMatch) continue

    const closing = nameMatch[1] === '/'
    const name = nameMatch[2].toLowerCase()
    const attributeSource = tag.slice(
      nameMatch[0].length,
      tag.endsWith('/>') ? tag.length - 2 : tag.length - 1
    )
    const attributes = parseAttributes(attributeSource)

    if (name === 'dl') {
      if (closing) {
        if (stack.length > 1) stack.pop()
        pendingFolder = null
      } else if (pendingFolder) {
        stack.push(pendingFolder)
        pendingFolder = null
      }
      continue
    }

    if (closing) continue

    if (name === 'h3') {
      const { text, end } = readElementText(source, TAG_RE.lastIndex, 'h3')
      const folder = createFolder(text || '未命名文件夹', {
        addDate: parseTimestamp(attributes.add_date),
        lastModified: parseTimestamp(attributes.last_modified),
        personalToolbar: attributes.personal_toolbar_folder?.toLowerCase() === 'true'
      })
      stack[stack.length - 1].children.push(folder)
      folderCount += 1
      pendingFolder = folder
      TAG_RE.lastIndex = end
      continue
    }

    if (name === 'a') {
      const { text, end } = readElementText(source, TAG_RE.lastIndex, 'a')
      const url = attributes.href?.trim() ?? ''
      if (url) {
        stack[stack.length - 1].children.push(
          createBookmark(text || url, url, {
            addDate: parseTimestamp(attributes.add_date),
            lastModified: parseTimestamp(attributes.last_modified)
          })
        )
        bookmarkCount += 1
      }
      pendingFolder = null
      TAG_RE.lastIndex = end
    }
  }

  if (bookmarkCount === 0 && folderCount === 0) {
    return { ok: false, error: '没有找到书签，请确认文件是浏览器导出的 HTML 书签。' }
  }

  return { ok: true, root, bookmarkCount, folderCount }
}

function escapeHtml(value: string): string {
  return value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
}

function dateAttribute(name: string, value: number | undefined): string {
  return value === undefined ? '' : ` ${name}="${value}"`
}

function writeChildren(
  folder: BookmarkFolder,
  depth: number,
  lines: string[],
  mode?: BookmarkSortMode
): void {
  const indent = '    '.repeat(depth)
  const children = mode ? orderChildren(folder, mode) : folder.children

  for (const item of children) {
    if (item.type === 'bookmark') {
      lines.push(
        `${indent}<DT><A HREF="${escapeHtml(item.url)}"${dateAttribute(
          'ADD_DATE',
          item.addDate
        )}${dateAttribute('LAST_MODIFIED', item.lastModified)}>${escapeHtml(
          item.title || item.url
        )}</A>`
      )
      continue
    }

    lines.push(
      `${indent}<DT><H3${dateAttribute('ADD_DATE', item.addDate)}${dateAttribute(
        'LAST_MODIFIED',
        item.lastModified
      )}${
        item.personalToolbar ? ' PERSONAL_TOOLBAR_FOLDER="true"' : ''
      }>${escapeHtml(item.title || '未命名文件夹')}</H3>`
    )
    lines.push(`${indent}<DL><p>`)
    writeChildren(item, depth + 1, lines, mode)
    lines.push(`${indent}</DL><p>`)
  }
}

/** 导出浏览器可识别的 Netscape 书签 HTML，保留文件夹结构和当前排序 */
export function serializeBookmarks(root: BookmarkFolder, mode?: BookmarkSortMode): string {
  const lines = [
    '<!DOCTYPE NETSCAPE-Bookmark-file-1>',
    '<!-- This is an automatically generated file.',
    '     It will be read and overwritten.',
    '     DO NOT EDIT! -->',
    '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
    '<TITLE>Bookmarks</TITLE>',
    '<H1>Bookmarks</H1>',
    '<DL><p>'
  ]

  writeChildren(root, 1, lines, mode)
  lines.push('</DL><p>')

  return `${lines.join('\n')}\n`
}

export function bookmarkKey(bookmark: BookmarkLink): string {
  return `${bookmark.url}\u0000${bookmark.title}`
}

export function collectBookmarkLinks(folder: BookmarkFolder): BookmarkLink[] {
  const bookmarks: BookmarkLink[] = []

  for (const item of folder.children) {
    if (item.type === 'bookmark') bookmarks.push(item)
    else bookmarks.push(...collectBookmarkLinks(item))
  }

  return bookmarks
}

export function countFolders(folder: BookmarkFolder): number {
  let total = 0

  for (const item of folder.children) {
    if (item.type === 'folder') total += 1 + countFolders(item)
  }

  return total
}

export function analyzeImport(incoming: BookmarkFolder, existing: BookmarkFolder): ImportAnalysis {
  const existingKeys = new Set(collectBookmarkLinks(existing).map(bookmarkKey))
  const seenKeys = new Set<string>()
  const duplicateIds = new Set<string>()
  const duplicates: BookmarkLink[] = []
  let totalBookmarkCount = 0

  const walk = (folder: BookmarkFolder) => {
    for (const item of folder.children) {
      if (item.type === 'folder') {
        walk(item)
        continue
      }

      totalBookmarkCount += 1
      const key = bookmarkKey(item)
      if (existingKeys.has(key) || seenKeys.has(key)) {
        duplicateIds.add(item.id)
        duplicates.push(item)
      } else {
        seenKeys.add(key)
      }
    }
  }

  walk(incoming)

  return {
    duplicateIds,
    duplicates,
    totalBookmarkCount,
    newBookmarkCount: totalBookmarkCount - duplicates.length
  }
}

function removeDuplicates(
  folder: BookmarkFolder,
  duplicateIds: Set<string>
): { folder: BookmarkFolder; removed: boolean } {
  const children: BookmarkItem[] = []
  let removed = false

  for (const item of folder.children) {
    if (item.type === 'bookmark') {
      if (duplicateIds.has(item.id)) removed = true
      else children.push(item)
      continue
    }

    const result = removeDuplicates(item, duplicateIds)
    removed = removed || result.removed
    if (result.folder.children.length === 0 && result.removed) {
      // 整个文件夹都是重复项，连同空文件夹一起跳过
      continue
    }
    children.push(result.folder)
  }

  return { folder: { ...folder, children }, removed }
}

/** 去掉重复书签；因去重变空的文件夹会被移除，原本就空的文件夹保留 */
export function removeDuplicateBookmarks(
  folder: BookmarkFolder,
  duplicateIds: Set<string>
): BookmarkFolder {
  return removeDuplicates(folder, duplicateIds).folder
}

export function findFolder(folder: BookmarkFolder, id: string): BookmarkFolder | null {
  if (folder.id === id) return folder

  for (const item of folder.children) {
    if (item.type === 'folder') {
      const found = findFolder(item, id)
      if (found) return found
    }
  }

  return null
}

export function findItem(folder: BookmarkFolder, id: string): BookmarkItem | null {
  for (const item of folder.children) {
    if (item.id === id) return item
    if (item.type === 'folder') {
      const found = findItem(item, id)
      if (found) return found
    }
  }

  return null
}

export function findItemParent(
  folder: BookmarkFolder,
  id: string
): { folder: BookmarkFolder; index: number; item: BookmarkItem } | null {
  for (let index = 0; index < folder.children.length; index += 1) {
    const item = folder.children[index]
    if (item.id === id) return { folder, index, item }
    if (item.type === 'folder') {
      const found = findItemParent(item, id)
      if (found) return found
    }
  }

  return null
}

export function findFolderPath(
  folder: BookmarkFolder,
  id: string,
  path: FolderOption[] = []
): FolderOption[] | null {
  const nextPath = [...path, { id: folder.id, label: folder.title || '全部书签' }]

  if (folder.id === id) return nextPath

  for (const item of folder.children) {
    if (item.type === 'folder') {
      const found = findFolderPath(item, id, nextPath)
      if (found) return found
    }
  }

  return null
}

export function listFolderOptions(folder: BookmarkFolder): FolderOption[] {
  const options: FolderOption[] = [{ id: folder.id, label: folder.title || '全部书签' }]

  const walk = (parent: BookmarkFolder, path: string[]) => {
    for (const item of parent.children) {
      if (item.type !== 'folder') continue
      const labels = [...path, item.title]
      options.push({ id: item.id, label: labels.join(' / ') })
      walk(item, labels)
    }
  }

  walk(folder, [])
  return options
}

/** 收集整棵树里所有文件夹的 id，用于移动弹窗默认全部展开 */
export function collectFolderIds(folder: BookmarkFolder, ids: string[] = []): string[] {
  ids.push(folder.id)
  for (const item of folder.children) {
    if (item.type === 'folder') collectFolderIds(item, ids)
  }
  return ids
}

/**
 * 全局搜索文件夹名、书签名和书签链接（大小写不敏感）。
 * 结果按深度优先顺序返回，并带上所在文件夹路径。
 */
export function searchBookmarks(folder: BookmarkFolder, query: string): BookmarkSearchResult[] {
  const keyword = query.trim().toLowerCase()
  if (!keyword) return []

  const results: BookmarkSearchResult[] = []

  const walk = (parent: BookmarkFolder, path: string[]) => {
    const folderPath = [...path, parent.title || '全部书签']
    for (const item of parent.children) {
      const matches =
        item.type === 'folder'
          ? item.title.toLowerCase().includes(keyword)
          : item.title.toLowerCase().includes(keyword) || item.url.toLowerCase().includes(keyword)

      if (matches) {
        results.push({ item, parentId: parent.id, path: folderPath })
      }

      if (item.type === 'folder') walk(item, folderPath)
    }
  }

  walk(folder, [])
  return [
    ...results.filter((result) => result.item.type === 'folder'),
    ...results.filter((result) => result.item.type === 'bookmark')
  ]
}

export function folderHasDescendant(folder: BookmarkFolder, id: string): boolean {
  for (const item of folder.children) {
    if (item.type !== 'folder') continue
    if (item.id === id || folderHasDescendant(item, id)) return true
  }

  return false
}

export function removeItem(folder: BookmarkFolder, id: string): boolean {
  const found = findItemParent(folder, id)
  if (!found) return false
  found.folder.children.splice(found.index, 1)
  return true
}

/** 文件夹始终排在书签前面；新文件夹插到最后一个文件夹之后 */
export function insertItemGrouped(parent: BookmarkFolder, item: BookmarkItem): void {
  if (item.type === 'bookmark') {
    parent.children.push(item)
    return
  }

  let index = parent.children.length
  while (index > 0 && parent.children[index - 1].type === 'bookmark') index -= 1
  parent.children.splice(index, 0, item)
}

export function moveItem(folder: BookmarkFolder, id: string, targetFolderId: string): boolean {
  const source = findItemParent(folder, id)
  const target = findFolder(folder, targetFolderId)
  if (!source || !target) return false

  if (
    source.item.type === 'folder' &&
    (source.item.id === target.id || folderHasDescendant(source.item, target.id))
  ) {
    return false
  }

  source.folder.children.splice(source.index, 1)
  insertItemGrouped(target, source.item)
  return true
}

/**
 * 统一成「文件夹在前、书签在后」的顺序，递归处理所有子文件夹。
 * 保留两类内部原有的相对顺序。
 */
export function normalizeFolderOrder(folder: BookmarkFolder): boolean {
  let changed = false

  for (const item of folder.children) {
    if (item.type === 'folder' && normalizeFolderOrder(item)) changed = true
  }

  const ordered = [
    ...folder.children.filter((item) => item.type === 'folder'),
    ...folder.children.filter((item) => item.type === 'bookmark')
  ]

  if (ordered.some((item, index) => item !== folder.children[index])) {
    folder.children = ordered
    changed = true
  }

  return changed
}

const titleCollator = new Intl.Collator('zh-CN', { numeric: true, sensitivity: 'base' })

function sortTimestamp(item: BookmarkItem): number | undefined {
  return item.addDate ?? item.lastModified
}

function compareByDate(a: BookmarkItem, b: BookmarkItem, mode: 'newest' | 'oldest'): number {
  const aTime = sortTimestamp(a)
  const bTime = sortTimestamp(b)

  // 没有日期的条目在两种日期排序里都放到最后
  if (aTime === undefined && bTime === undefined) return 0
  if (aTime === undefined) return 1
  if (bTime === undefined) return -1

  return mode === 'newest' ? bTime - aTime : aTime - bTime
}

/**
 * 按排序方式计算文件夹的展示顺序：文件夹始终在前，书签在后。
 * 如果该方式保存过顺序，就沿用保存的顺序；新条目按当前排序规则插入。
 */
export function orderChildren(folder: BookmarkFolder, mode: BookmarkSortMode): BookmarkItem[] {
  const storedIds = folder.orders?.[mode]
  const folders = folder.children.filter((item): item is BookmarkFolder => item.type === 'folder')
  const bookmarks = folder.children.filter((item): item is BookmarkLink => item.type === 'bookmark')

  return [...orderGroup(folders, storedIds, mode), ...orderGroup(bookmarks, storedIds, mode)]
}

function compareItems(a: BookmarkItem, b: BookmarkItem, mode: BookmarkSortMode): number {
  return mode === 'title' ? titleCollator.compare(a.title, b.title) : compareByDate(a, b, mode)
}

function orderGroup(
  items: BookmarkItem[],
  storedIds: string[] | undefined,
  mode: BookmarkSortMode
): BookmarkItem[] {
  const byComparator = (a: BookmarkItem, b: BookmarkItem) => compareItems(a, b, mode)
  if (!storedIds || storedIds.length === 0) return [...items].sort(byComparator)

  const byId = new Map(items.map((item) => [item.id, item]))
  const ordered: BookmarkItem[] = []
  const used = new Set<string>()

  for (const id of storedIds) {
    const item = byId.get(id)
    if (!item || used.has(id)) continue
    ordered.push(item)
    used.add(id)
  }

  const missing = items.filter((item) => !used.has(item.id)).sort(byComparator)
  for (const item of missing) {
    const index = ordered.findIndex((existing) => byComparator(item, existing) < 0)
    if (index === -1) ordered.push(item)
    else ordered.splice(index, 0, item)
  }

  return ordered
}

/**
 * 把某一类（文件夹或书签）的新顺序写进当前排序方式的记忆。
 * 另一种类的位置和顺序保持不变，文件夹仍然在书签前面。
 */
export function reorderFolderItems(
  folder: BookmarkFolder,
  mode: BookmarkSortMode,
  type: BookmarkItem['type'],
  orderedIds: string[]
): boolean {
  const current = orderChildren(folder, mode)
  const folders = current.filter((item): item is BookmarkFolder => item.type === 'folder')
  const bookmarks = current.filter((item): item is BookmarkLink => item.type === 'bookmark')
  const group = type === 'folder' ? folders : bookmarks
  const byId = new Map(group.map((item) => [item.id, item]))
  const reordered: BookmarkItem[] = []

  for (const id of orderedIds) {
    const item = byId.get(id)
    if (!item) continue
    reordered.push(item)
    byId.delete(id)
  }

  for (const item of group) {
    if (byId.has(item.id)) reordered.push(item)
  }

  const next = type === 'folder' ? [...reordered, ...bookmarks] : [...folders, ...reordered]
  const nextIds = next.map((item) => item.id)
  const previous = folder.orders?.[mode]
  if (previous && previous.length === nextIds.length) {
    const same = previous.every((id, index) => id === nextIds[index])
    if (same) return false
  }

  folder.orders = { ...folder.orders, [mode]: nextIds }
  return true
}

/**
 * 批量删除选中的文件夹和书签，返回实际删除数量。
 * 文件夹会连同里面的全部内容一起删除。
 */
export interface BatchRemoveResult {
  removed: number
  removedBookmarks: number
  removedFolders: number
}

export function removeItems(folder: BookmarkFolder, ids: string[]): BatchRemoveResult {
  const result: BatchRemoveResult = { removed: 0, removedBookmarks: 0, removedFolders: 0 }
  if (ids.length === 0) return result

  const wanted = new Set(ids)

  const walk = (parent: BookmarkFolder): void => {
    const kept: BookmarkItem[] = []

    for (const item of parent.children) {
      if (wanted.has(item.id)) {
        result.removed += 1
        if (item.type === 'folder') result.removedFolders += 1
        else result.removedBookmarks += 1
        continue
      }

      if (item.type === 'folder') walk(item)
      kept.push(item)
    }

    parent.children = kept
  }

  walk(folder)
  return result
}

/** 同一个文件夹下是否已有同名子文件夹 */
export function hasSiblingFolder(
  parent: BookmarkFolder,
  title: string,
  excludeId?: string
): boolean {
  const wanted = title.trim()
  if (!wanted) return false

  return parent.children.some(
    (item) => item.type === 'folder' && item.id !== excludeId && item.title === wanted
  )
}

/**
 * 把导入内容合并进目标文件夹：
 * 同名的子文件夹递归合并，其余书签和文件夹按导入顺序追加。
 */
export function mergeFolderChildren(target: BookmarkFolder, incoming: BookmarkItem[]): void {
  for (const item of incoming) {
    if (item.type === 'bookmark') {
      target.children.push(item)
      continue
    }

    const existing = target.children.find(
      (child): child is BookmarkFolder => child.type === 'folder' && child.title === item.title
    )

    if (existing) mergeFolderChildren(existing, item.children)
    else insertItemGrouped(target, item)
  }

  normalizeFolderOrder(target)
}

/**
 * 把多个书签文件解析出的根合并成一个：
 * 按文件顺序合并，跨文件的同名文件夹同样递归合并。
 */
export function mergeImportRoots(roots: BookmarkFolder[]): BookmarkFolder {
  const combined = createRootFolder()

  for (const root of roots) {
    mergeFolderChildren(combined, root.children)
  }

  normalizeFolderOrder(combined)
  return combined
}

/**
 * 合并同一父级下已经存在的同名文件夹（清理旧版本导入留下的重复结构）。
 * 保留第一个文件夹的 id、位置和日期，后来者的内容按顺序并入。
 */
export function mergeDuplicateSiblingFolders(folder: BookmarkFolder): boolean {
  const children: BookmarkItem[] = []
  let changed = false

  for (const item of folder.children) {
    if (item.type === 'bookmark') {
      children.push(item)
      continue
    }

    const existing = children.find(
      (child): child is BookmarkFolder => child.type === 'folder' && child.title === item.title
    )

    if (existing) {
      mergeFolderChildren(existing, item.children)
      changed = true
    } else {
      children.push(item)
    }
  }

  if (changed) folder.children = children

  for (const item of folder.children) {
    if (item.type === 'folder' && mergeDuplicateSiblingFolders(item)) changed = true
  }

  return changed
}

/**
 * 批量移动文件夹和书签到目标文件夹。
 * 选中的文件夹不能移进自身或自己的子文件夹；目标位置已有同名文件夹时按导入规则递归合并。
 * 返回实际移动的条目数量。
 */
export interface BatchMoveResult {
  moved: number
  movedBookmarks: number
  movedFolders: number
}

export function moveItemsToFolder(
  folder: BookmarkFolder,
  ids: string[],
  targetFolderId: string
): BatchMoveResult {
  const result: BatchMoveResult = { moved: 0, movedBookmarks: 0, movedFolders: 0 }
  if (ids.length === 0) return result

  const target = findFolder(folder, targetFolderId)
  if (!target) return result

  const wanted = new Set(ids)
  const selected: BookmarkItem[] = []

  const collect = (parent: BookmarkFolder): void => {
    for (const item of parent.children) {
      if (wanted.has(item.id)) {
        selected.push(item)
        continue
      }
      if (item.type === 'folder') collect(item)
    }
  }

  collect(folder)

  for (const item of selected) {
    const parent = findItemParent(folder, item.id)?.folder
    if (!parent) continue

    if (item.type === 'folder' && (item.id === target.id || folderHasDescendant(item, target.id))) {
      continue
    }

    const index = parent.children.indexOf(item)
    if (index !== -1) parent.children.splice(index, 1)

    if (item.type === 'folder') {
      mergeFolderChildren(target, [item])
      result.movedFolders += 1
    } else {
      target.children.push(item)
      result.movedBookmarks += 1
    }
    result.moved += 1
  }

  return result
}

export function hasBookmark(
  folder: BookmarkFolder,
  url: string,
  title: string,
  excludeId?: string
): boolean {
  for (const item of folder.children) {
    if (item.type === 'bookmark') {
      if (item.id !== excludeId && item.url === url && item.title === title) return true
    } else if (hasBookmark(item, url, title, excludeId)) {
      return true
    }
  }

  return false
}

function readDate(value: unknown): number | undefined {
  return typeof value === 'number' && Number.isFinite(value) ? value : undefined
}

function readOrders(value: unknown): BookmarkOrder | undefined {
  if (!value || typeof value !== 'object') return undefined
  const record = value as Record<string, unknown>
  const orders: BookmarkOrder = {}

  for (const mode of BOOKMARK_SORT_MODES) {
    const list = record[mode]
    if (!Array.isArray(list)) continue
    const ids = list.filter((id): id is string => typeof id === 'string')
    if (ids.length > 0) orders[mode] = ids
  }

  return Object.keys(orders).length > 0 ? orders : undefined
}

function normalizeItem(value: unknown): BookmarkItem | null {
  if (!value || typeof value !== 'object') return null
  const record = value as Record<string, unknown>

  if (record.type === 'bookmark') {
    if (typeof record.title !== 'string' || typeof record.url !== 'string') return null
    return {
      type: 'bookmark',
      id: typeof record.id === 'string' ? record.id : createId(),
      title: record.title,
      url: record.url,
      addDate: readDate(record.addDate),
      lastModified: readDate(record.lastModified)
    }
  }

  if (record.type === 'folder') {
    if (typeof record.title !== 'string' || !Array.isArray(record.children)) return null
    const children: BookmarkItem[] = []

    for (const child of record.children) {
      const normalized = normalizeItem(child)
      if (!normalized) return null
      children.push(normalized)
    }

    return {
      type: 'folder',
      id: typeof record.id === 'string' ? record.id : createId(),
      title: record.title,
      addDate: readDate(record.addDate),
      lastModified: readDate(record.lastModified),
      personalToolbar: record.personalToolbar === true,
      orders: readOrders(record.orders),
      children
    }
  }

  return null
}

export function parseStoredBookmarks(raw: string): BookmarkFolder | null {
  try {
    const data = JSON.parse(raw) as { version?: unknown; root?: unknown }
    if (!data || data.version !== 1) return null
    const root = normalizeItem(data.root)
    if (!root || root.type !== 'folder') return null
    return { ...root, id: 'root', title: '全部书签' }
  } catch {
    return null
  }
}
