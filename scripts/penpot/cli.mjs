import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'

const [tool = 'list', input, ...extra] = process.argv.slice(2)
const inspect = tool === 'list' || tool === 'schema'
const client = new Client({ name: 'einkaufsliste', version: '1' })
let token
try {
  if (extra.length || (tool !== 'list' && !input)) {
    throw Error('Aufruf: just penpot [schema <Werkzeug> | <Werkzeug> <Datei.json>]')
  }
  const args = inspect ? null : JSON.parse(readFileSync(input, 'utf8').replace(/^\uFEFF/, ''))
  // Resolve Doppler in the caller's project. Only pass this one secret to the server.
  if (!inspect) {
    token = execFileSync('doppler.exe', [
      'secrets', 'get', 'PENPOT_CODEX_ACCESS_TOKEN', '--plain', '-p', 'einkaufsliste', '-c', 'dev',
    ], { encoding: 'utf8' }).trim()
    if (!token) throw Error('PENPOT_CODEX_ACCESS_TOKEN fehlt in Doppler.')
  }
  await client.connect(new StdioClientTransport({
    command: process.execPath,
    args: [join(import.meta.dirname, 'server.mjs')],
    env: {
      PENPOT_BASE_URL: 'https://design.penpot.app',
      PENPOT_ACCESS_TOKEN: token ?? 'offline',
      PENPOT_TOKENS_PATH: join(import.meta.dirname, 'colors.json'),
    },
  }))
  if (inspect) {
    const { tools } = await client.listTools()
    if (tool === 'list') console.log(tools.map(t => t.name).sort().join('\n'))
    else {
      const def = tools.find(t => t.name === input)
      if (!def) throw Error('Unbekanntes Werkzeug: ' + input)
      console.log(JSON.stringify(def, null, 2))
    }
  } else {
    const result = await client.callTool({ name: tool, arguments: args })
    const text = result.content.map(part => part.text).join('\n')
    if (result.isError) throw Error(text)
    console.log(text)
  }
} catch (error) {
  console.error(token ? error.message.replaceAll(token, '[redacted]') : error.message)
  if (!inspect) console.error('Vor erneutem Schreiben den Stand in Penpot auslesen. Auch bei "Stale write" kann die Änderung bereits gespeichert sein.')
  process.exitCode = 1
} finally {
  await client.close()
}
