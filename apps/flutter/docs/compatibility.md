# Phase 0 兼容性结论（基线）

记录 Spike 的环境、已验证项和仍然存在的风险。这些是**历史基线**，当前阶段与剩余任务见 `plan.md`；能力是否可用以 `capabilities.md` 为准。

当前：Phase 4 基本完成；Android 自检三段（引擎 / 固定样本 / ffmpeg）已实现；golden 8 张。

## 环境

| 项           | 版本                                            |
| ------------ | ----------------------------------------------- |
| 宿主         | Android 手机上的 Ubuntu，aarch64                |
| Flutter      | 3.50.3（git tag 方式安装，官方无 arm64 压缩包） |
| Dart         | 3.14.3                                          |
| flutter_js   | 0.8.7                                           |
| parse bundle | 96.9 KB ESM / 103.6 KB IIFE（esbuild `es2022`） |

## 已验证

### 1. parse bundle 的可移植性

拆包统计：

```text
fetch( / require( / Buffer. / process.   0
crypto / TextEncoder / TextDecoder       0
setTimeout / clearTimeout                0
structuredClone                          0
URL(                                     26
AbortSignal                              2
```

结论：bundle 只依赖 `URL` 与 `signal.aborted`，网络、哈希、状态全部走注入的 `MediaHost`。**没有任何 WebView 专属 API。**

### 2. 浏览器引擎跑通（Spike A）

- 在 Flutter Web 构建里加载同一份 IIFE，调用 `parseInput`（B 站固定样本）
- 输出与 Node 侧 `parse-bundle.mjs` **逐字段一致**
- 产物：`video` + `audio（AAC_抽轨）` 两条 item，`platform=bilibili`

这证明「同一份 bundle 换引擎」这条路成立。

### 3. QuickJS 跑通（Spike A2 的前置）

用 `qjs`（2021-03-27）直接执行「手写 shim + parse bundle + 假宿主」：

- 修复前报 `UNSUPPORTED_PLATFORM`：QuickJS 没有 `URL`，`hostOf` 里的 `new URL` 抛错被吞掉
- 补齐 `assets/js/quickjs-shims.js`（URL / URLSearchParams / AbortSignal / AbortController）后，输出与 Node **逐字段一致**
- 检查脚本：`node scripts/check_quickjs.mjs`，CI 的 `quickjs` job 每次提交都跑

顺带确认了两件事：

- flutter_js 在 Linux 上用的是 `DynamicLibrary.process()`，`flutter test` 的进程里没有链接 QuickJS，**不能用 Linux 单测验证它**；所以用 `qjs` 做引擎关卡
- Android 的原生库是 JitPack AAR，不需要 NDK

### 4. 工具链

- `flutter analyze`：0 issue
- `flutter build web`：通过；`main.dart.js` 2.0 MB，gzip 后 **0.57 MB**（在预算内）
- 本机 `flutter run -d web-server` 可作为唯一预览方式

## 关键修正：Web 不做本地解析

浏览器直连 `api.bilibili.com` / 抖音 / 快手会被 CORS 拦掉（平台不返回 `Access-Control-Allow-Origin`），因此需要同源 `/api/direct` 代理。

因此：

- Web 的 `ParseEngine` 计划是 **HTTP 客户端**，调同源 `/api/direct`；当前仍是「不支持」桩，Phase 7 接入
- Android / iOS 才是本地引擎（QuickJS / JSC）
- 不再需要 `dart:js_interop` 加载 bundle，Web 产物也不会多出 100 KB 脚本

Spike A 的浏览器验证仍然有效：它证明 bundle 在非 Node 引擎下行为一致，但**不作为 Web 的生产实现**。

### 5. 视觉验证（Spike C）

headless Chromium 在本机跑 Flutter Web 会反复丢 WebGL 上下文（`CONTEXT_LOST_WEBGL`），截图全白，**浏览器截图这条路不可用**。改用 `flutter test` 的 golden：

- 软件光栅化，不需要 GPU / 浏览器，390×844、1x
- 字体用 `FontLoader` 显式加载（像素字体 + MaterialIcons，否则图标渲染成方框）
- 像素主题的观感：抖动底、2px 描边、角落括角、硬投影、点阵字、黄色强调色

