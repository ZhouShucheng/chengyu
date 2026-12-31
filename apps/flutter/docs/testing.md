# 测试与 CI

## 1. 层次

| 层          | 工具                                        | 覆盖                                                                     |
| ----------- | ------------------------------------------- | ------------------------------------------------------------------------ |
| 纯逻辑单测  | `dart test`                                 | 书签树、回收站、JSON、格式化、文件名模板、错误映射、任务队列 / 历史      |
| 解析内核    | `flutter test` + 设备自检                   | 五平台固定样本、直链探测、命名 / 计划映射、状态快照                      |
| Widget 测试 | `flutter test`                              | 交互、表单、降级分支                                                     |
| 原生纯逻辑  | JUnit（`./gradlew :app:testDebugUnitTest`） | 路径策略、`..` 拒绝、SAF 树 ID 解析、MIME 映射、Media3 滤镜 / 均衡器换算 |
| Golden      | `flutter test --update-goldens`             | 当前 83 张；新页面 / 主题按需增加                                        |
| 集成        | 真机 / CI APK（计划 `integration_test`）    | 解析 → 下载 → 合流 → 保存                                                |
| 体积        | CI 脚本                                     | APK / Web 产物体积预算                                                   |

当前 `flutter test` 共 1250 个测试；Android JVM 单测 15 个；服务端 `pnpm -C apps/services/media-resolver test` 共 215 个测试（共享包另含 `packages/media-core` 12 个与 `packages/contract` 6 个）。

## 2. Golden 基线

- 音乐播放器 3 张 golden 使用 0.1% 像素容差（`_TolerantGoldenComparator`）：黑胶唱片 / 唱臂 / 渐变光晕由 `CustomPainter` 绘制，arm64 本机与 x64 CI 的抗锯齿边缘会有极少量取整差异；mini 与其它页面仍逐像素比较。
- 当前：83 张（书签 / 设置 / 工具 / 首页 / 首页编辑态 / 侧边栏（含错峰折叠）/ 占位页 / 解析 / 解析结果视频版 / 解析结果图文版 / 解析结果可裁剪视频 / 选择视频画质弹层 / 推荐源分组动作表（来源 / 登录可选）/ 只下载其中一段弹窗 / 解析结果轮廓 / 下载任务 / 解析历史 / 媒体查看器 / 音乐播放器（像素深 /
  浅色 / 夜间）/ 音乐播放器·仿汽水音乐（像素深 / 浅色 / 夜间 / 空态 / 更多面板 / 倍速弹窗 / 推荐流 / 推荐流播放列表 / 封面取色与明暗方向渐变 / 日间主题封面氛围底）与仿汽水音乐 tab 播放键覆盖、tab 内更多面板盖住底栏、仿汽水 tab 普通播放器迷你条/ 在线推荐设置页 / 平台登录管理（全部 / 解析） /
  仿汽水歌词与全屏歌词面板 / 推荐歌单页（汽水 tab，含 B 站 / YouTube 平台 tab）/ 推荐歌单详情页 / 迷你播放条（像素深 / 浅色 / 夜间）/ 音乐首页（像素深 / 浅色 / 夜间，含「汽水音乐」第三个 tab、「QQ 音乐」第四个 tab、「网易云音乐」第五个 tab、「B 站」第六个 tab 与「YouTube」第七个
  tab）与 QQ 音乐 / 网易云音乐账号 tab/ 本地音乐 / 本地音乐（字母索引）/ 本地音乐（艺术家 / 专辑视图）/ 已下载音乐列表 / 视频首页（带返回键二级页）/ 视频竖向推荐流 / 视频竖向推荐流（底部栏与圆角画面）/ 视频更多面板（播放页签）/ 视频更多面板（工具页签）/ 视频更多面板（倍速气泡）/ 视频收藏列表 / 整剧完整级 / 整剧精简级 / 整剧全清 / 整剧更多面板（清晰度与清屏三档）/
  整剧全屏控件 / 整剧横屏全屏 / 整剧长按进度条预览 / 整剧滤镜面板 / 视频字幕浮层（大字号底块） / 播放器设置页 / 播放器 HUD 编排面板 / 本地视频库 / 自定义动画 / 特殊位置动画 / 拼装编辑页 / 主题色面板 / 轻提示原子组件），在 `test/golden/goldens/`
