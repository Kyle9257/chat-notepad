/** Mirror DSH conversation and agent lifecycle events into notepad context. */

import { contextPayload, sessionContext } from './host-context.js'
import { syncContext } from './desktop-cli.js'

const DEBOUNCE_MS = 120

function textFrom(value) {
  if (typeof value === 'string') return value.trim()
  if (!Array.isArray(value)) return ''
  return value.map(part => typeof part === 'string' ? part : part?.text || '').join(' ').trim()
}

function userRequestOf(data) {
  const message = data?.message
  return textFrom(data?.content || message?.content || message?.text || message)
}

function eventUpdate(event) {
  const data = event?.data || {}
  if (event?.type === 'user/message') {
    return { status: 'working', activity: '正在处理当前请求', currentRequest: userRequestOf(data) }
  }
  if (event?.type === 'tool/call' || event?.type === 'tool/ptc-dispatch-start') {
    const tool = String(data.name || data.tool || '')
    return { status: 'tool', activity: tool ? `正在执行 ${tool}` : '正在执行工具', tool }
  }
  if (event?.type === 'tool/result' || event?.type === 'tool/ptc-dispatch') {
    return { status: 'working', activity: '正在整理工具结果' }
  }
  if (event?.type === 'assistant/message') return { status: 'idle', activity: '本轮已完成' }
  if (event?.type === 'assistant/attempt') return { status: 'attention', activity: '本轮执行需要检查' }
  return undefined
}

export function registerSessionSync(ctx, executable) {
  const pending = new Map()
  const known = new Map()

  const schedule = (context, update) => {
    if (!context.conversationId) return
    const previous = pending.get(context.conversationId)
    if (previous) clearTimeout(previous.timer)
    const merged = { ...(previous?.update || {}), ...update }
    const timer = setTimeout(async () => {
      pending.delete(context.conversationId)
      try {
        await syncContext(executable, context, contextPayload(context, merged))
      } catch {
        // Lifecycle mirroring must never interrupt the host agent loop.
      }
    }, DEBOUNCE_MS)
    pending.set(context.conversationId, { timer, update: merged })
  }

  const offSession = ctx.on('session/event', (session, event) => {
    const update = eventUpdate(event)
    if (!update) return
    const context = sessionContext(session, known.get(session?.id))
    schedule(context, update)
  })
  const offStream = ctx.on('agent/assistant-stream', payload => {
    const agent = payload?.agent
    const conversationId = agent?.session?.id
    if (typeof conversationId !== 'string' || !conversationId) return
    const context = {
      conversationId,
      agentId: typeof agent.id === 'string' ? agent.id : '',
      workspace: typeof agent.session?.header?.cwd === 'string' ? agent.session.header.cwd : '',
    }
    known.set(conversationId, context)
    const type = payload?.frame?.type
    if (type === 'start') schedule(context, { status: 'thinking', activity: 'Agent 正在思考' })
    else if (type === 'chunk') schedule(context, { status: 'responding', activity: 'Agent 正在回复' })
  })

  return () => {
    offSession()
    offStream()
    for (const item of pending.values()) clearTimeout(item.timer)
    pending.clear()
  }
}
