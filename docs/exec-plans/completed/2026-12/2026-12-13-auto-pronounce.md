# 按窗口去重自动发音

- 状态：completed
- 创建日期：2026-12-13

## 目标与范围

主窗口返回查词页、浮窗切换同词解释时不重播。换词后可再读，浮窗隐藏后重置。

## 步骤与进度

- [x] 提取共享 Hook，简化主进程发音参数。
- [x] 验证窗口隔离、同词去重、隐藏重置及查询取消。

## 关键决策

各 renderer 独立保存发音记录，保留原有成功条件。

## 验证

npm run typecheck、改动文件 ESLint、git diff --check 通过。node --test tests/main/{lookup-pronunciation,popup-context-lookup}.test.cjs 通过 29 项。未实测 Electron 播放。
