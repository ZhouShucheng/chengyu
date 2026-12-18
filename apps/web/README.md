# 成屿

> **冻结的旧 Web**：`apps/web` 只接受发版级修复，新功能在 `apps/flutter`。本文描述的是旧 Vue 实现，只作维护参考。

一个自用的本地小工具 PWA：手机、电脑浏览器都能用，也可以安装到 Android / iOS 主屏幕，离线可用。首页用卡片展示工具，目前包含 JSON 格式化、书签管理和抖音 / 快手 / B 站视频直链。书签与 JSON 数据默认只在浏览器里处理；线上视频直链由同源代理转到云端解析服务，本地开发需要单独启动解析服务。完整下载功能在 App 客户端（由 `apps/flutter` 交付）。

> 开发/维护约定与架构说明见 [AGENTS.md](./AGENTS.md)。

## 功能

- 首页工具卡片，点击进入对应工具
- JSON 格式化（2 / 4 空格缩进）
- JSON 压缩
- JSON 校验，错误显示行号、列号和中文提示
- 按键名递归排序
- 导入 `.json` 文件、拖拽文件、下载结果
- 复制输出、示例数据、自动保存草稿
- 书签管理：导入 Chrome / Edge / Firefox / Safari 导出的 HTML 书签
- 支持一次选择多个书签 HTML 文件批量导入；某个文件解析失败时继续导入其余文件并提示
- 导入时同名文件夹自动合并，不会重复创建同名文件夹
- 导入时检测完全相同（地址和标题都相同）的书签，包括跨文件重复，弹窗提示并可跳过或全部导入
- 文件夹式管理：新建、重命名、移动、删除、面包屑导航；同一父级不能有同名文件夹；文件夹始终排在书签前面
- 排序当前文件夹：最新优先（默认）、最旧优先、名称顺序；文件夹和书签各自排序，三种排序各自记住顺序
- 行内三点菜单：选择、修改、移动到…、删除，书签还可复制链接；菜单按按钮在屏幕上半 / 下半自动向下或向上弹出
- 全局搜索：匹配文件夹名、书签名和书签链接，文件夹结果排在书签前，结果显示所在文件夹路径；可跳转到所在文件夹并定位，结果也能直接用三点菜单修改 / 移动 / 删除 / 复制
- 回收站：删除先移到回收站，可恢复、永久删除或清空；保留期限默认 30 天、可设 1–365 天，到期在下次打开时自动清理
- 移动弹窗：用可展开的文件夹树选择目标，父子层级清晰；打开时展开所有文件夹，不预选、选中后显示完整路径，移动文件夹时自身及子文件夹显示「不可选」；手机端弹窗加高但不超出屏幕
- 工具栏：手机端两行三列「新建文件夹 / 添加书签 / 搜索」「排序 / 回收站 / 管理」，桌面端一行右对齐
- 管理模式：点击行切换勾选，可全选当前文件夹、批量移动、批量删除；管理工具栏滚动时置顶；长按文件夹或书签可拖动调整当前文件夹内的顺序
- 页面布局：工具按钮在上，路径「全部书签」紧贴列表第一项并随页面滚动吸附在顶栏下方；开启管理时路径和管理工具栏整体吸附
- 进入 / 返回文件夹：从顶部进入从第一项开始；返回父目录恢复父目录原来的滚动位置，子目录滚动互不影响
- 操作提示固定在顶栏上方居中显示，不占页面高度，提示出现不会让列表跳动
- 导出通用书签 HTML，保留文件夹层级和当前排序顺序，可再导入任意浏览器
- 视频直链：粘贴抖音 / 快手 / B 站分享文案，服务端只解析平台 CDN 地址，文件由浏览器直接下载（服务器零媒体流量）。支持视频、图文和封面地址；图文可勾选后打包 ZIP；直链过期可重新解析；长标题可展开查看并复制
- 解析服务状态检查、地址与 Token 设置、进度显示、中文错误提示、服务离线时的启动命令
- 完整下载入口：需要 1080P 合流、实况动图或抽音频时，页面提供 Android 完整版 App 下载入口
- 深色模式（跟随系统 / 手动切换）
- 顶部动作按钮高亮当前操作；手机端状态提示为带遮罩的居中弹窗
- PWA：可安装、离线可用

## 书签导入 / 导出

