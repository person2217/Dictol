# macOS 浮层面板与 Space 策略

`native/macos`（`@dictol/macos-native`）负责 macOS 下划词工具栏、OCR 词框高亮、查词弹窗与翻译弹窗的原生窗口策略，使浮层能够在当前桌面或全屏应用 Space 内非激活弹出，且切换 Space 时不跨桌面残留。

## 两种面板模式

1. **独立 `NSPanel`（`DictolSelectionPanel` / `NativeSelectionPanel`）**
   - 适用窗口：划词工具栏（`NSScreenSaverWindowLevel`）、OCR 词框高亮（`NSFloatingWindowLevel` + 鼠标穿透）。
   - 机制：创建真正的 `NSPanel` 子类（`NSWindowStyleMaskNonactivatingPanel | NSWindowStyleMaskBorderless`），将隐藏宿主 `BrowserWindow` 的 `contentView` 迁移到该面板中，固定 `canBecomeKeyWindow = NO`、`canBecomeMainWindow = NO`。

2. **原位配置 `ElectronNSPanel`（`configureElectronPanel`）**
   - 适用窗口：查词弹窗（内嵌独立词典 `WebContentsView` 并支持顶栏输入框）、翻译弹窗。
   - 机制：保持 Chromium 内容视图留在原 `BrowserWindow({ type: 'panel' })` 宿主内（避免跨 `NSWindow` 迁移导致子 `WebContentsView`、键盘输入法与焦点失效），在原生层仅针对已配置的窗口实例做以下策略约束：
     - 将 `level` 设为 `NSScreenSaverWindowLevel`，并将 `collectionBehavior` 锁定为 `NSWindowCollectionBehaviorTransient | NSWindowCollectionBehaviorFullScreenAuxiliary | NSWindowCollectionBehaviorIgnoresCycle`（阻止 `ElectronNSPanel` 默认注入 `CanJoinAllSpaces`，也阻止 Electron `setAlwaysOnTop` 注入与 `Transient` 互斥的 `Managed`）。
     - 覆写 `canBecomeMainWindow` 返回 `NO`（保留 `canBecomeKeyWindow = YES` 供输入框打字）。
     - 调用 AppKit 私有接口 `-[NSWindow _setPreventsActivation:YES]` 并校验 `-[NSWindow _preventsActivation]`：Electron 当前的 `ElectronNSPanel` 继承自 `NSWindow` 而非 `NSPanel`，AppKit 初始化时不会自动向 WindowServer 写入 non-activating 标签；显式开启后，在全屏应用 Space 内点击或聚焦弹窗才不会激活 Dictol 并切回非全屏桌面 Space。

## 已知边界与注意事项

- **分发限制**：`_setPreventsActivation:` 属于 AppKit 私有 selector，适用于官网 / GitHub 独立分发（DMG + Apple Notarization 公证），不支持上架 Mac App Store。代码已通过 `respondsToSelector:` 做动态检测，若未来某代 macOS 移除该 selector 不会崩溃，只会退化为点击弹窗激活应用。
- **全屏 Space 下的原生右键菜单**：弹窗处于 non-activating 状态（`NSApp.isActive == NO`）时，Electron `Menu.popup` 触发的 AppKit `NSPopupMenuWindow` 默认不带 `NSWindowCollectionBehaviorFullScreenAuxiliary`，在其他应用的全屏专属 Space 中会被 WindowServer 拦截而不显示（普通非全屏桌面 Space 下正常显示；词典正文左键划词的 DOM 悬浮操作条在全屏 Space 下正常显示）。
- **避免重复调用 `setAlwaysOnTop`**：macOS 上已调用 `configureElectronPanel` 的窗口由原生层直接设置层级与 Space 策略，主进程不再调用 `applySelectionWindowBehavior`（`window.setAlwaysOnTop`）。

## 升级 Electron 或 macOS 时的验证清单

每次升级 Electron 大版本或 macOS SDK / 系统大版本后，需执行以下验证：

```bash
# 1. Electron 集成与遮挡可见性检查（需在 macOS 图形会话中运行）
node_modules/.bin/electron tests/native/macos/panel.cjs
node_modules/.bin/electron tests/native/macos/panel-visibility.cjs

# 2. AppKit 策略、继承链与回滚单元测试
xcrun clang -fobjc-arc -fblocks -framework AppKit -framework QuartzCore -I native/macos/src \
  tests/native/macos/panel-collection-behavior.m native/macos/src/selection_panel.m \
  -o /tmp/dictol-panel-collection-behavior
/tmp/dictol-panel-collection-behavior inherited
/tmp/dictol-panel-collection-behavior local
rm -f /tmp/dictol-panel-collection-behavior
```

升级 Electron 时的重点检查项：

1. **内部类名变动**：`configureElectronPanel` 依赖 Electron 为 `type: 'panel'` 创建的内部窗口类名 `ElectronNSPanel`。若上游改名，`tests/native/macos/panel.cjs` 会直接报错并输出当前 Electron 版本号，届时同步更新 `native/macos/src/selection_panel.m` 中的类名匹配即可。
2. **基类是否已改为真正的 `NSPanel`**：若未来 Electron / Chromium 上游将 `ElectronNSPanel` 改为真正继承自 `NSPanel`（此时 `[window isKindOfClass:NSPanel.class]` 为 `YES`，AppKit 会原生把 `_preventsActivation` 设为 `YES` 且 `canBecomeMainWindow` 默认为 `NO`），即可将 `selection_panel.m` 中针对 `_setPreventsActivation:` 的私有调用直接移除。
