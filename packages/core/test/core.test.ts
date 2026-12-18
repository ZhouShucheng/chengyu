import assert from 'node:assert/strict'
import { test } from 'node:test'
import { createBookmark, createRootFolder, parseStoredBookmarks } from '../src/bookmarks.ts'
import { formatJson, parseJson } from '../src/json.ts'
import { collectTrashEntries, parseStoredTrash, restoreTrashEntry } from '../src/trash.ts'

test('书签文档可以序列化并解析回原结构', () => {
  const root = createRootFolder()
  root.children.push(createBookmark('示例', 'https://example.com', { addDate: 1 }))
  const parsed = parseStoredBookmarks(JSON.stringify({ version: 1, root }))
  assert.ok(parsed)
  assert.equal(parsed?.children[0]?.title, '示例')
})

test('JSON 校验和格式化共用一套错误位置', () => {
  const bad = parseJson('{"a": }')
  assert.equal(bad.ok, false)
  const good = formatJson('{"b":2,"a":1}', 2, true)
  assert.equal(good.ok, true)
  assert.match(good.ok ? good.text : '', /"a": 1/)
})

test('回收站快照可恢复', () => {
  const root = createRootFolder()
  const item = createBookmark('保留', 'https://keep.example.com', { addDate: 2 })
  root.children.push(item)
  const entries = collectTrashEntries(root, [item.id], 30, 1_000)
  assert.equal(entries.length, 1)
  const parsed = parseStoredTrash(JSON.stringify({ version: 1, retentionDays: 30, entries }))
  assert.ok(parsed)
  const target = createRootFolder()
  const result = restoreTrashEntry(target, parsed!.entries[0]!)
  assert.equal(result.restored, true)
  assert.equal(target.children[0]?.title, '保留')
})