- 4 套内置主题已落地；页面 golden 仍以像素（深）为主，音乐播放器（经典 + 仿汽水）、迷你播放条与音乐首页额外覆盖浅色 / 夜间；浅色 / 深色 golden 在测试里把 FusionPixel 同时注册为 `sans-serif` 以检查布局与配色，真机仍用系统字体
- 字体必须用 `FontLoader` 显式加载，否则图标和点阵字都会退化成方框
- 本机没有 GPU，headless Chromium 跑 Flutter Web 会丢 WebGL 上下文并回退 CPU 渲染，只用于 Playwright 功能冒烟，不用于像素对比；视觉基线一律走 golden
- 页面 golden 固定 `390×844`（视频播放器横屏用 `844×390`）；主题色面板用 `390×2400` 展示全部分级行；`devicePixelRatio: 1`，固定字体加载完成后再截；统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧
- 对比阈值：像素差异 ≤ 0.1% 视为抗锯齿噪声
- 更新流程：`flutter test --update-goldens` → **人工看图** → 提交

## 3. 测试与真实平台解耦

- 下载器与 `IoParseTransport` 单测用本地 `HttpServer`（支持 Range / 重定向 / Set-Cookie），不依赖平台。
- 单测只用固定 HTML / JSON 样本；真实链接验证手工做，不进常规测试。
- 设置页「运行解析自检」在设备上跑三段：Dart 解析器 / 命名 / md5、固定样本解析链路（`ParseTransport` 注入，不访问外网）与 ffmpeg 原生执行（`-version`）。
- 设计系统护栏 `test/widgets/design_system_test.dart` 静态扫描页面 / 组件，禁止写死视觉值与页面自拼 `Scaffold`，并校验 UI 分层依赖方向。

详细测试覆盖按领域拆分：

- [`testing/core.md`](testing/core.md)：首页、设计系统、主题、动画、书签 / JSON、账号、Web、原生通道与测试基础设施
- [`testing/media.md`](testing/media.md)：解析、下载、任务历史、分段、媒体结果卡、视频播放器与本地视频库
- [`testing/music.md`](testing/music.md)：公共音乐播放器、本地音乐、音乐首页与搜索
- [`testing/music-sources.md`](testing/music-sources.md)：汽水 / QQ / 网易云在线推荐源、歌词与音乐主题
- [`testing/music-accounts.md`](testing/music-accounts.md)：推荐歌单 / 榜单、B 站 / YouTube 与各平台账号库

## 4. CI

`.github/workflows/flutter.yml`，三个 job：

| Job       | Runner | 内容                                                                                                                                                                                    |
| --------- | ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `quality` | Linux  | `dart format --set-exit-if-changed`、`flutter analyze`、`flutter test`、`flutter build web --release --no-web-resources-cdn`（共享层护栏 + 本地 CanvasKit）                             |
| `ffmpeg`  | Linux  | NDK 交叉编译 ffmpeg（默认组件），按 `version.txt + configure.args + build.sh` 哈希缓存，上传产物                                                                                        |
| `apk`     | Linux  | 依赖 `ffmpeg`，JDK 17 + Android SDK，`flutter build apk --release --split-per-abi` 后跑 `./gradlew :app:testDebugUnitTest`（Flutter 构建会补齐未入库的 gradle wrapper），打印并上传 APK |

Trigger：push 到 `main` / `feat/flutter-rewrite`，以及改了 `apps/flutter`、`media-resolver`、`contract` 的 PR。

要点：

- Flutter 客户端解析器是纯 Dart，解析测试直接跑在 `flutter test` 与设备自检里，不需要 JS 引擎或 bundle 同步步骤
- Android 原生 JVM 单测在 `apk` job 里跑，只加 `testImplementation`（JUnit），不增加 APK 体积；涉及 Android 框架的通道流程仍靠真机验收
- iOS 构建需要 macOS runner，等 Phase 6 再加，不跑每次提交

本机不跑 Gradle。APK 从 CI 下载；签名固定为仓库内 `android/app/debug.keystore`，后续版本可直接覆盖安装。

Web 发布工作流 `.github/workflows/deploy-web.yml` 在 push `main` 且改动 `apps/flutter/**` 或手动触发时跑 format / analyze / test / `flutter build web --release --no-web-resources-cdn`，打印
`main.dart.js` 与 `canvaskit.wasm` 的 gzip 体积后首次自动创建并部署到 Cloudflare Pages 项目 `chengyu`；同源 `/api/*` 与 `/api/edge-redirect` 由 `apps/flutter/web/_worker.js` 提供。

## 5. 体积检查

```text
apk  各 ABI  每次报告；不设硬上限，单次 +5 MB 或较上一版 +20% 要说明原因
web  gzip   ≤ 2 MB（首屏观察线）
```

Web 超预算仍视为问题：先砍功能，不靠加包解决。当前为支持离线 PWA 使用本地 CanvasKit，Flutter 引擎基线（`main.dart.js` + `canvaskit.wasm`）的 gzip 体积高于 2 MB 观察线，CI 会打印实测值，改动 Web 依赖或渲染配置时需说明变化原因。

## 6. 真机验收

每个 Phase 收尾在 Android 真机走一遍：

