# schema

- `media-plan.schema.json`：`MediaPlan` 的 JSON Schema（draft-07）。
- `music-recommendation.schema.json`：自定义授权在线推荐音源契约（推荐请求 / 响应、播放地址刷新、可选 `streamUrl` / `preview`），说明见 `apps/flutter/docs/music-recommendation.md`；内置汽水公开推荐由客户端本地 Dart 音源实现，不依赖此服务。客户端不包含 Cookie、签名器、VIP 整曲或音频解密。
- 校验统一走 `packages/contract/src/validate.ts` 的 `validateMediaPlan`；服务端映射测试与 `media-core` 客户端示例共用，不在调用方另配 Ajv。

改字段时同步更新 `packages/media-core/src/types.ts`、服务端 `src/plan.ts`、Dart `apps/flutter/lib/core/media/plan.dart` 和 `apps/services/media-resolver/docs/api.md`。
