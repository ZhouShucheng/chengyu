# 在线推荐音源契约

仿汽水音乐的推荐流只连接用户配置的**授权在线推荐音源**。客户端不内置汽水音乐或其他平台的非官方抓取、登录签名或音频解密；没有配置音源时不会发起任何推荐请求，空态仍给本地音乐 / 已下载音乐入口。

JSON Schema 见 `packages/contract/schema/music-recommendation.schema.json`，客户端实现在 `lib/capabilities/music_feed/` 与 `lib/features/music/session/music_recommendation_controller.dart`。

## 配置

设置 →「在线推荐」：

- 开关：启用 / 关闭在线推荐；
- 服务地址：`https://` 开头；本机联调允许 `http://localhost` / `http://127.0.0.1`；
- 访问 Token：只保存在本机凭据保险库，不写明文设置文件、不回显、不进日志；
- 「测试连接」用一页 `limit=1` 的推荐请求验证地址与 Token；
- 「清除配置」同时关闭开关并删除服务地址与 Token。

未配置或平台不支持安全保存 Token 时，仿汽水音乐 tab 保留本地空态，不发起网络请求。

## 鉴权

所有请求都带：

```http
Authorization: Bearer <token>
Accept: application/json
```

推荐与播放地址接口均返回 `application/json`。客户端不打印完整 Token、播放地址或带签名的请求头。

## 推荐列表

`POST {baseUrl}/v1/recommendations`

请求（JSON）：

```json
{
  "cursor": "上一页返回的 nextCursor，可为空",
  "limit": 20,
  "excludeIds": ["已经拿到过的歌曲 id"],
  "recentTrackIds": ["最近在播放的歌曲 id"],
  "likedTrackIds": []
}
```

`limit` 夹在 1–50，客户端固定请求 20；`excludeIds` 最多 200 个，`recentTrackIds` / `likedTrackIds` 最多 100 个。第一页不传 `cursor`。

响应（JSON）：

```json
{
  "items": [
    {
      "id": "track-id",
      "title": "歌名",
      "artist": "作者",
      "album": "专辑，可选",
      "durationMs": 210000,
      "coverUrl": "https://cdn.example.com/cover.jpg",
      "streamUrl": "https://cdn.example.com/song.mp3",
      "source": "汽水音乐",
      "expiresAt": "2026-12-20T12:00:00Z",
      "headers": {
        "Referer": "https://music.example.com/"
      }
    }
  ],
  "nextCursor": "下一页游标或 null",
  "hasMore": true
}
```

字段规则：

- `id` / `title` / `artist` / `streamUrl` 必填；`source` 缺省显示「在线推荐」；
- `streamUrl` 与 `coverUrl` 必须是 `https://`（本机联调可 `http://localhost` / `127.0.0.1`），拒绝 `file` / `javascript` 等地址；
- `headers` 可选，最多 32 项，键值不能包含换行；只由播放引擎附加到音频请求；
- `expiresAt` 为可选的 ISO-8601 时间；过期前 30 秒或打开失败时客户端刷新播放地址；
- `hasMore` 为 false 或 `items` 为空时停止预取，并在末页显示「没有更多推荐了」；`nextCursor` 不是必需，但服务端应按游标稳定分页。

## 播放地址刷新

`POST {baseUrl}/v1/tracks/{id}/playback`（`id` 做 URL 编码）

响应：

```json
{
  "streamUrl": "https://cdn.example.com/fresh.mp3",
  "expiresAt": "2026-12-20T13:00:00Z",
  "headers": {
    "Referer": "https://music.example.com/"
  }
}
```

打开已过期地址、或首次打开失败时刷新一次再重试；仍失败显示「播放失败，请稍后重试」并保留重试按钮。推荐歌曲不下载、不写入已下载历史、最近播放或本地会话快照；播放进度只保留在当前会话。

## 播放器行为

- 进入仿汽水音乐「音乐」tab 时，若当前没有歌曲且音源已启用，自动加载首批推荐；
- 右上角「为你推荐」入口可拉取新一批推荐并替换当前队列（已有本地歌曲播放时需用户主动点击；空态也有「为你推荐」按钮）；
- 上下滑切换推荐歌曲，距离队尾还剩 3 首时自动预取下一页并追加到队尾，不打断当前播放；
- 预取失败不打断当前播放，在末尾曲目提示「… · 点按重试」；重试成功后继续追加并清除提示；
- 推荐流固定顺序播放，不循环回绕，更多面板的播放模式按钮不会打乱推荐队列；切回本地歌曲后恢复本地队列的播放模式；
- 推荐曲目的信息弹窗展示标题 / 作者 / 专辑（如有）/ 平台 / 时长，不显示本地文件名。

## 服务端部署提示

- 使用 HTTPS；如果只在 Flutter Android / iOS 使用，音频地址可带防盗链请求头；若要支持 Web，封面与音频地址需返回允许本站点的 CORS 头；
- 服务端按合法授权提供歌曲元数据与可播放地址；客户端不代理媒体字节，只消费返回的流地址；
- 返回的错误使用 HTTP 状态码：401 / 403 提示检查 Token，404 提示检查地址，429 提示稍后重试，5xx 提示服务暂时不可用。
