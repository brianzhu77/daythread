// The Tasks screen's words and rules (docs/design/native-phase-1.md §15). Today is Thu 2026-11-26.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { actionsLabel, listRowMenu, markDoneLabel, parentLine, taskListSections, upcomingLabel, type TaskView } from '../src/components/task-lists.ts'
import { planOnAction } from '../src/components/plan-on.ts'
import { dayId, harness, todo } from './v2-helpers.ts'

const today = '2026-11-26', tomorrow = '2026-11-27'
const at = '2026-11-26T09:01:00.000Z'
const menu = (paused: boolean, plannedToday: boolean) => listRowMenu({ paused, plannedToday, today }).map(g => ({ title: g.title, items: g.items.map(i => [i.label, i.intent]) }))
const another = {
  title: 'Another day',
  items: [
    ['Tomorrow · Fri 11/27', { kind: 'plan', date: '2026-11-27' }],
    ['This weekend · Sat 11/28', { kind: 'plan', date: '2026-11-28' }],
    ['Next week · Mon 11/30', { kind: 'plan', date: '2026-11-30' }],
    ['Pick date…', { kind: 'pick' }],
  ],
}

test('a list row menu on Thursday: Plan today, then the days', () => {
  assert.deepEqual(menu(false, false), [{ title: undefined, items: [['Plan today', { kind: 'plan', date: today }]] }, another])
})

test('a to-do set aside is offered Bring back to today', () => {
  assert.deepEqual(menu(true, false), [{ title: undefined, items: [['Bring back to today', { kind: 'plan', date: today }]] }, another])
})

test('a to-do planned today is offered Not today, set aside or not', () => {
  const notToday = { title: undefined, items: [['Not today', { kind: 'not-today' }]] }
  assert.deepEqual(menu(false, true), [notToday, another])
  assert.deepEqual(menu(true, true), [notToday, another])
})

test('an Upcoming label leads with Due once the deadline is within two days', () => {
  assert.equal(upcomingLabel({ deadlineOn: null }, ['do'], today), 'Do')
  assert.equal(upcomingLabel({ deadlineOn: '2026-11-28' }, ['do', 'start', 'due'], today), 'Do · Due · Start')
  assert.equal(upcomingLabel({ deadlineOn: '2026-11-29' }, ['do', 'start', 'due'], today), 'Do · Start · Due')
  assert.equal(upcomingLabel({ deadlineOn: '2026-11-24' }, ['start', 'due'], today), 'Due · Start')
  assert.equal(upcomingLabel({ deadlineOn: null }, ['start'], today), 'Start')
})

test('the words a screen reader hears, and a parent line with no words', () => {
  assert.equal(markDoneLabel('Buy paint'), 'Mark Buy paint done')
  assert.equal(actionsLabel('Buy paint'), 'Actions for Buy paint')
  assert.equal(parentLine('Clean the garage'), '↳ Clean the garage')
  assert.equal(parentLine('  '), null)
  assert.equal(parentLine(''), null)
  assert.equal(parentLine(undefined), null)
})

/** A small world: today's page with Pack the bag over Buy sunscreen, a to-do planned tomorrow, one set aside. */
function small() {
  const h = harness()
  h.day(today)
  h.day(tomorrow)
  h.save(dayId(today), d => [...d, todo('a', 'Pack the bag', 'plan', today, [todo('b', 'Buy sunscreen', 'plan', today)]), todo('c', 'Call the bank', 'plan', today)], { today, at })
  h.save(dayId(tomorrow), d => [...d, todo('d', 'Book the flights', 'plan', tomorrow)], { today, at })
  h.run({ type: 'add-task', pageId: dayId(today), title: 'Water the ferns', plannedOn: today })
  const ferns = h.task('Water the ferns').id
  h.run({ type: 'not-today', taskId: ferns, date: today })
  // Set aside, then planned on today's page again: a plan row of a to-do that is still set aside.
  h.save(dayId(today), d => [...d, { id: 'w', type: 'task', props: { taskId: ferns, role: 'plan', planDate: today }, content: [{ type: 'text', text: 'Water the ferns', styles: {} }], children: [] }], { today, at })
  return h
}
const titles = (h: ReturnType<typeof harness>, view: TaskView, held: string[] = []) =>
  taskListSections(h.ws, today, view, held).sections.flatMap(s => s.rows.map(r => r.words))
const row = (h: ReturnType<typeof harness>, view: TaskView, words: string) =>
  taskListSections(h.ws, today, view, []).sections.flatMap(s => s.rows).find(r => r.words === words)!

test('Today lists the day page in document order, a sub-task indented under its parent', () => {
  const h = small()
  const { sections, empty } = taskListSections(h.ws, today, 'today', [])
  assert.equal(sections.length, 1)
  assert.deepEqual(sections[0]!.rows.map(r => [r.words, r.depth]), [['Pack the bag', 0], ['Buy sunscreen', 1], ['Call the bank', 0], ['Water the ferns', 0]])
  assert.equal(empty, 'Nothing planned for today.')
})

test('a to-do planned tomorrow is not in Open, and is in Upcoming under its day', () => {
  const h = small()
  assert.ok(!titles(h, 'open').includes('Book the flights'))
  const upcoming = taskListSections(h.ws, today, 'upcoming', []).sections
  assert.deepEqual(upcoming.map(s => [s.date, s.title, s.rows.map(r => [r.words, r.tag])]), [[tomorrow, 'Fri, Nov 27', [['Book the flights', 'Do']]]])
})

test('a to-do set aside is marked so in Upcoming and Not today, and not in Today', () => {
  const h = small()
  h.run({ type: 'set-task-dates', taskId: h.task('Water the ferns').id, deadlineOn: '2026-11-30' })
  assert.equal(row(h, 'today', 'Water the ferns').setAside, false)
  assert.equal(row(h, 'upcoming', 'Water the ferns').setAside, true)
  assert.equal(row(h, 'paused', 'Water the ferns').setAside, true)
})

test('a to-do ticked and held stays listed in Open as open', () => {
  const h = small()
  const id = h.task('Call the bank').id
  h.run({ type: 'task-status', taskId: id, status: 'done', today })
  assert.ok(!titles(h, 'open').includes('Call the bank'))
  assert.ok(titles(h, 'open', [id]).includes('Call the bank'))
})

test('a to-do planned today and moved to a later day with no from is still in Today (the web keeps its row)', () => {
  const h = small()
  const id = h.task('Call the bank').id
  h.run(planOnAction(id, '2026-11-30', today))
  assert.ok(titles(h, 'today').includes('Call the bank'))
  assert.ok(!titles(h, 'open').includes('Call the bank'))
  const upcoming = taskListSections(h.ws, today, 'upcoming', []).sections
  assert.deepEqual(upcoming.filter(s => s.date === '2026-11-30').map(s => s.rows.map(r => [r.words, r.tag])), [[['Call the bank', 'Do']]])
})
