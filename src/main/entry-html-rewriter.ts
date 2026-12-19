import type { DefaultTreeAdapterTypes } from 'parse5'
import { parseDictionaryAudioUrl, type EntryRewriteTarget } from './dictionary-entry-url'

export type HtmlRewriteContext = {
  dictionaryId: number
  target: EntryRewriteTarget
}

export type ElementRuleContext = HtmlRewriteContext & {
  tagName: string
}

export type ElementRule = {
  match: (element: DefaultTreeAdapterTypes.Element, context: ElementRuleContext) => boolean
  transform: (element: DefaultTreeAdapterTypes.Element, context: ElementRuleContext) => void
}

export const RESOURCE_SOURCE_TAGS = new Set(['audio', 'iframe', 'img', 'script', 'source', 'video'])

const NATIVE_AUDIO_SCHEME_RE = /^(?:sound|snd|audio):\/\//i

/** 组合共享前置条件的一组子规则；开启 firstMatch 时命中首条即停止。 */
export function ruleGroup(
  match: ElementRule['match'],
  rules: readonly ElementRule[],
  options: { firstMatch?: boolean } = {}
): ElementRule {
  return {
    match,
    transform: (element, context) => {
      for (const rule of rules) {
        if (!rule.match(element, context)) continue
        rule.transform(element, context)
        if (options.firstMatch) return
      }
    }
  }
}

/** 单次遍历文档，对每个匹配到的元素按顺序执行规则。 */
export function applyElementRules(
  document: DefaultTreeAdapterTypes.Document,
  rules: readonly ElementRule[],
  context: HtmlRewriteContext
): void {
  walkHtmlNode(document, (node) => {
    if (!isHtmlElement(node)) return
    const elementContext: ElementRuleContext = {
      ...context,
      tagName: node.tagName.toLowerCase()
    }
    for (const rule of rules) {
      if (rule.match(node, elementContext)) rule.transform(node, elementContext)
    }
  })
}

export const lazyLoadImageRule: ElementRule = {
  match: (element, { tagName }) => tagName === 'img' && !hasAttr(element, 'loading'),
  transform: (element) => {
    element.attrs.push({ name: 'loading', value: 'lazy' })
  }
}

export const deferAudioDownloadRule: ElementRule = {
  match: (element, { tagName }) =>
    tagName === 'audio' &&
    !hasAttr(element, 'autoplay') &&
    !hasAttr(element, 'preload') &&
    !hasAttr(element, 'controls'),
  transform: (element) => {
    element.attrs.push({ name: 'preload', value: 'none' })
  }
}

const rewriteEntryHrefRule: ElementRule = {
  match: (element) => /^entry:\/\//i.test(getAttr(element, 'href')?.value ?? ''),
  transform: (element, { dictionaryId }) => {
    const href = getAttr(element, 'href')!
    href.value = rewriteEntryHref(href.value, dictionaryId)
  }
}

const rewriteAudioHrefRule: ElementRule = {
  match: (element) => NATIVE_AUDIO_SCHEME_RE.test((getAttr(element, 'href')?.value ?? '').trim()),
  transform: (element, { dictionaryId, target }) => {
    const href = getAttr(element, 'href')!
    const audio = parseDictionaryAudioUrl(href.value, dictionaryId)
    if (!audio?.encodedPath) return
    href.value = target === 'web' ? `/api/dict/${dictionaryId}/${audio.encodedPath}` : audio.url
    if (target === 'web' && !hasAttr(element, 'data-dictol-audio')) {
      element.attrs.push({ name: 'data-dictol-audio', value: '1' })
    }
  }
}

export const rewriteAnchorHrefGroup: ElementRule = ruleGroup(
  (element, { tagName }) => (tagName === 'a' || tagName === 'area') && hasAttr(element, 'href'),
  [rewriteEntryHrefRule, rewriteAudioHrefRule],
  { firstMatch: true }
)

export const rewriteAudioSrcRule: ElementRule = {
  match: (element) =>
    NATIVE_AUDIO_SCHEME_RE.test(stripUrlQuotes(getAttr(element, 'src')?.value ?? '')),
  transform: (element, { dictionaryId, target }) => {
    const src = getAttr(element, 'src')!
    const cleaned = stripUrlQuotes(src.value)
    const audio = parseDictionaryAudioUrl(cleaned, dictionaryId)
    if (!audio?.encodedPath) {
      src.value = cleaned
      return
    }
    src.value = target === 'web' ? `/api/dict/${dictionaryId}/${audio.encodedPath}` : audio.url
  }
}

function rewriteEntryHref(href: string, dictionaryId: number): string {
  const word = href.replace(/^entry:\/\/\/?/i, '')
  if (!word) return href
  if (word.startsWith('#')) return word
  return `entry://dictionary-${dictionaryId}/${word}`
}

export function stripUrlQuotes(value: string): string {
  return value.replace(/^[\s"]+|[\s"]+$/g, '')
}

export function getAttr(
  node: DefaultTreeAdapterTypes.Element,
  attribute: string
): DefaultTreeAdapterTypes.Element['attrs'][number] | undefined {
  return node.attrs.find((item) => item.name.toLowerCase() === attribute)
}

export function hasAttr(node: DefaultTreeAdapterTypes.Element, attribute: string): boolean {
  return getAttr(node, attribute) !== undefined
}

export function walkHtmlNode(
  node: DefaultTreeAdapterTypes.Node,
  visit: (node: DefaultTreeAdapterTypes.Node) => void
): void {
  visit(node)
  if ('childNodes' in node) node.childNodes.forEach((child) => walkHtmlNode(child, visit))
}

export function isHtmlElement(
  node: DefaultTreeAdapterTypes.Node
): node is DefaultTreeAdapterTypes.Element {
  return 'tagName' in node && Array.isArray(node.attrs)
}

export function findChildNode(
  node: DefaultTreeAdapterTypes.Node,
  tagNames: readonly string[]
): DefaultTreeAdapterTypes.Element | undefined {
  if (!('childNodes' in node)) return undefined
  return node.childNodes.find(
    (child): child is DefaultTreeAdapterTypes.Element =>
      isHtmlElement(child) && tagNames.includes(child.tagName.toLowerCase())
  )
}

export function findChildNodes(
  node: DefaultTreeAdapterTypes.Node,
  tagNames: readonly string[]
): DefaultTreeAdapterTypes.Element[] {
  if (!('childNodes' in node)) return []
  return node.childNodes.filter(
    (child): child is DefaultTreeAdapterTypes.Element =>
      isHtmlElement(child) && tagNames.includes(child.tagName.toLowerCase())
  )
}
