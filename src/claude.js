import { execFile } from 'node:child_process'
import { tmpdir } from 'node:os'
import { promisify } from 'node:util'

const run = promisify(execFile)

const TIMEOUT_MS = 30_000
const DAY_MS = 86_400_000
const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec']

// Some versions add how far the window is: "1% used · 1h 56m of 5h · resets …".
const LIMIT_LINE = /^Current (session|week)(?: \((.+?)\))?: (\d+(?:\.\d+)?)% used(?:.* · resets ([^·]+?))?(?: · .+)?$/
const RESET_TEXT = /^(?:([A-Z][a-z]{2}) (\d{1,2})(?:, (\d{4}))?(?:,? at|,) )?(\d{1,2})(?::(\d{2}))?(am|pm) \((.+)\)$/

function wallClock(date, timeZone) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone,
    hourCycle: 'h23',
    year: 'numeric',
    month: 'numeric',
    day: 'numeric',
    hour: 'numeric',
    minute: 'numeric',
  }).formatToParts(date)
  return Object.fromEntries(parts.map(({ type, value }) => [type, Number(value)]))
}

function zonedToUtc(year, month, day, hour, minute, timeZone) {
  const target = Date.UTC(year, month, day, hour, minute)
  let utc = target
  // The second pass corrects the offset when the first guess lands across a DST change.
  for (let pass = 0; pass < 2; pass++) {
    const local = wallClock(new Date(utc), timeZone)
    utc += target - Date.UTC(local.year, local.month - 1, local.day, local.hour, local.minute)
  }
  return new Date(utc)
}

// The CLI prints the year only when it isn't the current one ("Dec 29 at 3pm", "Jan 6, 2027 at 5am") and, sometimes, no
// date at all ("3pm").
export function parseReset(text, now = new Date()) {
  const match = text?.match(RESET_TEXT)
  if (!match) return null

  const [, monthName, day, year, hourText, minuteText, meridiem, timeZone] = match
  const hour = (Number(hourText) % 12) + (meridiem === 'pm' ? 12 : 0)
  const minute = Number(minuteText ?? 0)

  try {
    const today = wallClock(now, timeZone)
    if (monthName) {
      const month = MONTHS.indexOf(monthName.toLowerCase())
      if (year) return zonedToUtc(Number(year), month, Number(day), hour, minute, timeZone).toISOString()
      const thisYear = zonedToUtc(today.year, month, Number(day), hour, minute, timeZone)
      if (thisYear >= now - DAY_MS) return thisYear.toISOString()
      return zonedToUtc(today.year + 1, month, Number(day), hour, minute, timeZone).toISOString()
    }
    const sameDay = zonedToUtc(today.year, today.month - 1, today.day, hour, minute, timeZone)
    if (sameDay >= now) return sameDay.toISOString()
    return zonedToUtc(today.year, today.month - 1, today.day + 1, hour, minute, timeZone).toISOString()
  } catch {
    return null
  }
}

export function parseClaudeUsage(text, now = new Date()) {
  // What follows are tips, with percentages of their own.
  const [quota] = text.split("What's contributing")
  const unread = []
  const limits = quota.split('\n').flatMap((line) => {
    const match = line.trim().match(LIMIT_LINE)
    if (!match) {
      if (line.includes('%')) unread.push(line.trim())
      return []
    }
    const [, window, scope, used, reset] = match
    const general = !scope || scope === 'all models'
    const label = window === 'session' ? 'Sesión (5 h)' : 'Semana'
    return [
      {
        label: general ? label : `${label} · ${scope}`,
        general,
        usedPercent: Number(used),
        windowMinutes: window === 'session' ? 300 : 10_080,
        resetsAt: parseReset(reset, now),
      },
    ]
  })

  // Missing a general limit would show the wrong quota. Anything else new can wait.
  const missesGeneral = unread.some((line) => /^Current (session|week \(all models\))/.test(line))
  const unexpected = new Error('No entendí la respuesta de Claude Code. Corre `claude update` y actualiza este panel.')
  if (missesGeneral || (unread.length && !limits.some((limit) => limit.general))) throw unexpected
  if (!limits.length) {
    // The CLI leaves the limits out, without an error, when Anthropic rejects the request for asking too often.
    if (/using your (subscription|overages)/.test(text)) throw new Error('Claude no entrega el dato por ahora. Prueba en unos minutos.')
    // Without a subscription it sums up what the session cost.
    if (!text.includes('cost:')) throw unexpected
    throw new Error('Claude no está usando tu suscripción. Corre `claude` y entra a tu cuenta con `/login`.')
  }
  return { limits, freeResets: null }
}

function subscriptionEnv() {
  const env = { ...process.env }
  // With any of these set, the CLI reports on an API key or proxy instead of the subscription.
  for (const name of ['ANTHROPIC_API_KEY', 'ANTHROPIC_AUTH_TOKEN', 'ANTHROPIC_BASE_URL']) delete env[name]
  return env
}

export async function readClaudeUsage() {
  const args = ['-p', '/usage', '--output-format', 'json', '--no-session-persistence', '--strict-mcp-config']
  try {
    const pending = run('claude', args, { cwd: tmpdir(), env: subscriptionEnv(), timeout: TIMEOUT_MS })
    pending.child.stdin.end()
    const { stdout } = await pending
    return parseClaudeUsage(JSON.parse(stdout).result ?? '')
  } catch (error) {
    if (error.code === 'ENOENT') throw new Error('No encontré la CLI de Claude. Instálala y corre `claude` para iniciar sesión.')
    if (error.killed) throw new Error('Claude no respondió a tiempo.')
    if (error.cmd) throw new Error('Claude falló al leer el uso. Corre `claude` y revisa que tengas la sesión iniciada.')
    throw error
  }
}
