# 架构与通用约定

> **冻结的旧 Web**：`apps/web` 只接受发版级修复，新功能在 `apps/flutter`。本文描述的是旧 Vue 实现，只作维护参考。

启动、路由、工具注册、PWA、主题和全局样式规则。书签和 JSON 的专项细节分别见 `bookmarks.md`、`json-tool.md`。

## 技术栈

| 用途     | 选择                                                                |
| -------- | ------------------------------------------------------------------- |
| 框架     | Vue 3 + TypeScript（`<script setup>`）                              |
| 构建     | Vite 6                                                              |
| 路由     | Vue Router 4，**hash 模式**                                         |
| 状态     | Pinia 3（主题 + 解析服务配置）                                      |
| 图标     | `lucide-vue-next` 0.468（已标记废弃，后续可迁 `@lucide/vue`）       |
| PWA      | 手写 `public/sw.js` + `public/manifest.webmanifest`                 |
| 样式     | 原生 CSS + CSS 变量，无 UI 库                                       |
| 包管理   | pnpm 10.18.3                                                        |
| Node     | >= 22.18（测试脚本直接用 Node 原生 TS 支持）                        |
| 代码检查 | ESLint 10（flat config）+ `typescript-eslint` + `eslint-plugin-vue` |
| 格式化   | Prettier 3（无分号、单引号、100 列）                                |
| UI 测试  | Playwright 1.65（Chromium，按需安装）                               |

`lucide-vue-next` 在 `package.json` 里用 tarball URL 锁版本，是因为本机网络对 registry 元数据请求不稳定；不要随意改回 `^0.468.0` 后不验证安装。

## 启动与数据流

```
index.html
  └─ 内联脚本：读 localStorage 设置 data-theme（避免闪烁）
     └─ src/main.ts
        ├─ createApp + Pinia + Router
        └─ 生产环境注册 /sw.js
           └─ App.vue（壳 + 主题）
              └─ RouterView → HomeView.vue（/）、JsonToolView.vue（/json）、
                 BookmarksView.vue（/bookmarks）或 MediaView.vue（/media）
```

## 目录地图

只列“改什么去哪”，不要据此推断完整文件列表。

- `src/tools.ts`：工具注册表，首页卡片的数据源。
- `src/router/index.ts`：hash 路由；未知路径重定向首页。
- `src/views/`：首页和三个工具页（JSON、书签、视频直链）。
- `src/utils/`：JSON、书签和回收站的纯函数来自 `@chengyu/core`（这里只重导出），另有直链下载；`media.ts` 只重导出 `@chengyu/media-core`。
- `src/stores/`：书签树 / 回收站、书签云同步、账号、主题、解析服务地址 / Token / 画质，以及 localStorage 持久化。
- `src/components/`：通用弹窗 `AppDialog.vue`、直链结果 `DirectMediaPanel.vue`，以及书签页的回收站弹窗 `BookmarkTrash.vue`。
- `src/styles/main.css`：设计变量、布局、深色模式、响应式。
- `scripts/`：单元测试、冒烟测试、图标生成。
- `public/`：manifest、Service Worker、图标等静态资源。
- `dist/` 是构建产物，不要手改。

## 工具注册表与新增工具

- `src/tools.ts` 导出 `tools` 数组：`id`、`name`、`summary`、`to`（hash 路径）、`icon`、`tags`。
- `HomeView.vue` 遍历注册表渲染卡片，卡片本身是 `RouterLink`；末尾有一张不可点击的「更多工具」占位卡。
- 路由：`/` → 首页，`/json` → JSON 工具，`/bookmarks` → 书签管理，`/media` → 视频直链；工具页全部用 `() => import(...)` 懒加载。
- 新增工具：写 `src/views/<Tool>View.vue`，在 `src/tools.ts` 加一条，在 `src/router/index.ts` 加路由和 `meta.title`，在 `src/styles/main.css` 补样式。
- 页面标题由 `router.afterEach` 统一设置：首页为应用名，工具页为「工具名 · 应用名」。
- 应用名和副标题统一放在 `src/site.ts`，顶栏与路由共用；改名字时同步 `index.html` 和 manifest。