正文字号 12px，取点阵字体的整数倍，保证像素字体清晰。

另外，Flutter 不认 woff2，像素字体需转成 ttf（589 KB → 4.0 MB，打进包约 +2 MB）。

## 解析桥（Phase 2）

`quickjs-host.js` 实现 `MediaHost`：`state` / 凭据 / 第三方配置在每次解析前注入，`now` 用 `Date.now()`，`hash` 同步回调 Dart，`request` 排队。

Dart 侧泵循环：`executePendingJob()` → 读 `__toolbox.status()` → `take()` 取队列 → `HttpClient` 发请求 → `settle(id, payload)` 回填 Promise，直到 `done`。取消时关闭 client，在途请求立刻失败。

验证分三层：

| 层   | 内容                                                           | 位置                                       |
| ---- | -------------------------------------------------------------- | ------------------------------------------ |
| 协议 | Node 模拟泵循环，固定样本，断言计划字段                        | `scripts/check_host_bridge.mjs`（CI）      |
| 网络 | 本地 `HttpServer`：头透传、Set-Cookie、跟随 / 手动重定向、超时 | `test/media/parse_transport_test.dart`     |
| 设备 | 设置页三段自检：引擎 + 固定样本完整链路 + ffmpeg               | `lib/capabilities/parse/self_test_io.dart` |

## 仍未验证

| 项                      | 为什么没验                                        | 计划         |
| ----------------------- | ------------------------------------------------- | ------------ |
| ~~QuickJS 执行 bundle~~ | 已用 `qjs` 验证（CI 每次提交）                    | 完成         |
| 异步桥真实网络          | 已实现并用固定样本在设备自检；真实平台回归待补    | Phase 2 真机 |
| ffmpeg 合流 / 抽轨      | 已实现（nativeLibraryDir 执行），设置页自检可验证 | 真机回归     |
| ~~像素主题渲染~~        | 已由 8 张 golden 覆盖                             | 完成         |

## 已知约束

1. **flutter_js 的 Android 原生库来自 JitPack AAR**（`com.github.fast-development.android-js-runtimes:fastdev-jsruntimes-quickjs:0.3.6`），不需要 NDK / CMake；代价是构建依赖 JitPack 可达。
2. QuickJS 没有 Web API，需要约 2 KB 手写 shim：`URL` / `URLSearchParams` / `AbortController` / `AbortSignal`。iOS 的 JSC 自带这些，无需 shim。
3. `host.state` / `host.hash` 是同步接口：
   - `state` 改为启动注入快照 + 结束回写
   - `hash` 走 flutter_js 的同步 JS→Dart 通道，复用 Dart `crypto`
   - **bundle 源码不改**
4. 官方 Flutter 没有 linux-arm64 安装包；本机是用 git tag + 局部 fetch 装的，升级时重复同一流程。
5. `flutter_js` 会带入 `http` / `sync_http` / `http_parser`（纯 Dart，体积可忽略），已在依赖白名单里说明。
6. `flutter_js` 的 `android/build.gradle` 把 Kotlin 固定为 1.8，与 AGP 给库模块的 Java 11 冲突；已在 `android/gradle.properties` 把 JVM target 校验降级为 warning（两者字节码都低于 App 的 17，运行时无影响）。
7. Android 最低支持 **API 29（Android 10）**；更老的系统不安装。Android 11+ 通过 FUSE 直写所选公共下载目录（默认 `Download/工具箱/`）里的 `.tbx-<taskId>/` 再改名；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制。

## 对当时计划的影响（已落实）

- Phase 0 的 Gate 需要拆成两段：**Web 侧已过**；native 侧（QuickJS + 异步桥 + ffmpeg）等 CI 与真机
- Phase 7（Web）的解析方案改为 `/api/direct`，不再实现浏览器内解析
- Phase 2 增加一项：Dart ↔ JS 异步桥（QuickJS shim 已在 Phase 0 完成）
- ffmpeg 不再继续裁剪；合流 / 抽轨走 `nativeLibraryDir/libffmpeg.so`，由设置页自检验证
- 主题渲染（Spike C）提前到 Phase 1 第一周，因为它决定视觉是否达标
