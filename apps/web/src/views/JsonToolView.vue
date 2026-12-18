<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import {
  AlertCircle,
  ArrowLeft,
  Check,
  CheckCircle2,
  Copy,
  Download,
  FileJson,
  FolderOpen,
  Minimize2,
  Sparkles,
  Trash2,
  Wand2,
  X
} from 'lucide-vue-next'
import {
  byteLength,
  describeJson,
  formatBytes,
  formatJson,
  minifyJson,
  parseJson,
  type JsonFailure
} from '../utils/json'
import { copyText } from '../utils/clipboard'

interface Status {
  kind: 'idle' | 'success' | 'error'
  title?: string
  detail?: string
}

type Action = 'format' | 'minify' | 'validate'

const DRAFT_KEY = 'json-toolbox:draft'
const OPTIONS_KEY = 'json-toolbox:json-options'
const MAX_DRAFT = 512 * 1024

const SAMPLE = `{
  "name": "成屿",
  "version": "0.1.0",
  "private": true,
  "features": ["格式化", "压缩", "校验"],
  "author": { "name": "我", "email": "me@example.com" }
}`

const savedOptions = readOptions()

const input = ref(readDraft())
const output = ref('')
const formattedFrom = ref('')
const indent = ref(savedOptions.indent)
const sortKeys = ref(savedOptions.sortKeys)
const status = ref<Status>({ kind: 'idle' })
const activeAction = ref<Action | null>(null)
const copied = ref(false)
const dragging = ref(false)
const fileInput = ref<HTMLInputElement | null>(null)

let copyTimer: number | undefined
let draftTimer: number | undefined
let statusTimer: number | undefined

const inputBytes = computed(() => byteLength(input.value))
const outputBytes = computed(() => byteLength(output.value))
const canCopy = computed(() => output.value.length > 0)
const hasOutput = computed(() => output.value.length > 0)

watch(input, (value) => {
  if (output.value && value !== formattedFrom.value) {
    output.value = ''
    activeAction.value = null
    dismissStatus()
  }

  window.clearTimeout(draftTimer)
  draftTimer = window.setTimeout(() => {
    try {
      if (!value) {
        localStorage.removeItem(DRAFT_KEY)
        return
      }
      if (value.length > MAX_DRAFT) {
        localStorage.removeItem(DRAFT_KEY)
        return
      }
      localStorage.setItem(DRAFT_KEY, value)
    } catch {
      /* 存储已满或不可用时忽略 */
    }
  }, 400)
})

watch([indent, sortKeys], () => {
  if (output.value) {
    output.value = ''
    activeAction.value = null
    dismissStatus()
  }

  try {
    localStorage.setItem(
      OPTIONS_KEY,
      JSON.stringify({ indent: indent.value, sortKeys: sortKeys.value })
    )
  } catch {
    /* 忽略写入失败 */
  }
})

onBeforeUnmount(() => {
  window.clearTimeout(copyTimer)
  window.clearTimeout(draftTimer)
  window.clearTimeout(statusTimer)
})

function readDraft(): string {
  try {
    return localStorage.getItem(DRAFT_KEY) ?? ''
  } catch {
    return ''
  }
}

function readOptions(): { indent: number; sortKeys: boolean } {
  try {
    const raw = localStorage.getItem(OPTIONS_KEY)
    if (!raw) return { indent: 2, sortKeys: false }

    const parsed = JSON.parse(raw) as { indent?: unknown; sortKeys?: unknown }
    return {
      indent: parsed.indent === 4 ? 4 : 2,
      sortKeys: parsed.sortKeys === true
    }
  } catch {
    return { indent: 2, sortKeys: false }
  }
}

function clearStatusTimer() {
  if (statusTimer !== undefined) {
    window.clearTimeout(statusTimer)
    statusTimer = undefined
  }
}

function dismissStatus() {
  clearStatusTimer()
  status.value = { kind: 'idle' }
}

function setSuccess(title: string, detail: string) {
  clearStatusTimer()
  status.value = { kind: 'success', title, detail }
  statusTimer = window.setTimeout(() => {
    statusTimer = undefined
    if (status.value.kind === 'success') status.value = { kind: 'idle' }
  }, 5000)
}

function setFailure(failure: JsonFailure) {
  clearStatusTimer()
  const location: string[] = []
  if (failure.line !== undefined && failure.column !== undefined) {
    location.push(`第 ${failure.line} 行第 ${failure.column} 列`)
  }
  status.value = {
    kind: 'error',
    title: failure.message,
    detail: location.join(' · ') || undefined
  }
}

