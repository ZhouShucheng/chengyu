import type { MediaHost } from '../src/host.ts'
import type { PlatformParser, ResolveOptions } from '../src/platform.ts'
import { resolveBaidu } from './resolve.ts'
import { BAIDU_HOSTS, extractUrl } from './url.ts'

export const baiduParser: PlatformParser = {
  id: 'baidu',
  hosts: [...BAIDU_HOSTS],
  match(input) {
    return extractUrl(input) !== null
  },
  async resolve(input, signal, options: ResolveOptions | undefined, host: MediaHost) {
    const settings = options ?? {}
    const timeoutMs = settings.direct ? host.directTimeoutMs : host.resolveTimeoutMs
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)])
    return resolveBaidu(input, timeout, settings, host)
  }
}
