<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { RouterLink } from 'vue-router'
import {
  AlertCircle,
  ArrowLeft,
  ClipboardPaste,
  Info,
  Loader2,
  RefreshCw,
  Settings2,
  Sparkles,
  Wifi,
  WifiOff,
  X
} from 'lucide-vue-next'
import { HttpResolverApi, ResolverError } from '@chengyu/media-core'
import DirectMediaPanel from '../components/DirectMediaPanel.vue'
import { useResolverStore } from '../stores/resolver'
import {
  normalizeError,
  type DirectResult,
  type ErrorAction,
  type ErrorNotice
} from '../utils/media'
import { FALLBACK_BASE_URL, isLocalServiceUrl } from '../utils/resolver-config'

const resolver = useResolverStore()
const api = computed(
  () => new HttpResolverApi({ baseUrl: resolver.baseUrl, token: resolver.token })
)
/** 只有指向本机时才提示启动命令；云端服务离线时提示没有意义。 */
const showStartCommand = computed(() => isLocalServiceUrl(resolver.baseUrl))

const input = ref('')
const directResult = ref<DirectResult | null>(null)
const directBusy = ref(false)
const appDownloadUrl = ref('')
const error = ref<ErrorNotice | null>(null)
const health = ref<'unknown' | 'checking' | 'online' | 'offline' | 'unauthorized'>('unknown')
const healthVersion = ref('')
const settingsDialog = ref<HTMLDialogElement | null>(null)
const platformDialog = ref<HTMLDialogElement | null>(null)
const inputRef = ref<HTMLTextAreaElement | null>(null)
const draftBaseUrl = ref(resolver.baseUrl)
const draftToken = ref(resolver.token)
const draftMaxHeight = ref(resolver.maxHeight)
const settingsError = ref('')
const toast = ref('')
const pasteNotice = ref('')
let toastTimer: number | undefined
let pasteTimer: number | undefined

const START_COMMAND = 'cd /root/projects/chengyu && pnpm start:api'

const QUALITY_OPTIONS = [
  { value: 0, label: '最高（平台最高档）' },
  { value: 2160, label: '4K 上限（≤2160）' },
  { value: 1080, label: '1080p 上限（≤1080）' },
  { value: 720, label: '720p 上限（≤720）' }
] as const

const healthTone = computed(() => {
  if (health.value === 'online') return 'is-online'
  if (health.value === 'offline' || health.value === 'unauthorized') return 'is-offline'
  return ''
})

const errorActionLabel = computed(() => {
  switch (error.value?.action) {
    case 'open-settings':
      return '去设置'
    case 'retry':
      return '重新解析'
    default:
      return ''
  }
})

function toErrorNotice(cause: unknown, fallback = '解析失败，请稍后重试'): ErrorNotice {
  if (cause instanceof ResolverError) {
    return normalizeError({
      code: cause.code,
      message: cause.message,
      action: cause.action as ErrorAction | undefined,
      retryable: cause.retryable,
      hint: cause.hint
    })
  }
  return normalizeError(null, fallback)
}

async function checkHealth() {
  health.value = 'checking'
  try {
    const data = await api.value.health()
    healthVersion.value = data.version ?? ''
    if (!data.ok) {
      health.value = 'offline'
      return
    }
  } catch {
    health.value = 'offline'
    healthVersion.value = ''
    return
  }

  // /health 是公开接口，只能说明服务可达；用需要鉴权的 /api/config 判断 Token。
  try {
    const config = await api.value.config()
    appDownloadUrl.value = config.appDownloadUrl ?? ''
    health.value = 'online'
  } catch (cause) {
    if (cause instanceof ResolverError && cause.code === 'UNAUTHORIZED') {
      health.value = 'unauthorized'
      return
    }
    health.value = 'online'
  }
}

