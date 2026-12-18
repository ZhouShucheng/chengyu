# AGENTS.md

小工具纯函数包。当前由旧 Web 直接使用；Flutter 侧计划 Phase 3 按同样语义移植到 Dart。

## 规则

- 只放书签树、回收站、JSON 和同步文档的纯函数 / 类型。
- 不读写 localStorage，不访问 DOM，不发请求；这些由调用方负责。
- 书签同步文档必须保持 `{ version: 1, root }`，改结构要同时改旧 Web 与 Flutter（Phase 4）的同步逻辑。
- 改公共导出时同步检查 `apps/web` 的类型检查；Dart 侧按同样语义重建。
- 测试用固定样本，不访问真实服务。

## 命令

```bash
pnpm -C packages/core typecheck
pnpm -C packages/core test
```
