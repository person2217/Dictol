# 顶部搜索框无候选词时允许回车查询

- 完成日期：2026-12-13

## 结果与改动

- CompactTitleBarSearch.tsx 原先在没有解析出词条时跳过导航。现在与侧栏一致，使用去除首尾空白的输入打开结果页。

## 验证与剩余事项

- ESLint、npm run typecheck:web、git diff --check 通过。模拟提交回调验证无匹配、有匹配、弹窗已关闭和输入已变化四种情况。未在 Electron 手动验证。
