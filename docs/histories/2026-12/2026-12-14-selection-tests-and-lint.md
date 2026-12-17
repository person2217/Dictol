# 修复全仓 ESLint 错误并清理文件级 eslint-disable

- 完成日期：2026-12-18
- 关联计划：[执行计划](../../exec-plans/completed/2026-12/2026-12-14-selection-tests-and-lint.md)

## 结果与改动

- `eslint.config.mjs` 针对 `**/*.{js,mjs,cjs}` 关闭 `@typescript-eslint/explicit-function-return-type`，针对 `**/*.cjs` 与 `native/**/*.js` 启用 CommonJS 并关闭 `@typescript-eslint/no-require-imports`，清理 `tests/`、`scripts/`、`resources/`、`native/` 中相应的文件头 `eslint-disable` 注释（4 个测试文件原有的 `no-empty-function` 禁用保持不变）。
- `src/main/controller/browse-words.ts` 将 `mainWindow` 改为 `const`；`src/main/db/repository/wordbook-tag-repository.ts` 为 `findByNormalizedName` 补齐 `Promise<WordbookTag | undefined>` 返回类型。
- `src/renderer/src/pages/DictionariesPage.tsx` 改为按 `key={renameTarget.id}` 条件挂载 `RenameDictionaryDialog.tsx`，移除 `useEffect` 同步 `setState`，提交时使用 `value.trim()` 并在空白或未变更时禁用提交。

## 验证与剩余事项

- `./node_modules/.bin/eslint .` 为 0 错误、101 个已有警告（0 条多余 `eslint-disable` 警告）；`npm run typecheck` 与 `git diff --check` 通过。
- 主进程与构建单元测试运行通过（`origin/main` 上既有的 `tests/main/entry-audio-url-rewrite.test.cjs` 单项失败未改动）。
- `RenameDictionaryDialog` 的真实 Electron 界面交互未在本次终端环境中手工点测。
