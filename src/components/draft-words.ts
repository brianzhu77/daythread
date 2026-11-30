// The day draft's words, as pure functions: never imports React or a .tsx file, so node --test and
// scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import type { DraftView } from '../domain/day-draft.ts'
import type { LocalDate } from '../domain/types.ts'
import { addDays, anotherDayOptions, daysBetween, fromIso, shortLabel, weekday } from './dates.ts'
import { noticeDate } from './row-menu-model.ts'

export type DayDraftState = 'none' | 'preparing' | 'ready' | 'failed' | 'offline'

/**
 * This tab's ask for the page's draft, as the line reads it: `in-flight` (asking, within LOST_MS), `lost` (asking, past
 * LOST_MS: the reply is taken as never coming), `failed`, `done`, or null when it was never asked for here.
 */
export type DraftAskSummary = 'in-flight' | 'lost' | 'failed' | 'done' | null

/** The fixed words of the draft's line and its notices. */
export const draftWords = {
  preparing: 'Preparing…',
  ready: 'Suggestions ready',
  show: 'Show',
  applyAll: 'Apply all',
  dismiss: 'Dismiss',
  failed: 'Couldn’t draft',
  retry: 'Retry',
  offline: 'Offline',
  notApplied: 'Not applied · changed elsewhere',
  notSkipped: 'Not skipped · changed elsewhere',
  cantUndo: "Can't undo · edited since",
  added: 'Added',
  addToday: 'Add to today',
  moveTo: 'Move to',
  anotherDay: 'Another day',
  notMovedLater: 'Not moved · pick a later day',
  notMovedElsewhere: 'Not moved · changed elsewhere',
} as const

/** "3 more open": the fold of the to-dos the draft lists but does not place (`MoreOpen`'s toggle). */
export const moreOpenWords = (n: number): string => `${n} more open`
/** The `+` button's accessible name on a row under the fold. */
export const addOpenLabel = (title: string): string => `Add ${title} to today`

/** The notice once an apply is stored: `Applied`, `Applied 2`. */
export const appliedNotice = (n: number): string => (n === 1 ? 'Applied' : `Applied ${n}`)
/** The notice once a skip is stored: `Skipped`, `Skipped 3`. */
export const skippedNotice = (n: number): string => (n === 1 ? 'Skipped' : `Skipped ${n}`)

/**
 * "skipped Sat, Sun" (Jazz sketch §1): up to three days by weekday name, one more than six days before the draft's day
 * as its date ("11/14"); from four on, "skipped 5 times". `full` names every day, for the accessible name and hover.
 */
export function skippedLabel(days: readonly LocalDate[], on: LocalDate): { text: string; full: string } {
  const name = (d: LocalDate) => (daysBetween(d, on) > 6 ? `${fromIso(d).getMonth() + 1}/${fromIso(d).getDate()}` : weekday(d))
  const full = `skipped ${days.map(d => shortLabel(d)).join(', ')}`
  return { text: days.length > 3 ? `skipped ${days.length} times` : `skipped ${days.map(name).join(', ')}`, full }
}

/** The line's state from the stored draft's view, this tab's ask and whether it is offline. */
export function draftLineState(view: Pick<DraftView, 'status' | 'items'> | null, ask: DraftAskSummary, offline: boolean): DayDraftState {
  return offline && !view ? 'offline' : ask === 'in-flight' && !view?.items.length ? 'preparing'
    // A failed or lost ask here shows Retry at once (he may be looking at the page); a tab coming back asks again first.
    : !view ? (ask !== null && ask !== 'done' ? 'failed' : 'none') : view.status === 'failed' ? 'failed' : 'ready'
}

/** What the line says: `count` is `1 suggestion` / `N suggestions` (null for none), then `Couldn’t draft` or `Offline`. */
export type DraftLineWords = { kind: 'preparing' } | { kind: 'held' } | { kind: 'segments'; count: string | null; failed: boolean; offline: boolean }

/**
 * The line's words for `state`, with `shown` suggestions still his to decide and `held` when they arrived while he was
 * typing and wait for Show. Null when the line says nothing.
 */
export function draftLineWords(state: DayDraftState, shown: number, held: boolean): DraftLineWords | null {
  if (state === 'none') return null
  if (state === 'preparing') return { kind: 'preparing' }
  if (held) return { kind: 'held' }
  const count = shown > 0 ? `${shown} suggestion${shown === 1 ? '' : 's'}` : null
  const failed = state === 'failed', offline = state === 'offline'
  return count || failed || offline ? { kind: 'segments', count, failed, offline } : null
}

/**
 * The days Another day and Move to offer: the row menu's Another day options for `today`, less tomorrow (a skip already
 * means "not today"), after `on` (the draft's day). Monday to Thursday: the Saturday and the next Monday; Friday and
 * Saturday: the next Monday; Sunday: none.
 */
export function moveDays(today: LocalDate, on: LocalDate): LocalDate[] {
  return anotherDayOptions(today).map(o => o.date).filter(d => d !== addDays(today, 1) && d > on)
}
/** The first day Pick… lets him choose: the day after the later of today and the draft's day. */
export function pickerFirstDay(today: LocalDate, on: LocalDate): LocalDate {
  return addDays(today > on ? today : on, 1)
}

/** The row's label (`todos` ≥ 1 of `items`): `Move to` when every item is a to-do, `Move the to-do to` for one of several, `Move 2 to-dos to`. */
export function moveLabel(todos: number, items: number): string {
  return todos === items ? draftWords.moveTo : todos === 1 ? 'Move the to-do to' : `Move ${todos} to-dos to`
}
/** `Moved to Mon, Nov 30`, `Moved 2 to Mon, Nov 30`, then ` · 1 changed elsewhere` when `left` > 0 (`noticeDate`). */
export function movedNotice(moved: number, date: LocalDate, left: number): string {
  return `${moved > 1 ? `Moved ${moved} to` : 'Moved to'} ${noticeDate(date)}${left > 0 ? ` · ${left} changed elsewhere` : ''}`
}
/** A day's accessible name in a row of days: `Move to Sat, Nov 28`. */
export const moveDayLabel = (label: string, date: LocalDate): string => `${label} ${noticeDate(date)}`
/** Pick…'s accessible name: `Move to another day`. */
export const moveAnotherDayLabel = (label: string): string => `${label} another day`
