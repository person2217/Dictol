# 修复全仓 ESLint 错误并清理文件级 eslint-disable

- 状态：completed
- 创建日期：2026-12-14

## 目标与范围

- 需求：修复全仓 ESLint 错误，消除纯 JS/测试文件中泛滥的文件级 `eslint-disable` 注释，并重构词典重命名弹窗状态管理。
- 涉及范围：ESLint 配置、非业务 JS/MJS/CJS 文件的冗余禁用注释、报错的源文件与词典重命名弹窗。
- 验收标准：全仓 ESLint 零错误且无多余的 `eslint-disable` 警告，Node 与 Web 类型检查通过，主进程与构建相关单元测试无回归。

## 步骤与进度

- [x] 在主线复现 ESLint 报错并定位 `@electron-toolkit/eslint-config-ts` 的 Flat Config glob 根因。
- [x] 补全 `eslint.config.mjs` 对纯 JS/ESM/CommonJS 的规则配置，清理相应的冗余文件头 `eslint-disable`。
- [x] 修复 `browse-words.ts`、`wordbook-tag-repository.ts` 及 `RenameDictionaryDialog.tsx` 的 ESLint 错误并完善重命名表单校验。
- [x] 变基到最新 `origin/main`（`af9a442`），运行全量 lint、typecheck 与单元测试验证。

## 关键决策

- `@electron-toolkit/eslint-config-ts` 将关闭 `@typescript-eslint/explicit-function-return-type` 的 `files` 写为 `['*.js', '*.mjs']`，在 ESLint v9 Flat Config 下仅匹配根目录而不匹配子目录。改为对 `**/*.{js,mjs,cjs}` 统一关闭该规则，对 `**/*.cjs` 与 `native/**/*.js` 启用 CommonJS 并关闭 `@typescript-eslint/no-require-imports`，移除对应的文件头 `eslint-disable`（4 个测试文件原有的 `no-empty-function` 禁用保持不变）。
- `DictionariesPage.tsx` 改为按词典 ID（`key={renameTarget.id}`）条件挂载 `RenameDictionaryDialog.tsx`，移除 `useEffect` 中的同步 `setState` 与手动 `reset()`；同时在提交与按钮禁用条件中统一使用 `value.trim()` 并在名称未变更时禁用提交。
- 原 PR 中针对 `selection-toolbar-lifecycle.test.cjs`、`translation-position.test.cjs` 和 `html-rewritter.ts` 的修复已在主线后续提交（`1f08d50`、`543fd28`、`af9a442`）合入，变基后自动收窄为仅保留本次 ESLint 与弹窗改造增量。

## 验证

- `./node_modules/.bin/eslint .`：0 错误、101 个已有格式/兼容警告，0 条 `Unused eslint-disable` 警告。
- `npm run typecheck`：`typecheck:node` 与 `typecheck:web` 均通过。
- `node --test tests/main/*.test.cjs tests/ocr-no-word.test.cjs tests/main/*.test.mjs tests/main/ocr/*.test.mjs tests/build/build-pipeline.test.mjs`：除 `origin/main`（`af9a442`）既有失败用例 `tests/main/entry-audio-url-rewrite.test.cjs`（`createConcatenatedEntryDocument normalizes sound links for both targets`）外其余全部通过。
- `git diff --check` 通过。
