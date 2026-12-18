# MediaPlan 契约

解析服务与 Flutter 客户端（Android / iOS / Web）之间的唯一数据契约。服务端只返回 JSON 和直链，不转发媒体字节。

## 文件

```text
schema/media-plan.schema.json   正式 JSON Schema（draft-07）
src/validate.ts                 导出的 Ajv 校验器（validateMediaPlan）
test/media-plan.test.mjs        样例校验
```

## 约定

- 文件名、`coverFileName`、`archiveBase` 由服务端生成，客户端不再实现模板。
- 轨道用 `assets[]` 表达：`video` / `audio` / `image`。
- `format`：`progressive` / `dash` / `image` / `live`。
- `requiresMerge` 为 `true` 时，客户端要把视频和音频合流成一个文件。
- `fetchUrl` 只对浏览器有意义；原生客户端只读 `url` 和 `headers`。
- `headers` 是下载时必须附加的请求头；抖音必须不带 `referer`。
- 抽轨音频的 `url` 为 `null`，用 `extractFromIndex` 指向对应视频项。
- 签名地址过期时间放 `expiresAt`，缺省表示未知；客户端遇到 403 应重新解析。

## 校验

```bash
pnpm -C packages/contract test
```

`validateMediaPlan(plan)` 是唯一入口：服务端 `plan.test.ts` 用它校验真实 `/api/plan` 映射结果，`packages/media-core` 用它校验客户端示例。不要各写一份 Ajv 配置。

字段一致性由两侧自动化检查：`packages/media-core/test/schema-parity.test.ts` 用 TypeScript 编译器 API 对比 `types.ts` 与 schema 的字段、必填项和枚举；`apps/flutter/test/media/plan_contract_test.dart` 用全字段样本对比 schema 与 Dart `MediaPlan` 的 fromJson / toJson 字段及枚举。改 schema 后记得同步让这些测试通过。

## 相关

- 接口说明：`apps/services/media-resolver/docs/api.md`
- TypeScript 类型：`packages/media-core`
- Dart 模型：`apps/flutter/lib/core/media/plan.dart`
- Flutter 阶段计划：`apps/flutter/docs/plan.md`
