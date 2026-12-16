# 文档索引

根入口：[`AGENTS.md`](../AGENTS.md)（跨目录约定）、[`README.md`](../README.md)（项目总览）。

## 现役客户端：Flutter

- [`apps/flutter/AGENTS.md`](../apps/flutter/AGENTS.md)：语言选择、硬约束、依赖策略、目录、命令与完成标准
- [`apps/flutter/README.md`](../apps/flutter/README.md)：现状与本机开发
- [`apps/flutter/docs/plan.md`](../apps/flutter/docs/plan.md)：阶段、验收、风险
- [`apps/flutter/docs/architecture.md`](../apps/flutter/docs/architecture.md)：分层、解析链路、状态、存储、任务
- [`apps/flutter/docs/capabilities.md`](../apps/flutter/docs/capabilities.md)：三端能力矩阵与降级
- [`apps/flutter/docs/theming.md`](../apps/flutter/docs/theming.md)：主题 token、组件清单、主题包格式、资源 / 系统层映射
- [`apps/flutter/docs/theme-rules.md`](../apps/flutter/docs/theme-rules.md)：新增 UI 的主题化强制规则
- [`apps/flutter/docs/motion.md`](../apps/flutter/docs/motion.md)：动画分层、事件 / 效果词表与配方
- [`apps/flutter/docs/typography.md`](../apps/flutter/docs/typography.md)：文字层级、五级字号与对比度
- [`apps/flutter/docs/ui-copy.md`](../apps/flutter/docs/ui-copy.md)：页面文案、提示与帮助规范
- [`apps/flutter/docs/testing.md`](../apps/flutter/docs/testing.md)：单测、widget / golden、CI、真机验收
- [`apps/flutter/docs/decisions.md`](../apps/flutter/docs/decisions.md)：关键决策记录（含已被取代的历史 ADR）
- [`apps/flutter/docs/compatibility.md`](../apps/flutter/docs/compatibility.md)：运行环境与兼容性基线
- [`apps/flutter/third_party/ffmpeg/README.md`](../apps/flutter/third_party/ffmpeg/README.md)：ffmpeg 构建、体积、运行时

## 服务与共享包

- [`apps/services/AGENTS.md`](../apps/services/AGENTS.md)：服务集合规范、命令与前端对接
- [`apps/services/README.md`](../apps/services/README.md)：解析服务集合与依赖
- [`apps/services/media-resolver/AGENTS.md`](../apps/services/media-resolver/AGENTS.md)：media-resolver 结构、模式、平台要点与约束
- [`apps/services/media-resolver/docs/api.md`](../apps/services/media-resolver/docs/api.md)：解析服务接口契约
- [`apps/services/media-resolver/docs/deploy.md`](../apps/services/media-resolver/docs/deploy.md)：云端部署、环境变量、限流与 CORS
- [`apps/services/media-resolver/docs/probe-douyin.md`](../apps/services/media-resolver/docs/probe-douyin.md)：抖音接口探测记录
- [`apps/services/media-resolver/docs/probe-kuaishou.md`](../apps/services/media-resolver/docs/probe-kuaishou.md)：快手接口探测记录
- [`apps/services/media-resolver/docs/probe-bilibili.md`](../apps/services/media-resolver/docs/probe-bilibili.md)：B 站接口探测记录
- [`apps/services/media-resolver/docs/probe-baidu.md`](../apps/services/media-resolver/docs/probe-baidu.md)：百度 App 视频 / 图文探测记录
- [`apps/services/media-resolver/docs/probe-weibo.md`](../apps/services/media-resolver/docs/probe-weibo.md)：微博 App 视频 / 图文探测记录
- [`apps/services/docs/ports.md`](../apps/services/docs/ports.md)：端口分配
- [`packages/AGENTS.md`](../packages/AGENTS.md)：共享包边界与命令
- [`packages/contract/README.md`](../packages/contract/README.md)：`MediaPlan` 契约
- [`packages/media-core/README.md`](../packages/media-core/README.md)：TypeScript 共享核心（Dart 语义参考）
- [`packages/toolbox-core/README.md`](../packages/toolbox-core/README.md)：书签 / 回收站 / JSON 纯函数

## 跨目录专题

- [`accounts-sync.md`](accounts-sync.md)：账号、会话、邀请码、书签与 Cookie 同步（后端已上线，Flutter 已接入）
- [`roadmap.md`](roadmap.md)：当前架构与长期方向

## 冻结的旧 Web（只作历史参考）

这些文档描述的是 `apps/web` 的 Vue 实现，只用于发版级维护；新功能不要照这里做。

- [`apps/web/AGENTS.md`](../apps/web/AGENTS.md)：冻结说明与发版级检查
- [`apps/web/README.md`](../apps/web/README.md)：旧 Web 功能说明
- [`apps/web/docs/architecture.md`](../apps/web/docs/architecture.md)：旧 Web 启动流程、路由、PWA、样式
- [`apps/web/docs/bookmarks.md`](../apps/web/docs/bookmarks.md)：旧 Web 书签
- [`apps/web/docs/json-tool.md`](../apps/web/docs/json-tool.md)：旧 Web JSON 工具
- [`apps/web/docs/media.md`](../apps/web/docs/media.md)：旧 Web 视频直链
- [`apps/web/docs/testing.md`](../apps/web/docs/testing.md)：旧 Web 测试与 Playwright 冒烟

## 归档占位：iOS

- [`apps/ios/AGENTS.md`](../apps/ios/AGENTS.md)：归档说明与 Flutter iOS 计划入口
- [`apps/ios/README.md`](../apps/ios/README.md)：归档占位说明