function showToast(text: string) {
  if (toastTimer !== undefined) window.clearTimeout(toastTimer)
  toast.value = text
  toastTimer = window.setTimeout(() => {
    toast.value = ''
    toastTimer = undefined
  }, 2200)
}

function showPasteNotice(text: string) {
  if (pasteTimer !== undefined) window.clearTimeout(pasteTimer)
  pasteNotice.value = text
  pasteTimer = window.setTimeout(() => {
    pasteNotice.value = ''
    pasteTimer = undefined
  }, 4000)
}

function openSettings() {
  draftBaseUrl.value = resolver.baseUrl
  draftToken.value = resolver.token
  draftMaxHeight.value = resolver.maxHeight
  settingsError.value = ''
  settingsDialog.value?.showModal()
}

function closeSettings() {
  settingsDialog.value?.close()
}

function saveSettings() {
  if (!draftToken.value.trim()) {
    settingsError.value = '请填写 Token'
    return
  }
  resolver.save({
    baseUrl: draftBaseUrl.value,
    token: draftToken.value,
    maxHeight: draftMaxHeight.value
  })
  closeSettings()
  showToast('设置已保存')
  void checkHealth()
}

function openPlatformDialog() {
  platformDialog.value?.showModal()
}

function closePlatformDialog() {
  platformDialog.value?.close()
}

async function pasteInput() {
  const clipboard = navigator.clipboard
  if (!clipboard || typeof clipboard.readText !== 'function') {
    showPasteNotice('当前浏览器不允许读取剪贴板，请长按输入框粘贴')
    return
  }
  try {
    const text = await clipboard.readText()
    if (!text.trim()) {
      showPasteNotice('剪贴板里没有文字')
      return
    }
    input.value = text.trim()
    error.value = null
    pasteNotice.value = ''
  } catch {
    showPasteNotice('读取剪贴板失败，请长按输入框粘贴')
  }
}

function askReset() {
  if (directBusy.value) return
  directResult.value = null
  error.value = null
}

function handleErrorAction() {
  if (error.value?.action === 'open-settings') {
    openSettings()
    return
  }
  if (error.value?.action === 'retry') {
    void resolve()
  }
}

async function resolve() {
  const text = input.value.trim()
  if (!text || directBusy.value) return
  if (!resolver.configured) {
    openSettings()
    return
  }

  directResult.value = null
  error.value = null
  health.value = 'online'
  directBusy.value = true

  try {
    directResult.value = await api.value.direct({
      text,
      ...(resolver.maxHeight ? { maxHeight: resolver.maxHeight } : {})
    })
  } catch (cause) {
    error.value = toErrorNotice(cause)
    if (cause instanceof ResolverError && cause.code === 'UNAUTHORIZED') openSettings()
    if (error.value.code === 'NETWORK') health.value = 'offline'
  } finally {
    directBusy.value = false
  }
}

onMounted(() => {
  void checkHealth()
})
</script>

