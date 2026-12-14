import { MAX_HUNSPELL_FORMS } from '../shared/hunspell'
import {
  DidxQueryService,
  exactMatchOrdinal,
  type DictionaryDidxMatch,
  type EnabledDidxIndex
} from './didx-query-service'

export type ResolveBaseForms = (query: string) => Promise<string[]>

const FORM_BATCH_SIZE = 4

function distinctVariants(query: string, forms: string[]): string[] {
  const seen = new Set([query.normalize('NFC').toLowerCase()])
  const variants: string[] = []
  for (const form of forms) {
    const key = form.normalize('NFC').toLowerCase()
    if (seen.has(key)) continue
    seen.add(key)
    variants.push(form)
    if (variants.length === MAX_HUNSPELL_FORMS) break
  }
  return variants
}

export async function lookupDictionaryHeadwords(
  indexes: readonly EnabledDidxIndex[],
  query: string,
  resolveBaseForms?: ResolveBaseForms
): Promise<{
  word: string
  normalizedWord: string
  dictionaries: Map<number, { exact: boolean; headwords?: string[] }>
} | null> {
  const service = new DidxQueryService(indexes)
  const [exact, forms] = await Promise.all([service.exact(query), resolveBaseForms?.(query) ?? []])
  const matchesByDictionary = new Map<number, { keys: Map<bigint, string>; hasRelated: boolean }>()

  function addMatches(matches: DictionaryDidxMatch[], related: boolean): void {
    for (const [id, group] of Map.groupBy(matches, (match) => match.dictionaryId)) {
      let dictionary = matchesByDictionary.get(id)
      if (!dictionary) {
        dictionary = { keys: new Map(), hasRelated: false }
        matchesByDictionary.set(id, dictionary)
      }
      const ordinal = exactMatchOrdinal(group)
      if (dictionary.keys.has(ordinal)) continue
      dictionary.keys.set(ordinal, group[0].keyText)
      dictionary.hasRelated ||= related
    }
  }

  addMatches(exact, false)
  const variants = distinctVariants(query, forms)
  for (let i = 0; i < variants.length; i += FORM_BATCH_SIZE) {
    const batch = variants.slice(i, i + FORM_BATCH_SIZE)
    const results = await Promise.all(batch.map((form) => service.exact(form)))
    for (const matches of results) addMatches(matches, true)
  }
  if (matchesByDictionary.size === 0) return null
  const exactDictionaryIds = new Set(exact.map(({ dictionaryId }) => dictionaryId))
  const hasRelated = [...matchesByDictionary.values()].some((dictionary) => dictionary.hasRelated)

  return {
    word: hasRelated ? query : (exact[0]?.keyText ?? query),
    normalizedWord: exact[0]?.normalizedKey ?? query.normalize('NFC').toLowerCase(),
    dictionaries: new Map(
      [...matchesByDictionary].map(([id, { keys, hasRelated }]) => [
        id,
        {
          exact: exactDictionaryIds.has(id),
          ...(hasRelated ? { headwords: [...keys.values()] } : {})
        }
      ])
    )
  }
}
