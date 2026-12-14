# selection-hook 常驻与释义窗原生菜单交互

- 完成日期：2026-12-14（代码和自动化验证完成，待桌面验收）
- 关联计划：[常驻监听和释义窗交互](../../exec-plans/active/2026-12-14-resident-selection-hook.md)

## 结果与改动

- `AppRuntime` 在支持的平台启动常驻监听。`SelectionHookService` 每次更新直接下发配置，仅保留 `passiveMode`，不缓存和比较排除列表。已运行时不重复启动，失败后允许重试，退出后禁止重新创建实例。被动模式下上游库仍可能转发键盘事件。
- `SelectionToolbarController` 按需订阅鼠标事件，移除弹窗显隐导致的配置读取和监听启停。自动划词和查词置顶决定是否实时获取选区。
- 释义正文的原生菜单和保存对话框会跨出窗口边界，原有矩形判断把这些点击当成窗外点击。`SelectionExplanationAction` 对两段交互分别计数，窗口隐藏后隔离旧回调，正常窗外关闭和置顶行为保持不变。
- 更新划词和原生模块说明，补充启动、回滚、双窗、菜单及保存对话框测试，修正翻译定位测试缺少的目标语言模拟。

## 验证与剩余事项

- `node --test tests/main/*.test.cjs tests/main/macos-permissions-settings.test.mjs` 通过 190 项。`npm run typecheck`、改动文件 ESLint、Prettier 和 `git diff --check` 通过。
- 自动测试使用模拟窗口和事件源。真实 macOS、Windows 桌面菜单及保存对话框的点击顺序、跨应用点击和 macOS 运行期授权仍待验收。
