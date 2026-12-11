// B27 (docs/plan/b27-at-date-plan.md, revision 2): a `@date` chip in a line is an inline `dateMention` holding
// `{ eventId, date, time }`, the only thing stored. The events it makes are read from the documents, not kept in sync.
import type { LocalDate } from './types.ts'
import type { Reading } from './date-reading.ts'

export interface DateMention { eventId: string; date: LocalDate; time: string | null }

const isoDate = /^\d{4}-\d{2}-\d{2}$/, hhmm = /^([01]\d|2[0-3]):[0-5]\d$/
export function validDate(value: unknown): value is LocalDate {
  if (typeof value !== 'string' || !isoDate.test(value)) return false
  const [y, m, d] = value.split('-').map(Number) as [number, number, number]
  const at = new Date(Date.UTC(y, m - 1, d))
  return at.getUTCFullYear() === y && at.getUTCMonth() === m - 1 && at.getUTCDate() === d
}
export const validTime = (value: unknown): value is string => typeof value === 'string' && hhmm.test(value)

/** The chip in one inline item, or null: anything malformed (no id, an impossible date, a bad time) is not a chip. */
export function readMention(item: unknown): DateMention | null {
  if (!item || typeof item !== 'object' || (item as { type?: unknown }).type !== 'dateMention') return null
  const p = ((item as { props?: Record<string, unknown> }).props ?? {})
  const eventId = typeof p.eventId === 'string' ? p.eventId : ''
  if (!eventId || !validDate(p.date)) return null
  return { eventId, date: p.date, time: validTime(p.time) ? p.time : null }
}

const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
/** `15:00` → `3pm`, `09:30` → `9:30am`, `12:00` → `12pm`, `00:15` → `12:15am`. */
export function timeLabel(time: string): string {
  const [h, m] = time.split(':').map(Number) as [number, number]
  return `${h % 12 || 12}${m ? `:${String(m).padStart(2, '0')}` : ''}${h < 12 ? 'am' : 'pm'}`
}
/**
 * The chip as stored text (Lead 0a513a83, Jazz): `@Nov 20`, `@Nov 20 3pm`, and the year when it isn't the year of the
 * page holding the line (`@Jan 5, 2027`). A page with no date (a document) always gets the year. No weekday and no
 * "Today": plain text isn't redrawn the next day.
 */
export function mentionText(m: Pick<DateMention, 'date' | 'time'>, pageDate: LocalDate | null | undefined): string {
  const [y, mo, d] = m.date.split('-').map(Number) as [number, number, number]
  const year = pageDate && pageDate.slice(0, 4) === String(y) ? '' : `, ${y}`
  return `@${months[mo - 1]} ${d}${year}${m.time ? ` ${timeLabel(m.time)}` : ''}`
}


/**
 * What follows a chip made from `@query`: the words the reading did not use (`rest`), after a space unless they start
 * with one; with none, a space unless `next` (the character after the query, '' at the line's end) is white space. The
 * web's editor makes the chip with it (`chooseDate`), and `withDateChip` applies it to the stored words.
 */
export function chipTail(rest: string, next: string): string {
  return rest ? (/^\s/.test(rest) ? rest : ` ${rest}`) : /\s/.test(next) ? '' : ' '
}

type Inline = Record<string, unknown>
const isText = (item: Inline): item is Inline & { text: string } => item.type === 'text' && typeof item.text === 'string'
const isLink = (item: Inline): item is Inline & { content: unknown[] } => item.type === 'link' && Array.isArray(item.content)
/** An item's words, a token (a chip, a page link) one UTF-16 unit, as the editor counts it. */
const wordsOf = (item: Inline): string => isText(item) ? item.text : isLink(item) ? (item.content as Inline[]).map(wordsOf).join('') : '\ufffc'
/** A plain run: no fields but its words, and no styles. */
const isPlain = (item: Inline | undefined): item is Inline & { text: string } =>
  !!item && isText(item) && Object.keys(item).every(k => k === 'type' || k === 'text' || k === 'styles')
  && typeof item.styles === 'object' && item.styles !== null && Object.keys(item.styles).length === 0

/** The content cut at `at` (UTF-16 units): a run or a link straddling it becomes two with its fields. */
function cut(content: Inline[], at: number): [Inline[], Inline[]] {
  const before: Inline[] = [], after: Inline[] = []
  let pos = 0
  for (const item of content) {
    const length = wordsOf(item).length
    if (pos + length <= at) before.push(item)
    else if (pos >= at) after.push(item)
    else if (isText(item)) { before.push({ ...item, text: item.text.slice(0, at - pos) }); after.push({ ...item, text: item.text.slice(at - pos) }) }
    else if (isLink(item)) { const [l, r] = cut(item.content as Inline[], at - pos); before.push({ ...item, content: l }); after.push({ ...item, content: r }) }
    pos += length
  }
  return [before, after]
}

/**
 * The stored words with `range` (`@query`, UTF-16 units, a token one unit) replaced by the chip and `chipTail`'s words,
 * as the web's editor saves them (measured, docs/plan/native-phase-1f3b.md, Task 1); and the caret after them. The
 * added words are a plain run, joined only to a plain run after them: ProseMirror's `schema.text(after)` carries no marks.
 */
export function withDateChip(content: unknown[], range: [number, number], reading: Reading, eventId: string): { content: unknown[]; caret: number } {
  const items = content as Inline[]
  const words = items.map(wordsOf).join('')
  const tail = chipTail(words.slice(range[0] + 1, range[1]).slice(reading.used), words.slice(range[1], range[1] + 1))
  const [before, rest] = cut(items, range[0])
  const [, after] = cut(rest, range[1] - range[0])
  const chip = { type: 'dateMention', props: { eventId, date: reading.date, time: reading.time ?? '' } }
  const [first, ...others] = after
  const tailRuns = !tail ? after : isPlain(first) ? [{ type: 'text', text: tail + first.text, styles: {} }, ...others] : [{ type: 'text', text: tail, styles: {} }, ...after]
  return { content: [...before, chip, ...tailRuns], caret: range[0] + 1 + tail.length }
}
