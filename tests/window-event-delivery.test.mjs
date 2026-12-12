import assert from 'node:assert/strict'
import { appendFileSync, mkdtempSync, readFileSync, rmSync, unlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import test from 'node:test'

import { sessionShortId } from '../lib/desktop-cli.js'
import { deliveredEventIds } from '../lib/window-event-delivery.js'
import { registerWindowEventBridge } from '../lib/window-events.js'

const pause = ms => new Promise(resolve => setTimeout(resolve, ms))

function fixture(root, conversationId, events) {
  const short = sessionShortId(conversationId)
  const dataPath = join(root, `${short}.json`)
  writeFileSync(dataPath, JSON.stringify({ session: conversationId }), 'utf8')
  const eventPath = `${dataPath}.events.jsonl`
  writeFileSync(eventPath, events.map(event => JSON.stringify(event)).join('\n') + '\n', 'utf8')
  return { dataPath, eventPath }
}

function fakeAgent(id) {
  const agent = {
    id,
    messages: [],
    session: {
      snapshotEvents() { return this.events || [] },
      events: [],
    },
    inject(message) {
      this.messages.push(message)
      this.session.events.push({
        type: 'agent/inbox/spliced',
        data: { inserted: [message] },
      })
    },
  }
  return agent
}

function createMessage(value) {
  return { id: `message-${Math.random()}`, ...value }
}

test('window edits are debounced into the owning conversation inbox', async () => {
  const root = mkdtempSync(join(tmpdir(), 'chat-notepad-events-'))
  try {
    const first = fixture(root, 'conversation-a', [
      { type: 'task.status.changed', payload: { taskId: 'old000', status: 'done' } },
      { id: 'event-a1', type: 'goal.changed', payload: { goal: 'First goal' } },
      { id: 'event-a2', type: 'task.status.changed', payload: { taskId: 'abc123', status: 'done' } },
    ])
    fixture(root, 'conversation-b', [
      { id: 'event-b1', type: 'notes.changed', payload: { notes: 'Other conversation' } },
    ])
    const agents = new Map([
      ['conversation-a', fakeAgent('agent-a')],
      ['conversation-b', fakeAgent('agent-b')],
    ])
    const stop = registerWindowEventBridge({ agents: { get: id => agents.get(id) } }, root, createMessage)
    try {
      await pause(800)
      const agentA = agents.get('conversation-a')
      const agentB = agents.get('conversation-b')
      assert.equal(agentA.messages.length, 1)
      assert.equal(agentB.messages.length, 1)
      assert.deepEqual(agentA.messages[0].source.eventIds, ['event-a1', 'event-a2'])
      assert.match(agentA.messages[0].content[0].text, /First goal/)
      assert.deepEqual(deliveredEventIds(agentA), new Set(['event-a1', 'event-a2']))
      assert.equal(readFileSync(`${first.eventPath}.cursor`, 'ascii').trim(), String(readFileSync(first.eventPath).length))
    } finally {
      stop()
    }
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})

test('unavailable agents are retried and already-injected event IDs are not repeated', async () => {
  const root = mkdtempSync(join(tmpdir(), 'chat-notepad-retry-'))
  try {
    const { eventPath } = fixture(root, 'conversation-retry', [
      { id: 'retry-event', type: 'notes.changed', payload: { notes: 'Keep this note' } },
    ])
    const agent = fakeAgent('agent-retry')
    let available = false
    const ctx = { agents: { get: () => available ? agent : undefined } }
    const stop = registerWindowEventBridge(ctx, root, createMessage)
    try {
      await pause(500)
      assert.equal(agent.messages.length, 0)
      assert.throws(() => readFileSync(`${eventPath}.cursor`, 'ascii'))

      available = true
      await pause(500)
      assert.equal(agent.messages.length, 1)
      appendFileSync(eventPath, `${JSON.stringify({ id: 'retry-event-2', type: 'goal.changed', payload: { goal: 'Updated goal' } })}\n`)
      await pause(700)
      assert.equal(agent.messages.length, 2)
      assert.deepEqual(agent.messages[1].source.eventIds, ['retry-event-2'])
      unlinkSync(`${eventPath}.cursor`)
    } finally {
      stop()
    }

    const restarted = registerWindowEventBridge(ctx, root, createMessage)
    try {
      await pause(700)
      assert.equal(agent.messages.length, 2)
    } finally {
      restarted()
    }
  } finally {
    rmSync(root, { recursive: true, force: true })
  }
})
