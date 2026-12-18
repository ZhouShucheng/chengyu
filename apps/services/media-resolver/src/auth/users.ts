import { randomUUID } from 'node:crypto'
import { config } from '../config.ts'
import { database } from '../db.ts'
import { AppError } from '../errors.ts'
import type { UserIdentity } from './session.ts'
import { hashPassword, verifyPassword } from './password.ts'

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/
const PHONE_RE = /^1[3-9]\d{9}$/
const DUMMY_HASH =
  'scrypt$32768$8$1$AAAAAAAAAAAAAAAAAAAAAA==$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='

export function normalizeEmail(value: string): string {
  return value.trim().toLowerCase()
}

/** 绑定电话只接受中国大陆 11 位手机号；+86 / 86 前缀会剥掉。 */
export function normalizePhone(value: string): string {
  let digits = value.trim().replace(/[\s-()]/g, '')
  if (digits.startsWith('+86')) {
    digits = digits.slice(3)
  } else if (digits.startsWith('86') && digits.length === 13) {
    digits = digits.slice(2)
  }
  return digits
}

export async function registerUser(input: {
  email: string
  password: string
  inviteCode: string
}): Promise<UserIdentity> {
  const email = normalizeEmail(input.email)
  if (!EMAIL_RE.test(email) || email.length > 254) {
    throw new AppError('BAD_REQUEST', '邮箱格式不合法', 400)
  }
  if (input.password.length < 8 || input.password.length > 200) {
    throw new AppError('BAD_REQUEST', '密码长度需要 8–200 位', 400)
  }
  if (config.inviteCodes.length === 0) {
    throw new AppError('INVITE_INVALID', '当前未开放注册', 403)
  }

  const inviteCode = input.inviteCode.trim()
  const passwordHash = await hashPassword(input.password)
  const db = await database()
  const tx = await db.transaction('write')
  try {
    const invite = await tx.execute({
      sql: 'SELECT used_by FROM invites WHERE code = ?',
      args: [inviteCode]
    })
    const inviteRow = invite.rows[0]
    if (!inviteRow || inviteRow.used_by != null) {
      throw new AppError('INVITE_INVALID', '邀请码无效或已被使用', 403)
    }

    const existing = await tx.execute({
      sql: 'SELECT id FROM users WHERE email = ?',
      args: [email]
    })
    if (existing.rows[0]) {
      throw new AppError('EMAIL_TAKEN', '邮箱已注册', 409)
    }

    const userId = randomUUID()
    await tx.execute({
      sql: `INSERT INTO users (id, email, password_hash, created_at, disabled)
            VALUES (?, ?, ?, ?, 0)`,
      args: [userId, email, passwordHash, Date.now()]
    })
    await tx.execute({
      sql: 'UPDATE invites SET used_by = ?, used_at = ? WHERE code = ?',
      args: [userId, Date.now(), inviteCode]
    })
    await tx.commit()
    return { id: userId, email, name: null, phone: null }
  } catch (error) {
    await tx.rollback().catch(() => undefined)
    throw error
  }
}

export async function loginUser(
  emailInput: string,
  password: string
): Promise<UserIdentity | null> {
  const email = normalizeEmail(emailInput)
  const db = await database()
  const result = await db.execute({
    sql: 'SELECT id, email, name, phone, password_hash, disabled FROM users WHERE email = ?',
    args: [email]
  })
  const row = result.rows[0]
  if (!row || Number(row.disabled) === 1) {
    // 仍跑一次同等成本的校验，避免从响应时间判断邮箱是否存在
    await verifyPassword(password, DUMMY_HASH)
    return null
  }
  const ok = await verifyPassword(password, String(row.password_hash))
  if (!ok) return null
  return {
    id: String(row.id),
    email: String(row.email),
    name: row.name == null ? null : String(row.name),
    phone: row.phone == null ? null : String(row.phone)
  }
}

export interface ProfileInput {
  name: string
  email: string
  phone: string
  currentPassword?: string
}

