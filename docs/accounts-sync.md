# 账号与数据同步

- 状态：后端已上线（云端 `AUTH_ENABLED=1`，Turso Singapore）。Flutter 客户端已接入登录、账号资料、修改密码、删除账号、书签同步与 Cookie 同步（Android / iOS 走 Bearer，Web 走同源 Cookie）。
- 目标：小规模多用户注册登录；Flutter 各端共用账号；同步**书签**和**平台 Cookie**；继续跑在免费额度上。
- 相关：[roadmap.md](roadmap.md)、[deploy.md](../apps/services/media-resolver/docs/deploy.md)、[media-core](../packages/media-core/README.md)

## 1. 已确认的决策

1. **注册用邀请码**，不开放公开注册；邀请码通过环境变量配置，数量少、可撤销。
2. **Cookie 先在服务端加密存储**，不做端到端加密；密钥由服务端持有。
3. **没有域名**：Web 与解析服务跨站，Web 登录态走 Cloudflare 同源代理；App 用 Bearer。
4. 数据库用**外部免费托管**（Turso），不放 Render 临时磁盘。
5. **本机 / App 模式保持无登录**：本机 `127.0.0.1` 继续用 Token；Flutter Android / iOS 的解析与下载全在设备本地，账号只用云端 Bearer。只有云端启用账号。
6. 不拆网关和 BFF，继续单体 Fastify；账号和同步作为内部模块。

## 2. 架构

```text
Flutter Web（Cloudflare Pages 项目 chengyu）
  /api/*  ──► Cloudflare Worker 同源代理 ──► Render Fastify
                                              ├─ auth   账号 / 会话
                                              ├─ sync   书签 / Cookie
                                              ├─ media  现有解析核心
Flutter Android / iOS                         └─ adapters 抖音 / 快手 / B 站 / 百度 / 微博
  本地解析 / 下载（Dart 解析器 + ffmpeg）             │
  账号 / 同步 ── Bearer ──────────────────────►      ▼
                                              Turso（libSQL）
媒体字节：设备 ─────────────► 平台 CDN（不经过以上任何一层）
```

- Worker 只转发 `/api/*` 与 `/health`；静态请求继续 `env.ASSETS.fetch`。
- `/api/edge-redirect` 保持在 Worker 本地，不转发。
- 转发保留 `Authorization`、`Cookie`，并把响应里的 `Set-Cookie` 原样透传。
- Web 因此是同源请求：不需要 CORS，Cookie 是第一方。
- Flutter Android / iOS 走 Bearer + 保险库；Flutter Web（CookieSyncApi）走同源 HttpOnly Cookie，不把 Token 写进浏览器存储，启动时通过 `/api/auth/me` 恢复会话。

## 3. 身份与会话

### 注册与密码

- `POST /api/auth/register`：`email` + `password` + `inviteCode`。
- 邀请码从环境变量读取（`INVITE_CODES=a,b,c`），使用后写库标记，不能复用。
- 密码规则：至少 8 位；用 Node 内置 `crypto.scrypt`（N=2^15, r=8, p=1）哈希，存储 `scrypt$N$r$p$<salt>$<key>`，不引原生依赖。
- 邮箱不验证，仅做格式检查与唯一性约束。
- `PUT /api/auth/profile` 修改账号名、邮箱与电话；改邮箱需要当前密码，且新邮箱不能已被占用。
- `POST /api/auth/password` 修改密码，需要当前密码；新密码同样按 8–200 位校验。
- `DELETE /api/auth/account` 删除账号：需要有效会话与当前密码；密码错误返回 `401` 并计入登录失败限流。成功后在同一事务中删除该用户全部会话、同步数据（`bookmarks` / `credentials`），解除邀请码的 `used_by` / `used_at` 绑定并删除用户记录，返回 `204` 且清空 `chengyu_sid` Cookie。客户端只清登录态，本机书签、设置与平台 Cookie 保留。

### 会话

- 登录成功生成 32 字节随机 Token，库里只存 SHA-256 摘要。
- 有效期 30 天（`SESSION_TTL_DAYS`），过期后需要重新登录，不做滑动续期。
- Web：响应写 `chengyu_sid` Cookie，`HttpOnly; Secure; SameSite=Lax; Path=/`，不设 `Domain`（由 pages.dev 自己持有）。
- Flutter Android / iOS：同一个 Token 作为 `Authorization: Bearer` 返回。
- 服务端鉴权同时接受 Cookie 和 Bearer，都解析到同一会话。

### 双模式

| 模式                | 触发                  | 鉴权                        |
| ------------------- | --------------------- | --------------------------- |
| 本机服务            | 未开启 `AUTH_ENABLED` | `token.txt` 的本地 Token    |
| 云端（Web）         | `AUTH_ENABLED=1`      | Cookie（同源）              |
| 云端（Flutter App） | `AUTH_ENABLED=1`      | Bearer；解析 / 下载不经服务 |
| Flutter 本地模式    | 未登录                | 解析与下载不需要账号        |

