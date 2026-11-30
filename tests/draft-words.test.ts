// The day draft's words (docs/design/native-phase-1.md §13.4, §13.8): the line's state and words, a band's skipped
// days, and the notices.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { addOpenLabel, appliedNotice, draftLineState, draftLineWords, draftWords, moreOpenWords, moveAnotherDayLabel, moveDayLabel, moveDays, moveLabel, movedNotice, pickerFirstDay, skippedLabel, skippedNotice } from '../src/components/draft-words.ts'
import type { DraftItemView } from '../src/domain/day-draft.ts'

const ON = '2026-11-26'
const viewOf = (status: 'preparing' | 'ready' | 'failed', n: number) => ({ status, items: Array.from({ length: n }, (_, i): DraftItemView => ({ id: `i${i}`, kind: 'after', anchorId: null, block: { id: `b${i}`, type: 'paragraph', props: {}, content: [], children: [] } })) })

test('skippedLabel: up to three days by weekday, a day more than six days before as its date, four or more counted', () => {
  assert.deepEqual(skippedLabel(['2026-11-21', '2026-11-22'], ON), { text: 'skipped Sat, Sun', full: 'skipped Sat 11/21, Sun 11/22' })
  assert.equal(skippedLabel(['2026-11-19'], ON).text, 'skipped 11/19')
  assert.equal(skippedLabel(['2026-11-20'], ON).text, 'skipped Fri')
  assert.equal(skippedLabel(['2026-11-20', '2026-11-21', '2026-11-22', '2026-11-23'], ON).text, 'skipped 4 times')
})

test('draftLineState: each state of the line, as the hook gave it', () => {
  assert.equal(draftLineState(null, null, false), 'none', 'no draft, never asked')
  assert.equal(draftLineState(null, 'done', false), 'none', 'asked, and the answer stored nothing')
  assert.equal(draftLineState(null, 'in-flight', false), 'preparing')
  assert.equal(draftLineState(viewOf('ready', 0), 'in-flight', false), 'preparing', 'an older draft with nothing to show while asked again')
  assert.equal(draftLineState(viewOf('ready', 2), 'in-flight', false), 'ready', 'suggestions already shown')
  assert.equal(draftLineState(null, 'lost', false), 'failed')
  assert.equal(draftLineState(null, 'failed', false), 'failed')
  assert.equal(draftLineState(viewOf('ready', 1), 'failed', false), 'ready', 'a stored draft is what the line says')
  assert.equal(draftLineState(viewOf('failed', 1), null, false), 'failed', 'a stored draft marked failed')
  assert.equal(draftLineState(viewOf('preparing', 0), null, false), 'ready')
  assert.equal(draftLineState(null, null, true), 'offline')
  assert.equal(draftLineState(null, 'in-flight', true), 'offline')
  assert.equal(draftLineState(viewOf('ready', 1), null, true), 'ready', 'offline with a stored draft')
})

test('draftLineWords: preparing, held, the count and Couldn’t draft or Offline; nothing to say is null', () => {
  assert.deepEqual(draftLineWords('preparing', 0, false), { kind: 'preparing' })
  assert.deepEqual(draftLineWords('preparing', 2, true), { kind: 'preparing' })
  assert.deepEqual(draftLineWords('ready', 2, true), { kind: 'held' })
  assert.deepEqual(draftLineWords('ready', 3, false), { kind: 'segments', count: '3 suggestions', failed: false, offline: false })
  assert.deepEqual(draftLineWords('ready', 1, false), { kind: 'segments', count: '1 suggestion', failed: false, offline: false })
  assert.deepEqual(draftLineWords('failed', 2, false), { kind: 'segments', count: '2 suggestions', failed: true, offline: false })
  assert.deepEqual(draftLineWords('failed', 0, false), { kind: 'segments', count: null, failed: true, offline: false })
  assert.deepEqual(draftLineWords('offline', 0, false), { kind: 'segments', count: null, failed: false, offline: true })
  assert.equal(draftLineWords('ready', 0, false), null)
  assert.equal(draftLineWords('none', 0, false), null)
})

test('the line\'s and the notices\' fixed words', () => {
  assert.equal(draftWords.failed, 'Couldn’t draft')
  assert.equal(draftWords.preparing, 'Preparing…')
  assert.equal(draftWords.cantUndo, "Can't undo · edited since")
  assert.deepEqual([appliedNotice(1), appliedNotice(2), skippedNotice(1), skippedNotice(3)], ['Applied', 'Applied 2', 'Skipped', 'Skipped 3'])
})

test('N more open, the + button\'s name, and the Added notice', () => {
  assert.equal(moreOpenWords(1), '1 more open')
  assert.equal(moreOpenWords(3), '3 more open')
  assert.equal(addOpenLabel('Fix the bike'), 'Add Fix the bike to today')
  assert.equal(draftWords.added, 'Added')
  assert.equal(draftWords.addToday, 'Add to today')
})

test('draftLineWords: held wins over a failed state but not over preparing', () => {
  assert.deepEqual(draftLineWords('failed', 2, true), { kind: 'held' })
  assert.deepEqual(draftLineWords('preparing', 0, true), { kind: 'preparing' })
})

test('moveDays: the Saturday and the next Monday, then the next Monday, then none, after the draft\'s day', () => {
  assert.deepEqual(moveDays('2026-11-26', '2026-11-26'), ['2026-11-28', '2026-11-30'])
  assert.deepEqual(moveDays('2026-11-27', '2026-11-27'), ['2026-11-30'])
  assert.deepEqual(moveDays('2026-11-29', '2026-11-29'), [])
  assert.deepEqual(moveDays('2026-11-26', '2026-11-28'), ['2026-11-30'], 'a draft day after today drops the days before it')
  assert.deepEqual(moveDays('2026-11-26', '2026-11-25'), ['2026-11-28', '2026-11-30'], 'a draft day before today drops nothing')
})

test('pickerFirstDay is the day after the later of today and the draft\'s day', () => {
  assert.equal(pickerFirstDay('2026-11-26', '2026-11-25'), '2026-11-27')
  assert.equal(pickerFirstDay('2026-11-26', '2026-11-28'), '2026-11-29')
})

test('the move words: the row\'s label, the notice, and the accessible names', () => {
  assert.equal(moveLabel(1, 2), 'Move the to-do to')
  assert.equal(moveLabel(2, 3), 'Move 2 to-dos to')
  assert.equal(moveLabel(2, 2), 'Move to')
  assert.equal(movedNotice(1, '2026-11-28', 1), 'Moved to Sat, Nov 28 · 1 changed elsewhere')
  assert.equal(movedNotice(2, '2026-11-30', 0), 'Moved 2 to Mon, Nov 30')
  assert.equal(moveDayLabel('Move to', '2026-11-28'), 'Move to Sat, Nov 28')
  assert.equal(moveAnotherDayLabel('Move 2 to-dos to'), 'Move 2 to-dos to another day')
  assert.deepEqual([draftWords.moveTo, draftWords.anotherDay, draftWords.notMovedLater, draftWords.notMovedElsewhere], ['Move to', 'Another day', 'Not moved · pick a later day', 'Not moved · changed elsewhere'])
})
