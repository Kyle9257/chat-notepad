/** Resolve the conversation identity and display metadata supplied by DSH. */

function nonEmpty(value) {
  return typeof value === 'string' && value.trim() ? value.trim() : ''
}

export function requireConversationContext(exec) {
  const agent = exec?.agent
  const conversationId = nonEmpty(agent?.session?.id)
  if (!conversationId) {
    throw new Error('chat_notepad cannot bind this call: exec.agent.session.id is unavailable')
  }
  return {
    conversationId,
    agentId: nonEmpty(agent?.id),
    workspace: nonEmpty(agent?.session?.header?.cwd),
  }
}

export function contextPayload(context, overrides = {}) {
  const now = new Date().toISOString()
  return {
    binding: {
      host: 'dsh',
      conversationId: context.conversationId,
      agentId: context.agentId,
      workspace: context.workspace,
      status: 'bound',
    },
    conversation: {
      title: overrides.title || '',
      currentRequest: overrides.currentRequest || '',
      lastTurnId: overrides.lastTurnId || '',
    },
    runtime: {
      status: overrides.status || 'idle',
      activity: overrides.activity || '',
      tool: overrides.tool || '',
      updated: now,
    },
  }
}

export function sessionContext(session, known = {}) {
  return {
    conversationId: nonEmpty(session?.id),
    agentId: nonEmpty(known.agentId),
    workspace: nonEmpty(session?.header?.cwd) || nonEmpty(known.workspace),
  }
}
