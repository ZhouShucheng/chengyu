# 平台能力矩阵

一份 UI 代码，但不是一份能力：平台差异全部收敛到 `lib/capabilities/`，`features` 只调接口。

**Android 最低 API 29（Android 10）**：Android 11+ 直接写所选公共下载目录（默认 `Download/chengyu/`）里的隐藏任务子目录 `.tbx-<taskId>/`（FUSE），完成时改名到下载目录；Android 10 首次下载申请旧存储权限，不可直写时回退 `MediaStore` 复制。
下载目录可用系统文件夹选择器改为 Download 内其他文件夹；通知渠道（26+）天然存在。

媒体下载存储通过平台中立的 `DownloadStorage` 接入：Android 使用公共 Download 直写 / `MediaStore` 回退，iOS 计划使用 App Documents（可暴露到「文件」App），Web 媒体由浏览器直接保存或新标签打开。共享层只保存相对文件夹名，不拼接 `Download/...` 路径或写 Android
文案。

## 1. 矩阵

Android 的 Phase 2–4 能力已落地；Web 能力层已实现并通过构建与单测（浏览器真机 / 设备验收待补），iOS 的「计划」项按 Phase 6 补。状态写 `已实现` / `计划` / `不支持` / `不启用`；详细行为、降级与限制从「详情」链接进入对应领域文档。

| 能力                                                                                                       | Android                  | iOS      | Web                          | 详情                                                  |
| ---------------------------------------------------------------------------------------------------------- | ------------------------ | -------- | ---------------------------- | ----------------------------------------------------- |
| 解析                                                                                                       | 已实现                   | 计划     | 已实现（同源 `/api/direct`） | [media.md](capabilities/media.md)                     |
| HTTP                                                                                                       | 已实现                   | 计划     | 已实现（浏览器 fetch）       | [media.md](capabilities/media.md)                     |
| 后台下载 / 断点续传                                                                                        | 已实现                   | 计划     | 不支持                       | [media.md](capabilities/media.md)                     |
| 分段下载（视频 / 音频）                                                                                    | 已实现                   | 计划     | 不支持                       | [media.md](capabilities/media.md)                     |
| 合流 / 抽轨                                                                                                | 已实现                   | 计划     | 不支持                       | [media.md](capabilities/media.md)                     |
| 保存到下载目录                                                                                             | 已实现                   | 计划     | 已实现（浏览器直接保存）     | [media.md](capabilities/media.md)                     |
| 下载历史回放                                                                                               | 已实现                   | 计划     | 不支持                       | [media.md](capabilities/media.md)                     |
| 本地视频库                                                                                                 | 已实现                   | 计划     | 不启用                       | [media.md](capabilities/media.md)                     |
| 公共视频播放器 / 视频 tab                                                                                  | 已实现                   | 计划     | 不启用                       | [video.md](video.md)                                  |
| 视频增强（手势 / HUD / 播放模式 / 音轨 / 字幕 / 滤镜 / 均衡器 / 解码器 / 章节 / 截图 / 后台播放 / 画中画） | 已实现（Android Media3） | 计划     | 不启用                       | [video.md](video.md)                                  |
| 在线视频源（红果短剧）                                                                                     | 已实现                   | 暂不开放 | 不启用                       | [video-online.md](video-online.md)                    |
| 公共音乐播放器 / 在线缓存 / 本地音乐库                                                                     | 已实现                   | 计划     | 不启用                       | [music.md](capabilities/music.md)                     |
| 在线推荐音源 / 歌词                                                                                        | 已实现                   | 计划     | 不启用                       | [music.md](capabilities/music.md)                     |
| 推荐歌单 / 榜单                                                                                            | 已实现                   | 计划     | 不启用                       | [music.md](capabilities/music.md)                     |
| 汽水 / QQ / 网易云 / B 站 / YouTube 音乐推荐与账号库                                                       | 已实现                   | 计划     | 不启用                       | [music-platforms.md](capabilities/music-platforms.md) |
| 仿汽水封面取色 / 音频焦点                                                                                  | 已实现                   | 计划     | 不启用                       | [music.md](capabilities/music.md)                     |
| 平台登录管理                                                                                               | 已实现                   | 计划     | 不支持（在线传输为桩）       | [account.md](capabilities/account.md)                 |
| 账号 / 书签 / Cookie 同步                                                                                  | 已实现                   | 计划     | 已实现（同源 Cookie 会话）   | [account.md](capabilities/account.md)                 |
| 凭据保险库                                                                                                 | 已实现                   | 计划     | 不支持安全存储时隐藏录入     | [account.md](capabilities/account.md)                 |
| 播放器系统手势 / 画中画                                                                                    | 已实现                   | 计划     | 不使用                       | [system.md](capabilities/system.md)                   |
| 下载目录选择 / 文件选择 / 分享导入                                                                         | 已实现                   | 计划     | 不启用                       | [system.md](capabilities/system.md)                   |
| 通知 / 本地 SQLite                                                                                         | 已实现                   | 计划     | 不支持 / 降级 JSON           | [system.md](capabilities/system.md)                   |
| 主题包字体 / 剪贴板 / 系统返回                                                                             | 已实现                   | 计划     | 按浏览器能力                 | [system.md](capabilities/system.md)                   |

## 2. 降级规则

UI **不按平台分叉**，按能力分叉：

```dart
if (!capabilities.merge.supported) {
  // 只显示「在新标签打开」，并说明原因
}
if (!capabilities.downloader.background) {
  // 提示「离开页面会中断，建议保持前台」
}
```

规则：

- 能力不可用时**隐藏或置灰**入口，不弹错误
- 降级必须给一句话原因，不能静默少一个按钮
- 同一页面在三端不能出现结构差异，只能出现入口差异

## 3. 详细文档

- 媒体：解析、下载、分段、合流、回放、本地视频库与下载存储行为 → [`capabilities/media.md`](capabilities/media.md)
- 音乐：播放器、在线缓存、推荐源、歌词、歌单 / 榜单、封面取色、本地音乐与音频焦点 → [`capabilities/music.md`](capabilities/music.md)
- 音乐平台：汽水 / QQ / 网易云 / B 站 / YouTube 推荐源与官方账号库 → [`capabilities/music-platforms.md`](capabilities/music-platforms.md)
- 账号：平台登录管理、凭据与同步 → [`capabilities/account.md`](capabilities/account.md)
- 系统：Web、权限、原生通道与系统能力 → [`capabilities/system.md`](capabilities/system.md)
- 接口签名与公共契约 → [`capabilities/interfaces.md`](capabilities/interfaces.md)
- 视频行为与布局 → [`video.md`](video.md)
