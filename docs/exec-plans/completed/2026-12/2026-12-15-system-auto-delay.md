# 系统自动发音延时

- 状态：completed
- 创建日期：2026-12-15

## 目标与范围

查词页和划词浮窗的系统自动发音等待 150ms。手动和在线播放不增加延时。切词、隐藏和手动播放能取消等待。

## 步骤与进度

- [x] 扩展共享播放参数，在自动发音 hook 标明来源，由 preload 调度。
- [x] 用模拟时钟验证分流和取消，执行类型检查和 lint，归档并记录历史。

## 关键决策

复用播放管理器的取消机制，避免等待中的旧请求抢占新播放。

## 验证

npm run typecheck、改动文件 ESLint 和 node --test tests/main/lookup-pronunciation.test.cjs（11 项）均通过。使用模拟时钟和语音接口，未实测 Electron 音频。
