import assert from 'node:assert/strict'
import test from 'node:test'

import { contextPayload, requireConversationContext } from '../lib/host-context.js'

test('conversation ownership uses agent.session.id instead of agent.id', () => {
  const context = requireConversationContext({
    agent: { id: 'agent-1', session: { id: 'conversation-2', header: { cwd: 'D:/repo' } } },
  })
  assert.deepEqual(context, {
    conversationId: 'conversation-2',
    agentId: 'agent-1',
    workspace: 'D:/repo',
  })
})

test('missing conversation identity fails explicitly', () => {
  assert.throws(() => requireConversationContext({ agent: { id: 'agent-only' } }), /session\.id/)
})

test('context payload records binding and runtime state separately', () => {
  const payload = contextPayload(
    { conversationId: 'c', agentId: 'a', workspace: 'D:/repo' },
    { status: 'tool', activity: 'Running tests', tool: 'exec' },
  )
  assert.equal(payload.binding.status, 'bound')
  assert.equal(payload.runtime.status, 'tool')
  assert.equal(payload.runtime.tool, 'exec')
})