## PWA

- `public/manifest.webmanifest`：`display: standalone`、`id: "/"`、192/512/maskable 图标。
- `public/sw.js`：
  - 安装时预缓存应用壳（`./`、`index.html`、manifest、图标）。
  - 再读取构建产物的 `manifest.json`，预缓存首页和全部懒加载分块（含 MediaView / JSON / 书签等路由）。
  - 页面导航：**网络优先**，失败回退缓存 `index.html`。
  - 同源静态资源：**缓存优先 + 后台更新**（stale-while-revalidate）。
  - 只处理同源 `GET`。
- `vite.config.ts` 的 `build.manifest` 输出 `dist/manifest.json`，供 SW 读取分块清单；`public/_headers` 给固定路径设置缓存头（`sw.js` / `index.html` 不缓存，`/assets/*` 长缓存）。
- `src/main.ts` 只在 `import.meta.env.PROD` 注册 SW，开发环境不注册。
- 改动应用壳 URL 或缓存策略时，**必须递增 `CACHE_NAME`**（当前 `chengyu-v8`）。
- 导航请求用 `fetch(request, { cache: 'no-store' })` 绕过 HTTP 缓存；已安装页面检测到新 Service Worker 接管后自动刷新一次，避免发布后仍运行旧 bundle。
- 视频直链服务默认同源：线上经 Pages `_worker.js` 转发到 Render，开发时 Vite 代理到 `127.0.0.1:8787`。SW 只处理同源 `GET`，不缓存解析接口响应。以后若在同源加 API，记得在 `sw.js` 里排除。
- 解析服务默认走同源：Pages 的 `_worker.js` 把 `/api/*`、`/health` 转发到 Render，开发时 Vite `server.proxy` 转发到 `127.0.0.1:8787`。这样账号 Cookie 是第一方，不需要跨站 CORS。
- 账号状态在 `src/stores/auth.ts`：启动时读 `/api/config` 判断 `authEnabled`，再调 `/api/auth/me`；登录 / 注册走 `HttpResolverApi`，会话存 `toolbox_sid` Cookie。切换解析服务地址会重新探测账号能力。
- 书签同步在 `src/stores/bookmark-sync.ts`：开启后监听书签写入，防抖 PUT；服务端 `rev` 落后时返回 409，页面弹出「云端 / 本机 / 暂不同步」选择。
- 线上账号 / 同步固定用页面同源（Pages Worker 代理），不跟随媒体设置里的解析服务地址；否则 Cookie 会变成跨站，刷新后登录丢失。
- 当前假设部署在域名根路径 `/`。如果改到子路径：同步改 `index.html` 的 manifest 链接、manifest 的 `start_url`/`scope`、SW 注册的 `BASE_URL`。
- iOS 限制：必须 Safari「添加到主屏幕」；无后台同步/蓝牙等；存储可能被系统回收。

## 主题

- localStorage 键：`json-toolbox:theme`，值 `system` / `light` / `dark`。
- `index.html` 里的内联主题脚本与 `src/stores/settings.ts` **必须保持键名和判断逻辑一致**，否则首屏会闪。
- 切换顺序：跟随系统 → 浅色 → 深色。
- CSS 变量定义在 `src/styles/main.css`；`html[data-theme='dark']` 覆盖。
- 深色模式通过 `prefers-color-scheme` + 手动切换，`color-scheme` 同步设置。

## 数据与隐私

