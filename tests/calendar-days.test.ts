// The Calendar's words and rules (docs/design/native-phase-1.md §16). Today is Thu 2026-11-26.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { calendarDays, cardPreview, cardTitle, DAYS_SHOWN, fullWeekday, historyWords, loadingWords, monthDay, relativeWord } from '../src/components/calendar-days.ts'
import { getCalendarTasks, plannedOn } from '../src/domain/workspace.ts'
import { pagePreview } from '../src/domain/page-tree.ts'
import { addDays, deadlinePassed, fromIso, taskDateTag, weekday } from '../src/components/dates.ts'
import type { Task, Workspace } from '../src/domain/types.ts'
import { dayId, harness, para, text, todo } from './v2-helpers.ts'

const today = '2026-11-26'
const at = (n: number) => ({ today, at: `2026-11-26T09:0${n}:00.000Z` })
const handMade = (over: Partial<Task>): Task =>
  ({ id: 't1', title: 'A to-do', status: 'open', version: 1, paused: false, deadlineOn: null, attentionOn: null, createdOn: '2026-11-01', sourcePageId: 'p', ...over })

/** Yesterday written, today with two plan rows (one done) and a to-do due today, nothing later. */
function smallWorld(): Workspace {
  const h = harness()
  h.day('2026-11-25')
  h.save(dayId('2026-11-25'), () => [para('y1', text('Wrote the notes'))], at(1))
  h.day(today)
  h.save(dayId(today), d => [...d, para('w1', text('Wrote the plan')), todo('pb', 'Pack the bag', 'plan', today), todo('fr', 'Finish the report', 'plan', today)], at(2))
  h.run({ type: 'task-status', taskId: 'editor-task:fr', status: 'done', today })
  h.ws = { ...h.ws, tasks: [...h.ws.tasks, handMade({ id: 'rent', title: 'Pay the rent', deadlineOn: today })] }
  return h.ws
}

test('the screen shows ten days, and its loading words', () => {
  assert.equal(DAYS_SHOWN, 10)
  assert.equal(loadingWords, 'Loading calendar…')
})

test("a day's header words: the month and day, the full weekday", () => {
  assert.equal(monthDay('2026-12-05'), 'Dec 5')
  assert.equal(fullWeekday('2026-12-05'), 'Saturday')
  assert.equal(monthDay('2027-01-01'), 'Jan 1')
})

test('the relative word is for yesterday, today and tomorrow only', () => {
  assert.equal(relativeWord('2026-11-25', today), 'Yesterday')
  assert.equal(relativeWord(today, today), 'Today')
  assert.equal(relativeWord('2026-11-27', today), 'Tomorrow')
  assert.equal(relativeWord('2026-11-28', today), null)
})

test("a card's title is the relative word, else the short weekday", () => {
  assert.equal(cardTitle('2026-11-23', today), 'Mon')
  assert.equal(cardTitle('2026-11-25', today), 'Yesterday')
  assert.equal(cardTitle(today, today), 'Today')
  assert.equal(cardTitle('2026-11-28', today), 'Sat')
})

test("a past day's sentence, with a page and without", () => {
  assert.equal(historyWords(true), 'Task history not shown yet.')
  assert.equal(historyWords(false), 'No page for this day · task history not shown yet.')
})

test("a card's preview is the page's first two written lines, cut at 160", () => {
  const ws = smallWorld()
  const page = ws.pages.find(p => p.id === dayId('2026-11-25'))!
  assert.equal(cardPreview(page), 'Wrote the notes')
  assert.equal(cardPreview({ ...page, document: JSON.stringify([para('a', text('a'.repeat(161)))]) }), `${'a'.repeat(159)}…`)
})

test('ten days from the first; a later day with no page is unopened; a past day has history and no rows', () => {
  const ws = smallWorld()
  const days = calendarDays(ws, '2026-11-25', today)
  assert.equal(days.length, 10)
  assert.deepEqual(days.map(d => d.date), Array.from({ length: 10 }, (_, i) => addDays('2026-11-25', i)))
  const [yesterday, now, tomorrow] = days
  assert.deepEqual(yesterday, {
    date: '2026-11-25', monthDay: 'Nov 25', relative: 'Yesterday', weekday: 'Wednesday', unopened: false,
    card: { title: 'Yesterday', preview: 'Wrote the notes' }, history: 'Task history not shown yet.', rows: [],
  })
  assert.equal(now!.unopened, false)
  assert.equal(now!.history, null)
  assert.deepEqual(tomorrow, { date: '2026-11-27', monthDay: 'Nov 27', relative: 'Tomorrow', weekday: 'Friday', unopened: true, card: null, history: null, rows: [] })
  assert.equal(calendarDays(ws, '2026-11-16', today)[0]!.history, 'No page for this day · task history not shown yet.')
})

test("today's plan rows come first, then the to-dos due today; a done one is absent", () => {
  const ws = smallWorld()
  const now = calendarDays(ws, today, today)[0]!
  assert.deepEqual(now.rows.map(r => [r.words, r.tag, r.passed]), [['Pack the bag', null, false], ['Pay the rent', 'Due today', false]])
  // A to-do row's words count in the preview, as any written line's.
  assert.deepEqual(now.card, { title: 'Today', preview: 'Wrote the plan · Pack the bag' })
})

test('each day agrees with what the screen worked out inline', () => {
  const ws = smallWorld()
  for (const from of ['2026-11-16', '2026-11-25', today, '2026-12-06']) {
    for (const day of calendarDays(ws, from, today)) {
      // The screen's expressions before the move (calendar-screen.tsx, date-tag.tsx), written out.
      const date = day.date
      const page = ws.pages.find(p => p.type === 'daily' && p.date === date && !p.trashedAt) ?? null
      const tasks = date >= today ? getCalendarTasks(ws, date) : null
      const relative = date === today ? 'Today' : date === addDays(today, 1) ? 'Tomorrow' : date === addDays(today, -1) ? 'Yesterday' : null
      assert.equal(day.relative, relative)
      assert.equal(day.monthDay, fromIso(date).toLocaleDateString('en-US', { month: 'short', day: 'numeric' }))
      assert.equal(day.weekday, fromIso(date).toLocaleDateString('en-US', { weekday: 'long' }))
      assert.equal(day.unopened, date > today && !page)
      assert.deepEqual(day.card, page && pagePreview(page, 2, 160) ? { title: relative ?? weekday(date), preview: pagePreview(page, 2, 160) } : null)
      assert.deepEqual(day.rows, (tasks ?? []).map(t => ({ taskId: t.id, words: t.title, tag: taskDateTag(t, today, today, plannedOn(ws, t.id)) || null, passed: deadlinePassed(t, today) })))
      assert.equal(day.history, tasks === null ? (page ? 'Task history not shown yet.' : 'No page for this day · task history not shown yet.') : null)
    }
  }
})
