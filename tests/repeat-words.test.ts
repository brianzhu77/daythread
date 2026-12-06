// The words a repeat's fields are named with (src/components/repeat-words.ts), as both Repeat menus draw them.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { everyNames, inWeekOrder, weekdayNames } from '../src/components/repeat-words.ts'

test('the weekdays by name, Sunday first, and the four rhythms', () => {
  assert.deepEqual(weekdayNames, ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'])
  assert.deepEqual(everyNames, { day: 'Daily', week: 'Weekly', month: 'Monthly', year: 'Yearly' })
})

test('days in week order: the week start first, whatever order they come in', () => {
  assert.deepEqual(inWeekOrder([0, 1, 2, 3, 4, 5, 6], 0), [0, 1, 2, 3, 4, 5, 6])
  assert.deepEqual(inWeekOrder([0, 1, 2, 3, 4, 5, 6], 1), [1, 2, 3, 4, 5, 6, 0])
  assert.deepEqual(inWeekOrder([4, 0, 1], 1), [1, 4, 0])
  assert.deepEqual(inWeekOrder([], 1), [])
})
