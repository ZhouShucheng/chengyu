import { AppError } from '../src/errors.ts'
import type { MediaHost } from '../src/host.ts'

type JsonRecord = Record<string, unknown>

function asRecord(value: unknown): JsonRecord | null {
  return value && typeof value === 'object' && !Array.isArray(value) ? (value as JsonRecord) : null
}

function statusHeaders(host: MediaHost) {
  return {
    'user-agent': host.userAgent,
    accept: 'application/json, text/plain, */*',
    referer: 'https://m.weibo.cn/',
    'x-requested-with': 'XMLHttpRequest'
  }
}

/** 微博正文 / 图文接口：固定样本与真实链接都走 m.weibo.cn 的公开 JSON。 */
export async function fetchWeiboStatus(
  id: string,
  signal: AbortSignal,
  host: MediaHost
): Promise<JsonRecord> {
  const url = `https://m.weibo.cn/statuses/show?id=${encodeURIComponent(id)}`
  let response
  try {
    response = await host.request(url, {
      method: 'GET',
      headers: statusHeaders(host),
      signal
    })
  } catch (error) {
    if (signal.aborted) throw error
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  if (!response.ok) {
    await response.discard()
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  let payload: unknown
  try {
    payload = await response.json()
  } catch {
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  const root = asRecord(payload)
  const data = asRecord(root?.data)
  if (root?.ok !== 1 || !data) {
    throw new AppError('RESOLVE_FAILED', '作品不存在、已删除，或暂时无法解析', 422)
  }
  return data
}

/** 微博视频专页组件接口：POST 表单 data=Component_Play_Playinfo。 */
export async function fetchWeiboVideoInfo(
  oid: string,
  signal: AbortSignal,
  host: MediaHost
): Promise<JsonRecord> {
  const page = `/show/${oid}`
  const body = new URLSearchParams()
  body.set('data', JSON.stringify({ Component_Play_Playinfo: { oid } }))
  const url = `https://h5.video.weibo.com/api/component?page=${encodeURIComponent(page)}`

  let response
  try {
    response = await host.request(url, {
      method: 'POST',
      headers: {
        'user-agent': host.userAgent,
        accept: 'application/json, text/plain, */*',
        'content-type': 'application/x-www-form-urlencoded',
        origin: 'https://h5.video.weibo.com',
        referer: `https://h5.video.weibo.com/show/${oid}`,
        'PAGE-REFERER': page
      },
      body: body.toString(),
      signal
    })
  } catch (error) {
    if (signal.aborted) throw error
    throw new AppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422)
  }
  if (!response.ok) {
    await response.discard()
    throw new AppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422)
  }
  let payload: unknown
  try {
    payload = await response.json()
  } catch {
    throw new AppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422)
  }
  const root = asRecord(payload)
  const code = root?.code
  const info = asRecord(asRecord(root?.data)?.Component_Play_Playinfo)
  if ((code !== '100000' && code !== 100000) || !info) {
    throw new AppError('RESOLVE_FAILED', '视频不存在、已删除，或暂时无法解析', 422)
  }
  return info
}
