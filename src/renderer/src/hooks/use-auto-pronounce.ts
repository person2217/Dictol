import { useEffect } from 'react'
import type { TtsPlayback } from '../../../shared/tts'

// Each window owns its renderer module, even when the search route unmounts.
let lastWord: string | undefined
let cancel: (() => void) | undefined

export function resetAutoPronounce(): void {
  cancel?.()
  cancel = undefined
  lastWord = undefined
}

export function useAutoPronounce(
  tts: TtsPlayback,
  word: string | undefined,
  ready: boolean | undefined,
  requestId?: number
): void {
  useEffect(() => {
    if (word === lastWord) return
    cancel?.()
    cancel = undefined
    if (!ready || !word) return

    lastWord = word
    cancel = tts.speak(
      word,
      (state, message) => {
        if (state === 'error') console.warn('Failed to pronounce lookup word', message)
      },
      { trigger: 'auto' }
    )
  }, [tts, word, ready, requestId])
}
