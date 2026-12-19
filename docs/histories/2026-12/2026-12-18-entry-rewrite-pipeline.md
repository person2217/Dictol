# 重构词典释义 HTML 重写管线

- 完成日期：2026-12-19
- [执行计划](../../exec-plans/completed/2026-12/2026-12-18-entry-rewrite-pipeline.md)
- [此前的音源路径修复](2026-12-16-sound-url-path-normalization.md)

## 结果与改动

- 聚合媒体 src 曾进入普通 URL 解析，导致部分音源丢失首级目录或特殊字符。现在音源 href 和 src 共用 `parseDictionaryAudioUrl`。原始路径兼容裸百分号和已编码字符，解码一次、校验后逐段编码。仅 Web 自动添加发音标记。
- `dictionary-entry-url.ts` 区分已绑定和未绑定词典的资源地址，统一聚合资源地址与 CSS 缓存参数。单词典和聚合都支持 `file:` 后不同数量的斜杠。
- `entry-html-rewriter.ts` 提供可组合规则和一次遍历的执行器。`single-entry-rewriter.ts` 与 `aggregate-entry-rewriter.ts` 分别组织两套规则。`entry-document.ts` 负责文档组装，单词典无需中间序列化和重新解析。
- Electron 聚合和 Web 仅将显式标签转换为 `dictol-head`、`dictol-body`，保留属性与内容顺序。自定义元素不会自动继承原生 body 的事件语义。
- `entry-css-rewriter.ts` 统一生成作用域类名。外联和内联样式的 body 选择器固定映射到 `.dictol-body-<id>`，无显式 body 时由词条容器承载。更新聚合样式缓存标记，覆盖 file 协议引用的样式表。

## 验证与剩余事项

- `node --test tests/main/entry-audio-url-rewrite.test.cjs tests/main/web-server.test.cjs` 共 19 项通过。
- `npm run typecheck:node`、ESLint、Prettier 和 `git diff --cached --check` 通过。
- 未在 Electron 和浏览器中使用真实词典验证布局、脚本与播放。

## 2026-12-19 锚点规则命名

单词典和聚合模式统一引用 `rewriteAnchorHrefGroup`。新增测试确认该规则只处理 `a` 和 `area` 的链接，保留 `link` 元素。上述两组测试共 20 项通过，类型检查、ESLint、Prettier 和 git diff --check 通过。
