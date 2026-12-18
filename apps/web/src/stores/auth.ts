import { defineStore } from 'pinia'
import { computed, ref, watch } from 'vue'
import { HttpResolverApi, type AuthUser } from '@chengyu/media-core'
import { useResolverStore } from './resolver'

const SESSION_HINT_KEY = 'toolbox:auth-hint'

function readSessionHint(): boolean {
  try {
    return localStorage.getItem(SESSION_HINT_KEY) === '1'
  } catch {
    return false
  }
}

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : '操作失败，请稍后重试'
}

/** Web 端账号：Cookie 会话，经同源代理访问解析服务。 */
export const useAuthStore = defineStore('auth', () => {
  const resolver = useResolverStore()
  const user = ref<AuthUser | null>(null)
  const authEnabled = ref<boolean | null>(null)
  const busy = ref(false)
  const error = ref('')
  const ready = ref(false)
  /** 只表示本机记得登录过；真正的会话仍由 HttpOnly Cookie 决定。 */
  const sessionHint = ref(readSessionHint())

  const signedIn = computed(() => Boolean(user.value))

  /**
   * 账号和同步必须和页面同源：线上是 Pages Worker 代理到解析服务，
   * Cookie 才是第一方，刷新后才能继续带上会话。
   * 媒体解析仍使用用户配置的 resolver.baseUrl。
   * 本机 http 开发 / 冒烟允许指向独立服务，方便用 mock。
   */
  function accountBaseUrl(): string {
    if (typeof window === 'undefined') return resolver.baseUrl
    if (window.location.protocol !== 'https:') return resolver.baseUrl
    return window.location.origin
  }

  const api = () => new HttpResolverApi({ baseUrl: accountBaseUrl() })

  function clearError() {
    error.value = ''
  }

  function setSessionHint(value: boolean) {
    sessionHint.value = value
    try {
      if (value) localStorage.setItem(SESSION_HINT_KEY, '1')
      else localStorage.removeItem(SESSION_HINT_KEY)
    } catch {
      /* 隐私模式下只保留本次会话 */
    }
  }

  async function init() {
    if (ready.value) return
    try {
      const config = await api().config()
      authEnabled.value = Boolean(config.authEnabled)
    } catch {
      authEnabled.value = null
    }
    if (authEnabled.value && sessionHint.value) {
      try {
        user.value = await api().me()
      } catch {
        user.value = null
        setSessionHint(false)
      }
    }
    ready.value = true
  }

  /** 重新向服务端确认会话，避免页面停留期间 Cookie 失效或冷启动导致的状态滞后。 */
  async function refresh(): Promise<boolean> {
    if (!ready.value) await init()
    if (authEnabled.value === false || !sessionHint.value) return false
    try {
      user.value = await api().me()
      authEnabled.value = true
      return true
    } catch {
      user.value = null
      setSessionHint(false)
      return false
    }
  }

  async function login(email: string, password: string): Promise<boolean> {
    busy.value = true
    error.value = ''
    try {
      const session = await api().login({ email, password })
      user.value = session.user
      setSessionHint(true)
      return true
    } catch (cause) {
      error.value = messageOf(cause)
      return false
    } finally {
      busy.value = false
    }
  }

  async function register(email: string, password: string, inviteCode: string): Promise<boolean> {
    busy.value = true
    error.value = ''
    try {
      const session = await api().register({ email, password, inviteCode })
      user.value = session.user
      setSessionHint(true)
      return true
    } catch (cause) {
      error.value = messageOf(cause)
      return false
    } finally {
      busy.value = false
    }
  }

  async function logout() {
    busy.value = true
    try {
      await api().logout()
    } catch {
      /* 会话已失效时也清掉本地状态 */
    } finally {
      user.value = null
      setSessionHint(false)
      busy.value = false
    }
  }

  // 只有账号实际使用的地址发生变化时才重新探测；线上始终是同源，不会被媒体设置影响
  watch(accountBaseUrl, (next, previous) => {
    if (next === previous) return
    ready.value = false
    user.value = null
    authEnabled.value = null
    void init()
  })

  return {
    user,
    authEnabled,
    busy,
    error,
    ready,
    signedIn,
    init,
    refresh,
    login,
    register,
    logout,
    clearError,
    client: api
  }
})
