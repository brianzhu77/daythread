// B27 (plan §3, Jazz b27-at-date-states §1): the `@` list's rows, as a pure function. Never imports React or a .tsx file,
// so node --test and scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import type { LocalDate } from '../domain/types.ts'
import { mayRead, readDate, type Reading } from '../domain/date-reading.ts'
import { pickerLabel, relativeDay } from './date-labels.ts'
import { rowTime } from './event-words.ts'
import { addDays } from './dates.ts'

export type DateItem =
  | { kind: 'date'; title: string; badge: string; reading: Reading }
  | { kind: 'hint'; title: string; subtext: string }

export const keepTypingTitle = 'Keep typing a date'
export const keepTypingSubtext = 'Nov 20 · Fri · 3pm'
const hint = (): DateItem => ({ kind: 'hint', title: keepTypingTitle, subtext: keepTypingSubtext })

/**
 * The `@` list's rows (B27), or null when it closes: the web's `dateItems` without the editor. Anchored on
 * `pageDate ?? today`; the titles carry the year that is not the page's (or today's), the badges are worded from today.
 */
export function dateItems(query: string, at: { today: LocalDate; pageDate: LocalDate | null; composing: boolean }): DateItem[] | null {
  const { today, pageDate } = at
  const anchor = pageDate ?? today
  // Mid-composition the query is pinyin on its way to 明天 or 周五: keep the list open until the word is committed.
  if (at.composing) return [hint()]
  // Nothing he could still be typing toward a date (`@brian`): the list closes and the text stays (Jazz §1).
  if (!mayRead(query, anchor)) return null
  const item = (reading: Reading, badge: string): DateItem => ({ kind: 'date', title: pickerLabel(reading.date, anchor), badge, reading })
  const reading = query ? readDate(query, anchor) : null
  if (reading) return [item(reading, reading.time ? rowTime(reading.time) : 'All day')]
  if (!query) return [0, 1, 2, 3].map(i => addDays(anchor, i)).map(date => item({ date, time: null, used: 0 }, relativeDay(date, today)))
  // On its way to a date (`Nov`, `11/`): a quiet row, since BlockNote closes a list left empty for a few keys.
  return [hint()]
}
