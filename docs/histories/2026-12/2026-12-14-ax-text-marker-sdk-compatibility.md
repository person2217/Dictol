# 兼容旧版 macOS SDK 缺失的 AXTextMarker 属性宏

- 完成日期：2026-12-14
- 关联 PR：[Dictol #10](https://github.com/toddalia/Dictol/pull/10)

## 结果与改动

- 部分旧版 SDK 缺少 TextMarker 属性名宏，导致选区上下文和可编辑选区捕获代码编译失败。新增 `ax_text_marker.h`，用 `#ifndef` 按 SDK 的 `CFSTR` 定义逐项补齐 10 个属性名。
- `accessibility.m`、`editable_replacement.m` 和 `selection-context.m` 引入兼容头，保留原有的选区排序和读取逻辑。

## 验证与剩余事项

- 10 个宏与 macOS SDK 26.5、27.2 的定义一致。在临时目录用 `node native/accessibility/macos/build.mjs --target <arch>-apple-darwin` 构建 arm64、x86_64 均通过，部署目标为 macOS 13.0。
- 在 SDK 27.2 下分别保留和取消定义这 10 个宏，使用 Clang 编译并运行 `selection-context`、`editable-replacement` 和 `ax-fallback`，两组均通过。未使用 Xcode 16.4 / macOS 15.5 SDK 实测。