function handleFormat() {
  activeAction.value = 'format'
  const result = formatJson(input.value, indent.value, sortKeys.value)
  if (!result.ok) {
    setFailure(result)
    return
  }
  formattedFrom.value = input.value
  output.value = result.text
  setSuccess(
    '格式化完成',
    `${describeJson(result.value)} · ${formatBytes(byteLength(result.text))}`
  )
}

function handleMinify() {
  activeAction.value = 'minify'
  const result = minifyJson(input.value)
  if (!result.ok) {
    setFailure(result)
    return
  }
  formattedFrom.value = input.value
  output.value = result.text
  setSuccess('压缩完成', `${describeJson(result.value)} · ${formatBytes(byteLength(result.text))}`)
}

function handleValidate() {
  activeAction.value = 'validate'
  const result = parseJson(input.value)
  if (!result.ok) {
    setFailure(result)
    return
  }
  setSuccess('JSON 有效', describeJson(result.value))
}

function handleClear() {
  input.value = ''
  output.value = ''
  formattedFrom.value = ''
  activeAction.value = null
  dismissStatus()
  try {
    localStorage.removeItem(DRAFT_KEY)
  } catch {
    /* 忽略 */
  }
}

function handleSample() {
  input.value = SAMPLE
  handleFormat()
}

async function handleCopy() {
  if (!canCopy.value) return

  const ok = await copyText(output.value)
  if (!ok) {
    clearStatusTimer()
    status.value = {
      kind: 'error',
      title: '复制失败',
      detail: '当前环境不支持剪贴板，请手动选择文本复制'
    }
    return
  }

  copied.value = true
  window.clearTimeout(copyTimer)
  copyTimer = window.setTimeout(() => {
    copied.value = false
  }, 1600)
}

function handleDownload() {
  const text = output.value || input.value
  if (!text) return

  const blob = new Blob([text], { type: 'application/json;charset=utf-8' })
  const url = URL.createObjectURL(blob)
  const link = document.createElement('a')
  link.href = url
  link.download = output.value ? 'formatted.json' : 'data.json'
  document.body.appendChild(link)
  link.click()
  link.remove()
  window.setTimeout(() => URL.revokeObjectURL(url), 1000)
}

function openFilePicker() {
  fileInput.value?.click()
}

async function handleFile(file: File | undefined) {
  if (!file) return

  if (file.size > 8 * 1024 * 1024) {
    status.value = { kind: 'error', title: '文件过大', detail: '请选择小于 8 MB 的文件' }
    return
  }

  try {
    input.value = await file.text()
    output.value = ''
    formattedFrom.value = ''
    handleValidate()
  } catch {
    status.value = { kind: 'error', title: '读取失败', detail: '无法读取该文件' }
  }
}

function onFileChange(event: Event) {
  const target = event.target as HTMLInputElement
  void handleFile(target.files?.[0])
  target.value = ''
}

function onDrop(event: DragEvent) {
  dragging.value = false
  const file = event.dataTransfer?.files?.[0]
  if (file) void handleFile(file)
}

function onKeydown(event: KeyboardEvent) {
  if ((event.metaKey || event.ctrlKey) && event.key === 'Enter') {
    event.preventDefault()
    handleFormat()
  }
}
</script>

