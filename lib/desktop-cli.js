/** Locate and invoke the portable desktop application. */

import { spawn } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, mkdirSync, readFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

export const INSTALL_HINT = '没找到 Chat Notepad 桌面程序（%LOCALAPPDATA%\\ChatNotepad）。'
  + '请先安装 Windows 便携包，或用 CHAT_NOTEPAD_EXE 指向 chat-notepad.exe。'

export function dataDirectory() {
  const base = process.env.LOCALAPPDATA || join(homedir(), 'AppData', 'Local')
  const directory = join(base, 'ChatNotepad', 'data', 'sessions')
  mkdirSync(directory, { recursive: true })
  return directory
}

export function sessionShortId(sessionId) {
  return createHash('sha256').update(sessionId, 'utf8').digest('hex').slice(0, 8)
}

export function dataPathFor(sessionId) {
  const directory = dataDirectory()
  return join(directory, `${sessionShortId(sessionId)}.json`)
}

export function resolveExecutable() {
  const override = process.env.CHAT_NOTEPAD_EXE
  if (override && existsSync(override)) return override
  if (process.platform !== 'win32') return undefined
  const root = join(process.env.LOCALAPPDATA || join(homedir(), 'AppData', 'Local'), 'ChatNotepad')
  const activePath = join(root, 'active.txt')
  if (!existsSync(activePath)) return undefined
  const version = readFileSync(activePath, 'ascii').trim()
  const executable = join(root, 'versions', version, 'chat-notepad.exe')
  return version && existsSync(executable) ? executable : undefined
}

export function runCli(executable, argv, timeoutMs = 20_000) {
  return new Promise(resolve => {
    const child = spawn(executable, argv, { windowsHide: true, stdio: ['ignore', 'pipe', 'pipe'] })
    let output = ''
    const timer = setTimeout(() => {
      child.kill()
      output += '\n（命令超时，已终止）'
    }, timeoutMs)
    child.stdout.setEncoding('utf8')
    child.stderr.setEncoding('utf8')
    child.stdout.on('data', chunk => { output += chunk })
    child.stderr.on('data', chunk => { output += chunk })
    child.on('error', error => {
      clearTimeout(timer)
      resolve({ code: 1, output: `${output}\n${error.message}`.trim() })
    })
    child.on('close', code => {
      clearTimeout(timer)
      resolve({ code: code ?? 1, output: output.trim() })
    })
  })
}

export async function runForConversation(executable, conversationId, argv) {
  return runCli(executable, [
    ...argv,
    '--data', dataPathFor(conversationId),
    '--session', conversationId,
  ])
}

export function syncContext(executable, context, payload) {
  return runForConversation(executable, context.conversationId, [
    'context', '--context-json', JSON.stringify(payload),
  ])
}
