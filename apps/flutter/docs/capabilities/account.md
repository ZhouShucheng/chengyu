# 账号、登录与同步能力

平台登录管理、凭据保存与账号 / 书签同步。音乐平台账号库细节见 [`music.md`](music.md) 与 [`../music-recommendation.md`](../music-recommendation.md)。

## 平台登录管理

- **Android**：已实现：通用 `PlatformLoginProvider` / `PlatformLoginCategory` / `PlatformLoginRegistry` 与 `PlatformLoginController`；设置 tab「平台登录管理」子页顶部「全部 / 解析 / 音乐」三个 Tab，统一查看平台登录账号与解析平台
  Cookie：当前「汽水音乐」登录卡归入全部 / 音乐，抖音 / 快手 / B 站平台 Cookie 从设置→解析移到这里并归入全部 / 解析；账号卡显示昵称 / 账号 ID / 会员标记，可扫码登录 / 刷新资料 / 退出（刷新与退出同一行），Cookie 卡可密文保存 / 清除且沿用原保险库键与同步；
  仿汽水「推荐源」面板账号状态行与「在线推荐」设置页汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube 账号区块为第二入口；二维码为服务端下发 PNG（`aweme://authorizedy?...` 深链），2 秒轮询只查状态不刷新二维码，有效期约 5 分钟可截图，过期手动刷新，后台暂停恢复；车机 OAuth 凭据（ticket
  / P-256 guard 私钥与证书 / access_code / open_id / userId）仅存 `CredentialVault` 的 `platform_login:soda` 并排除出解析 Cookie，登录态用于车机推荐流 `user_id` 与官方账号库（收藏 / 歌单读写），播放解析保持匿名
- **iOS**：计划：同一接口接其他平台
- **Web**：不支持（在线传输为桩）
- **降级 / 备注**：保险库不支持时禁用登录并隐藏 Cookie 输入；不打印 / 不回显登录态，不移植签名器、VIP 整曲或解密；新增 QQ 音乐 QQ 扫码登录卡（`platform_login:qq`，官方 `xlogin` + `xui.ptlogin2.qq.com/ssl` 通道 QQ 扫码 → `check_sig` /
  `login_jump` → OAuth code → QQ 音乐 musickey，过期手动刷新），与汽水音乐同归全部 / 音乐；新增网易云音乐扫码登录卡（`platform_login:netease`，新版 PC 协议 eapi `type=5` 获取 `unikey` + 客户端本地生成 `scanlogin` 二维码 PNG + 账号资料，
  风控码给出明确提示并支持「粘贴 Cookie 登录」兜底，过期重新扫码），归入全部 / 音乐；新增 YouTube 手动登录卡（`platform_login:youtube`，仅粘贴含 `SAPISID` 的浏览器 Cookie，校验 `account/account_menu` 并读取频道资料），归入全部 / 音乐

## 凭据

- **Android**：已实现：AndroidKeyStore AES-GCM
- **iOS**：计划：Keychain
- **Web**：不提供（隐藏录入）
- **降级 / 备注**：提示当前平台不支持安全存储

## 账号 / 同步

- **Android**：已实现：Bearer + 书签 / Cookie
- **iOS**：计划：Bearer
- **Web**：已实现：同源 HttpOnly Cookie
- **降级 / 备注**：Web 仅书签同步；平台 Cookie 同步仅 App
