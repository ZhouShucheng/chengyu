# AGENTS.md

跨前端的共享包。这里放与平台无关的契约和纯函数：旧 Web 直接使用 TypeScript，Flutter 侧按同样的字段 / 语义重建 Dart 实现。

## 包

| 目录          | 说明                                                                   |
| ------------- | ---------------------------------------------------------------------- |
| `contract/`   | `MediaPlan` JSON Schema / 接口契约，客户端与服务端的唯一事实来源       |
| `media-core/` | TypeScript 类型、解析客户端接口、错误映射、格式化（Dart 语义参考）     |
| `core/`       | 书签树 / 回收站 / JSON 纯函数（当前旧 Web 使用，Flutter Phase 3 移植） |

## 边界

- 不放 Vue / Flutter 组件、页面、路由或样式。
- 不放平台解析适配器、Cookie、Token、下载实现。
- 不放 Node / 浏览器专用 API；需要平台能力时由调用方注入。
- 契约变更必须同时更新 schema、服务端 `/api/plan`、`packages/media-core`、Dart `lib/core/media/plan.dart` 和文档。
- 新增包时在根 `pnpm-workspace.yaml` 的 `packages/*` 下自动纳入，不单独列目录。
- 测试与真实平台解耦，使用固定 JSON 样本。

## 常用命令

```bash
pnpm -C packages/media-core typecheck
pnpm -C packages/media-core test
pnpm -C packages/core test
```
