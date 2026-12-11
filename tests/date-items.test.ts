// The `@` list's rows (B27) as a pure function: what the web's editor lists for a query, and when it closes. The native
// app is held to the same cases (fixtures/core/lists/at.json). Nov 26 2026 is a Thursday.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { dateItems, keepTypingSubtext, keepTypingTitle, type DateItem } from '../src/components/date-items.ts'

const today = '2026-11-26'
type At = { today?: string; pageDate?: string | null; composing?: boolean }
const rows = (query: string, at: At = {}) => {
  const items = dateItems(query, { today: at.today ?? today, pageDate: at.pageDate === undefined ? today : at.pageDate, composing: at.composing ?? false })
  return items && items.map((item: DateItem) => item.kind === 'hint' ? 'hint' : `${item.title} / ${item.badge}`)
}
const fourDays = ['Thu, Nov 26 / Today', 'Fri, Nov 27 / Tomorrow', 'Sat, Nov 28 / in 2 days', 'Sun, Nov 29 / in 3 days']

test('nothing typed lists the page\'s day and the three after it, each with its word from today', () => {
  assert.deepEqual(rows(''), fourDays)
})

test('a query that reads lists its one date, All day or its time', () => {
  assert.deepEqual(rows('tomorrow'), ['Fri, Nov 27 / All day'])
  assert.deepEqual(rows('tomorrow 3pm'), ['Fri, Nov 27 / 3:00 PM'])
  assert.deepEqual(rows('9:30am'), ['Thu, Nov 26 / 9:30 AM'])
  assert.deepEqual(rows('明天'), ['Fri, Nov 27 / All day'])
  assert.deepEqual(rows('周五 3pm'), ['Fri, Nov 27 / 3:00 PM'])
  assert.deepEqual(rows('jan 5'), ['Tue, Jan 5, 2027 / All day'])
  assert.deepEqual(rows('tomorrow 3'), ['Fri, Nov 27 / All day'], 'a half-typed time is not read yet')
})

test('a query on its way to a date shows the hint row', () => {
  assert.deepEqual(rows('Nov'), ['hint'])
  assert.deepEqual(rows('2026-02-30'), ['hint'], 'an impossible date may still be on its way')
})

test('a query that can be no date closes the list', () => {
  assert.equal(rows('brian'), null)
  assert.equal(rows('下周一'), null)
  assert.equal(rows('tomorrow and'), null)
  assert.equal(rows(' tomorrow'), null)
})

test('while composing the list keeps the hint row, whatever the query', () => {
  assert.deepEqual(rows('mingt', { composing: true }), ['hint'])
  assert.deepEqual(rows('brian', { composing: true }), ['hint'])
})

test('a past page reads against its own date; the words are from today', () => {
  assert.deepEqual(rows('', { pageDate: '2026-11-20' }), ['Fri, Nov 20 / 6 days ago', 'Sat, Nov 21 / 5 days ago', 'Sun, Nov 22 / 4 days ago', 'Mon, Nov 23 / 3 days ago'])
  assert.deepEqual(rows('tomorrow', { pageDate: '2026-11-20' }), ['Sat, Nov 21 / All day'])
})

test('a page with no date reads against today', () => {
  assert.deepEqual(rows('', { pageDate: null }), fourDays)
})

test('across the year the titles carry the year that is not the page\'s', () => {
  assert.deepEqual(rows('', { today: '2026-12-31', pageDate: '2026-12-31' }), ['Thu, Dec 31 / Today', 'Fri, Jan 1, 2027 / Tomorrow', 'Sat, Jan 2, 2027 / in 2 days', 'Sun, Jan 3, 2027 / in 3 days'])
})

test('a date row carries its reading; the hint row its two lines', () => {
  const [row] = dateItems('tomorrow 3pm', { today, pageDate: today, composing: false })!
  assert.deepEqual(row, { kind: 'date', title: 'Fri, Nov 27', badge: '3:00 PM', reading: { date: '2026-11-27', time: '15:00', used: 12 } })
  const days = dateItems('', { today, pageDate: today, composing: false })!
  assert.deepEqual(days.map(d => d.kind === 'date' && d.reading), [0, 1, 2, 3].map(i => ({ date: `2026-11-${26 + i}`, time: null, used: 0 })))
  assert.deepEqual(dateItems('Nov', { today, pageDate: today, composing: false }), [{ kind: 'hint', title: keepTypingTitle, subtext: keepTypingSubtext }])
  assert.equal(keepTypingTitle, 'Keep typing a date')
  assert.equal(keepTypingSubtext, 'Nov 20 · Fri · 3pm')
})
