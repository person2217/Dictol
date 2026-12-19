import type { DefaultTreeAdapterTypes } from 'parse5'
import { parseUnscopedResourcePath } from './dictionary-entry-url'
import {
  RESOURCE_SOURCE_TAGS,
  applyElementRules,
  deferAudioDownloadRule,
  getAttr,
  hasAttr,
  lazyLoadImageRule,
  rewriteAudioSrcRule,
  rewriteAnchorHrefGroup,
  ruleGroup,
  type ElementRule
} from './entry-html-rewriter'

// 将可替换元素中以 file: 开头的 src 重写为*相对*路径（自动使用当前带有 dictionary ID 的 hostname，支持 session.fetch 与摘抄）
const rewriteLocalFileSrcRule: ElementRule = {
  match: (element) => /^file:/i.test((getAttr(element, 'src')?.value ?? '').trim()),
  transform: (element) => {
    const src = getAttr(element, 'src')!
    const fullPath = parseUnscopedResourcePath(src.value, 'file', true)
    if (fullPath) src.value = fullPath
  }
}

const rewriteSingleSourceGroup: ElementRule = ruleGroup(
  (element, { tagName }) => RESOURCE_SOURCE_TAGS.has(tagName) && hasAttr(element, 'src'),
  [rewriteLocalFileSrcRule, rewriteAudioSrcRule],
  { firstMatch: true }
)

const SINGLE_ENTRY_RULES: readonly ElementRule[] = [
  lazyLoadImageRule,
  deferAudioDownloadRule,
  rewriteAnchorHrefGroup,
  rewriteSingleSourceGroup
]

/** 在注入 Dictol 资源前，原地重写单词典释义。 */
export function rewriteSingleEntryHtml(
  document: DefaultTreeAdapterTypes.Document,
  dictionaryId: number
): void {
  applyElementRules(document, SINGLE_ENTRY_RULES, { dictionaryId, target: 'electron' })
}
