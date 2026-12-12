/** Deliver structured desktop edits to their owning live DSH agent. */

import {
  closeSync,
  fstatSync,
  openSync,
  readFileSync,
  readSync,
  readdirSync,
  writeFileSync,
} from 'node:fs'
import { join } from 'node:path'
import { deliveredEventIds, windowEventsMessage } from './window-event-delivery.js'
import { sessionShortId } from './desktop-cli.js'

const SUFFIX = '.events.jsonl'
const QUIET_MS = 350
const POLL_MS = 250

function readCursor(eventPath) {
  try {
    const value = Number(readFileSync(`${eventPath}.cursor`, 'ascii').trim())
    return Number.isSafeInteger(value) && value >= 0 ? value : 0
  } catch {
    return 0
  }
}

function writeCursor(eventPath, offset) {
  const target = `${eventPath}.cursor`
  // Direct replacement works on Windows; inbox event IDs make retries idempotent.
  writeFileSync(target, String(offset), 'ascii')
}

function readSessionId(eventPath) {
  const dataPath = eventPath.slice(0, -SUFFIX.length)
  try {
    const session = JSON.parse(readFileSync(dataPath, 'utf8')).session
    const short = dataPath.split(/[\\/]/).pop()?.replace(/\.json$/, '')
    return typeof session === 'string' && session && sessionShortId(session) === short ? session : ''
  } catch {
    return ''
  }
}

export function registerWindowEventBridge(ctx, directory, createUserMessage) {
  const files = new Map()
  let disposed = false

  const stateFor = eventPath => {
    let state = files.get(eventPath)
    if (!state) {
      const cursor = readCursor(eventPath)
      state = { readOffset: cursor, remainder: Buffer.alloc(0), pending: [], lastAppendAt: 0 }
      files.set(eventPath, state)
    }
    return state
  }

  const scanFile = eventPath => {
    const state = stateFor(eventPath)
    let handle
    try {
      handle = openSync(eventPath, 'r')
      const size = fstatSync(handle).size
      if (size < state.readOffset) {
        state.readOffset = 0
        state.remainder = Buffer.alloc(0)
        state.pending = []
        writeCursor(eventPath, 0)
      }
      if (size === state.readOffset) return
      const previousOffset = state.readOffset
      const buffer = Buffer.alloc(size - previousOffset)
      readSync(handle, buffer, 0, buffer.length, previousOffset)
      state.readOffset = size
      state.lastAppendAt = Date.now()
      const baseOffset = previousOffset - state.remainder.length
      const combined = Buffer.concat([state.remainder, buffer])
      let lineStart = 0
      for (let index = 0; index < combined.length; index += 1) {
        if (combined[index] !== 0x0a) continue
        const line = combined.subarray(lineStart, index).toString('utf8').replace(/\r$/, '')
        const endOffset = baseOffset + index + 1
        if (line.trim()) {
          try {
            const event = JSON.parse(line)
            state.pending.push({ event: typeof event.id === 'string' && event.id ? event : null, endOffset })
          } catch {
            state.pending.push({ event: null, endOffset })
          }
        } else {
          state.pending.push({ event: null, endOffset })
        }
        lineStart = index + 1
      }
      state.remainder = combined.subarray(lineStart)
    } catch {
      // A window may close or replace its event file during a scan.
    } finally {
      if (handle !== undefined) closeSync(handle)
    }
  }

  const deliver = (eventPath, state) => {
    if (!state.pending.length || Date.now() - state.lastAppendAt < QUIET_MS) return
    const conversationId = readSessionId(eventPath)
    if (!conversationId) return
    const agent = ctx.agents?.get(conversationId)
    if (!agent || typeof agent.inject !== 'function') return

    const pending = state.pending
    const validEvents = pending.map(item => item.event).filter(Boolean)
    const alreadyDelivered = deliveredEventIds(agent)
    const remaining = validEvents.filter(event => !alreadyDelivered.has(event.id))
    try {
      if (remaining.length) agent.inject(windowEventsMessage(remaining, createUserMessage))
      const endOffset = pending.at(-1).endOffset
      writeCursor(eventPath, endOffset)
      state.pending = []
    } catch {
      // Leave the batch pending; a later scan retries without advancing its cursor.
    }
  }

  const scan = () => {
    if (disposed) return
    let names
    try {
      names = readdirSync(directory)
    } catch {
      return
    }
    for (const name of names) {
      if (!name.endsWith(SUFFIX)) continue
      const eventPath = join(directory, name)
      scanFile(eventPath)
      deliver(eventPath, stateFor(eventPath))
    }
  }

  scan()
  const timer = setInterval(scan, POLL_MS)
  timer.unref?.()
  return () => {
    disposed = true
    clearInterval(timer)
    files.clear()
  }
}
