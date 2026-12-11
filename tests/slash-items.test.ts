// The `/` menu's items as pure functions (docs/plan/native-phase-1f2.md, Task 1): what the editor lists and what the
// native app's list is held to through fixtures/core/lists/slash.json.
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { en } from '@blocknote/core/locales'
import { libraryMenuItem, slashItems, slashLibraryKeys, slashMenuWords } from '../src/domain/slash-items.ts'

const titles = (query: string, options: { onTemplate: boolean; smartNotesOn: boolean }) => slashItems(query, options).map(item => item.title)
const everything = ['Task', 'Page', 'Link to page', 'Database', 'Button', 'Synced block', 'Bullet List', 'Heading 2', 'Heading 1', 'Heading 3', 'Quote', 'Numbered List', 'Body', 'Separator', 'Image', 'File', 'CSV']

test('slash items: everything, in the web order, with smart notes off', () => {
  assert.deepEqual(titles('', { onTemplate: false, smartNotesOn: false }), everything)
})

test('slash items: Smart note follows Synced block when smart notes are on', () => {
  assert.deepEqual(titles('', { onTemplate: false, smartNotesOn: true }), [...everything.slice(0, 6), 'Smart note', ...everything.slice(6)])
})

test('slash items: a template has no Page and no CSV, and no Smart note even when smart notes are on', () => {
  const want = everything.filter(title => title !== 'Page' && title !== 'CSV')
  assert.deepEqual(titles('', { onTemplate: true, smartNotesOn: false }), want)
  assert.deepEqual(titles('', { onTemplate: true, smartNotesOn: true }), want)
})

test('slash items: a plain line is Body and the divider is Separator, after BlockNote\'s own words', () => {
  assert.equal(slashMenuWords.paragraph.title, 'Body')
  assert.deepEqual(slashMenuWords.paragraph.aliases, [...en.slash_menu.paragraph.aliases, 'body', 'text', '正文'])
  assert.equal(slashMenuWords.divider.title, 'Separator')
  assert.deepEqual(slashMenuWords.divider.aliases, [...en.slash_menu.divider.aliases, 'separator', '---', '分隔线'])
})

test('slash items: h2 lists Heading 2 alone, and the Chinese word for task lists Task', () => {
  assert.deepEqual(titles('h2', { onTemplate: false, smartNotesOn: false }), ['Heading 2'])
  assert.deepEqual(titles('任务', { onTemplate: false, smartNotesOn: false }), ['Task'])
})

test('slash items: each item carries its group', () => {
  const groups = Object.fromEntries(slashItems('', { onTemplate: false, smartNotesOn: false }).map(item => [item.title, item.group]))
  assert.equal(groups['Task'], 'Suggested')
  assert.equal(groups['Bullet List'], 'Suggested')
  assert.equal(groups['Heading 2'], 'Suggested')
  assert.equal(groups['CSV'], 'Other')
  assert.equal(groups['Heading 1'], en.slash_menu.heading.group)
})

// The mapping layer: the menu keeps what BlockNote puts on a default item (its shortcut `badge`, its `onItemClick`).
test('library menu item: keeps the default item\'s badge and click, takes the icon, drops the subtext', () => {
  const click = () => {}
  const defaults = slashLibraryKeys.map(key => ({ key, title: key, subtext: 'second line', badge: `badge-${key}`, onItemClick: click }))
  for (const key of slashLibraryKeys) {
    const item = libraryMenuItem(defaults, key, 'icon')
    assert.equal(item.badge, `badge-${key}`)
    assert.equal(item.onItemClick, click)
    assert.equal(item.icon, 'icon')
    assert.equal(item.subtext, undefined)
  }
})

test('library menu item: a key BlockNote does not emit throws, naming the key', () => {
  assert.throws(() => libraryMenuItem([{ key: 'paragraph', onItemClick: () => {} }], 'divider', 'icon'), /divider/)
})
