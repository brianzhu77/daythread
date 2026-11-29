// How a day's events are worded, as pure functions: never imports React or a .tsx file, so node --test and
// scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import { broughtInsertIndex, flatNodes, inlineText, pageNodes, sectionRange, type EditorNode } from '../domain/editor-document.ts'
import type { DayEvent, EventLine, Page, Workspace } from '../domain/types.ts'
import { fromIso } from './dates.ts'
import { displayPageTitle } from './page-title-words.ts'

/** "3 PM", "3:30 PM": the chip's and the strip's time. */
export const shortTime = (time: string) => {
  const [h, m] = time.split(':').map(Number) as [number, number]
  return `${h % 12 || 12}${m ? `:${String(m).padStart(2, '0')}` : ''} ${h < 12 ? 'AM' : 'PM'}`
}

/** The heading titled "Events" on a page, by its text: a display anchor, never a stored role. */
export function eventsHeading(doc: readonly EditorNode[]): EditorNode | undefined {
  return doc.find(n => n.type === 'heading' && inlineText(n.content).trim().toLowerCase() === 'events')
}

/**
 * Today's events as the strip's one line: the first two, and `All day` after a lone one with no time; `more` counts
 * the rest. Null when the day has none.
 */
export function eventsLine(events: DayEvent[]): { text: string; more: string | null } | null {
  if (!events.length) return null
  const named = events.slice(0, 2).map(e => `${e.time ? `${shortTime(e.time)} ` : ''}${e.title || 'Untitled event'}`)
  const parts = [...named, ...(events.length === 1 && !events[0]!.time ? ['All day'] : [])]
  return { text: parts.join(' · '), more: events.length > 2 ? `+${events.length - 2} more` : null }
}

/**
 * Where the rows go: after the block `afterId` (`null`: the top of the page). `labelled`: not under an Events heading,
 * so the rows carry their own "Events" label. A block that isn't there (yet) means the page's end.
 */
export type EventsAnchor = { afterId: string | null; labelled: boolean }

/**
 * The rows a page shows: the day's events, less any whose chip sits under this same page's Events heading (that line
 * already is the row, Jazz §3).
 */
export function rowsFor(page: Page, events: DayEvent[]): DayEvent[] {
  const own = new Set(eventsSection(pageNodes(page)).map(n => n.id))
  return events.filter(e => !(e.line && e.line.pageId === page.id && own.has(e.line.lineId)))
}
/**
 * Where a day page shows its events: under its Events heading; with none (B75, his own template), right after the
 * carried to-dos and brought lines, under their heading, never under a label of his; labelled "Events".
 */
export function eventsAnchor(doc: readonly EditorNode[], tasks: ReadonlySet<string>): EventsAnchor {
  const heading = eventsHeading(doc)
  if (heading) return { afterId: heading.id, labelled: false }
  const at = broughtInsertIndex(doc, tasks)
  return { afterId: at > 0 ? doc[at - 1]!.id : null, labelled: true }
}
function eventsSection(doc: readonly EditorNode[]): EditorNode[] {
  const h = eventsHeading(doc)
  return h ? flatNodes(sectionRange(doc, h.id).slice(1)) : []
}
/** The nearest heading above a line, for "↗ Thu, Oct 22 · Notes". */
export function sectionTitleOf(page: Page, lineId: string): string {
  let heading = ''
  for (const n of pageNodes(page)) {
    if (n.type === 'heading') heading = inlineText(n.content).trim()
    if (n.id === lineId || flatNodes(n.children ?? []).some(c => c.id === lineId)) return heading
  }
  return ''
}

export const rowTime = (time: string | null) => {
  if (!time) return 'All day'
  const [h, m] = time.split(':').map(Number) as [number, number]
  return `${h % 12 || 12}:${String(m).padStart(2, '0')} ${h < 12 ? 'AM' : 'PM'}`
}

/** The row's link back (Jazz §3): "↗ Thu, Oct 22 · Notes", "↗ Trip notes" on a document page, "↗ in Notes" here. */
export function backLabel(ws: Workspace, page: Page | null, line: EventLine): string {
  const from = ws.pages.find(p => p.id === line.pageId)
  const section = from ? sectionTitleOf(from, line.lineId) : ''
  if (page && from?.id === page.id) return section ? `in ${section}` : 'on this page'
  const where = from?.type === 'daily' && from.date ? fromIso(from.date).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric' }) : from ? displayPageTitle(from) : ''
  return section && from?.type === 'daily' ? `${where} · ${section}` : where
}
