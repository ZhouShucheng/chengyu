# 平台登录与账号库

返回 [`README.md`](README.md)。平台登录使用通用 `PlatformLoginProvider` / `PlatformLoginController` 与本机凭据保险库，账号库数据仅会话内存缓存；各平台具体协议、权益边界与账号库行为见：

- 汽水音乐：[`platforms/soda.md`](platforms/soda.md)
- QQ 音乐：[`platforms/qq.md`](platforms/qq.md)
- 网易云音乐：[`platforms/netease.md`](platforms/netease.md)
- B 站：[`platforms/bilibili.md`](platforms/bilibili.md)
- YouTube：[`platforms/youtube.md`](platforms/youtube.md)

## 平台登录管理（可选）

扫码登录与平台账号管理是公共能力，不绑定推荐源或音乐播放器：

- 能力层：`lib/capabilities/platform_login/` 定义通用的 `PlatformLoginProvider`（二维码创建 / 状态轮询 / 资料读取 / 凭据格式校验）、`PlatformQrLogin` / `PlatformQrStatus` / `PlatformAccountProfile`、二维码图片 data
  URL 解码与 `PlatformLoginRegistry`；具体平台实现在 `providers/<id>/`，当前已接入 `providers/soda/`（汽水音乐 / 抖音开放平台车机 OAuth，含纯 Dart P-256 ECDSA / PKCS#10 CSR / ticket-guard 签名工具
  `soda_car_crypto.dart`）、`providers/qq/`（QQ 音乐 / QQ 扫码 + OAuth code 换音乐登录态）与 `providers/netease/`（网易云音乐 / 新版 PC 协议 eapi 扫码 + 本地二维码 PNG + 账号资料 + 粘贴 Cookie 兜底，不新增原生依赖）。
- 通用界面与控制器：`lib/features/platform_login/` 提供 `PlatformLoginController`、通用扫码弹窗（`qr_login_dialog.dart`）、设置页「平台登录管理」子页（`platform_login_page.dart`）与解析平台 Cookie
  卡片（`platform_cookie_panel.dart`）。平台登录提供方带 `PlatformLoginCategory`（`parse` / `music`），登录管理页按它分 Tab 展示；可选的 `PlatformManualLoginProvider` 让支持手动凭据的平台在扫码弹窗里显示「粘贴 Cookie 登录」兜底入口（当前网易云与
  B 站实现），输入经校验后写入同一保险库。
- 设置入口：设置 tab「平台登录管理」顶部提供「全部 / 解析 / 音乐」三个 Tab（默认「全部」）；「全部」显示全部登录账号与解析平台 Cookie，「解析」显示抖音 / 快手 / B 站平台 Cookie（以及后续解析类登录），「音乐」显示汽水音乐、QQ 音乐、网易云音乐与 B 站登录卡（以及后续音乐类登录）。账号卡显示昵称 / 账号 ID /
  会员标记，可扫码登录、刷新资料、确认退出，已登录时「刷新资料」与「退出登录」固定同一行；Cookie 卡以密文输入保存 / 清除，已保存的值不回显，仍使用原保险库键与 `MediaSettingsStore` 读写，同步与备份不受影响。设置→解析页只保留默认画质、文件名模板与第三方解析兜底。
- 源相关第二入口：仿汽水「推荐源」面板顶部为「推荐源 / 登录可选」两个 tab（`PixelSegmented`，默认停在「推荐源」，切换 tab 不关闭面板）：「推荐源」tab 只列来源（本地 / 汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / 自定义授权音源，当前项标「（当前）」），「登录可选」tab 列汽水 / QQ 音乐 / 网易云音乐
  / B 站账号行，行名与来源名一致、右侧显示「未登录」或已登录昵称，未登录点击扫码登录、已登录点击进入平台登录管理页；「在线推荐」设置页选中内置在线源时显示对应账号（可选）区块（扫码登录 / 账号管理 / 退出登录）。仿汽水「更多」面板顶部圆形操作按钮固定 4 列 × 2 行（推荐源 / 加歌单 / 倍速 / 曲目信息 / 播放模式 / 定时关闭 / 下载 / 少推荐，倍速按钮显示当前倍速），仿汽水与经典模式底部均不再提供「关闭播放」；
  界面名称统一为「汽水音乐」，账号数据全平台通用同步，仅接口调用来自车机开放平台。
- 扫码与换票：`GET https://open.douyin.com/oauth/get_qrcode/`（`aid=1128` 与车机 `client_key` / `signature` / `app_identity` 等固定参数）返回 `data.token` 与 `data.qrcode` PNG，二维码内容为
  `aweme://authorizedy?...` 深链，抖音 App 可直接扫码确认；`GET /oauth/check_qrcode/` 每 2 秒查询状态（`new` / `scanned` / `confirmed` / `expired` / `refused`），确认后带 `code` 调
  `GET https://open.qishui.com/api/luna/v1/platform/access/code/get/` 取 `access_code` / `open_id`；用本机新生成的 P-256 密钥与 PKCS#10 CSR 调
  `POST https://open-client.douyin.com/passport/open/get_access_ticket/` 换取 `bd-ticket-guard-server-data`（ticket / ts_sign / client_cert）；再以 ticket-guard 签名头调用
  `POST https://open.douyin.com/api/luna/v1/platform/me/info/` 读取账号资料。**2 秒是查询扫码状态，不会刷新二维码**；二维码有效期约 5 分钟，可截图后切到抖音 App 扫码；切后台暂停轮询、回前台立即查询一次；过期显示「二维码已过期」与手动「刷新二维码」按钮，不自动刷新；
  关闭弹窗停止轮询并清理临时二维码状态。
- 安全存储与续期：车机登录凭据（`ticket` / 本机 P-256 私钥 `guardKey` / `guardCert` / `guardTsSign` / `accessCode` / `openId` / `userId` / `deviceId` / `expiresAt`）与最近账号资料以 JSON 存入 `CredentialVault`
  的 `platform_login:soda`，不写 `media-settings.json`，并从平台解析 Cookie 映射中排除；不打印、不回显、不拼进 URL；临近过期（小于 1 小时）刷新资料时用 `access/code/refresh/` + 旧 `guardCert` 换票；登录失效或旧版不兼容凭据在初始化 / 刷新时清理并恢复未登录。
  保险库不支持的平台禁用登录并提示「当前平台不支持安全保存登录状态」。
- 登录态使用：`PlatformLoginController` 同时注入设置页、推荐源面板、在线推荐设置页、`MusicRecommendationController` 与各平台账号库控制器；汽水推荐源通过 `sodaCredential` 只在车机 `feed/song-tab` 请求的 `common_params.user_id` 中附带账号标识；
  车机官方账号库（统一音乐页「我的」tab 平台歌单区「汽水音乐」与播放页收藏 / 歌单同步）使用同一登录凭据与 `common_params.user_id`，凭据共享模型在 `soda_car_credential.dart`，`refreshProfile(..., forceRefresh: true)` 可强制换票重试一次。播放地址解析始终走匿名公开 H5 SEO
  / Web `track_v2`，不带 Cookie / 登录凭据、不调用 App 整曲接口、不移植解密。网易云音乐通过 `neteaseCredential` / `neteaseCredentialProvider` 将登录凭据注入推荐源，账号库与播放解析共用 `platform_login:netease`；QQ 音乐通过
  `qqCredential` / `qqCredentialProvider` 注入。退出登录移除保险库键、清空账号库内存缓存并恢复匿名推荐；登录后进入推荐流或点「换一批」时使用新登录态。