<template>
  <section class="tool">
    <div class="tool-head">
      <div class="tool-title">
        <RouterLink class="back-link" to="/">
          <ArrowLeft :size="14" aria-hidden="true" />
          全部工具
        </RouterLink>
        <h1>JSON 格式化</h1>
        <p>粘贴 JSON，一键格式化、压缩或校验。支持键排序与文件导入。</p>
      </div>

      <div class="tool-actions">
        <button
          class="btn"
          type="button"
          :class="{ 'btn-primary': activeAction === 'format' }"
          :aria-pressed="activeAction === 'format'"
          @click="handleFormat"
        >
          <Wand2 :size="17" />
          格式化
        </button>
        <button
          class="btn"
          type="button"
          :class="{ 'btn-primary': activeAction === 'minify' }"
          :aria-pressed="activeAction === 'minify'"
          @click="handleMinify"
        >
          <Minimize2 :size="17" />
          压缩
        </button>
        <button
          class="btn"
          type="button"
          :class="{ 'btn-primary': activeAction === 'validate' }"
          :aria-pressed="activeAction === 'validate'"
          @click="handleValidate"
        >
          <CheckCircle2 :size="17" />
          校验
        </button>
      </div>
    </div>

    <div class="options-bar">
      <div class="option-group">
        <span class="option-label">缩进</span>
        <div class="segmented" role="group" aria-label="缩进空格数">
          <button
            type="button"
            :class="{ active: indent === 2 }"
            :aria-pressed="indent === 2"
            @click="indent = 2"
          >
            2 空格
          </button>
          <button
            type="button"
            :class="{ active: indent === 4 }"
            :aria-pressed="indent === 4"
            @click="indent = 4"
          >
            4 空格
          </button>
        </div>
      </div>

      <label class="check">
        <input v-model="sortKeys" type="checkbox" />
        <span>按键名排序</span>
      </label>

      <div class="option-spacer" />

      <button class="btn btn-ghost" type="button" @click="handleSample">
        <Sparkles :size="16" />
        示例
      </button>
      <button class="btn btn-ghost" type="button" @click="openFilePicker">
        <FolderOpen :size="16" />
        导入
      </button>
      <button class="btn btn-ghost" type="button" @click="handleDownload">
        <Download :size="16" />
        下载
      </button>

      <input
        ref="fileInput"
        class="visually-hidden"
        type="file"
        accept=".json,application/json,text/plain"
        @change="onFileChange"
      />
    </div>

    <div class="editors">
      <div
        class="panel"
        :class="{ dragging }"
        @dragover.prevent="dragging = true"
        @dragleave.prevent="dragging = false"
        @drop.prevent="onDrop"
      >
        <div class="panel-head">
          <span class="panel-title">
            <FileJson :size="16" />
            输入
          </span>
          <div class="panel-tools">
            <button class="btn btn-ghost btn-sm" type="button" @click="handleClear">
              <Trash2 :size="15" />
              清空
            </button>
          </div>
        </div>

        <textarea
          v-model="input"
          class="code-area"
          spellcheck="false"
          autocapitalize="off"
          autocomplete="off"
          autocorrect="off"
          placeholder="在此粘贴 JSON，或将 .json 文件拖进来…"
          aria-label="JSON 输入"
          @keydown="onKeydown"
        />

        <div class="panel-foot">
          <span>{{ input.length }} 字符 · {{ formatBytes(inputBytes) }}</span>
          <span class="hint">Ctrl / ⌘ + Enter 格式化</span>
        </div>
      </div>

      <div class="panel">
        <div class="panel-head">
          <span class="panel-title">
            <FileJson :size="16" />
            输出
          </span>
          <div class="panel-tools">
            <button
              class="btn btn-ghost btn-sm"
              type="button"
              :disabled="!canCopy"
              @click="handleCopy"
            >
              <component :is="copied ? Check : Copy" :size="15" />
              {{ copied ? '已复制' : '复制' }}
            </button>
          </div>
        </div>

        <pre v-if="hasOutput" class="code-area output-area" aria-label="JSON 输出">{{
          output
        }}</pre>
        <div v-else class="code-area output-empty">
          <FileJson :size="28" />
          <span>格式化结果会显示在这里</span>
        </div>

        <div class="panel-foot">
          <span v-if="hasOutput">{{ output.length }} 字符 · {{ formatBytes(outputBytes) }}</span>
          <span v-else>等待处理</span>
        </div>
      </div>
    </div>

    <div class="status-layer">
      <div
        v-if="status.kind !== 'idle'"
        class="status-backdrop"
        aria-hidden="true"
        @click="dismissStatus"
      />

      <div class="status" :class="`status-${status.kind}`" role="status" aria-live="polite">
        <template v-if="status.kind === 'idle'">
          <span class="status-dot" />
          <span>就绪：所有处理都在本机完成</span>
        </template>

        <template v-else-if="status.kind === 'success'">
          <CheckCircle2 :size="18" class="status-icon" />
          <div class="status-text">
            <strong>{{ status.title }}</strong>
            <span>{{ status.detail }}</span>
          </div>
        </template>

        <template v-else>
          <AlertCircle :size="18" class="status-icon" />
          <div class="status-text">
            <strong>{{ status.title }}</strong>
            <span v-if="status.detail">{{ status.detail }}</span>
          </div>
        </template>

        <button
          v-if="status.kind !== 'idle'"
          class="status-close"
          type="button"
          aria-label="关闭提示"
          @click="dismissStatus"
        >
          <X :size="16" />
        </button>
      </div>
    </div>
  </section>
</template>
