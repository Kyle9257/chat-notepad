/** Format and deliver desktop edits through DSH's durable agent inbox. */

export const WINDOW_EVENT_SOURCE = 'plugin:chat-notepad'

export function deliveredEventIds(agent) {
  const delivered = new Set()
  for (const event of agent?.session?.snapshotEvents?.() || []) {
    if (event.type !== 'agent/inbox/spliced') continue
    const inserted = event.data?.inserted
    if (!Array.isArray(inserted)) continue
    for (const message of inserted) {
      if (message?.source?.kind !== WINDOW_EVENT_SOURCE) continue
      const ids = message.source.eventIds
      if (Array.isArray(ids)) {
        for (const id of ids) if (typeof id === 'string') delivered.add(id)
      } else if (typeof message.source.eventId === 'string') {
        delivered.add(message.source.eventId)
      }
    }
  }
  return delivered
}

export function windowEventsMessage(events, createUserMessage) {
  const eventIds = events.map(event => event.id)
  const updates = events.map(({ id, type, time, payload }) => ({ id, type, time, payload }))
  const content = [
    'The user changed the Conversation Notepad in the desktop window for this conversation.',
    'Use these changes as the latest tracker context on your next step. A status marked done is the user-edited tracker state; do not claim work was performed unless it was.',
    JSON.stringify(updates, null, 2),
  ].join('\n\n')
  return createUserMessage({
    content: [{ type: 'text', text: content }],
    source: { kind: WINDOW_EVENT_SOURCE, eventIds },
  })
}