- 使用浏览器通用的 **Netscape Bookmark HTML**，Chrome、Edge、Firefox、Safari 都用这个格式导出和导入。
- 一次可以选多个 HTML 文件（最多 20 个，单个不超过 8 MB，合计不超过 24 MB），按选择顺序合并；跨文件的同名文件夹也会**递归合并**。
- 某个文件解析失败时，其余文件照常导入，提示里会说明有几个文件未能读取。
- 导入时在同一父级下遇到同名文件夹会**递归合并**：书签追加进已有文件夹，不会重复创建文件夹。
- 读取本地数据时也会自动合并旧版本可能已经留下的同名兄弟文件夹。
- 行内菜单：普通模式每行右侧的竖排三点按钮可打开「选择 / 修改 / 移动到… / 删除」，书签还有「复制链接」；「选择」会直接打开管理模式并选中这一项。
- 搜索：工具栏「搜索」在全部书签里匹配文件夹名、书签名和链接，文件夹结果排在书签前，每条结果下方显示所在路径；选中后点「跳转」进入对应文件夹（书签会滚动定位并高亮）。结果右侧三点菜单与列表一致，修改 / 移动 / 删除完成后仍回到原来的搜索结果并显示操作结果。
- 移动：目标选择是一棵默认全部展开的文件夹树，点文件夹行选中，底部显示完整目标路径；移动文件夹时它自己和子文件夹显示「不可选」。
- 回收站：删除的书签和文件夹先进入回收站，可以恢复、永久删除或清空。保留期限默认 30 天，可改为 1–365 天，只影响之后删除的条目；过期条目在应用启动、打开回收站或页面重新可见时自动清理。恢复时原文件夹不在了会回到「全部书签」，同名文件夹合并、同名同地址书签跳过。回收站和书签都只存在本机 localStorage，浏览器「清除网站数据」会把两者一起清掉。
- 多选：点「管理」进入管理模式，点击文件夹或书签行会切换勾选（不会进入文件夹或打开链接），也可以全选当前文件夹，再批量移动或批量删除；行内只有横排拖动把手。删除文件夹会连同里面的内容一起移到回收站，移动文件夹到已有同名文件夹时会合并。
- 管理工具栏：页面滚动时会和路径一起吸附在顶栏下方，随时可以全选、移动、删除或退出管理。
- 进入文件夹：从顶部进入从排序第一项开始；已经吸顶时进入会保持路径和管理工具栏吸附，内容很少的子文件夹也能保持；点面包屑返回父目录会恢复到离开时的画面，子目录滚动不影响父目录。
- 排序：工具栏的「排序」按钮默认按最新排序，也可以切换成最旧优先或名称顺序。文件夹和书签分别排序，文件夹始终在最前面；没有日期的条目排在最后。三种排序方式各自记住顺序，切换时不会互相覆盖。
- 新建 / 添加：新条目会立即按当前排序方式放到正确位置；手动拖动后的顺序刷新后仍会保留。
- 手动排序：管理模式开启时，长按文件夹或书签并上下拖动可以调整顺序；文件夹只在文件夹之间换位，书签只在书签之间换位。
- 导出的文件保留文件夹层级、当前排序方式下的文件夹/书签顺序和 `ADD_DATE` 时间，可直接导入任意浏览器。
- 重复判定：书签的 **地址和标题都相同**即视为重复；导入时弹窗列出重复项，可跳过或全部导入。
- 不保存网站图标和描述（浏览器重新导入后会自行获取图标）。
- `javascript:` 等特殊链接会原样保留在导出文件中，但页面上不会变成可点击链接。

## 视频直链（需要本机服务）

抖音 / 快手 / B 站直链由独立服务 `media-resolver` 解析，页面本身不直接访问平台。

1. 启动服务：

   ```bash
   cd /root/projects/chengyu
   pnpm start:api
   ```

   首次启动会打印 Token，并写入 `apps/services/data/token.txt`。

2. 打开首页「视频直链」，点「设置」，服务地址保持默认同源，只填 Token，保存。
3. 粘贴抖音、快手或 B 站分享文案（短链、长链、图文都可以）→ 获取直链 → 浏览器保存 / 打开。

- 支持抖音、快手和 B 站；B 站匿名直链最高 720p。1080P 合流需要用 Android 完整版 App。
- 去水印只使用平台返回的无水印源，不做像素擦除；拿不到干净源时明确失败。
- 链接只发到本机解析服务，或线上由同源 Worker 转发到云端解析服务；不接第三方解析 API。JSON 数据仍然只在浏览器里处理。书签默认只存本机，登录账号后可自愿开启云同步。
- 服务没启动时页面会提示启动命令，其他工具不受影响。
- Web 不保存下载历史，也不处理 Cookie、第三方兜底或文件名模板；平台 Cookie 只在 App 里加密同步。

## 账号（可选）

