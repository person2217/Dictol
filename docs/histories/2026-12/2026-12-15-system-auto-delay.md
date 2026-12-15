# 系统自动发音延时

- 完成日期：2026-12-15
- [关联计划](../../exec-plans/completed/2026-12/2026-12-15-system-auto-delay.md)

## 结果与改动

共享 TTS 接口新增可选触发来源。useAutoPronounce 标记自动请求，preload 读取配置后仅为系统自动发音等待 150ms。切词、手动播放或隐藏窗口可沿用原取消机制结束等待。

## 验证与剩余事项

npm run typecheck、改动文件 ESLint 和发音回归测试 11 项通过。未在 Electron 中试听。
