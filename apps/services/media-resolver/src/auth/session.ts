import { createHash, randomBytes, randomUUID } from 'node:crypto'
import { config } from '../config.ts'
import { database } from '../db.ts'

export interface AuthUser {
  id: string
  email: string
  name: string | null
  phone: string | null
  /** web = 浏览器 Cookie 会话；app = 原生客户端 Bearer，可访问 Cookie 同步 */
  scope: 'web' | 'app'
}

/** 注册 / 登录返回的身份，不含会话 scope。 */
export type UserIdentity = Pick<AuthUser, 'id' | 'email' | 'name' | 'phone'>

export interface CreatedSession {
  token: string
  expiresAt: number
}

function hashToken(token: string): string {
  return createHash('sha256').update(token).digest('hex')
}

export async function createSession(
  userId: string,
  userAgent?: string,
  scope: 'web' | 'app' = 'web'
): Promise<CreatedSession> {
  const db = await database()
  const token = randomBytes(32).toString('base64url')
  const expiresAt = Date.now() + config.sessionTtlMs
  await db.execute({
    sql: `INSERT INTO sessions (id, user_id, token_hash, expires_at, user_agent, scope, created_at)
          VALUES (?, ?, ?, ?, ?, ?, ?)`,
    args: [
      randomUUID(),
      userId,
      hashToken(token),
      expiresAt,
      userAgent?.slice(0, 300) ?? null,
      scope,
      Date.now()
    ]
  })
  return { token, expiresAt }
}

export async function findSession(token: string): Promise<AuthUser | null> {
  if (!token) return null
  const db = await database()
  const result = await db.execute({
    sql: `SELECT s.id AS sid, s.expires_at AS expiresAt, s.scope AS scope,
                 u.id AS userId, u.email AS email, u.name AS name, u.phone AS phone,
                 u.disabled AS disabled
          FROM sessions s JOIN users u ON u.id = s.user_id
          WHERE s.token_hash = ?`,
    args: [hashToken(token)]
  })
  const row = result.rows[0]
  if (!row) return null
  if (Number(row.expiresAt) <= Date.now() || Number(row.disabled) === 1) {
    await db.execute({ sql: 'DELETE FROM sessions WHERE id = ?', args: [String(row.sid)] })
    return null
  }
  return {
    id: String(row.userId),
    email: String(row.email),
    name: row.name == null ? null : String(row.name),
    phone: row.phone == null ? null : String(row.phone),
    scope: row.scope === 'app' ? 'app' : 'web'
  }
}

export async function deleteSession(token: string): Promise<void> {
  if (!token) return
  const db = await database()
  await db.execute({ sql: 'DELETE FROM sessions WHERE token_hash = ?', args: [hashToken(token)] })
}

export async function deleteOtherSessions(userId: string, keepToken: string): Promise<void> {
  const db = await database()
  await db.execute({
    sql: 'DELETE FROM sessions WHERE user_id = ? AND token_hash <> ?',
    args: [userId, hashToken(keepToken)]
  })
}

export async function deleteExpiredSessions(): Promise<void> {
  const db = await database()
  await db.execute({ sql: 'DELETE FROM sessions WHERE expires_at <= ?', args: [Date.now()] })
}
