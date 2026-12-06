// The day screen's branch choice (src/components/day-screen.tsx): a live page, a later day, a page in Trash, or make one.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { dayScreenState } from '../src/components/day-state.ts'
import { dayId, harness } from './v2-helpers.ts'

const today = '2026-11-26', earlier = '2026-11-24', later = '2026-11-30'
const trash = (h: ReturnType<typeof harness>, pageId: string, n: number) => h.run({ type: 'delete-page', pageId, at: `2026-11-26T09:0${n}:00.000Z` })
const made = (...dates: string[]) => { const h = harness(); for (const d of dates) h.day(d); return h }

test('a live page is shown, on any day', () => {
  for (const date of [earlier, today, later]) assert.equal(dayScreenState(made(date).ws, date, today), 'page')
})

test('no page: a later day has not happened, an earlier day or today is made', () => {
  const h = made(today)
  assert.equal(dayScreenState(h.ws, later, today), 'future')
  assert.equal(dayScreenState(h.ws, earlier, today), 'make')
  assert.equal(dayScreenState(harness().ws, today, today), 'make')
})

test('a page in Trash holds an earlier day and today, never a later one', () => {
  for (const date of [earlier, today]) {
    const h = made(date); trash(h, dayId(date), 1)
    assert.equal(dayScreenState(h.ws, date, today), 'trash')
  }
  const h = made(later); trash(h, dayId(later), 1)
  assert.equal(dayScreenState(h.ws, later, today), 'future')
})

test('a later page in Trash with a new live one shows the live page', () => {
  const h = made(later); trash(h, dayId(later), 1); h.day(later)
  assert.equal(dayScreenState(h.ws, later, today), 'page')
})
