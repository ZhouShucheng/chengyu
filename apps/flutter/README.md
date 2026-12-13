# Flutter 重写版客户端

用 Flutter 重做三端（Android → iOS → Web），Android 为主战场。解析逻辑复用服务端已有的 TypeScript parse bundle，不在 Dart 里重写平台适配器。

## 现状

**Phase 2 / 3 已完成，Phase 4 基本完成（Android 优先）**：解析宿主与异步桥、MediaPlan、分块下载器、解析信息与选择下载、任务（暂停 / 恢复 / 重启恢复）、通知与前台服务、保存到系统下载、ffmpeg 合流 / 抽轨、>2 项 ZIP、解析设置（画质 / 文件名模板 / Cookie / 第三方）、书签树 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、浅色 / 深色 / 像素 4 套主题（含默认日夜）、`.tooltheme` 导入 / 导出 / 删除、账号与书签 / Cookie 同步、固定签名 APK 已落地；系统层（Material 明暗 / 状态栏 / 键盘 / 通知颜色）跟随主题，新增 UI 的主题化规则见 `docs/theme-rules.md`；真机回归与字体全局表待做。iOS / Web 在 Phase 6 / 7。详见 `docs/plan.md`。

旧版仍然可用：

| 端       | 位置                           | 说明                       |
| -------- | ------------------------------ | -------------------------- |
| Web      | `apps/web`                     | 冻结的直链 PWA（只修发版） |
| 解析服务 | `apps/services/media-resolver` | Node + TypeScript（在跑）  |
| 旧 App   | `backup/2026-12-11` 分支       | 已移除的 Vue + Java 实现   |

## 为什么不原地改

旧版是当前唯一可运行的交付物。原地混入 Dart 会让两套构建、两套依赖、两套 CI 互相污染，旧代码也会被顺手复用。这里采用**独立工程 + 旧工程冻结 + 零引用**，验收通过后再单独提交删除旧实现。理由见 `docs/decisions.md` 的 ADR-0001。

## 关键约束

- **不用 WebView**。解析走 `flutter_js`：Android 内嵌 QuickJS（约 1 MB），iOS 用系统 JavaScriptCore（0 增量）；Web 因平台接口无 CORS，计划走同源 `/api/direct`，不跑本地 bundle。Web 解析在 Phase 7 才接入，当前是「不支持」桩。
- **依赖按体积决策**。预估增量 ≤ 2 MB 直接用，> 2 MB 先问；见 `AGENTS.md`。
- **平台差异只住 `lib/capabilities/`**。
- 主题包不再执行 CSS，改为色板 JSON + 少量密度参数（见 `docs/theming.md`）。

## 开始阅读

1. `docs/plan.md` —— 阶段、验收标准、风险
2. `docs/architecture.md` —— 分层与异步桥
3. `docs/capabilities.md` —— 三端能力差异与降级
4. `docs/decisions.md` —— 关键决策

## 本机开发

这台机器没有显示器，也不跑 Gradle：

```bash
flutter run -d web-server --web-port 5199
```

用手机浏览器打开 `http://127.0.0.1:5199` 预览。APK 由 CI 构建。
