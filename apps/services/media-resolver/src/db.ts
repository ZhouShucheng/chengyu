import { createRequire } from 'node:module'
import { config } from './config.ts'
import { AppError } from './errors.ts'
import { log } from './logger.ts'

type LibsqlModule = typeof import('@libsql/client')
type LibsqlClient = import('@libsql/client').Client

const authRequire = createRequire(import.meta.url)
let client: LibsqlClient | null = null

/**
 * 只在开启账号服务时加载 libsql：本机 / Android 内置服务完全不碰数据库，
 * 这样 APK 打包也不会把原生模块带进去。
 */
export async function database(): Promise<LibsqlClient> {
  if (client) return client
  if (!config.tursoUrl) {
    throw new AppError('AUTH_DISABLED', '账号服务未配置数据库', 503)
  }
  const { createClient } = authRequire('@libsql/client') as LibsqlModule
  client = createClient({
    url: config.tursoUrl,
    ...(config.tursoToken ? { authToken: config.tursoToken } : {})
  })
  return client
}

const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    name TEXT,
    phone TEXT,
    created_at INTEGER NOT NULL,
    disabled INTEGER NOT NULL DEFAULT 0
  )`,
  `CREATE TABLE IF NOT EXISTS sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    token_hash TEXT NOT NULL UNIQUE,
    expires_at INTEGER NOT NULL,
    user_agent TEXT,
    scope TEXT NOT NULL DEFAULT 'web',
    created_at INTEGER NOT NULL
  )`,
  `CREATE TABLE IF NOT EXISTS invites (
    code TEXT PRIMARY KEY,
    used_by TEXT,
    used_at INTEGER
  )`,
  `CREATE TABLE IF NOT EXISTS user_data (
    user_id TEXT NOT NULL,
    kind TEXT NOT NULL,
    payload TEXT NOT NULL,
    rev INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, kind)
  )`,
  'CREATE INDEX IF NOT EXISTS sessions_token ON sessions (token_hash)',
  'CREATE INDEX IF NOT EXISTS sessions_user ON sessions (user_id)',
  'CREATE INDEX IF NOT EXISTS user_data_user ON user_data (user_id)'
]

/** 幂等建表，并把环境变量里的邀请码补进库。 */
export async function migrate(): Promise<void> {
  const db = await database()
  for (const statement of SCHEMA) await db.execute(statement)
  // 旧库补账号资料列；SQLite 不支持 ADD COLUMN IF NOT EXISTS。
  const columns = await db.execute('PRAGMA table_info(users)')
  const existing = new Set(columns.rows.map((row) => String(row.name)))
  if (!existing.has('name')) await db.execute('ALTER TABLE users ADD COLUMN name TEXT')
  if (!existing.has('phone')) await db.execute('ALTER TABLE users ADD COLUMN phone TEXT')
  for (const code of config.inviteCodes) {
    await db.execute({
      sql: 'INSERT OR IGNORE INTO invites (code, used_by, used_at) VALUES (?, NULL, NULL)',
      args: [code]
    })
  }
  log.info(`账号数据库已就绪：${config.tursoUrl.startsWith('file:') ? '本地文件' : '远程 libsql'}`)
}

/** 关闭连接，测试或进程退出时使用。 */
export function closeDatabase() {
  client?.close()
  client = null
}