- 覆盖安装，数据保留
- 设置 → 诊断 → 「运行解析自检」三段都通过（Dart 解析器、固定样本解析链路、ffmpeg）
- 五个平台各一条视频链接与图文链接：解析 → 下载 → 合流 / 抽轨 → 保存
- 下载时切后台 / 锁屏，通知仍更新；暂停后杀进程，重开能继续
- 解析设置：默认画质（只决定初始视频档位，结果卡可改选；视频 / 音频下载项各自勾选，音频下载项默认不勾选但勾选视频时带音轨）、文件名模板、B 站 Cookie（验证 DASH 合流与多音轨 / 多档位）、第三方兜底开关
- 书签：单选 / 多选文件导入、从文件管理器分享 HTML 到成屿（冷启动与已运行切回）、顶部「更多」/ 导入来源 / 单条「更多操作」就近弹出、系统返回逐级回退目录、搜索、批量移动 / 删除、回收站恢复、拖拽排序
- 系统返回：首页 / 书签 / 工具 / 设置根页面第一次返回提示、第二次滑回桌面（任务切后台且状态保留），浮层 / 对话框 / 设置子页保持正常单次返回，切换标签后重新确认
- 解析结果卡：剪刀打开「只下载其中一段」→ 输入起止时间 → 下载这一段；确认只下载片段字节（任务卡显示片段范围、文件名带 `_片段_` 后缀），服务器不支持 Range 时观察回退完整下载后裁剪的警告，图片 / 封面不受影响
- 主题：导入 `.tooltheme` → 覆盖 → 导出 → 删除；像素深 / 浅切换
- 账号：登录、书签同步、冲突方向、Cookie 上传 / 拉取
- 视频播放增强（Android Media3）：切到多音轨视频验证自动 / 手动音轨；挂载 SRT / ASS / VTT 字幕验证自动选中、三档字号与描边 / 底块样式、扩展颜色 / 描边 / 阴影 / 偏移 / 缩放 / 粗体、延迟 / 速度校准、编码探测（UTF-8 / UTF-16 / GB18030 / Big5）与手动覆盖、字体库导入 / 选择 / 删除与重启恢复、关闭隐藏；调节滤镜滑杆（亮度 / 对比度 / 饱和度 / 色相 / 伽马 / 锐化）、内置与自定义预设、均衡器预设与频段 / 自定义预设；切换自动 / 硬件 / 软件解码器验证进度保留；测试本地 MP4 / MKV 章节面板与进度条刻度、在线流隐藏章节；测试截图应用当前滤镜并保存到下载目录、在线流提示不支持；测试后台播放开关、通知栏播放 / 暂停 / 停止与切后台不暂停、关闭后切后台暂停；测试手势双击三区配置与秒数、长按横向无级变速松手恢复、HUD 四槽移动 / 隐藏 / 快捷触发、播放模式四态与 A-B 循环、设置备份导出 / 导入 / 重置；进入画中画验证小窗隐藏控件且继续播放、切后台不暂停、退出恢复控件；不支持的设备隐藏画中画入口且均衡器面板给出提示；在线字幕仅在用户点击搜索后请求 OpenSubtitles / 自定义源，验证密钥在保险库、HTTPS 与同源限制、下载后挂载并清理
- 原生通道回归：
  - `chengyu/files`：SAF 文件夹选择器选 Download 内目录 / 选 Download 外目录 / 取消；文件选择器选 JSON / HTML / 主题包，书签支持一次多选多个 HTML；取消返回空；其他 App 分享 HTML 到成屿可消费一次；下载历史回放：已完成的视频、独立音频、多图与封面任务点击进入查看器，验证播放 /
    暂停 / 拖动 / 全屏 / 切后台暂停 / 图片翻页缩放，删除或移动已保存文件后提示可重试，旧历史记录不显示播放入口，Android 10 回退 MediaStore 时可正常回放 content URI
  - 存储：Android 10 首次下载权限弹窗（允许 / 拒绝各一次）、legacy 模式写入、Android 11+ FUSE 直写并在同目录把 `.tbx-<taskId>/` 成品改名发布、MediaStore 带子目录回退复制、启动清理孤儿 `.tbx-` 目录
  - `chengyu/notify`：通知权限、后台上传通知进度、完成 / 失败通知、点开系统「下载」、停止前台服务
  - `chengyu/app`：Android 根页面首次系统返回提示、第二次回到桌面且进程与页面状态保留
  - `chengyu/vault`：保存平台 Cookie → 杀进程重开仍可读取 → 删除；卸载 / 清除数据后按空处理
  - `chengyu/ffmpeg`：设置页自检 `-version`、DASH 合流、无损抽轨、只下载其中一段（代理 Range 读取 + `-c copy` 裁剪、不支持 Range 时回退完整下载后裁剪、非回环 URL 被拒绝）

## 7. 文档

每个 Phase 结束更新一次本文与 `plan.md` 的阶段状态，记录当前能力，不写变更日志。
