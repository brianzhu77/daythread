// The day screen's branch choice, as a pure function: never imports React or a .tsx file, so node --test and
// scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import { getDayView } from '../domain/workspace.ts'
import type { LocalDate, Workspace } from '../domain/types.ts'

export type DayScreenState = 'page' | 'future' | 'trash' | 'make'

/**
 * In this order: the date's live page (getDayView's page, the domain's own rule); else a later day, which is never made by
 * looking at it (date navigation rules R7); else a page of the date in Trash, which holds the date until he says
 * otherwise (B16); else the page is to be made.
 */
export function dayScreenState(workspace: Workspace, date: LocalDate, today: LocalDate): DayScreenState {
  if (getDayView(workspace, date).page) return 'page'
  if (date > today) return 'future'
  if (workspace.pages.some(p => p.type === 'daily' && p.date === date && p.trashedAt)) return 'trash'
  return 'make'
}
