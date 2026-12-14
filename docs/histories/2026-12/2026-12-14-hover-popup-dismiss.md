# 悬停查词弹窗外部点击关闭

- 完成日期：2026-12-14
- [执行计划](../../exec-plans/completed/2026-12/2026-12-14-hover-popup-dismiss.md)

## 结果与改动

关闭自动划词并清空两个选区快捷键后，运行时会停止原生监听，导致悬停查词弹窗已订阅的外部点击事件无法送达。

- `selection-hook-service.ts` 提供鼠标事件订阅状态，`app-runtime.ts` 据此决定是否保持原生监听。
- `selection-toolbar.ts` 在外部点击订阅建立和移除时刷新监听状态。仅需关闭弹窗时使用被动模式。
- `selection-toolbar-lifecycle.test.cjs` 覆盖窗内点击、窗外关闭、被动模式及关闭后释放监听。

## 验证与剩余事项

`node --test` 运行相关测试，73 项通过。`npm run typecheck`、改动文件的 ESLint 和 Prettier 检查通过。另有 13 项翻译定位测试在主线和本分支均因缺少 `resolveTargetLanguage` 模拟而失败。与 #12 合并验证时共 86 项通过。尚待真机验证外部点击。
