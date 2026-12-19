import assert from 'node:assert/strict'
import { test } from 'node:test'
import {
  byteLength,
  dateTimeParts,
  DEFAULT_FILE_NAME_TEMPLATES,
  MAX_FILE_BASE_BYTES,
  renderCoverFileNameBase,
  renderFileNameBase,
  validateFileNameTemplates,
  validateTemplateString,
  type FileNameFields
} from '../src/filename.ts'

const fields: FileNameFields = {
  title: '测试标题',
  author: '作者甲',
  platform: '抖音',
  kind: '视频',
  index: 1,
  label: '1080p',
  resolution: '1080×1920',
  date: '20261204',
  time: '153000',
  pubdate: '20261120',
  pubtime: '090000'
}

test('UTF-8 字节计数与 Buffer 一致（WebView 不依赖 Buffer）', () => {
  for (const value of ['abc', '测试', '🎬🌈', 'a测🎬b', '']) {
    assert.equal(byteLength(value), Buffer.byteLength(value, 'utf8'))
  }
})

test('默认视频模板按字段组合文件名', () => {
  assert.equal(
    renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.video, fields),
    '抖音_作者甲_测试标题_20261120_1080×1920'
  )
})

test('图片与实况模板带序号', () => {
  assert.equal(
    renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.images, { ...fields, kind: '图文' }),
    '抖音_作者甲_测试标题_20261120_1080×1920_1'
  )
  assert.equal(
    renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.live, { ...fields, kind: '实况' }),
    '抖音_作者甲_测试标题_20261120_1080×1920_live1'
  )
})

test('去掉序号后得到图片 ZIP 的基础名', () => {
  assert.equal(
    renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.images, {
      ...fields,
      kind: '图文',
      index: undefined
    }),
    '抖音_作者甲_测试标题_20261120_1080×1920'
  )
})

test('空字段折叠多余分隔符', () => {
  assert.equal(
    renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.video, {
      ...fields,
      author: '',
      pubdate: '',
      resolution: ''
    }),
    '抖音_测试标题'
  )
})

test('超长标题优先截断标题，保留后面的分辨率和日期', () => {
  const base = renderFileNameBase(DEFAULT_FILE_NAME_TEMPLATES.video, {
    ...fields,
    title: '超长标题'.repeat(60)
  })
  assert.ok(Buffer.byteLength(base, 'utf8') <= MAX_FILE_BASE_BYTES)
  assert.ok(base.startsWith('抖音_作者甲_'))
  assert.ok(base.endsWith('_20261120_1080×1920'))
})

test('超长标题按最大字节数截断，保留扩展名与封面后缀预算', () => {
  const maxImageBase = MAX_FILE_BASE_BYTES - Buffer.byteLength('.jpg', 'utf8')
  const imageBase = renderFileNameBase(
    DEFAULT_FILE_NAME_TEMPLATES.images,
    { ...fields, kind: '图文', title: '超长标题'.repeat(60) },
    maxImageBase
  )
  assert.ok(Buffer.byteLength(imageBase, 'utf8') <= maxImageBase)
  assert.ok(imageBase.endsWith('_20261120_1080×1920_1'))

  const maxCoverBase = MAX_FILE_BASE_BYTES - 7 - Buffer.byteLength('.jpg', 'utf8')
  const coverBase = renderCoverFileNameBase(
    { ...fields, title: '超长标题'.repeat(60) },
    maxCoverBase
  )
  assert.ok(Buffer.byteLength(coverBase, 'utf8') <= maxCoverBase)
  assert.ok(coverBase.endsWith('_20261120'))
})

test('非法字符被替换，首尾分隔符被清理', () => {
  assert.equal(
    renderFileNameBase('{title}_{author}', {
      ...fields,
      title: 'a/b:c*d?',
      author: ' 作者甲 '
    }),
    'a b c d_作者甲'
  )
})

test('未知字段与空模板被拒绝', () => {
  assert.throws(() => validateTemplateString('{title}_{unknown}'), /不支持的字段/)
  assert.throws(() => validateTemplateString('   '), /不能为空/)
  assert.throws(() => validateTemplateString('{title'), /不支持的字段|没有闭合|字段/)
  assert.equal(validateTemplateString('{title}_{resolution}'), '{title}_{resolution}')
})

test('缺省模板使用默认值，非法值被拒绝', () => {
  assert.deepEqual(validateFileNameTemplates(undefined), DEFAULT_FILE_NAME_TEMPLATES)
  assert.deepEqual(validateFileNameTemplates({ video: '{title}' }), {
    ...DEFAULT_FILE_NAME_TEMPLATES,
    video: '{title}'
  })
  assert.throws(() => validateFileNameTemplates({ video: '{nope}' }), /不支持的字段/)
  assert.throws(() => validateFileNameTemplates('bad'), /格式/)
})

test('封面基础名使用固定后缀模板', () => {
  assert.equal(renderCoverFileNameBase(fields), '抖音_作者甲_测试标题_20261120')
})

test('日期时间按本地时间格式化', () => {
  const parts = dateTimeParts(new Date(2026, 11, 4, 15, 30, 0).getTime())
  assert.deepEqual(parts, { date: '20261204', time: '153000' })
})
