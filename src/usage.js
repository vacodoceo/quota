import { readClaudeUsage } from './claude.js'
import { readCodexUsage } from './codex.js'

const HOUR_MS = 3_600_000
const EXHAUSTED_PERCENT = 95
// How many times more quota per hour the first needs over the second. Below that, either is fine.
const CLEAR_ADVANTAGE = 1.25

const PROVIDERS = [
  { id: 'chatgpt', name: 'ChatGPT', url: 'https://chatgpt.com/settings/usage', read: readCodexUsage },
  { id: 'claude', name: 'Claude', url: 'https://claude.ai/settings/usage', read: readClaudeUsage },
]

// Unused quota is lost at the reset, so the provider with the most quota left per hour goes first. `null` when
// none clearly does.
export function suggestProvider(providers, now = new Date()) {
  const candidates = providers.flatMap((provider) => {
    const general = (provider.limits ?? []).filter((limit) => limit.general)
    if (!general.length || general.some((limit) => limit.usedPercent >= EXHAUSTED_PERCENT)) return []

    const longest = general.reduce((a, b) => ((b.windowMinutes ?? 0) > (a.windowMinutes ?? 0) ? b : a))
    // Nothing to compare without a reset date, so nobody wins.
    if (!longest.resetsAt) return [{ rate: NaN }]

    const remainingPercent = 100 - longest.usedPercent
    const hoursLeft = Math.max((new Date(longest.resetsAt) - now) / HOUR_MS, 1)
    return [{ id: provider.id, remainingPercent, resetsAt: longest.resetsAt, rate: remainingPercent / hoursLeft }]
  })
  if (!candidates.length || candidates.some(({ rate }) => Number.isNaN(rate))) return null

  const [{ rate, ...best }, second] = candidates.sort((a, b) => b.rate - a.rate)
  return second && rate < second.rate * CLEAR_ADVANTAGE ? null : best
}

export async function readUsage() {
  const providers = await Promise.all(
    PROVIDERS.map(async ({ read, ...provider }) => {
      try {
        return { ...provider, ...(await read()), error: null }
      } catch (error) {
        return { ...provider, limits: [], freeResets: null, error: error.message }
      }
    }),
  )
  return { fetchedAt: new Date().toISOString(), suggestion: suggestProvider(providers), providers }
}
