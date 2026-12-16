# macOS OCR 高亮窗复用工具栏原生面板

- 完成日期：2026-12-16
- [执行计划](../../exec-plans/completed/2026-12/2026-12-16-ocr-highlight-level.md)

## 结果与改动

- 原高亮窗加入所有 Spaces，解释窗被遮挡时收到的 hide 还会清除高亮。窗口管理器改用与工具栏相同的原生 Spaces 策略，macOS 仅因遮挡触发 hide 时保留高亮，主动关闭和新查询仍清理。
- native/macos 和 NativeSelectionPanel 改为动态实例 ID 和独立回调，创建时配置层级和鼠标穿透。工具栏保持 screen-saver，高亮窗为 floating 且鼠标穿透。解释窗和翻译窗复用 applySelectionWindowBehavior，均调整为 screen-saver。Windows 继续使用 BrowserWindow。

## 验证与剩余事项

- arm64、x64 原生模块构建通过。arm64 AppKit 和 Electron 集成测试通过，覆盖双面板、Spaces 属性、层级、鼠标穿透、尺寸及销毁重建。
- node --test tests/main/*.test.cjs 全部 182 项通过。typecheck:node、ESLint、Prettier 和 git diff --check 通过。
- 未实测触摸板切换 Space、全屏应用切换、Intel Mac 和 Windows。

## 屏幕顶部定位修订

- Electron 实测高亮窗显示前 y=2，显示后被 AppKit 下移到 y=30。隐藏宿主的 enableLargerThanScreen 不作用于可见面板，现将配置透传到 NSPanel，仅高亮窗跳过屏幕边界约束。
- 重建 arm64 和 x64 模块。arm64 AppKit 两种模式及 Electron 集成测试通过，显示前后 y=2、y=165 均保持原位。182 项主进程测试和静态检查通过。未实测跨屏和全屏自动隐藏菜单栏场景。

## 移除隐藏宿主代理

- NativeSelectionPanel 删除仅作用于隐藏宿主的 setOpacity、setIgnoreMouseEvents 和 setBackgroundColor。工具栏控制器收窄 Windows 窗口类型，窗口管理器明确解释窗为 BrowserWindow，高亮统一读取 getContentBounds()。
- node --test tests/main/*.test.cjs 通过 183 项，包含 Windows 工具栏模拟显隐测试。Electron panel.cjs、typecheck:node、ESLint、Prettier 和 git diff --check 通过。未在 Windows 实机验证。

## 区分遮挡与隐藏

- native/macos 暴露 isNativeWindowVisible。解释窗在 macOS 收到 hide 时先查询 AppKit，仍可见时保留模态交互、发音、移动和高亮状态。真实隐藏统一清理，show 时刷新订阅。
- arm64 Electron panel-visibility.cjs 实测遮挡时 hide 回调读到 true，window.hide() 和 app.hide() 均为 false，恢复时均触发 show。panel.cjs、183 项主进程测试、typecheck:node、ESLint、Prettier 和 git diff --check 通过。两个架构均已构建。
- 未实测触摸板切换 Space、物理 Cmd+H 按键、Intel Mac 和 Windows。

## 解释窗类型收窄

- selection-explanation.ts 将解释窗类型统一为 BrowserWindow，右键菜单及 window-manager.ts 的高亮排序逻辑改用非空判断，保留销毁和可见性检查。
- npm run typecheck:node、node --test tests/main/*.test.cjs（183 项）、ESLint、Prettier 和 git diff --check 通过。未实机复测窗口交互。
