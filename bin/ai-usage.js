#!/usr/bin/env node
import { spawn } from 'node:child_process'
import { parseArgs } from 'node:util'
import { startServer } from '../src/server.js'
import { readUsage } from '../src/usage.js'

const HELP = `ai-usage: uso y resets de ChatGPT (Codex) y Claude

  ai-usage              abre el dashboard en el navegador
  ai-usage --json       imprime el uso en JSON y termina
  ai-usage --no-open    levanta el dashboard sin abrir el navegador
  ai-usage --port 4141  elige el puerto`

function parseOptions() {
  try {
    const { values } = parseArgs({
      options: {
        json: { type: 'boolean' },
        'no-open': { type: 'boolean' },
        port: { type: 'string' },
        help: { type: 'boolean', short: 'h' },
      },
    })
    const port = values.port === undefined ? undefined : Number(values.port)
    if (port !== undefined && !(Number.isInteger(port) && port > 0 && port < 65536)) {
      throw new Error(`Puerto inválido: ${values.port}`)
    }
    return { ...values, port }
  } catch (error) {
    console.error(`${error.message}\n\n${HELP}`)
    process.exit(1)
  }
}

function openBrowser(url) {
  const command = process.platform === 'darwin' ? 'open' : 'xdg-open'
  spawn(command, [url], { stdio: 'ignore', detached: true })
    .on('error', () => {})
    .unref()
}

const options = parseOptions()

if (options.help) {
  console.log(HELP)
} else if (options.json) {
  console.log(JSON.stringify(await readUsage(), null, 2))
} else {
  try {
    const url = await startServer({ port: options.port })
    console.log(`Dashboard en ${url} (Ctrl+C para cerrar)`)
    if (!options['no-open']) openBrowser(url)
  } catch (error) {
    console.error(error.code === 'EADDRINUSE' ? `El puerto ${options.port} está ocupado.` : error.message)
    process.exit(1)
  }
}
