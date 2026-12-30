import assert from 'node:assert/strict'
import { request } from 'node:http'
import { test } from 'node:test'
import { parseClaudeUsage, parseReset } from '../src/claude.js'
import { parseCodexUsage } from '../src/codex.js'
import { createApp } from '../src/server.js'
import { suggestProvider } from '../src/usage.js'

const NOW = new Date('2026-12-29T14:00:00Z')

test('parses the limits printed by claude /usage', () => {
  const text = [
    'You are currently using your subscription to power your Claude Code usage',
    '',
    'Current session: 28% used · resets Dec 29 at 3pm (America/Santiago)',
    'Current week (all models): 30% used · resets Dec 30 at 5am (America/Santiago)',
    'Current week (Fable): 1% used · resets Dec 30 at 5am (America/Santiago)',
    'Last 24h · 351 requests · 48 sessions',
    '  71%  Start fresh when you switch tasks · run /clear',
  ].join('\n')

  assert.deepEqual(parseClaudeUsage(text, NOW).limits, [
    { label: 'Sesión (5 h)', general: true, usedPercent: 28, windowMinutes: 300, resetsAt: '2026-12-29T18:00:00.000Z' },
    { label: 'Semana', general: true, usedPercent: 30, windowMinutes: 10080, resetsAt: '2026-12-30T08:00:00.000Z' },
    { label: 'Semana · Fable', general: false, usedPercent: 1, windowMinutes: 10080, resetsAt: '2026-12-30T08:00:00.000Z' },
  ])
})

test('parses claude limits that include their progress', () => {
  const text = [
    'Current session: 1% used · 1h 56m of 5h · resets Dec 30 at 7:40pm (America/Santiago)',
    'Current week (all models): 2% used · day 1 of 7 · resets Jan 5, 2027 at 7pm (America/Santiago) · something new',
    'Current week (Fable): 0% used · day 1 of 7',
  ].join('\n')
  const { limits } = parseClaudeUsage(text, NOW)

  assert.deepEqual(limits.map((limit) => limit.usedPercent), [1, 2, 0])
  assert.deepEqual(limits.map((limit) => limit.resetsAt), ['2026-12-30T22:40:00.000Z', '2027-01-05T22:00:00.000Z', null])
})

test('fails when claude prints no limits', () => {
  assert.throws(() => parseClaudeUsage('Estimated cost:        $0.0000\nTotal duration (API):  0s'), /no está usando tu suscripción/)
  assert.throws(() => parseClaudeUsage('You are currently using your subscription'), /por ahora/)
  assert.throws(() => parseClaudeUsage('You are currently using your overages'), /por ahora/)
  for (const text of ['', 'Something else', 'Current session: 3% left', 'Session 3%\nCurrent week (Fable): 0% used']) {
    assert.throws(() => parseClaudeUsage(text), /claude update/)
  }
})

test('parses resets across the year, without a date and with minutes', () => {
  assert.equal(parseReset('Jan 2 at 5am (America/Santiago)', NOW), '2027-01-02T08:00:00.000Z')
  assert.equal(parseReset('Jan 6, 2027 at 5am (America/Santiago)', NOW), '2027-01-06T08:00:00.000Z')
  assert.equal(parseReset('3:59pm (America/Santiago)', NOW), '2026-12-29T18:59:00.000Z')
  assert.equal(parseReset('5am (America/Santiago)', NOW), '2026-12-30T08:00:00.000Z')
  assert.equal(parseReset('12am (UTC)', NOW), '2026-12-30T00:00:00.000Z')
  assert.equal(parseReset('soon', NOW), null)
})

test('parses codex windows, extra buckets and free resets', () => {
  const codex = {
    limitId: 'codex',
    limitName: null,
    primary: { usedPercent: 12, windowDurationMins: 300, resetsAt: 1798560000 },
    secondary: { usedPercent: 40, windowDurationMins: 10080, resetsAt: 1799119752 },
  }
  const extra = { limitId: 'other', limitName: 'Otro', primary: { ...codex.secondary, usedPercent: 5 }, secondary: null }
  const usage = parseCodexUsage({
    rateLimits: codex,
    rateLimitsByLimitId: { codex, other: extra },
    rateLimitResetCredits: {
      availableCount: 2,
      credits: [
        { status: 'available', expiresAt: 1799500000 },
        { status: 'available', expiresAt: 1799200000 },
        { status: 'redeemed', expiresAt: 1799000000 },
      ],
    },
  })

  assert.deepEqual(
    usage.limits.map(({ label, general, usedPercent }) => [label, general, usedPercent]),
    [
      ['Sesión (5 h)', true, 12],
      ['Semana', true, 40],
      ['Semana · Otro', false, 5],
    ],
  )
  assert.deepEqual(usage.freeResets, { available: 2, nextExpiresAt: new Date(1799200000 * 1000).toISOString() })
})

test('suggests the quota that would be lost first and skips exhausted providers', () => {
  const week = (usedPercent, resetsAt) => ({ general: true, windowMinutes: 10080, usedPercent, resetsAt })
  const chatgpt = { id: 'chatgpt', limits: [week(0, '2027-01-04T14:00:00Z')] }
  const claude = { id: 'claude', limits: [week(28, '2026-12-30T14:00:00Z')] }
  const session = { general: true, windowMinutes: 300, usedPercent: 100, resetsAt: '2026-12-29T16:00:00Z' }

  assert.equal(suggestProvider([chatgpt, claude], NOW).id, 'claude')
  assert.equal(suggestProvider([chatgpt, { ...claude, limits: [session, ...claude.limits] }], NOW).id, 'chatgpt')
  assert.equal(suggestProvider([{ id: 'claude', limits: [] }], NOW), null)
  assert.equal(suggestProvider([chatgpt, { id: 'claude', limits: [week(2, '2027-01-04T20:00:00Z')] }], NOW), null)
  assert.equal(suggestProvider([chatgpt, { id: 'claude', limits: [week(2, null)] }], NOW), null)
})

test('serves cached usage only to local hosts', async (t) => {
  let reads = 0
  const app = createApp(async () => ({ reads: ++reads }))
  await new Promise((resolve) => app.listen(0, '127.0.0.1', resolve))
  t.after(() => app.close())

  const get = (host) =>
    new Promise((resolve, reject) => {
      request({ host: '127.0.0.1', port: app.address().port, path: '/api/usage', headers: { host }, agent: false }, (response) => {
        let body = ''
        response.on('data', (chunk) => (body += chunk)).on('end', () => resolve({ status: response.statusCode, body }))
      })
        .on('error', reject)
        .end()
    })

  assert.deepEqual(await get('localhost'), { status: 200, body: '{"reads":1}' })
  assert.deepEqual(await get('localhost'), { status: 200, body: '{"reads":1}' })
  assert.equal((await get('evil.example')).status, 403)
})
