import { parse, serialize, serializeOuter, type DefaultTreeAdapterTypes } from 'parse5'
import { rewriteResourceHref, type EntryRewriteTarget } from './dictionary-entry-url'
import {
  getDictionaryBodyClass,
  getDictionaryScopeClass,
  rewriteDictionaryCss,
  rewriteInlineStyleAttribute
} from './entry-css-rewriter'
import {
  RESOURCE_SOURCE_TAGS,
  applyElementRules,
  deferAudioDownloadRule,
  findChildNode,
  findChildNodes,
  getAttr,
  hasAttr,
  lazyLoadImageRule,
  rewriteAudioSrcRule,
  rewriteAnchorHrefGroup,
  ruleGroup,
  stripUrlQuotes,
  type ElementRule
} from './entry-html-rewriter'

export type ConcatenatedEntry = {
  dictionaryId: number
  dictionaryName: string
  html: string
  customCss?: string
}

const AGGREGATE_BODY_ID = 'dictol-aggregate'
const DICTIONARY_COLLAPSE_MARKERS =
  '<span class="dictol-dictionary-collapse-marker"><svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-chevrons-up-down dictol-dictionary-collapse-marker-expanded" aria-hidden="true"><path d="m6 9 6 6 6-6"/></path></svg><svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-chevron-right dictol-dictionary-collapse-marker-collapsed" aria-hidden="true"><path d="m9 18 6-6-6-6"></path></svg></span>'

export function createConcatenatedEntryDocument(
  entries: readonly ConcatenatedEntry[],
  layout: 'vertical' | 'horizontal' = 'vertical',
  options: { target?: EntryRewriteTarget } = {}
): string {
  const target = options.target ?? 'electron'
  const sections = entries
    .map((entry) => {
      // 普通片段无需记录每个节点的源码位置。最终以 parse5 识别的开始标签为准。
      const document = parse(entry.html, {
        sourceCodeLocationInfo: /<(?:head|body)(?=[\s/>])/i.test(entry.html)
      })
      const { html, htmlClass, entryClass } = rewriteAggregateEntryHtml(
        document,
        entry.dictionaryId,
        target
      )
      const customCss = entry.customCss
        ? `<style data-dictionary-custom-css="${entry.dictionaryId}">${escapeStyleContent(rewriteDictionaryCss(entry.customCss, entry.dictionaryId, { inline: true, target }))}</style>`
        : ''
      return `<div id="dictol-dictionary-section-${entry.dictionaryId}" class="dictol-dictionary-section dictol-dictionary-section-${entry.dictionaryId} ${escapeHtml(htmlClass)}" data-dictionary-id="${entry.dictionaryId}"><div class="dictol-dictionary-title" data-dictionary-id="${entry.dictionaryId}" aria-controls="dictol-dictionary-${entry.dictionaryId}" aria-expanded="true"><span class="dictol-dictionary-title-name">${escapeHtml(entry.dictionaryName)}</span>${DICTIONARY_COLLAPSE_MARKERS}</div><div id="dictol-dictionary-${entry.dictionaryId}" class="dictol-dictionary-entry ${escapeHtml(entryClass)}" data-dictionary-id="${entry.dictionaryId}">${customCss}${html}</div></div>`
    })
    .join('')

  return `<body id="${AGGREGATE_BODY_ID}" data-layout="${layout}"><div id="dictol-concatenated-entry" class="dictol-concatenated-entry">${sections}</div></body>`
}

const scopeInlineStyleTagRule: ElementRule = {
  match: (_element, { tagName }) => tagName === 'style',
  transform: (element, { dictionaryId, target }) => {
    for (const child of element.childNodes) {
      if ('value' in child && child.nodeName === '#text') {
        child.value = rewriteDictionaryCss(child.value, dictionaryId, { inline: true, target })
      }
    }
  }
}

const rewriteWebInlineStyleAttrRule: ElementRule = {
  match: (element, { target }) => target === 'web' && hasAttr(element, 'style'),
  transform: (element) => {
    const styleAttr = getAttr(element, 'style')!
    styleAttr.value = rewriteInlineStyleAttribute(styleAttr.value)
  }
}

const rewriteScopedSrcRule: ElementRule = {
  match: () => true,
  transform: (element, { dictionaryId, target }) => {
    const src = getAttr(element, 'src')!
    src.value = rewriteResourceHref(stripUrlQuotes(src.value), dictionaryId, target)
  }
}

const rewriteAggregateSourceGroup: ElementRule = ruleGroup(
  (element, { tagName }) => RESOURCE_SOURCE_TAGS.has(tagName) && hasAttr(element, 'src'),
  [rewriteAudioSrcRule, rewriteScopedSrcRule],
  { firstMatch: true }
)

const rewriteLinkResourceRule: ElementRule = {
  match: (element, { tagName }) => tagName === 'link' && hasAttr(element, 'href'),
  transform: (element, { dictionaryId, target }) => {
    const href = getAttr(element, 'href')!
    href.value = rewriteResourceHref(stripUrlQuotes(href.value), dictionaryId, target)
  }
}

const AGGREGATE_ENTRY_RULES: readonly ElementRule[] = [
  scopeInlineStyleTagRule,
  rewriteWebInlineStyleAttrRule,
  lazyLoadImageRule,
  deferAudioDownloadRule,
  rewriteAnchorHrefGroup,
  rewriteAggregateSourceGroup,
  rewriteLinkResourceRule
]

function rewriteAggregateEntryHtml(
  document: DefaultTreeAdapterTypes.Document,
  dictionaryId: number,
  target: EntryRewriteTarget
): { html: string; htmlClass: string; entryClass: string } {
  applyElementRules(document, AGGREGATE_ENTRY_RULES, { dictionaryId, target })

  const htmlElement = findChildNode(document, ['html'])!
  const documentParts = findChildNodes(htmlElement, ['head', 'body'])
  const bodyClass = getDictionaryBodyClass(dictionaryId)
  // 外联 CSS 独立于词条加载。没有显式 body 时由词条容器承担同一选择器。
  const entryClasses = [getDictionaryScopeClass(dictionaryId)]
  const parts = documentParts.map((node) => {
    const explicit = !!node.sourceCodeLocation?.startTag
    if (!explicit) {
      if (node.tagName === 'body') entryClasses.push(bodyClass)
      return serialize(node)
    }

    if (node.tagName === 'body') {
      const originalClass = getAttr(node, 'class')
      if (originalClass) originalClass.value = `${bodyClass} ${originalClass.value}`
      else node.attrs.push({ name: 'class', value: bodyClass })
    }
    const tagName = `dictol-${node.tagName}`
    return serializeOuter({ ...node, nodeName: tagName, tagName })
  })
  return {
    html: parts.join(''),
    htmlClass: getAttr(htmlElement, 'class')?.value ?? '',
    entryClass: entryClasses.join(' ')
  }
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (character) => {
    const entities: Record<string, string> = {
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;'
    }
    return entities[character]!
  })
}

function escapeStyleContent(value: string): string {
  return value.replace(/<\/style/gi, '<\\/style')
}
