# 可配置的 macOS 原生面板

- 状态：completed
- 创建日期：2026-12-16

## 目标与范围

- macOS 工具栏和 OCR 高亮共用原生面板及 Spaces 策略，按配置控制层级与鼠标穿透，保持 Windows 行为。
- 验收标准：原生桥接动态分配 ID，两实例可独立创建、显示、销毁及重建。工具栏保持 screen-saver，高亮为 floating 且穿透鼠标，均不加入所有 Spaces。

## 步骤与进度

- [x] 改造 AppKit 实例管理及 Node 接口。
- [x] 接入窗口管理并核对高亮生命周期。
- [x] 验证原生行为、类型与回归测试，更新历史。
- [x] 复现顶部坐标偏移，透传 enableLargerThanScreen，仅高亮窗绕过屏幕约束，验证显示前后坐标。
- [x] 删除隐藏宿主上的三个无效代理，收窄调用类型并验证工具栏及高亮坐标。
- [x] 查询 AppKit 窗口可见性，区分遮挡与隐藏，恢复 show 时的订阅刷新，验证应用隐藏、窗口隐藏和跨平台事件。

## 关键决策

- 用实例 ID 管理生命周期，业务层传入行为参数。
- macOS 的 hide 也可能来自遮挡，按 AppKit isVisible 区分遮挡和真实隐藏。

## 验证

- arm64 和 x64 原生构建通过。AppKit inherited/local 及 Electron panel.cjs 在 arm64 通过，验证层级、穿透属性、Spaces 策略、独立事件、生命周期和 58×21 页面尺寸。
- 主进程 182 项测试、typecheck:node、ESLint、Prettier 和 git diff --check 通过。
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
