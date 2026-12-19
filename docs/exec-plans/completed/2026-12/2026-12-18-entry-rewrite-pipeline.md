# 词典释义 HTML 重写与资源解析

- 状态：completed
- 创建日期：2026-12-18
- 关联 PR：[15](https://github.com/toddalia/Dictol/pull/15)

## 目标与范围

修复聚合媒体源的路径截断问题，减少单词典文档的重复解析，保留完整词条的结构和样式。单词典与聚合分别声明处理规则，共享 URL 和 DOM 操作。验收覆盖三种模式、音源特殊字符、CSS 隔离及单词典解析次数。

## 步骤与进度

- [x] 复现聚合 src 重写遗漏，统一音源路径解码、校验与分段编码。
- [x] 单词典在同一棵 DOM 树上重写并注入资源，完整文档及预览片段各解析、序列化一次。
- [x] 聚合模式保留显式 head 和 body，统一内联、外联样式的作用域。
- [x] 将元素规则、单词典、聚合、CSS、URL 和文档组装拆为单向依赖的六个模块。
- [x] 更新调用点与测试，核对输出和类型。

## 关键决策

- 词典音源协议后的路径可能包含 URL 分隔符，先用主机名判断是否为已重写的链接。保留原始资源目录和大小写。
- 仅在可能含显式标签时启用 parse5 源码位置记录。CSS 请求独立于 HTML，固定使用词典对应的 body 类，由文档结构决定该类的挂载位置。
- 保留 createEntryDocument 签名。两套规则分别控制单词典和聚合行为，互斥规则使用 firstMatch。

## 验证

- 模块拆分时对比拆分前后的工作区输出，单词典、聚合、Web 各 235 组，共 705 组一致。该对比仅覆盖模块迁移阶段。
- `node --test tests/main/entry-audio-url-rewrite.test.cjs tests/main/web-server.test.cjs` 共 19 项通过。
- `npm run typecheck:node`、ESLint、Prettier 和 `git diff --cached --check` 通过。
- 未在 Electron 和浏览器中使用真实词典验证布局、脚本与播放。
