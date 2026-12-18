import assert from 'node:assert/strict'
import { mkdtemp, rm } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { after, test } from 'node:test'

const dataDir = await mkdtemp(join(tmpdir(), 'media-auth-'))
process.env.DATA_DIR = dataDir
process.env.AUTH_ENABLED = '1'
process.env.TURSO_DATABASE_URL = `file:${join(dataDir, 'auth.db')}`
process.env.INVITE_CODES = 'invite-one,invite-two,invite-three,invite-delete'
process.env.RESOLVER_TOKEN = 'machine-token'
process.env.COOKIE_SECURE = '0'
process.env.LOGIN_RATE_LIMIT_PER_MINUTE = '0'

const { buildServer } = await import('../src/app.ts')
const { closeDatabase, database, migrate } = await import('../src/db.ts')

await migrate()
const app = buildServer({ token: 'machine-token', adapters: [] })

after(async () => {
  await app.close()
  closeDatabase()
  await rm(dataDir, { recursive: true, force: true })
})

function cookieOf(response: { headers: Record<string, unknown> }): string {
  const raw = response.headers['set-cookie']
  const value = Array.isArray(raw) ? raw[0] : raw
  return typeof value === 'string' ? (value.split(';')[0] ?? '') : ''
}

async function register(
  email: string,
  inviteCode = 'invite-one'
): Promise<{
  statusCode: number
  json: {
    user?: { email?: string; name?: string | null; phone?: string | null }
    token?: string
    error?: { code?: string }
  }
  cookie: string
}> {
  const response = await app.inject({
    method: 'POST',
    url: '/api/auth/register',
    payload: { email, password: 'password123', inviteCode }
  })
  return {
    statusCode: response.statusCode,
    json: response.json(),
    cookie: cookieOf(response)
  }
}

test('注册成功并写入会话 Cookie', async () => {
  const result = await register('first@example.com')
  assert.equal(result.statusCode, 200)
  assert.equal(result.json.user?.email, 'first@example.com')
  assert.ok(result.json.token)
  assert.match(result.cookie, /^chengyu_sid=/)
})

test('重复邮箱返回 409', async () => {
  const result = await register('first@example.com', 'invite-two')
  assert.equal(result.statusCode, 409)
  assert.equal(result.json.error?.code, 'EMAIL_TAKEN')
})

test('无效邀请码返回 403，且不会创建用户', async () => {
  const result = await register('nobody@example.com', 'not-a-code')
  assert.equal(result.statusCode, 403)
  assert.equal(result.json.error?.code, 'INVITE_INVALID')

  const login = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'nobody@example.com', password: 'password123' }
  })
  assert.equal(login.statusCode, 401)
})

test('邀请码只能用一次', async () => {
  const result = await register('second@example.com', 'invite-one')
  assert.equal(result.statusCode, 403)
  assert.equal(result.json.error?.code, 'INVITE_INVALID')
})

test('错误密码返回 401，正确密码返回会话', async () => {
  const wrong = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'first@example.com', password: 'wrong-password' }
  })
  assert.equal(wrong.statusCode, 401)

  const ok = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'FIRST@example.com ', password: 'password123' }
  })
  assert.equal(ok.statusCode, 200)
  assert.ok(cookieOf(ok))
})

test('/api/auth/me 需要会话，Cookie 可以复用', async () => {
  const login = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'first@example.com', password: 'password123' }
  })
  const cookie = cookieOf(login)

  const anonymous = await app.inject({ method: 'GET', url: '/api/auth/me' })
  assert.equal(anonymous.statusCode, 401)

  const authed = await app.inject({
    method: 'GET',
    url: '/api/auth/me',
    headers: { cookie }
  })
  assert.equal(authed.statusCode, 200)
  assert.equal(authed.json().user.email, 'first@example.com')
})

