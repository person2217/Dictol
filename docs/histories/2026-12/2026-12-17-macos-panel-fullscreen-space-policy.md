# 修复 macOS 查词与翻译弹窗的 Space 策略污染及主窗口属性

- 完成日期：2026-12-17

## 结果与改动

- 根因定位：Electron 44 的 `BrowserWindow({ type: 'panel' })` 创建出的 `ElectronNSPanel` 实际继承自 `NSWindow`（非 `NSPanel`）且 `canBecomeMainWindow` 默认为 `YES`；同时 `WindowManager` 在调用 `configureElectronPanel()` 后又调用了 `applySelectionWindowBehavior(window)`（`window.setAlwaysOnTop(true, 'screen-saver')`），Electron 内部会将与 `Transient` 互斥的 `NSWindowCollectionBehaviorManaged`（`0x04`）按位或进 `collectionBehavior`（从 `0x148` 污染为 `0x14c`），导致窗口在全屏 Space 下被 focus 时被拉回非全屏 Space。
- [selection_panel.m](../../../native/macos/src/selection_panel.m)：对已配置的 `ElectronNSPanel` 在 `setCollectionBehavior:` 中锁定为 `kSelectionPanelCollectionBehavior`（`Transient | FullScreenAuxiliary | IgnoresCycle`），覆写 `canBecomeMainWindow` 返回 `NO`（保留 `canBecomeKeyWindow = YES`）；同时针对 `ElectronNSPanel` 继承自 `NSWindow` 而未触发 AppKit 写入 WindowServer non-activating 标记（`_preventsActivation == NO`）的根因，在 AppKit 暴露 `_setPreventsActivation:` / `_preventsActivation` 时显式开启并校验生效（失败时完整回滚）。
- [window-manager.ts](../../../src/main/window-manager.ts)：查词弹窗与翻译弹窗在 macOS 上已由 `configureElectronPanel()` 配置层级和 Space 策略，不再重复调用 `applySelectionWindowBehavior(window)`。
- 重建 [arm64](../../../native/macos/prebuilds/darwin-arm64/macos.node) 与 [x64](../../../native/macos/prebuilds/darwin-x64/macos.node) 原生模块，并在 [panel-collection-behavior.m](../../../tests/native/macos/panel-collection-behavior.m) 将模拟宿主对齐为 `NSWindow` 子类，补充 `Managed` 屏蔽、`canBecomeMainWindow` 与 `_preventsActivation` 启用及回滚断言。

## 验证与剩余事项

- `node native/macos/build.mjs --target aarch64-apple-darwin` 与 `--target x86_64-apple-darwin` 构建通过。
- AppKit `tests/native/macos/panel-collection-behavior.m`（`inherited`、`local`）、Electron `tests/native/macos/panel.cjs` 与 `tests/native/macos/panel-visibility.cjs` 全部通过；Electron 实测配置后及显隐、`WebContentsView.setVisible` 切换后均保持 `_preventsActivation=1`、`collectionBehavior=0x148`、`canBecomeKeyWindow=1`、`canBecomeMainWindow=0`。
- `node --test tests/main/*.test.cjs`（183 项）、`npm run typecheck:node`、`npx eslint src/main/window-manager.ts`、`git diff --check` 全部通过。
- 实机验证确认：全屏应用 Space 下点击/focus 查词弹窗、切换模式及顶栏输入均保持在当前全屏 Space 不再跳回桌面 Space；非全屏 Space 下右键菜单正常，全屏应用 Space 下因 AppKit 原生 `NSMenu`（`NSPopupMenuWindow`）不带 `NSWindowCollectionBehaviorFullScreenAuxiliary` 而无法在后台全屏浮层上显示（符合 macOS 原生 non-activating panel 行为预期）。
- 剩余风险：`_setPreventsActivation:` 为 AppKit 私有 selector（仅适合独立公证分发，不可上架 Mac App Store）；未来 macOS 版本若移除该 selector，动态检测会跳过调用并退化为旧行为而不会崩溃。
