// The words of a date chip and of the date picker, as pure functions (the native app is held to the cases made from them).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chipLabel, pickerLabel, relativeDay } from '../src/components/date-labels.ts'

const today = '2026-11-26'

test('a chip on today or tomorrow says so, with its time', () => {
  assert.equal(chipLabel('2026-11-26', null, today, today), 'Today')
  assert.equal(chipLabel('2026-11-26', '09:30', today, today), 'Today · 9:30 AM')
  assert.equal(chipLabel('2026-11-27', '15:00', today, today), 'Tomorrow · 3 PM')
})

test('a chip has no word for yesterday', () => {
  assert.equal(chipLabel('2026-11-25', null, today, today), 'Wed, Nov 25')
})

test("a chip carries the year only off the page's year, or off today's on a page with no date", () => {
  assert.equal(chipLabel('2027-01-05', null, today, today), 'Tue, Jan 5, 2027')
  assert.equal(chipLabel('2027-01-05', null, today, '2027-01-04'), 'Tue, Jan 5')
  assert.equal(chipLabel('2026-12-01', null, today, null), 'Tue, Dec 1')
  assert.equal(chipLabel('2027-02-03', '18:00', today, null), 'Wed, Feb 3, 2027 · 6 PM')
})

test('noon, midnight and an empty time', () => {
  assert.equal(chipLabel('2026-11-28', '12:00', today, today), 'Sat, Nov 28 · 12 PM')
  assert.equal(chipLabel('2026-11-28', '00:15', today, today), 'Sat, Nov 28 · 12:15 AM')
  assert.equal(chipLabel('2026-11-28', '', today, today), 'Sat, Nov 28')
  assert.equal(chipLabel('2026-11-28', '23:59', today, today), 'Sat, Nov 28 · 11:59 PM')
  assert.equal(chipLabel('2026-11-28', '12:30', today, today), 'Sat, Nov 28 · 12:30 PM')
})

test("the picker's date has the year when it is not the page's", () => {
  assert.equal(pickerLabel('2026-11-20', today), 'Fri, Nov 20')
  assert.equal(pickerLabel('2027-01-05', today), 'Tue, Jan 5, 2027')
  assert.equal(pickerLabel('2027-01-01', '2026-12-31'), 'Fri, Jan 1, 2027', 'across the year')
  assert.equal(pickerLabel('2027-01-05', '2027-01-04'), 'Tue, Jan 5', "next year's date on next year's page")
  assert.equal(pickerLabel('2026-12-01', '2027-01-04'), 'Tue, Dec 1, 2026', "last year's date on next year's page")
})

test("the picker's relative word", () => {
  assert.equal(relativeDay('2026-11-26', today), 'Today')
  assert.equal(relativeDay('2026-11-27', today), 'Tomorrow')
  assert.equal(relativeDay('2026-11-25', today), 'Yesterday')
  assert.equal(relativeDay('2026-11-29', today), 'in 3 days')
  assert.equal(relativeDay('2026-11-24', today), '2 days ago')
})
