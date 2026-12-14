# media-core

媒体相关的 TypeScript 核心。旧 Web 直接使用；Flutter 侧按同样字段、错误码和动作重建 Dart，不直接引用 TS。

## 当前导出

- `MediaPlan` / `MediaPlanAsset` / `PlanRequest` 等契约类型
- `ResolverClient` / `HttpResolver`：调用 `POST /api/plan`
- `ResolverApi` / `HttpResolverApi`：health、config、凭据、第三方、direct、plan、resolve、任务、事件流、文件 URL，以及账号（register / login / logout / me / updateProfile / changePassword）与同步（书签、平台 Cookie）的统一客户端
- `AuthUser` / `AuthSession` / `SyncEnvelope` / `SyncWriteResult`：账号与同步的返回类型；`AuthUser` 带账号名与绑定电话，同步请求带 `rev` 做乐观锁
- `watchJob` / `parseJobStreamLine`：NDJSON 任务事件流
- `ResolverError`：统一错误码、`action`、`retryable`、`hint`
- `media.ts`：任务 / 直链类型、错误文案、字节 / 时长格式化、平台识别和 URL 工具；旧 Web 通过 `utils/media.ts` 重导出，Flutter 在 Dart 侧重写同语义工具

## 放什么

- `MediaPlan` 类型与校验
- 解析客户端接口和 HTTP 实现
- 错误码到中文文案的映射
- 文件大小、时长、日期格式化
- 本地历史记录的数据结构

## 不放什么

- Vue / Flutter 组件、页面、路由、样式
- 平台解析适配器
- Cookie、Token 存储、下载实现
- Node / 浏览器专用能力

## 使用

```ts
import { HttpResolver } from '@my-toolbox/media-core'

const resolver = new HttpResolver({
  baseUrl: 'http://127.0.0.1:8787',
  token
})

const plan = await resolver.plan({ text: '分享文案', maxHeight: 1080 })
```

`token` 的保存方式由调用方决定：旧 Web 用 localStorage；Flutter 走本机安全存储（Phase 4）。

Web 的账号接口依赖同源 Cookie，客户端固定带 `credentials: 'include'`；Flutter App 登录时传 `client: 'app'`，用 Bearer 访问只对 App 开放的 `/api/sync/credentials`。没有请求体的请求不要声明 `content-type`，否则 Fastify 会拒绝空 JSON body。

## 命令

```bash
pnpm -C packages/media-core typecheck
pnpm -C packages/media-core test
```

包直接导出 `src/index.ts`，由 Vite / vue-tsc / 服务端 tsc 消费；当前不需要单独构建产物。
