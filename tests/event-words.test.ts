// How a day's events are worded in the strip (docs/design/native-phase-1.md §12.2).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { backLabel, eventsAnchor, eventsHeading, eventsLine, rowsFor, rowTime, shortTime } from '../src/components/event-words.ts'
import { displayPageTitle } from '../src/components/page-title-words.ts'
import type { EditorNode } from '../src/domain/editor-document.ts'
import type { DayEvent, Page, Workspace } from '../src/domain/types.ts'
import { createEmptyWorkspace } from '../src/domain/workspace.ts'
import { bullet, heading, para, text } from './v2-helpers.ts'

const event = (title: string, time: string | null = null): DayEvent => ({ id: title, title, date: '2026-11-26', time })

test('shortTime leaves out :00 and words noon and midnight as 12', () => {
  assert.deepEqual(['10:30', '15:00', '12:00', '00:15'].map(shortTime), ['10:30 AM', '3 PM', '12 PM', '12:15 AM'])
})

test('eventsLine: nothing for no events, All day after a lone untimed one, +N more past two', () => {
  assert.equal(eventsLine([]), null)
  assert.deepEqual(eventsLine([event('Lunch with Kathy')]), { text: 'Lunch with Kathy · All day', more: null })
  assert.deepEqual(eventsLine([event('Lunch with Kathy'), event('Standup with Lu', '10:30'), event('Dentist', '15:00')]), { text: 'Lunch with Kathy · 10:30 AM Standup with Lu', more: '+1 more' })
  assert.equal(eventsLine([event('')])!.text, 'Untitled event · All day')
})

test('eventsHeading matches a top-level heading titled Events, whatever its case and spaces, and nothing else', () => {
  assert.equal(eventsHeading([para('p', text('Events')), heading('h', ' events ')])?.id, 'h')
  assert.equal(eventsHeading([heading('h', 'EVENTS')])?.id, 'h')
  const nested: EditorNode = { ...bullet('b', text('A line')), children: [heading('n', 'Events')] }
  assert.equal(eventsHeading([nested]), undefined)
  assert.equal(eventsHeading([para('p', text('Events'))]), undefined)
})

const pageOf = (over: Pick<Page, 'id' | 'type'> & Partial<Page>, nodes: EditorNode[]): Page => ({ title: '', document: JSON.stringify(nodes), ...over } as Page)
const workspaceOf = (pages: Page[]): Workspace => ({ ...createEmptyWorkspace(), pages })

test('rowTime always shows the minutes, words noon and midnight as 12, and says All day for none', () => {
  assert.equal(rowTime(null), 'All day')
  assert.equal(rowTime('15:00'), '3:00 PM')
  assert.equal(rowTime('00:15'), '12:15 AM')
  assert.equal(rowTime('12:00'), '12:00 PM')
})

test('displayPageTitle reads Untitled for an empty title', () => {
  assert.equal(displayPageTitle({ title: '' }), 'Untitled')
  assert.equal(displayPageTitle({ title: 'Trip notes' }), 'Trip notes')
})

test('rowsFor leaves out a chip under the page\'s own Events heading and keeps one under another heading', () => {
  const page = pageOf({ id: 'day:2026-11-26', type: 'daily', date: '2026-11-26' }, [heading('h1', 'Events'), bullet('own', text('Standup')), heading('h2', 'Notes'), bullet('other', text('Dentist'))])
  const mine = { ...event('Standup'), line: { pageId: page.id, lineId: 'own' } }
  const elsewhere = { ...event('Dentist'), line: { pageId: page.id, lineId: 'other' } }
  assert.deepEqual(rowsFor(page, [mine, elsewhere]).map(e => e.title), ['Dentist'])
})

test('eventsAnchor goes under the Events heading, else after the last brought line, labelled', () => {
  assert.deepEqual(eventsAnchor([heading('h0', 'Plan'), heading('h1', 'Events')], new Set()), { afterId: 'h1', labelled: false })
  const doc = [heading('h0', 'Plan'), bullet('brought:1', text('From Tuesday')), bullet('brought:2', text('From Monday')), heading('h2', 'Notes')]
  assert.deepEqual(eventsAnchor(doc, new Set()), { afterId: 'brought:2', labelled: true })
  assert.deepEqual(eventsAnchor([para('p1', text('A line'))], new Set()), { afterId: null, labelled: true })
})

test('backLabel names the section here, the day and section elsewhere, a document by its title', () => {
  const today = pageOf({ id: 'day:2026-11-26', type: 'daily', date: '2026-11-26' }, [bullet('top', text('Above every heading')), heading('h1', ' Notes '), bullet('in', text('Under Notes'))])
  const wed = pageOf({ id: 'day:2026-11-25', type: 'daily', date: '2026-11-25' }, [bullet('top', text('Above')), heading('h1', 'Notes'), bullet('in', text('Under'))])
  const doc = pageOf({ id: 'doc-trip', type: 'document', title: 'Trip notes' }, [heading('h1', 'Notes'), bullet('in', text('Under'))])
  const ws = workspaceOf([today, wed, doc])
  assert.equal(backLabel(ws, today, { pageId: today.id, lineId: 'in' }), 'in Notes')
  assert.equal(backLabel(ws, today, { pageId: today.id, lineId: 'top' }), 'on this page')
  assert.equal(backLabel(ws, today, { pageId: wed.id, lineId: 'in' }), 'Wed, Nov 25 · Notes')
  assert.equal(backLabel(ws, today, { pageId: wed.id, lineId: 'top' }), 'Wed, Nov 25')
  assert.equal(backLabel(ws, today, { pageId: doc.id, lineId: 'in' }), 'Trip notes')
})
