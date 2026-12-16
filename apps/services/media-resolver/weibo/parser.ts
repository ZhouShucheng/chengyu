import type { MediaHost } from '../src/host.ts'
import type { PlatformParser, ResolveOptions } from '../src/platform.ts'
import { resolveWeibo } from './resolve.ts'
import { WEIBO_HOSTS, extractUrl } from './url.ts'

export const weiboParser: PlatformParser = {
  id: 'weibo',
  hosts: [...WEIBO_HOSTS],
  match(input) {
    return extractUrl(input) !== null
  },
  async resolve(input, signal, options: ResolveOptions | undefined, host: MediaHost) {
    const settings = options ?? {}
    const timeoutMs = settings.direct ? host.directTimeoutMs : host.resolveTimeoutMs
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)])
    return resolveWeibo(input, timeout, settings, host)
  }
}