云端服务开启 `AUTH_ENABLED` 后，右上角出现登录入口。注册需要邀请码；在右上角「设置」里登录，并在同一弹窗的「数据同步」里开启书签同步；冲突时选择云端或本机覆盖。账号状态和同步细节见 [`docs/bookmarks.md`](docs/bookmarks.md) 与仓库根 [`docs/accounts-sync.md`](../../docs/accounts-sync.md)。

## 技术栈

- Vue 3 + TypeScript + Vite
- Vue Router（hash 模式）
- Pinia
- 手写 Service Worker + Web App Manifest（无额外依赖）
- lucide-vue-next 图标
- ESLint 10（flat config）+ Prettier 3
- Playwright（Chromium）做 UI 冒烟测试

## 本地开发

需要 Node.js 22.18+，推荐用 pnpm。

```bash
pnpm install
pnpm dev
```

打开终端里显示的地址（默认 `http://localhost:5173`）。

> 本机（OpenCode Mobile）网络对 Node 的 IPv6 连接不稳定。如果 `pnpm install` 卡住或超时，用：
>
> ```bash
> NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection" \
>   pnpm install --network-concurrency=1
> ```

## 构建

```bash
pnpm test
pnpm build
pnpm preview
```

产物在 `dist/`。

## 代码检查与格式化

```bash
pnpm lint          # ESLint
pnpm lint:fix      # ESLint 自动修复
pnpm format        # Prettier 写入
pnpm format:check  # 只检查，不改文件
```

配置在 `eslint.config.js`；Prettier 配置在仓库根的 `.prettierrc.json`。

## UI 冒烟测试（可选）

先安装一次 Chromium（约 320 MB，含 headless shell）：

```bash
pnpm exec playwright install chromium
```

然后：

```bash
pnpm build
pnpm smoke
```

`pnpm smoke` 会自动启动 `vite preview`（如果 4173 端口没有服务），用无头 Chromium 检查首页卡片和跳转、JSON 工具、书签导入和重复弹窗、多文件批量导入与部分失败提示、文件夹浏览与置顶、三种排序各自记忆、新建项按当前排序插入、管理模式下的勾选文件夹和书签/批量移动/批量删除/移动弹窗文件夹树与手机端高度/行内三点菜单上下弹出与复制链接/全局搜索与跳转/删除进回收站、恢复、永久删除、清空与过期清理/管理模式下点击切换勾选/管理工具栏和路径整体吸顶/桌面路径单独吸顶/顶栏悬浮提示不改变布局/进入短文件夹保持吸顶/返回父目录恢复位置/长按拖动、刷新后顺序保持、导出下载、持久化、主题切换、Service Worker、视频直链保存与 ZIP、服务离线提示和手机布局。截图保存在 `/tmp/opencode/`，不会进仓库。

想临时看页面截图或弹窗动效帧：

```bash
pnpm shot            # 截一张页面图
pnpm shot --frames   # 打开回收站，连续抓动效帧
```

截图保存在 `/tmp/opencode/`。脚本会自动启动预览服务，结束后关掉。

如果启动时报缺系统库：

```bash
pnpm exec playwright install-deps chromium
```

## 重新生成图标

图标由脚本生成（纯 Node，无额外依赖）：

```bash
pnpm icons
```

会生成：

- `public/icons/icon-192.png`
- `public/icons/icon-512.png`
- `public/icons/icon-maskable-512.png`
- `public/apple-touch-icon.png`

## 部署到 Cloudflare Pages（免费）

线上地址 <https://my-toolbox-dm8.pages.dev>，已配置自动部署：

1. `.github/workflows/deploy-web.yml` 已切换为构建并发布 Flutter Web（`apps/flutter`）；旧 Vue Web 冻结，不再随 push 自动发布。
2. 凭据用仓库 Secrets `CLOUDFLARE_API_TOKEN` / `CLOUDFLARE_ACCOUNT_ID`，不要写进仓库。
3. Pages 项目名 `my-toolbox`；`apps/flutter/web/_worker.js`（由本目录 `public/_worker.js` 复制）把 `/api/*` 和 `/health` 同源转发到 `RESOLVER_BASE_URL`（默认 Render），并保留 `/api/edge-redirect`。

仅在需要回滚旧 Vue Web 时手动构建并覆盖线上产物（会替换同源新前端）：

```bash
cd apps/web
pnpm build
wrangler pages deploy ./dist --project-name my-toolbox --branch main
```

> PWA 的 service worker 要求 HTTPS；`*.pages.dev` 默认满足。

## 安装到手机

### Android（Chrome / Edge）

打开站点 → 浏览器菜单 → **安装应用** / **添加到主屏幕**。

### iOS（必须用 Safari）

