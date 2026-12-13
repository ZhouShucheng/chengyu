# 文档索引

## 现役客户端：Flutter

- [`apps/flutter/AGENTS.md`](../apps/flutter/AGENTS.md)：硬约束、依赖策略、目录、完成标准
- [`apps/flutter/README.md`](../apps/flutter/README.md)：现状与本机开发
- [`apps/flutter/docs/plan.md`](../apps/flutter/docs/plan.md)：阶段、验收、风险
- [`apps/flutter/docs/architecture.md`](../apps/flutter/docs/architecture.md)：分层、解析桥、状态、存储、任务
- [`apps/flutter/docs/capabilities.md`](../apps/flutter/docs/capabilities.md)：三端能力矩阵与降级
- [`apps/flutter/docs/theming.md`](../apps/flutter/docs/theming.md)：主题 token、主题包格式、资源 / 动效 / 系统层映射
- [`apps/flutter/docs/testing.md`](../apps/flutter/docs/testing.md)：单测、golden、CI、真机验收
- [`apps/flutter/docs/decisions.md`](../apps/flutter/docs/decisions.md)：关键决策记录
- [`apps/flutter/docs/compatibility.md`](../apps/flutter/docs/compatibility.md)：Phase 0 兼容性基线
- [`apps/flutter/docs/theme-rules.md`](../apps/flutter/docs/theme-rules.md)：新增 UI 的主题化强制规则
- [`apps/flutter/third_party/ffmpeg/README.md`](../apps/flutter/third_party/ffmpeg/README.md)：ffmpeg 构建、体积、运行时

## 服务与共享包

- [`apps/services/README.md`](../apps/services/README.md)：解析服务集合与依赖
- [`apps/services/media-resolver/AGENTS.md`](../apps/services/media-resolver/AGENTS.md)：三个平台的解析实现要点
- [`apps/services/docs/ports.md`](../apps/services/docs/ports.md)：端口分配
- [`apps/services/media-resolver/docs/api.md`](../apps/services/media-resolver/docs/api.md)：解析服务接口契约
- [`apps/services/media-resolver/docs/deploy.md`](../apps/services/media-resolver/docs/deploy.md)：云端部署、限流、CORS
- [`packages/contract/README.md`](../packages/contract/README.md)：`MediaPlan` 契约
- [`packages/media-core/README.md`](../packages/media-core/README.md)：TypeScript 共享核心（Dart 语义参考）
- [`packages/toolbox-core/README.md`](../packages/toolbox-core/README.md)：书签 / 回收站 / JSON 纯函数

## 服务端专题

- [`accounts-sync.md`](accounts-sync.md)：账号、会话、邀请码、书签与 Cookie 同步（后端已上线，Flutter 已接入）
- [`roadmap.md`](roadmap.md)：当前架构与长期方向

## 冻结的旧 Web（只作历史参考）

这些文档描述的是 `apps/web` 的 Vue 实现，只用于发版级维护；新功能不要照这里做。

- [`apps/web/AGENTS.md`](../apps/web/AGENTS.md)：冻结说明与发版级检查
- [`apps/web/docs/architecture.md`](../apps/web/docs/architecture.md)：旧 Web 启动流程、路由、PWA、样式
- [`apps/web/docs/bookmarks.md`](../apps/web/docs/bookmarks.md)：旧 Web 书签
- [`apps/web/docs/json-tool.md`](../apps/web/docs/json-tool.md)：旧 Web JSON 工具
- [`apps/web/docs/media.md`](../apps/web/docs/media.md)：旧 Web 视频直链
- [`apps/web/docs/testing.md`](../apps/web/docs/testing.md)：旧 Web 测试与 Playwright 冒烟
