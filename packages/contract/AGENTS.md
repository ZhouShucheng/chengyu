# AGENTS.md

`MediaPlan` 契约目录。JSON Schema 是服务端与客户端的唯一事实来源。

## 规则

- 改字段必须同时改：`schema/media-plan.schema.json`、`packages/media-core/src/types.ts`、服务端 `src/plan.ts` / `/api/plan`、Dart `apps/flutter/lib/core/media/plan.dart`、`apps/services/media-resolver/docs/api.md`；影响 `/api/direct` 时再同步 `apps/flutter/lib/capabilities/parse/direct_plan.dart`。
- 兼容优先：新增可选字段，不复用旧字段表达新含义；破坏性变更必须升 `planVersion`。
- `fetchUrl` 只用于浏览器；Flutter 原生客户端只读 `url` / `headers`。
- 文件名（`assets[].fileName`、`coverFileName`、`archiveBase`）由服务端生成，客户端不再实现模板。
- 抽轨音频用 `extractFromIndex` 指向视频，`url` 为 `null`；不要给一个假的音轨地址。
- 不在契约里放 Cookie、Token、临时文件路径或服务器内部状态。
- 示例数据用固定 JSON 样本，不写真实分享链接。
- 改 schema 后跑 `pnpm -C packages/contract test`，并同步更新样例。
- 校验统一走导出的 `validateMediaPlan`：服务端测试校验真实映射结果，`media-core` 测试校验客户端示例；不要在调用方重复配置 Ajv。

## 命令

```bash
pnpm -C packages/contract test
```

## 文档

- 接口契约：`apps/services/media-resolver/docs/api.md`
- Flutter 阶段计划：`apps/flutter/docs/plan.md`
