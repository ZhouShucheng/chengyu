# AGENTS.md

共享媒体核心。TypeScript 部分供解析服务与测试使用；Flutter 侧按同样字段和错误语义维护 Dart 实现（不直接引用 TS）。

## 规则

- 不做平台解析；解析只在 `apps/services/media-resolver`。
- 不引入 Flutter、DOM 专属 API 或 Node 专属 API；需要时由调用方注入实现。
- 所有 localStorage 读写由调用方负责，核心只提供纯函数和类型。
- 错误码文案与服务端 `src/errors.ts` 保持一致；新增错误码两边同时改。
- 文件名模板只在服务端实现，核心不复制一份。
- 修改公共导出时同步检查解析服务的 typecheck 与测试；Dart 侧按同样字段 / 错误码语义重建。

## 命令

```bash
pnpm -C packages/media-core typecheck
pnpm -C packages/media-core test
```

## 文档

- 契约：`packages/contract`
- Flutter 阶段计划：`apps/flutter/docs/plan.md`