- 书签树、回收站、JSON 草稿等只写 localStorage，不放服务器。
- 解析服务配置保存在 localStorage 键 `toolbox:resolver`（`{ baseUrl, token, maxHeight }`），只在浏览器里。
- 视频直链会把用户粘贴的链接发给本机 `127.0.0.1:8787`，线上则发给同源 Worker 转发到的云端解析服务。文件由浏览器直接连平台 CDN 下载，不经过解析服务。Web 不提供完整下载、Cookie、第三方兜底或历史；这些在 App 客户端 `apps/flutter`（新客户端）。页脚因此写「书签与 JSON 数据仅在本机处理」，视频页单独说明链接去向。
- 去水印只使用平台返回的无水印源，不做像素处理；拿不到干净源时明确失败。

## 样式与响应式

- 内容最大宽度 1120px；顶栏内部也限制在 1120px。
- 首页卡片用 `repeat(auto-fill, minmax(260px, 1fr))`，窄屏自然变成单列。
- 断点：`820px` 以下编辑区 / 状态提示切换为移动布局；`560px` 以下按钮铺满、隐藏次要提示。
- 使用 `env(safe-area-inset-*)` 适配刘海和底部手势区。
- 动效遵循 `prefers-reduced-motion`。
- 书签页的列表行、管理工具栏、路径吸顶和页面布局顺序见 `bookmarks.md`；JSON 编辑区高度和状态提示见 `json-tool.md`；视频直链的结果面板、保存文件和设置表单见 `media.md`。

## 可访问性

- 主题按钮有 `aria-label`，缩进按钮和 JSON 动作按钮有 `aria-pressed`，状态条 `role="status"` + `aria-live="polite"`，关闭提示按钮有 `aria-label`。
- 首页工具卡片是真实 `RouterLink`，可键盘聚焦；工具页有「全部工具」返回链接。
- `AppDialog`：`role="dialog"` + `aria-modal`，标题用 `aria-labelledby` 关联可见的 `<h2>`，Esc / 遮罩 / 关闭按钮都能关闭，打开时锁定背景滚动、默认聚焦第一个输入框（`:autofocus-input="false"` 时改为聚焦弹窗本身，回收站用它避免一打开就弹出数字键盘），并做简单 Tab 焦点循环；可选 `tall` 属性给需要大面积的弹窗（如移动目标树、回收站），只改高度上限，宽度不变。多个弹窗可以叠加：模块级栈记录打开顺序，只有最上层响应 Esc 和 Tab，下层设为 `inert` / `aria-hidden`；滚动锁按打开数量计数，全部关闭后才恢复页面滚动。进出动画只在 `prefers-reduced-motion: no-preference` 下启用，手机端的 `tall` 弹窗从底部略微抬起。
- 视频直链页：解析进度用原生 `<progress>`（不确定状态省略 `value`），进度文案 `role="status"` + `aria-live="polite"`；设置表单的输入有显式 `<label for>` 和 `required`；结果面板的保存 / 打开按钮带 `aria-label`。
- 保持 42px 左右的触控目标；不要用 `div` 冒充按钮。
- 用户输入只通过 `{{ }}` 渲染，**禁止 `v-html`**。

## 开发约定

- Vue 组件统一 `<script setup lang="ts">`；TypeScript 保持 `strict`。
- 界面文案中文；代码标识符英文。
- 不引入 UI 组件库；需要图标优先 lucide，其次内联 SVG。
- 新增依赖前先确认必要性；自用项目优先零依赖 / 轻依赖。
- 不手改 `pnpm-lock.yaml`；用 pnpm 命令更新。
- 错误提示要可操作：能定位就给行/列，不能定位就说清楚下一步。

## 已知限制

- `lucide-vue-next` 已废弃，后续迁移到 `@lucide/vue`（需同步改 import）。
- SW 缓存版本靠手动递增；旧 hash 资源会留在缓存里，暂未做容量清理。
- manifest 没有 screenshots，安装弹窗较基础。
- iOS 状态栏样式固定为 `default`，深色模式下由系统决定。
- 书签和测试相关的限制分别见 `bookmarks.md`、`testing.md`。