云端开启后，`RESOLVER_TOKEN` 只保留给机器调用（例如本机服务），不再发给普通 App。

## 4. 数据存储

Turso（libSQL），主区域 Singapore，与 Render 同区。免费 9 GB，HTTP 协议不担心休眠和连接池。

```sql
users(
  id TEXT PRIMARY KEY,
  email TEXT UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  name TEXT,                    -- 账号名，可空
  phone TEXT,                   -- 绑定电话，可空，统一存 11 位大陆手机号，不做短信验证
  created_at INTEGER NOT NULL,
  disabled INTEGER NOT NULL DEFAULT 0
)

sessions(
  id TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id),
  token_hash TEXT NOT NULL UNIQUE,
  expires_at INTEGER NOT NULL,
  user_agent TEXT,
  scope TEXT NOT NULL DEFAULT 'web',  -- web | app
  created_at INTEGER NOT NULL
)

invites(
  code TEXT PRIMARY KEY,
  used_by TEXT,
  used_at INTEGER
)

user_data(
  user_id TEXT NOT NULL,
  kind TEXT NOT NULL,           -- bookmarks | credentials
  payload TEXT NOT NULL,        -- 书签 JSON 或加密后的 Cookie
  rev INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, kind)
)
```

任务队列与解析缓存留在内存：任务本来就是短生命周期，重启后重来即可。

## 5. 同步协议

### 书签：整份文档 + 版本号

数据量小（几十到几百条，通常 < 200 KB），不做记录级合并。

```text
GET /api/sync/bookmarks            → { rev, data, updatedAt }
PUT /api/sync/bookmarks            → { baseRev, data }
   baseRev 等于服务端 rev：写入，rev + 1
   baseRev 落后：409，返回服务端当前副本
```

- Flutter 客户端以本机文件为主数据源（Web 为 OPFS / IndexedDB 虚拟文件），改动后防抖（约 1.5 秒）推送，使用 `rev` 乐观锁。
- 409 时提示“另一台设备有更新”，提供“用本机覆盖 / 用云端覆盖”两个按钮。
- 不做 CRDT、不做字段级合并、不需要墓碑。

### 平台 Cookie：加密整份文档，仅 App

- Web 端接口直接 403，Cookie 同步只对 App 开放。
- 服务端用 AES-256-GCM 加密：`iv + ciphertext + tag` 存 `payload`；密钥来自 `SYNC_ENCRYPTION_KEY`（32 字节，base64）。
- 响应返回明文前必须校验会话和用户；日志、错误信息、监控里都不出现 Cookie 值。
- 设置里提供显式开关“允许把平台 Cookie 同步到云端”，默认关闭；关闭时删除云端副本。

### 上限

| 数据   | 上限  | 超限行为                |
| ------ | ----- | ----------------------- |
| 书签   | 1 MB  | `413 PAYLOAD_TOO_LARGE` |
| Cookie | 64 KB | `413 PAYLOAD_TOO_LARGE` |

## 6. 接口清单

| 接口                                                   | 方法               | 鉴权                     | 客户端         |
| ------------------------------------------------------ | ------------------ | ------------------------ | -------------- |
| `/api/auth/register`                                   | POST               | 邀请码                   | Web / Flutter  |
| `/api/auth/login`                                      | POST               | 无                       | Web / Flutter  |
| `/api/auth/logout`                                     | POST               | 会话                     | Web / Flutter  |
| `/api/auth/me`                                         | GET                | 会话                     | Web / Flutter  |
| `/api/auth/profile`                                    | PUT                | 会话；改邮箱需当前密码   | Flutter        |
| `/api/auth/password`                                   | POST               | 会话；需当前密码         | Flutter        |
| `/api/auth/account`                                    | DELETE             | 会话；需当前密码         | Web / Flutter  |
| `/api/sync/bookmarks`                                  | GET / PUT          | 会话                     | Web / Flutter  |
| `/api/sync/credentials`                                | GET / PUT / DELETE | 会话                     | 仅 Flutter App |
| `/api/direct` `/api/plan` `/api/resolve` `/api/jobs/*` | 现有               | 会话（云端）或本地 Token | Web / Flutter  |

错误码沿用现有 `AppError`，新增：

- `UNAUTHORIZED`（未登录 / 会话过期）
- `AUTH_DISABLED`（部署未开启账号）
- `INVITE_INVALID`
- `EMAIL_TAKEN`
- `SYNC_CONFLICT`（附服务端 `rev` 与副本）
- `PAYLOAD_TOO_LARGE`

## 7. 环境变量

