import type { MediaHost } from '../src/host.ts'
import type { PlatformParser, ResolveOptions } from '../src/platform.ts'
import { resolveBilibili } from './resolve.ts'
import { matchBilibiliInput } from './url.ts'

export const bilibiliParser: PlatformParser = {
  id: 'bilibili',
  hosts: ['b23.tv', 'bili2233.cn', 'bilibili.com'],
  match(input) {
    return matchBilibiliInput(input)
  },
  async resolve(input, signal, options: ResolveOptions | undefined, host: MediaHost) {
    const settings = options ?? {}
    const timeoutMs = settings.direct ? host.directTimeoutMs : host.resolveTimeoutMs
    const timeout = AbortSignal.any([signal, AbortSignal.timeout(timeoutMs)])
    return resolveBilibili(input, timeout, settings, host)
  }
}