export async function updateProfile(userId: string, input: ProfileInput): Promise<UserIdentity> {
  const name = input.name.trim()
  if (name.length > 40) {
    throw new AppError('BAD_REQUEST', '账号名最多 40 个字符', 400)
  }
  const phone = normalizePhone(input.phone)
  if (phone && !PHONE_RE.test(phone)) {
    throw new AppError('BAD_REQUEST', '请输入 11 位手机号', 400)
  }
  const email = normalizeEmail(input.email)
  if (!EMAIL_RE.test(email) || email.length > 254) {
    throw new AppError('BAD_REQUEST', '邮箱格式不合法', 400)
  }

  const db = await database()
  const current = await db.execute({
    sql: 'SELECT email, password_hash FROM users WHERE id = ?',
    args: [userId]
  })
  const row = current.rows[0]
  if (!row) {
    throw new AppError('UNAUTHORIZED', '账号不存在', 401)
  }

  if (email !== String(row.email)) {
    if (!input.currentPassword) {
      throw new AppError('BAD_REQUEST', '修改邮箱需要输入当前密码', 400)
    }
    const ok = await verifyPassword(input.currentPassword, String(row.password_hash))
    if (!ok) {
      throw new AppError('UNAUTHORIZED', '当前密码不正确', 401)
    }
    const existing = await db.execute({
      sql: 'SELECT id FROM users WHERE email = ? AND id <> ?',
      args: [email, userId]
    })
    if (existing.rows[0]) {
      throw new AppError('EMAIL_TAKEN', '邮箱已注册', 409)
    }
  }

  await db.execute({
    sql: 'UPDATE users SET name = ?, email = ?, phone = ? WHERE id = ?',
    args: [name || null, email, phone || null, userId]
  })
  return { id: userId, email, name: name || null, phone: phone || null }
}

export async function changePassword(
  userId: string,
  currentPassword: string,
  newPassword: string
): Promise<void> {
  if (newPassword.length < 8 || newPassword.length > 200) {
    throw new AppError('BAD_REQUEST', '密码长度需要 8–200 位', 400)
  }
  const db = await database()
  const result = await db.execute({
    sql: 'SELECT password_hash FROM users WHERE id = ?',
    args: [userId]
  })
  const row = result.rows[0]
  if (!row) {
    throw new AppError('UNAUTHORIZED', '账号不存在', 401)
  }
  const ok = await verifyPassword(currentPassword, String(row.password_hash))
  if (!ok) {
    throw new AppError('UNAUTHORIZED', '当前密码不正确', 401)
  }
  const passwordHash = await hashPassword(newPassword)
  await db.execute({
    sql: 'UPDATE users SET password_hash = ? WHERE id = ?',
    args: [passwordHash, userId]
  })
}

/** 校验当前密码后事务级联删除账号、全部会话、同步数据，并释放邀请码绑定。 */
export async function deleteAccount(userId: string, currentPassword: string): Promise<void> {
  const db = await database()
  const result = await db.execute({
    sql: 'SELECT password_hash FROM users WHERE id = ?',
    args: [userId]
  })
  const row = result.rows[0]
  if (!row) {
    throw new AppError('UNAUTHORIZED', '账号不存在', 401)
  }
  const ok = await verifyPassword(currentPassword, String(row.password_hash))
  if (!ok) {
    throw new AppError('UNAUTHORIZED', '当前密码不正确', 401)
  }

  const tx = await db.transaction('write')
  try {
    await tx.execute({ sql: 'DELETE FROM sessions WHERE user_id = ?', args: [userId] })
    await tx.execute({ sql: 'DELETE FROM user_data WHERE user_id = ?', args: [userId] })
    await tx.execute({
      sql: 'UPDATE invites SET used_by = NULL, used_at = NULL WHERE used_by = ?',
      args: [userId]
    })
    await tx.execute({ sql: 'DELETE FROM users WHERE id = ?', args: [userId] })
    await tx.commit()
  } catch (error) {
    await tx.rollback().catch(() => undefined)
    throw error
  }
}
