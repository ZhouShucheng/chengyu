# @chengyu/core

小工具纯函数：书签树、回收站、JSON 校验 / 格式化。当前由旧 Web 使用；Flutter 侧计划 Phase 3 移植。

## 导出

- `@chengyu/core/bookmarks`：书签数据模型、HTML 导入导出、文件夹 / 排序 / 搜索 / 拖动 / 合并
- `@chengyu/core/trash`：删除快照、过期清理、原位恢复
- `@chengyu/core/json`：JSON 解析、格式化、压缩、键排序、字节数和错误位置
- `@chengyu/core/bookmark-sync`：同步文档形状与设置解析

## 边界

只放平台无关的纯函数和类型；不读写 localStorage、不访问 DOM、不发请求。旧 Web 与 Flutter 各自负责存储、界面和同步客户端。

书签同步文档固定为 `{ version: 1, root }`，旧 Web 与 Flutter（Phase 4）必须共用同一个结构。

## 命令

```bash
pnpm -C packages/core typecheck
pnpm -C packages/core test
```