test('账号资料可保存，修改邮箱需要当前密码，改密后旧密码失效', async () => {
  const registration = await register('profile@example.com', 'invite-three')
  assert.equal(registration.statusCode, 200)
  const token = registration.json.token
  assert.ok(token)
  const headers = { authorization: `Bearer ${token}` }

  const updated = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: {
      name: '工具用户',
      email: 'profile@example.com',
      phone: '+86 138 0000 0000'
    }
  })
  assert.equal(updated.statusCode, 200)
  assert.equal(updated.json().user.name, '工具用户')
  assert.equal(updated.json().user.phone, '13800000000')

  const me = await app.inject({ method: 'GET', url: '/api/auth/me', headers })
  assert.equal(me.json().user.name, '工具用户')
  assert.equal(me.json().user.phone, '13800000000')

  const invalidPhone = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: { name: '工具用户', email: 'profile@example.com', phone: '123' }
  })
  assert.equal(invalidPhone.statusCode, 400)

  const missingPassword = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: { name: '工具用户', email: 'profile-new@example.com', phone: '' }
  })
  assert.equal(missingPassword.statusCode, 400)

  const wrongPassword = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: {
      name: '工具用户',
      email: 'profile-new@example.com',
      phone: '',
      currentPassword: 'wrong-password'
    }
  })
  assert.equal(wrongPassword.statusCode, 401)

  const taken = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: {
      name: '工具用户',
      email: 'first@example.com',
      phone: '',
      currentPassword: 'password123'
    }
  })
  assert.equal(taken.statusCode, 409)
  assert.equal(taken.json().error?.code, 'EMAIL_TAKEN')

  const changedEmail = await app.inject({
    method: 'PUT',
    url: '/api/auth/profile',
    headers,
    payload: {
      name: '工具用户',
      email: 'profile-new@example.com',
      phone: '',
      currentPassword: 'password123'
    }
  })
  assert.equal(changedEmail.statusCode, 200)
  assert.equal(changedEmail.json().user.email, 'profile-new@example.com')

  const oldLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'profile@example.com', password: 'password123' }
  })
  assert.equal(oldLogin.statusCode, 401)
  const newLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'profile-new@example.com', password: 'password123' }
  })
  assert.equal(newLogin.statusCode, 200)

  const changedPassword = await app.inject({
    method: 'POST',
    url: '/api/auth/password',
    headers,
    payload: { currentPassword: 'password123', newPassword: 'new-password-456' }
  })
  assert.equal(changedPassword.statusCode, 204)

  const oldPassword = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'profile-new@example.com', password: 'password123' }
  })
  assert.equal(oldPassword.statusCode, 401)
  const newPassword = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'profile-new@example.com', password: 'new-password-456' }
  })
  assert.equal(newPassword.statusCode, 200)
})

test('改密后其他旧会话失效，当前会话保留', async () => {
  const registration = await register('sessions@example.com', 'invite-two')
  assert.equal(registration.statusCode, 200)
  const login = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'sessions@example.com', password: 'password123' }
  })
  const otherToken = login.json().token as string
  assert.ok(otherToken)
  const currentToken = registration.json.token as string

  const changed = await app.inject({
    method: 'POST',
    url: '/api/auth/password',
    headers: { authorization: `Bearer ${currentToken}` },
    payload: { currentPassword: 'password123', newPassword: 'new-password-789' }
  })
  assert.equal(changed.statusCode, 204)

  const otherMe = await app.inject({
    method: 'GET',
    url: '/api/auth/me',
    headers: { authorization: `Bearer ${otherToken}` }
  })
  assert.equal(otherMe.statusCode, 401)
  const currentMe = await app.inject({
    method: 'GET',
    url: '/api/auth/me',
    headers: { authorization: `Bearer ${currentToken}` }
  })
  assert.equal(currentMe.statusCode, 200)
})

test('账号会话不能访问本机凭据 / 第三方配置 / 服务端下载接口', async () => {
  const login = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'first@example.com', password: 'password123' }
  })
  const cookie = cookieOf(login)
  for (const request of [
    { method: 'GET' as const, url: '/api/credentials' },
    { method: 'GET' as const, url: '/api/third-party' },
    { method: 'POST' as const, url: '/api/resolve', payload: { text: 'https://v.douyin.com/x/' } },
    { method: 'GET' as const, url: '/api/jobs/nope' }
  ]) {
    const response = await app.inject({ ...request, headers: { cookie } })
    assert.equal(response.statusCode, 403, `${request.method} ${request.url}`)
  }

  const machine = await app.inject({
    method: 'GET',
    url: '/api/credentials',
    headers: { authorization: 'Bearer machine-token' }
  })
  assert.equal(machine.statusCode, 200)
})

test('/api/config 公开，业务接口需要登录或机器 Token', async () => {
  const config = await app.inject({ method: 'GET', url: '/api/config' })
  assert.equal(config.statusCode, 200)
  assert.equal(config.json().authEnabled, true)

  const anonymous = await app.inject({ method: 'GET', url: '/api/jobs/nope' })
  assert.equal(anonymous.statusCode, 401)

  const machine = await app.inject({
    method: 'GET',
    url: '/api/jobs/nope',
    headers: { authorization: 'Bearer machine-token' }
  })
  assert.equal(machine.statusCode, 404)
})

test('登出后会话失效并清空 Cookie', async () => {
  const login = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'first@example.com', password: 'password123' }
  })
  const cookie = cookieOf(login)

  const logout = await app.inject({
    method: 'POST',
    url: '/api/auth/logout',
    headers: { cookie }
  })
  assert.equal(logout.statusCode, 204)
  assert.match(String(logout.headers['set-cookie']), /Max-Age=0/)

  const me = await app.inject({ method: 'GET', url: '/api/auth/me', headers: { cookie } })
  assert.equal(me.statusCode, 401)
})

