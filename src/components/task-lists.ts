// The Tasks screen's words and rules, as pure functions: never imports React or a .tsx file, so node --test and
// scripts/export-core-fixtures.ts reach it (the native app is held to the cases made from it).
import { asTaskTree, taskAncestry } from '../domain/task-tree.ts'
import { getUpcomingByDate, type UpcomingKind } from '../domain/upcoming.ts'
import { todoLine } from '../domain/todos-source.ts'
import { getDayView, plannedOn } from '../domain/workspace.ts'
import type { LocalDate, Task, Workspace } from '../domain/types.ts'
import { blockedByLabel, blockedByWords, blockedIn } from './blockers-view.ts'
import { addDays, anotherDayOptions, daysBetween, deadlinePassed, longLabel, shortLabel, taskDateTag } from './dates.ts'
import { heldWorkspace, type Ticks } from './task-ticks.ts'
import { repeatMarkName, repeatMenuLabel, repeatsIn } from './todo-repeat-view.ts'

export const taskViews = ['today', 'upcoming', 'open', 'paused'] as const
export type TaskView = (typeof taskViews)[number]

export const viewLabels: Record<TaskView, string> = { today: 'Today', upcoming: 'Upcoming', open: 'Open', paused: 'Not today' }

export const emptySentences: Record<TaskView, string> = {
  today: 'Nothing planned for today.',
  upcoming: 'Nothing planned, starting or due after today.',
  open: 'No open tasks.',
  paused: 'Nothing set aside.',
}

export const loadingWords = 'Loading tasks…'

const kindLabels: Record<UpcomingKind, string> = { do: 'Do', start: 'Start', due: 'Due' }

/** 01 §76 order: Do, then Start · Due, except Due leads once the deadline is within 2 days (past included). */
export function upcomingLabel(task: Pick<Task, 'deadlineOn'>, kinds: readonly UpcomingKind[], today: LocalDate): string {
  const dueFirst = task.deadlineOn !== null && daysBetween(today, task.deadlineOn) <= 2
  const order: UpcomingKind[] = dueFirst ? ['do', 'due', 'start'] : ['do', 'start', 'due']
  return order.filter(k => kinds.includes(k)).map(k => kindLabels[k]).join(' · ')
}

export const markDoneLabel = (title: string): string => `Mark ${title} done`
export const actionsLabel = (title: string): string => `Actions for ${title}`

/** `↳ <title>` above a sub-task's words; null when the title is blank after `trim()` (ParentLine's rule). */
export function parentLine(title: string | undefined): string | null {
  return title?.trim() ? `↳ ${title}` : null
}

export type TaskMenuIntent = { kind: 'plan'; date: LocalDate } | { kind: 'not-today' } | { kind: 'pick' }
export interface TaskMenuGroup { title?: string; items: { label: string; intent: TaskMenuIntent }[] }

/**
 * A list row's ⋯, less its third group (Blocked by…, Repeat…, which stay with the screen): first `Plan today` /
 * `Bring back to today` (plan on today) or `Not today` when planned today; then `Another day`: every
 * `anotherDayOptions(today)` as `<label> · <shortLabel>` (plan on that day), then `Pick date…` (pick).
 */
export function listRowMenu(o: { paused: boolean; plannedToday: boolean; today: LocalDate }): TaskMenuGroup[] {
  const first: TaskMenuGroup['items'] = o.plannedToday
    ? [{ label: 'Not today', intent: { kind: 'not-today' } }]
    : [{ label: o.paused ? 'Bring back to today' : 'Plan today', intent: { kind: 'plan', date: o.today } }]
  return [
    { items: first },
    {
      title: 'Another day',
      items: [
        ...anotherDayOptions(o.today).map(d => ({ label: `${d.label} · ${shortLabel(d.date)}`, intent: { kind: 'plan', date: d.date } as TaskMenuIntent })),
        { label: 'Pick date…', intent: { kind: 'pick' } },
      ],
    },
  ]
}

/**
 * A list row's ⋯, its third group: `Blocked by…` (with its count), then `Repeat…` when `repeatLabel` is not null (a to-do
 * with no words and no repeat can't repeat).
 */
export function listRowThirdGroup(o: { blockedByLabel: string; repeatLabel: string | null }): { items: { label: string; intent: 'blockers' | 'repeat' }[] } {
  return {
    items: [
      { label: o.blockedByLabel, intent: 'blockers' },
      ...(o.repeatLabel === null ? [] : [{ label: o.repeatLabel, intent: 'repeat' as const }]),
    ],
  }
}

/**
 * The two labels of a row's third group: `blockedByLabel(ws, id)`; the repeat's label when the to-do repeats or has
 * words (`repeatMenuLabel(repeat)`), else null (a to-do with no words can't repeat).
 */
