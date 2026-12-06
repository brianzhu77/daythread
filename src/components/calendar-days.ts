// The Calendar screen's words and rules, as pure functions: never imports React or a .tsx file, so node --test and
// scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import { pagePreview } from '../domain/page-tree.ts'
import { getCalendarTasks, plannedOn } from '../domain/workspace.ts'
import type { LocalDate, Page, Workspace } from '../domain/types.ts'
import { addDays, deadlinePassed, fromIso, taskDateTag, weekday } from './dates.ts'

// Days shown per screen; "Later" extends the list through the URL.
export const DAYS_SHOWN = 10

export const loadingWords = 'Loading calendar…'

/** `Dec 5`. */
export function monthDay(date: LocalDate): string {
  return fromIso(date).toLocaleDateString('en-US', { month: 'short', day: 'numeric' })
}

/** `Saturday`. */
export function fullWeekday(date: LocalDate): string {
  return fromIso(date).toLocaleDateString('en-US', { weekday: 'long' })
}

export type RelativeWord = 'Today' | 'Tomorrow' | 'Yesterday'

export function relativeWord(date: LocalDate, today: LocalDate): RelativeWord | null {
  return date === today ? 'Today' : date === addDays(today, 1) ? 'Tomorrow' : date === addDays(today, -1) ? 'Yesterday' : null
}

/** The card's title: the relative word, else the short weekday (`Mon`). */
export function cardTitle(date: LocalDate, today: LocalDate): string {
  return relativeWord(date, today) ?? weekday(date)
}

/** First written lines of the page, for the card (task rows are listed below it). */
export function cardPreview(page: Page): string {
  return pagePreview(page, 2, 160)
}

/** A past day's sentence: without the history query an empty past day would read as "nothing was planned". */
export function historyWords(hasPage: boolean): string {
  return hasPage ? 'Task history not shown yet.' : 'No page for this day · task history not shown yet.'
}

/** The date's live page as the Calendar reads it. */
export function calendarPage(workspace: Workspace, date: LocalDate): Page | null {
  return workspace.pages.find(p => p.type === 'daily' && p.date === date && !p.trashedAt) ?? null
}

export interface CalendarRow { taskId: string; words: string; tag: string | null; passed: boolean }
export interface CalendarDay {
  date: LocalDate; monthDay: string; relative: RelativeWord | null; weekday: string
  unopened: boolean; card: { title: string; preview: string } | null; history: string | null; rows: CalendarRow[]
}

/**
 * The days from `from` as the screen draws them. A later day without a live page is unopened. A live page with a
 * non-empty preview gets a card. A past day gets its history sentence and no rows (the placements as they were that day,
 * feature map K3, are not in the domain yet); today and later days list `getCalendarTasks`, each row tagged as DateTag
 * tags it on the Calendar (today's page date, the to-do's planned day).
 */
export function calendarDays(workspace: Workspace, from: LocalDate, today: LocalDate): CalendarDay[] {
  return Array.from({ length: DAYS_SHOWN }, (_, i) => {
    const date = addDays(from, i)
    const page = calendarPage(workspace, date)
    const preview = page ? cardPreview(page) : ''
    const past = date < today
    return {
      date,
      monthDay: monthDay(date),
      relative: relativeWord(date, today),
      weekday: fullWeekday(date),
      unopened: date > today && !page,
      card: preview ? { title: cardTitle(date, today), preview } : null,
      history: past ? historyWords(Boolean(page)) : null,
      rows: past
        ? []
        : getCalendarTasks(workspace, date).map(task => ({
            taskId: task.id,
            words: task.title,
            tag: taskDateTag(task, today, today, plannedOn(workspace, task.id)) || null,
            passed: deadlinePassed(task, today),
          })),
    }
  })
}
