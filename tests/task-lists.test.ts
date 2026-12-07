// The Tasks screen's words and rules (docs/design/native-phase-1.md §15). Today is Thu 2026-11-26.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { actionsLabel, emptySentences, listRowMenu, listRowThirdGroup, loadingWords, markDoneLabel, parentLine, rowThirdGroup, taskListSections, taskViews, thirdGroupLabels, upcomingLabel, viewLabels, type TaskView } from '../src/components/task-lists.ts'
import { planOnAction } from '../src/components/plan-on.ts'
import { repeatsIn } from '../src/components/todo-repeat-view.ts'
import { dayId, harness, text, todo } from './v2-helpers.ts'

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

test('the screen\'s words: view labels, empty sentences and loading', () => {
  assert.deepEqual(taskViews.map(v => [v, viewLabels[v]]), [['today', 'Today'], ['upcoming', 'Upcoming'], ['open', 'Open'], ['paused', 'Not today']])
  assert.deepEqual(emptySentences, { today: 'Nothing planned for today.', upcoming: 'Nothing planned, starting or due after today.', open: 'No open tasks.', paused: 'Nothing set aside.' })
  assert.equal(loadingWords, 'Loading tasks…')
})

test('a row carries its tag, passed, blocked-by, repeat and parent', () => {
  const h = small()
  const bank = h.task('Call the bank').id, bag = h.task('Pack the bag').id
  h.run({ type: 'set-task-dates', taskId: bank, deadlineOn: '2026-11-24' })
  h.run({ type: 'set-todo-repeat', taskId: bank, repeat: { every: 'week', interval: 1, from: 'schedule' }, today, at })
  h.run({ type: 'link-tasks', taskId: bank, add: [bag], remove: [], at })
  const r = row(h, 'today', 'Call the bank')
  assert.deepEqual([r.tag, r.passed, r.blockedBy, r.repeat, r.parent], ['Was due Tue', true, 'Blocked by Pack the bag', 'Repeats every week', null])
  // Held and done, the repeat mark goes; a sub-task whose parent is not listed names it.
  h.run({ type: 'task-status', taskId: h.task('Pack the bag').id, status: 'done', today })
  const child = taskListSections(h.ws, today, 'today', []).sections.flatMap(s => s.rows).find(x => x.words === 'Buy sunscreen')!
  assert.equal(child.parent, 'Pack the bag')
})

test('each cancelled to-do is listed while open and in none of the lists once cancelled', () => {
  const h = small()
  for (const title of ['Cancel the gym', 'Cancel the class']) h.run({ type: 'add-task', pageId: dayId(today), title, plannedOn: today, deadlineOn: '2026-11-30' })
  const gym = h.task('Cancel the gym').id
  h.run({ type: 'not-today', taskId: gym, date: today })
  h.save(dayId(today), d => [...d, { id: 'g', type: 'task', props: { taskId: gym, role: 'plan', planDate: today }, content: [{ type: 'text', text: 'Cancel the gym', styles: {} }], children: [] }], { today, at })
  const views = ['today', 'upcoming', 'open', 'paused'] as const
  const where = (title: string) => views.filter(v => titles(h, v).includes(title))
  assert.deepEqual(where('Cancel the gym'), ['today', 'upcoming', 'paused'])
  assert.deepEqual(where('Cancel the class'), ['today', 'upcoming', 'open'])
  for (const title of ['Cancel the gym', 'Cancel the class']) h.run({ type: 'task-status', taskId: h.task(title).id, status: 'cancelled', today })
  assert.deepEqual(where('Cancel the gym'), [])
  assert.deepEqual(where('Cancel the class'), [])
})

test('a repeating to-do held after it is done shows no repeat mark; held and open it does', () => {
  const h = small()
  const bank = h.task('Call the bank').id
  h.run({ type: 'set-todo-repeat', taskId: bank, repeat: { every: 'week', interval: 1, from: 'schedule' }, today, at })
  const mark = () => taskListSections(h.ws, today, 'open', [bank]).sections.flatMap(s => s.rows).find(x => x.taskId === bank)?.repeat
  assert.equal(mark(), 'Repeats every week')
  h.run({ type: 'task-status', taskId: bank, status: 'done', today })
  assert.equal(mark(), null)
})

test("a list row's third group: Blocked by… first, then Repeat… when it has a label", () => {
  assert.deepEqual(listRowThirdGroup({ blockedByLabel: 'Blocked by 2…', repeatLabel: 'Repeat · Every day…' }), {
    items: [{ label: 'Blocked by 2…', intent: 'blockers' }, { label: 'Repeat · Every day…', intent: 'repeat' }],
  })
  assert.deepEqual(listRowThirdGroup({ blockedByLabel: 'Blocked by…', repeatLabel: null }), { items: [{ label: 'Blocked by…', intent: 'blockers' }] })
})

