interface Bucket {
  count: number
  resetAt: number
}

const buckets = new Map<string, Bucket>()
let lastPruneAt = 0

function pruneExpired(now: number) {
  if (now - lastPruneAt < 60_000 && buckets.size < 1024) return
  lastPruneAt = now
  for (const [key, bucket] of buckets) {
    if (bucket.resetAt <= now) buckets.delete(key)
  }
}

export interface RateLimitResult {
  allowed: boolean
  remaining: number
  retryAfterSeconds: number
}

/** 简单的每 IP 固定窗口限流，只用于云端部署的滥用防护。 */
export function rateLimit(
  key: string,
  limit: number,
  windowMs = 60_000,
  now = Date.now()
): RateLimitResult {
  if (limit <= 0) return { allowed: true, remaining: limit, retryAfterSeconds: 0 }
  pruneExpired(now)

  const existing = buckets.get(key)
  if (!existing || existing.resetAt <= now) {
    buckets.set(key, { count: 1, resetAt: now + windowMs })
    return { allowed: true, remaining: limit - 1, retryAfterSeconds: 0 }
  }
  if (existing.count >= limit) {
    return {
      allowed: false,
      remaining: 0,
      retryAfterSeconds: Math.max(1, Math.ceil((existing.resetAt - now) / 1000))
    }
  }
  existing.count += 1
  return { allowed: true, remaining: limit - existing.count, retryAfterSeconds: 0 }
}

/** 单测或重启时清空内存计数。 */
export function clearRateLimit() {
  buckets.clear()
  lastPruneAt = 0
}