打开站点 → 底部 **分享** → **添加到主屏幕** → 添加。

iOS 16.4+ 且已添加到主屏幕的 PWA 支持推送；本项目暂未使用推送。

## 目录结构

```
apps/web/
├── public/
│   ├── favicon.svg
│   ├── apple-touch-icon.png
│   ├── manifest.webmanifest  # PWA 清单
│   ├── sw.js                 # 手写 service worker
│   ├── _headers              # Cloudflare Pages 缓存头
│   ├── _worker.js            # Pages 边缘函数：直链 302 转发 + 同源代理
│   └── icons/                # PWA 图标
├── scripts/
│   ├── generate-icons.mjs    # 图标生成脚本
│   ├── test-json.mjs         # JSON 工具函数测试
│   ├── test-bookmarks.mjs    # 书签解析 / 导出 / 去重测试
│   ├── test-sync.mjs         # 同步设置与文档形状测试
│   └── smoke.mjs             # Playwright UI 冒烟测试
├── src/
│   ├── components/
│   │   ├── AppDialog.vue     # 通用弹窗
│   │   ├── BookmarkTrash.vue # 回收站弹窗
│   │   └── DirectMediaPanel.vue # 直链结果与浏览器保存
│   ├── router/
│   ├── stores/
│   │   ├── auth.ts           # 云端账号与会话
│   │   ├── bookmark-sync.ts  # 书签云同步
│   │   ├── bookmarks.ts      # 书签树 + localStorage
│   │   ├── resolver.ts       # 服务地址 / Token / 画质
│   │   └── settings.ts       # 主题
│   ├── styles/
│   ├── utils/
│   │   ├── bookmarks.ts      # 重导出 @chengyu/core
│   │   ├── bookmark-sync.ts  # 重导出 @chengyu/core
│   │   ├── clipboard.ts      # 复制链接
│   │   ├── direct-download.ts # 直链 Blob / ZIP / 打开链接
│   │   ├── edge-redirect.ts  # 调 Pages 边缘函数代跟 302
│   │   ├── json.ts           # 重导出 @chengyu/core
│   │   ├── media.ts          # 重导出 @chengyu/media-core
│   │   ├── resolver-config.ts # 默认解析地址
│   │   └── trash.ts          # 重导出 @chengyu/core
│   ├── views/
│   │   ├── BookmarksView.vue # 书签管理页
│   │   ├── HomeView.vue      # 首页工具卡片
│   │   ├── JsonToolView.vue  # JSON 工具页
│   │   └── MediaView.vue     # 视频直链页
│   ├── site.ts               # 应用名、副标题
│   ├── tools.ts              # 工具注册表
│   ├── App.vue
│   └── main.ts
├── docs/
│   ├── architecture.md       # 启动、路由、PWA、主题、样式约定
│   ├── bookmarks.md          # 书签数据模型与全部规则
│   ├── json-tool.md          # JSON 校验器与页面行为
│   ├── media.md              # 视频直链、直链结果与隐私边界
│   └── testing.md            # 测试、冒烟、截图与验收
├── index.html
├── vite.config.ts
├── eslint.config.js
├── AGENTS.md
└── package.json
```

## Service Worker 策略

`public/sw.js` 很简单，够自用：

- 安装时预缓存应用壳（首页、manifest、图标）。
- 页面导航：网络优先，失败时回退到缓存的 `index.html`。
- 静态资源（JS/CSS/图片）：缓存优先，同时后台更新。
- 每次部署后首次在线打开会自动更新缓存。

没有用 Workbox，避免额外依赖和构建复杂度。

## 更多文档

面向开发者和 AI agent 的实现细节在 `docs/`：

- `docs/architecture.md`：启动流程、路由、加工具、PWA、主题和样式约定
- `docs/bookmarks.md`：书签数据模型、导入导出、排序记忆、拖动和批量操作
- `docs/json-tool.md`：JSON 校验器、草稿、动作按钮和状态提示
- `docs/media.md`：视频直链、浏览器保存、平台差异和隐私边界
- `docs/testing.md`：单元测试、UI 冒烟、截图和验收清单

AI agent 请先读根目录的 `AGENTS.md`。

## 后续加工具

工具注册表已经就绪，首页会根据注册表自动渲染卡片。加一个新工具：

1. 在 `src/views/` 新建工具页面（Vue 组件）。
2. 在 `src/tools.ts` 加一条 `{ id, name, summary, to, icon, tags }`。
3. 在 `src/router/index.ts` 加对应路由，继续用 `() => import(...)` 懒加载。
4. 在 `src/styles/main.css` 补该工具的样式。

这样首屏体积不会随工具数量增长。
