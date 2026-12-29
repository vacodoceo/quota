import { readFile } from 'node:fs/promises'
import { createServer } from 'node:http'
import { readUsage } from './usage.js'

const DEFAULT_PORT = 4141
const CACHE_MS = 5 * 60_000
const MIN_REFRESH_MS = 10_000
const PAGE = new URL('../public/index.html', import.meta.url)

function createUsageCache(read) {
  let cached = null
  let cachedAt = 0
  let pending = null

  return (refresh) => {
    if (cached && Date.now() - cachedAt < (refresh ? MIN_REFRESH_MS : CACHE_MS)) return cached
    pending ??= read()
      .then((usage) => {
        cached = usage
        cachedAt = Date.now()
        return usage
      })
      .finally(() => {
        pending = null
      })
    return pending
  }
}

export function createApp(read = readUsage) {
  const getUsage = createUsageCache(read)

  return createServer(async (request, response) => {
    const reply = (status, type, body) =>
      response.writeHead(status, { 'content-type': `${type}; charset=utf-8`, 'cache-control': 'no-store' }).end(body)

    // Rejecting other hosts stops websites from reaching this server through DNS rebinding.
    if (!/^(localhost|127\.0\.0\.1)(:\d+)?$/.test(request.headers.host ?? '')) return reply(403, 'text/plain', 'Forbidden')

    try {
      const { pathname, searchParams } = new URL(request.url, 'http://localhost')
      if (request.method !== 'GET') return reply(405, 'text/plain', 'Method not allowed')
      if (pathname === '/') return reply(200, 'text/html', await readFile(PAGE))
      if (pathname === '/api/usage') {
        return reply(200, 'application/json', JSON.stringify(await getUsage(searchParams.has('refresh'))))
      }
      return reply(404, 'text/plain', 'Not found')
    } catch (error) {
      console.error(error)
      return reply(500, 'text/plain', 'Internal error')
    }
  })
}

function listen(app, port) {
  return new Promise((resolve, reject) => {
    app.once('error', reject)
    app.listen(port, '127.0.0.1', () => {
      app.off('error', reject)
      resolve(`http://localhost:${app.address().port}`)
    })
  })
}

export async function startServer({ port } = {}) {
  const app = createApp()
  try {
    return await listen(app, port ?? DEFAULT_PORT)
  } catch (error) {
    if (port !== undefined || error.code !== 'EADDRINUSE') throw error
    return listen(app, 0)
  }
}