export function thirdGroupLabels(ws: Workspace, task: Task): { blockedByLabel: string; repeatLabel: string | null } {
  const repeat = repeatsIn(ws).get(task.id)
  return { blockedByLabel: blockedByLabel(ws, task.id), repeatLabel: repeat || task.title.trim() ? repeatMenuLabel(repeat) : null }
}

/** A day row's third group: null unless the to-do is open. */
export function rowThirdGroup(ws: Workspace, task: Task): ReturnType<typeof listRowThirdGroup> | null {
  return task.status === 'open' ? listRowThirdGroup(thirdGroupLabels(ws, task)) : null
}

/** One of a row's blockers in force, with the line opening it goes to (`todoLine`; null when none is left). */
export interface TaskListBlocker { taskId: string; words: string; line: { pageId: string; lineId: string } | null }
export interface TaskListRow {
  taskId: string; words: string; depth: number; parent: string | null; tag: string | null; passed: boolean
  setAside: boolean; repeat: string | null; blockedBy: string | null
  repeatLabel: string | null; blockedByLabel: string; blockers: TaskListBlocker[]
}
export interface TaskListSection { date: LocalDate | null; title: string | null; rows: TaskListRow[] }

/**
 * One list as the screen draws it, `held` the to-dos whose tick is held: `getDayView` / `getUpcomingByDate` over
 * `heldWorkspace`, the outline by `asTaskTree` over `taskAncestry(workspace)`, each row's tag (`taskDateTag` with the
 * planned day, or the Upcoming label), `deadlinePassed`, the list's `paused` prop, `repeatMarkName` of `repeatsIn` when
 * not drawn done, `blockedByWords` of `blockedIn`; `parent` the outside parent's title, null when `parentLine` is; the
 * third group's labels (`repeatMenuLabel` when it repeats or has words, `blockedByLabel`) and the blockers in force in
 * link order. `empty` is the view's sentence always.
 */
export function taskListSections(workspace: Workspace, today: LocalDate, view: TaskView, held: readonly string[]): { sections: TaskListSection[]; empty: string } {
  const ticks: Ticks = new Map(held.map(id => [id, { to: 'done', phase: 'holding', token: 0 }]))
  const shown = heldWorkspace(workspace, ticks)
  const ancestry = taskAncestry(workspace)
  const repeats = repeatsIn(workspace)
  const blocked = blockedIn(workspace)

  const row = (task: Readonly<Task>, depth: number, outsideParent: string | null, paused: boolean, label?: string): TaskListRow => {
    const parentTitle = outsideParent ? workspace.tasks.find(t => t.id === outsideParent)?.title : undefined
    const repeat = repeats.get(task.id)
    const drawnDone = held.includes(task.id) && workspace.tasks.find(t => t.id === task.id)?.status === 'done'
    const blockedBy = blocked.get(task.id)
    return {
      taskId: task.id,
      words: task.title,
      depth,
      parent: parentLine(parentTitle) === null ? null : parentTitle!,
      tag: (label ?? taskDateTag(task, today, today, plannedOn(workspace, task.id))) || null,
      passed: deadlinePassed(task, today),
      setAside: paused,
      repeat: !drawnDone && repeat ? repeatMarkName(repeat) : null,
      blockedBy: blockedBy ? blockedByWords(blockedBy) : null,
      repeatLabel: repeat || task.title.trim() ? repeatMenuLabel(repeat) : null,
      blockedByLabel: blockedByLabel(workspace, task.id),
      blockers: (blockedBy?.by ?? []).map(t => {
        const line = todoLine(workspace, t.id)
        return { taskId: t.id, words: t.title, line: line ? { pageId: line.pageId, lineId: line.lineId } : null }
      }),
    }
  }
  const list = (tasks: Task[], paused: boolean): TaskListSection[] =>
    tasks.length ? [{ date: null, title: null, rows: asTaskTree(tasks, t => t.id, ancestry).map(r => row(r.item, r.depth, r.outsideParent, paused)) }] : []

  const day = getDayView(shown, today)
  const sections =
    view === 'today' ? list(day.planned, false)
    : view === 'open' ? list(day.openPool, false)
    : view === 'paused' ? list(day.paused, true)
    : getUpcomingByDate(shown, addDays(today, 1)).map(d => ({
        date: d.date,
        title: longLabel(d.date),
        rows: asTaskTree(d.tasks, x => x.task.id, ancestry).map(r => row(r.item.task, r.depth, r.outsideParent, r.item.task.paused, upcomingLabel(r.item.task, r.item.kinds, today))),
      }))
  return { sections, empty: emptySentences[view] }
}