test('删除账号需要有效会话与当前密码，失败时保留账号和同步数据', async () => {
  const registration = await register('delete@example.com', 'invite-delete')
  assert.equal(registration.statusCode, 200)
  const cookie = registration.cookie

  const appLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'delete@example.com', password: 'password123', client: 'app' }
  })
  assert.equal(appLogin.statusCode, 200)
  const appToken = appLogin.json().token as string
  assert.ok(appToken)

  const saved = await app.inject({
    method: 'PUT',
    url: '/api/sync/bookmarks',
    headers: { cookie },
    payload: { baseRev: 0, data: { items: [{ id: 'delete-me' }] } }
  })
  assert.equal(saved.statusCode, 200)

  const anonymous = await app.inject({
    method: 'DELETE',
    url: '/api/auth/account',
    payload: { currentPassword: 'password123' }
  })
  assert.equal(anonymous.statusCode, 401)

  const machine = await app.inject({
    method: 'DELETE',
    url: '/api/auth/account',
    headers: { authorization: 'Bearer machine-token' },
    payload: { currentPassword: 'password123' }
  })
  assert.equal(machine.statusCode, 401)

  const wrong = await app.inject({
    method: 'DELETE',
    url: '/api/auth/account',
    headers: { authorization: `Bearer ${appToken}` },
    payload: { currentPassword: 'wrong-password' }
  })
  assert.equal(wrong.statusCode, 401)
  assert.equal(wrong.json().error?.code, 'UNAUTHORIZED')
  assert.equal(wrong.headers['set-cookie'], undefined)

  const me = await app.inject({
    method: 'GET',
    url: '/api/auth/me',
    headers: { cookie }
  })
  assert.equal(me.statusCode, 200)

  const db = await database()
  const user = await db.execute({
    sql: 'SELECT id FROM users WHERE email = ?',
    args: ['delete@example.com']
  })
  const userId = String(user.rows[0]?.id ?? '')
  assert.ok(userId)
  const counts = await db.execute({
    sql: `SELECT
            (SELECT COUNT(*) FROM sessions WHERE user_id = ?) AS sessions,
            (SELECT COUNT(*) FROM user_data WHERE user_id = ?) AS data`,
    args: [userId, userId]
  })
  assert.ok(Number(counts.rows[0]?.sessions) >= 2)
  assert.equal(Number(counts.rows[0]?.data), 1)
})

test('删除账号级联清理会话、同步数据与邀请码绑定，并清空 Cookie', async () => {
  const db = await database()
  const before = await db.execute({
    sql: 'SELECT id FROM users WHERE email = ?',
    args: ['delete@example.com']
  })
  const userId = String(before.rows[0]?.id ?? '')
  assert.ok(userId)

  const webLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'delete@example.com', password: 'password123' }
  })
  const cookie = cookieOf(webLogin)
  assert.ok(cookie)
  const appLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'delete@example.com', password: 'password123', client: 'app' }
  })
  const appToken = appLogin.json().token as string
  assert.ok(appToken)

  const deleted = await app.inject({
    method: 'DELETE',
    url: '/api/auth/account',
    headers: { cookie },
    payload: { currentPassword: 'password123' }
  })
  assert.equal(deleted.statusCode, 204)
  const setCookie = String(deleted.headers['set-cookie'] ?? '')
  assert.match(setCookie, /^chengyu_sid=;/)
  assert.match(setCookie, /Max-Age=0/)

  for (const headers of [{ cookie }, { authorization: `Bearer ${appToken}` }]) {
    const me = await app.inject({ method: 'GET', url: '/api/auth/me', headers })
    assert.equal(me.statusCode, 401)
  }
  const loginAfter = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'delete@example.com', password: 'password123' }
  })
  assert.equal(loginAfter.statusCode, 401)

  const counts = await db.execute({
    sql: `SELECT
            (SELECT COUNT(*) FROM users WHERE id = ?) AS users,
            (SELECT COUNT(*) FROM sessions WHERE user_id = ?) AS sessions,
            (SELECT COUNT(*) FROM user_data WHERE user_id = ?) AS data`,
    args: [userId, userId, userId]
  })
  assert.equal(Number(counts.rows[0]?.users), 0)
  assert.equal(Number(counts.rows[0]?.sessions), 0)
  assert.equal(Number(counts.rows[0]?.data), 0)

  const invite = await db.execute({
    sql: 'SELECT used_by, used_at FROM invites WHERE code = ?',
    args: ['invite-delete']
  })
  assert.equal(invite.rows[0]?.used_by, null)
  assert.equal(invite.rows[0]?.used_at, null)

  const otherLogin = await app.inject({
    method: 'POST',
    url: '/api/auth/login',
    payload: { email: 'first@example.com', password: 'password123' }
  })
  assert.equal(otherLogin.statusCode, 200)

  const again = await register('delete@example.com', 'invite-delete')
  assert.equal(again.statusCode, 200)
})
