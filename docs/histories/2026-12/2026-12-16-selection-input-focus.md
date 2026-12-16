# 划词解释输入框聚焦时展开

- 完成日期：2026-12-16

## 结果与改动

- 在 selection-explanation.css 中为查词输入框设置聚焦宽度 120px，沿用现有最大宽度限制，通过 interpolate-size 实现 150ms 双向宽度过渡，失焦后恢复按内容定宽。移除 SelectionExplanationHeader.tsx 中的 transition-colors，统一由 CSS 控制过渡，减少动态效果模式下关闭动画。

## 验证与剩余事项

- Prettier 和 git diff --check 通过。无头 Chrome 简化布局中，280px 和 110px 容器内聚焦宽度分别为 120px 和 110px，展开与收回均测得中间宽度，失焦均恢复原宽。未在 Electron 浮窗内实测。