<template>
  <section class="tool">
    <div class="tool-head">
      <div class="tool-title">
        <RouterLink class="back-link" to="/">
          <ArrowLeft :size="14" aria-hidden="true" />
          全部工具
        </RouterLink>
        <div class="tool-heading">
          <h1>视频直链</h1>
          <div class="tool-heading-actions">
            <button
              class="media-help-btn"
              type="button"
              aria-haspopup="dialog"
              aria-label="查看支持的平台"
              @click="openPlatformDialog"
            >
              ?
            </button>
          </div>
        </div>
        <p>粘贴抖音、快手或 B 站分享文案，解析平台直链，由浏览器直接下载。</p>
      </div>
    </div>

    <div class="media-service" :class="healthTone">
      <component
        :is="health === 'online' ? Wifi : health === 'offline' ? WifiOff : Loader2"
        :size="15"
        :class="{ spin: health === 'checking' }"
        aria-hidden="true"
      />
      <span v-if="health === 'online'"
        >解析服务已连接{{ healthVersion ? ` · v${healthVersion}` : '' }}</span
      >
      <span v-else-if="health === 'checking'">正在检查解析服务…</span>
      <span v-else-if="health === 'unauthorized'">Token 不正确或未填写</span>
      <span v-else-if="health === 'offline'">解析服务未启动</span>
      <span v-else>解析服务状态未知</span>
      <div class="media-service-actions">
        <button class="btn btn-sm" type="button" @click="openSettings">
          <Settings2 :size="15" aria-hidden="true" />
          设置
        </button>
        <button class="btn btn-sm" type="button" @click="checkHealth">
          <RefreshCw :size="15" aria-hidden="true" :class="{ spin: health === 'checking' }" />
          检查
        </button>
      </div>
    </div>

    <p v-if="health === 'offline' && showStartCommand" class="media-command">
      在终端运行：<code>{{ START_COMMAND }}</code>
    </p>

    <p class="media-mode-hint">
      当前为直链下载模式：浏览器直接连接平台 CDN，解析服务只给地址，不代理文件。
    </p>
    <div class="media-app-cta" role="status">
      <span>需要 1080P 合流、实况动图或抽音频？</span>
      <a v-if="appDownloadUrl" :href="appDownloadUrl" target="_blank" rel="noopener noreferrer">
        下载安卓完整版
      </a>
      <span v-else>完整版 App 即将提供</span>
    </div>

    <dialog ref="settingsDialog" class="media-dialog" aria-labelledby="resolver-form-title">
      <form class="media-dialog-form" @submit.prevent="saveSettings">
        <div class="dialog-head">
          <h2 id="resolver-form-title">
            <Settings2 :size="16" aria-hidden="true" />
            解析服务
          </h2>
          <button class="dialog-close" type="button" aria-label="关闭设置" @click="closeSettings">
            <X :size="18" aria-hidden="true" />
          </button>
        </div>

        <div class="dialog-body">
          <div class="media-form">
            <label class="media-field" for="resolver-base">
              <span>服务地址</span>
              <input
                id="resolver-base"
                v-model="draftBaseUrl"
                name="baseUrl"
                type="text"
                inputmode="url"
                autocomplete="off"
                autocapitalize="off"
                spellcheck="false"
                required
                :placeholder="FALLBACK_BASE_URL"
              />
            </label>
            <label class="media-field" for="resolver-token">
              <span>访问 Token</span>
              <input
                id="resolver-token"
                v-model="draftToken"
                name="token"
                type="text"
                autocomplete="off"
                autocapitalize="off"
                spellcheck="false"
                required
                placeholder="云端填 RESOLVER_TOKEN，本机填 token.txt"
              />
            </label>
            <label class="media-field" for="quality-max">
              <span>画质上限</span>
              <select
                id="quality-max"
                v-model.number="draftMaxHeight"
                name="maxHeight"
                aria-label="画质上限"
              >
                <option v-for="option in QUALITY_OPTIONS" :key="option.value" :value="option.value">
                  {{ option.label }}
                </option>
              </select>
            </label>
          </div>

          <p class="media-hint">
            Token 由解析服务提供：本机看 <code>apps/services/data/token.txt</code> ，云端看
            <code>RESOLVER_TOKEN</code>；只填值本身，不要带 <code>Bearer</code> 前缀或变量名。Token
            只保存在本机浏览器，不会上传，画质改后需要重新解析。
          </p>

          <p v-if="settingsError" class="media-form-error" role="alert">{{ settingsError }}</p>
        </div>

        <div class="dialog-foot">
          <button class="btn" type="button" @click="closeSettings">取消</button>
          <button class="btn btn-primary" type="submit">保存设置</button>
        </div>
      </form>
    </dialog>

    <dialog
      ref="platformDialog"
      class="media-dialog media-platforms-dialog"
      aria-labelledby="platforms-title"
    >
      <div class="dialog-head">
        <h2 id="platforms-title">
          <Info :size="16" aria-hidden="true" />
          支持的平台
        </h2>
        <button
          class="dialog-close"
          type="button"
          aria-label="关闭支持平台说明"
          @click="closePlatformDialog"
        >
          <X :size="18" aria-hidden="true" />
        </button>
      </div>
      <div class="dialog-body">
        <ul class="media-platforms">
          <li><strong>抖音</strong>：视频、图文、实况静态图；直链由服务端跟到最终 CDN。</li>
          <li><strong>快手</strong>：视频、图集；CDN 地址可直接下载。</li>
          <li><strong>B 站</strong>：视频、分 P、图文动态；匿名直链最高 720p。</li>
        </ul>
        <p class="media-platform-note">
          Web 只提供直链。1080P 合流、实况动图、抽音频和封面原图需要完整版 App。
        </p>
      </div>
      <div class="dialog-foot">
        <button class="btn btn-primary" type="button" @click="closePlatformDialog">知道了</button>
      </div>
    </dialog>

    <form class="media-form" @submit.prevent="resolve">
      <div class="panel">
        <div class="panel-head">
          <span class="panel-title">分享文案</span>
          <button class="btn btn-sm" type="button" @click="pasteInput">
            <ClipboardPaste :size="15" aria-hidden="true" />
            粘贴
          </button>
        </div>
        <textarea
          ref="inputRef"
          v-model="input"
          class="code-area"
          name="shareText"
          rows="4"
          spellcheck="false"
          autocapitalize="off"
          autocomplete="off"
          autocorrect="off"
          aria-label="分享文案"
          placeholder="粘贴抖音、快手或 B 站分享文案或链接"
        ></textarea>

        <p v-if="pasteNotice" class="media-hint media-paste-notice" role="status">
          {{ pasteNotice }}
        </p>

        <div class="panel-foot">
          <span>{{ input.length }} 字符</span>
          <span class="hint">自动识别短链、长链和图文</span>
        </div>
      </div>

      <div class="media-actions">
        <button class="btn btn-primary" type="submit" :disabled="directBusy || !input.trim()">
          <component
            :is="directBusy ? Loader2 : Sparkles"
            :size="17"
            :class="{ spin: directBusy }"
          />
          {{ directBusy ? '解析中…' : '获取直链' }}
        </button>
        <button v-if="directResult" class="btn btn-ghost" type="button" @click="askReset">
          <X :size="16" aria-hidden="true" />
          清空结果
        </button>
      </div>
    </form>

    <div v-if="directBusy" class="media-progress-wrap">
      <div class="media-progress-head">
        <p role="status" aria-live="polite">正在解析分享页…</p>
      </div>
      <progress class="media-progress" aria-label="解析进度"></progress>
    </div>

    <div v-if="error" class="media-error" role="alert">
      <AlertCircle :size="16" aria-hidden="true" />
      <div class="media-error-body">
        <p class="media-error-message">{{ error.message }}</p>
        <p v-if="error.hint" class="media-error-hint">{{ error.hint }}</p>
        <code
          v-if="error.action === 'start-service' && showStartCommand"
          class="media-error-command"
        >
          {{ START_COMMAND }}
        </code>
        <div v-if="errorActionLabel" class="media-error-actions">
          <button class="btn btn-sm" type="button" @click="handleErrorAction">
            {{ errorActionLabel }}
          </button>
        </div>
      </div>
    </div>

    <DirectMediaPanel v-if="directResult" :result="directResult" @reparse="resolve" />

    <p class="media-privacy">
      直链模式下，链接会发送到解析服务获取平台地址；文件由浏览器直接从平台 CDN
      下载，不经过解析服务。书签和 JSON 数据仍然只在浏览器里处理。
    </p>

    <div v-if="toast" class="media-toast" role="status" aria-live="polite">{{ toast }}</div>
  </section>
</template>
