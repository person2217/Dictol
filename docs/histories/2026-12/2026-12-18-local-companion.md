# 跳过不适用的本地词典资源路径

- 完成日期：2026-12-18
- [执行计划](../../exec-plans/completed/2026-12/2026-12-18-local-companion.md)

## 结果与改动

MDD 键可含 Windows 文件名禁止的字符。resource-protocol 和 web-server-app 共用 local-companion，在拼接本地路径前按平台检查，跳过时保留原始键查找 MDD。

## 验证与剩余事项

- 从暂存区单独导出本次提交，运行 `node --test tests/main/web-server.test.cjs`，4 项通过。覆盖本地 JS 和 CSS、同名文件优先、目录冲突及特殊字符资源回退 MDD。
- Windows 文件名规则通过参数模拟，未在 Windows 实机验证。
