// What is blocked, and the words it is drawn with, as pure functions: never imports React or a .tsx file, so node --test
// and scripts/export-core-fixtures.ts reach it.
import { blockedNow, blockersOf, loopReason, type Blocked } from '../domain/task-links.ts'
import { todoRowId } from '../domain/todos-source.ts'
import { liveTaskIds } from '../domain/workspace.ts'
import type { Task, Workspace } from '../domain/types.ts'

const worked = new WeakMap<Workspace, Map<string, Blocked>>()
/** Every to-do blocked now, worked out once for each copy of the workspace. */
export function blockedIn(ws: Workspace): Map<string, Blocked> {
  let found = worked.get(ws)
  if (!found) { found = blockedNow(ws, liveTaskIds(ws)); worked.set(ws, found) }
  return found
}

/** `Blocked by <title>` for one blocker, `Blocked by <n>` for more. */
export const blockedByWords = (blocked: Blocked): string =>
  blocked.by.length === 1 ? `Blocked by ${blocked.by[0]!.title}` : `Blocked by ${blocked.by.length}`

/** Its blockers that are still to-dos, in force or not: what the picker ticks, and the menu counts. */
export const linkedBlockers = (ws: Workspace, taskId: string): Task[] => blockersOf(ws, taskId).flatMap(id => ws.tasks.find(t => t.id === id) ?? [])
/** What would make a loop as this to-do's blocker, by To-dos row id, with why: greyed in a picker rather than refused after (Jazz). */
export function loopsFor(ws: Workspace, taskId: string): Map<string, string> {
  const linked = blockersOf(ws, taskId)
  return new Map(ws.tasks.flatMap(t => { const why = t.id !== taskId && !linked.includes(t.id) ? loopReason(ws, taskId, t.id) : null; return why ? [[todoRowId(t.id), why] as const] : [] }))
}
export const blockedByLabel = (ws: Workspace, taskId: string): string => { const n = linkedBlockers(ws, taskId).length; return n ? `Blocked by ${n}…` : 'Blocked by…' }

/** What the picker offers, in the workspace's order: not itself; one in Trash only while it's linked, so it can be taken off. */
export function blockerOptions(ws: Workspace, taskId: string): Task[] {
  const live = liveTaskIds(ws), linked = linkedBlockers(ws, taskId).map(t => t.id)
  return ws.tasks.filter(t => t.id !== taskId && t.title.trim() && (live.has(t.id) || linked.includes(t.id)))
}

/** What closing the picker sends: the picked not linked, in picked order, and the linked not picked, in link order. */
export function blockerChange(linked: readonly string[], picked: readonly string[]): { add: string[]; remove: string[] } {
  return { add: picked.filter(id => !linked.includes(id)), remove: linked.filter(id => !picked.includes(id)) }
}

/**
 * The picker for one to-do as a client draws it: its words, its menu item's label, what is ticked, and every option with
 * why it can't be picked (`null` when it can). Null when the to-do is gone.
 */
export function blockerPicker(ws: Workspace, taskId: string): { title: string; label: string; linked: string[]; options: { taskId: string; words: string; why: string | null }[] } | null {
  const task = ws.tasks.find(t => t.id === taskId)
  if (!task) return null
  const unavailable = loopsFor(ws, taskId)
  return {
    title: task.title,
    label: blockedByLabel(ws, taskId),
    linked: linkedBlockers(ws, taskId).map(t => t.id),
    options: blockerOptions(ws, taskId).map(t => ({ taskId: t.id, words: t.title, why: unavailable.get(todoRowId(t.id)) ?? null })),
  }
}
