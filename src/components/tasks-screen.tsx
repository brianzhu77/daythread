import { Link } from '@tanstack/react-router'
import type { LocalDate, Task } from '../domain/types'
import { getUpcomingByDate, type UpcomingTaskDate } from '../domain/upcoming'
import { DateTag } from './date-tag'
import { addDays, longLabel } from './dates'
import { RowMenu } from './row-menu'
import { pickDate } from './row-actions'
import { useTaskActions } from './task-row'
import { actionsLabel, emptySentences, listRowMenu, listRowThirdGroup, loadingWords, markDoneLabel, taskViews, upcomingLabel, viewLabels, type TaskMenuIntent, type TaskView } from './task-lists'
import { useHeldWorkspace, useTaskTick, useWorkspace } from './use-day'
import { getDayView, plannedOn } from '../domain/workspace'
import { useMemo, useRef } from 'react'
import { TagText } from './tag-text'
import { ParentLine, treeIndent, useTaskTree } from './task-tree'
import { BlockedMark, blockedByLabel, openBlockerPicker } from './blockers'
import { RepeatMark, openRepeatEditor } from './todo-repeat'
import { repeatMenuLabel, repeatsIn } from './todo-repeat-view'

export { taskViews, type TaskView }

/**
 * Tasks tab (craft-v1 §5.2, feature map C2). Lists only; every list is read from the
 * domain's day view, so the hand-off, Placement and Not today rules stay where they are.
 */
export function TasksScreen({ view, today }: { view: TaskView; today: LocalDate }) {
  // B72: a to-do ticked here keeps its row until a second after its save answers, so a fast second tap can't land on
  // the row that slides up into its place.
  const workspace = useHeldWorkspace()
  const day = useMemo(() => (workspace ? getDayView(workspace, today) : null), [workspace, today])
  if (!workspace || !day) return <p className="loading">{loadingWords}</p>

  return (
    <div className="list-screen">
      <h1 className="large-title">Tasks</h1>
      <nav className="pills" aria-label="Task lists">
        {taskViews.map(v => (
          <Link key={v} to="/tasks" search={{ view: v }} className="pill" aria-current={v === view ? 'page' : undefined}>
            {viewLabels[v]}
          </Link>
        ))}
      </nav>

      {view === 'today' && <TaskList tasks={day.planned} today={today} empty={emptySentences.today} />}
      {/* Open per 02 §94: open, not paused, not planned after today (later days belong to Upcoming). */}
      {view === 'open' && <TaskList tasks={day.openPool} today={today} empty={emptySentences.open} />}
      {view === 'paused' && <TaskList tasks={day.paused} today={today} paused empty={emptySentences.paused} />}
      {view === 'upcoming' && <UpcomingList today={today} />}
    </div>
  )
}

/** Upcoming per 01 §76: every date fact after today, one row per task per date, labelled by what falls due. */
function UpcomingList({ today }: { today: LocalDate }) {
  const workspace = useHeldWorkspace()
  if (!workspace) return null
  const days = getUpcomingByDate(workspace, addDays(today, 1))
  if (!days.length) return <Empty text={emptySentences.upcoming} />
  return days.map(d => <UpcomingDay key={d.date} date={d.date} tasks={d.tasks} today={today} />)
}

const upcomingId = (x: UpcomingTaskDate) => x.task.id

function UpcomingDay({ date, tasks, today }: { date: LocalDate; tasks: readonly UpcomingTaskDate[]; today: LocalDate }) {
  const rows = useTaskTree(tasks, upcomingId)
  return (
    <section className="list-section">
      <h2 className="list-header">{longLabel(date)}</h2>
      <ul className="plain task-list">
        {rows.map(({ item: { task, kinds }, depth, outsideParent }) => (
          <li key={task.id} {...treeIndent(depth)}>
            <ListTaskRow task={task} today={today} paused={task.paused} label={upcomingLabel(task, kinds, today)} parentId={outsideParent} />
          </li>
        ))}
      </ul>
    </section>
  )
}

const taskId = (t: Task) => t.id

function TaskList({ tasks, today, paused = false, empty }: { tasks: Task[]; today: LocalDate; paused?: boolean; empty?: string }) {
  const rows = useTaskTree(tasks, taskId)
  if (!tasks.length) return empty ? <Empty text={empty} /> : null
  return (
    <ul className="plain task-list">
      {rows.map(({ item: t, depth, outsideParent }) => (
        <li key={t.id} {...treeIndent(depth)}>
          <ListTaskRow task={t} today={today} paused={paused} parentId={outsideParent} />
        </li>
      ))}
    </ul>
  )
}

function ListTaskRow({ task, today, paused, label, parentId = null }: { task: Task; today: LocalDate; paused: boolean; label?: string; parentId?: string | null }) {
  const { markDone, planOn, notToday } = useTaskActions(today)
  const { workspace } = useWorkspace()
  const plannedToday = Boolean(workspace) && plannedOn(workspace!, task.id) === today
  // Ticked, the row stays a moment (B72) and reads as done, like a done row elsewhere.
  const done = useTaskTick(task.id).status === 'done'
  const row = useRef<HTMLDivElement>(null)
  const repeat = workspace ? repeatsIn(workspace).get(task.id) : undefined
  const choose = (intent: TaskMenuIntent) => {
    if (intent.kind === 'plan') planOn(task, intent.date)
    else if (intent.kind === 'not-today') notToday(task, today)
    else pickDate(today, date => planOn(task, date))
  }
  return (
    <div ref={row} className={`task-row list ${paused ? 'is-paused' : ''} ${done ? 'is-done' : ''}`} data-task-id={task.id}>
      <input type="checkbox" className="check" checked={done} aria-label={markDoneLabel(task.title)} onChange={() => markDone(task)} />
      <span className="task-title"><ParentLine parentId={parentId} /><TagText text={task.title} /><BlockedMark taskId={task.id} /></span>
      <DateTag task={task} today={today} label={label} />
      {/* Upcoming keeps set-aside rows' dates (02 Not today) but they must not read as commitments; the Not today tab needs no marker. */}
      {paused && label !== undefined && <span className="app-tag paused">Not today</span>}
      {!done && repeat && <RepeatMark taskId={task.id} rule={repeat} />}
      <RowMenu
        label={actionsLabel(task.title)}
        groups={[
          ...listRowMenu({ paused, plannedToday, today }).map(group => ({
            ...group,
            items: group.items.map(item => ({ label: item.label, onSelect: () => choose(item.intent) })),
          })),
          ...(workspace ? [{ items: listRowThirdGroup({
            blockedByLabel: blockedByLabel(workspace, task.id),
            // A to-do with no words can't repeat.
            repeatLabel: repeat || task.title.trim() ? repeatMenuLabel(repeat) : null,
          }).items.map(item => ({
            label: item.label,
            onSelect: item.intent === 'blockers' ? () => openBlockerPicker(task.id, row.current) : () => openRepeatEditor(task.id, row.current),
          })) }] : []),
        ]}
      />
    </div>
  )
}

function Empty({ text }: { text: string }) {
  return <p className="empty-box">{text}</p>
}
