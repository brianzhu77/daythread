// Moving lines on a phone (line-drag.ts, line-move.ts): what's held lands before or after its target as its siblings, at any depth.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { heldLabel, movedNotice, moveInTree } from '../src/domain/line-move.ts'
import type { EditorNode } from '../src/domain/editor-document.ts'

const n = (id: string, children: EditorNode[] = []): EditorNode => ({ id, type: 'paragraph', props: {}, content: [{ type: 'text', text: id, styles: {} }], children })
const ids = (doc: readonly EditorNode[] | null): string => (doc ?? []).map(x => (x.children?.length ? `${x.id}(${ids(x.children)})` : x.id)).join(' ')
const doc = [n('a'), n('b', [n('b1'), n('b2')]), n('c'), n('d')]

test('a line lands where it was let go, before or after, not at the end', () => {
  assert.equal(ids(moveInTree(doc, ['d'], { id: 'a', place: 'before' })), 'd a b(b1 b2) c')
  assert.equal(ids(moveInTree(doc, ['a'], { id: 'c', place: 'after' })), 'b(b1 b2) c a d')
  assert.equal(ids(moveInTree(doc, ['a'], { id: 'c', place: 'before' })), 'b(b1 b2) a c d')
})

test('a line moves with what is nested under it, and into or out of another line', () => {
  assert.equal(ids(moveInTree(doc, ['b'], { id: 'd', place: 'after' })), 'a c d b(b1 b2)')
  assert.equal(ids(moveInTree(doc, ['c'], { id: 'b2', place: 'before' })), 'a b(b1 c b2) d')
  assert.equal(ids(moveInTree(doc, ['b1'], { id: 'a', place: 'after' })), 'a b1 b(b2) c d')
})

test('a section, held together, keeps its order', () => {
  assert.equal(ids(moveInTree(doc, ['b', 'c'], { id: 'a', place: 'before' })), 'b(b1 b2) c a d')
})

test('nothing moves onto itself or into what is held', () => {
  assert.equal(moveInTree(doc, ['b'], { id: 'b', place: 'after' }), null)
  assert.equal(moveInTree(doc, ['b'], { id: 'b1', place: 'before' }), null)
  assert.equal(moveInTree(doc, ['x'], { id: 'a', place: 'before' }), null)
  assert.equal(ids(doc), 'a b(b1 b2) c d', 'the document given is left as it was')
})

const words = (id: string, t: string, type = 'paragraph'): EditorNode => ({ id, type, props: {}, content: [{ type: 'text', text: t, styles: {} }], children: [] })

test('the chip of a hold reads the first held line, and how many lines go with it', () => {
  assert.equal(heldLabel([words('a', 'Long walk')]), 'Long walk')
  assert.equal(heldLabel([words('a', 'Notes', 'heading'), words('b', 'one')]), 'Notes · 1 line')
  assert.equal(heldLabel([words('a', 'Notes', 'heading'), words('b', 'one'), words('c', 'two')]), 'Notes · 2 lines')
})

test('a chip is cut at forty characters, with the cut trimmed', () => {
  assert.equal(heldLabel([words('a', 'x'.repeat(40))]), 'x'.repeat(40))
  assert.equal(heldLabel([words('a', 'x'.repeat(41))]), `${'x'.repeat(39)}…`)
  assert.equal(heldLabel([words('a', `${'x'.repeat(38)} ${'y'.repeat(10)}`)]), `${'x'.repeat(38)}…`)
  assert.equal(heldLabel([words('a', `${'x'.repeat(38)}\u{1F600}${'y'.repeat(10)}`)]), `${'x'.repeat(38)}\u{1F600}…`)
})

test('a line with no words is named by what it is', () => {
  assert.equal(heldLabel([{ id: 'a', type: 'image', props: {}, children: [] }]), 'Image')
  assert.equal(heldLabel([{ id: 'a', type: 'syncedBlock', props: {}, children: [] }]), 'Synced block')
  assert.equal(heldLabel([words('a', '')]), 'Empty line')
  assert.equal(heldLabel([words('a', '   ')]), 'Empty line')
})

test('the notice of a drop quotes the first line, or says block', () => {
  assert.equal(movedNotice(words('a', 'Notes')), "Moved 'Notes'")
  assert.equal(movedNotice(words('a', '')), "Moved 'block'")
  assert.equal(movedNotice(words('a', '   ')), "Moved '   '")
})