| 变量                  | 说明                                                     |
| --------------------- | -------------------------------------------------------- |
| `AUTH_ENABLED`        | `1` 开启账号；本机 / App 本地模式保持 0                  |
| `TURSO_DATABASE_URL`  | `libsql://...`                                           |
| `TURSO_AUTH_TOKEN`    | Turso 访问令牌                                           |
| `INVITE_CODES`        | 逗号分隔的邀请码                                         |
| `SESSION_TTL_DAYS`    | 默认 30                                                  |
| `SYNC_ENCRYPTION_KEY` | 32 字节 base64，AES-256-GCM                              |
| `TRUST_PROXY`         | `1` 时信任 `CF-Connecting-IP` / `X-Forwarded-For` 做限流 |
| `ALLOWED_ORIGINS`     | Flutter Web 的域名与本地开发地址；不包含旧 App 端口      |

## 8. 安全与隐私

- 登录接口单独限流（默认每 IP 每分钟 10 次），避免爆破。
- 代理后限流不能再用 TCP 对端地址：优先 `CF-Connecting-IP`（由 Worker 写入），其次 `X-Forwarded-For`，两者都缺失才回落到连接地址。
- Cookie 会话的写接口校验 `Origin` 是否为 Web 域名，配合 `SameSite=Lax` 防 CSRF；Bearer 请求不需要。
- 修改绑定邮箱、修改密码和删除账号都要求当前密码；邮箱仍只做格式与唯一性检查，不做验证邮件。
- 绑定电话只接受中国大陆 11 位手机号；保存时剥掉可选的 `+86` / `86` 前缀并统一存 11 位，不发送短信验证码，也不能用于登录或找回密码。
- Cookie 同步必须显式开启，删除云端副本的入口要明显。
- 删除账号在一个事务内级联删除 `sessions`、`user_data`，解除 `invites` 绑定并删除 `users` 记录；其他账号与本机数据不受影响。
- 备份先用 Turso 自带能力；需要定时导出时再加到 Cloudflare R2。

## 9. 当前实现

**账号**

- `src/db.ts` 启动时幂等建表，并为旧库补齐 `users.name` / `users.phone`；`src/auth/` 负责 scrypt 密码、会话 Cookie / Bearer、邀请码、登录限流、账号资料、修改密码和删除账号级联清理。
- Web 用 `chengyu_sid` Cookie，登录请求经 Pages Worker 同源转发，`Set-Cookie` 原样透传。
- Flutter App 登录带 `client: "app"`；拿到 Bearer 后存本机安全存储。
- Flutter 设置页「账号」子页展示账号名、绑定邮箱、绑定电话，可修改资料、修改密码、切换登录、退出登录和删除账号；删除账号需输入当前密码确认，成功后返回设置页并保留本机数据。设置页「同步与备份」子页承载书签同步与平台 Cookie 同步。

**Flutter Web 同步**（已接入）

- 使用 `CookieSyncApi` 走同源 HttpOnly Cookie，会话由服务端 `chengyu_sid` 持有，不写进 localStorage / OPFS 或 `account.json`。
- 书签写入 OPFS / IndexedDB 虚拟文件后 1.5 秒防抖上传，与 Flutter App 共用 `{ version: 1, root }` 文档、`rev` 乐观锁和冲突方向选择；平台 Cookie 同步仍仅对 App 开放。

**Flutter 书签同步**（已接入）

- 与 Web 使用同一份 `{ version: 1, root }` 文档和 `rev` 乐观锁；本机写入 1.5 秒防抖上传，冲突由用户选择覆盖方向。
- 同步范围是整份书签树，包含文件夹、顺序和添加时间。

**Flutter Cookie 同步**（已接入）

- 只对 App scope 开放，服务端 AES-256-GCM 加密后落库；Web 调 `/api/sync/credentials` 返回 403。
- 默认关闭；开启前必须让用户确认 Cookie 会离开设备。
- 凭据用 Keystore / Keychain 包装，不写明文日志；删除凭据时同步删除云端字段，本机凭据保留。

## 10. 已知风险

1. **Worker 免费额度**：10 万请求/天，个人使用远低于上限；代理会增加几十毫秒延迟。
2. **`Set-Cookie` 透传**：必须用 `getSetCookie()` 处理多条，否则登录状态会丢。
3. **App 跨站**：Flutter Android / iOS 用 Bearer，不依赖 Cookie；Flutter Web 走同源 Cookie。不要再为旧 App 的 `18787` 端口加白名单。
4. **Turso 冷启动 / 网络**：跨区访问有延迟，放在 Singapore。
5. **服务端可解密 Cookie**：本期接受的取舍；以后需要更强隔离再做端到端加密（客户端持钥）。
6. **没有域名**：暂时依赖 Worker 同源代理；有域名后可以改成 `www` + `api` 同站，减少一层转发。
7. **Render 休眠**：登录和同步同样受冷启动影响，已接受。

## 11. 明确不做

- 不拆 API Gateway、不拆 BFF、不做微服务。
- 不做邮箱验证、短信验证、找回密码、第三方登录；电话只作为联系资料保存。
- 不做 CRDT、不做字段级同步。
- 不做端到端加密（留到以后）。
- 不把媒体字节或任务数据同步到云端。
