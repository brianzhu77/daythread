// The words of a date chip and of the date picker, as pure functions: never imports React or a .tsx file, so node --test
// and scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import type { LocalDate } from '../domain/types.ts'
import { addDays, fromIso } from './dates.ts'

/** The picker's date (Jazz §1): "Thu, Nov 20", with the year when it isn't the page's (or today's) year. */
export function pickerLabel(date: LocalDate, yearOf: LocalDate): string {
  return fromIso(date).toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', ...(yearOf.slice(0, 4) === date.slice(0, 4) ? {} : { year: 'numeric' }) })
}
/** The picker's quiet right label for a suggested day: "Today", "Tomorrow", "in 3 days", "2 days ago". */
export function relativeDay(date: LocalDate, today: LocalDate): string {
  const n = Math.round((fromIso(date).getTime() - fromIso(today).getTime()) / 86_400_000)
  return n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : n === -1 ? 'Yesterday' : n > 0 ? `in ${n} days` : `${-n} days ago`
}
/** The chip's own label (Jazz §2): "Thu, Nov 20 · 3 PM", "Today", "Tomorrow"; the year only off the page's year. */
export function chipLabel(date: LocalDate, time: string | null, today: LocalDate, pageDate: LocalDate | null): string {
  const d = fromIso(date)
  const day = date === today ? 'Today' : date === addDays(today, 1) ? 'Tomorrow'
    : d.toLocaleDateString('en-US', { weekday: 'short', month: 'short', day: 'numeric', ...(pageDate?.slice(0, 4) === date.slice(0, 4) || (!pageDate && today.slice(0, 4) === date.slice(0, 4)) ? {} : { year: 'numeric' }) })
  if (!time) return day
  const [h, m] = time.split(':').map(Number) as [number, number]
  return `${day} · ${h % 12 || 12}${m ? `:${String(m).padStart(2, '0')}` : ''} ${h < 12 ? 'AM' : 'PM'}`
}
