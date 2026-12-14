/* eslint-disable @typescript-eslint/no-require-imports, @typescript-eslint/explicit-function-return-type */
const assert = require('node:assert/strict')
const path = require('node:path')
const { test } = require('node:test')
const esbuild = require('esbuild')

function load(entry) {
  const file = path.resolve(__dirname, '../..', entry)
  const result = esbuild.buildSync({
    entryPoints: [file],
    bundle: true,
    platform: 'node',
    format: 'cjs',
    packages: 'external',
    write: false
  })
  const compiled = { exports: {} }
  new Function('module', 'exports', 'require', result.outputFiles[0].text)(
    compiled,
    compiled.exports,
    require
  )
  return compiled.exports
}

function makeIndex(dictionaryId, terms) {
  return {
    dictionaryId,
    index: {
      exact: async (query) => {
        const keyText = terms.find((term) => term.toLowerCase() === query.toLowerCase())
        return keyText
          ? [
              {
                keyText,
                keyOrdinal: BigInt(terms.indexOf(keyText)),
                normalizedKey: keyText.toLowerCase()
              }
            ]
          : []
      }
    }
  }
}

test('an exact hit and distinct headwords survive together in the selected dictionaries', async () => {
  const { lookupDictionaryHeadwords } = load('src/main/lookup-dictionary-headwords.ts')
  const indexes = [makeIndex(8, ['семью', 'семья']), makeIndex(2, ['семь', 'семья'])]
  const result = await lookupDictionaryHeadwords(indexes, 'семью', async () => [
    'семью',
    'семь',
    'семья',
    'СЕМЬЯ',
    'unknown'
  ])
  assert.equal(result.word, 'семью')
  assert.equal(result.normalizedWord, 'семью')
  assert.deepEqual(
    [...result.dictionaries],
    [
      [8, { exact: true, headwords: ['семью', 'семья'] }],
      [2, { exact: false, headwords: ['семь', 'семья'] }]
    ]
  )
})

test('a lookup by form preserves the query and every actual headword', async () => {
  const { lookupDictionaryHeadwords } = load('src/main/lookup-dictionary-headwords.ts')
  const result = await lookupDictionaryHeadwords(
    [makeIndex(8, ['сталь', 'стать'])],
    'стали',
    async () => ['сталь', 'стать']
  )
  assert.equal(result.word, 'стали')
  assert.deepEqual([...result.dictionaries], [[8, { exact: false, headwords: ['сталь', 'стать'] }]])
})

test('the normal exact route keeps its match contract when no headword is added', async () => {
  const { lookupDictionaryHeadwords } = load('src/main/lookup-dictionary-headwords.ts')
  const indexes = [makeIndex(8, ['Python'])]
  const result = await lookupDictionaryHeadwords(indexes, 'python', async () => ['python'])
  assert.equal(result.word, 'Python')
  assert.deepEqual([...result.dictionaries], [[8, { exact: true }]])
  assert.equal(await lookupDictionaryHeadwords(indexes, 'unknown'), null)
})

test('case-sensitive analysis preserves the input and exact groups use record identity', async () => {
  const { lookupDictionaryHeadwords } = load('src/main/lookup-dictionary-headwords.ts')
  const calls = []
  const index = {
    async exact(word) {
      calls.push(word)
      const keys = ['германии', 'германий']
      const index = keys.indexOf(word.toLowerCase())
      return [{ keyText: keys[index], keyOrdinal: BigInt(index), normalizedKey: 'германии' }]
    }
  }
  const result = await lookupDictionaryHeadwords(
    [{ dictionaryId: 2, index }],
    'Германии',
    async (word) => {
      assert.equal(word, 'Германии')
      return ['германии', 'германий', 'Германий']
    }
  )
  assert.deepEqual(calls, ['Германии', 'германий'])
  assert.equal(result.word, 'Германии')
  assert.deepEqual(result.dictionaries.get(2).headwords, ['германии', 'германий'])
})

test('variants run in ordered batches of four and equivalent exact hits keep the first spelling', async () => {
  const { lookupDictionaryHeadwords } = load('src/main/lookup-dictionary-headwords.ts')
  let inFlight = 0
  let peak = 0
  const forms = ['Straße', 'STRASSE', 'c', 'd', 'e', 'f']
  const index = {
    async exact(word) {
      if (word === 'query') return []
      peak = Math.max(peak, ++inFlight)
      await new Promise((resolve) => setImmediate(resolve))
      inFlight--
      const createMatch = (keyText) => ({ keyText, keyOrdinal: BigInt(forms.indexOf(keyText)) })
      if (word === 'Straße') return [createMatch(word), createMatch('STRASSE')]
      if (word === 'STRASSE') return [createMatch(word), createMatch('Straße')]
      return [createMatch(word)]
    }
  }
  const result = await lookupDictionaryHeadwords(
    [{ dictionaryId: 2, index }],
    'query',
    async () => forms
  )
  assert.equal(peak, 4)
  assert.deepEqual(result.dictionaries.get(2).headwords, ['Straße', 'c', 'd', 'e', 'f'])
})

test('a single dictionary entry URL round-trips headwords and preserves the old exact URL', () => {
  const { createDictionaryEntryUrl, parseDictionaryEntryUrl } = load(
    'src/main/dictionary-entry-url.ts'
  )
  const exact = createDictionaryEntryUrl(8, 'семью')
  assert.deepEqual(parseDictionaryEntryUrl(exact), { dictionaryId: 8, term: 'семью' })
  const url = createDictionaryEntryUrl(8, 'стали', { headwords: ['сталь', 'стать'], anchor: '#a' })
  assert.deepEqual(parseDictionaryEntryUrl(url), {
    dictionaryId: 8,
    term: 'стали',
    headwords: ['сталь', 'стать']
  })
  assert.equal(new URL(url).hash, '#a')
  assert.equal(parseDictionaryEntryUrl(`${exact}&headword=`), null)
})
