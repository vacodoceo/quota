import { spawn } from 'node:child_process'
import { createInterface } from 'node:readline'

const TIMEOUT_MS = 20_000

const toIso = (seconds) => (seconds == null ? null : new Date(Number(seconds) * 1000).toISOString())

function windowLabel(minutes) {
  if (minutes === 10_080) return 'Semana'
  if (minutes == null) return 'Límite'
  if (minutes < 1440) return `Sesión (${Math.round(minutes / 60)} h)`
  return `${Math.round(minutes / 1440)} días`
}

export function parseCodexUsage({ rateLimits, rateLimitsByLimitId, rateLimitResetCredits }) {
  const buckets = rateLimitsByLimitId ? Object.values(rateLimitsByLimitId) : [rateLimits]

  const limits = buckets.flatMap((bucket) => {
    const general = !bucket.limitId || bucket.limitId === rateLimits.limitId
    return [bucket.primary, bucket.secondary].filter(Boolean).map((window) => {
      const label = windowLabel(window.windowDurationMins)
      return {
        label: general ? label : `${label} · ${bucket.limitName ?? bucket.limitId}`,
        general,
        usedPercent: window.usedPercent,
        windowMinutes: window.windowDurationMins,
        resetsAt: toIso(window.resetsAt),
      }
    })
  })

  const expirations = (rateLimitResetCredits?.credits ?? [])
    .filter((credit) => credit.status === 'available' && credit.expiresAt != null)
    .map((credit) => Number(credit.expiresAt))

  return {
    limits,
    freeResets: rateLimitResetCredits && {
      available: Number(rateLimitResetCredits.availableCount),
      nextExpiresAt: expirations.length ? toIso(Math.min(...expirations)) : null,
    },
  }
}

// Codex passes on the server's raw answer, which means nothing to whoever reads it.
function explain(message) {
  if (/401 Unauthorized|authentication required|sign(ing)? in|log in/i.test(message)) return 'Tu sesión de Codex se cerró. Corre `codex login`.'
  // This version doesn't have the request.
  if (/unknown variant|method not found/i.test(message)) return 'No entendí a Codex. Corre `codex update` y actualiza este panel.'
  return 'Codex no pudo leer tu cuota. Prueba de nuevo en unos minutos.'
}

function requestRateLimits() {
  return new Promise((resolve, reject) => {
    const child = spawn('codex', ['app-server'], { stdio: ['pipe', 'pipe', 'ignore'] })
    const send = (message) => child.stdin.write(`${JSON.stringify({ jsonrpc: '2.0', ...message })}\n`)

    const finish = (settle, value) => {
      clearTimeout(timer)
      child.kill()
      settle(value)
    }
    const timer = setTimeout(() => finish(reject, new Error('Codex no respondió a tiempo.')), TIMEOUT_MS)

    child.on('error', (error) =>
      finish(reject, error.code === 'ENOENT' ? new Error('No encontré la CLI de Codex. Instálala y corre `codex login`.') : error),
    )
    child.on('exit', () => finish(reject, new Error('Codex se cerró antes de responder. Corre `codex update`.')))
    child.stdin.on('error', () => {})

    createInterface({ input: child.stdout }).on('line', (line) => {
      let message
      try {
        message = JSON.parse(line)
      } catch {
        return
      }
      if (message.error) return finish(reject, new Error(explain(message.error.message)))
      if (message.id === 1) {
        send({ method: 'initialized' })
        send({ id: 2, method: 'account/rateLimits/read' })
      }
      if (message.id === 2) finish(resolve, message.result)
    })

    send({ id: 1, method: 'initialize', params: { clientInfo: { name: 'ai-usage', version: '0.1.0' } } })
  })
}

export async function readCodexUsage() {
  return parseCodexUsage(await requestRateLimits())
}
