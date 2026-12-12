/** Receive structured actions written by the desktop window. */

import { closeSync, existsSync, fstatSync, openSync, readFileSync, readSync, watch } from 'node:fs'
import { join } from 'node:path'

const SUFFIX = '.events.jsonl'

function conversationIdFor(eventPath) {
  const dataPath = eventPath.slice(0, -SUFFIX.length)
  try {
    const data = JSON.parse(readFileSync(dataPath, 'utf8'))
    return typeof data.session === 'string' ? data.session : ''
  } catch {
    return ''
  }
}

export function registerWindowEventBridge(ctx, directory) {
  const offsets = new Map()
  const tails = new Map()

  const consume = filename => {
    if (typeof filename !== 'string' || !filename.endsWith(SUFFIX)) return
    const eventPath = join(directory, filename)
    if (!existsSync(eventPath)) return
    let handle
    try {
      handle = openSync(eventPath, 'r')
      const size = fstatSync(handle).size
      const offset = Math.min(offsets.get(eventPath) || 0, size)
      if (size === offset) return
      const buffer = Buffer.alloc(size - offset)
      readSync(handle, buffer, 0, buffer.length, offset)
      offsets.set(eventPath, size)
      const conversationId = conversationIdFor(eventPath)
      if (!conversationId) return
      const lines = `${tails.get(eventPath) || ''}${buffer.toString('utf8')}`.split(/\r?\n/)
      tails.set(eventPath, lines.pop() || '')
      for (const line of lines) {
        if (!line.trim()) continue
        try {
          ctx.emit('chat-notepad/window-event', conversationId, JSON.parse(line))
        } catch {
          // A partial trailing line is retried on the next append.
        }
      }
    } catch {
      // The window can rotate or close the file between notification and read.
    } finally {
      if (handle !== undefined) closeSync(handle)
    }
  }

  const watcher = watch(directory, { persistent: false }, (_kind, filename) => consume(filename))
  return () => {
    watcher.close()
    offsets.clear()
    tails.clear()
  }
}
