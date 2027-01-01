# 音乐推荐与播放

统一音乐页「推荐」tab 的推荐流默认使用**本地**（本地音乐库 + 已下载音频合并去重），顶部居中当前来源文字可点击切换为内置汽水 / QQ 音乐 / 网易云音乐 / B 站 / YouTube 公开推荐或自定义授权音源；切换后持久化。各平台具体边界如下：

- **汽水音乐**：默认匿名读取官方推荐流，可选车机 OAuth 扫码登录；播放解析保持匿名，不包含签名器、VIP 整曲或音频解密。见 [`platforms/soda.md`](platforms/soda.md)。
- **QQ 音乐**：匿名推荐池与公开歌词，免费歌曲完整播放，会员 / 无权限回退公开 60 秒试听并标记「试听」；可选 QQ 扫码登录与账号库。见 [`platforms/qq.md`](platforms/qq.md)。
- **网易云音乐**：匿名每日推荐 / 新歌 / 榜单混合，免费歌曲完整播放，会员回退公开 30 秒试听；可选新版 PC 扫码或粘贴 Cookie 登录。见 [`platforms/netease.md`](platforms/netease.md)。
- **B 站**：匿名音乐区排行 + 最新 + 相关推荐混合，视频当一首歌，播放公开 `playurl` 最高 DASH 纯音频流；不提供试听与歌词。见 [`platforms/bilibili.md`](platforms/bilibili.md)。
- **YouTube**：匿名主题搜索 + 相关推荐 + 榜单混合，视频当一首歌，优先 AAC / Opus，支持 HLS 与签名服务；不提供试听与歌词。见 [`platforms/youtube.md`](platforms/youtube.md)。

## 文档

- [`recommendation.md`](recommendation.md)：推荐源目录与扩展约定、本地推荐源、自定义授权音源、统一音乐页推荐歌单与榜单
- [`player.md`](player.md)：全部推荐源共用的播放器行为、最近播放与在线缓存
- [`accounts.md`](accounts.md)：平台登录管理与账号库入口
- [`platforms/`](platforms/)：各平台推荐源与账号库细节
- 相关实现入口：

- 本地推荐源实现：`lib/capabilities/music_feed/sources/local/`
- 内置汽水源实现：`lib/capabilities/music_feed/sources/soda/`
- 内置 QQ 音乐源实现：`lib/capabilities/music_feed/sources/qq/`
- 内置网易云音乐源实现：`lib/capabilities/music_feed/sources/netease/`
- 自定义授权源实现：`lib/capabilities/music_feed/sources/custom/`
- 共享网络 / 分页 / 校验：`lib/capabilities/music_feed/shared/` 与 `music_feed_http*.dart`
- 封面图片 provider：`lib/capabilities/music_artwork/`（IO 用 `headers.set` 覆盖默认 UA，Web 委托 `NetworkImage`）
- 音源注册表：`lib/capabilities/music_feed/music_feed_registry.dart`
- 控制器：`lib/features/music/session/music_recommendation_controller.dart`
- 公共平台登录：`lib/capabilities/platform_login/` 与 `lib/features/platform_login/`

## 合规边界

客户端默认只请求公开匿名数据或平台允许的试听片段；用户主动扫码登录时只保存对应平台登录凭据到本机保险库：汽水音乐仅在官方推荐流与账号库请求中附带账号标识且播放解析保持匿名；QQ 音乐匿名播放只请求公开 vkey / 公开试听片段且不携带 Cookie，登录后的凭据仅用于账号权益内播放地址、账号库与用户主动触发的账号写请求，账号写请求使用纯 Dart 的 QQ
网页请求签名（zzc）与 ag-1 请求加密，不用于音频解密；网易云音乐匿名推荐与歌词不携带 Cookie / 登录态，未登录播放只附带静态客户端参数 `os=pc; appver=8.9.70`（非账号 Cookie），登录后的凭据仅用于账号权益内普通播放接口、账号库与用户主动触发的账号读写请求，登录请求使用纯 Dart eapi（AES-128-ECB

- MD5 digest）请求加密、账号读写使用纯 Dart weapi（AES-128-CBC + RSA）请求加密并附带现代 Web 身份（`os=web` + 浏览器设备字段），均不用于音频解密；不读取或保存平台解析 Cookie，不调用特殊 VIP 整曲接口，不破解 DRM / 加密音频。自定义授权音源由用户按合法授权部署，
  客户端只连接配置的服务地址并播放其返回的合法地址。

## 参考与许可边界

内置汽水公开推荐与车机 OAuth 的接口行为参考了开源项目 `guowenye/qishui-api`、`guohuiyuan/music-lib` 与 `qishui-music-api` 的公开接口部分，但客户端是独立编写的 Dart 实现，未复制其源码、加密模块或签名桥接代码，也不依赖 AGPL 组件。若后续要使用其代码或新增其他平台实现，
仍遵守项目「只读公开匿名数据、不绕过登录 / 付费 / DRM」的边界。
