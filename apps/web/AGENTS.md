# AGENTS.md（冻结的旧 Web）

`apps/web` 是**旧版 Vue 3 PWA**，线上仍在运行，但已冻结。只接受发版级修复（安全、构建、部署、线上故障），**不要在这里加新功能**。新功能一律做在 `apps/flutter`。

从本文件往下的 `docs/` 描述的是旧 Web 的 Vue 实现，只作为维护参考；不要把 Vue、`v-html`、Service Worker、Playwright 或 localStorage 规则套到 Flutter。

## 允许的改动

- 修复线上直链 / JSON / 书签的故障
- 依赖安全更新、构建修复、部署修复
- PWA 缓存 / 部署配置的必要修正

## 禁止的改动

- 新增工具、页面或业务能力
- 恢复 `/api/resolve`、任务队列、Cookie、第三方兜底、文件名模板或下载历史（这些属于 Flutter）
- 把旧 Android WebView / `local-api.js` / `StaticServer` 的代码或规则搬回来

## 主题可定制的原理（恢复开发时同样适用）

即使旧 Web 已冻结，只要改它的 UI，就必须按同一套原则做：

```text
高度可定制的主题 = 彻底的 UI 逻辑分离（组件化）
              + 强制使用设计变量（令牌化）
              + 预留扩展点（插槽机制）
```

- 页面 / 业务代码不写死颜色、字号、间距；统一走 CSS 变量或设计令牌
- 视觉结构抽成组件（按钮、输入、面板、对话框），页面只组合
- 组件留插槽 / 具名内容区，功能扩展只追加，不复制页面源码
- 主题包只提供令牌值，不能执行任意 CSS / JS，也不能改布局

当前旧 Web 不承载主题商店；新功能一律做在 `apps/flutter`。

## 目录

```text
src/tools.ts                工具注册表
src/router/index.ts         hash 路由
src/views/                  页面
src/stores/                 主题、解析设置、账号、书签同步
public/sw.js                Service Worker（改应用壳或缓存策略必须递增 CACHE_NAME）
public/_worker.js           Cloudflare Pages 同源转发 /api/* 与 /health
docs/                       旧 Web 的架构、书签、JSON、直链与测试说明
```

## 命令

在 `apps/web` 下：

```bash
pnpm dev            # 开发服务器（5173）
pnpm test           # JSON / 书签单测
pnpm lint
pnpm format:check
pnpm build          # 类型检查 + Vite 构建
pnpm smoke          # Playwright UI 冒烟（需先 build）
```

仓库根也提供 `pnpm dev:web`、`pnpm build:web`、`pnpm smoke:web`。

## 完成标准

```bash
pnpm format:check
pnpm lint
pnpm test
pnpm build
pnpm smoke          # 改 UI 时
```

文档只在发版级修复收尾时更新，记录当前状态，不写变更日志。新功能去 `apps/flutter`。