test("a row carries its third group's labels and its blockers in link order, each with its line", () => {
  const h = small()
  h.run({ type: 'create-document', title: 'Errands', body: '', pageId: 'errands' })
  h.save('errands', d => [...d, todo('p', 'Buy paint', 'plan', '')], { today, at })
  const bank = h.task('Call the bank').id, bag = h.task('Pack the bag').id, paint = h.task('Buy paint').id
  h.run({ type: 'set-todo-repeat', taskId: bank, repeat: { every: 'day', interval: 1, from: 'schedule' }, today, at })
  h.run({ type: 'link-tasks', taskId: bank, add: [paint, bag], remove: [], at })
  const r = row(h, 'today', 'Call the bank')
  assert.deepEqual([r.repeatLabel, r.blockedByLabel], ['Repeat · Every day…', 'Blocked by 2…'])
  assert.deepEqual(r.blockers, [
    { taskId: paint, words: 'Buy paint', line: { pageId: 'errands', lineId: 'p' } },
    { taskId: bag, words: 'Pack the bag', line: { pageId: dayId(today), lineId: 'a' } },
  ])
  const plain = row(h, 'today', 'Pack the bag')
  assert.deepEqual([plain.repeatLabel, plain.blockedByLabel, plain.blockers], ['Repeat…', 'Blocked by…', []])
})

test('a to-do with no words is in no list, even when it repeats', () => {
  const h = small()
  const bank = h.task('Call the bank').id
  h.run({ type: 'set-todo-repeat', taskId: bank, repeat: { every: 'day', interval: 1, from: 'schedule' }, today, at })
  h.save(dayId(today), d => d.map(n => (n.id === 'c' ? { ...n, content: [text('  ')] } : n)), { today, at })
  assert.equal(h.task('  ').id, bank)
  assert.ok(repeatsIn(h.ws).has(bank))
  for (const view of taskViews) assert.ok(!taskListSections(h.ws, today, view, []).sections.some(s => s.rows.some(r => r.taskId === bank)), view)
})

test("a row's third group labels: the blockers' count, and the repeat's label when it repeats or has words", () => {
  const h = small()
  const bank = h.task('Call the bank'), bag = h.task('Pack the bag')
  assert.deepEqual(thirdGroupLabels(h.ws, bank), { blockedByLabel: 'Blocked by…', repeatLabel: 'Repeat…' })
  h.run({ type: 'set-todo-repeat', taskId: bank.id, repeat: { every: 'week', interval: 1, from: 'schedule' }, today, at })
  h.run({ type: 'link-tasks', taskId: bank.id, add: [bag.id], remove: [], at })
  assert.deepEqual(thirdGroupLabels(h.ws, h.task('Call the bank')), { blockedByLabel: 'Blocked by 1…', repeatLabel: 'Repeat · Every week…' })
})

test('a to-do with no words has no repeat label unless it repeats', () => {
  const h = small()
  const bank = h.task('Call the bank').id
  const blank = () => h.save(dayId(today), d => d.map(n => (n.id === 'c' ? { ...n, content: [text('  ')] } : n)), { today, at })
  blank()
  assert.deepEqual(thirdGroupLabels(h.ws, h.task('  ')), { blockedByLabel: 'Blocked by…', repeatLabel: null })
  h.save(dayId(today), d => d.map(n => (n.id === 'c' ? { ...n, content: [text('Call the bank')] } : n)), { today, at })
  h.run({ type: 'set-todo-repeat', taskId: bank, repeat: { every: 'week', interval: 1, from: 'schedule' }, today, at })
  blank()
  assert.deepEqual(thirdGroupLabels(h.ws, h.task('  ')), { blockedByLabel: 'Blocked by…', repeatLabel: 'Repeat · Every week…' })
})

test("a day row's third group: none for a done or cancelled to-do, else the list row's", () => {
  const h = small()
  const bank = h.task('Call the bank').id, bag = h.task('Pack the bag').id
  const open = h.task('Call the bank')
  assert.deepEqual(rowThirdGroup(h.ws, open), listRowThirdGroup(thirdGroupLabels(h.ws, open)))
  assert.deepEqual(rowThirdGroup(h.ws, open)?.items.map(i => i.label), ['Blocked by…', 'Repeat…'])
  const ferns = h.task('Water the ferns')
  assert.deepEqual(rowThirdGroup(h.ws, ferns), listRowThirdGroup(thirdGroupLabels(h.ws, ferns)))
  h.run({ type: 'task-status', taskId: bank, status: 'done', today })
  h.run({ type: 'task-status', taskId: bag, status: 'cancelled', today })
  assert.equal(rowThirdGroup(h.ws, h.task('Call the bank')), null)
  assert.equal(rowThirdGroup(h.ws, h.task('Pack the bag')), null)
})
