# iOS（归档占位）

本目录没有可运行的工程。iOS 客户端改由 [`apps/flutter`](../flutter/README.md) 统一交付：

- Flutter UI，复用 `apps/flutter/lib/capabilities/parse/` 的 Dart 解析器；
- 网络 / 哈希 / 状态由 Flutter 能力层注入；
- AVFoundation 做 DASH 合流与无损抽轨；
- 凭据进 Keychain，媒体直连平台 CDN。

阶段计划见 [`apps/flutter/docs/plan.md`](../flutter/docs/plan.md) Phase 6。不要按旧 SwiftUI 方案继续开发。
