// Writes fixtures/core: the cases the native app (native/) is held to, made from the domain in src/domain so the two
// cannot drift. `node scripts/export-core-fixtures.ts` writes them; with `--check` it writes nothing and exits 1,
// naming every file that differs, is missing, or exists without the script writing it.
// Output must be byte-identical on every run: no clock, no random source. Ids come from each command's operation id,
// and every command is given its own `at` and `today`.
import './fixed-time-zone.ts'
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { harness, dayId, todo, bullet, para, heading, chip, pageRef, card, text, under as underHeading, today as webToday, yesterday as webYesterday, tomorrow as webTomorrow, twoDaysAgo as webTwoDaysAgo } from '../tests/v2-helpers.ts'
import { flatNodes, inlineText, pageContentKey, pageNodes, rowRole, rowTaskId, sectionRange, type EditorNode } from '../src/domain/editor-document.ts'
import { heldLabel, movedNotice as lineMovedNotice, moveInTree } from '../src/domain/line-move.ts'
import { applyChanges, changesBetween } from '../src/domain/workspace-changes.ts'
import { forBrowser } from '../src/server/browser-workspace.ts'
import { strippedWorkspace } from '../src/domain/synced.ts'
import { applyCommand, createEmptyWorkspace, DomainError, getDayView, localDayIn, plannedOn } from '../src/domain/workspace.ts'
import { asTaskTree, taskAncestry } from '../src/domain/task-tree.ts'
import { rowTemplateTarget } from '../src/domain/day-template.ts'
import { dayEvents } from '../src/domain/chip-events.ts'
import { pagePreview, writtenDays } from '../src/domain/page-tree.ts'
import { DRAFT_RECIPE, draftOf, draftPageId, draftSettled, draftStale, draftView, moreOpenAfterIndex, planningEndIndex, planningRange, sameWords, skippedDays, type DraftItem, type DraftItemView } from '../src/domain/day-draft.ts'
import { buildDayDraftRequest, itemsFromModel, withSkippedPlan, type ModelSuggestion } from '../src/server/model/day-draft.ts'
import { addOpenLabel, appliedNotice, draftLineState, draftLineWords, draftWords, moreOpenWords, moveAnotherDayLabel, moveDayLabel, moveDays, moveLabel, movedNotice, pickerFirstDay, skippedLabel, skippedNotice, type DraftAskSummary } from '../src/components/draft-words.ts'
import { applyDraftAction, draftTicket, moveDraftAction, reopenDraftAction, skipDraftAction, snoozeDraftAction, type DraftTicket } from '../src/components/draft-actions.ts'
import { labelFor } from '../src/components/outbox.ts'
import { carriedSince } from '../src/domain/carried.ts'
import { repeatWords, type TodoRepeat, type TodoRepeatRule } from '../src/domain/todo-repeats.ts'
import { addDays, anotherDayOptions, daysBetween, deadlinePassed, longLabel, near, shortLabel, taskDateTag, weekday } from '../src/components/dates.ts'
import { chipLabel, pickerLabel, relativeDay } from '../src/components/date-labels.ts'
import { mentionText, withDateChip } from '../src/domain/date-chip.ts'
import { mayRead, readDate } from '../src/domain/date-reading.ts'
import { dateItems, type DateItem } from '../src/components/date-items.ts'
import { rowAction, rowMenu, type RowIntent } from '../src/components/row-menu-model.ts'
import { rowNotices, rowNoticeText } from '../src/components/row-notices.ts'
import { rowMarks, sinceLabel, type RowMarks } from '../src/components/row-marks.ts'
import { blockedByWords, blockedIn, blockerChange, blockerPicker, linkedBlockers } from '../src/components/blockers-view.ts'
import { nextDayLabel, nextLine, repeatFields, repeatMarkName, repeatMenuLabel, repeatsIn, ruleAfter, type RepeatEdit } from '../src/components/todo-repeat-view.ts'
import { inWeekOrder } from '../src/components/repeat-words.ts'
import { matchOptions } from '../src/components/property-values.ts'
import { backLabel, eventsAnchor, eventsHeading, eventsLine, rowsFor, rowTime, shortTime } from '../src/components/event-words.ts'
import { resolveLine } from '../src/domain/page-refs.ts'
import { dayFacts } from '../src/components/day-facts.ts'
import { planOnAction, planOnNotice } from '../src/components/plan-on.ts'
import { actionsLabel, emptySentences, listRowMenu, listRowThirdGroup, loadingWords, markDoneLabel, parentLine, rowThirdGroup, taskListSections, taskViews, upcomingLabel, viewLabels, type TaskView } from '../src/components/task-lists.ts'
import { calendarDays, cardTitle, DAYS_SHOWN, fullWeekday, historyWords, loadingWords as calendarLoadingWords, monthDay } from '../src/components/calendar-days.ts'
import { dayScreenState } from '../src/components/day-state.ts'
import { slashItems } from '../src/domain/slash-items.ts'
import { BlockNoteEditor, BlockNoteSchema, createInlineContentSpec, defaultBlockSpecs, defaultInlineContentSpecs, type PartialBlock } from '@blocknote/core'
import type { Action, Command, Page, Task, WeekStart, Workspace } from '../src/domain/types.ts'

// dates.ts words a date in the device's zone; the cases are the same wherever the script runs only if it is fixed.
if (Intl.DateTimeFormat().resolvedOptions().timeZone !== 'UTC') throw new Error('the time zone is not fixed: scripts/fixed-time-zone.ts must be the first import')
// sameWords lowercases in the host's locale (toLocaleLowerCase); the app lowercases as JavaScript does in English, so the
// cases are made only in an English one.
if (!Intl.DateTimeFormat().resolvedOptions().locale.startsWith('en')) throw new Error(`the locale is ${Intl.DateTimeFormat().resolvedOptions().locale}: the draft's cases are made in an English one. Run with LANG=en_US.UTF-8, and unset LC_ALL if it is set (set but empty, it resolves to "und")`)

// getUpcomingByDate sorts with localeCompare and no locale (src/domain/upcoming.ts); the app's table is written from en-US's answer
// (tasks/collation.json), which is the web's only where the default collation is en-US's.
{
  const printable = Array.from({ length: 95 }, (_, i) => String.fromCharCode(0x20 + i))
  if (JSON.stringify([...printable].sort((a, b) => a.localeCompare(b))) !== JSON.stringify([...printable].sort((a, b) => a.localeCompare(b, 'en-US')))) throw new Error("the default collation is not en-US's for ASCII")
}

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const dir = join(root, 'fixtures', 'core')
const files = new Map<string, string>()

/** Two-space JSON and a trailing newline. U+2028/U+2029 are written as escapes: the same string, safe in any editor. */
const render = (value: unknown): string => JSON.stringify(value, null, 2).replace(/\u2028/g, '\\u2028').replace(/\u2029/g, '\\u2029') + '\n'
const put = (path: string, value: unknown) => files.set(path, render(value))

const day = '2026-10-22'
const stamp = (n: number) => `2026-10-22T09:${String(n).padStart(2, '0')}:00.000Z`

// ---- documents ------------------------------------------------------------------------------------------------------
const documents = new Map<string, EditorNode[]>()
const block = (id: string, type: string, props: Record<string, unknown> = {}, content?: unknown[], children: EditorNode[] = []): EditorNode =>
  ({ id, type, props, ...(content ? { content } : {}), children } as EditorNode)
const styled = (t: string, styles: Record<string, unknown>) => ({ type: 'text', text: t, styles })
const link = (href: string, t: string) => ({ type: 'link', href, content: [text(t)] })

documents.set('empty', [])
documents.set('empty-paragraph', [para('p1')])
documents.set('lines', [
  para('l1', text('A paragraph')),
  heading('l2', 'Heading two'),
  block('l3', 'heading', { level: 1 }, [text('Heading one')]),
  block('l4', 'heading', { level: 3 }, [text('Heading three')]),
  bullet('l5', text('A bullet')),
  block('l6', 'numberedListItem', {}, [text('First')]),
  block('l7', 'numberedListItem', {}, [text('Second')]),
  bullet('l8', text('A bullet breaks the run')),
  block('l9', 'numberedListItem', {}, [text('Third, a new run')]),
  block('l10', 'quote', {}, [text('A quote')]),
  block('l11', 'divider'),
  todo('l12', 'A plan to-do', 'plan'),
  todo('l13', 'A reference to-do', 'reference'),
])
const under = (n: EditorNode, ...children: EditorNode[]): EditorNode => ({ ...n, children })
documents.set('nesting', [under(bullet('n1', text('Level one')), under(bullet('n2', text('Level two')), under(bullet('n3', text('Level three')), bullet('n4', text('Level four')))))])
documents.set('todo-nesting', [{ ...todo('t1', 'Parent', 'plan', day, [todo('t2', 'Child', 'plan', day, [todo('t3', 'Grandchild', 'reference', day)])]) }])
documents.set('inline', [
  para('i1', text('Before '), chip('ev-1', day), text(' and '), chip('ev-2', day, '14:30'), text(' after')),
  para('i2', text('See '), pageRef('doc-a', 'ref-1'), text(' and '), link('https://example.com/a?b=1&c=2', 'a link'), text('.')),
  para('i3', styled('bold', { bold: true }), styled('italic', { italic: true }), styled('underline', { underline: true }), styled('strike', { strike: true }), styled('code', { code: true }), styled('color', { textColor: 'red', backgroundColor: 'yellow' }), styled('all', { bold: true, italic: true, underline: true, strike: true, code: true })),
])
documents.set('text-edge-cases', [
  para('e1', text('中文：你好，世界')),
  para('e2', text('Emoji outside the BMP: \u{1F600} \u{1F468}\u200D\u{1F469}\u200D\u{1F467}')),
  para('e3', text('A quote " and a backslash \\ and \\" together')),
  para('e4', text('Separator \u2028 and bell \u0007 inside')),
  para('e5', text('Tab\tand newline\nand a slash / and </script>')),
])
documents.set('cards-and-blocks', [
  card('c1', 'doc-a'),
  block('c2', 'database', { pageId: 'db-1', view: '{"id":"v1","type":"table"}' }),
  block('c3', 'syncedBlock', { syncId: 'sync-1', rev: 0, key: '', roles: '' }, undefined, [para('c3a', text('Shown in two places'))]),
  block('c4', 'button', { label: 'Go', steps: '[]' }),
  block('c5', 'smartNote', { noteId: 'note-1' }),
  block('c6', 'image', { url: 'https://example.com/a.png', name: 'a.png', caption: 'A caption' }),
  block('c7', 'file', { url: 'https://example.com/a.pdf', name: 'a.pdf', caption: '' }),
  block('c8', 'pageLink', { pageId: 'doc-a', url: 'https://example.com/', line: 'bulletListItem' }),
  block('c9', 'sourceChecklist', { checked: true }, [text('An imported item')]),
  block('c10', 'table', {}, undefined),
  block('c11', 'codeBlock', { language: 'ts' }, [text('const a = 1')]),
])

// ---- the day with everything, with its workspace ----------------------------------------------------------------------
{
  const h = harness()
  h.run({ type: 'create-document', title: 'Reading list', body: '', pageId: 'doc-a' }, 'make-doc-a')
  h.run({ type: 'ensure-day', date: day }, 'make-day')
  const dayId = `day:${day}`
  const numbered = (id: string, t: string) => block(id, 'numberedListItem', {}, [text(t)])
  h.save(dayId, () => [
    para('d1', text('A top-level paragraph before any heading')),
    heading('d2', 'Plan'),
    todo('d3', 'Write the report', 'plan', day, [todo('d4', 'Outline it', 'plan', day, [todo('d5', 'Collect numbers', 'reference', day)])]),
    todo('d6', 'Call the dentist', 'plan', day),
    todo('d7', 'Read the paper', 'reference', day),
    block('d8', 'heading', { level: 1 }, [text('Notes')]),
    numbered('d9', 'First'), numbered('d10', 'Second'), bullet('d11', text('A bullet between runs')), numbered('d12', 'A new run'),
    block('d13', 'quote', {}, [text('A quote')]),
    block('d14', 'divider'),
    block('d15', 'heading', { level: 3 }, [text('Details')]),
    para('d16', text('Meet '), chip('ev-a', day), text(' or '), chip('ev-b', day, '09:30'), text(', see '), pageRef('doc-a', 'ref-a'), text(' and '), link('https://example.com/x', 'this link')),
    para('d17', styled('bold', { bold: true }), text(' '), styled('italic', { italic: true }), text(' '), styled('underline', { underline: true }), text(' '), styled('strike', { strike: true }), text(' '), styled('code', { code: true })),
    para('d18', text('中文 \u{1F600} " \\ \u2028 \u0007')),
    card('d19', 'doc-a'),
  ], { at: stamp(1), today: day })
  h.run({ type: 'task-status', taskId: h.task('Call the dentist').id, status: 'done', today: day }, 'tick-dentist')
  const page = h.page(dayId)
  const saved = pageNodes(page)
  const missing = todo('d20', 'A to-do whose task is not in the workspace', 'plan', day)
  const literal: EditorNode[] = [
    block('d21', 'database', { pageId: 'db-1', view: '' }),
    block('d22', 'syncedBlock', { syncId: 'sync-1', rev: 0, key: '', roles: '' }, undefined, [para('d22a', text('Shown in two places'))]),
    block('d23', 'button', { label: 'Go', steps: '' }),
    block('d24', 'smartNote', { noteId: 'note-1' }),
    block('d25', 'image', { url: 'https://example.com/a.png', name: 'a.png', caption: 'A caption' }),
    block('d26', 'file', { url: 'https://example.com/a.pdf', name: 'a.pdf', caption: '' }),
  ]
  page.document = JSON.stringify([...saved, missing, ...literal])
  const ws = forBrowser(h.ws)
  put('documents/day-with-everything.json', { document: page.document })
  put('workspaces/day-with-everything.json', ws)
}
for (const [name, nodes] of documents) put(`documents/${name}.json`, { document: JSON.stringify(nodes) })

// ---- inline text -----------------------------------------------------------------------------------------------------
{
  const contents: unknown[] = [
    '', 'plain string', [], null, 'not an array', [text('Hello')], [text('Hello, '), text('world')],
    [styled('bold', { bold: true }), styled(' and italic', { italic: true })],
    [text('see '), link('https://example.com', 'a link'), text('!')],
    [{ type: 'link', href: 'https://example.com', content: [text('a '), styled('styled', { bold: true }), text(' link')] }],
    [chip('e', day)], [chip('e', day, '09:30')], [chip('e', day, '14:05')], [chip('e', '2025-03-04', '00:00')], [chip('e', '2026-01-01', '23:59')],
    [text('At '), chip('e', day, '12:00'), text(' sharp')],
    // A chip's date must be a year from 100 on (validDate); stored dates are not held to that.
    [text('a'), chip('e', '0026-10-22'), text('b')], [chip('e', '0099-12-31', '09:00')], [chip('e', '0100-01-01')],
    // Every month's name, with and without a time; the day is also the month number so a mix-up shows.
    Array.from({ length: 12 }, (_, i) => { const n = String(i + 1).padStart(2, '0'); return chip('e', `2026-${n}-${n}`, i % 2 ? '08:05' : null) }),
    [pageRef('doc-a', 'r1')], [text('a'), pageRef('doc-a', 'r1', { newTitle: 'New' }), text('b')],
    [text('中文 \u{1F600} " \\ \u2028 \u0007')],
    [1, 'x', null, { type: 'text' }, { type: 'unknown' }, text('kept')],
    [{ type: 'text', text: 42, styles: {} }],
  ]
  const cases: unknown[] = []
  for (const content of contents) for (const pageDate of [null, day, '2025-06-01'] as const)
    cases.push({ content, pageDate, text: inlineText(content, pageDate) })
  put('inline-text/cases.json', cases)
}

// ---- changes -----------------------------------------------------------------------------------------------------------
type Step = (h: ReturnType<typeof harness>) => void
const world = () => {
  const h = harness()
  h.run({ type: 'create-document', title: 'First', body: '', pageId: 'doc-a' }, 'make-a')
  h.run({ type: 'create-document', title: 'Second', body: '', pageId: 'doc-b' }, 'make-b')
  h.run({ type: 'create-template', title: 'A template', pageId: 'tpl-1' }, 'make-template')
  h.run({ type: 'ensure-day', date: day }, 'make-day')
  h.save(`day:${day}`, () => [heading('h1', 'Plan'), todo('r1', 'Write the report', 'plan', day), todo('r2', 'Call the dentist', 'plan', day)], { at: stamp(1), today: day })
  return h
}
const changeCase = (name: string, step: Step, wrongBase = false) => {
  const h = world()
  const was = structuredClone(h.ws)
  step(h)
  const changes = changesBetween(was, h.ws)
  const before = forBrowser(wrongBase ? h.ws : was)
  const applied = applyChanges(before, changes)
  if (wrongBase !== (applied === null)) throw new Error(`${name}: expected ${wrongBase ? 'a refusal' : 'the changes to apply'}`)
  const after = applied ? strippedWorkspace(applied) : null
  if (after && JSON.stringify(after.pages) !== JSON.stringify(forBrowser(h.ws).pages)) throw new Error(`${name}: the app's copy does not match the server's`)
  put(`changes/${name}.json`, { before, changes, after })
}
changeCase('task-ticked', h => { h.run({ type: 'task-status', taskId: h.task('Write the report').id, status: 'done', today: day }, 'tick') })
changeCase('task-added', h => { h.run({ type: 'add-task', pageId: `day:${day}`, title: 'Water the plants', plannedOn: day }, 'add') })
changeCase('page-removed', h => { h.run({ type: 'delete-template', pageId: 'tpl-1' }, 'remove-template') })
changeCase('pages-reordered', h => { h.run({ type: 'move-page', pageId: 'doc-b', parentId: null, beforeId: 'doc-a' }, 'move-b') })
changeCase('wrong-base', h => { h.run({ type: 'task-status', taskId: h.task('Write the report').id, status: 'done', today: day }, 'tick') }, true)
if (!JSON.parse(files.get('changes/pages-reordered.json')!).changes.pages.order) throw new Error('pages-reordered must set `order`')
if (!JSON.parse(files.get('changes/page-removed.json')!).changes.pages.remove.length) throw new Error('page-removed must remove a page')
{
  const f = JSON.parse(files.get('changes/task-added.json')!)
  if (!f.changes.pages.upsert.length || !f.changes.tasks.upsert.length) throw new Error('task-added must upsert a page and a task')
}

// ---- today -------------------------------------------------------------------------------------------------------------
{
  const ats = ['2026-10-22T06:30:00Z', '2026-10-22T07:00:00Z', '2026-10-22T16:00:00Z', '2026-03-08T09:59:00Z', '2026-03-08T10:00:00Z']
  // The midnight after the Vancouver clock change: a fixed UTC-8 would read the second instant as the 8th.
  const springForward = ['2026-03-09T06:59:00Z', '2026-03-09T07:00:00Z']
  put('today/cases.json', [
    ...['America/Vancouver', 'Asia/Shanghai'].flatMap(timezone => ats.map(at => ({ timezone, at, day: localDayIn(timezone, at) }))),
    ...springForward.map(at => ({ timezone: 'America/Vancouver', at, day: localDayIn('America/Vancouver', at) })),
  ])
}

// ---- commands ----------------------------------------------------------------------------------------------------------
// What the native app predicts for a command before the server answers. `rows.tasks` is the expectation, written here
// and then held against what the domain did, so a case cannot quietly say something the domain does not.
const dayPageId = `day:${day}`
const plain = (name: string, h: ReturnType<typeof harness>, action: Action, rows: string[], repeating = false) => {
  const before = forBrowser(h.ws)
  let after = before
  try { after = forBrowser(h.run(action, `cmd-${name}`).workspace) } catch (e) { if (rows.length) throw e }
  const byId = <E extends { id: string }>(list: readonly E[]) => new Map(list.map(e => [e.id, JSON.stringify(e)]))
  const changed = <E extends { id: string }>(was: readonly E[], now: readonly E[]) => [...new Set([...was.map(e => e.id), ...now.map(e => e.id)])].filter(id => byId(was).get(id) !== byId(now).get(id))
  const tasks = changed(before.tasks, after.tasks), pages = changed(before.pages, after.pages)
  if (JSON.stringify([...rows].sort()) !== JSON.stringify([...tasks].sort()) && !(repeating && rows.every(id => tasks.includes(id)))) throw new Error(`${name}: rows.tasks ${JSON.stringify(rows)} but the domain changed ${JSON.stringify(tasks)}`)
  if (!repeating && pages.length) throw new Error(`${name}: the domain also changed pages ${JSON.stringify(pages)}`)
  put(`commands/${name}.json`, { before, action, rows: { tasks: rows }, after })
}
{
  const idOf = (h: ReturnType<typeof harness>) => h.task('Write the report').id
  const status = (h: ReturnType<typeof harness>, status: 'open' | 'done' | 'cancelled', extra: Record<string, string> = {}): Action => ({ type: 'task-status', taskId: idOf(h), status, ...extra } as Action)
  const ticked = () => { const h = world(); h.run({ type: 'task-status', taskId: idOf(h), status: 'done', today: day }, 'tick-first'); return h }
  { const h = world(); plain('tick', h, status(h, 'done', { today: day }), [idOf(h)]) }
  { const h = ticked(); plain('reopen', h, status(h, 'open'), [idOf(h)]) }
  { const h = world(); plain('tick-open-again', h, status(h, 'open'), [idOf(h)]) }
  { const h = world(); plain('cancel', h, status(h, 'cancelled', { today: day }), [idOf(h)]) }
  { const h = world(); plain('task-missing', h, { type: 'task-status', taskId: 'no-such-task', status: 'done', today: day }, []) }
  {
    const h = world()
    h.run({ type: 'set-todo-repeat', taskId: idOf(h), repeat: { every: 'day', interval: 1, from: 'schedule' }, today: day, at: stamp(2) }, 'repeat-daily')
    plain('tick-repeating', h, status(h, 'done', { today: day }), [idOf(h)], true)
    const f = JSON.parse(files.get('commands/tick-repeating.json')!)
    if (f.after.tasks.length !== f.before.tasks.length + 1) throw new Error('tick-repeating must make the next to-do')
  }
}

// ---- a day's page ------------------------------------------------------------------------------------------------------
// `live` is the rule of dayPage in src/domain/workspace.ts (not exported): a daily page of that date, not trashed.
{
  const isLive = (p: Page, date: string) => p.type === 'daily' && p.date === date && !p.trashedAt
  const lookup = (name: string, ws: Workspace) => {
    const days = ws.pages.filter(p => p.type === 'daily' && p.date === day)
    const trashed = days.filter(p => p.trashedAt).sort((a, b) => b.trashedAt!.localeCompare(a.trashedAt!))[0]
    return { name, workspace: forBrowser(ws), date: day, live: days.find(p => isLive(p, day))?.id ?? null, trashed: trashed?.id ?? null }
  }
  const fresh = () => { const h = harness(); h.run({ type: 'create-document', title: 'First', body: '', pageId: 'doc-a' }, 'make-a'); return h }
  const trash = (h: ReturnType<typeof harness>, id: string, n: number) => h.run({ type: 'delete-page', pageId: id, at: stamp(n) }, `trash-${n}`)
  const cases = []
  { const h = fresh(); h.run({ type: 'ensure-day', date: day }, 'make-day'); cases.push(lookup('live', h.ws)) }
  { const h = fresh(); cases.push(lookup('none', h.ws)) }
  { const h = fresh(); h.run({ type: 'ensure-day', date: day }, 'make-day'); trash(h, dayPageId, 10); cases.push(lookup('only-in-trash', h.ws)) }
  { const h = fresh(); h.run({ type: 'ensure-day', date: day }, 'make-day'); trash(h, dayPageId, 10); h.run({ type: 'ensure-day', date: day }, 'make-day-again'); cases.push(lookup('trashed-and-new', h.ws)) }
  {
    const h = fresh(); h.run({ type: 'ensure-day', date: day }, 'make-day'); trash(h, dayPageId, 10)
    h.run({ type: 'ensure-day', date: day }, 'make-day-again'); trash(h, `${dayPageId}:2`, 20)
    cases.push(lookup('two-in-trash', h.ws))
  }
  // By hand: the server never writes an empty trash stamp (Restore deletes the field), and the web reads one as live
  // (isTrashed is Boolean(trashedAt)): it holds the date, and it is no page in Trash.
  const emptyStamp = (h: ReturnType<typeof harness>, id: string, date: string) => {
    h.ws = { ...h.ws, pages: [...h.ws.pages, { id, type: 'daily', date, title: '', trashedAt: '', document: JSON.stringify([para(`${id}-l1`, text('Empty stamp'))]) }] }
  }
  {
    const h = fresh(); emptyStamp(h, dayPageId, day)
    const c = lookup('an-empty-trash-stamp-is-live', h.ws)
    if (c.live !== dayPageId || c.trashed !== null) throw new Error(`an-empty-trash-stamp-is-live: expected live ${dayPageId}, trashed null; got ${c.live}, ${c.trashed}`)
    if (getDayView(h.ws, day).page?.id !== dayPageId) throw new Error('an-empty-trash-stamp-is-live: the domain must hold the date with it')
    cases.push(c)
  }
  {
    const h = fresh(); h.run({ type: 'ensure-day', date: day }, 'make-day'); trash(h, dayPageId, 10); emptyStamp(h, `${dayPageId}:2`, day)
    const c = lookup('an-older-page-in-trash-and-an-empty-stamp', h.ws)
    if (c.live !== `${dayPageId}:2` || c.trashed !== dayPageId) throw new Error(`an-older-page-in-trash-and-an-empty-stamp: expected live ${dayPageId}:2, trashed ${dayPageId}; got ${c.live}, ${c.trashed}`)
    if (getDayView(h.ws, day).page?.id !== `${dayPageId}:2`) throw new Error('an-older-page-in-trash-and-an-empty-stamp: the domain must hold the date with the stamped page')
    cases.push(c)
  }
  const byName = new Map(cases.map(c => [c.name, c]))
  if (byName.get('trashed-and-new')!.live !== `${dayPageId}:2`) throw new Error('trashed-and-new: the new page must be day:<date>:2')
  if (byName.get('two-in-trash')!.trashed !== `${dayPageId}:2`) throw new Error('two-in-trash: the later trashedAt must be day:<date>:2')
  put('day-page/cases.json', cases)

  // day-page/states.json: `dayScreenState`, the day screen's branch, on the area's day as today (Thu 2026-10-22).
  const states: unknown[] = []
  const stateCase = (name: string, h: ReturnType<typeof harness>, date: string, wanted: string) => {
    const ws = forBrowser(h.ws)
    // An empty stamp (§16.14) only where a case is named for it.
    if (!name.startsWith('an-empty-trash-stamp') && ws.pages.some(p => p.trashedAt === '')) throw new Error(`day-page/states ${name}: a page with an empty trash stamp`)
    const state = dayScreenState(ws, date, day)
    // Not `expect`: it is declared further down the script, after this area runs.
    if (state !== wanted) throw new Error(`day-page/states ${name}: expected ${wanted}, got ${state}`)
    states.push({ name, workspace: ws, date, today: day, state })
  }
  const madeOn = (date: string) => { const h = fresh(); h.run({ type: 'ensure-day', date }, `make-${date}`); return h }
  const trashedOn = (date: string) => { const h = madeOn(date); h.run({ type: 'delete-page', pageId: dayId(date), at: stamp(10) }, 'trash-10'); return h }
  const before = addDays(day, -1), after = addDays(day, 1)
  stateCase('a-live-page', madeOn(day), day, 'page')
  stateCase('a-live-page-earlier', madeOn(before), before, 'page')
  stateCase('a-live-page-later', madeOn(after), after, 'page')
  stateCase('none-later', fresh(), after, 'future')
  stateCase('none-earlier', fresh(), before, 'make')
  stateCase('none-today', fresh(), day, 'make')
  stateCase('in-trash-earlier', trashedOn(before), before, 'trash')
  stateCase('in-trash-today', trashedOn(day), day, 'trash')
  stateCase('in-trash-later', trashedOn(after), after, 'future')
  {
    const h = trashedOn(after); h.run({ type: 'ensure-day', date: after }, 'make-again')
    if (!h.ws.pages.some(p => p.date === after && p.trashedAt)) throw new Error('day-page/states: the later page must still be in Trash')
    stateCase('a-later-page-in-trash-with-a-new-live-one', h, after, 'page')
  }
  {
    const stampedOn = (date: string) => { const h = fresh(); emptyStamp(h, dayId(date), date); return h }
    stateCase('an-empty-trash-stamp-today', stampedOn(day), day, 'page')
    stateCase('an-empty-trash-stamp-earlier', stampedOn(before), before, 'page')
    stateCase('an-empty-trash-stamp-later', stampedOn(after), after, 'page')
  }
  if (states.length !== 13) throw new Error(`day-page/states: the cases: expected 13, got ${states.length}`)
  put('day-page/states.json', states)
}

// ---- written days ------------------------------------------------------------------------------------------------------
// Each workspace has a day that counts and one that does not, for one rule of hasContent (src/domain/page-tree.ts).
// Days are made by ensure-day; the rows and lines are set on the page's document directly, since the commands that
// make them also add a template's lines.
{
  const [first, second] = ['2026-10-20', '2026-10-21']
  // `h.page` is read afresh in each step: a command replaces the workspace's pages.
  const build = (name: string, set: (h: ReturnType<typeof harness>, counts: string, doesNot: string) => void) => {
    const h = harness()
    for (const d of [first, second]) { h.day(d); h.page(dayId(d)).document = JSON.stringify([]) }
    set(h, dayId(first), dayId(second))
    const written = [...writtenDays(h.ws)].sort()
    if (JSON.stringify(written) !== JSON.stringify([first])) throw new Error(`written-days ${name}: expected only ${first}, got ${written}`)
    return { name, workspace: forBrowser(h.ws), days: written }
  }
  const doc = (h: ReturnType<typeof harness>, id: string, ...nodes: EditorNode[]) => { h.page(id).document = JSON.stringify(nodes) }
  const row = (id: string, taskId: string, ...content: unknown[]): EditorNode => block(id, 'task', { taskId, role: 'plan', planDate: '' }, content)
  const cases = [
    // A real to-do from add-task, so the row's task exists; its template lines are cleared to leave the row alone.
    build('todo-row-with-a-task', (h, a, b) => { h.run({ type: 'add-task', pageId: a, title: 'Pay rent', plannedOn: first }, 'add'); doc(h, a, ...pageNodes(h.page(a)).filter(n => n.type === 'task')); doc(h, b, row('r2', 'editor-task:r2')) }),
    build('todo-row-editor-id-without-words', (h, a, b) => { doc(h, a, para('p1', text('Words'))); doc(h, b, row('r1', 'editor-task:r1')) }),
    build('file-block-with-a-url', (h, a, b) => { doc(h, a, block('f1', 'file', { url: 'https://example.com/a.pdf', name: 'a.pdf', caption: '' })); doc(h, b, block('f2', 'file', { url: '', name: '', caption: '' })) }),
    build('smart-note', (h, a) => { doc(h, a, block('s1', 'smartNote', { noteId: 'note-1' })) }),
    build('line-with-words', (h, a, b) => { doc(h, a, para('p1', text('Went for a run'))); doc(h, b, para('p2', text('   '))) }),
    build('heading-only', (h, a, b) => { doc(h, a, para('p1', text('Words'))); doc(h, b, heading('h1', 'Plan')) }),
    build('day-in-trash-with-words', (h, a, b) => { doc(h, a, para('p1', text('Words'))); doc(h, b, para('p2', text('Words'))); h.run({ type: 'delete-page', pageId: b, at: stamp(10) }, 'trash-b') }),
    build('empty-day-with-a-page-under-it', (h, a) => { h.run({ type: 'create-document', title: 'Notes', body: '', pageId: 'doc-under', parentId: a }, 'make-under') }),
    // No command makes a draft page without the model's answer, so this one page is built by hand (day-draft.ts).
    build('empty-day-with-only-its-draft', (h, a, b) => {
      doc(h, a, para('p1', text('Words')))
      h.ws.pages.push({ id: draftPageId(b), type: 'draft', date: null, title: '', parentId: b, document: JSON.stringify({ status: 'ready', items: [], moreOpen: [] }) })
    }),
  ]
  put('written-days/cases.json', cases)
}

// ---- labels ------------------------------------------------------------------------------------------------------------
{
  const longTitle = 'A to-do whose title runs well past the forty characters the banner keeps'
  const cases: unknown[] = []
  const label = (name: string, action: Action, h = world()) => {
    const workspace = forBrowser(h.ws)
    cases.push({ name, workspace, action, label: labelFor(action, workspace) })
  }
  const withTask = (title: string) => { const h = world(); h.run({ type: 'add-task', pageId: dayPageId, title, plannedOn: day }, `add-${title.length}`); return h }
  const status = (h: ReturnType<typeof harness>, title: string, to: 'open' | 'done' | 'cancelled'): Action => ({ type: 'task-status', taskId: h.task(title).id, status: to, today: day })
  { const h = world(); label('task-status-done', status(h, 'Write the report', 'done'), h); label('task-status-open', status(h, 'Write the report', 'open'), h); label('task-status-cancelled', status(h, 'Write the report', 'cancelled'), h) }
  { const h = withTask(longTitle); label('title-longer-than-40', status(h, longTitle, 'done'), h) }
  { const h = withTask('Call "Sam" back'); label('title-with-a-quote', status(h, 'Call "Sam" back', 'done'), h) }
  { const h = withTask('给妈妈打电话'); label('title-in-chinese', status(h, '给妈妈打电话', 'done'), h) }
  label('ensure-day', { type: 'ensure-day', date: day })
  label('restore-batch', { type: 'restore-batch', trashId: 'trash-1' })
  put('labels/cases.json', cases)
}

// ---- the content key ---------------------------------------------------------------------------------------------------
// `document` is the page's stored string, as a client holds it; the key is `pageContentKey` of it. A synced block is
// stored without its lines, and the key is of that stored form, so the server's expanded copy gives the same key.
{
  const syncedPage = () => {
    const h = harness()
    h.run({ type: 'create-document', title: 'Notes', body: '', pageId: 'notes' }, 'make-notes')
    h.save('notes', d => [...d, para('p1', text('Before')), block('s1', 'syncedBlock', { syncId: 'sync-1', roles: '' }, undefined, [para('l1', text('Shown in two places'))])], { at: stamp(1) })
    return h
  }
  const h = syncedPage()
  const stored = forBrowser(h.ws).pages.find(p => p.id === 'notes')!
  const keyOfStored = pageContentKey(stored)
  if (keyOfStored !== pageContentKey(h.page('notes'))) throw new Error('content-key synced-block: the stored form and the expanded form must give one key')
  if (JSON.parse(stored.document).some((n: EditorNode) => n.type === 'syncedBlock' && n.children?.length)) throw new Error('content-key synced-block: the stored form must hold no lines')
  const caseOf = (name: string, document: string) => ({ name, document, key: pageContentKey({ document }) })
  put('content-key/cases.json', [
    caseOf('empty', JSON.stringify([])),
    caseOf('ascii', JSON.stringify([para('k1', text('Hello, world'))])),
    caseOf('chinese', JSON.stringify([para('k1', text('中文：你好，世界'))])),
    caseOf('emoji-outside-the-basic-plane', JSON.stringify([para('k1', text('A \u{1F600} and a family \u{1F468}‍\u{1F469}‍\u{1F467}'))])),
    caseOf('synced-block', stored.document),
  ])
}

// ---- saves -------------------------------------------------------------------------------------------------------------
// A save as the native app sends it (its document is the stored one, edited), and what the server does with it.
// `{ before, operationId, expectedRevision, action, after, message }` for a save taken and `{ before, operationId,
// expectedRevision, action, refused }` for one refused; `after` and `before` are workspaces as the browser gets them.
{
  const saveAs = (h: ReturnType<typeof harness>, pageId: string, edit: (nodes: EditorNode[]) => EditorNode[], extra: Partial<Extract<Action, { type: 'save-editor' }>> = {}): Extract<Action, { type: 'save-editor' }> => {
    const page = forBrowser(h.ws).pages.find(p => p.id === pageId)!
    return { type: 'save-editor', pageId, expectedContent: pageContentKey(page), document: JSON.stringify(edit(structuredClone(pageNodes(page)))), today: day, at: stamp(30), ...extra }
  }
  const command = (h: ReturnType<typeof harness>, operationId: string, action: Action, expectedRevision = h.ws.revision): Command => ({ operationId, expectedRevision, action })
  const taken = (name: string, h: ReturnType<typeof harness>, c: Command, check: (before: Workspace, after: Workspace, message: string) => void) => {
    const before = forBrowser(h.ws)
    const result = applyCommand(h.ws, c)
    h.ws = result.workspace
    const after = forBrowser(result.workspace)
    check(before, after, result.receipt.message)
    put(`saves/${name}.json`, { before, operationId: c.operationId, expectedRevision: c.expectedRevision, action: c.action, after, message: result.receipt.message })
    return { before, after, result }
  }
  const refused = (name: string, h: ReturnType<typeof harness>, c: Command, message: string) => {
    const before = forBrowser(h.ws)
    try { applyCommand(h.ws, c) } catch (e) {
      if (!(e instanceof DomainError) || e.message !== message) throw new Error(`saves ${name}: expected the refusal "${message}", got ${e instanceof Error ? e.message : e}`)
      put(`saves/${name}.json`, { before, operationId: c.operationId, expectedRevision: c.expectedRevision, action: c.action, refused: message })
      return
    }
    throw new Error(`saves ${name}: the save was not refused`)
  }
  const must = (ok: boolean, what: string) => { if (!ok) throw new Error(`saves: ${what}`) }
  const pageOf = (ws: Workspace, id: string) => ws.pages.find(p => p.id === id)!
  const wordsOf = (ws: Workspace, id: string) => pageNodes(pageOf(ws, id)).map(n => inlineText(n.content)).join('\n')

  const run = (name: string, build: (h: ReturnType<typeof world>) => Command, check: (before: Workspace, after: Workspace, message: string) => void) => { const h = world(); return taken(name, h, build(h), check) }

  run('typed-words', h => command(h, 'save-typed', saveAs(h, dayPageId, d => [...d, para('typed', text('Went for a run'))])), (_b, after, message) => {
    must(message === 'Page saved', 'typed-words: message'); must(wordsOf(after, dayPageId).includes('Went for a run'), 'typed-words: the words are in the page')
  })
  run('new-to-do', h => command(h, 'save-new-todo', saveAs(h, dayPageId, d => [...d, todo('n1', 'Water the plants', 'plan', day)])), (before, after) => {
    const made = after.tasks.find(t => t.id === 'editor-task:n1')
    must(!before.tasks.some(t => t.id === 'editor-task:n1') && made?.title === 'Water the plants', 'new-to-do: the to-do is made under editor-task:n1')
  })
  run('new-to-do-without-words', h => command(h, 'save-new-todo-empty', saveAs(h, dayPageId, d => [...d, todo('n2', '', 'plan', day)])), (before, after) => {
    must(after.tasks.length === before.tasks.length, 'new-to-do-without-words: no to-do is made')
    must(pageNodes(pageOf(after, dayPageId)).some(n => n.id === 'n2'), 'new-to-do-without-words: the row is kept')
  })
  run('to-do-words-deleted', h => command(h, 'save-words-deleted', saveAs(h, dayPageId, d => d.map(n => n.id === 'r1' ? { ...n, content: [] } : n))), (_b, after) => {
    must(after.tasks.find(t => t.id === 'editor-task:r1')?.title === '', 'to-do-words-deleted: the title becomes ""')
  })
  run('row-removed', h => command(h, 'save-row-removed', saveAs(h, dayPageId, d => d.filter(n => n.id !== 'r2'))), (before, after) => {
    must(before.tasks.some(t => t.id === 'editor-task:r2') && !after.tasks.some(t => t.id === 'editor-task:r2'), 'row-removed: the to-do leaves tasks')
    must(after.deletedTasks.some(t => t.id === 'editor-task:r2'), 'row-removed: the to-do goes to deletedTasks')
  })
  // settleAfterRowsLeft: a removed row only pauses its to-do when it was a plan row removed on its own (singleDeleteIds), on
  // today's page, planned there, and the to-do still has a row on another page. Here another page holds a reference row.
  {
    const h = world()
    h.run({ type: 'create-document', title: 'Reading', body: '', pageId: 'doc-c' }, 'make-c')
    const elsewhere = saveAs(h, 'doc-c', d => [...d, block('x1', 'task', { taskId: 'editor-task:r2', role: 'reference', planDate: '' }, [text('Call the dentist')])], { at: stamp(2) })
    h.run(elsewhere, 'save-elsewhere-row')
    taken('row-removed-kept-elsewhere', h, command(h, 'save-row-removed-kept', saveAs(h, dayPageId, d => d.filter(n => n.id !== 'r2'), { singleDeleteIds: ['r2'] })), (before, after) => {
      const t = after.tasks.find(x => x.id === 'editor-task:r2')
      must(Boolean(t) && !after.deletedTasks.some(x => x.id === 'editor-task:r2'), 'row-removed-kept-elsewhere: the to-do is kept')
      must(before.tasks.find(x => x.id === 'editor-task:r2')?.paused !== true && t?.paused === true, 'row-removed-kept-elsewhere: the to-do is paused')
      must(!pageNodes(pageOf(after, dayPageId)).some(n => n.id === 'r2') && pageNodes(pageOf(after, 'doc-c')).some(n => n.id === 'x1'), 'row-removed-kept-elsewhere: the row left today and stays on the other page')
    })
  }
  // A page holding a synced block and a database block, saved from its stored form with one paragraph's words changed.
  // The stored form carries the synced block without its lines; no detach or adopt field is sent, and none is needed.
  {
    const h = harness()
    h.run({ type: 'create-document', title: 'Books', body: '', pageId: 'books' }, 'make-books')
    h.save('books', d => [...d, para('p1', text('Hello')), block('s1', 'syncedBlock', { syncId: 'sync-1', roles: '' }, undefined, [para('l1', text('Shown in two places'))]), block('home', 'database', { pageId: 'list', view: '' }), para('p2', text('Tail'))], { at: stamp(1) })
    h.run({ type: 'create-database', pageId: 'list', parentId: 'books', homeBlockId: 'home', title: 'Reading list' }, 'make-list')
    const action = saveAs(h, 'books', d => d.map(n => n.id === 'p1' ? { ...n, content: [text('Hello, world')] } : n))
    if ('detachDatabaseIds' in action || 'adoptDatabaseBlocks' in action) throw new Error('untouched-synced-and-database: the save must not send detach or adopt fields')
    taken('untouched-synced-and-database', h, command(h, 'save-untouched', action), (before, after, message) => {
      must(message === 'Page saved', 'untouched-synced-and-database: message')
      must(JSON.stringify(after.synced) === JSON.stringify(before.synced), 'untouched-synced-and-database: the synced record is unchanged')
      must(after.pages.some(p => p.id === 'list' && !p.trashedAt && p.parentId === 'books'), 'untouched-synced-and-database: the database stays on the page')
      const nodes = pageNodes(pageOf(after, 'books'))
      must(nodes.some(n => n.id === 's1' && n.type === 'syncedBlock') && nodes.some(n => n.id === 'home' && n.type === 'database'), 'untouched-synced-and-database: both blocks are kept')
      must(wordsOf(after, 'books').includes('Hello, world') && !wordsOf(before, 'books').includes('Hello, world'), 'untouched-synced-and-database: the paragraph\'s words changed')
    })
  }
  // The same operation again is answered with the same receipt and changes nothing; its expected revision is not looked at.
  {
    const h = world()
    const c = command(h, 'save-twice', saveAs(h, dayPageId, d => [...d, para('typed', text('Went for a run'))]))
    const first = taken('same-operation-twice', h, c, () => {})
    const again = applyCommand(h.ws, c)
    must(JSON.stringify(again.receipt) === JSON.stringify(first.result.receipt), 'same-operation-twice: the second answer equals the first')
    must(JSON.stringify(forBrowser(again.workspace)) === JSON.stringify(first.after), 'same-operation-twice: the workspace is unchanged by the second')
    const file = JSON.parse(files.get('saves/same-operation-twice.json')!)
    put('saves/same-operation-twice.json', { ...file, second: { message: again.receipt.message, after: forBrowser(again.workspace) } })
  }
  {
    const h = world()
    const stale = saveAs(h, dayPageId, d => [...d, para('mine', text('Mine'))])
    h.save(dayPageId, d => [...d, para('theirs', text('Theirs'))], { at: stamp(3) })
    refused('page-changed-elsewhere', h, command(h, 'save-stale-page', stale), 'Page changed elsewhere. Your editor draft is kept; reload or copy it before resolving.')
  }
  {
    const h = world()
    const c = command(h, 'save-stale-revision', saveAs(h, dayPageId, d => [...d, para('mine', text('Mine'))]), h.ws.revision - 1)
    refused('saved-elsewhere', h, c, 'Saved elsewhere. Reload before applying; your input is kept here.')
  }
}

// ---- the to-do row -----------------------------------------------------------------------------------------------------
// What a to-do's row on a day page says and does (docs/design/native-phase-1.md §11), made by running the web's own functions
// (src/components) and the server's own commands. Today is Thu 2026-11-26 unless a case says otherwise, and the time zone is
// fixed (scripts/fixed-time-zone.ts). Each case is held to the words its name gives, so a change to the web that alters one
// fails here rather than quietly changing what the native app is held to.
const TODAY = '2026-11-26'
const expect = (what: string, actual: unknown, wanted: unknown) => {
  if (JSON.stringify(actual) !== JSON.stringify(wanted)) throw new Error(`${what}: expected ${JSON.stringify(wanted)}, got ${JSON.stringify(actual)}`)
}
function aTask(over: Partial<Task> = {}): Task {
  return { id: 't1', title: 'A to-do', status: 'open', version: 1, paused: false, deadlineOn: null, attentionOn: null, createdOn: '2026-11-01', sourcePageId: 'p', ...over }
}

// dates/words.json
{
  const dates = [...Array.from({ length: 19 }, (_, i) => addDays(TODAY, i - 8)), '2025-11-03', '2026-12-31', '2027-01-01', '2027-11-24', '2028-02-29']
  const cases = dates.map(date => ({
    date, today: TODAY, daysBetween: daysBetween(TODAY, date), weekday: weekday(date), shortLabel: shortLabel(date), longLabel: longLabel(date),
    near: near(date, TODAY), sinceLabel: sinceLabel(date, TODAY), nextDayLabel: nextDayLabel(date, TODAY),
  }))
  const at = (date: string) => cases.find(c => c.date === date)!
  expect('dates/words: six days ahead is a short label', at('2026-12-02').near, 'Wed 12/2')
  expect('dates/words: five days ahead is a weekday', at('2026-12-01').near, 'Tue')
  expect('dates/words: Since carries another year', at('2025-11-03').sinceLabel, 'Nov 3, 2025')
  expect('dates/words: Next carries another year', at('2027-11-24').nextDayLabel, 'Wed, Nov 24, 2027')
  expect('dates/words: a leap day', [at('2028-02-29').weekday, at('2028-02-29').shortLabel], ['Tue', 'Tue 2/29'])
  put('dates/words.json', cases)
}

// dates/tags.json: each shape of a to-do's dates on today's page, a past page and a future page, planned and not.
{
  const shapes: [name: string, deadlineOn: string | null, attentionOn: string | null][] = [
    ['due-today', '2026-11-26', null], ['due-tomorrow', '2026-11-27', null], ['due-sunday', '2026-11-29', null], ['due-tuesday', '2026-12-01', null],
    ['due-six-days-ahead', '2026-12-02', null], ['due-passed', '2026-11-23', null], ['due-on-a-past-pages-day', '2026-11-20', null], ['due-on-a-future-pages-day', '2026-12-03', null],
    ['start-today', null, '2026-11-26'], ['start-tomorrow', null, '2026-11-27'], ['start-passed', null, '2026-11-20'],
    ['start-and-due-the-same-far-day', '2026-12-05', '2026-12-05'], ['start-and-due-tomorrow', '2026-11-27', '2026-11-27'], ['start-monday-due-far-sunday', '2026-12-06', '2026-11-30'],
    ['start-tomorrow-due-saturday', '2026-11-28', '2026-11-27'], ['start-today-due-sunday', '2026-11-29', '2026-11-26'], ['start-tomorrow-due-passed', '2026-11-23', '2026-11-27'],
  ]
  const pages = [['today', TODAY], ['a-past-page', '2026-11-20'], ['a-future-page', '2026-12-03']] as const
  const cases = shapes.flatMap(([shape, deadlineOn, attentionOn]) => pages.flatMap(([pageName, pageDate]) => [true, false].map(isPlanned => {
    const planned = isPlanned ? pageDate : null
    const task = aTask({ deadlineOn, attentionOn })
    return { name: `${shape}, ${pageName}, ${isPlanned ? 'planned' : 'unplanned'}`, deadlineOn, attentionOn, today: TODAY, pageDate, planned, text: taskDateTag(task, TODAY, pageDate, planned), passed: deadlinePassed(task, TODAY) }
  })))
  const text = (name: string) => cases.find(c => c.name === name)!.text
  const onToday: Record<string, string> = {
    'due-today': 'Due today', 'due-tomorrow': 'Due tomorrow', 'due-sunday': 'Due Sun', 'due-tuesday': 'Due Tue', 'due-six-days-ahead': 'Due Wed 12/2', 'due-passed': 'Was due Mon',
    'start-today': 'Start today', 'start-tomorrow': 'Start tomorrow', 'start-passed': '', 'start-and-due-the-same-far-day': 'Start Sat 12/5 · Due Sat 12/5',
    'start-and-due-tomorrow': 'Due tomorrow · Start tomorrow', 'start-monday-due-far-sunday': 'Start Mon · Due Sun 12/6', 'start-tomorrow-due-saturday': 'Due Sat · Start tomorrow',
    'start-today-due-sunday': 'Start today · Due Sun', 'start-tomorrow-due-passed': 'Was due Mon',
  }
  for (const [shape, words] of Object.entries(onToday)) expect(`dates/tags: ${shape} on today's page`, text(`${shape}, today, planned`), words)
  expect('dates/tags: nothing planned reads Unscheduled', text('start-passed, today, unplanned'), 'Unscheduled')
  expect('dates/tags: a Due date seen from a past page', text('due-passed, a-past-page, planned'), 'Due Mon 11/23')
  expect('dates/tags: Due that day on a past page', text('due-on-a-past-pages-day, a-past-page, planned'), 'Due that day')
  expect('dates/tags: Due that day on a future page', text('due-on-a-future-pages-day, a-future-page, planned'), 'Due that day')
  if (cases.length !== 17 * 3 * 2) throw new Error('dates/tags: expected 17 shapes on 3 pages, planned and not')
  put('dates/tags.json', cases)
}

// dates/chip-labels.json: the words of a date chip (chipLabel), the picker's date (pickerLabel), its relative word (relativeDay) and the chip's stored text (mentionText).
{
  const rows: [name: string, date: string, time: string | null, want: string, opts?: { today?: string; pageDate?: string | null }][] = [
    ['today', '2026-11-26', null, 'Today'],
    ['today-at-half-past-nine', '2026-11-26', '09:30', 'Today · 9:30 AM'],
    ['tomorrow-at-three', '2026-11-27', '15:00', 'Tomorrow · 3 PM'],
    ['yesterday', '2026-11-25', null, 'Wed, Nov 25'],
    ['two-days-on', '2026-11-28', null, 'Sat, Nov 28'],
    ['eight-days-ago', '2026-11-18', null, 'Wed, Nov 18'],
    ['nine-o-clock', '2026-11-28', '09:00', 'Sat, Nov 28 · 9 AM'],
    ['noon', '2026-11-28', '12:00', 'Sat, Nov 28 · 12 PM'],
    ['a-quarter-past-midnight', '2026-11-28', '00:15', 'Sat, Nov 28 · 12:15 AM'],
    ['a-minute-to-midnight', '2026-11-28', '23:59', 'Sat, Nov 28 · 11:59 PM'],
    ['half-past-noon', '2026-11-28', '12:30', 'Sat, Nov 28 · 12:30 PM'],
    ['an-empty-time', '2026-11-28', '', 'Sat, Nov 28'],
    ['next-year-on-this-year-s-page', '2027-01-05', null, 'Tue, Jan 5, 2027'],
    ['next-year-on-next-year-s-page', '2027-01-05', null, 'Tue, Jan 5', { pageDate: '2027-01-04' }],
    ['this-year-on-last-year-s-page', '2026-12-01', null, 'Tue, Dec 1, 2026', { pageDate: '2025-12-31' }],
    ['a-page-with-no-date-this-year', '2026-12-01', null, 'Tue, Dec 1', { pageDate: null }],
    ['a-page-with-no-date-next-year', '2027-02-03', '18:00', 'Wed, Feb 3, 2027 · 6 PM', { pageDate: null }],
    ['tomorrow-across-the-year', '2027-01-01', null, 'Tomorrow', { today: '2026-12-31', pageDate: '2026-12-31' }],
    ['today-on-a-past-page', '2026-11-26', null, 'Today', { pageDate: '2026-11-20' }],
    ['a-leap-day', '2028-02-29', null, 'Tue, Feb 29, 2028'],
    ['a-month-on', '2026-12-26', null, 'Sat, Dec 26'],
    ['across-a-clock-change', '2027-03-17', null, 'Wed, Mar 17', { today: '2027-03-10', pageDate: '2027-03-10' }],
  ]
  const cases = rows.map(([name, date, time, want, opts]) => {
    const today = opts?.today ?? TODAY
    const pageDate = opts && 'pageDate' in opts ? opts.pageDate! : today
    expect(`dates/chip-labels: ${name}`, chipLabel(date, time, today, pageDate), want)
    return { name, date, time, today, pageDate, chipLabel: chipLabel(date, time, today, pageDate), pickerLabel: pickerLabel(date, pageDate ?? today), relativeDay: relativeDay(date, today), mentionText: mentionText({ date, time }, pageDate) }
  })
  const at = (name: string) => cases.find(c => c.name === name)!
  expect('dates/chip-labels: yesterday reads Yesterday', at('yesterday').relativeDay, 'Yesterday')
  expect('dates/chip-labels: eight days ago', at('eight-days-ago').relativeDay, '8 days ago')
  expect('dates/chip-labels: tomorrow reads Tomorrow', at('tomorrow-at-three').relativeDay, 'Tomorrow')
  expect('dates/chip-labels: a month on', at('a-month-on').relativeDay, 'in 30 days')
  expect('dates/chip-labels: across a clock change', at('across-a-clock-change').relativeDay, 'in 7 days')
  expect('dates/chip-labels: the picker names next year', at('next-year-on-this-year-s-page').pickerLabel, 'Tue, Jan 5, 2027')
  expect('dates/chip-labels: the picker across the year', at('tomorrow-across-the-year').pickerLabel, 'Fri, Jan 1, 2027')
  expect('dates/chip-labels: a page with no date always gets the year', at('a-page-with-no-date-this-year').mentionText, '@Dec 1, 2026')
  expect('dates/chip-labels: the cases', cases.length, 22)
  put('dates/chip-labels.json', cases)
}

// lists/slash.json: the `/` menu's items for a query (slashItems), as the app's list is held to them. The app lists nine of
// them (Task, the two suggested library items and the rest of the library without Image and File), whatever a case's
// `onTemplate`; each case is held to the app's nine it names, in order.
{
  const nine = ['Task', 'Bullet List', 'Heading 2', 'Heading 1', 'Heading 3', 'Quote', 'Numbered List', 'Body', 'Separator']
  const rows: [name: string, query: string, onTemplate: boolean, want: string[]][] = [
    ['everything', '', false, nine],
    ['h', 'h', false, ['Heading 2', 'Heading 1', 'Heading 3', 'Body', 'Separator']],
    ['head', 'head', false, ['Heading 2', 'Heading 1', 'Heading 3']],
    ['h2', 'h2', false, ['Heading 2']],
    ['heading-2-by-title', 'heading 2', false, ['Heading 2']],
    ['li', 'li', false, ['Bullet List', 'Numbered List', 'Separator']],
    ['list', 'list', false, ['Bullet List', 'Numbered List']],
    ['to', 'to', false, ['Task', 'Separator']],
    ['task-in-chinese', '任务', false, ['Task']],
    ['task-upper-case', 'TASK', false, ['Task']],
    ['separator-in-chinese', '分隔线', false, ['Separator']],
    ['three-dashes', '---', false, ['Separator']],
    ['hr', 'hr', false, ['Separator']],
    ['body-in-chinese', '正文', false, ['Body']],
    ['body-by-title', 'Body', false, ['Body']],
    ['text', 'text', false, ['Body']],
    ['q', 'q', false, ['Quote']],
    ['sub', 'sub', false, ['Heading 2', 'Heading 3']],
    ['p', 'p', false, ['Body', 'Separator']],
    ['one', '1', false, ['Heading 1']],
    ['a-space', ' ', false, ['Bullet List', 'Heading 2', 'Heading 1', 'Heading 3', 'Numbered List', 'Separator']],
    ['nothing', 'xyz', false, []],
    ['page', 'page', false, []],
    ['template-p', 'p', true, ['Body', 'Separator']],
  ]
  const cases = rows.map(([name, query, onTemplate, want]) => {
    const items = slashItems(query, { onTemplate, smartNotesOn: false }).map(item => ({ title: item.title, aliases: [...item.aliases] }))
    expect(`lists/slash: ${name}`, items.map(item => item.title).filter(title => nine.includes(title)), want)
    return { name, query, onTemplate, items }
  })
  expect('lists/slash: the cases', cases.length, 24)
  put('lists/slash.json', cases)
}

// Every row of a table held to its wanted value at once, so a change to the web names all the rows it alters.
const expectRows = (what: string, rows: [name: string, actual: unknown, wanted: unknown][]) => {
  const bad = rows.filter(([, actual, wanted]) => JSON.stringify(actual) !== JSON.stringify(wanted))
  if (bad.length) throw new Error(`${what}:\n${bad.map(([name, actual, wanted]) => `  ${name}: expected ${JSON.stringify(wanted)}, got ${JSON.stringify(actual)}`).join('\n')}`)
}

// dates/reading.json: what a `@` query reads as (readDate) and whether typing on could still reach a reading (mayRead),
// anchored on the page's date. The anchor is Thu 2026-11-26 unless a case names another.
{
  type Want = [date: string, time: string | null, used: number] | null
  const rows: [name: string, query: string, reading: Want, mayRead: boolean, anchor?: string][] = [
    ['nothing', '', null, true],
    ['t', 't', null, true],
    ['today', 'today', ['2026-11-26', null, 5], true],
    ['tod', 'tod', ['2026-11-26', null, 3], true],
    ['toda', 'toda', null, true],
    ['today-upper-case', 'TODAY', ['2026-11-26', null, 5], true],
    ['tomorrow', 'tomorrow', ['2026-11-27', null, 8], true],
    ['tmr', 'tmr', ['2026-11-27', null, 3], true],
    ['tmrw-across-the-year', 'tmrw', ['2027-01-01', null, 4], true, '2026-12-31'],
    ['tomorrow-3pm', 'tomorrow 3pm', ['2026-11-27', '15:00', 12], true],
    ['tomorrow-comma-3-30pm', 'tomorrow, 3:30pm', ['2026-11-27', '15:30', 16], true],
    ['tomorrow-15-00', 'tomorrow 15:00', ['2026-11-27', '15:00', 14], true],
    ['tomorrow-and-a-space', 'tomorrow ', ['2026-11-27', null, 8], true],
    ['tomorrow-3', 'tomorrow 3', ['2026-11-27', null, 8], true],
    ['words-after-a-date', 'tomorrow and', ['2026-11-27', null, 8], false],
    ['a-leading-space', ' tomorrow', null, false],
    ['a-time-alone', '3pm', ['2026-11-26', '15:00', 3], true],
    ['half-past-nine', '9:30am', ['2026-11-26', '09:30', 6], true],
    ['noon', '12pm', ['2026-11-26', '12:00', 4], true],
    ['midnight', '12am', ['2026-11-26', '00:00', 4], true],
    ['p-dot-m-dot', '3 p.m.', ['2026-11-26', '15:00', 6], true],
    ['a-24-hour-time', '15:00', ['2026-11-26', '15:00', 5], true],
    ['no-thirteen-pm', '13pm', null, false],
    ['fri', 'fri', ['2026-11-27', null, 3], true],
    ['the-weekday-it-is', 'thu', ['2026-11-26', null, 3], true],
    ['thursday', 'thursday', ['2026-11-26', null, 8], true],
    ['monday', 'monday', ['2026-11-30', null, 6], true],
    ['sunny', 'sunny', null, false],
    ['mayor', 'mayor', null, false],
    ['jintian', '今天', ['2026-11-26', null, 2], true],
    ['mingtian', '明天', ['2026-11-27', null, 2], true],
    ['mingtian-3pm', '明天 3pm', ['2026-11-27', '15:00', 6], true],
    ['mingtian-then-3pm', '明天3pm', ['2026-11-27', null, 2], true],
    ['zhou-wu', '周五', ['2026-11-27', null, 2], true],
    ['zhou-ri', '周日', ['2026-11-29', null, 2], true],
    ['zhou-alone', '周', null, true],
    ['xia-zhou-yi', '下周一', null, false],
    ['december-25th-in-chinese', '12月25日', ['2026-12-25', null, 6], true],
    ['november-20th-in-chinese-is-next-year', '11月20号', ['2027-11-20', null, 6], true],
    ['twelve-yue', '12月', null, true],
    ['full-width-digits', '１２月２５日', null, false],
    ['iso', '2026-12-03', ['2026-12-03', null, 10], true],
    ['an-impossible-iso-day', '2026-02-30', null, true],
    ['m-slash-d', '12/25', ['2026-12-25', null, 5], true],
    ['m-slash-d-gone-by', '1/5', ['2027-01-05', null, 3], true],
    ['m-slash-d-slash-y', '11/20/2027', ['2027-11-20', null, 10], true],
    ['a-leap-day-ahead', '2/29', ['2028-02-29', null, 4], true],
    ['on-its-way-m-slash', '11/', null, true],
    ['nov-20', 'Nov 20', ['2027-11-20', null, 6], true],
    ['nov-2', 'nov 2', ['2027-11-02', null, 5], true],
    ['november-20th', 'november 20th', ['2027-11-20', null, 13], true],
    ['dec-25-2027', 'Dec 25, 2027', ['2027-12-25', null, 12], true],
    ['dec-alone', 'Dec', null, true],
    ['nov-and-a-space', 'nov ', null, true],
    ['20-nov', '20 Nov', ['2027-11-20', null, 6], true],
    ['nov-20-3pm', 'Nov 20 3pm', ['2027-11-20', '15:00', 10], true],
  ]
  const cases = rows.map(([name, query, , , anchor = TODAY]) => ({ name, anchor, query, reading: readDate(query, anchor), mayRead: mayRead(query, anchor) }))
  expectRows('dates/reading', cases.map((c, i) => {
    const [, , reading, may] = rows[i]!
    return [c.name, [c.reading && [c.reading.date, c.reading.time, c.reading.used], c.mayRead], [reading, may]]
  }))
  expect('dates/reading: the cases', cases.length, 56)
  put('dates/reading.json', cases)
}

// lists/at.json: the `@` list's rows (dateItems) for a query, or null when the list closes. Today and the page's date are
// Thu 2026-11-26 and nothing is being composed unless a case says otherwise.
{
  const fourDays = ['Thu, Nov 26 / Today', 'Fri, Nov 27 / Tomorrow', 'Sat, Nov 28 / in 2 days', 'Sun, Nov 29 / in 3 days']
  const rows: [name: string, query: string, want: string[] | null, at?: { today?: string; pageDate?: string | null; composing?: boolean }][] = [
    ['nothing-typed', '', fourDays],
    ['tomorrow', 'tomorrow', ['Fri, Nov 27 / All day']],
    ['tomorrow-3pm', 'tomorrow 3pm', ['Fri, Nov 27 / 3:00 PM']],
    ['a-time-alone', '9:30am', ['Thu, Nov 26 / 9:30 AM']],
    ['on-its-way', 'Nov', ['hint']],
    ['nothing-it-could-be', 'brian', null],
    ['composing', 'mingt', ['hint'], { composing: true }],
    ['composing-anything', 'brian', ['hint'], { composing: true }],
    ['mingtian', '明天', ['Fri, Nov 27 / All day']],
    ['zhou-wu-3pm', '周五 3pm', ['Fri, Nov 27 / 3:00 PM']],
    ['xia-zhou-yi', '下周一', null],
    ['next-year', 'jan 5', ['Tue, Jan 5, 2027 / All day']],
    ['a-past-page', '', ['Fri, Nov 20 / 6 days ago', 'Sat, Nov 21 / 5 days ago', 'Sun, Nov 22 / 4 days ago', 'Mon, Nov 23 / 3 days ago'], { pageDate: '2026-11-20' }],
    ['tomorrow-on-a-past-page', 'tomorrow', ['Sat, Nov 21 / All day'], { pageDate: '2026-11-20' }],
    ['a-page-with-no-date', '', fourDays, { pageDate: null }],
    ['across-the-year', '', ['Thu, Dec 31 / Today', 'Fri, Jan 1, 2027 / Tomorrow', 'Sat, Jan 2, 2027 / in 2 days', 'Sun, Jan 3, 2027 / in 3 days'], { today: '2026-12-31', pageDate: '2026-12-31' }],
    ['words-after-a-date', 'tomorrow and', null],
    ['half-typed-time', 'tomorrow 3', ['Fri, Nov 27 / All day']],
    ['an-impossible-date', '2026-02-30', ['hint']],
    ['a-leading-space', ' tomorrow', null],
  ]
  const shown = (item: DateItem) => item.kind === 'hint' ? 'hint' : `${item.title} / ${item.badge}`
  const cases = rows.map(([name, query, , at]) => {
    const today = at?.today ?? TODAY, pageDate = at && 'pageDate' in at ? at.pageDate! : today, composing = at?.composing ?? false
    return { name, query, today, pageDate, composing, items: dateItems(query, { today, pageDate, composing }) }
  })
  expectRows('lists/at', cases.map((c, i) => [c.name, c.items && c.items.map(shown), rows[i]![2]]))
  expect('lists/at: the cases', cases.length, 20)
  put('lists/at.json', cases)
}

// chips/made.json: `@query` made into a chip (withDateChip), the stored words after and the caret, as the web's editor
// saves them (measured in the web editor: docs/plan/native-phase-1f3b.md, Task 1's Decisions). The reading is the web's
// readDate of the case's query on the page's date, Thu 2026-11-26; the event id is `e1`.
{
  const pageDate = TODAY, eventId = 'e1'
  const linked = (t: string) => link('https://example.com', t)
  const made = chip(eventId, '2026-11-27')
  const rows: [name: string, content: unknown[], range: [number, number], query: string, after: unknown[], caret: number][] = [
    ['alone', [text('@tomorrow')], [0, 9], 'tomorrow', [made, text(' ')], 2],
    ['after-words', [text('Call mom @tomorrow')], [9, 18], 'tomorrow', [text('Call mom '), made, text(' ')], 11],
    ['before-a-space', [text('@fri then')], [0, 4], 'fri', [made, text(' then')], 1],
    ['before-a-chip', [text('@fri'), chip('e0', '2026-12-01')], [0, 4], 'fri', [made, text(' '), chip('e0', '2026-12-01')], 2],
    ['with-a-time', [text('@tomorrow 3pm')], [0, 13], 'tomorrow 3pm', [chip(eventId, '2026-11-27', '15:00'), text(' ')], 2],
    ['the-rest-stays', [text('@明天3pm')], [0, 6], '明天3pm', [made, text(' 3pm')], 5],
    ['a-rest-that-starts-with-a-space', [text('@tomorrow 3')], [0, 11], 'tomorrow 3', [made, text(' 3')], 3],
    ['in-bold-words', [styled('Call @fri', { bold: true })], [5, 9], 'fri', [styled('Call ', { bold: true }), made, text(' ')], 7],
    ['space-joins-plain-words-after', [styled('@fri', { bold: true }), text('x')], [0, 4], 'fri', [made, text(' x')], 2],
    ['space-before-styled-words', [text('@fri'), styled('next', { italic: true })], [0, 4], 'fri', [made, text(' '), styled('next', { italic: true })], 2],
    ['in-a-link', [linked('Call @fri more')], [5, 9], 'fri', [linked('Call '), made, linked(' more')], 6],
    ['in-a-to-do-s-words', [text('Pay @fri')], [4, 8], 'fri', [text('Pay '), made, text(' ')], 6],
  ]
  const cases = rows.map(([name, content, range, query]) => {
    const reading = readDate(query, pageDate)
    if (!reading) throw new Error(`chips/made: ${name}: ${JSON.stringify(query)} does not read`)
    const { content: after, caret } = withDateChip(content, range, reading, eventId)
    return { name, content, range, reading, eventId, pageDate, after, caret }
  })
  expectRows('chips/made', cases.map((c, i) => [c.name, [c.after, c.caret], [rows[i]![4], rows[i]![5]]]))
  expect('chips/made: the cases', cases.length, 12)
  put('chips/made.json', cases)
}

// rows/menus.json and rows/another-day.json
{
  const menu = (name: string, status: Task['status'], role: string, planned: string | null, pageDate: string | null) =>
    ({ name, status, role, planned, pageDate, today: TODAY, menu: rowMenu(aTask({ status }), role, planned, pageDate, TODAY) })
  const past = '2026-11-20', tomorrow = '2026-11-27', later = '2026-11-30', evenLater = '2026-12-02'
  const cases = [
    menu('a page that is not a day', 'open', 'plan', TODAY, null),
    menu('done', 'done', 'plan', TODAY, TODAY),
    menu('cancelled on a past day', 'cancelled', 'plan', null, past),
    menu('cancelled today', 'cancelled', 'plan', null, TODAY),
    menu('cancelled on a future day', 'cancelled', 'plan', null, later),
    menu('open plan row on a past day', 'open', 'plan', past, past),
    menu('open reference row on a past day', 'open', 'reference', TODAY, past),
    menu('reference row today, planned today', 'open', 'reference', TODAY, TODAY),
    menu('reference row today, not planned today', 'open', 'reference', later, TODAY),
    menu('reference row on a future day, planned today', 'open', 'reference', TODAY, later),
    menu('reference row on a future day, not planned today', 'open', 'reference', evenLater, later),
    menu('plan row today, planned today', 'open', 'plan', TODAY, TODAY),
    menu('plan row today, planned tomorrow (stale)', 'open', 'plan', tomorrow, TODAY),
    menu('plan row today, planned on a later day (stale)', 'open', 'plan', later, TODAY),
    menu("plan row on tomorrow's page, planned there", 'open', 'plan', tomorrow, tomorrow),
    menu("plan row on tomorrow's page, planned elsewhere", 'open', 'plan', later, tomorrow),
    menu("plan row on a later day's page, planned there", 'open', 'plan', later, later),
    menu("plan row on a later day's page, planned elsewhere", 'open', 'plan', evenLater, later),
  ]
  const named = (name: string) => cases.find(c => c.name === name)!
  const items = (name: string) => named(name).menu?.groups.flatMap(g => g.items.map(i => i.label))
  expect('rows/menus: a page that is not a day offers nothing', named('a page that is not a day').menu, null)
  expect('rows/menus: done offers nothing', named('done').menu, null)
  expect('rows/menus: cancelled offers Restore on a past day', items('cancelled on a past day'), ['Restore'])
  expect('rows/menus: a past day offers Bring to today', items('open plan row on a past day'), ['Bring to today'])
  expect('rows/menus: planned today needs no Plan for today', named('reference row today, planned today').menu!.primary, [])
  expect('rows/menus: a stale row says Remove from', items('plan row today, planned tomorrow (stale)')![0], 'Remove from Thu')
  expect('rows/menus: a row planned for tomorrow has no Tomorrow of its own, but keeps it under Another day', [named('plan row today, planned tomorrow (stale)').menu!.groups[0]!.items.length, items('plan row today, planned tomorrow (stale)')![1]], [1, 'Tomorrow · Fri 11/27'])
  expect('rows/menus: a later day says Not on', items("plan row on tomorrow's page, planned there")!.includes('Not on Fri'), true)
  expect('rows/menus: today says Not today and Tomorrow', [items('plan row today, planned today')![0], items('plan row today, planned today')![1]], ['Tomorrow · Fri, Nov 27', 'Not today'])
  put('rows/menus.json', cases)

  // Sunday 2026-11-22 to Saturday 2026-11-28.
  const another = Array.from({ length: 7 }, (_, i) => addDays('2026-11-22', i)).map(today => ({ today, options: anotherDayOptions(today) }))
  expect('rows/another-day: Sunday holds Tomorrow alone', another[0]!.options.map(o => o.label), ['Tomorrow'])
  expect('rows/another-day: Monday holds all three', another[1]!.options.map(o => o.label), ['Tomorrow', 'This weekend', 'Next week'])
  expect('rows/another-day: Friday has no This weekend', another[5]!.options.map(o => o.label), ['Tomorrow', 'Next week'])
  put('rows/another-day.json', another)
}

// ---- worlds the row's cases are built in
type World = ReturnType<typeof harness>
const stamped = (n: number) => `2026-11-26T09:${String(n).padStart(2, '0')}:00.000Z`
const plan = (id: string, title: string, date = TODAY): EditorNode => todo(id, title, 'plan', date)
/** A reference row of a to-do that already exists, as a day page holds one: no plan day of its own. */
const reference = (id: string, taskId: string, title: string): EditorNode => ({ id, type: 'task', props: { taskId, role: 'reference', planDate: '' }, content: [text(title)], children: [] })
const rowsWorld = () => { const h = harness(); h.day(TODAY); return h }
const saveRows = (h: World, date: string, ...rows: EditorNode[]) => h.save(dayId(date), d => [...d, ...rows], { today: date, at: stamped(1) })
const taskOf = (id: string) => `editor-task:${id}`
/** Rewrites a page's document directly, for what no command makes: a row left on a template, a draft or a page gone. */
const setDocument = (h: World, pageId: string, edit: (nodes: EditorNode[]) => EditorNode[]) => {
  h.ws = { ...h.ws, pages: h.ws.pages.map(p => (p.id === pageId ? { ...p, document: JSON.stringify(edit(structuredClone(pageNodes(p)))) } : p)) }
}
const rowOf = (ws: Workspace, taskId: string, pageId: string) => {
  const page = ws.pages.find(p => p.id === pageId)!
  const node = flatNodes(pageNodes(page)).find(n => rowTaskId(n) === taskId)
  if (!node) throw new Error(`no row of ${taskId} on ${pageId}`)
  return node
}
/** A to-do carried to each next day by that day's draft (as tests/carried.test.ts does it): its id. */
const carriedWorld = (start: string, days: number) => {
  const h = harness()
  h.day(start)
  h.run({ type: 'add-task', pageId: dayId(start), title: 'A carried to-do', plannedOn: start })
  const id = h.ws.tasks[0]!.id
  for (let n = 1; n <= days; n++) carryIn(h, addDays(start, n), id)
  return { h, id }
}
const carryIn = (h: World, date: string, taskId: string) => {
  h.day(date)
  const anchor = pageNodes(h.page(dayId(date)))[0]!.id
  h.run({ type: 'set-draft', pageId: dayId(date), status: 'ready', moreOpen: [], allowedTaskIds: [taskId], items: [{ id: 'i0', anchor, place: 'after', taskId, source: 'model', state: 'open' }] } as never)
  h.run({ type: 'apply-draft', pageId: dayId(date), itemIds: ['i0'], today: date } as never)
}

// rows/marks.json: one row of a day page and what it draws.
{
  const cases: unknown[] = []
  const marksCase = (name: string, h: World, pageId: string, blockId: string, wanted: Partial<RowMarks>) => {
    const ws = forBrowser(h.ws)
    const node = flatNodes(pageNodes(ws.pages.find(p => p.id === pageId)!)).find(n => n.id === blockId)
    if (!node) throw new Error(`rows/marks ${name}: no block ${blockId} on ${pageId}`)
    const taskId = String(node.props?.taskId), role = rowRole(node), planDate = String(node.props?.planDate ?? '')
    const planned = Object.fromEntries(ws.tasks.map(t => [t.id, plannedOn(ws, t.id)]))
    const marks = rowMarks(ws, ws.tasks.find(t => t.id === taskId), { role, planDate, today: TODAY, planned: plannedOn(ws, taskId) })
    for (const [key, value] of Object.entries(wanted)) expect(`rows/marks ${name}: ${key}`, marks[key as keyof RowMarks], value)
    cases.push({ name, workspace: ws, pageId, blockId, today: TODAY, planned, marks })
  }
  const todayPage = dayId(TODAY)

  // Each shape of the date tag, on rows of today's page.
  {
    const shapes: [string, string | null, string | null, string | null][] = [
      ['due today', '2026-11-26', null, 'Due today'], ['due tomorrow', '2026-11-27', null, 'Due tomorrow'], ['due Sunday', '2026-11-29', null, 'Due Sun'],
      ['due six days ahead', '2026-12-02', null, 'Due Wed 12/2'], ['start tomorrow', null, '2026-11-27', 'Start tomorrow'], ['start passed', null, '2026-11-20', null],
      ['start and due the same far day', '2026-12-05', '2026-12-05', 'Start Sat 12/5 · Due Sat 12/5'], ['start and due tomorrow', '2026-11-27', '2026-11-27', 'Due tomorrow · Start tomorrow'],
      ['start Monday, due far Sunday', '2026-12-06', '2026-11-30', 'Start Mon · Due Sun 12/6'], ['start today, due Sunday', '2026-11-29', '2026-11-26', 'Start today · Due Sun'],
    ]
    const h = rowsWorld()
    saveRows(h, TODAY, ...shapes.map(([name], i) => plan(`d${i}`, name)))
    shapes.forEach(([, deadlineOn, attentionOn], i) => h.run({ type: 'set-task-dates', taskId: taskOf(`d${i}`), deadlineOn, attentionOn }))
    shapes.forEach(([name, , , words], i) => marksCase(`date tag: ${name}`, h, todayPage, `d${i}`, { dateTag: words ? { text: words, warn: false } : null }))
  }
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('p1', 'Pay the invoice'))
    h.run({ type: 'set-task-dates', taskId: taskOf('p1'), deadlineOn: '2026-11-23' })
    marksCase('a passed Due date', h, todayPage, 'p1', { dateTag: { text: 'Was due Mon', warn: true } })
  }

  // Carried: Since from seven days, nothing at six.
  for (const [name, start, since] of [['carried seven days', '2026-11-19', 'Since Nov 19'], ['carried six days', '2026-11-20', null]] as const) {
    const { h, id } = carriedWorld(start, daysBetween(start, TODAY))
    marksCase(name, h, todayPage, rowOf(forBrowser(h.ws), id, todayPage).id, { since })
  }

  // A repeat's current to-do, and the done one.
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('w1', 'Water the plants'))
    h.run({ type: 'set-todo-repeat', taskId: taskOf('w1'), repeat: { every: 'week', interval: 1, from: 'schedule' }, today: TODAY, at: stamped(2) })
    marksCase("a repeat's current to-do", h, todayPage, 'w1', { repeat: 'Repeats every week' })
    h.run({ type: 'task-status', taskId: taskOf('w1'), status: 'done', today: TODAY })
    marksCase('a repeating to-do that is done', h, todayPage, 'w1', { repeat: null, dateTag: null })
  }

  // Blocked by one and by two.
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('a', 'Write the report'), plan('b', 'Get the numbers'), plan('c', 'Book the room'))
    h.run({ type: 'link-tasks', taskId: taskOf('a'), add: [taskOf('b')], remove: [], at: stamped(2) })
    marksCase('blocked by one', h, todayPage, 'a', { blockedBy: 'Blocked by Get the numbers' })
    h.run({ type: 'link-tasks', taskId: taskOf('a'), add: [taskOf('c')], remove: [], at: stamped(3) })
    marksCase('blocked by two', h, todayPage, 'a', { blockedBy: 'Blocked by 2' })
  }

  // Cancelled, done, reference rows.
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('x1', 'Cancelled one'), plan('x2', 'Done one'), plan('x3', 'Open one'), plan('x4', 'Another done one'), plan('x5', 'Another cancelled one'), plan('x6', 'Due one'))
    h.run({ type: 'set-task-dates', taskId: taskOf('x6'), deadlineOn: '2026-11-23' })
    h.run({ type: 'task-status', taskId: taskOf('x1'), status: 'cancelled', today: TODAY })
    h.run({ type: 'task-status', taskId: taskOf('x2'), status: 'done', today: TODAY })
    h.run({ type: 'task-status', taskId: taskOf('x4'), status: 'done', today: TODAY })
    h.run({ type: 'task-status', taskId: taskOf('x5'), status: 'cancelled', today: TODAY })
    h.run({ type: 'plan-task', taskId: taskOf('x3'), date: '2026-11-27', from: TODAY, today: TODAY })
    h.run({ type: 'plan-task', taskId: taskOf('x6'), date: '2026-11-27', from: TODAY, today: TODAY })
    saveRows(h, TODAY, reference('f3', taskOf('x3'), 'Open one'), reference('f4', taskOf('x4'), 'Another done one'), reference('f5', taskOf('x5'), 'Another cancelled one'), reference('f6', taskOf('x6'), 'Due one'))
    marksCase('a cancelled plan row', h, todayPage, 'x1', { cancelled: 'Cancelled', reference: null, planForToday: null })
    marksCase('a done plan row', h, todayPage, 'x2', { cancelled: null, reference: null, dateTag: null, since: null, repeat: null, movedTo: null })
    marksCase('an open reference row', h, todayPage, 'f3', { reference: 'Reference', planForToday: 'active' })
    marksCase('a done reference row', h, todayPage, 'f4', { reference: 'Reference', planForToday: 'hidden', cancelled: null })
    marksCase('a cancelled reference row', h, todayPage, 'f5', { reference: 'Reference', planForToday: 'hidden', cancelled: 'Cancelled' })
    marksCase('a reference row worded against today', h, todayPage, 'f6', { dateTag: { text: 'Was due Mon', warn: true } })
  }
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('y1', 'Planned for today and referenced'))
    h.day('2026-11-30')
    saveRows(h, '2026-11-30', reference('g1', taskOf('y1'), 'Planned for today and referenced'))
    marksCase('a reference row planned today', h, dayId('2026-11-30'), 'g1', { reference: 'Reference', planForToday: 'active' })
  }

  // A history row: the plan moved on to a later day and the row stays as the record.
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('m1', 'Moved on'))
    h.run({ type: 'plan-task', taskId: taskOf('m1'), date: '2026-11-27', today: TODAY })
    marksCase('a history row', h, todayPage, 'm1', { movedTo: 'Moved to Fri 11/27' })
  }
  // A row whose to-do the workspace does not hold.
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('k1', 'Anchor'))
    setDocument(h, todayPage, d => [...d, plan('k2', 'A to-do that is gone')].map(n => (n.id === 'k2' ? { ...n, props: { ...n.props, taskId: 'editor-task:gone' } } : n)))
    marksCase("a row whose to-do the workspace doesn't hold", h, todayPage, 'k2', { cancelled: null, reference: null, movedTo: null, dateTag: null, since: null, repeat: null, blockedBy: null, planForToday: null })
  }
  put('rows/marks.json', cases)
}

// rows/third-group.json: the third group of a day row's menu (`Blocked by…`, `Repeat…`).
{
  const cases: unknown[] = []
  const todayPage = dayId(TODAY)
  const weekly = { every: 'week', interval: 1, from: 'schedule' } as const
  const groupCase = (name: string, h: World, blockId: string, want: string[] | null, pageDate = TODAY) => {
    const ws = forBrowser(h.ws)
    const node = flatNodes(pageNodes(ws.pages.find(p => p.id === dayId(pageDate))!)).find(n => n.id === blockId)
    if (!node) throw new Error(`rows/third-group ${name}: no block ${blockId} on ${dayId(pageDate)}`)
    const taskId = String(node.props?.taskId)
    const task = ws.tasks.find(t => t.id === taskId)!
    const group = rowThirdGroup(ws, task)
    expect(`rows/third-group: ${name}`, group ? group.items.map(i => i.label) : null, want)
    const menu = rowMenu(task, rowRole(node), plannedOn(ws, taskId), pageDate, TODAY) !== null
    cases.push({ name, workspace: ws, pageId: dayId(pageDate), blockId, taskId, today: TODAY, menu, group })
  }
  const world = (title = 'Water the plants') => { const h = rowsWorld(); saveRows(h, TODAY, plan('w', title)); return h }
  const blank = (h: World) => h.save(todayPage, d => d.map(n => (n.id === 'w' ? { ...n, content: [text('  ')] } : n)), { today: TODAY, at: stamped(4) })
  const repeat = (h: World) => h.run({ type: 'set-todo-repeat', taskId: taskOf('w'), repeat: weekly, today: TODAY, at: stamped(2) })

  groupCase('open', world(), 'w', ['Blocked by…', 'Repeat…'])
  { const h = world(); repeat(h); groupCase('repeats', h, 'w', ['Blocked by…', 'Repeat · Every week…']) }
  { const h = world(); blank(h); groupCase('no-words', h, 'w', ['Blocked by…']) }
  { const h = world(); repeat(h); blank(h); groupCase('no-words-repeats', h, 'w', ['Blocked by…', 'Repeat · Every week…']) }
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('w', 'Water the plants'), plan('p', 'Buy paint'), plan('b', 'Buy brushes'))
    h.run({ type: 'link-tasks', taskId: taskOf('w'), add: [taskOf('p'), taskOf('b')], remove: [], at: stamped(3) })
    h.run({ type: 'task-status', taskId: taskOf('b'), status: 'done', today: TODAY })
    groupCase('two-linked-one-done', h, 'w', ['Blocked by 2…', 'Repeat…'])
  }
  { const h = world(); h.run({ type: 'task-status', taskId: taskOf('w'), status: 'done', today: TODAY }); groupCase('done', h, 'w', null) }
  { const h = world(); h.run({ type: 'task-status', taskId: taskOf('w'), status: 'cancelled', today: TODAY }); groupCase('cancelled', h, 'w', null) }
  // Set aside takes the plan row off the page; the row is put back, a plan row of a to-do that is still set aside.
  { const h = world(); h.run({ type: 'not-today', taskId: taskOf('w'), date: TODAY }); saveRows(h, TODAY, plan('w', 'Water the plants')); groupCase('set-aside', h, 'w', ['Blocked by…', 'Repeat…']) }
  {
    const past = '2026-11-24'
    const h = rowsWorld()
    h.day(past)
    saveRows(h, past, plan('w', 'Water the plants', past))
    groupCase('past-day-open', h, 'w', ['Blocked by…', 'Repeat…'], past)
  }
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('w', 'Water the plants'), plan('p', 'Buy paint'))
    repeat(h)
    h.run({ type: 'link-tasks', taskId: taskOf('w'), add: [taskOf('p')], remove: [], at: stamped(3) })
    groupCase('one-blocker-repeats', h, 'w', ['Blocked by 1…', 'Repeat · Every week…'])
  }
  // Words that trim to nothing are no words: a tab and spaces, and a no-break space alone (the web's `trim`).
  const retitled = (words: string) => {
    const h = world()
    h.save(todayPage, d => d.map(n => (n.id === 'w' ? { ...n, content: [text(words)] } : n)), { today: TODAY, at: stamped(4) })
    expect(`rows/third-group: retitled as ${JSON.stringify(words)}`, h.ws.tasks.find(t => t.id === taskOf('w'))?.title, words)
    return h
  }
  groupCase('only-whitespace', retitled('\t  '), 'w', ['Blocked by…'])
  groupCase('only-a-no-break-space', retitled(' '), 'w', ['Blocked by…'])
  {
    // A link to a to-do since deleted (its row taken off the page) is not counted.
    const h = rowsWorld()
    saveRows(h, TODAY, plan('w', 'Water the plants'), plan('p', 'Buy paint'), plan('b', 'Buy brushes'))
    h.run({ type: 'link-tasks', taskId: taskOf('w'), add: [taskOf('p'), taskOf('b')], remove: [], at: stamped(3) })
    h.save(todayPage, d => d.filter(n => n.id !== 'b'), { today: TODAY, at: stamped(6) })
    expect('rows/third-group: Buy brushes deleted', [h.ws.tasks.some(t => t.id === taskOf('b')), h.ws.deletedTasks.some(t => t.id === taskOf('b'))], [false, true])
    groupCase('two-linked-one-deleted', h, 'w', ['Blocked by 1…', 'Repeat…'])
  }
  expect('rows/third-group: the cases', cases.length, 13)
  put('rows/third-group.json', cases)
}

// carried/cases.json: every scenario of tests/carried.test.ts.
{
  const start = '2026-11-03', day = (n: number) => addDays(start, n)
  const cases: unknown[] = []
  const carriedCase = (name: string, h: World, taskId: string, today: string, wanted: string | null) => {
    const ws = forBrowser(h.ws)
    const since = carriedSince(ws, ws.tasks.find(t => t.id === taskId)!, today)
    expect(`carried ${name}`, since, wanted)
    cases.push({ name, workspace: ws, taskId, today, since, label: since ? `Since ${sinceLabel(since, today)}` : null })
  }
  { const { h, id } = carriedWorld(start, 7); carriedCase('carried by the draft for 7 days reads since the day it was typed', h, id, day(7), start) }
  { const { h, id } = carriedWorld(start, 6); carriedCase('carried by the draft for 6 days reads nothing', h, id, day(6), null) }
  {
    const { h, id } = carriedWorld(start, 7)
    h.run({ type: 'plan-task', taskId: id, date: day(8), from: day(7), today: day(7) })
    for (let n = 9; n <= 14; n++) carryIn(h, day(n), id)
    carriedCase('a move starts the clock again: six days after it, nothing', h, id, day(14), null)
    carryIn(h, day(15), id)
    carriedCase('a move starts the clock again: seven days after it, since the day it moved to', h, id, day(15), day(8))
  }
  { const { h, id } = carriedWorld(start, 8); h.run({ type: 'task-status', taskId: id, status: 'done', today: day(8) }); carriedCase('a done to-do reads nothing', h, id, day(8), null) }
  { const { h, id } = carriedWorld(start, 8); h.run({ type: 'not-today', taskId: id, date: day(8) }); carriedCase('a paused to-do reads nothing', h, id, day(8), null) }
  { const { h, id } = carriedWorld(start, 8); h.run({ type: 'plan-task', taskId: id, date: day(12), from: day(8), today: day(8) }); carriedCase('a to-do planned for a later day reads nothing', h, id, day(8), null) }
  { const { h, id } = carriedWorld(start, 8); carriedCase("another day than the to-do's plan reads nothing", h, id, day(9), null) }
  {
    const { h, id } = carriedWorld(start, 3)
    h.run({ type: 'not-today', taskId: id, date: day(3) })
    h.run({ type: 'plan-task', taskId: id, date: day(5), today: day(5) })
    for (let n = 6; n <= 12; n++) carryIn(h, day(n), id)
    carriedCase('resumed after Not today counts from the day it was planned again', h, id, day(12), day(5))
  }
  put('carried/cases.json', cases)
}

// repeats/words.json
{
  const rules: TodoRepeatRule[] = [
    { every: 'day', interval: 1, from: 'schedule' }, { every: 'day', interval: 3, from: 'schedule' }, { every: 'week', interval: 1, from: 'schedule' },
    { every: 'week', interval: 2, weekdays: [1, 4], from: 'schedule' }, { every: 'month', interval: 1, from: 'schedule' }, { every: 'year', interval: 1, from: 'schedule' },
    { every: 'day', interval: 5, from: 'done' }, { every: 'week', interval: 1, from: 'schedule', until: '2026-12-31' },
  ]
  const cases = rules.map(rule => ({ rule, words: repeatWords(rule), markName: repeatMarkName(rule), menuLabel: repeatMenuLabel(rule) }))
  expect('repeats/words', cases.map(c => c.words), ['every day', 'every 3 days', 'every week', 'every 2 weeks on Mon, Thu', 'every month', 'every year', "every 5 days, from when it's done", 'every week'])
  expect('repeats/words: the mark names the rule', cases[2]!.markName, 'Repeats every week')
  expect('repeats/words: the menu item names the rule', cases[6]!.menuLabel, "Repeat · Every 5 days, from when it's done…")
  put('repeats/words.json', cases)
}

// blockers/cases.json: `blocked` maps each blocked to-do to its blockers in link order; `words` to what is drawn.
{
  const cases: unknown[] = []
  const blockersCase = (name: string, h: World, wanted: Record<string, string[]>) => {
    const ws = forBrowser(h.ws)
    const found = blockedIn(ws)
    const blocked = Object.fromEntries([...found].map(([id, b]) => [id, b.by.map(t => t.id)]))
    const words = Object.fromEntries([...found].map(([id, b]) => [id, blockedByWords(b)]))
    expect(`blockers ${name}`, blocked, wanted)
    cases.push({ name, workspace: ws, blocked, words })
  }
  const a = taskOf('a'), b = taskOf('b'), c = taskOf('c')
  const linked = () => {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('a', 'Write the report'), plan('b', 'Get the numbers'), plan('c', 'Book the room'))
    h.run({ type: 'link-tasks', taskId: a, add: [b], remove: [], at: stamped(2) })
    return h
  }
  blockersCase('one in force', linked(), { [a]: [b] })
  { const h = linked(); h.run({ type: 'task-status', taskId: b, status: 'done', today: TODAY }); blockersCase('the blocker done', h, {}) }
  { const h = linked(); h.run({ type: 'task-status', taskId: b, status: 'cancelled', today: TODAY }); blockersCase('the blocker cancelled', h, {}) }
  {
    // Paused still holds. Not today takes the row off the day, so the blocker keeps a line on another page to stay live.
    const h = linked()
    h.day('2026-11-30')
    saveRows(h, '2026-11-30', reference('r', b, 'Get the numbers'))
    h.run({ type: 'not-today', taskId: b, date: TODAY })
    if (!h.ws.tasks.find(t => t.id === b)!.paused) throw new Error('blockers: the blocker must be paused')
    blockersCase('the blocker paused still holds', h, { [a]: [b] })
  }
  { const h = linked(); h.run({ type: 'task-status', taskId: a, status: 'done', today: TODAY }); blockersCase('the blocked to-do done', h, {}) }
  {
    const h = rowsWorld()
    h.run({ type: 'create-document', title: 'Notes', body: '', pageId: 'doc-n' }, 'make-notes')
    saveRows(h, TODAY, plan('a', 'Write the report'))
    h.save('doc-n', d => [...d, todo('b', 'Get the numbers', 'plan', '')], { today: TODAY, at: stamped(1) })
    h.run({ type: 'link-tasks', taskId: a, add: [b], remove: [], at: stamped(2) })
    h.run({ type: 'delete-page', pageId: 'doc-n', at: stamped(3) })
    blockersCase("an end whose only row is in Trash", h, {})
  }
  {
    const h = linked()
    h.run({ type: 'create-template', title: 'A template', pageId: 'tpl-1' }, 'make-template')
    const row = rowOf(h.ws, b, dayId(TODAY))
    setDocument(h, dayId(TODAY), d => d.filter(n => n.id !== row.id))
    setDocument(h, 'tpl-1', d => [...d, row])
    blockersCase('an end whose only row is on a template', h, {})
  }
  {
    const h = linked()
    const anchor = pageNodes(h.page(dayId(TODAY)))[0]!.id
    h.run({ type: 'set-draft', pageId: dayId(TODAY), status: 'ready', moreOpen: [], allowedTaskIds: [c], items: [{ id: 'i0', anchor, place: 'after', taskId: c, source: 'model', state: 'open' }] } as never)
    const row = rowOf(h.ws, b, dayId(TODAY))
    const draft = h.ws.pages.find(p => p.type === 'draft')
    if (!draft) throw new Error('blockers: the day must have a draft page')
    setDocument(h, dayId(TODAY), d => d.filter(n => n.id !== row.id))
    setDocument(h, draft.id, d => [...d, row])
    blockersCase("an end whose only row is on a day's draft", h, {})
  }
  {
    const h = linked()
    h.run({ type: 'link-tasks', taskId: a, add: [c], remove: [], at: stamped(3) })
    blockersCase('two blockers', h, { [a]: [b, c] })
    expect('blockers: two blockers read as a count', (cases.at(-1) as { words: Record<string, string> }).words[a], 'Blocked by 2')
  }
  expect('blockers: one blocker reads as its title', (cases[0] as { words: Record<string, string> }).words[a], 'Blocked by Get the numbers')
  put('blockers/cases.json', cases)
}

// notices/cases.json
{
  const cases: unknown[] = []
  const noticeCase = (name: string, intent: RowIntent, task: Task, day: string, today: string, receipt: { message: string; nextTodos?: { taskId: string; on: string }[] }, plannedAfter: string | null, wanted: string) => {
    const text = rowNoticeText(intent, { task, day, today, receipt, plannedAfter })
    expect(`notices ${name}`, text, wanted)
    cases.push({ name, intent, task, day, today, receipt, plannedAfter, text })
  }
  const plain = aTask(), due = aTask({ deadlineOn: '2026-11-27' })
  const made = (on: string) => ({ taskId: 'next', on })
  noticeCase('a move to tomorrow', { kind: 'move', date: '2026-11-27' }, plain, TODAY, TODAY, { message: 'Task moved' }, '2026-11-27', 'Moved to Fri, Nov 27')
  noticeCase('a move to a day next year', { kind: 'move', date: '2027-01-04' }, plain, TODAY, TODAY, { message: 'Task moved' }, '2027-01-04', 'Moved to Mon, Jan 4')
  noticeCase('a move to today by Pick date', { kind: 'move', date: TODAY }, plain, '2026-11-27', TODAY, { message: 'Task moved' }, TODAY, 'Moved to Thu, Nov 26')
  noticeCase('bring to today', { kind: 'bring-today' }, plain, '2026-11-20', TODAY, { message: 'Task moved' }, TODAY, 'On today')
  noticeCase("not today on today's page", { kind: 'not-today' }, plain, TODAY, TODAY, { message: 'Task set aside' }, null, 'Not today — won’t carry over')
  noticeCase("not today on today's page with a Due date", { kind: 'not-today' }, due, TODAY, TODAY, { message: 'Task set aside' }, null, 'Not today — won’t carry over · due Fri still tracked')
  noticeCase('not today on another day', { kind: 'not-today' }, plain, '2026-11-27', TODAY, { message: 'Task set aside' }, null, 'Not on Fri 11/27')
  noticeCase('not today on another day with a Due date', { kind: 'not-today' }, due, '2026-11-27', TODAY, { message: 'Task set aside' }, null, 'Not on Fri 11/27 · due Fri still tracked')
  noticeCase('a stale row', { kind: 'not-today' }, plain, '2026-11-27', TODAY, { message: 'Removed from the day' }, '2026-11-30', 'Removed from Fri · still planned for Mon')
  noticeCase('cancel with one next to-do this year', { kind: 'cancel' }, plain, TODAY, TODAY, { message: 'Task cancelled', nextTodos: [made('2026-12-07')] }, TODAY, 'Cancelled · Next Mon, Dec 7')
  noticeCase('cancel with one next to-do next year', { kind: 'cancel' }, plain, TODAY, TODAY, { message: 'Task cancelled', nextTodos: [made('2027-11-24')] }, TODAY, 'Cancelled · Next Wed, Nov 24, 2027')
  noticeCase('cancel with no next to-do', { kind: 'cancel' }, plain, TODAY, TODAY, { message: 'Task cancelled' }, TODAY, 'Cancelled')
  noticeCase('cancel with two next to-dos', { kind: 'cancel' }, plain, TODAY, TODAY, { message: 'Task cancelled', nextTodos: [made('2026-12-07'), made('2026-12-14')] }, TODAY, 'Cancelled')
  noticeCase('restore', { kind: 'restore' }, plain, TODAY, TODAY, { message: 'Task reopened' }, TODAY, 'Restored')
  put('notices/cases.json', cases)
  // The row's fixed words, which no case above reaches (a refused action, Undo's own notices).
  for (const [key, words] of Object.entries(rowNotices)) if (!words.trim()) throw new Error(`notices/fixed: ${key} is empty`)
  put('notices/fixed.json', rowNotices)
}

// actions/<name>.json: a row's command as the server takes or refuses it.
// `{ before, intent, taskId, day, today, action, receipt, after, plannedAfter, notice }`: `action` is rowAction's, applied as is;
// `after` is as the browser gets it, so it holds the Undo marker `{ operationId: "cmd-<name>", revision }`.
{
  const undoRefusal = 'Cannot undo after later changes; current values kept'
  const actionWorld = () => { const h = rowsWorld(); saveRows(h, TODAY, plan('r1', 'Write the report'), plan('r2', 'Call the dentist')); return h }
  const id1 = taskOf('r1')
  const takenAction = (name: string, h: World, intent: RowIntent | null, taskId: string, day: string | null, action: Action, noticeOf: (receipt: Parameters<typeof rowNoticeText>[1]['receipt'], plannedAfter: string | null, task: Task) => string) => {
    const before = forBrowser(h.ws)
    const task = before.tasks.find(t => t.id === taskId)!
    const result = applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action })
    h.ws = result.workspace
    const after = forBrowser(result.workspace)
    // An Undo takes the slot's copy back and leaves nothing to undo; every other answer leaves its own.
    if (action.type === 'undo' ? after.undo !== undefined : after.undo?.operationId !== `cmd-${name}`) throw new Error(`actions ${name}: the Undo marker is not what the command leaves`)
    const plannedAfter = plannedOn(after, taskId)
    put(`actions/${name}.json`, { before, intent, taskId, day, today: TODAY, action, receipt: result.receipt, after, plannedAfter, notice: noticeOf(result.receipt, plannedAfter, task) })
    return { before, after, receipt: result.receipt, task: after.tasks.find(t => t.id === taskId)! }
  }
  const rowTaken = (name: string, h: World, intent: RowIntent, taskId: string, day: string) =>
    takenAction(name, h, intent, taskId, day, rowAction(intent, taskId, day, TODAY), (receipt, plannedAfter, task) => rowNoticeText(intent, { task, day, today: TODAY, receipt, plannedAfter }))
  const notice = (name: string) => (JSON.parse(files.get(`actions/${name}.json`)!) as { notice: string }).notice
  const refusedAction = (name: string, h: World, action: Action, message: string) => {
    const before = forBrowser(h.ws)
    try { applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action }) } catch (e) {
      if (!(e instanceof DomainError) || e.message !== message) throw new Error(`actions ${name}: expected the refusal "${message}", got ${e instanceof Error ? e.message : e}`)
      put(`actions/${name}.json`, { before, operationId: `cmd-${name}`, today: TODAY, action, refused: message, notice: rowNotices.cantUndo })
      return
    }
    throw new Error(`actions ${name}: the command was not refused`)
  }
  const rowsOn = (ws: Workspace, date: string) => flatNodes(pageNodes(ws.pages.find(p => p.id === dayId(date))!)).map(n => rowTaskId(n)).filter(Boolean)

  { // move-to-a-day-with-a-page
    const h = actionWorld(); h.day('2026-11-27')
    const r = rowTaken('move-to-a-day-with-a-page', h, { kind: 'move', date: '2026-11-27' }, id1, TODAY)
    expect('actions move-to-a-day-with-a-page', [plannedOn(r.after, id1), notice('move-to-a-day-with-a-page')], ['2026-11-27', 'Moved to Fri, Nov 27'])
  }
  { // move-to-a-day-without-a-page
    const h = actionWorld()
    if (h.ws.pages.some(p => p.id === dayId('2026-12-02'))) throw new Error('actions move-to-a-day-without-a-page: the day must have no page')
    const r = rowTaken('move-to-a-day-without-a-page', h, { kind: 'move', date: '2026-12-02' }, id1, TODAY)
    if (!r.after.pages.some(p => p.id === dayId('2026-12-02'))) throw new Error('actions move-to-a-day-without-a-page: the new day page must be in `after`')
    expect('actions move-to-a-day-without-a-page', [plannedOn(r.after, id1), notice('move-to-a-day-without-a-page')], ['2026-12-02', 'Moved to Wed, Dec 2'])
  }
  { // bring-to-today-from-a-past-day
    const h = rowsWorld(); h.day('2026-11-20')
    saveRows(h, '2026-11-20', plan('r1', 'Write the report', '2026-11-20'))
    const r = rowTaken('bring-to-today-from-a-past-day', h, { kind: 'bring-today' }, id1, '2026-11-20')
    expect('actions bring-to-today-from-a-past-day', [plannedOn(r.after, id1), rowsOn(r.after, '2026-11-20').includes(id1), notice('bring-to-today-from-a-past-day')], [TODAY, true, 'On today'])
  }
  { // plan-for-today-from-a-reference-row: the button's command is bring-to-today's, and its notice is the button's own words.
    const h = rowsWorld(); h.day('2026-11-30')
    saveRows(h, '2026-11-30', plan('r1', 'Write the report', '2026-11-30'))
    saveRows(h, TODAY, reference('f1', id1, 'Write the report'))
    const action = { type: 'plan-task', taskId: id1, date: TODAY, today: TODAY } as const
    const intent: RowIntent = { kind: 'bring-today' }
    expect('actions plan-for-today-from-a-reference-row: the button sends bring-today\'s command', rowAction(intent, id1, TODAY, TODAY), action)
    const r = takenAction('plan-for-today-from-a-reference-row', h, intent, id1, TODAY, action, () => rowNotices.plannedForToday)
    expect('actions plan-for-today-from-a-reference-row', [plannedOn(r.after, id1), notice('plan-for-today-from-a-reference-row')], [TODAY, 'Planned for today'])
  }
  { // not-today-sets-aside
    const h = actionWorld()
    const r = rowTaken('not-today-sets-aside', h, { kind: 'not-today' }, id1, TODAY)
    expect('actions not-today-sets-aside', [r.task.paused, rowsOn(r.after, TODAY).includes(id1), notice('not-today-sets-aside')], [true, false, 'Not today — won’t carry over'])
  }
  { // not-today-on-a-later-day
    const h = rowsWorld(); h.day('2026-11-27')
    saveRows(h, '2026-11-27', plan('r1', 'Write the report', '2026-11-27'))
    const r = rowTaken('not-today-on-a-later-day', h, { kind: 'not-today' }, id1, '2026-11-27')
    expect('actions not-today-on-a-later-day', [r.task.paused, notice('not-today-on-a-later-day')], [true, 'Not on Fri 11/27'])
  }
  { // not-today-on-a-stale-row
    const h = actionWorld()
    h.run({ type: 'plan-task', taskId: id1, date: '2026-11-30', today: TODAY })
    const r = rowTaken('not-today-on-a-stale-row', h, { kind: 'not-today' }, id1, TODAY)
    expect('actions not-today-on-a-stale-row', [r.receipt.message, r.task.paused, plannedOn(r.after, id1), notice('not-today-on-a-stale-row')], ['Removed from the day', false, '2026-11-30', 'Removed from Thu · still planned for Mon'])
  }
  { // cancel-a-repeating-to-do
    const h = actionWorld()
    h.run({ type: 'set-todo-repeat', taskId: id1, repeat: { every: 'day', interval: 1, from: 'schedule' }, today: TODAY, at: stamped(2) })
    const r = rowTaken('cancel-a-repeating-to-do', h, { kind: 'cancel' }, id1, TODAY)
    expect('actions cancel-a-repeating-to-do', [r.task.status, r.receipt.nextTodos?.length, notice('cancel-a-repeating-to-do')], ['cancelled', 1, 'Cancelled · Next Fri, Nov 27'])
  }
  { // restore
    const h = actionWorld()
    h.run({ type: 'task-status', taskId: id1, status: 'cancelled', today: TODAY })
    const r = rowTaken('restore', h, { kind: 'restore' }, id1, TODAY)
    expect('actions restore', [r.task.status, notice('restore')], ['open', 'Restored'])
  }
  { // undo, of cmd-move made in `before`
    const h = actionWorld()
    h.run({ type: 'plan-task', taskId: id1, date: '2026-11-27', from: TODAY, today: TODAY }, 'cmd-move')
    const r = takenAction('undo', h, null, id1, null, { type: 'undo', targetOperationId: 'cmd-move' }, () => rowNotices.undone)
    expect('actions undo', [plannedOn(r.after, id1), notice('undo')], [TODAY, 'Undone'])
  }
  { // undo-after-a-later-change
    const h = actionWorld()
    h.run({ type: 'plan-task', taskId: id1, date: '2026-11-27', from: TODAY, today: TODAY }, 'cmd-move')
    h.run({ type: 'task-status', taskId: taskOf('r2'), status: 'done', today: TODAY })
    refusedAction('undo-after-a-later-change', h, { type: 'undo', targetOperationId: 'cmd-move' }, undoRefusal)
  }
  { // undo-after-ensure-day
    const h = actionWorld()
    h.run({ type: 'plan-task', taskId: id1, date: '2026-11-27', from: TODAY, today: TODAY }, 'cmd-move')
    h.run({ type: 'ensure-day', date: '2026-11-28' })
    refusedAction('undo-after-ensure-day', h, { type: 'undo', targetOperationId: 'cmd-move' }, undoRefusal)
  }
}

// ---- the morning -------------------------------------------------------------------------------------------------------
// What the strip above a day's page says and does (docs/design/native-phase-1.md §12), made by running the web's own
// functions (src/components) and the server's own commands. Today is Thu 2026-11-26.
const YESTERDAY = '2026-11-25'
const eventsUnder = (h: World, date: string, ...lines: EditorNode[]) => h.save(dayId(date), d => underHeading(d, 'Events', ...lines), { today: TODAY, at: stamped(1) })
const errands = (h: World) => h.run({ type: 'create-document', title: 'Errands', body: '', pageId: 'errands' }, 'make-errands')
/** To-do rows on the Errands page: no plan day, so nothing is planned by them. */
const errandRows = (h: World, ...rows: [id: string, title: string][]) => h.save('errands', d => [...d, ...rows.map(([id, title]) => todo(id, title, 'plan', ''))], { today: TODAY, at: stamped(2) })
const datesOf = (h: World, id: string, dates: { deadlineOn?: string; attentionOn?: string }) => h.run({ type: 'set-task-dates', taskId: taskOf(id), ...dates })
const setAside = (h: World, taskId: string) => h.run({ type: 'not-today', taskId, date: TODAY })
const factsOf = (ws: Workspace, date: string, today = TODAY) => dayFacts(getDayView(ws, date), ws, date, today)

// events/cases.json: the events of a day as dayEvents reads them from the pages.
{
  const cases: unknown[] = []
  const eventsCase = (name: string, h: World, wanted: [title: string, lineId: string][], extra: { unreadablePageId?: string } = {}) => {
    const ws = forBrowser(h.ws)
    const events = dayEvents(ws, TODAY).map(e => ({ id: e.id, title: e.title, date: e.date, time: e.time, line: { pageId: e.line!.pageId, lineId: e.line!.lineId } }))
    expect(`events ${name}`, events.map(e => [e.title, e.line.lineId]), wanted)
    cases.push({ name, workspace: ws, day: TODAY, events, ...extra })
  }
  const line = (id: string, ...content: unknown[]) => bullet(id, ...content)
  const docPage = (h: World, pageId: string, title: string, ...lines: EditorNode[]) => {
    h.run({ type: 'create-document', title, body: '', pageId }, `make-${pageId}`)
    if (lines.length) h.save(pageId, d => [...d, ...lines], { today: TODAY, at: stamped(3) })
  }

  { const h = rowsWorld(); eventsUnder(h, TODAY, line('l1', text('Standup with Lu '), chip('e1', TODAY, '10:30'))); eventsCase('one chip in a line', h, [['Standup with Lu', 'l1']]) }
  {
    const h = rowsWorld()
    h.run({ type: 'create-template', title: 'My day', pageId: 'tpl-1' }, 'make-template')
    setDocument(h, 'tpl-1', d => [...d, line('t1', text('Standup '), chip('e1', TODAY, '10:30'))])
    eventsCase('a chip on the day template', h, [])
  }
  {
    const h = rowsWorld()
    docPage(h, 'doc-t', 'Old notes', line('t1', text('Standup '), chip('e1', TODAY, '10:30')))
    h.run({ type: 'delete-page', pageId: 'doc-t', at: stamped(4) }, 'trash-doc-t')
    eventsCase('a chip on a page in Trash', h, [])
  }
  {
    const h = rowsWorld()
    saveRows(h, TODAY, plan('r1', 'Write the report'))
    const anchor = pageNodes(h.page(dayId(TODAY)))[0]!.id
    h.run({ type: 'set-draft', pageId: dayId(TODAY), status: 'ready', moreOpen: [], allowedTaskIds: [taskOf('r1')], items: [{ id: 'i0', anchor, place: 'after', taskId: taskOf('r1'), source: 'model', state: 'open' }] } as never)
    const draft = h.ws.pages.find(p => p.type === 'draft')
    if (!draft) throw new Error('events: the day must have a draft page')
    setDocument(h, draft.id, d => [...d, line('t1', text('Standup '), chip('e1', TODAY, '10:30'))])
    eventsCase("a chip on a day's draft page", h, [])
  }
  // In these the chosen line is on a later page than the line met first, so "the first holder met wins" fails them.
  const chosenLaterThanFirstMet = (name: string, eventId: string) => {
    const c = cases.at(-1) as { workspace: Workspace; events: { id: string; line: { pageId: string } }[] }
    const holders = c.workspace.pages.filter(p => flatNodes(pageNodes(p)).some(n => JSON.stringify(n.content ?? []).includes(`"eventId":"${eventId}"`)))
    const order = c.workspace.pages.map(p => p.id)
    const chosen = c.events.find(e => e.id === eventId)!.line.pageId
    if (holders.length < 2 || holders[0]!.id === chosen || order.indexOf(chosen) < order.indexOf(holders[0]!.id)) throw new Error(`events ${name}: the chosen line must be on a later page than the line met first`)
  }
  {
    const h = harness(); h.day(YESTERDAY); h.day(TODAY)
    eventsUnder(h, YESTERDAY, line('y1', text('Yesterday’s words '), chip('same', TODAY)))
    eventsUnder(h, TODAY, line('t1', text('Today’s words '), chip('same', TODAY)))
    eventsCase('one eventId in two lines on two day pages', h, [['Today’s words', 't1']])
    chosenLaterThanFirstMet('one eventId in two lines on two day pages', 'same')
  }
  {
    const h = harness()
    docPage(h, 'doc-a', 'Trip notes', line('a1', text('From the document '), chip('same', TODAY)))
    h.day(TODAY)
    eventsUnder(h, TODAY, line('t1', text('From the day '), chip('same', TODAY)))
    eventsCase('one eventId on a day page and a document page', h, [['From the day', 't1']])
    chosenLaterThanFirstMet('one eventId on a day page and a document page', 'same')
  }
  { // Yesterday's page, then a document, then today's page: `same` is met first on yesterday's and chosen from today's,
    // after `other`'s page; at one time the two keep the order their ids were first met.
    const h = harness(); h.day(YESTERDAY)
    docPage(h, 'doc-a', 'Between')
    h.day(TODAY)
    eventsUnder(h, YESTERDAY, line('y1', text('Planning, as first written '), chip('same', TODAY, '09:00')))
    h.save('doc-a', d => [...d, line('a1', text('Coffee with Ana '), chip('other', TODAY, '09:00'))], { today: TODAY, at: stamped(3) })
    eventsUnder(h, TODAY, line('t1', text('Planning '), chip('same', TODAY, '09:00')))
    const name = 'ties keep the order ids were first met, not where the chosen line is'
    eventsCase(name, h, [['Planning', 't1'], ['Coffee with Ana', 'a1']])
    chosenLaterThanFirstMet(name, 'same')
    const c = cases.at(-1) as { workspace: Workspace; events: { line: { pageId: string } }[] }
    const order = c.workspace.pages.map(p => p.id)
    if (order.indexOf(c.events[0]!.line.pageId) < order.indexOf(c.events[1]!.line.pageId)) throw new Error(`events ${name}: the first event's chosen line must be on a later page than the second's`)
  }
  {
    const h = rowsWorld()
    docPage(h, 'doc-a', 'First', line('a1', text('From the first '), chip('same', TODAY)))
    docPage(h, 'doc-b', 'Second', line('b1', text('From the second '), chip('same', TODAY)))
    eventsCase('one eventId on two document pages', h, [['From the first', 'a1']])
  }
  {
    const h = rowsWorld()
    eventsUnder(h, TODAY, line('l1', text('Dentist '), chip('e1', TODAY, '15:00')), line('l2', text('Lunch with Kathy '), chip('e2', TODAY)), line('l3', text('Standup with Lu '), chip('e3', TODAY, '10:30')))
    eventsCase('three on one day', h, [['Lunch with Kathy', 'l2'], ['Standup with Lu', 'l3'], ['Dentist', 'l1']])
  }
  {
    const h = rowsWorld()
    docPage(h, 'doc-a', 'First', line('a1', text('Met first '), chip('e1', TODAY, '09:00')))
    docPage(h, 'doc-b', 'Second', line('b1', text('Met second '), chip('e2', TODAY, '09:00')))
    eventsCase('two at the same time on two pages', h, [['Met first', 'a1'], ['Met second', 'b1']])
  }
  {
    const h = rowsWorld()
    docPage(h, 'doc-live', 'Reading list')
    docPage(h, 'doc-trashed', 'Old plans')
    h.run({ type: 'delete-page', pageId: 'doc-trashed', at: stamped(4) }, 'trash-old-plans')
    const nestedLink = { type: 'link', href: 'https://example.com/plan', content: [text('the plan'), chip('nested', TODAY, '08:00')] }
    eventsUnder(h, TODAY,
      line('w1', text('Meet '), chip('e1', TODAY), text(' Sam')),
      line('w2', text('Read '), pageRef('doc-live', 'ref-1'), chip('e2', TODAY)),
      line('w3', text('Look at '), pageRef('doc-trashed', 'ref-2'), chip('e3', TODAY)),
      line('w4', text('See '), pageRef('doc-gone', 'ref-3'), chip('e4', TODAY)),
      line('w5', text('Read '), nestedLink, text(' today'), chip('e5', TODAY)),
      line('w6', text('  a\t　b﻿ c '), chip('e6', TODAY)),
      line('w7', text('a\u0085b​c'), chip('e7', TODAY)),
    )
    eventsCase('titles', h, [['Meet Sam', 'w1'], ['Read Reading list', 'w2'], ['Look at Old plans', 'w3'], ['See', 'w4'], ['Read the plan today', 'w5'], ['a b c', 'w6'], ['a\u0085b​c', 'w7']])
  }
  {
    const h = rowsWorld()
    eventsUnder(h, TODAY, line('l1', text('Swim'), { type: 'dateMention', props: { eventId: '', date: TODAY, time: '' } }, text('lesson'), chip('e1', TODAY)))
    eventsCase('a chip with no eventId beside a good one', h, [['Swim lesson', 'l1']])
  }
  {
    const h = rowsWorld()
    eventsUnder(h, TODAY, { ...line('l1', text('Trip')), children: [line('l2', text('Flight '), chip('e1', TODAY, '07:45'))] })
    eventsCase('a chip on a nested line', h, [['Flight', 'l2']])
  }
  {
    const h = rowsWorld()
    docPage(h, 'doc-odd', 'Odd page')
    setDocument(h, 'doc-odd', () => [{ id: 'odd', type: 'paragraph', props: 5, content: [text('Odd')], children: [] } as unknown as EditorNode, line('l1', text('Call Mum '), chip('e1', TODAY))])
    eventsCase('a page with a node the app cannot read', h, [['Call Mum', 'l1']], { unreadablePageId: 'doc-odd' })
    const odd = JSON.parse((cases.at(-1) as { workspace: Workspace }).workspace.pages.find(p => p.id === 'doc-odd')!.document) as { props?: unknown }[]
    if (!odd.some(n => typeof n.props !== 'object' || n.props === null)) throw new Error('events: the unreadable page must hold a node whose props are not an object')
  }
  put('events/cases.json', cases)
}

// events/times.json, events/lines.json, events/headings.json
{
  const times = ['00:00', '00:15', '01:05', '09:30', '11:59', '12:00', '12:01', '13:00', '15:00', '23:59'].map(time => ({ time, text: shortTime(time) }))
  expect('events/times', times.map(t => t.text), ['12 AM', '12:15 AM', '1:05 AM', '9:30 AM', '11:59 AM', '12 PM', '12:01 PM', '1 PM', '3 PM', '11:59 PM'])
  put('events/times.json', times)

  const ev = (i: number, title: string, time: string | null = null) => ({ id: `e${i}`, title, date: TODAY, time, line: { pageId: dayId(TODAY), lineId: `l${i}` } })
  const lineCase = (name: string, events: ReturnType<typeof ev>[], wanted: ReturnType<typeof eventsLine>) => {
    const line = eventsLine(events)
    expect(`events/lines ${name}`, line, wanted)
    return { name, events, line }
  }
  put('events/lines.json', [
    lineCase('none', [], null),
    lineCase('one with no time', [ev(1, 'Lunch with Kathy')], { text: 'Lunch with Kathy · All day', more: null }),
    lineCase('one at 10:30', [ev(1, 'Standup with Lu', '10:30')], { text: '10:30 AM Standup with Lu', more: null }),
    lineCase('one untitled with no time', [ev(1, '')], { text: 'Untitled event · All day', more: null }),
    lineCase('two with no time', [ev(1, 'Lunch with Kathy'), ev(2, 'Pick up the kids')], { text: 'Lunch with Kathy · Pick up the kids', more: null }),
    lineCase('two timed', [ev(1, 'Standup with Lu', '10:30'), ev(2, 'Dentist', '15:00')], { text: '10:30 AM Standup with Lu · 3 PM Dentist', more: null }),
    lineCase('three', [ev(1, 'Lunch with Kathy'), ev(2, 'Standup with Lu', '10:30'), ev(3, 'Dentist', '15:00')], { text: 'Lunch with Kathy · 10:30 AM Standup with Lu', more: '+1 more' }),
    lineCase('five', [ev(1, 'Lunch with Kathy'), ev(2, 'Standup with Lu', '10:30'), ev(3, 'Dentist', '15:00'), ev(4, 'Gym', '18:00'), ev(5, 'Call Mum', '20:30')], { text: 'Lunch with Kathy · 10:30 AM Standup with Lu', more: '+3 more' }),
  ])

  const head = (id: string, ...content: unknown[]): EditorNode => ({ id, type: 'heading', props: { level: 2 }, content, children: [] })
  const headingCase = (name: string, nodes: EditorNode[], wanted: string | null) => {
    const document = JSON.stringify(nodes)
    const headingId = eventsHeading(JSON.parse(document))?.id ?? null
    expect(`events/headings ${name}`, headingId, wanted)
    return { name, document, headingId }
  }
  const before = para('p1', text('A line before'))
  put('events/headings.json', [
    headingCase('Events', [before, heading('h1', 'Events')], 'h1'),
    headingCase('lower case with spaces', [before, heading('h1', ' events ')], 'h1'),
    headingCase('upper case', [before, heading('h1', 'EVENTS')], 'h1'),
    headingCase('no-break spaces, which trim takes off', [before, heading('h1', ' Events ')], 'h1'),
    headingCase('a next-line character, which trim keeps', [before, heading('h1', 'Events\u0085')], null),
    headingCase('a colon', [before, heading('h1', 'Events:')], null),
    headingCase('a paragraph', [before, para('h1', text('Events'))], null),
    headingCase('a heading nested under a bullet', [before, { ...bullet('b1', text('A bullet')), children: [heading('h1', 'Events')] }], null),
    headingCase('two headings', [before, heading('h1', 'Events'), para('p2', text('Between')), heading('h2', 'Events')], 'h1'),
    headingCase('a heading holding Events and a chip', [before, head('h1', text('Events '), chip('e1', TODAY))], null),
  ])
}

// events/rows.json, events/targets.json: the events rows a day page shows, and where a row's line is now (docs/design/native-phase-1.md §14.7).
{
  const LATER = '2026-11-27'
  const setPage = (h: World, pageId: string, nodes: EditorNode[]) => h.save(pageId, () => nodes, { today: TODAY, at: stamped(1) })
  const line = (id: string, ...content: unknown[]) => bullet(id, ...content)
  const headed = (id: string, ...content: unknown[]): EditorNode => ({ ...heading(id, ''), content })
  const handMade = (h: World, ...ids: string[]) => { h.ws = { ...h.ws, tasks: [...h.ws.tasks, ...ids.map(id => aTask({ id: taskOf(id), title: `Hand-made ${id}` }))] } }
  const dayOf = (ws: Workspace, pageId: string) => { const p = ws.pages.find(x => x.id === pageId); return p?.type === 'daily' && p.date ? p.date : null }

  // events/rows.json
  const times = [null, '00:00', '00:15', '09:05', '10:30', '12:00', '12:01', '15:00', '23:59'].map(time => ({ time, text: rowTime(time) }))
  expect('events/rows times', times.map(t => t.text), ['All day', '12:00 AM', '12:15 AM', '9:05 AM', '10:30 AM', '12:00 PM', '12:01 PM', '3:00 PM', '11:59 PM'])
  const rowCases: unknown[] = []
  /** The app's rule over the web's resolve: a tap only where the line is now on a live day page. */
  const tapOf = (ws: Workspace, line: { pageId: string; lineId: string }) => {
    const r = resolveLine(ws, line), page = ws.pages.find(p => p.id === r.pageId)
    return (r.state === 'live' || r.state === 'moved') && r.blockId && page?.type === 'daily' && page.date && !page.trashedAt ? { pageId: page.id, blockId: r.blockId, date: page.date } : null
  }
  /** `wanted`: each row as [time, title, place, tap as "date/blockId" or null, flags], with its anchor. */
  const rowsCase = (name: string, h: World, pageId: string, date: string, wanted: [string, string, string, string | null, string][], anchor: unknown) => {
    const ws = forBrowser(h.ws), page = ws.pages.find(p => p.id === pageId)!
    const rows = rowsFor(page, dayEvents(ws, date)).map(e => ({
      eventId: e.id, time: rowTime(e.time), title: e.title || 'Untitled event', here: e.line!.pageId === page.id, untitled: !e.title,
      place: backLabel(ws, page, e.line!), taskId: e.taskId ?? null, tap: tapOf(ws, e.line!),
    }))
    const flags = (r: (typeof rows)[number]) => [r.here && 'here', r.untitled && 'untitled', r.taskId && `task:${r.taskId}`].filter(Boolean).join(' ')
    expect(`events/rows ${name}`, rows.map(r => [r.time, r.title, r.place, r.tap && `${r.tap.date}/${r.tap.blockId}`, flags(r)]), wanted)
    const anchorOf = rows.length ? eventsAnchor(pageNodes(page), new Set(ws.tasks.map(t => t.id))) : null
    expect(`events/rows ${name}: the anchor`, anchorOf, anchor)
    rowCases.push({ name, workspace: ws, pageId, day: date, anchor: anchorOf, rows })
  }
  const yesterdayLine = '2026-11-25/y1'
  const notes = (id: string) => heading(id, 'Notes')

  { // under the Events heading
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h0', 'Plan'), heading('h1', 'Events'), line('own', text('Mine'))])
    setPage(h, dayId(YESTERDAY), [notes('n1'), line('y1', text('Standup with Lu '), chip('e1', TODAY, '10:30')), line('y2', text('Dentist '), chip('e2', TODAY, '15:00'))])
    rowsCase('under the Events heading', h, dayId(TODAY), TODAY, [['10:30 AM', 'Standup with Lu', 'Wed, Nov 25 · Notes', yesterdayLine, ''], ['3:00 PM', 'Dentist', 'Wed, Nov 25 · Notes', '2026-11-25/y2', '']], { afterId: 'h1', labelled: false })
  }
  { // a chip in this page's own section is left out, nested ones too
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events'), line('own1', text('Walk '), chip('e1', TODAY, '08:00')), { ...line('own2', text('Trip')), children: [line('own3', text('Flight '), chip('e2', TODAY, '07:45'))] }, notes('n1'), line('t1', text('Dentist '), chip('e3', TODAY, '15:00'))])
    setPage(h, dayId(YESTERDAY), [line('y1', text('Standup with Lu '), chip('e4', TODAY, '10:30'))])
    rowsCase("a chip in this page's own section is left out", h, dayId(TODAY), TODAY, [['10:30 AM', 'Standup with Lu', 'Wed, Nov 25', yesterdayLine, ''], ['3:00 PM', 'Dentist', 'in Notes', `${TODAY}/t1`, 'here']], { afterId: 'h1', labelled: false })
  }
  { // a chip elsewhere on this page
    const h = rowsWorld()
    setPage(h, dayId(TODAY), [line('t0', text('Call Mum '), chip('e1', TODAY, '09:00')), heading('h1', 'Events'), notes('n1'), line('t1', text('Dentist '), chip('e2', TODAY, '15:00'))])
    rowsCase('a chip elsewhere on this page', h, dayId(TODAY), TODAY, [['9:00 AM', 'Call Mum', 'on this page', `${TODAY}/t0`, 'here'], ['3:00 PM', 'Dentist', 'in Notes', `${TODAY}/t1`, 'here']], { afterId: 'h1', labelled: false })
  }
  { // no Events heading: after the carried to-dos and brought lines, labelled
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h0', 'Plan'), plan('r1', 'Write the report'), plan('r2', 'Call the dentist'), line('brought:1', text('Brought from Tuesday')), notes('n1'), line('t1', text('Dentist '), chip('e1', TODAY, '15:00'))])
    setPage(h, dayId(YESTERDAY), [line('y1', text('Standup with Lu '), chip('e2', TODAY, '10:30'))])
    rowsCase('no Events heading: after the carried to-dos and brought lines, labelled', h, dayId(TODAY), TODAY, [['10:30 AM', 'Standup with Lu', 'Wed, Nov 25', yesterdayLine, ''], ['3:00 PM', 'Dentist', 'in Notes', `${TODAY}/t1`, 'here']], { afterId: 'brought:1', labelled: true })
  }
  { // no Events heading and no carried or brought to-do rows: at the start of the page
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [line('t1', text('A plain line')), line('t2', text('Another plain line'))])
    setPage(h, dayId(YESTERDAY), [line('y1', text('Standup with Lu '), chip('e1', TODAY, '10:30'))])
    rowsCase('no Events heading and no carried or brought to-do rows: at the start of the page', h, dayId(TODAY), TODAY, [['10:30 AM', 'Standup with Lu', 'Wed, Nov 25', yesterdayLine, '']], { afterId: null, labelled: true })
  }
  { // another day page with a section and without
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    setPage(h, dayId(YESTERDAY), [line('y1', text('Breakfast '), chip('e1', TODAY, '08:00')), notes('n1'), line('y2', text('Dentist '), chip('e2', TODAY, '15:00'))])
    rowsCase('another day page with a section and without', h, dayId(TODAY), TODAY, [['8:00 AM', 'Breakfast', 'Wed, Nov 25', yesterdayLine, ''], ['3:00 PM', 'Dentist', 'Wed, Nov 25 · Notes', '2026-11-25/y2', '']], { afterId: 'h1', labelled: false })
  }
  { // a document page
    const h = rowsWorld()
    h.run({ type: 'create-document', title: 'Trip notes', body: '', pageId: 'doc-trip' }, 'make-trip')
    setDocument(h, 'doc-trip', () => [notes('n1'), line('d1', text('Flight '), chip('e1', TODAY, '07:45'))])
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    rowsCase('a document page', h, dayId(TODAY), TODAY, [['7:45 AM', 'Flight', 'Trip notes', null, '']], { afterId: 'h1', labelled: false })
  }
  { // a document page with no title
    const h = rowsWorld()
    h.run({ type: 'create-document', title: '', body: '', pageId: 'doc-bare' }, 'make-bare')
    setDocument(h, 'doc-bare', () => [line('d1', text('Flight '), chip('e1', TODAY, '07:45'))])
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    rowsCase('a document page with no title', h, dayId(TODAY), TODAY, [['7:45 AM', 'Flight', 'Untitled', null, '']], { afterId: 'h1', labelled: false })
  }
  { // untitled: a chip alone on its line
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    setPage(h, dayId(YESTERDAY), [line('y1', chip('e1', TODAY, '10:30'))])
    rowsCase('untitled', h, dayId(TODAY), TODAY, [['10:30 AM', 'Untitled event', 'Wed, Nov 25', yesterdayLine, 'untitled']], { afterId: 'h1', labelled: false })
  }
  { // untitled on this page
    const h = rowsWorld()
    setPage(h, dayId(TODAY), [heading('h1', 'Events'), notes('n1'), line('t1', chip('e1', TODAY))])
    rowsCase('untitled on this page', h, dayId(TODAY), TODAY, [['All day', 'Untitled event', 'in Notes', `${TODAY}/t1`, 'here untitled']], { afterId: 'h1', labelled: false })
  }
  { // all-day and timed, in the day's order
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    setPage(h, dayId(YESTERDAY), [line('y1', text('Late call '), chip('e1', TODAY, '23:59')), line('y2', text('Lunch '), chip('e2', TODAY, '12:00')), line('y3', text('Gym '), chip('e3', TODAY, '00:15')), line('y4', text('Lunch with Kathy '), chip('e4', TODAY)), line('y5', text('Standup '), chip('e5', TODAY, '09:05'))])
    rowsCase("all-day and timed, in the day's order", h, dayId(TODAY), TODAY, [
      ['All day', 'Lunch with Kathy', 'Wed, Nov 25', '2026-11-25/y4', ''], ['12:15 AM', 'Gym', 'Wed, Nov 25', '2026-11-25/y3', ''], ['9:05 AM', 'Standup', 'Wed, Nov 25', '2026-11-25/y5', ''],
      ['12:00 PM', 'Lunch', 'Wed, Nov 25', '2026-11-25/y2', ''], ['11:59 PM', 'Late call', 'Wed, Nov 25', '2026-11-25/y1', ''],
    ], { afterId: 'h1', labelled: false })
  }
  { // a chip in a to-do row: the to-do open and planned today
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events'), plan('r1', 'Write the report')])
    setPage(h, dayId(YESTERDAY), [{ ...reference('f1', taskOf('r1'), ''), content: [text('Write the report '), chip('e1', TODAY, '10:30')] }])
    rowsCase('a chip in a to-do row', h, dayId(TODAY), TODAY, [['10:30 AM', 'Write the report', 'Wed, Nov 25', `${TODAY}/r1`, `task:${taskOf('r1')}`]], { afterId: 'h1', labelled: false })
  }
  { // a chip in a to-do row whose to-do is planned on another day
    const h = rowsWorld(); h.day(YESTERDAY); h.day(LATER)
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    setPage(h, dayId(LATER), [plan('r1', 'Write the report', LATER)])
    setPage(h, dayId(YESTERDAY), [{ ...reference('f1', taskOf('r1'), ''), content: [text('Write the report '), chip('e1', TODAY, '10:30')] }])
    rowsCase('a chip in a to-do row whose to-do is planned on another day', h, dayId(TODAY), TODAY, [['10:30 AM', 'Write the report', 'Wed, Nov 25', `${LATER}/r1`, `task:${taskOf('r1')}`]], { afterId: 'h1', labelled: false })
  }
  { // a chip in a heading line
    const h = rowsWorld(); h.day(YESTERDAY)
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    setPage(h, dayId(YESTERDAY), [headed('y1', text('Standup with Lu '), chip('e1', TODAY, '10:30'))])
    rowsCase('a chip in a heading line', h, dayId(TODAY), TODAY, [['10:30 AM', 'Standup with Lu', 'Wed, Nov 25 · Standup with Lu @Nov 26, 2026 10:30am', yesterdayLine, '']], { afterId: 'h1', labelled: false })
  }
  { // on a later day's page
    const h = rowsWorld(); h.day(LATER)
    setPage(h, dayId(TODAY), [notes('n1'), line('t1', text('Pack '), chip('e1', LATER, '18:00'))])
    setPage(h, dayId(LATER), [heading('h0', 'Plan'), line('l1', text('A line of the day'))])
    rowsCase("on a later day's page", h, dayId(LATER), LATER, [['6:00 PM', 'Pack', 'Thu, Nov 26 · Notes', `${TODAY}/t1`, '']], { afterId: 'h0', labelled: true })
  }
  { // a day with no events: no rows and no anchor
    const h = rowsWorld()
    setPage(h, dayId(TODAY), [heading('h1', 'Events')])
    rowsCase('a day with no events', h, dayId(TODAY), TODAY, [], null)
  }
  { // a later day without a page: every event of the day, none left out, each placed from no page (`pageId` null)
    const h = rowsWorld(), date = '2026-11-29'
    setPage(h, dayId(TODAY), [notes('n1'), line('t1', text('Dentist '), chip('e1', date, '10:00'))])
    h.run({ type: 'create-document', title: 'Trip notes', body: '', pageId: 'doc-trip' }, 'make-trip')
    setDocument(h, 'doc-trip', () => [line('d1', text('Flight '), chip('e2', date))])
    const ws = forBrowser(h.ws)
    if (ws.pages.some(p => p.type === 'daily' && p.date === date)) throw new Error('events/rows a-later-day-without-a-page: the day must have no page')
    const rows = dayEvents(ws, date).map(e => ({
      eventId: e.id, time: rowTime(e.time), title: e.title || 'Untitled event', here: false, untitled: !e.title,
      place: backLabel(ws, null, e.line!), taskId: e.taskId ?? null, tap: tapOf(ws, e.line!),
    }))
    expect('events/rows a-later-day-without-a-page', rows.map(r => [r.time, r.title, r.place, r.tap && `${r.tap.date}/${r.tap.blockId}`]), [['All day', 'Flight', 'Trip notes', null], ['10:00 AM', 'Dentist', 'Thu, Nov 26 · Notes', `${TODAY}/t1`]])
    if (rows.some(r => r.place.startsWith('in ') || r.place === 'on this page')) throw new Error('events/rows a-later-day-without-a-page: no place is on this page')
    const anchor = eventsAnchor([], new Set(ws.tasks.map(t => t.id)))
    expect('events/rows a-later-day-without-a-page: the anchor', anchor, { afterId: null, labelled: true })
    rowCases.push({ name: 'a-later-day-without-a-page', workspace: ws, pageId: null, day: date, anchor, rows })
  }
  put('events/rows.json', { times, cases: rowCases })

  // events/targets.json
  const targetCases: unknown[] = []
  const targetCase = (name: string, h: World, target: { pageId: string; lineId: string; taskId?: string }, wanted: [state: string, pageId: string, blockId: string | null, day: string | null]) => {
    const ws = forBrowser(h.ws), r = resolveLine(ws, target)
    const resolved = { state: r.state, pageId: r.pageId, blockId: r.blockId ?? null, day: dayOf(ws, r.pageId) }
    expect(`events/targets ${name}`, [resolved.state, resolved.pageId, resolved.blockId, resolved.day], wanted)
    targetCases.push({ name, workspace: ws, target, resolved })
  }
  const aDoc = (h: World, pageId: string, title: string, ...nodes: EditorNode[]) => { h.run({ type: 'create-document', title, body: '', pageId }, `make-${pageId}`); setDocument(h, pageId, () => nodes) }
  const refRow = (id: string, taskId: string) => ({ ...reference(id, taskId, 'Write the report') })

  { const h = rowsWorld(); aDoc(h, 'doc-a', 'Notes', line('l1', text('A plain line'))); targetCase('a plain line', h, { pageId: 'doc-a', lineId: 'l1' }, ['live', 'doc-a', 'l1', null]) }
  {
    const h = rowsWorld(); aDoc(h, 'doc-a', 'Notes'); setPage(h, dayId(TODAY), [line('l1', text('Cut and pasted here'))])
    targetCase('a line moved by cut and paste', h, { pageId: 'doc-a', lineId: 'l1' }, ['moved', dayId(TODAY), 'l1', TODAY])
  }
  {
    const h = rowsWorld(); aDoc(h, 'doc-a', 'Old notes', line('l1', text('A line')))
    h.run({ type: 'delete-page', pageId: 'doc-a', at: stamped(4) }, 'trash-doc-a')
    targetCase('a line on a page in Trash', h, { pageId: 'doc-a', lineId: 'l1' }, ['trashed', 'doc-a', 'l1', null])
  }
  { const h = rowsWorld(); aDoc(h, 'doc-a', 'Notes', line('l1', text('Another line'))); targetCase('a line gone', h, { pageId: 'doc-a', lineId: 'l-gone' }, ['line-not-found', 'doc-a', null, null]) }
  { const h = rowsWorld(); targetCase('a page gone', h, { pageId: 'doc-gone', lineId: 'l1' }, ['page-not-found', 'doc-gone', null, null]) }
  {
    const h = rowsWorld(); h.day(YESTERDAY); h.day(LATER)
    setPage(h, dayId(LATER), [plan('r1', 'Write the report', LATER)]); setPage(h, dayId(YESTERDAY), [refRow('f1', taskOf('r1'))])
    targetCase('an open to-do planned on another day', h, { pageId: dayId(YESTERDAY), lineId: 'f1' }, ['moved', dayId(LATER), 'r1', LATER])
  }
  { // planned on LATER, done today: its row on the day it was done
    const h = rowsWorld(); h.day(LATER)
    setPage(h, dayId(LATER), [plan('r1', 'Write the report', LATER)]); setPage(h, dayId(TODAY), [refRow('f1', taskOf('r1'))])
    h.run({ type: 'task-status', taskId: taskOf('r1'), status: 'done', today: TODAY }, 'tick')
    if (h.ws.tasks.find(t => t.id === taskOf('r1'))?.doneOn !== TODAY) throw new Error('events/targets a done to-do: doneOn must be today')
    targetCase('a done to-do', h, { pageId: dayId(LATER), lineId: 'r1' }, ['moved', dayId(TODAY), 'f1', TODAY])
  }
  {
    const h = rowsWorld(); h.day(LATER)
    setPage(h, dayId(LATER), [plan('r1', 'Write the report', LATER)]); setPage(h, dayId(TODAY), [refRow('f1', taskOf('r1'))])
    h.run({ type: 'task-status', taskId: taskOf('r1'), status: 'done', today: TODAY }, 'tick')
    h.ws = { ...h.ws, tasks: h.ws.tasks.map(t => { const { doneOn: _gone, ...rest } = t; return rest }) }
    targetCase('a done to-do with no doneOn', h, { pageId: dayId(TODAY), lineId: 'f1' }, ['moved', dayId(LATER), 'r1', LATER])
  }
  {
    const h = rowsWorld(); h.day(LATER)
    setPage(h, dayId(LATER), [plan('r1', 'Write the report', LATER)]); setPage(h, dayId(TODAY), [refRow('f1', taskOf('r1'))])
    h.run({ type: 'task-status', taskId: taskOf('r1'), status: 'cancelled', today: TODAY }, 'cancel')
    targetCase('a cancelled to-do', h, { pageId: dayId(TODAY), lineId: 'f1' }, ['moved', dayId(LATER), 'r1', LATER])
  }
  { // the task has a to-do row on no page the target names
    const h = rowsWorld()
    setDocument(h, dayId(TODAY), () => [todo('x1', 'A to-do whose task is gone', 'plan', TODAY)])
    if (h.ws.tasks.some(t => t.id === taskOf('x1'))) throw new Error('events/targets a to-do that is gone: its task must not exist')
    targetCase('a to-do that is gone', h, { pageId: dayId(TODAY), lineId: 'x1' }, ['live', dayId(TODAY), 'x1', TODAY])
  }
  { // reference rows only, so no planned day; the pages are stored as a document, an older day, a newer day
    const h = harness()
    aDoc(h, 'doc-a', 'Notes', refRow('f0', taskOf('k1'))); h.day(YESTERDAY); h.day(TODAY)
    handMade(h, 'k1')
    setDocument(h, dayId(YESTERDAY), () => [refRow('f1', taskOf('k1'))]); setDocument(h, dayId(TODAY), () => [refRow('f2', taskOf('k1'))])
    targetCase('a to-do with rows on several pages and none on its planned or finished day', h, { pageId: 'doc-a', lineId: 'f0' }, ['moved', dayId(TODAY), 'f2', TODAY])
  }
  {
    const h = rowsWorld(); handMade(h, 'k1')
    setDocument(h, dayId(TODAY), () => [refRow('f1', taskOf('k1')), line('between', text('Between')), refRow('f2', taskOf('k1'))])
    targetCase('two rows of one to-do on one page', h, { pageId: dayId(TODAY), lineId: 'f2' }, ['live', dayId(TODAY), 'f1', TODAY])
  }
  {
    const h = rowsWorld(); handMade(h, 'k1')
    aDoc(h, 'doc-a', 'Old plans', refRow('f1', taskOf('k1')))
    h.run({ type: 'delete-page', pageId: 'doc-a', at: stamped(4) }, 'trash-doc-a')
    targetCase('a to-do whose only row is on a page in Trash', h, { pageId: 'doc-a', lineId: 'f1' }, ['trashed', 'doc-a', 'f1', null])
  }
  {
    const h = rowsWorld(); aDoc(h, 'doc-x', 'Elsewhere', line('l1', text('Not the row'))); setPage(h, dayId(TODAY), [plan('r1', 'Write the report')])
    targetCase('a target naming its to-do', h, { pageId: 'doc-x', lineId: 'l1', taskId: taskOf('r1') }, ['moved', dayId(TODAY), 'r1', TODAY])
  }
  put('events/targets.json', targetCases)
}

// facts/cases.json: what dayFacts gives, from the workspace as the app holds it.
{
  const cases: unknown[] = []
  const factsCase = (name: string, h: World, date: string, check: (facts: ReturnType<typeof factsOf>, ws: Workspace) => void) => {
    const ws = forBrowser(h.ws)
    const facts = factsOf(ws, date)
    check(facts, ws)
    cases.push({ name, workspace: ws, date, today: TODAY, facts })
  }
  const tags = (rows: { words: string; tag: string }[] | undefined) => rows?.map(r => [r.words, r.tag])
  const eventsHeadingId = (ws: Workspace) => eventsHeading(pageNodes(ws.pages.find(p => p.id === dayId(TODAY))!))!.id

  { // today with all three parts
    const h = rowsWorld(); h.day(YESTERDAY)
    eventsUnder(h, TODAY, bullet('ev1', text('Standup with Lu '), chip('e-standup', TODAY, '10:30')), bullet('ev2', text('Dentist '), chip('e-dentist', TODAY, '15:00')))
    eventsUnder(h, YESTERDAY, bullet('ev3', text('Lunch with Kathy '), chip('e-lunch', TODAY)))
    errands(h)
    errandRows(h, ['taxes', 'File the taxes'], ['invoice', 'Send the invoice'], ['report', 'Start the report'], ['bike', 'Fix the bike'], ['tomorrow', 'Order the paint'], ['done', 'Book the flights'], ['cancelled', 'Renew the lease'])
    datesOf(h, 'taxes', { deadlineOn: TODAY }); datesOf(h, 'invoice', { deadlineOn: '2026-11-23' }); datesOf(h, 'report', { attentionOn: TODAY })
    datesOf(h, 'bike', { deadlineOn: TODAY }); setAside(h, taskOf('bike'))
    datesOf(h, 'tomorrow', { deadlineOn: '2026-11-27' })
    datesOf(h, 'done', { deadlineOn: TODAY }); h.run({ type: 'task-status', taskId: taskOf('done'), status: 'done', today: TODAY })
    datesOf(h, 'cancelled', { deadlineOn: TODAY }); h.run({ type: 'task-status', taskId: taskOf('cancelled'), status: 'cancelled', today: TODAY })
    h.day('2026-11-20')
    h.run({ type: 'add-task', pageId: dayId('2026-11-20'), title: 'Sort the shed', plannedOn: '2026-11-20', attentionOn: '2026-11-20' }, 'add-shed')
    setAside(h, h.task('Sort the shed').id)
    errandRows(h, ['fence', 'Mend the fence'])
    setAside(h, taskOf('fence'))
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Pay the rent', plannedOn: TODAY, deadlineOn: TODAY }, 'add-rent')
    h.run({ type: 'add-task', pageId: dayId(YESTERDAY), title: '　 ', plannedOn: YESTERDAY, deadlineOn: TODAY }, 'add-blank')
    factsCase('today with all three parts', h, TODAY, (f, ws) => {
      expect('facts today with all three parts: events', f!.events, { text: 'Lunch with Kathy · 10:30 AM Standup with Lu', more: '+1 more', headingId: eventsHeadingId(ws) })
      expect('facts today with all three parts: Due soon', tags(f!.dueSoon), [['File the taxes', 'Due today'], ['Send the invoice', 'Was due Mon'], ['Start the report', 'Start today'], ['Fix the bike', 'Not today · Due today'], ['Sort the shed', 'Not today']])
      expect('facts today with all three parts: set aside in Due soon', f!.dueSoon.map(r => r.setAside), [false, false, false, true, true])
      expect('facts today with all three parts: Not today', [f!.notToday?.title, tags(f!.notToday?.rows)], ['Not today · 3', [['Fix the bike', 'Due today'], ['Sort the shed', ''], ['Mend the fence', 'Unscheduled']]])
    })
  }
  { // the order is the workspace's
    const h = rowsWorld(); errands(h)
    errandRows(h, ['bank', 'Call the bank'], ['books', 'Return the books'])
    datesOf(h, 'bank', { deadlineOn: TODAY }); datesOf(h, 'books', { deadlineOn: '2026-11-24' })
    factsCase("the order is the workspace's", h, TODAY, f => expect("facts the order is the workspace's", tags(f!.dueSoon), [['Call the bank', 'Due today'], ['Return the books', 'Was due Tue']]))
  }
  { // a past day's page
    const h = rowsWorld(); h.day('2026-11-20'); errands(h)
    eventsUnder(h, '2026-11-20', bullet('ev1', text('Standup '), chip('e1', '2026-11-20', '10:30')))
    errandRows(h, ['before', 'Send the forms'], ['that-day', 'Pay the plumber'], ['started', 'Clean the gutters'], ['aside', 'Fix the bike'])
    datesOf(h, 'before', { deadlineOn: '2026-11-19' }); datesOf(h, 'that-day', { deadlineOn: '2026-11-20' }); datesOf(h, 'started', { attentionOn: '2026-11-20' })
    setAside(h, taskOf('aside'))
    factsCase("a past day's page", h, '2026-11-20', f => {
      expect("facts a past day's page", [f!.events, tags(f!.dueSoon), f!.notToday], [null, [['Send the forms', 'Was due Thu'], ['Pay the plumber', 'Due that day'], ['Clean the gutters', 'Unscheduled']], null])
    })
  }
  { // a later day's page
    const h = rowsWorld(); h.day('2026-12-03'); errands(h)
    errandRows(h, ['that-day', 'Pay the plumber'], ['today', 'File the taxes'])
    datesOf(h, 'that-day', { deadlineOn: '2026-12-03' }); datesOf(h, 'today', { deadlineOn: TODAY })
    factsCase("a later day's page", h, '2026-12-03', f => expect("facts a later day's page", [f!.events, tags(f!.dueSoon), f!.notToday], [null, [['Pay the plumber', 'Due that day'], ['File the taxes', 'Due today']], null]))
  }
  { // a past day without a page
    const h = rowsWorld(); errands(h)
    errandRows(h, ['that-day', 'Pay the plumber'], ['before', 'Send the forms'])
    datesOf(h, 'that-day', { deadlineOn: '2026-11-24' }); datesOf(h, 'before', { deadlineOn: '2026-11-23' })
    if (h.ws.pages.some(p => p.type === 'daily' && p.date === '2026-11-24')) throw new Error('facts a past day without a page: the day must have no page')
    factsCase('a past day without a page', h, '2026-11-24', f => expect('facts a past day without a page', tags(f!.dueSoon), [['Pay the plumber', 'Due that day'], ['Send the forms', 'Was due Mon']]))
  }
  { // a later day without a page
    const h = rowsWorld(); errands(h)
    errandRows(h, ['later', 'Pay the plumber'])
    datesOf(h, 'later', { deadlineOn: '2026-12-04' })
    factsCase('a later day without a page', h, '2026-12-04', f => expect('facts a later day without a page', f, null))
  }
  { // today in Trash: the chip of yesterday's page is still today's event; the to-do whose row was on today's page is still due
    const h = rowsWorld(); h.day(YESTERDAY); errands(h)
    eventsUnder(h, YESTERDAY, bullet('ev1', text('Lunch with Kathy '), chip('e-lunch', TODAY)))
    eventsUnder(h, TODAY, bullet('ev2', text('Standup with Lu '), chip('e-standup', TODAY, '10:30')))
    errandRows(h, ['taxes', 'File the taxes'], ['aside', 'Fix the bike'])
    datesOf(h, 'taxes', { deadlineOn: TODAY }); setAside(h, taskOf('aside'))
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Pay the rent', plannedOn: TODAY, deadlineOn: TODAY }, 'add-rent')
    h.run({ type: 'delete-page', pageId: dayId(TODAY), at: stamped(5) }, 'trash-today')
    factsCase('today in Trash', h, TODAY, (f, ws) => {
      if (ws.pages.some(p => p.type === 'daily' && p.date === TODAY && !p.trashedAt)) throw new Error('facts today in Trash: today must have no live page')
      expect('facts today in Trash', [f!.events, tags(f!.dueSoon), f!.notToday?.title], [{ text: 'Lunch with Kathy · All day', more: null, headingId: null }, [['File the taxes', 'Due today'], ['Pay the rent', 'Due today']], 'Not today · 1'])
    })
  }
  { // today with events and no Events heading
    const h = rowsWorld()
    h.save(dayId(TODAY), d => [...d.filter(n => !(n.type === 'heading' && inlineText(n.content).trim() === 'Events')), para('ev1', text('Standup with Lu '), chip('e1', TODAY, '10:30'))], { today: TODAY, at: stamped(1) })
    factsCase('today with events and no Events heading', h, TODAY, f => expect('facts today with events and no Events heading', f!.events, { text: '10:30 AM Standup with Lu', more: null, headingId: null }))
  }
  { // nothing to show
    const h = rowsWorld()
    factsCase('nothing to show', h, TODAY, f => expect('facts nothing to show', f, { events: null, dueSoon: [], notToday: null }))
  }
  put('facts/cases.json', cases)
}

// notices/strip.json
{
  const cases = [TODAY, '2026-11-27', '2026-11-28', '2026-11-30', '2027-01-04'].map(date => ({ date, today: TODAY, text: planOnNotice(date, TODAY) }))
  expect('notices/strip', cases.map(c => c.text), ['On today', 'Moved to Fri 11/27', 'Moved to Sat 11/28', 'Moved to Mon 11/30', 'Moved to Mon 1/4'])
  put('notices/strip.json', cases)
}

// facts-actions/<name>.json: the strip's Bring back and Another day as the server takes them.
// `{ before, taskId, date, today, action, receipt, after, notice }`: `action` is planOnAction's, applied as is; `after` is
// as the browser gets it, so it holds the Undo marker `{ operationId: "cmd-<name>", revision }`.
{
  const asideWorld = () => { const h = rowsWorld(); errands(h); errandRows(h, ['bike', 'Fix the bike']); setAside(h, taskOf('bike')); return h }
  const id = taskOf('bike')
  const inNotToday = (ws: Workspace) => factsOf(ws, TODAY)?.notToday?.rows.some(r => r.taskId === id) ?? false
  const factsAction = (name: string, h: World, date: string) => {
    const before = forBrowser(h.ws)
    const action = planOnAction(id, date, TODAY)
    const result = applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action })
    h.ws = result.workspace
    const after = forBrowser(result.workspace)
    if (after.undo?.operationId !== `cmd-${name}`) throw new Error(`facts-actions ${name}: the Undo marker is not what the command leaves`)
    if (!inNotToday(before) || inNotToday(after)) throw new Error(`facts-actions ${name}: the to-do must leave Not today`)
    expect(`facts-actions ${name}: planned`, plannedOn(after, id), date)
    put(`facts-actions/${name}.json`, { before, taskId: id, date, today: TODAY, action, receipt: result.receipt, after, notice: planOnNotice(date, TODAY) })
    return { before, after }
  }
  const planRowOn = (ws: Workspace, date: string) => flatNodes(pageNodes(ws.pages.find(p => p.id === dayId(date))!)).find(n => rowTaskId(n) === id && rowRole(n) === 'plan')

  {
    const h = asideWorld()
    // A plan row already under TODO, so the new row's place says it goes after the heading's plan rows.
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Water the plants', plannedOn: TODAY }, 'add-water')
    const water = h.task('Water the plants').id
    const { before, after } = factsAction('bring-back-a-to-do-set-aside', h, TODAY)
    if (flatNodes(pageNodes(before.pages.find(p => p.id === dayId(TODAY))!)).some(n => rowTaskId(n) === id)) throw new Error('facts-actions bring-back-a-to-do-set-aside: no row on today\'s page before')
    expect('facts-actions bring-back-a-to-do-set-aside', [after.tasks.find(t => t.id === id)!.paused, Boolean(planRowOn(after, TODAY))], [false, true])
    // Today's insert place: right after the TODO heading's plan rows and before its empty slot.
    const top = pageNodes(after.pages.find(p => p.id === dayId(TODAY))!).slice(0, 4).map(n => n.type === 'heading' ? `heading ${inlineText(n.content)}` : `${n.type} ${rowRole(n) ?? ''} ${rowTaskId(n) ?? ''} ${inlineText(n.content)}`)
    expect('facts-actions bring-back-a-to-do-set-aside: the new plan row\'s place', top, ['heading TODO', `task plan ${water} Water the plants`, `task plan ${id} Fix the bike`, `task plan ${taskOf(`${dayId(TODAY)}:r0`)} `])
  }
  {
    const h = asideWorld()
    saveRows(h, TODAY, reference('f1', id, 'Fix the bike'))
    if (!flatNodes(pageNodes(h.page(dayId(TODAY)))).some(n => n.id === 'f1' && rowRole(n) === 'reference')) throw new Error('facts-actions bring-back-with-a-reference-row-on-today: the reference row must be on today\'s page')
    const { after } = factsAction('bring-back-with-a-reference-row-on-today', h, TODAY)
    expect('facts-actions bring-back-with-a-reference-row-on-today: the plan row keeps the block id', planRowOn(after, TODAY)?.id, 'f1')
  }
  {
    const h = asideWorld(); h.day('2026-11-28')
    factsAction('another-day-to-a-day-with-a-page', h, '2026-11-28')
  }
  {
    const h = asideWorld()
    if (h.ws.pages.some(p => p.id === dayId('2026-11-30'))) throw new Error('facts-actions another-day-to-a-day-without-a-page: the day must have no page')
    const { after } = factsAction('another-day-to-a-day-without-a-page', h, '2026-11-30')
    if (!after.pages.some(p => p.id === dayId('2026-11-30'))) throw new Error('facts-actions another-day-to-a-day-without-a-page: the new day page must be in `after`')
  }
}

// ---- the Tasks screen --------------------------------------------------------------------------------------------------
// What the Tasks screen's lists say and do (docs/design/native-phase-1.md §15), made by running the web's own functions
// (src/components/task-lists.ts) and the server's own commands. Today is Thu 2026-11-26. Every value is the web's answer,
// held to the words its case's name gives; the few that are "whatever the web answers" are recorded as computed.
// tasks/lists.json, tasks/tree.json, tasks/menus.json, tasks/words.json, tasks/collation.json, tasks/actions/<name>.json
/** A to-do row of a to-do that already exists, or (a task id of `editor-task:<id>`) one the save makes. */
const taskRow = (id: string, taskId: string, title: string, role: 'plan' | 'reference', planDate: string, children: EditorNode[] = []): EditorNode =>
  ({ id, type: 'task', props: { taskId, role, planDate }, content: [text(title)], children })
const idOf = (h: World, title: string) => h.task(title).id
{
  const TOMORROW = '2026-11-27'
  const at = (n: number) => ({ today: TODAY, at: stamped(n) })
  const handMadeTask = (h: World, over: Partial<Task>) => { h.ws = { ...h.ws, tasks: [...h.ws.tasks, aTask({ sourcePageId: 'p', ...over })] } }

  /** The world of lists.json, made in this order: yesterday, today, tomorrow, Errands, set aside, by hand, by commands. */
  const tasksWorld = (): World => {
    const h = harness()
    h.day(YESTERDAY)
    h.save(dayId(YESTERDAY), d => [...d, todo('rc', 'Read a chapter', 'plan', YESTERDAY), todo('cg', 'Clean the garage', 'plan', YESTERDAY, [todo('sb', 'Sort the boxes', 'plan', YESTERDAY)])], at(1))
    h.run({ type: 'task-status', taskId: taskOf('cg'), status: 'done', today: TODAY })
    h.day(TODAY)
    h.save(dayId(TODAY), d => [...d,
      todo('pb', 'Pack the bag', 'plan', TODAY, [todo('bs', 'Buy sunscreen', 'plan', TODAY)]), todo('cb', 'Call the bank', 'plan', TODAY), todo('tb', 'Take out the bins', 'plan', TODAY),
      todo('blank1', '', 'plan', TODAY), todo('blank2', '  ', 'plan', TODAY)], at(2))
    datesOf(h, 'cb', { deadlineOn: TODAY })
    h.run({ type: 'set-todo-repeat', taskId: taskOf('tb'), repeat: { every: 'week', interval: 1, from: 'schedule' }, today: TODAY, at: stamped(3) })
    h.day(TOMORROW)
    h.save(dayId(TOMORROW), d => [...d, todo('bf', 'Book the flights', 'plan', TOMORROW, [todo('cs', 'Choose seats', 'plan', TOMORROW)])], at(4))
    errands(h)
    errandRows(h, ['fb', 'Fix the bike'], ['pf', 'Paint the fence'], ['bp', 'Buy paint'])
    h.run({ type: 'link-tasks', taskId: taskOf('pf'), add: [taskOf('bp')], remove: [], at: stamped(5) })
    if (blockedIn(h.ws).get(taskOf('pf'))?.by[0]?.title !== 'Buy paint') throw new Error('tasks: Paint the fence must be blocked by Buy paint')
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Water the ferns', plannedOn: TODAY }, 'add-ferns')
    const ferns = idOf(h, 'Water the ferns')
    setAside(h, ferns)
    h.save(dayId(TODAY), d => [...d, taskRow('wf', ferns, 'Water the ferns', 'plan', TODAY)], at(6))
    h.save(dayId(TODAY), d => [...d, taskRow('pb2', taskOf('pb'), 'Pack the bag', 'plan', TODAY)], at(7))
    // By hand: no command makes a to-do whose only row is on a template, or one with no row anywhere.
    handMadeTask(h, { id: taskOf('tidy'), title: 'Tidy the desk' })
    h.run({ type: 'create-template', title: 'My day', pageId: 'tpl-day', dayPage: true }, 'make-day-template')
    setDocument(h, 'tpl-day', d => [...d, taskRow('tidy-row', taskOf('tidy'), 'Tidy the desk', 'plan', '')])
    handMadeTask(h, { id: taskOf('plants'), title: 'Water the plants', paused: true, deadlineOn: '2026-11-30' })
    handMadeTask(h, { id: taskOf('passport'), title: 'Renew the passport', attentionOn: '2026-11-29', deadlineOn: '2026-12-01' })
    for (const [title, date] of [['Pay the rent', '2026-11-28'], ['Book the hotel', '2026-11-29']] as const) {
      h.day(date)
      h.run({ type: 'add-task', pageId: dayId(date), title, plannedOn: date, attentionOn: date, deadlineOn: date })
    }
    h.run({ type: 'add-task', pageId: dayId(TOMORROW), title: 'File the taxes', plannedOn: TOMORROW, deadlineOn: '2026-11-24' })
    // Two cancelled to-dos, each added last so the orders above stand. Open leaves out a set-aside to-do, so `Cancel the gym`
    // (set aside) proves Today, Upcoming and Not today, and `Cancel the class` (not set aside, due in the window) proves Open too.
    const listedIn = (title: string) => taskViews.filter(v => taskListSections(forBrowser(h.ws), TODAY, v, []).sections.some(x => x.rows.some(r => r.words === title)))
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Cancel the gym', plannedOn: TODAY, deadlineOn: '2026-11-30' }, 'add-gym')
    const gym = idOf(h, 'Cancel the gym')
    setAside(h, gym)
    h.save(dayId(TODAY), d => [...d, taskRow('gym-row', gym, 'Cancel the gym', 'plan', TODAY)], at(9))
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Cancel the class', plannedOn: TODAY, deadlineOn: '2026-11-30' }, 'add-class')
    const lesson = idOf(h, 'Cancel the class')
    expect('tasks: Cancel the gym while open', listedIn('Cancel the gym'), ['today', 'upcoming', 'paused'])
    expect('tasks: Cancel the class while open', listedIn('Cancel the class'), ['today', 'upcoming', 'open'])
    h.run({ type: 'task-status', taskId: gym, status: 'cancelled', today: TODAY })
    h.run({ type: 'task-status', taskId: lesson, status: 'cancelled', today: TODAY })
    expect('tasks: Cancel the gym once cancelled', listedIn('Cancel the gym'), [])
    expect('tasks: Cancel the class once cancelled', listedIn('Cancel the class'), [])
    return h
  }
  // ---- lists.json
  {
    type Held = string[]
    const cases: unknown[] = []
    const listCase = (name: string, ws: Workspace, view: TaskView, held: Held, check: (r: ReturnType<typeof taskListSections>) => void) => {
      const result = taskListSections(ws, TODAY, view, held)
      check(result)
      cases.push({ name, workspace: ws, today: TODAY, view, held, sections: result.sections, empty: result.empty })
    }
    const rowsOf = (r: ReturnType<typeof taskListSections>) => r.sections.flatMap(s => s.rows)
    const words = (r: ReturnType<typeof taskListSections>) => rowsOf(r).map(x => x.words)
    const tasks = tasksWorld()
    const world = forBrowser(tasks.ws)

    listCase('today-in-document-order', world, 'today', [], r => {
      expect('tasks/lists today-in-document-order: the rows', rowsOf(r).map(x => [x.words, x.depth]), [['Pack the bag', 0], ['Buy sunscreen', 1], ['Call the bank', 0], ['Take out the bins', 0], ['Water the ferns', 0]])
      const row = (w: string) => rowsOf(r).find(x => x.words === w)!
      expect('tasks/lists today-in-document-order: tags', [row('Call the bank').tag, row('Pack the bag').tag], ['Due today', null])
      expect('tasks/lists today-in-document-order: repeat', [row('Take out the bins').repeat, row('Call the bank').repeat], ['Repeats every week', null])
      expect('tasks/lists today-in-document-order: set aside', row('Water the ferns').setAside, false)
      expect('tasks/lists today-in-document-order: one section, no title', r.sections.map(s => [s.date, s.title]), [[null, null]])
    })
    listCase('open-in-workspace-order', world, 'open', [], r => {
      expect('tasks/lists open-in-workspace-order', rowsOf(r).map(x => [x.words, x.depth, x.parent, x.tag, x.blockedBy]), [
        ['Read a chapter', 0, null, null, null], ['Sort the boxes', 0, 'Clean the garage', null, null], ['Pack the bag', 0, null, null, null], ['Buy sunscreen', 1, null, null, null],
        ['Call the bank', 0, null, 'Due today', null], ['Take out the bins', 0, null, null, null], ['Fix the bike', 0, null, 'Unscheduled', null],
        ['Paint the fence', 0, null, 'Unscheduled', 'Blocked by Buy paint'], ['Buy paint', 0, null, 'Unscheduled', null], ['Tidy the desk', 0, null, 'Unscheduled', null],
        ['Renew the passport', 0, null, 'Start Sun · Due Tue', null],
      ])
    })
    listCase('not-today', world, 'paused', [], r => {
      expect('tasks/lists not-today', rowsOf(r).map(x => [x.words, x.tag, x.setAside]), [['Water the ferns', null, true], ['Water the plants', 'Due Mon', true]])
    })
    listCase('upcoming', world, 'upcoming', [], r => {
      expect('tasks/lists upcoming: the dates', r.sections.map(s => s.title), ['Fri, Nov 27', 'Sat, Nov 28', 'Sun, Nov 29', 'Mon, Nov 30', 'Tue, Dec 1'])
      expect('tasks/lists upcoming: the rows', r.sections.map(s => s.rows.map(x => [x.words, x.depth, x.tag, x.passed, x.setAside])), [
        [['Book the flights', 0, 'Do', false, false], ['Choose seats', 1, 'Do', false, false], ['File the taxes', 0, 'Do', true, false]],
        [['Pay the rent', 0, 'Do · Due · Start', false, false]],
        // The hand-made to-do is created on 2026-11-01, before the one add-task makes today, and the web sorts by createdOn first.
        [['Renew the passport', 0, 'Start', false, false], ['Book the hotel', 0, 'Do · Start · Due', false, false]],
        [['Water the plants', 0, 'Due', false, true]],
        [['Renew the passport', 0, 'Due', false, false]],
      ])
    })
    {
      // No server: the ids and `createdOn` are chosen. Every to-do is open and due on the same day, so the order is the order of the ids.
      const ids = ['a-1', 'a.1', 'a:1', 'A-1', 'a1', 'editor-task:n1', 'editor-task:n10', 'editor-task:n2']
      const ws = forBrowser({ ...createEmptyWorkspace(), tasks: [...ids.map(id => aTask({ id, title: id, deadlineOn: '2026-11-30' })), aTask({ id: 'b', title: 'b', deadlineOn: '2026-11-30', createdOn: 'someday' })] })
      listCase('upcoming-order-by-created-on-then-id', ws, 'upcoming', [], r => {
        const order = rowsOf(r).map(x => x.words)
        if (r.sections.length !== 1) throw new Error('tasks/lists upcoming-order: one section expected')
        const codeUnits = [...ids].sort()
        if (JSON.stringify(order.slice(0, ids.length)) === JSON.stringify(codeUnits)) throw new Error('tasks/lists upcoming-order: the case cannot tell localeCompare from the code unit order')
        expect('tasks/lists upcoming-order: the one created later is last', order.at(-1), 'b')
        expect('tasks/lists upcoming-order: every id once', [...order].sort(), [...ids, 'b'].sort())
      })
    }
    listCase('today-page-with-an-empty-trash-stamp', { ...world, pages: world.pages.map(p => (p.id === dayId(TODAY) ? { ...p, trashedAt: '' } : p)) }, 'today', [], r => {
      expect('tasks/lists today-page-with-an-empty-trash-stamp', words(r), words(taskListSections(world, TODAY, 'today', [])))
    })
    {
      const h = tasksWorld()
      h.run({ type: 'delete-page', pageId: dayId(TODAY), at: stamped(8) }, 'trash-today')
      listCase('today-page-in-trash', forBrowser(h.ws), 'today', [], r => {
        expect('tasks/lists today-page-in-trash', [r.sections, r.empty], [[], 'Nothing planned for today.'])
      })
    }
    {
      const h = tasksWorld()
      const id = taskOf('rc')
      h.run({ type: 'task-status', taskId: id, status: 'done', today: TODAY })
      listCase('a-held-done-to-do-is-still-listed', forBrowser(h.ws), 'open', [id], r => {
        const row = rowsOf(r).find(x => x.words === 'Read a chapter')
        expect('tasks/lists a-held-done-to-do-is-still-listed', [Boolean(row), row?.repeat], [true, null])
        expect('tasks/lists a-held-done-to-do-is-still-listed: without the hold', words(taskListSections(forBrowser(h.ws), TODAY, 'open', [])).includes('Read a chapter'), false)
      })
    }
    {
      // A to-do that repeats: held and done it shows no repeat mark; held and still open (its twin) it does.
      const id = taskOf('tb')
      const h = tasksWorld()
      const twin = forBrowser(h.ws)
      listCase('a-held-open-repeating-to-do-keeps-its-mark', twin, 'open', [id], r => {
        const row = rowsOf(r).find(x => x.words === 'Take out the bins')
        expect('tasks/lists a-held-open-repeating-to-do-keeps-its-mark', [Boolean(row), row?.repeat], [true, 'Repeats every week'])
      })
      // Done, the repeat has moved to its successor to-do, so the mark is absent because the repeat left this to-do (what the web shows); the composer's own done branch is not what this case exercises.
      h.run({ type: 'task-status', taskId: id, status: 'done', today: TODAY })
      const doneWs = forBrowser(h.ws)
      listCase('a-held-done-repeating-to-do-shows-no-mark', doneWs, 'open', [id], r => {
        const row = rowsOf(r).find(x => x.words === 'Take out the bins' && x.taskId === id)
        expect('tasks/lists a-held-done-repeating-to-do-shows-no-mark', [Boolean(row), row?.repeat], [true, null])
      })
    }
    {
      const alone = forBrowser(rowsWorld().ws)
      listCase('nothing-upcoming', alone, 'upcoming', [], r => expect('tasks/lists nothing-upcoming', [r.sections, r.empty], [[], 'Nothing planned, starting or due after today.']))
      listCase('nothing-set-aside', alone, 'paused', [], r => expect('tasks/lists nothing-set-aside', [r.sections, r.empty], [[], 'Nothing set aside.']))
    }
    {
      // A row's third group (slice 1e.3a): a to-do that repeats, one that does not, one with no words that repeats (given
      // its repeat while it had words, then saved blank, as the editor does), and a blocker on a day page and one on a document.
      const h = rowsWorld()
      saveRows(h, TODAY, plan('wd', 'Water daily'), plan('pl', 'Plain'), plan('bk', 'Soon blank'), plan('hs', 'Hang the shelf'), plan('ot', 'Order tiles'))
      errands(h); errandRows(h, ['bp', 'Buy paint'])
      const daily = { every: 'day', interval: 1, from: 'schedule' } as const
      for (const id of ['wd', 'bk']) h.run({ type: 'set-todo-repeat', taskId: taskOf(id), repeat: daily, today: TODAY, at: stamped(3) })
      h.save(dayId(TODAY), d => d.map(n => (n.id === 'bk' ? { ...n, content: [text('  ')] } : n)), at(4))
      h.run({ type: 'link-tasks', taskId: taskOf('hs'), add: [taskOf('ot'), taskOf('bp')], remove: [], at: stamped(5) })
      const ws = forBrowser(h.ws)
      expect('tasks/lists the-third-group: the blank to-do repeats', [ws.tasks.find(t => t.id === taskOf('bk'))?.title, repeatsIn(ws).has(taskOf('bk'))], ['  ', true])
      listCase('the-third-group', ws, 'today', [], r => {
        const row = (w: string) => rowsOf(r).find(x => x.words === w)!
        expect('tasks/lists the-third-group: the rows, the blank one absent', words(r), ['Water daily', 'Plain', 'Hang the shelf', 'Order tiles'])
        expect('tasks/lists the-third-group: Repeat…', [row('Water daily').repeatLabel, row('Plain').repeatLabel], ['Repeat · Every day…', 'Repeat…'])
        expect('tasks/lists the-third-group: Blocked by…', [row('Hang the shelf').blockedByLabel, row('Plain').blockedByLabel], ['Blocked by 2…', 'Blocked by…'])
        expect('tasks/lists the-third-group: the blockers in link order, each with its line', row('Hang the shelf').blockers, [
          { taskId: taskOf('ot'), words: 'Order tiles', line: { pageId: dayId(TODAY), lineId: 'ot' } },
          { taskId: taskOf('bp'), words: 'Buy paint', line: { pageId: 'errands', lineId: 'bp' } },
        ])
        expect('tasks/lists the-third-group: the menu group', listRowThirdGroup({ blockedByLabel: row('Hang the shelf').blockedByLabel, repeatLabel: row('Hang the shelf').repeatLabel }),
          { items: [{ label: 'Blocked by 2…', intent: 'blockers' }, { label: 'Repeat…', intent: 'repeat' }] })
      })
    }
    for (const view of taskViews) {
      const listed = taskListSections(world, TODAY, view, []).sections.flatMap(x => x.rows.map(y => y.words))
      for (const title of ['Cancel the gym', 'Cancel the class']) if (listed.includes(title)) throw new Error(`tasks/lists: ${title} is cancelled and listed in ${view}`)
    }
    expect('tasks/lists: the cases', cases.length, 13)
    put('tasks/lists.json', cases)
  }

  // ---- tree.json
  {
    const cases: unknown[] = []
    const treeCase = (name: string, h: World, ids: string[], wanted?: [id: string, depth: number, outsideParent: string | null][], extra: Record<string, unknown> = {}) => {
      const ws = forBrowser(h.ws)
      const rows = asTaskTree(ids, id => id, taskAncestry(ws)).map(r => ({ id: r.item, depth: r.depth, outsideParent: r.outsideParent }))
      if (wanted) expect(`tasks/tree ${name}`, rows.map(r => [r.id, r.depth, r.outsideParent]), wanted)
      cases.push({ name, workspace: ws, ids, rows, ...extra })
    }
    const P = taskOf('p'), Q = taskOf('q'), C = taskOf('c'), G = taskOf('g')
    const onToday = (...rows: EditorNode[]) => { const h = rowsWorld(); h.save(dayId(TODAY), d => [...d, ...rows], at(1)); return h }
    {
      const h = onToday(todo('p', 'Clean the garage', 'plan', TODAY, [todo('c', 'Sort the boxes', 'plan', TODAY)]))
      treeCase('parent-and-child-listed', h, [P, C], [[P, 0, null], [C, 1, null]])
    }
    {
      const h = onToday(todo('g', 'Plan the move', 'plan', TODAY, [todo('p', 'Clean the garage', 'plan', TODAY, [todo('c', 'Sort the boxes', 'plan', TODAY)])]))
      treeCase('grandparent-listed-parent-not', h, [G, C], [[G, 0, null], [C, 1, null]])
      treeCase('no-listed-ancestor', h, [C], [[C, 0, P]])
    }
    {
      // The shape of tests/evidence/ratchet-b28/cycle.ts: A over B yesterday, B over A today, A planned today, B planned yesterday.
      const h = harness()
      const A = taskOf('a'), B = taskOf('b')
      h.day(YESTERDAY)
      h.save(dayId(YESTERDAY), d => [...d, todo('a', 'Clean the garage', 'plan', YESTERDAY, [todo('b', 'Sort the boxes', 'plan', YESTERDAY)])], at(1))
      h.day(TODAY)
      h.save(dayId(TODAY), d => [...d, taskRow('tb', B, 'Sort the boxes', 'reference', '', [taskRow('ta', A, 'Clean the garage', 'plan', TODAY)])], at(2))
      expect('tasks/tree a-loop-across-two-pages: planned', [plannedOn(h.ws, A), plannedOn(h.ws, B)], [TODAY, YESTERDAY])
      treeCase('a-loop-across-two-pages', h, [A, B])
    }
    {
      // C is nested under P where it is planned, and under Q on a newer day page that holds only a reference row.
      const h = harness()
      h.day('2026-11-24'); h.day(YESTERDAY)
      h.save(dayId('2026-11-24'), d => [...d, todo('p', 'Clean the garage', 'plan', '2026-11-24', [todo('c', 'Sort the boxes', 'plan', '2026-11-24')])], at(1))
      h.save(dayId(YESTERDAY), d => [...d, todo('q', 'Plan the move', 'plan', YESTERDAY, [taskRow('cr', C, 'Sort the boxes', 'reference', '')])], at(2))
      treeCase('rows-on-two-pages-the-planned-days-page-wins', h, [C], [[C, 0, P]])
    }
    {
      // C has no plan row on a day page: its newest day page, here yesterday's, wins over the older one.
      const h = harness()
      errands(h); errandRows(h, ['c', 'Sort the boxes'])
      h.day('2026-11-24'); h.day(YESTERDAY)
      h.save(dayId('2026-11-24'), d => [...d, todo('p', 'Clean the garage', 'plan', '2026-11-24', [taskRow('c1', C, 'Sort the boxes', 'reference', '')])], at(1))
      h.save(dayId(YESTERDAY), d => [...d, todo('q', 'Plan the move', 'plan', YESTERDAY, [taskRow('c2', C, 'Sort the boxes', 'reference', '')])], at(2))
      expect('tasks/tree rows-on-two-pages-the-newest-day-page-wins: planned', plannedOn(h.ws, C), null)
      treeCase('rows-on-two-pages-the-newest-day-page-wins', h, [C], [[C, 0, Q]])
    }
    {
      // C is planned on no day page and held by no day page: the first page that holds it wins.
      const h = harness()
      h.run({ type: 'create-document', title: 'Errands', body: '', pageId: 'errands' }, 'make-errands')
      h.save('errands', d => [...d, todo('p', 'Clean the garage', 'plan', '', [todo('c', 'Sort the boxes', 'plan', '')])], at(1))
      h.run({ type: 'create-document', title: 'Notes', body: '', pageId: 'notes' }, 'make-notes')
      h.save('notes', d => [...d, todo('q', 'Plan the move', 'plan', '', [taskRow('c2', C, 'Sort the boxes', 'reference', '')])], at(2))
      treeCase('rows-on-two-pages-the-first-page-wins', h, [C], [[C, 0, P]])
    }
    {
      // A template holds a row: no command makes a to-do whose only rows are there, so the two to-dos are made by hand.
      const h = harness()
      handMadeTask(h, { id: P, title: 'Clean the garage' }); handMadeTask(h, { id: C, title: 'Sort the boxes' })
      h.run({ type: 'create-template', title: 'My day', pageId: 'tpl-day', dayPage: true }, 'make-day-template')
      setDocument(h, 'tpl-day', d => [...d, taskRow('tp', P, 'Clean the garage', 'plan', '', [taskRow('tc', C, 'Sort the boxes', 'plan', '')])])
      treeCase('under-a-row-on-the-day-template', h, [C], [[C, 0, P]])
    }
    {
      // A database's row template is a page of type `template` whose parentId names the database (day-template.ts); no command here makes one.
      const h = harness()
      handMadeTask(h, { id: P, title: 'Clean the garage' }); handMadeTask(h, { id: C, title: 'Sort the boxes' })
      const document = JSON.stringify([taskRow('tp', P, 'Clean the garage', 'plan', '', [taskRow('tc', C, 'Sort the boxes', 'plan', '')])])
      h.ws.pages.push({ id: 'row-template', type: 'template', date: null, title: 'A row', parentId: rowTemplateTarget('db-1'), document })
      treeCase('under-a-row-on-a-rows-template', h, [C], [[C, 0, P]])
    }
    {
      const h = onToday(todo('p', 'Clean the garage', 'plan', TODAY, [{ ...para('line', text('A note')), children: [todo('c', 'Sort the boxes', 'plan', TODAY)] }]))
      treeCase('under-a-line-that-is-no-to-do', h, [P, C], [[P, 0, null], [C, 1, null]])
    }
    {
      // Not reachable from the server, which makes one page a day: the second page is pushed in by hand.
      const h = harness()
      const date = '2026-11-24'
      errands(h); errandRows(h, ['c', 'Sort the boxes'])
      handMadeTask(h, { id: Q, title: 'Plan the move' })
      h.day(date)
      h.save(dayId(date), d => [...d, todo('p', 'Clean the garage', 'plan', date, [taskRow('c1', C, 'Sort the boxes', 'reference', '')])], at(1))
      const first = h.page(dayId(date))
      const secondId = `${dayId(date)}:second`
      h.ws.pages.push({ ...first, id: secondId, document: JSON.stringify([taskRow('q', Q, 'Plan the move', 'plan', date, [taskRow('c2', C, 'Sort the boxes', 'reference', '')])]) })
      const ws = forBrowser(h.ws)
      if (ws.pages.filter(p => p.type === 'daily' && p.date === date && !p.trashedAt).length !== 2) throw new Error('tasks/tree two-day-pages-of-one-date: two live pages of the date expected')
      expect('tasks/tree two-day-pages-of-one-date: planned', plannedOn(ws, C), null)
      const parent = taskAncestry(ws).get(C)?.parents[0]
      const chosen = parent === P ? first.id : parent === Q ? secondId : null
      if (!chosen) throw new Error('tasks/tree two-day-pages-of-one-date: C has no parent')
      treeCase('two-day-pages-of-one-date', h, [P, Q, C], undefined, { chosen })
    }
    expect('tasks/tree: the cases', cases.length, 11)
    put('tasks/tree.json', cases)
  }

  // ---- menus.json
  {
    const cases: unknown[] = []
    for (const paused of [false, true]) for (const plannedToday of [false, true]) for (let n = 0; n < 7; n++) {
      const today = addDays('2026-11-23', n)
      const groups = listRowMenu({ paused, plannedToday, today })
      // The web's own Another day items (task-row.tsx's anotherDayItems), which the screen drew before listRowMenu.
      expect(`tasks/menus ${today}: the days`, groups[1]!.items.map(i => i.label), [...anotherDayOptions(today).map(o => `${o.label} · ${shortLabel(o.date)}`), 'Pick date…'])
      cases.push({ paused, plannedToday, today, groups })
    }
    const thursday = (paused: boolean, plannedToday: boolean) => cases.find((c: any) => c.paused === paused && c.plannedToday === plannedToday && c.today === TODAY) as any
    const another = { title: 'Another day', items: [
      { label: 'Tomorrow · Fri 11/27', intent: { kind: 'plan', date: '2026-11-27' } }, { label: 'This weekend · Sat 11/28', intent: { kind: 'plan', date: '2026-11-28' } },
      { label: 'Next week · Mon 11/30', intent: { kind: 'plan', date: '2026-11-30' } }, { label: 'Pick date…', intent: { kind: 'pick' } }] }
    expect('tasks/menus: not paused, not planned today', thursday(false, false).groups, [{ items: [{ label: 'Plan today', intent: { kind: 'plan', date: TODAY } }] }, another])
    expect('tasks/menus: paused', thursday(true, false).groups, [{ items: [{ label: 'Bring back to today', intent: { kind: 'plan', date: TODAY } }] }, another])
    expect('tasks/menus: planned today', [thursday(false, true).groups[0], thursday(true, true).groups[0]], [{ items: [{ label: 'Not today', intent: { kind: 'not-today' } }] }, { items: [{ label: 'Not today', intent: { kind: 'not-today' } }] }])
    // By hand from the rule: This weekend is offered only Monday to Thursday, and never two options for one date (Sunday's Next week is tomorrow, so it is not offered twice).
    const on = (today: string) => (cases.find((c: any) => !c.paused && !c.plannedToday && c.today === today) as any).groups[1].items
    expect('tasks/menus: Friday', on('2026-11-27'), [
      { label: 'Tomorrow · Sat 11/28', intent: { kind: 'plan', date: '2026-11-28' } }, { label: 'Next week · Mon 11/30', intent: { kind: 'plan', date: '2026-11-30' } }, { label: 'Pick date…', intent: { kind: 'pick' } }])
    expect('tasks/menus: Sunday', on('2026-11-29'), [
      { label: 'Tomorrow · Mon 11/30', intent: { kind: 'plan', date: '2026-11-30' } }, { label: 'Pick date…', intent: { kind: 'pick' } }])
    expect('tasks/menus: the cases', cases.length, 28)
    put('tasks/menus.json', cases)
  }

  // ---- words.json
  {
    const T = TODAY
    const upcoming = ([[['do'], null], [['do', 'start', 'due'], '2026-11-28'], [['do', 'start', 'due'], '2026-11-29'], [['start', 'due'], '2026-11-24'], [['start'], null]] as const)
      .map(([kinds, deadlineOn]) => [kinds, deadlineOn, T, upcomingLabel({ deadlineOn }, kinds, T)])
    expect('tasks/words: upcoming', upcoming.map(u => u[3]), ['Do', 'Do · Due · Start', 'Do · Start · Due', 'Due · Start', 'Start'])
    const titles = ['Buy paint', 'Clean the garage', '']
    const words = {
      views: taskViews.map(v => [v, viewLabels[v]]),
      empty: taskViews.map(v => [v, emptySentences[v]]),
      loading: loadingWords,
      upcoming,
      markDone: titles.map(t => [t, markDoneLabel(t)]),
      actions: titles.map(t => [t, actionsLabel(t)]),
      parentLine: ['Clean the garage', '  ', ''].map(t => [t, parentLine(t)]),
    }
    expect('tasks/words: the views', words.views, [['today', 'Today'], ['upcoming', 'Upcoming'], ['open', 'Open'], ['paused', 'Not today']])
    expect('tasks/words: the empty sentences', words.empty.map(e => e[1]), ['Nothing planned for today.', 'Nothing planned, starting or due after today.', 'No open tasks.', 'Nothing set aside.'])
    expect('tasks/words: loading', words.loading, 'Loading tasks…')
    expect('tasks/words: mark done and actions', [words.markDone[0], words.actions[0]], [['Buy paint', 'Mark Buy paint done'], ['Buy paint', 'Actions for Buy paint']])
    expect('tasks/words: parent line', words.parentLine, [['Clean the garage', '↳ Clean the garage'], ['  ', null], ['', null]])
    put('tasks/words.json', words)
  }

  // ---- collation.json
  {
    const printable = Array.from({ length: 95 }, (_, i) => String.fromCharCode(0x20 + i))
    const order = [...printable].sort((a, b) => a.localeCompare(b, 'en-US'))
    const forms = ['a-1', 'a.1', 'a:1', 'A-1', 'a1', 'A1', 'aa', 'Ab', 'b', 'editor-task:n1', 'editor-task:n10', 'editor-task:n2', '2026-11-01', 'someday', '']
    const pairs = forms.flatMap(a => forms.map(b => [a, b, Math.sign(a.localeCompare(b, 'en-US'))]))
    expect('tasks/collation: the characters', order.length, 95)
    put('tasks/collation.json', { order, pairs })
  }

  // ---- actions/<name>.json: the Tasks screen's Plan today and Another day as the server takes them, planOnAction's with no `from`.
  {
    const tasksAction = (name: string, id: string, date: string) => {
      const h = tasksWorld()
      const before = forBrowser(h.ws)
      const action = planOnAction(id, date, TODAY)
      const result = applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action })
      const after = forBrowser(result.workspace)
      if (after.undo?.operationId !== `cmd-${name}`) throw new Error(`tasks/actions ${name}: the Undo marker is not what the command leaves`)
      expect(`tasks/actions ${name}: planned`, plannedOn(after, id), date)
      put(`tasks/actions/${name}.json`, { before, taskId: id, today: TODAY, action, receipt: result.receipt, after, notice: planOnNotice(date, TODAY) })
      return { before, after }
    }
    {
      const id = taskOf('rc')
      const { before, after } = tasksAction('plan-today-from-tasks', id, TODAY)
      expect('tasks/actions plan-today-from-tasks: planned before', plannedOn(before, id), YESTERDAY)
      expect('tasks/actions plan-today-from-tasks: the notice', planOnNotice(TODAY, TODAY), 'On today')
      expect('tasks/actions plan-today-from-tasks: listed in Today', taskListSections(after, TODAY, 'today', []).sections.flatMap(s => s.rows.map(r => r.words)).includes('Read a chapter'), true)
    }
    {
      // History: no `from` is sent, so the server leaves the row on today's page (workspace.ts planOn) and the web's Today keeps listing it.
      const id = taskOf('pb'), later = '2026-11-30'
      const { before, after } = tasksAction('another-day-for-a-to-do-planned-today', id, later)
      const titles = (ws: Workspace, view: TaskView) => taskListSections(ws, TODAY, view, []).sections.flatMap(s => s.rows.map(r => r.words))
      expect('tasks/actions another-day: planned before', plannedOn(before, id), TODAY)
      expect('tasks/actions another-day: still in Today', titles(after, 'today').includes('Pack the bag'), true)
      expect('tasks/actions another-day: out of Open', titles(after, 'open').includes('Pack the bag'), false)
      const upcoming = taskListSections(after, TODAY, 'upcoming', []).sections.find(s => s.date === later)
      expect('tasks/actions another-day: in Upcoming under the day', upcoming?.rows.filter(r => r.words === 'Pack the bag').map(r => r.tag), ['Do'])
      expect('tasks/actions another-day: the notice', planOnNotice(later, TODAY), 'Moved to Mon 11/30')
    }
  }
}

// ---- the repeat editor and the blocker picker --------------------------------------------------------------------------
// What a to-do's repeat editor and its blocker picker decide (docs/design/native-phase-1.md §17.5, §17.6), made by running
// the web's own functions (src/components/todo-repeat-view.ts, repeat-words.ts, blockers-view.ts, property-values.ts) and
// the server's own commands. Today is Thu 2026-11-26 unless a case says otherwise. Every value is the web's answer, held to
// a literal. repeats/editor.json, repeats/fields.json, repeats/next.json, repeats/actions/<name>.json, blockers/picker.json,
// blockers/search.json, blockers/change.json, blockers/actions/<name>.json
{
  /** A repeat written by hand: weekly from its own day, today. */
  const handRepeat = (over: Partial<TodoRepeat> = {}): TodoRepeat =>
    ({ id: 'r1', taskId: 't1', slot: TODAY, start: TODAY, every: 'week', interval: 1, from: 'schedule', createdAt: '2026-11-20T09:00:00.000Z', ...over })
  const from = (day: string) => ({ slot: day, start: day })
  const weekly = handRepeat()
  const monThu = handRepeat({ weekdays: [1, 4] })
  const rule = (every: TodoRepeat['every'], interval = 1, rest: Partial<TodoRepeatRule> = {}): TodoRepeatRule => ({ every, interval, from: 'schedule', ...rest })
  const at = '2026-11-26T18:04:05.123Z'

  // ---- repeats/editor.json: ruleAfter, `rule` absent for nothing, null for off.
  {
    const cases: unknown[] = []
    const editorCase = (name: string, repeat: TodoRepeat | null, edit: RepeatEdit, wanted: TodoRepeatRule | null | undefined) => {
      const sent = ruleAfter(repeat ?? undefined, edit, TODAY)
      expect(`repeats/editor ${name}`, sent === undefined ? 'nothing' : sent, wanted === undefined ? 'nothing' : wanted)
      cases.push({ name, repeat, edit, today: TODAY, ...(sent === undefined ? {} : { rule: sent }) })
    }
    const stored = handRepeat({ until: '2027-02-01' })
    editorCase('off-to-daily', null, { field: 'every', value: 'day' }, rule('day'))
    editorCase('off-and-an-interval', null, { field: 'interval', value: 2 }, undefined)
    editorCase('to-off', weekly, { field: 'every', value: 'off' }, null)
    editorCase('to-monthly-drops-weekdays', monThu, { field: 'every', value: 'month' }, rule('month'))
    editorCase('the-same-every', weekly, { field: 'every', value: 'week' }, undefined)
    editorCase('interval-2', weekly, { field: 'interval', value: 2 }, rule('week', 2))
    editorCase('interval-999', weekly, { field: 'interval', value: 999 }, rule('week', 999))
    editorCase('interval-0', weekly, { field: 'interval', value: 0 }, undefined)
    editorCase('interval-1000', weekly, { field: 'interval', value: 1000 }, undefined)
    editorCase('interval-2.5', weekly, { field: 'interval', value: 2.5 }, undefined)
    editorCase('weekdays-mon-thu', weekly, { field: 'weekdays', value: [4, 1, 1] }, rule('week', 1, { weekdays: [1, 4] }))
    editorCase('weekdays-the-slots-own-alone', monThu, { field: 'weekdays', value: [4] }, rule('week'))
    editorCase('weekdays-none', weekly, { field: 'weekdays', value: [] }, undefined)
    editorCase('weekdays-on-a-daily', handRepeat({ every: 'day' }), { field: 'weekdays', value: [1, 4] }, undefined)
    editorCase('weekdays-from-when-done', handRepeat({ from: 'done' }), { field: 'weekdays', value: [1, 4] }, undefined)
    editorCase('from-done-drops-weekdays', monThu, { field: 'from', value: 'done' }, rule('week', 1, { from: 'done' }))
    editorCase('ends-on-a-date', weekly, { field: 'ends', value: 'date' }, rule('week', 1, { until: '2026-12-24' }))
    editorCase('ends-on-a-date-slot-after-today', handRepeat(from('2026-12-10')), { field: 'ends', value: 'date' }, rule('week', 1, { until: '2027-01-07' }))
    editorCase('ends-on-a-date-keeps-a-stored-end', stored, { field: 'ends', value: 'date' }, undefined)
    editorCase('ends-never', stored, { field: 'ends', value: 'never' }, rule('week'))
    editorCase('until-a-day', weekly, { field: 'until', value: '2027-01-15' }, rule('week', 1, { until: '2027-01-15' }))
    editorCase('until-before-a-later-slot', handRepeat(from('2026-12-10')), { field: 'until', value: '2026-12-01' }, undefined)
    editorCase('until-before-today', handRepeat(from('2026-11-20')), { field: 'until', value: '2026-11-25' }, undefined)
    editorCase('until-today', handRepeat(from('2026-11-20')), { field: 'until', value: '2026-11-26' }, rule('week', 1, { until: '2026-11-26' }))
    expect('repeats/editor: the cases', cases.length, 24)
    put('repeats/editor.json', cases)
  }

  // ---- repeats/fields.json: repeatFields, and the week's days in the order the editor draws them.
  {
    const cases: { repeat: TodoRepeat | null; weekStart: WeekStart; fields: ReturnType<typeof repeatFields>; weekOrder: number[] }[] = []
    for (const repeat of [null, weekly, handRepeat({ from: 'done' }), handRepeat({ every: 'month', until: '2027-01-31' })]) {
      for (const weekStart of [0, 1] as const) cases.push({ repeat, weekStart, fields: repeatFields(repeat ?? undefined), weekOrder: inWeekOrder([0, 1, 2, 3, 4, 5, 6], weekStart) })
    }
    expect('repeats/fields: none', cases[0]!.fields, { every: 'off', interval: 1, showWeekdays: false, from: 'schedule', ends: 'never', until: '' })
    expect('repeats/fields: weekly from its day shows the weekdays', cases[2]!.fields.showWeekdays, true)
    expect("repeats/fields: weekly from when it's done shows none", cases[4]!.fields.showWeekdays, false)
    expect('repeats/fields: monthly with an end', cases[6]!.fields, { every: 'month', interval: 1, showWeekdays: false, from: 'schedule', ends: 'date', until: '2027-01-31' })
    expect('repeats/fields: the week orders', [cases[0]!.weekOrder, cases[1]!.weekOrder], [[0, 1, 2, 3, 4, 5, 6], [1, 2, 3, 4, 5, 6, 0]])
    expect('repeats/fields: the cases', cases.length, 8)
    put('repeats/fields.json', cases)
  }

  // ---- repeats/next.json: nextLine, the editor's last line.
  {
    const cases: { name: string; repeat: TodoRepeat; today: string; weekStart: WeekStart; line: string }[] = []
    const nextCase = (name: string, repeat: TodoRepeat, today: string, weekStart: WeekStart, wanted: string) => {
      const line = nextLine(repeat, today, weekStart)
      expect(`repeats/next ${name}`, line, wanted)
      cases.push({ name, repeat, today, weekStart, line })
    }
    const twoWeeks = handRepeat({ slot: '2026-11-23', start: '2026-11-22', interval: 2, weekdays: [0, 1] })
    nextCase('daily', handRepeat({ every: 'day' }), TODAY, 0, 'Next Fri, Nov 27')
    nextCase('weekly-mon-thu-week-start-sunday', monThu, TODAY, 0, 'Next Mon, Nov 30')
    nextCase('weekly-mon-thu-week-start-monday', monThu, TODAY, 1, 'Next Mon, Nov 30')
    nextCase('every-2-weeks-sun-mon-week-start-sunday', twoWeeks, '2026-11-23', 0, 'Next Sun, Dec 6')
    nextCase('every-2-weeks-sun-mon-week-start-monday', twoWeeks, '2026-11-23', 1, 'Next Mon, Nov 30')
    nextCase('every-2-weeks-across-a-week-boundary', handRepeat({ interval: 2, weekdays: [1, 4] }), TODAY, 0, 'Next Mon, Dec 7')
    nextCase('monthly-from-the-31st-across-february', handRepeat({ ...from('2027-01-31'), every: 'month' }), '2027-01-31', 0, 'Next Sun, Feb 28')
    nextCase('yearly-from-feb-29', handRepeat({ ...from('2028-02-29'), every: 'year' }), '2028-02-29', 0, 'Next Wed, Feb 28, 2029')
    nextCase('from-when-its-done', handRepeat({ every: 'day', interval: 3, from: 'done' }), TODAY, 0, 'Next Sun, Nov 29 if done today')
    nextCase('finished-early', handRepeat({ ...from('2026-12-03'), every: 'day', interval: 3, from: 'done' }), TODAY, 0, 'Next Sun, Dec 6 if done today')
    nextCase('until-reached', handRepeat({ until: '2026-11-30' }), TODAY, 0, 'Ends after this one')
    nextCase('the-next-in-another-year', handRepeat(from('2026-12-30')), '2026-12-30', 0, 'Next Wed, Jan 6, 2027')
    const line = (name: string) => cases.find(c => c.name === name)!.line
    if (line('every-2-weeks-sun-mon-week-start-sunday') === line('every-2-weeks-sun-mon-week-start-monday')) throw new Error('repeats/next: the two week starts must give different lines')
    expect('repeats/next: the cases', cases.length, 12)
    put('repeats/next.json', cases)
  }

  // ---- <area>/actions/<name>.json: a command as the server takes or refuses it, with operation id `cmd-<name>`.
  // `{ before, taskId, today, at, action, receipt, refusal, after }`: `receipt` null, `refusal` the server's message and
  // `after` equal to `before` when refused; otherwise `after` holds the Undo marker.
  const actionCase = (area: string, name: string, h: World, taskId: string, action: Action, wanted: { message: string } | { refusal: string }) => {
    const before = forBrowser(h.ws)
    let receipt: { message: string } | null = null, refusal: string | null = null, after = before
    try {
      const result = applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action })
      h.ws = result.workspace
      after = forBrowser(result.workspace)
      receipt = result.receipt
      if (after.undo?.operationId !== `cmd-${name}`) throw new Error(`${area}/actions ${name}: the Undo marker is not what the command leaves`)
    } catch (e) {
      if (!(e instanceof DomainError)) throw e
      refusal = e.message
    }
    expect(`${area}/actions ${name}`, receipt ? { message: receipt.message } : { refusal }, wanted)
    put(`${area}/actions/${name}.json`, { before, taskId, today: TODAY, at, action, receipt, refusal, after })
    return after
  }
  /** Set aside by Not today on today's page: its only line goes with it. */
  const setAsideWithNoLine = (h: World, taskId: string) => {
    setAside(h, taskId)
    const t = h.ws.tasks.find(x => x.id === taskId)!
    if (!t.paused || h.ws.pages.some(p => flatNodes(pageNodes(p)).some(n => rowTaskId(n) === taskId))) throw new Error(`${t.title} must be set aside with no line`)
  }

  // ---- repeats/actions/<name>.json: set-todo-repeat as the web sends it.
  {
    const id = taskOf('wp')
    const repeatWorld = () => { const h = rowsWorld(); saveRows(h, TODAY, plan('wp', 'Water the plants')); return h }
    const setRepeat = (repeat: TodoRepeatRule | null): Action => ({ type: 'set-todo-repeat', taskId: id, repeat, today: TODAY, at })
    const weeklyRule = ruleAfter(undefined, { field: 'every', value: 'week' }, TODAY)!
    let made = 0
    const repeatAction = (name: string, h: World, action: Action, wanted: { message: string } | { refusal: string }) => { made++; return actionCase('repeats', name, h, id, action, wanted) }
    repeatAction('set-weekly', repeatWorld(), setRepeat(weeklyRule), { message: 'Repeats every week' })
    {
      const after = repeatAction('weekdays-of-the-slots-day-alone-stored-as-none', repeatWorld(), setRepeat({ every: 'week', interval: 1, from: 'schedule', weekdays: [4] }), { message: 'Repeats every week' })
      expect('repeats/actions weekdays-of-the-slots-day-alone-stored-as-none: stored', after.todoRepeats?.map(r => [r.slot, r.weekdays ?? null]), [[TODAY, null]])
    }
    {
      const h = repeatWorld()
      h.run({ type: 'set-todo-repeat', taskId: id, repeat: weeklyRule, today: TODAY, at: stamped(2) })
      const off = ruleAfter(repeatsIn(h.ws).get(id), { field: 'every', value: 'off' }, TODAY)
      expect('repeats/actions off: the editor sends null', off, null)
      const after = repeatAction('off', h, setRepeat(null), { message: 'Repeat off' })
      expect('repeats/actions off: no repeat left', after.todoRepeats ?? null, null)
    }
    {
      const h = repeatWorld()
      h.run({ type: 'task-status', taskId: id, status: 'done', today: TODAY })
      repeatAction('a-done-to-do-refused', h, setRepeat(weeklyRule), { refusal: 'Reopen it first' })
    }
    {
      const h = repeatWorld()
      setAsideWithNoLine(h, id)
      repeatAction('a-set-aside-to-do-with-no-line-accepted', h, setRepeat(weeklyRule), { message: 'Repeats every week' })
    }
    if (made !== 5) throw new Error(`repeats/actions: five cases expected, ${made} made`)
  }

  // ---- blockers/picker.json: blockerPicker, the picker as a client draws it for one to-do.
  {
    const cases: unknown[] = []
    const S = taskOf('hs'), O = taskOf('ot'), M = taskOf('mw')
    /** Today's page with Hang the shelf, the to-do the picker is for, and Order tiles. */
    const base = (...more: EditorNode[]) => { const h = rowsWorld(); saveRows(h, TODAY, plan('hs', 'Hang the shelf'), plan('ot', 'Order tiles'), ...more); return h }
    const link = (h: World, taskId: string, ...add: string[]) => h.run({ type: 'link-tasks', taskId, add, remove: [], at: stamped(5) })
    const withoutRow = (h: World, rowId: string) => h.save(dayId(TODAY), d => d.filter(n => n.id !== rowId), { today: TODAY, at: stamped(6) })
    const retitle = (h: World, pageId: string, rowId: string, words: string) => h.save(pageId, d => d.map(n => (n.id === rowId ? { ...n, content: [text(words)] } : n)), { today: TODAY, at: stamped(7) })
    const oldList = (h: World, ...rows: [id: string, title: string][]) => {
      h.run({ type: 'create-document', title: 'Old list', body: '', pageId: 'old-list' }, 'make-old-list')
      h.save('old-list', d => [...d, ...rows.map(([id, title]) => todo(id, title, 'plan', ''))], { today: TODAY, at: stamped(2) })
    }
    const trashOldList = (h: World) => h.run({ type: 'delete-page', pageId: 'old-list', at: stamped(8) }, 'trash-old-list')
    type Picker = NonNullable<ReturnType<typeof blockerPicker>>
    const pickerCase = (name: string, h: World, check: (p: Picker, ws: Workspace) => void, app?: (p: Picker) => Picker['options']) => {
      const ws = forBrowser(h.ws)
      const picker = blockerPicker(ws, S)
      if (!picker) throw new Error(`blockers/picker ${name}: the to-do must be there`)
      check(picker, ws)
      cases.push({ name, workspace: ws, taskId: S, ...picker, ...(app ? { app: app(picker) } : {}) })
    }
    const words = (p: Picker) => p.options.map(o => o.words)
    const why = (p: Picker) => Object.fromEntries(p.options.filter(o => o.why).map(o => [o.words, o.why]))

    pickerCase('itself-left-out', base(), p => {
      expect('blockers/picker itself-left-out', [p.title, p.label, p.linked, words(p), why(p)], ['Hang the shelf', 'Blocked by…', [], ['Order tiles'], {}])
    })
    {
      const h = base(plan('b1', 'Soon empty'), plan('b2', 'Soon spaces'))
      retitle(h, dayId(TODAY), 'b1', ''); retitle(h, dayId(TODAY), 'b2', '  ')
      pickerCase('blank-and-whitespace-titles-left-out', h, (p, ws) => {
        expect('blockers/picker blank-and-whitespace-titles-left-out: the to-dos', ws.tasks.map(t => t.title), ['Hang the shelf', 'Order tiles', '', '  '])
        expect('blockers/picker blank-and-whitespace-titles-left-out', words(p), ['Order tiles'])
      })
    }
    {
      const h = base()
      oldList(h, ['sd', 'Sand the door'])
      trashOldList(h)
      pickerCase('a-to-do-only-in-trash-left-out', h, (p, ws) => {
        expect('blockers/picker a-to-do-only-in-trash-left-out: still a to-do', ws.tasks.some(t => t.title === 'Sand the door'), true)
        expect('blockers/picker a-to-do-only-in-trash-left-out', words(p), ['Order tiles'])
      })
    }
    {
      const h = base()
      oldList(h, ['mw', 'Measure the wall'])
      link(h, S, M)
      trashOldList(h)
      pickerCase('a-to-do-in-trash-but-linked-offered', h, p => {
        expect('blockers/picker a-to-do-in-trash-but-linked-offered', [p.label, p.linked, words(p)], ['Blocked by 1…', [M], ['Order tiles', 'Measure the wall']])
      })
    }
    {
      const h = base(plan('cp', 'Call the plumber'), plan('rr', 'Return the rug'), plan('wf', 'Water the ferns'))
      h.run({ type: 'task-status', taskId: taskOf('cp'), status: 'done', today: TODAY })
      h.run({ type: 'task-status', taskId: taskOf('rr'), status: 'cancelled', today: TODAY })
      // Set aside, with a line on today's page again: a set-aside to-do that is live.
      setAside(h, taskOf('wf'))
      h.save(dayId(TODAY), d => [...d, taskRow('wf2', taskOf('wf'), 'Water the ferns', 'plan', TODAY)], { today: TODAY, at: stamped(3) })
      pickerCase('done-cancelled-and-set-aside-offered', h, (p, ws) => {
        expect('blockers/picker done-cancelled-and-set-aside-offered: the to-dos', ws.tasks.slice(2).map(t => [t.title, t.status, t.paused]), [['Call the plumber', 'done', false], ['Return the rug', 'cancelled', false], ['Water the ferns', 'open', true]])
        expect('blockers/picker done-cancelled-and-set-aside-offered', words(p), ['Order tiles', 'Call the plumber', 'Return the rug', 'Water the ferns'])
      })
    }
    {
      const h = rowsWorld()
      saveRows(h, TODAY, todo('fh', 'Fix up the hall', 'plan', TODAY, [todo('hs', 'Hang the shelf', 'plan', TODAY, [todo('fd', 'Find the drill', 'plan', TODAY)])]), plan('ot', 'Order tiles'))
      pickerCase('a-sub-task-and-a-parent-offered', h, p => {
        expect('blockers/picker a-sub-task-and-a-parent-offered', words(p), ['Fix up the hall', 'Find the drill', 'Order tiles'])
      })
    }
    {
      const h = base()
      link(h, S, O)
      h.run({ type: 'task-status', taskId: O, status: 'done', today: TODAY })
      pickerCase('a-blocker-done', h, p => {
        expect('blockers/picker a-blocker-done', [p.label, p.linked, p.options], ['Blocked by 1…', [O], [{ taskId: O, words: 'Order tiles', why: null }]])
        expect('blockers/picker a-blocker-done: holds nothing up', blockedIn(forBrowser(h.ws)).has(S), false)
      })
    }
    {
      const h = base()
      link(h, O, S)
      pickerCase('a-direct-loop', h, p => expect('blockers/picker a-direct-loop', why(p), { 'Order tiles': 'Waits on this one' }))
    }
    /** Order tiles waits on Measure the wall, which waits on Hang the shelf; then Measure the wall is deleted (its words first set to `words`). */
    const loopThroughDeleted = (words: string) => {
      const h = base(plan('mw', 'Measure the wall'))
      link(h, M, S)
      link(h, O, M)
      if (words !== 'Measure the wall') retitle(h, dayId(TODAY), 'mw', words)
      withoutRow(h, 'mw')
      expect(`blockers/picker deleted as "${words}"`, [h.ws.tasks.some(t => t.id === M), h.ws.deletedTasks.find(t => t.id === M)?.title], [false, words])
      return h
    }
    pickerCase('a-loop-through-a-deleted-to-do', loopThroughDeleted('Measure the wall'), p => {
      expect('blockers/picker a-loop-through-a-deleted-to-do', why(p), { 'Order tiles': 'Would make a loop through Measure the wall (deleted)' })
    })
    pickerCase('a-loop-through-a-deleted-to-do-with-a-blank-title', loopThroughDeleted('  '), p => {
      expect('blockers/picker a-loop-through-a-deleted-to-do-with-a-blank-title', why(p), { 'Order tiles': 'Would make a loop through a to-do (deleted)' })
    })
    {
      const h = base(plan('mw', 'Measure the wall'))
      link(h, S, M, O)
      withoutRow(h, 'mw')
      pickerCase('a-link-to-a-deleted-to-do-kept-not-counted', h, (p, ws) => {
        expect('blockers/picker a-link-to-a-deleted-to-do-kept-not-counted: the link kept', ws.links?.map(l => l.blockerId), [M, O])
        expect('blockers/picker a-link-to-a-deleted-to-do-kept-not-counted', [p.label, p.linked, words(p)], ['Blocked by 1…', [O], ['Order tiles']])
      })
    }
    {
      // No command makes two to-dos of one id: the second is written by hand.
      const h = base()
      h.ws = { ...h.ws, tasks: [...h.ws.tasks, { ...h.ws.tasks.find(t => t.id === O)!, title: 'Order more tiles' }] }
      pickerCase('two-to-dos-of-one-id', h, p => {
        expect('blockers/picker two-to-dos-of-one-id: the web lists both', p.options.map(o => [o.taskId, o.words]), [[O, 'Order tiles'], [O, 'Order more tiles']])
      }, p => p.options.filter((o, i) => p.options.findIndex(x => x.taskId === o.taskId) === i))
      const last = cases.at(-1) as { app: Picker['options'] }
      expect('blockers/picker two-to-dos-of-one-id: the app lists the first only', last.app.map(o => o.words), ['Order tiles'])
    }
    {
      const h = rowsWorld()
      saveRows(h, TODAY, plan('hs', 'Hang the shelf'))
      pickerCase('nothing-to-offer', h, p => expect('blockers/picker nothing-to-offer', [p.label, p.linked, p.options], ['Blocked by…', [], []]))
    }
    expect('blockers/picker: the cases', cases.length, 13)
    put('blockers/picker.json', cases)
  }

  // ---- blockers/search.json: matchOptions over the options' words (each trimmed by JavaScript's `trim()`, lowercased,
  // and compared by UTF-16 code units). The app answers as the web; the cases are chosen so a match by grapheme clusters,
  // or a trim by another set of characters, fails them.
  {
    const cases: { names: string[]; query: string; matches: string[] }[] = []
    const searchCase = (names: string[], query: string, wanted: string[]) => {
      const matches = matchOptions(names.map(name => ({ id: name, name })), query).matches.map(o => o.name)
      expect(`blockers/search ${JSON.stringify(query)}`, matches, wanted)
      cases.push({ names, query, matches })
    }
    const list = ['Buy paint', 'Paint the fence', 'Order tiles']
    const izmir = ['İzmir trip', 'Izmir trip']
    // No other `i` in either name: `İ` lowercases to `i` and a combining dot above (U+0307), one grapheme cluster.
    const ipek = ['İpek scarf', 'Ipek scarf']
    searchCase(list, '', list)
    searchCase(list, '   ', list)
    searchCase(list, 'PAINT', ['Buy paint', 'Paint the fence'])
    searchCase(list, '  tiles  ', ['Order tiles'])
    searchCase(['Café run', 'Cafe run'], 'CAFÉ', ['Café run'])
    searchCase(['Straße', 'STRASSE'], 'ß', ['Straße'])
    searchCase(izmir, 'İzmir', ['İzmir trip'])
    // Both match `i`, but through `trip`: this case alone tells nothing apart; `ipek`'s does.
    searchCase(izmir, 'i', izmir)
    // `i` + U+0307 + `zmir` does not hold `izmir` by code units either: only the plain one.
    searchCase(izmir, 'izmir', ['Izmir trip'])
    // By code units the lowercased `İ` holds a plain `i`; by grapheme clusters it would not.
    searchCase(ipek, 'i', ipek)
    // A combining mark alone: by code units it is inside the lowercased `İ`; by grapheme clusters it is in nothing.
    searchCase(ipek, '̇', ['İpek scarf'])
    // JavaScript's trim() removes U+FEFF (not whitespace to Swift's `whitespacesAndNewlines`) and U+2028.
    searchCase(list, '﻿tiles', ['Order tiles'])
    searchCase(list, 'tiles ', ['Order tiles'])
    searchCase(list, '﻿ ', list)
    expect('blockers/search: the cases', cases.length, 14)
    put('blockers/search.json', cases)
  }

  // ---- blockers/change.json: blockerChange, what closing the picker sends.
  {
    const cases = ([[[], []], [['a'], ['a']], [['a', 'b'], ['b', 'a']], [[], ['c', 'b']], [['a', 'b'], []], [['a', 'b', 'c'], ['b']], [['a', 'b'], ['c', 'a', 'd']]] as [string[], string[]][])
      .map(([linked, picked]) => ({ linked, picked, ...blockerChange(linked, picked) }))
    expect('blockers/change: the same set reordered sends nothing', [cases[2]!.add, cases[2]!.remove], [[], []])
    expect('blockers/change: added in picked order', cases[3]!.add, ['c', 'b'])
    expect('blockers/change: add and take off', [cases[6]!.add, cases[6]!.remove], [['c', 'd'], ['b']])
    expect('blockers/change: the cases', cases.length, 7)
    put('blockers/change.json', cases)
  }

  // ---- blockers/actions/<name>.json: link-tasks as the web sends it, its add and remove blockerChange's.
  {
    const S = taskOf('hs'), O = taskOf('ot'), P = taskOf('bp')
    const linkWorld = () => {
      const h = rowsWorld()
      saveRows(h, TODAY, plan('hs', 'Hang the shelf'), plan('ot', 'Order tiles'))
      errands(h); errandRows(h, ['bp', 'Buy paint'])
      return h
    }
    const linked = (h: World, taskId: string, ...add: string[]) => { h.run({ type: 'link-tasks', taskId, add, remove: [], at: stamped(5) }); return h }
    let made = 0
    const linkAction = (name: string, h: World, taskId: string, picked: string[], wanted: { message: string } | { refusal: string }) => {
      made++
      const was = linkedBlockers(h.ws, taskId).map(t => t.id)
      const action: Action = { type: 'link-tasks', taskId, ...blockerChange(was, picked), at }
      return actionCase('blockers', name, h, taskId, action, wanted)
    }
    linkAction('link-one', linkWorld(), S, [P], { message: 'Blocked by Buy paint' })
    linkAction('take-one-off', linked(linkWorld(), S, P), S, [], { message: 'Unblocked' })
    linkAction('take-two-off', linked(linkWorld(), S, O, P), S, [], { message: '2 blockers taken off' })
    linkAction('add-and-take-off', linked(linkWorld(), S, O), S, [P], { message: 'Blockers changed' })
    linkAction('a-loop-refused', linked(linkWorld(), O, S), S, [O], { refusal: 'Order tiles already waits on this one' })
    {
      const h = linkWorld()
      setAsideWithNoLine(h, S)
      linkAction('an-add-for-a-set-aside-to-do-with-no-line-refused', h, S, [P], { refusal: 'That to-do is in Trash' })
    }
    {
      const h = linked(linkWorld(), S, P)
      setAsideWithNoLine(h, S)
      linkAction('a-removal-for-a-set-aside-to-do-with-no-line-accepted', h, S, [], { message: 'Unblocked' })
    }
    if (made !== 7) throw new Error(`blockers/actions: seven cases expected, ${made} made`)
  }
}

// ---- the Calendar ------------------------------------------------------------------------------------------------------
// What the Calendar screen says (docs/design/native-phase-1.md §16), made by running the web's own functions
// (src/components/calendar-days.ts, pagePreview) and the server's own commands. Today is Thu 2026-11-26. Every value is
// the web's answer, held to the words its case's name gives.
// calendar/days.json, calendar/preview.json, calendar/words.json
{
  const at = (n: number) => ({ today: TODAY, at: stamped(n) })
  /** The world of days.json, made in the order the plan gives; what no command makes is written into the workspace by hand. */
  const calendarWorld = (): World => {
    const h = harness()
    h.day(YESTERDAY)
    setDocument(h, dayId(YESTERDAY), () => [para('y1', text('Wrote the notes'))])
    h.day(TODAY)
    h.save(dayId(TODAY), d => [...d,
      todo('pb', 'Pack the bag', 'plan', TODAY, [todo('bs', 'Buy sunscreen', 'plan', TODAY)]), todo('cb', 'Call the bank', 'plan', TODAY), todo('fr', 'Finish the report', 'plan', TODAY),
      todo('blank1', '', 'plan', TODAY), todo('blank2', '  ', 'plan', TODAY), todo('cg', 'Cancel the gym', 'plan', TODAY), todo('sp', 'Sort the post', 'plan', TODAY)], at(1))
    datesOf(h, 'cb', { deadlineOn: TODAY })
    h.run({ type: 'task-status', taskId: taskOf('fr'), status: 'done', today: TODAY })
    h.run({ type: 'task-status', taskId: taskOf('cg'), status: 'cancelled', today: TODAY })
    // Water the ferns as tasksWorld makes it: planned today, set aside, then a plan row of it saved onto today's page.
    h.run({ type: 'add-task', pageId: dayId(TODAY), title: 'Water the ferns', plannedOn: TODAY }, 'add-ferns')
    const ferns = idOf(h, 'Water the ferns')
    setAside(h, ferns)
    h.save(dayId(TODAY), d => [...d, taskRow('wf', ferns, 'Water the ferns', 'plan', TODAY)], at(2))
    h.save(dayId(TODAY), d => [...d, taskRow('pb2', taskOf('pb'), 'Pack the bag', 'plan', TODAY)], at(3))
    setDocument(h, dayId(TODAY), d => [heading('n0', 'Notes'), para('w1', text('Wrote the plan')), para('w2', text('Called Lu')), heading('p0', 'Plan'), ...d.filter(n => n.type === 'task')])
    // By hand: to-dos due on a day with no row anywhere.
    h.ws = { ...h.ws, tasks: [...h.ws.tasks,
      aTask({ id: taskOf('rent'), title: 'Pay the rent', deadlineOn: TODAY }),
      aTask({ id: taskOf('taxes'), title: 'File the taxes', status: 'done', deadlineOn: TODAY }),
      aTask({ id: taskOf('gas'), title: 'Pay the gas', deadlineOn: '2026-11-27' }),
      aTask({ id: taskOf('plants'), title: 'Water the plants', deadlineOn: '2026-11-30' }),
      // A save makes no to-do for a blank row: these give today's two blank rows real blank to-dos, and a third is due today.
      aTask({ id: taskOf('blank1'), title: '' }),
      aTask({ id: taskOf('blank2'), title: '  ' }),
      aTask({ id: taskOf('blank3'), title: ' ', deadlineOn: TODAY }),
      aTask({ id: taskOf('class'), title: 'Cancel the class', status: 'cancelled', deadlineOn: TODAY }),
      // Set aside, due on a day with no plan row of it: the due part does not look at `paused`.
      aTask({ id: taskOf('fence'), title: 'Mend the fence', paused: true, deadlineOn: '2026-11-30' }),
    ] }
    h.day('2026-11-27')
    h.save(dayId('2026-11-27'), d => [...d, todo('bf', 'Book the flights', 'plan', '2026-11-27'), todo('rp', 'Renew the passport', 'plan', '2026-11-27')], at(4))
    datesOf(h, 'rp', { deadlineOn: YESTERDAY })
    h.day('2026-11-28')
    // Sort the post keeps its plan row on today's page and is now planned on Saturday too (plannedOn is the latest day).
    h.save(dayId('2026-11-28'), d => [...d, todo('ff', 'File the form', 'plan', '2026-11-28'), taskRow('sp2', taskOf('sp'), 'Sort the post', 'plan', '2026-11-28')], at(5))
    expect('calendar: Sort the post is planned on Saturday', plannedOn(h.ws, taskOf('sp')), '2026-11-28')
    datesOf(h, 'ff', { deadlineOn: '2026-11-27' })
    h.day('2026-11-29')
    setDocument(h, dayId('2026-11-29'), () => [heading('h9', 'Ideas')])
    h.day('2026-12-01')
    h.run({ type: 'delete-page', pageId: dayId('2026-12-01'), at: stamped(6) }, 'trash-dec-1')
    // By hand: no command leaves an empty trash stamp, which reads as live.
    h.ws = { ...h.ws, pages: [...h.ws.pages, { id: 'day:2026-12-02', type: 'daily', date: '2026-12-02', title: '', trashedAt: '', document: JSON.stringify([para('e1', text('Empty stamp'))]) }] }
    // A page of Dec 3 in Trash, then a newer live one of the same date: the live one is the card's.
    h.day('2026-12-03')
    setDocument(h, dayId('2026-12-03'), () => [para('o1', text('The old page'))])
    h.run({ type: 'delete-page', pageId: dayId('2026-12-03'), at: stamped(7) }, 'trash-dec-3')
    h.day('2026-12-03')
    setDocument(h, `${dayId('2026-12-03')}:2`, () => [para('n1', text('The new page'))])
    // A reference row on today's page: not a plan row, so not in today's planned part.
    setDocument(h, dayId(TODAY), d => [...d, reference('rf', taskOf('bf'), 'Book the flights')])
    // The first is the template's own empty to-do row.
    expect('calendar: the to-do rows of today, in order', flatNodes(pageNodes(h.page(dayId(TODAY)))).filter(n => n.type === 'task').map(n => inlineText(n.content)),
      ['', 'Pack the bag', 'Buy sunscreen', 'Call the bank', 'Finish the report', '', '  ', 'Cancel the gym', 'Sort the post', 'Water the ferns', 'Pack the bag', 'Book the flights'])
    if (!h.ws.pages.some(p => p.date === '2026-12-03' && p.trashedAt)) throw new Error('calendar: the old page of Dec 3 must be in Trash')
    expect('calendar: the blank to-dos', h.ws.tasks.filter(t => !t.title.trim()).map(t => [t.id, t.status]), [[taskOf('blank1'), 'open'], [taskOf('blank2'), 'open'], [taskOf('blank3'), 'open']])
    return h
  }

  // ---- days.json
  {
    const cases: unknown[] = []
    const world = forBrowser(calendarWorld().ws)
    type Days = ReturnType<typeof calendarDays>
    const daysCase = (name: string, from: string, check: (days: Days) => void) => {
      const days = calendarDays(world, from, TODAY)
      check(days)
      cases.push({ name, workspace: world, from, today: TODAY, days })
    }
    const on = (days: Days, date: string) => days.find(d => d.date === date)!
    const rows = (days: Days, date: string) => on(days, date).rows.map(r => [r.words, r.tag, r.passed])
    const header = (days: Days, date: string) => { const d = on(days, date); return [d.monthDay, d.relative, d.weekday, d.unopened, d.card, d.history] }

    daysCase('from-today', TODAY, days => {
      expect('calendar/days from-today: the dates', days.map(d => d.date), ['2026-11-26', '2026-11-27', '2026-11-28', '2026-11-29', '2026-11-30', '2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04', '2026-12-05'])
      expect('calendar/days from-today: today', header(days, TODAY), ['Nov 26', 'Today', 'Thursday', false, { title: 'Today', preview: 'Wrote the plan · Called Lu' }, null])
      expect("calendar/days from-today: today's rows", rows(days, TODAY), [['Pack the bag', null, false], ['Buy sunscreen', null, false], ['Call the bank', 'Due today', false], ['Sort the post', null, false], ['Water the ferns', null, false], ['Pay the rent', 'Due today', false]])
      // Left out of today: done (Finish the report, File the taxes), cancelled (Cancel the gym planned, Cancel the class due),
      // blank (two plan rows and one due), the reference row of Book the flights; Pack the bag and Call the bank once.
      for (const title of ['Finish the report', 'File the taxes', 'Cancel the gym', 'Cancel the class', 'Book the flights']) if (rows(days, TODAY).some(r => r[0] === title)) throw new Error(`calendar/days from-today: ${title} is listed today`)
      if (on(days, TODAY).rows.some(r => !r.words.trim())) throw new Error('calendar/days from-today: a blank to-do is listed today')
      // Sort the post: its plan row stays on today's page though it is now planned Saturday, so it is listed on both days.
      expect('calendar/days from-today: tomorrow', header(days, '2026-11-27'), ['Nov 27', 'Tomorrow', 'Friday', false, { title: 'Tomorrow', preview: 'Book the flights · Renew the passport' }, null])
      // The due part is in workspace order: Pay the gas was made before File the form.
      expect("calendar/days from-today: tomorrow's rows", rows(days, '2026-11-27'), [['Book the flights', null, false], ['Renew the passport', 'Was due Wed', true], ['Pay the gas', 'Due tomorrow', false], ['File the form', 'Due tomorrow', false]])
      expect('calendar/days from-today: Saturday', header(days, '2026-11-28'), ['Nov 28', null, 'Saturday', false, { title: 'Sat', preview: 'File the form · Sort the post' }, null])
      expect("calendar/days from-today: Saturday's rows", rows(days, '2026-11-28'), [['File the form', 'Due tomorrow', false], ['Sort the post', null, false]])
      expect('calendar/days from-today: headings only', [header(days, '2026-11-29'), rows(days, '2026-11-29')], [['Nov 29', null, 'Sunday', false, null, null], []])
      expect('calendar/days from-today: no page, a to-do due', [header(days, '2026-11-30'), rows(days, '2026-11-30')], [['Nov 30', null, 'Monday', true, null, null], [['Water the plants', 'Due Mon', false], ['Mend the fence', 'Due Mon', false]]])
      expect('calendar/days from-today: the page in Trash', [header(days, '2026-12-01'), rows(days, '2026-12-01')], [['Dec 1', null, 'Tuesday', true, null, null], []])
      expect('calendar/days from-today: an empty stamp is live', [header(days, '2026-12-02'), rows(days, '2026-12-02')], [['Dec 2', null, 'Wednesday', false, { title: 'Wed', preview: 'Empty stamp' }, null], []])
      expect('calendar/days from-today: a page in Trash and a newer live one', [header(days, '2026-12-03'), rows(days, '2026-12-03')], [['Dec 3', null, 'Thursday', false, { title: 'Thu', preview: 'The new page' }, null], []])
      expect('calendar/days from-today: the last two', days.slice(8).map(d => [d.unopened, d.card, d.history, d.rows]), [[true, null, null, []], [true, null, null, []]])
    })
    daysCase('from-yesterday', YESTERDAY, days => {
      expect('calendar/days from-yesterday: yesterday', [header(days, YESTERDAY), rows(days, YESTERDAY)], [['Nov 25', 'Yesterday', 'Wednesday', false, { title: 'Yesterday', preview: 'Wrote the notes' }, 'Task history not shown yet.'], []])
    })
    daysCase('from-ten-days-back', '2026-11-16', days => {
      expect('calendar/days from-ten-days-back: no page', days.slice(0, 9).map(d => [d.history, d.rows, d.card]), Array.from({ length: 9 }, () => ['No page for this day · task history not shown yet.', [], null]))
      expect('calendar/days from-ten-days-back: yesterday', header(days, YESTERDAY), ['Nov 25', 'Yesterday', 'Wednesday', false, { title: 'Yesterday', preview: 'Wrote the notes' }, 'Task history not shown yet.'])
      expect('calendar/days from-ten-days-back: none unopened', days.some(d => d.unopened), false)
    })
    daysCase('from-ten-days-on', '2026-12-06', days => {
      expect('calendar/days from-ten-days-on', days.map(d => [d.unopened, d.card, d.history, d.rows]), Array.from({ length: 10 }, () => [true, null, null, []]))
    })
    daysCase('a-year-boundary', '2026-12-28', days => {
      expect('calendar/days a-year-boundary', days.map(d => [d.date, d.monthDay, d.weekday]), [
        ['2026-12-28', 'Dec 28', 'Monday'], ['2026-12-29', 'Dec 29', 'Tuesday'], ['2026-12-30', 'Dec 30', 'Wednesday'], ['2026-12-31', 'Dec 31', 'Thursday'],
        ['2027-01-01', 'Jan 1', 'Friday'], ['2027-01-02', 'Jan 2', 'Saturday'], ['2027-01-03', 'Jan 3', 'Sunday'], ['2027-01-04', 'Jan 4', 'Monday'], ['2027-01-05', 'Jan 5', 'Tuesday'], ['2027-01-06', 'Jan 6', 'Wednesday'],
      ])
    })
    {
      // A card is cut at 160 units, not pagePreview's default 120.
      const h = harness(); h.day(TODAY)
      setDocument(h, dayId(TODAY), () => [para('l1', text('a'.repeat(170)))])
      const ws = forBrowser(h.ws)
      const days = calendarDays(ws, TODAY, TODAY)
      expect('calendar/days a-card-is-cut-at-160', days[0]!.card, { title: 'Today', preview: `${'a'.repeat(159)}…` })
      expect('calendar/days a-card-is-cut-at-160: its length', days[0]!.card!.preview.length, 160)
      cases.push({ name: 'a-card-is-cut-at-160', workspace: ws, from: TODAY, today: TODAY, days })
    }
    expect('calendar/days: the cases', cases.length, 6)
    put('calendar/days.json', cases)
  }

  // ---- preview.json: pagePreview over documents written by hand, each a day page of today.
  {
    const cases: unknown[] = []
    const dayPageOf = (document: string): Page => ({ id: dayId(TODAY), type: 'daily', date: TODAY, title: '', document })
    const previewCase = (name: string, nodes: EditorNode[] | string, wanted: string, o: { max?: number; defaults?: boolean; app?: string } = {}) => {
      const page = dayPageOf(typeof nodes === 'string' ? nodes : JSON.stringify(nodes))
      const lines = 2, max = o.max ?? 160
      const preview = o.defaults ? pagePreview(page) : pagePreview(page, lines, max)
      expect(`calendar/preview ${name}`, preview, wanted)
      cases.push({ name, page, lines, max, preview, ...(o.app === undefined ? {} : { app: o.app }) })
    }
    const a = (n: number) => 'a'.repeat(n)
    previewCase('headings-and-a-card-left-out', [heading('h1', 'Notes'), card('c1', 'doc-x'), para('p1', text('One'))], 'One')
    previewCase('a-to-do-rows-words-count', [todo('r1', 'Buy paint', 'plan', TODAY), para('p1', text('Two'))], 'Buy paint · Two')
    previewCase('depth-first', [under(para('p1', text('A')), bullet('b1', text('B'))), para('p2', text('C'))], 'A · B')
    previewCase('a-link-reads-as-nothing', [para('p1', pageRef('doc-x', 'ref1')), para('p2', text('After'))], 'After')
    {
      const nodes = [para('p1', text('Call '), chip('e1', '2026-11-20', '15:00'), text(' and '), chip('e2', '2027-01-02'))]
      const words = pagePreview(dayPageOf(JSON.stringify(nodes)), 2, 160)
      if (!words.includes('@Nov 20 3pm')) throw new Error(`calendar/preview a-chip-of-the-pages-year-and-of-another: ${words}`)
      previewCase('a-chip-of-the-pages-year-and-of-another', nodes, words)
    }
    previewCase('a-links-words', [para('p1', link('https://example.com', 'Read this'))], 'Read this')
    {
      // Two spaces, a tab and a no-break space (U+00A0): \s matches each.
      const words = 'a  b\tc\u00a0d'
      if (!words.includes('\u00a0') || !words.includes('\t')) throw new Error('calendar/preview runs-of-space: the source must hold a tab and a no-break space')
      previewCase('runs-of-space', [para('p1', text(words))], 'a b c d')
    }
    previewCase('empty-and-whitespace-lines', [para('p1'), para('p2', text('   ')), para('p3', text('X'))], 'X')
    previewCase('three-written-lines', [para('p1', text('1')), para('p2', text('2')), para('p3', text('3'))], '1 · 2')
    previewCase('exactly-160', [para('p1', text(a(160)))], a(160))
    previewCase('161', [para('p1', text(a(161)))], `${a(159)}…`)
    // The web cuts between the halves of a surrogate pair; the app drops the lone half (the plan's Question 17).
    previewCase('a-surrogate-pair-at-159', [para('p1', text(`${a(158)}😀b`))], `${a(158)}\ud83d…`, { app: `${a(158)}…` })
    previewCase('a-document-that-does-not-parse', 'not json', '')
    previewCase('the-defaults-two-lines-max-120', [para('p1', text(a(100))), para('p2', text('b'.repeat(100))), para('p3', text('c'))], `${a(100)} · ${'b'.repeat(16)}…`, { max: 120, defaults: true })
    previewCase('a-page-cards-words-left-out-its-children-read', [{ ...card('c1', 'doc-x'), content: [text('Card words')], children: [para('u1', text('Under the card'))] }, para('p1', text('After'))], 'Under the card · After')
    expect('calendar/preview: the cases', cases.length, 15)
    put('calendar/preview.json', cases)
  }

  // ---- words.json
  {
    const week = ['2026-11-23', '2026-11-24', '2026-11-25', '2026-11-26', '2026-11-27', '2026-11-28', '2026-11-29']
    const words = {
      daysShown: DAYS_SHOWN,
      loading: calendarLoadingWords,
      history: { withPage: historyWords(true), withoutPage: historyWords(false) },
      cards: week.map(date => [date, TODAY, cardTitle(date, TODAY)]),
      headers: [...week, '2026-12-31', '2027-01-01', '2028-02-29'].map(date => [date, monthDay(date), fullWeekday(date)]),
    }
    expect('calendar/words: the days shown and the loading words', [words.daysShown, words.loading], [10, 'Loading calendar…'])
    expect('calendar/words: history', words.history, { withPage: 'Task history not shown yet.', withoutPage: 'No page for this day · task history not shown yet.' })
    expect('calendar/words: cards', words.cards.map(c => c[2]), ['Mon', 'Tue', 'Yesterday', 'Today', 'Tomorrow', 'Sat', 'Sun'])
    expect('calendar/words: headers', words.headers.map(h => [h[1], h[2]]), [
      ['Nov 23', 'Monday'], ['Nov 24', 'Tuesday'], ['Nov 25', 'Wednesday'], ['Nov 26', 'Thursday'], ['Nov 27', 'Friday'], ['Nov 28', 'Saturday'], ['Nov 29', 'Sunday'],
      ['Dec 31', 'Thursday'], ['Jan 1', 'Friday'], ['Feb 29', 'Tuesday'],
    ])
    put('calendar/words.json', words)
  }
}

// ---- the day draft -----------------------------------------------------------------------------------------------------
// The day's draft (docs/design/native-phase-1.md §13): its document, the planning part of a page, what a page shows of it,
// the line above the page, its notices and its commands, made by running the web's own functions (src/domain,
// src/components, the server's carry in src/server/model) and the server's own commands. A case that mirrors a web test
// names it as `test` and builds its world as that test does, on that test's days (its today is Thu 2026-10-22); the
// others are on Thu 2026-11-26. Every save states its `at`, so no page's edit time is the clock's.
{
  const todayPage = dayId(TODAY)
  const when = (date: string, hm = '09:00') => `${date}T${hm}:00.000Z`
  const lineBlock = (id: string, type: string, words: string): EditorNode => ({ id, type, props: {}, content: [text(words)], children: [] })
  const draftItem = (id: string, extra: Partial<DraftItem>): DraftItem => ({ id, anchor: '', place: 'after', source: 'model', state: 'open', ...extra })
  const setDraft = (h: World, pageId: string, status: 'preparing' | 'ready' | 'failed', items: DraftItem[], extra: { recipe?: number; moreOpen?: string[]; allowedTaskIds?: string[] } = {}) =>
    h.run({ type: 'set-draft', pageId, status, moreOpen: extra.moreOpen ?? [], allowedTaskIds: extra.allowedTaskIds ?? [], items, ...(extra.recipe ? { recipe: extra.recipe } : {}) })
  /** For what no command makes: a draft page's stored string as an older build or a hand edit left it. */
  const setRaw = (h: World, pageId: string, edit: (p: Page) => Page) => { h.ws = { ...h.ws, pages: h.ws.pages.map(p => (p.id === pageId ? edit(p) : p)) } }

  /** Every test name of the web's tests, a template literal's `${a ? 'x' : 'y'}` read both ways. */
  const webTestNames = (() => {
    const names = new Set<string>()
    const expand = (s: string): string[] => { const m = /\$\{[^}]*\?\s*'([^']*)'\s*:\s*'([^']*)'\s*\}/.exec(s); return m ? [...expand(s.replace(m[0], m[1]!)), ...expand(s.replace(m[0], m[2]!))] : [s] }
    for (const file of readdirSync(join(root, 'tests')).filter(f => f.endsWith('.test.ts'))) {
      const source = readFileSync(join(root, 'tests', file), 'utf8')
      for (const m of source.matchAll(/\btest\(\s*(['"`])((?:\\.|(?!\1)[^\\])*)\1/g)) for (const name of expand(m[2]!)) names.add(name.replace(/\\(.)/g, '$1'))
    }
    return names
  })()
  const knownTest = (where: string, name: string) => { if (!webTestNames.has(name)) throw new Error(`${where}: no web test is named "${name}"`) }

  put('draft/recipe.json', { recipe: DRAFT_RECIPE })

  // draft/documents.json: a draft page's stored string as draftOf reads it. Those a command makes are the server's own.
  {
    const cases: unknown[] = []
    const docCase = (name: string, document: string, wanted: { parses: boolean; settled?: boolean; stale?: boolean }) => {
      const ws = { pages: [{ id: draftPageId(todayPage), type: 'draft', date: null, title: '', parentId: todayPage, document }] } as unknown as Workspace
      const draft = draftOf(ws, todayPage)
      const read = draft ? { settled: draftSettled(draft), stale: draftStale(draft) } : {}
      expect(`draft/documents ${name}`, { parses: draft !== null, ...read }, wanted)
      cases.push({ name, document, draft, ...read })
    }
    const stored = (steps: (h: World, heading: string) => void) => {
      const h = rowsWorld()
      steps(h, pageNodes(h.page(todayPage))[0]!.id)
      return h.ws.pages.find(p => p.id === draftPageId(todayPage))!.document
    }
    const two = (anchor: string) => [draftItem('i1', { anchor, block: lineBlock('b1', 'bulletListItem', 'Stretch') }), draftItem('i2', { anchor, block: lineBlock('b2', 'task', 'Call the vet') })]
    docCase('ready with items', stored((h, a) => setDraft(h, todayPage, 'ready', two(a), { recipe: DRAFT_RECIPE })), { parses: true, settled: true, stale: false })
    docCase('failed with every item open', stored((h, a) => setDraft(h, todayPage, 'failed', two(a), { recipe: DRAFT_RECIPE })), { parses: true, settled: false, stale: false })
    docCase('failed with one skipped', stored((h, a) => { setDraft(h, todayPage, 'failed', two(a), { recipe: DRAFT_RECIPE }); h.run({ type: 'skip-draft', pageId: todayPage, itemIds: ['i1'] }) }), { parses: true, settled: true, stale: false })
    docCase('preparing', stored(h => setDraft(h, todayPage, 'preparing', [], { recipe: DRAFT_RECIPE })), { parses: true, settled: false, stale: false })
    docCase('ready with no recipe (recipe 1)', stored((h, a) => setDraft(h, todayPage, 'ready', two(a))), { parses: true, settled: true, stale: true })
    docCase('recipe 4 ready', stored((h, a) => setDraft(h, todayPage, 'ready', two(a), { recipe: 4 })), { parses: true, settled: true, stale: true })
    docCase('recipe 4 failed, all open: it stands', stored((h, a) => setDraft(h, todayPage, 'failed', two(a), { recipe: 4 })), { parses: true, settled: false, stale: false })
    docCase('recipe 5 ready', stored((h, a) => setDraft(h, todayPage, 'ready', two(a), { recipe: 5 })), { parses: true, settled: true, stale: false })
    // No command stores these: the shapes an older build or a hand edit may leave.
    docCase('an item with no state is not open, so the draft is settled', JSON.stringify({ status: 'failed', items: [{ id: 'i1', anchor: '', place: 'after', source: 'model' }], moreOpen: [], recipe: DRAFT_RECIPE }), { parses: true, settled: true, stale: false })
    docCase('ready with no items', '{"status":"ready"}', { parses: true, settled: true, stale: true })
    docCase('not json', 'not json', { parses: false })
    docCase('the written-days draft: ready, no items, moreOpen empty', JSON.stringify({ status: 'ready', items: [], moreOpen: [] }), { parses: true, settled: true, stale: true })
    put('draft/documents.json', cases)
  }

  // draft/planning.json: the planning part of a page, where a band with no anchor goes, and where "N more open" goes.
  {
    const cases: unknown[] = []
    const moreOpenTest = 'draft: "more open" goes at the end of the planning part, before a closing divider, never under the heading'
    const planningCase = (name: string, nodes: EditorNode[], tasks: string[], wanted: [start: number, end: number, planningEnd: number, moreOpenAfter: number], test?: string) => {
      if (test) knownTest(`draft/planning ${name}`, test)
      const document = JSON.stringify(nodes), doc = JSON.parse(document) as EditorNode[]
      const range = planningRange(doc), planningEnd = planningEndIndex(doc, new Set(tasks)), moreOpenAfter = moreOpenAfterIndex(doc, planningEnd)
      expect(`draft/planning ${name}`, [range.start, range.end, planningEnd, moreOpenAfter], wanted)
      cases.push({ name, ...(test ? { test } : {}), document, tasks, range, planningEnd, moreOpenAfter })
    }
    const level = (n: EditorNode, l: number): EditorNode => ({ ...n, props: { level: l } })
    const quote = (id: string, words: string): EditorNode => ({ id, type: 'quote', props: {}, content: [text(words)], children: [] })
    const divider = (id: string): EditorNode => ({ id, type: 'divider', props: {}, children: [] })
    // tests/day-draft.test.ts's template: his newest one's shape, a planning section with sub-sections, then a reflection.
    const template = (): EditorNode[] => [
      heading('m', 'Morning'), level(heading('ev', 'Events'), 3), bullet('eb'),
      level(heading('t3', 'Top 3'), 3), quote('q', 'Finishable today.'), todo('s1', '', 'reference', ''), todo('s2', '', 'reference', ''), todo('s3', '', 'reference', ''),
      level(heading('o', 'Other'), 3), todo('s4', '', 'reference', ''),
      heading('r', 'Reflection'), level(heading('pr', 'Progress'), 4), para('pp', text('What went well?')), para('blank'),
    ]
    planningCase('his template: planning ends at the reflection', template(), [], [0, 10, 1, 9], 'draft: the planning part is the outermost section holding the first to-do row, never the reflection')
    {
      const h = rowsWorld()
      planningCase('the built-in template', pageNodes(h.page(todayPage)), h.ws.tasks.map(t => t.id), [0, 2, 1, 1])
    }
    planningCase('the built-in day as the test has it', [heading('t', 'TODO'), todo('slot', '', 'reference', ''), heading('e', 'Events'), bullet('b')], [], [0, 2, 1, 1], moreOpenTest)
    planningCase('a first to-do row under a level-2 heading under a level-1', [level(heading('a', 'Plan'), 1), heading('b', 'Today'), todo('c', 'Write the report'), level(heading('d', 'Notes'), 1), para('e', text('words'))], [], [0, 3, 1, 2])
    planningCase('a to-do row nested under a bullet', [heading('a', 'Plan'), { ...bullet('b', text('Errands')), children: [todo('c', 'Post the parcel')] }, heading('d', 'Notes'), para('e', text('words'))], [], [0, 2, 1, 1])
    planningCase('no to-do row: the first section', [para('a', text('Before')), heading('b', 'One'), para('c', text('words')), heading('d', 'Two'), para('e', text('more'))], [], [1, 3, 2, 2])
    planningCase('no heading, to-do rows: the whole page, more open after the last row', [todo('a', 'One', 'plan'), bullet('b', text('note')), todo('c', 'Two', 'plan'), para('n', text('long notes'))], [], [0, 4, 0, 2], moreOpenTest)
    planningCase('no heading, no to-do row', [para('n', text('notes')), bullet('b', text('more'))], [], [0, 2, 0, -1], moreOpenTest)
    planningCase('a planning part that is only its heading', [heading('p', 'Plan'), heading('n', 'Notes'), para('x', text('words'))], [], [0, 1, 1, 0], moreOpenTest)
    planningCase('one closing divider', [...template().slice(0, 10), level(heading('d', 'Drop'), 3), para('dl'), divider('hr'), ...template().slice(10)], [], [0, 13, 1, 11], moreOpenTest)
    planningCase('two closing dividers', [...template().slice(0, 10), level(heading('d', 'Drop'), 3), para('dl'), divider('hr1'), divider('hr2'), ...template().slice(10)], [], [0, 14, 1, 11], moreOpenTest)
    planningCase('plan rows of a known and of an unknown task directly under the heading', [heading('a', 'Plan'), todo('k', 'Known'), todo('u', 'Unknown'), para('p', text('words')), heading('n', 'Notes')], [taskOf('k')], [0, 4, 2, 3])
    planningCase('a heading with no level reads as level 1', [{ id: 'a', type: 'heading', props: {}, content: [text('Plan')], children: [] }, todo('b', 'Write'), heading('c', 'Notes'), para('d', text('words'))], [], [0, 4, 1, 3])
    put('draft/planning.json', cases)
  }

  // draft/same-words.json: the words two lines are compared by.
  {
    const texts = ['Call Mom.', '  call   mom  ', 'CALL MOM!', 'Call mom。', 'Call mom！', 'Done. . ', '...', '', 'a b', 'a　b', 'a\u0085b', 'a​b', 'İstanbul', 'ΟΔΟΣ', 'Straße']
    const cases = texts.map(t => ({ text: t, words: sameWords(t) }))
    // Every output is held, the case-folding ones too, so another ICU fails here rather than quietly changing the file.
    expect('draft/same-words', cases.map(c => c.words), ['call mom', 'call mom', 'call mom', 'call mom', 'call mom', 'done', '', '', 'a b', 'a b', 'a\u0085b', 'a​b', 'i̇stanbul', 'οδος','straße'])
    put('draft/same-words.json', cases)
  }

  // draft/views.json: what a day page shows of its draft (draftView), from the workspace as the app holds it.
  {
    const cases: unknown[] = []
    const viewCase = (name: string, test: string | null, h: World, pageId: string, check: (view: ReturnType<typeof draftView>) => void) => {
      if (test) knownTest(`draft/views ${name}`, test)
      const ws = forBrowser(h.ws)
      const view = draftView(ws, ws.pages.find(p => p.id === pageId)!)
      expect(`draft/views ${name}: the same as from the server's workspace`, view, draftView(h.ws, h.page(pageId)))
      check(view)
      cases.push({ name, ...(test ? { test } : {}), workspace: ws, pageId, view })
    }
    const ids = (view: ReturnType<typeof draftView>) => view?.items.map(i => i.id)
    const tomorrowPage = dayId(webTomorrow)

    // tests/day-draft.test.ts: yesterday (Oct 22) with two open to-dos; Oct 23 made from his template.
    const level = (n: EditorNode, l: number): EditorNode => ({ ...n, props: { level: l } })
    const quote = (id: string, words: string): EditorNode => ({ id, type: 'quote', props: {}, content: [text(words)], children: [] })
    const template = (): EditorNode[] => [
      heading('m', 'Morning'), level(heading('ev', 'Events'), 3), bullet('eb'),
      level(heading('t3', 'Top 3'), 3), quote('q', 'Finishable today.'), todo('s1', '', 'reference', ''), todo('s2', '', 'reference', ''), todo('s3', '', 'reference', ''),
      level(heading('o', 'Other'), 3), todo('s4', '', 'reference', ''),
      heading('r', 'Reflection'), level(heading('pr', 'Progress'), 4), para('pp', text('What went well?')), para('blank'),
    ]
    const templateSetup = (build: () => EditorNode[] = template) => {
      const h = harness()
      h.day(webToday)
      h.save(dayId(webToday), d => underHeading(d, 'TODO', todo('r1', 'Book the flights'), todo('r2', 'Buy a dog bed')), { at: when(webToday) })
      h.run({ type: 'create-template', title: 'Day', pageId: 'tpl', dayPage: true })
      h.save('tpl', () => build(), { at: when(webToday, '09:01') })
      const slots = pageNodes(h.day(webTomorrow)).map(n => n.id)
      const book = h.task('Book the flights').id, dog = h.task('Buy a dog bed').id
      const draft = (items: Partial<DraftItem>[], moreOpen: string[] = []) =>
        setDraft(h, tomorrowPage, 'ready', items.map((x, i) => draftItem(`i${i}`, { anchor: slots[5]!, place: 'fill', ...x })), { moreOpen, allowedTaskIds: [book, dog] })
      return { h, ids: slots, book, dog, draft }
    }
    {
      const { h, ids: slot, book, dog, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[5]! }, { taskId: dog, anchor: slot[6]! }], [])
      h.task('Book the flights').title = 'Book the flights to Lisbon'
      viewCase('a renamed to-do shows under its current title', 'draft: the view shows each open item where it goes, with the task under its current title', h, tomorrowPage,
        v => expect('draft/views renamed', v!.items.map(i => [i.kind, i.anchorId, inlineText(i.block.content)]), [['fill', slot[5], 'Book the flights to Lisbon'], ['fill', slot[6], 'Buy a dog bed']]))
    }
    {
      const { h, ids: slot, book, dog, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[5]! }, { taskId: dog, anchor: slot[6]! }])
      h.run({ type: 'task-status', taskId: book, status: 'done', today: webTomorrow })
      h.task('Buy a dog bed').title = 'Buy a big dog bed'
      viewCase('a to-do done elsewhere drops out; a renamed one stays', 'draft: a to-do done, cancelled or set aside elsewhere drops out; a renamed one stays and keeps its new title', h, tomorrowPage,
        v => expect('draft/views done elsewhere', v!.items.map(i => [i.taskId, inlineText(i.block.content)]), [[dog, 'Buy a big dog bed']]))
    }
    {
      const { h, ids: slot, book, dog, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[5]! }, { taskId: dog, anchor: 'gone' }])
      h.save(tomorrowPage, d => d.map(n => (n.id === slot[5] ? { ...n, content: [text('Write the intro')] } : n)), { at: when(webTomorrow) })
      viewCase('a written-in slot and a gone anchor', 'draft: a fill whose slot he already wrote in goes after it; a gone anchor goes to the planning end', h, tomorrowPage,
        v => expect('draft/views written-in slot', v!.items.map(i => [i.kind, i.anchorId]), [['after', slot[5]], ['after', slot[0]]]))
    }
    {
      const { h, book, dog, draft } = templateSetup()
      draft([], [book, dog])
      h.run({ type: 'task-status', taskId: dog, status: 'cancelled' })
      viewCase('"more open" without a closed to-do', 'draft: "more open" lists the open to-dos it holds, minus any now on the page or closed', h, tomorrowPage,
        v => expect('draft/views more open', v!.moreOpen.map(m => m.title), ['Book the flights']))
    }
    {
      const { h, ids: slot, book, dog, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[5]! }, { taskId: dog, anchor: slot[5]!, place: 'after' }])
      h.run({ type: 'apply-draft', pageId: tomorrowPage, itemIds: ['i0'], today: webTomorrow })
      viewCase('after a fill, a band on that slot follows the filled row', 'draft: after a fill, the bands anchored on that slot stay right after the filled row', h, tomorrowPage,
        v => expect('draft/views after a fill', v!.items.map(i => [i.taskId, i.kind, i.anchorId]), [[dog, 'after', slot[5]]]))
    }
    {
      const { h, ids: slot, book, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[12]! }])
      viewCase('an anchor outside the planning part', 'draft: a carried to-do whose anchor left the planning part goes to the planning end, never lost', h, tomorrowPage,
        v => expect('draft/views anchor outside', v!.items.map(i => [i.taskId, i.kind, i.anchorId]), [[book, 'after', slot[0]]]))
    }
    {
      const { h, ids: slot, book, dog, draft } = templateSetup()
      draft([{ taskId: book, anchor: slot[5]! }, { taskId: dog, anchor: slot[6]! }])
      h.run({ type: 'apply-draft', pageId: tomorrowPage, itemIds: ['i0'], today: webTomorrow })
      viewCase('after a partial apply', 'draft: partial Apply then Apply all never applies an item twice', h, tomorrowPage, v => expect('draft/views partial apply', ids(v), ['i1']))
    }
    {
      // The test compares two worlds; here the one with database views in the template, given a draft.
      const view: EditorNode = { id: 'v1', type: 'database', props: { pageId: 'list', view: '' }, children: [] }
      const withView = () => {
        const out = template()
        out.splice(out.findIndex(n => n.id === 'ev') + 1, 0, view)
        out.splice(out.findIndex(n => n.id === 'pr') + 1, 0, { ...view, id: 'v2' })
        return out
      }
      const drafted = (build: () => EditorNode[]) => {
        const { h, book, draft } = templateSetup(build)
        const slot = pageNodes(h.page(tomorrowPage)).find(n => n.type === 'task' && !inlineText(n.content))!.id
        draft([{ taskId: book, anchor: slot }])
        return h
      }
      const plain = drafted(template), viewed = drafted(withView)
      const shape = (h: World) => draftView(h.ws, h.page(tomorrowPage))!.items.map(i => [i.kind, i.taskId, inlineText(i.block.content)])
      expect('draft/views database view: the same bands as without it', shape(viewed), shape(plain))
      viewCase('a database view in the template', 'R2-6: a database view in the template changes nothing about the draft', viewed, tomorrowPage, v => expect('draft/views database view', v!.items.map(i => i.kind), ['fill']))
    }

    // tests/draft-apply-order.test.ts: four suggestions share the spot right after the planning heading.
    const orderSetup = () => {
      const h = harness()
      h.day(webToday)
      h.save(dayId(webToday), d => underHeading(d, 'TODO', todo('r1', 'Book the flights'), todo('r2', 'Buy a dog bed')), { at: when(webToday) })
      h.day(webTomorrow)
      h.save(tomorrowPage, () => [heading('m', 'Morning'), bullet('eb', text('Own line')), heading('r', 'Reflection')], { at: when(webTomorrow) })
      const book = h.task('Book the flights').id, dog = h.task('Buy a dog bed').id
      setDraft(h, tomorrowPage, 'ready', [
        draftItem('i0', { anchor: 'm', taskId: book }),
        draftItem('i1', { anchor: 'm', block: lineBlock('b1', 'task', 'Pack the bags') }),
        draftItem('i2', { anchor: 'm', block: lineBlock('b2', 'bulletListItem', 'Read the lease') }),
        draftItem('i3', { anchor: 'm', taskId: dog }),
      ], { allowedTaskIds: [book, dog] })
      const apply = (...itemIds: string[]) => h.run({ type: 'apply-draft', pageId: tomorrowPage, itemIds, today: webToday })
      const rowOf = (id: string) => draftOf(h.ws, tomorrowPage)!.items.find(i => i.id === id)!.row!
      const lines = () => pageNodes(h.page(tomorrowPage)).map(n => inlineText(n.content).trim())
      return { h, apply, rowOf, lines }
    }
    let saves = 0
    const resave = (h: World, edit: (d: EditorNode[]) => EditorNode[]) => h.save(tomorrowPage, edit, { at: when(webTomorrow, `10:${String(++saves).padStart(2, '0')}`) })
    {
      const s = orderSetup()
      s.apply('i2')
      viewCase('the bands still waiting around an applied row', 'B102: the suggestions still waiting are shown in their offered places around the rows applied', s.h, tomorrowPage,
        v => expect('draft/views waiting around', v!.items.map(i => [i.id, i.anchorId]), [['i0', 'm'], ['i1', 'm'], ['i3', s.rowOf('i2')]]))
    }
    {
      const s = orderSetup()
      s.apply('i0'); s.apply('i1')
      const pack = s.rowOf('i1')
      resave(s.h, d => d.filter(n => n.id !== pack))
      viewCase('an applied row he deleted', 'B102: a row he deleted or moved away no longer counts; the next lands after the nearest earlier one still there (Jazz)', s.h, tomorrowPage,
        v => expect('draft/views deleted row', v!.items.map(i => [i.id, i.anchorId]), [['i2', s.rowOf('i0')], ['i3', s.rowOf('i0')]]))
      const m = orderSetup()
      m.apply('i0')
      const book = m.rowOf('i0')
      resave(m.h, d => { const row = d.find(n => n.id === book)!; const rest = d.filter(n => n.id !== book); return [...rest.slice(0, 2), row, ...rest.slice(2)] })
      expect('draft/views moved row: the page', m.lines(), ['Morning', 'Own line', 'Book the flights', 'Reflection'])
      viewCase('an applied row he moved away', 'B102: a row he deleted or moved away no longer counts; the next lands after the nearest earlier one still there (Jazz)', m.h, tomorrowPage,
        v => expect('draft/views moved row', v!.items.map(i => [i.id, i.anchorId]), [['i1', 'm'], ['i2', 'm'], ['i3', 'm']]))
    }
    {
      const s = orderSetup()
      s.apply('i0')
      const book = s.rowOf('i0')
      resave(s.h, d => d.flatMap(n => (n.id === book ? [n, bullet('typed', text('Typed by him'))] : [n])))
      viewCase('a line he typed below an applied row', 'B102: a line he typed right below an applied row stays below the rows that follow it', s.h, tomorrowPage,
        v => expect('draft/views typed below', v!.items.map(i => [i.id, i.anchorId]), [['i1', book], ['i2', book], ['i3', book]]))
    }
    {
      const s = orderSetup()
      s.apply('i0'); s.apply('i2')
      // As a build from before B102 left them: applied, with no row.
      setRaw(s.h, draftPageId(tomorrowPage), p => { const d = JSON.parse(p.document) as { items: DraftItem[] }; for (const i of d.items) delete i.row; return { ...p, document: JSON.stringify(d) } })
      const rows = pageNodes(s.h.page(tomorrowPage))
      viewCase('rows applied before rows were kept', 'B102: rows applied before rows were kept are still found: a to-do by its row, a line by its words', s.h, tomorrowPage,
        v => expect('draft/views no rows kept', v!.items.map(i => [i.id, i.anchorId]), [['i1', rows[1]!.id], ['i3', rows[2]!.id]]))
    }
    for (const mode of ['fill', 'missing'] as const) {
      const h = harness()
      h.day(webTomorrow)
      h.save(tomorrowPage, () => [heading('m', 'Morning'), { id: 'slot', type: 'task', props: { taskId: 'editor-task:slot' }, content: [], children: [] }, heading('r', 'Reflection')], { at: when(webTomorrow) })
      setDraft(h, tomorrowPage, 'ready', ['Alpha', 'Beta', 'Gamma'].map((w, i) => draftItem(`i${i}`, { anchor: mode === 'fill' ? 'slot' : 'gone', place: mode === 'fill' ? 'fill' : 'after', block: lineBlock(`b${i}`, 'task', w) })))
      h.run({ type: 'apply-draft', pageId: tomorrowPage, itemIds: ['i2'], today: webToday })
      const gamma = draftOf(h.ws, tomorrowPage)!.items.find(i => i.id === 'i2')!.row!
      const doc = pageNodes(h.page(tomorrowPage)), above = doc[doc.findIndex(n => n.id === gamma) - 1]!.id
      const where = mode === 'fill' ? 'an empty slot' : 'a missing anchor'
      viewCase(`bands waiting at ${where}`, `B102: with ${where}, the bands still waiting sit where their rows will land`, h, tomorrowPage,
        v => expect(`draft/views ${where}`, v!.items.map(i => [i.id, i.anchorId]), [['i0', above], ['i1', above]]))
    }
    {
      const lineFirst = (taps: string[][]) => {
        const h = harness()
        h.day(webTomorrow)
        h.save(tomorrowPage, () => [heading('m', 'Morning'), { id: 'slot', type: 'task', props: { taskId: 'editor-task:slot' }, content: [], children: [] }, heading('r', 'Reflection')], { at: when(webTomorrow) })
        setDraft(h, tomorrowPage, 'ready', [
          draftItem('i0', { anchor: 'slot', place: 'fill', block: lineBlock('b0', 'bulletListItem', 'Alpha') }),
          draftItem('i1', { anchor: 'slot', place: 'fill', block: lineBlock('b1', 'task', 'Beta') }),
        ])
        for (const itemIds of taps) h.run({ type: 'apply-draft', pageId: tomorrowPage, itemIds, today: webToday })
        return h
      }
      const test = 'B102: a line that can\'t fill the slot, offered before a to-do that can: Apply all and every tap order read line, to-do (Ratchet 0297bd0e)'
      viewCase('a line that can\'t fill the slot, before a to-do that can', test, lineFirst([]), tomorrowPage,
        v => expect('draft/views line before to-do', v!.items.map(i => [i.id, i.kind, i.anchorId]), [['i0', 'after', 'slot'], ['i1', 'fill', 'slot']]))
      const after = lineFirst([['i1']])
      viewCase('the line still waiting after the to-do filled the slot', test, after, tomorrowPage,
        v => expect('draft/views line after to-do', v!.items.map(i => [i.id, i.kind, i.anchorId]), [['i0', 'after', 'm']]))
    }
    {
      const s = orderSetup()
      s.apply('i0'); s.apply('i2')
      s.h.run({ type: 'undo', targetOperationId: s.h.ws.undo!.operationId })
      viewCase('after Undo of a single apply', 'B102: Undo of a single apply puts it back, and applying it again lands in its place', s.h, tomorrowPage,
        v => expect('draft/views after undo', v!.items.map(i => [i.id, i.anchorId]), [['i1', s.rowOf('i0')], ['i2', s.rowOf('i0')], ['i3', s.rowOf('i0')]]))
    }

    // tests/day-draft-skipped.test.ts: two days ago he wrote "Pack the bags" for the next day; yesterday he never used.
    const planOn = (h: World, date: string) => {
      h.day(date)
      h.save(dayId(date), d => [...d, heading('h', 'Next day'), bullet('b1', text('Pack the bags')), bullet('b2', text('Call the bank'))], { at: `${date}T21:00:00.000Z` })
    }
    const packItem = (id: string, from?: string) => draftItem(id, { ...(from ? { from } : {}), block: lineBlock(`${id}-b`, 'task', 'Pack the bags') })
    const twoDrafts = (recipe: { yesterday?: number; today?: number; todayFrom?: string } = {}) => {
      const h = harness()
      planOn(h, webTwoDaysAgo)
      h.day(webYesterday)
      h.day(webToday)
      setDraft(h, dayId(webYesterday), 'ready', [packItem('y1', recipe.yesterday ? 'b1' : undefined)], { recipe: recipe.yesterday ?? 2 })
      setDraft(h, dayId(webToday), 'ready', [packItem('t1', recipe.todayFrom ?? 'b1')], { recipe: recipe.today ?? 3 })
      return h
    }
    {
      const h = twoDrafts()
      h.run({ type: 'apply-draft', pageId: dayId(webToday), itemIds: ['t1'], today: webToday })
      viewCase('the skipped day\'s draft after today\'s applied the line', 'B101: applied today, the old draft for the skipped day no longer offers it, and can\'t apply it', h, dayId(webYesterday), v => expect('draft/views B101 applied today', ids(v), []))
    }
    {
      const test = 'B101: applied on the old draft first, today\'s draft no longer offers it; skipped today, the old one doesn\'t either'
      const a = twoDrafts()
      a.run({ type: 'apply-draft', pageId: dayId(webYesterday), itemIds: ['y1'], today: webToday })
      viewCase('today\'s draft after the old one applied the line', test, a, dayId(webToday), v => expect('draft/views B101 applied old', ids(v), []))
      const b = twoDrafts()
      b.run({ type: 'skip-draft', pageId: dayId(webToday), itemIds: ['t1'] })
      viewCase('the old draft after today\'s skipped the line', test, b, dayId(webYesterday), v => expect('draft/views B101 skipped today', ids(v), []))
    }
    {
      const test = 'B101: between two new drafts the line is known by where it came from, so the same words written again aren\'t taken for it'
      const same = twoDrafts({ yesterday: DRAFT_RECIPE })
      same.run({ type: 'apply-draft', pageId: dayId(webToday), itemIds: ['t1'], today: webToday })
      viewCase('two new drafts, the same line', test, same, dayId(webYesterday), v => expect('draft/views B101 same line', ids(v), []))
      const again = twoDrafts({ yesterday: DRAFT_RECIPE, todayFrom: 'written-again' })
      again.run({ type: 'apply-draft', pageId: dayId(webToday), itemIds: ['t1'], today: webToday })
      viewCase('two new drafts, the same words from another line', test, again, dayId(webYesterday), v => expect('draft/views B101 written again', ids(v), ['y1']))
    }
    {
      const h = harness()
      planOn(h, webTwoDaysAgo)
      h.day(webYesterday)
      h.day(webToday)
      setDraft(h, dayId(webYesterday), 'ready', [packItem('y1')], { recipe: 2 })
      h.run({ type: 'skip-draft', pageId: dayId(webYesterday), itemIds: ['y1'] })
      setDraft(h, dayId(webYesterday), 'ready', [], { recipe: DRAFT_RECIPE })
      setDraft(h, dayId(webToday), 'ready', [packItem('t1', 'b1')], { recipe: DRAFT_RECIPE })
      viewCase('a decision a remake kept', 'B101: a decision a remake kept from an older draft still counts by its words (Ratchet 5dd205a3)', h, dayId(webToday), v => expect('draft/views B101 remake kept', ids(v), []))
    }
    {
      const h = harness()
      h.day(webTwoDaysAgo)
      h.day(webToday)
      setDraft(h, dayId(webTwoDaysAgo), 'ready', [packItem('o1')], { recipe: 2 })
      h.run({ type: 'apply-draft', pageId: dayId(webTwoDaysAgo), itemIds: ['o1'], today: webTwoDaysAgo })
      planOn(h, webYesterday)
      setDraft(h, dayId(webToday), 'ready', [packItem('t1', 'b1')], { recipe: DRAFT_RECIPE })
      viewCase('the same words written again on a later page', 'B101: the same words written again on a later page aren\'t taken for an old draft\'s line', h, dayId(webToday), v => expect('draft/views B101 later page', ids(v), ['t1']))
    }

    // tests/day-draft-carry.test.ts: yesterday's draft, never acted on, holds two plan lines as to-dos and a plain line.
    for (const [recipe, withFrom] of [[DRAFT_RECIPE, true], [3, true], [2, false]] as const) {
      const h = harness()
      h.day(webTwoDaysAgo)
      h.save(dayId(webTwoDaysAgo), d => [...d, heading('h', 'Next day'), bullet('b1', text('Pack the bags')), bullet('b2', text('Call the bank')), bullet('b3', text('Nice view'))], { at: `${webTwoDaysAgo}T21:00:00.000Z` })
      h.day(webYesterday)
      setDraft(h, dayId(webYesterday), 'ready', [
        draftItem('y1', { ...(withFrom ? { from: 'b1' } : {}), block: lineBlock('yb1', 'task', 'Pack the bags') }),
        draftItem('y2', { ...(withFrom ? { from: 'b2' } : {}), block: lineBlock('yb2', 'task', 'Call the bank') }),
        draftItem('y3', { ...(withFrom ? { from: 'b3' } : {}), block: lineBlock('yb3', 'bulletListItem', 'Nice view') }),
      ], { recipe })
      h.day(webToday)
      const req = buildDayDraftRequest(h.ws, h.page(dayId(webToday)), 'UTC')
      let n = 0
      const { items } = withSkippedPlan(h.ws, h.page(dayId(webToday)), req, [], () => `n${++n}`)
      setDraft(h, dayId(webToday), 'failed', items, { recipe: DRAFT_RECIPE })
      viewCase(`the skipped day's draft once today's is stored (its recipe ${recipe})`, 'carry: once today\'s draft is stored, the skipped day\'s draft hands its to-do lines on; its plain line stays (Lead 312046f4)', h, dayId(webYesterday),
        v => expect(`draft/views carry recipe ${recipe}`, ids(v), ['y3']))
    }

    // tests/draft-not-twice-sweep.test.ts: "Pack the bags" sits open in yesterday's recipe 2 draft.
    {
      const h = harness()
      h.day(webTwoDaysAgo)
      h.save(dayId(webTwoDaysAgo), d => [...d, heading('h', 'Next day'), bullet('b1', text('Pack the bags'))], { at: `${webTwoDaysAgo}T21:00:00.000Z` })
      h.day(webYesterday)
      setDraft(h, dayId(webYesterday), 'ready', [draftItem('old', { block: lineBlock('ob', 'task', 'Pack the bags') })], { recipe: 2 })
      h.day(webToday)
      const req = buildDayDraftRequest(h.ws, h.page(dayId(webToday)), 'UTC')
      let n = 0
      const items = withSkippedPlan(h.ws, h.page(dayId(webToday)), req, [], () => `${webToday}-${++n}`).items.filter(() => false)
      setDraft(h, dayId(webToday), 'ready', items, { recipe: DRAFT_RECIPE })
      const test = 'not twice: a stored draft that doesn\'t hold the line takes nothing over; the old draft keeps offering it (Lead 7969b862)'
      viewCase('the old draft keeps offering the line', test, h, dayId(webYesterday), v => expect('draft/views not twice old', ids(v), ['old']))
      viewCase('the stored draft that doesn\'t hold it', test, h, dayId(webToday), v => expect('draft/views not twice new', ids(v), []))
    }

    // tests/draft-typed-anew.test.ts: three days ago two plan lines; two days ago a recipe 2 draft holds them, unused;
    // yesterday's draft carried both, and he applied the first and crossed out the second.
    {
      const threeDaysAgo = addDays(webToday, -3), LINES = ['Pack the bags', 'Call the bank'] as const
      type Kind = 'line_todo' | 'line' | 'new_todo' | 'new_line'
      const words = (i: { block?: EditorNode }) => (i.block ? inlineText(i.block.content).trim() : '')
      const make = (h: World, date: string, answer: (lineId: (w: string) => string) => Partial<ModelSuggestion>[]) => {
        if (!h.ws.pages.some(p => p.id === dayId(date))) h.day(date)
        const page = h.page(dayId(date)), req = buildDayDraftRequest(h.ws, page, 'UTC')
        const anchor = [...req.blocks.keys()][0]!
        const lineId = (w: string) => [...req.lines].find(([, x]) => inlineText(x.content).trim() === w)?.[0] ?? 'L-none'
        let n = 0
        const newId = () => `${date}-${DRAFT_RECIPE}-${++n}`
        const sugs = answer(lineId).map(x => ({ anchor, place: 'after', kind: 'line_todo', taskId: '', lineId: '', text: '', why: '', ...x }) as ModelSuggestion)
        const items = withSkippedPlan(h.ws, page, req, itemsFromModel(req, sugs, newId, {}), newId).items
        setDraft(h, dayId(date), 'ready', items, { recipe: DRAFT_RECIPE, allowedTaskIds: [...req.tasks.values()].map(t => t.id) })
      }
      const scene = (tick: boolean) => {
        const h = harness()
        h.day(threeDaysAgo)
        h.save(dayId(threeDaysAgo), d => [...d, heading('h', 'Next day'), bullet('b1', text(LINES[0])), bullet('b2', text(LINES[1]))], { at: `${threeDaysAgo}T21:00:00.000Z` })
        h.day(webTwoDaysAgo)
        setDraft(h, dayId(webTwoDaysAgo), 'ready', [draftItem('o1', { block: lineBlock('ob1', 'task', LINES[0]) }), draftItem('o2', { block: lineBlock('ob2', 'task', LINES[1]) })], { recipe: 2 })
        make(h, webYesterday, lineId => LINES.map(w => ({ lineId: lineId(w) })))
        const y = draftOf(h.ws, dayId(webYesterday))!.items
        h.run({ type: 'apply-draft', pageId: dayId(webYesterday), itemIds: [y.find(i => words(i) === LINES[0])!.id], today: webYesterday })
        h.run({ type: 'skip-draft', pageId: dayId(webYesterday), itemIds: [y.find(i => words(i) === LINES[1])!.id] })
        if (tick) h.run({ type: 'task-status', taskId: h.task(LINES[0]).id, status: 'done', today: webYesterday })
        return h
      }
      for (const tick of [true, false]) for (const kind of ['line_todo', 'line', 'new_todo', 'new_line'] as Kind[]) {
        const h = scene(tick)
        make(h, webToday, lineId => LINES.map(w => (kind === 'line_todo' || kind === 'line' ? { kind, lineId: lineId(w) } : { kind, text: w })))
        const label = `${tick ? 'applied and ticked' : 'applied, left open'}, ${kind}`
        viewCase(`a line decided yesterday, today's answer ${label}`, 'B106: a line he decided yesterday is never offered again today, carried by its id or typed anew, as a to-do or a line', h, dayId(webToday), v => {
          const shown = v!.items.filter(i => LINES.includes(inlineText(i.block.content).trim() as typeof LINES[number]))
          if (shown.some(i => inlineText(i.block.content).trim() === LINES[1])) throw new Error(`draft/views B106 ${label}: the crossed-out line is offered`)
          if (tick ? shown.length : shown.some(i => i.taskId !== h.task(LINES[0]).id) || shown.length > 1) throw new Error(`draft/views B106 ${label}: the applied line is offered as a copy`)
        })
      }
    }

    // tests/draft-skipped-days.test.ts: the days on a carried to-do's band.
    {
      const thu = '2026-10-15', sat = '2026-10-17', sun = '2026-10-18', mon = '2026-10-19'
      const h = harness()
      h.day(thu)
      h.save(dayId(thu), d => underHeading(d, 'TODO', todo('r1', 'Kathy app', 'plan', thu), todo('r2', 'Lenny reply', 'plan', thu)), { at: when(thu) })
      const kathy = h.task('Kathy app').id, lenny = h.task('Lenny reply').id
      const draft = (date: string) => { h.day(date); setDraft(h, dayId(date), 'ready', [draftItem('k', { taskId: kathy }), draftItem('l', { taskId: lenny }), draftItem('n', { block: lineBlock(`nb-${date}`, 'task', 'Kathy app') })], { recipe: 5, allowedTaskIds: [kathy, lenny] }) }
      draft(sat); h.run({ type: 'skip-draft', pageId: dayId(sat), itemIds: ['k'] })
      draft(sun); h.run({ type: 'skip-draft', pageId: dayId(sun), itemIds: draftOf(h.ws, dayId(sun))!.items.filter(i => i.state === 'open').map(i => i.id) })
      draft(mon)
      viewCase('skipped on two days', 'skipped days: ✕ and Dismiss both count, by the drafts’ own days, oldest first', h, dayId(mon),
        v => expect('draft/views skipped days', v!.items.map(i => [i.id, i.skipped ?? []]), [['k', [sat, sun]], ['l', [sun]], ['n', []]]))
    }

    // Drafts as the web leaves them, on Thu 2026-11-26: a to-do carried from yesterday and today's built-in page.
    {
      const odd = () => {
        const h = harness()
        h.day(YESTERDAY)
        saveRows(h, YESTERDAY, plan('y1', 'Book the flights', YESTERDAY))
        h.day(TODAY)
        return h
      }
      const flights = taskOf('y1'), headingId = `${todayPage}:h0`
      const items = () => [draftItem('i1', { anchor: headingId, taskId: flights }), draftItem('i2', { anchor: headingId, block: lineBlock('b2', 'bulletListItem', 'Stretch') })]
      const store = (h: World, status: 'preparing' | 'ready' | 'failed', list = items()) => setDraft(h, todayPage, status, list, { recipe: DRAFT_RECIPE, allowedTaskIds: [flights] })
      {
        const h = odd(); store(h, 'ready')
        setRaw(h, draftPageId(todayPage), p => ({ ...p, document: 'not json' }))
        viewCase('a draft whose document does not parse', null, h, todayPage, v => expect('draft/views not json', v, null))
      }
      { const h = odd(); store(h, 'failed'); viewCase('failed, every item open', null, h, todayPage, v => expect('draft/views failed', [v!.status, ids(v)], ['failed', ['i1', 'i2']])) }
      {
        const h = odd(); store(h, 'failed')
        h.run({ type: 'skip-draft', pageId: todayPage, itemIds: ['i2'] })
        viewCase('failed with one skipped', null, h, todayPage, v => expect('draft/views failed, one skipped', [v!.status, ids(v)], ['ready', ['i1']]))
      }
      { const h = odd(); store(h, 'preparing'); viewCase('preparing', null, h, todayPage, v => expect('draft/views preparing', [v!.status, ids(v)], ['preparing', ['i1', 'i2']])) }
      {
        const h = odd(); store(h, 'ready')
        // Written by hand: no command puts a draft page in Trash on its own (delete-page refuses a draft page).
        setRaw(h, draftPageId(todayPage), p => ({ ...p, trashedAt: stamped(5) }))
        viewCase('the draft in Trash', null, h, todayPage, v => expect('draft/views draft in Trash', v, null))
      }
      {
        const h = odd(); store(h, 'ready')
        h.run({ type: 'delete-page', pageId: todayPage, at: stamped(5) }, 'trash-today')
        h.day(TODAY)
        const fresh = `${todayPage}:2`
        if (!h.ws.pages.some(p => p.id === fresh && !p.trashedAt)) throw new Error(`draft/views: today's new page must be ${fresh}`)
        viewCase('today\'s page in Trash, and a new page with no draft of its own', null, h, fresh, v => expect('draft/views new page', v, null))
      }
      {
        const h = odd(); store(h, 'ready')
        // Written by hand: every command gives a to-do its createdOn; a task from older data may have none.
        h.ws = { ...h.ws, tasks: h.ws.tasks.map(t => { if (t.id !== flights) return t; const { createdOn: _createdOn, ...rest } = t; return rest as Task }) }
        viewCase('a carried to-do with no createdOn has no since', null, h, todayPage, v => expect('draft/views no createdOn', v!.items.map(i => [i.id, i.since ?? null]), [['i1', null], ['i2', null]]))
      }
      {
        const h = odd(); store(h, 'ready', [draftItem('i1', { anchor: headingId, taskId: flights }), draftItem('i2', { anchor: headingId, since: '2026-11-24', block: lineBlock('b2', 'bulletListItem', 'Stretch') })])
        viewCase('a line item with since', null, h, todayPage, v => expect('draft/views since', v!.items.map(i => [i.id, i.since ?? null]), [['i1', h.task('Book the flights').createdOn], ['i2', '2026-11-24']]))
      }
      { const h = odd(); store(h, 'ready'); viewCase('two items on one anchor', null, h, todayPage, v => expect('draft/views two on one anchor', v!.items.map(i => [i.id, i.kind, i.anchorId]), [['i1', 'after', headingId], ['i2', 'after', headingId]])) }
      {
        const h = odd()
        h.save(todayPage, d => underHeading(d, 'TODO', { ...bullet('p1', text('Errands')), children: [bullet('p2', text('Post office'))] }), { today: TODAY, at: stamped(2) })
        store(h, 'ready', [draftItem('i1', { anchor: 'p2', taskId: flights })])
        viewCase('an anchor that is a nested block\'s id goes to the planning end', null, h, todayPage, v => expect('draft/views nested anchor', v!.items.map(i => [i.id, i.anchorId]), [['i1', headingId]]))
      }
      // A carried to-do the draft no longer offers for a reason other than done, beside one it still offers (Water the plants).
      const withControl = (h: World) => {
        saveRows(h, YESTERDAY, plan('y2', 'Water the plants', YESTERDAY))
        const water = taskOf('y2')
        setDraft(h, todayPage, 'ready', [draftItem('i1', { anchor: headingId, taskId: flights }), draftItem('i3', { anchor: headingId, taskId: water })], { recipe: DRAFT_RECIPE, moreOpen: [flights, water], allowedTaskIds: [flights, water] })
        return water
      }
      const hidden = (name: string, water: string) => (v: ReturnType<typeof draftView>) => {
        expect(`draft/views ${name}: the suggestions`, ids(v), ['i3'])
        expect(`draft/views ${name}: more open`, v!.moreOpen.map(m => m.taskId), [water])
      }
      {
        const h = odd(), water = withControl(h)
        h.run({ type: 'plan-task', taskId: flights, date: '2026-11-27', today: TODAY })
        viewCase('a carried to-do planned on a later day drops out, and from "more open"', null, h, todayPage, hidden('planned later', water))
      }
      {
        const h = odd(), water = withControl(h)
        h.run({ type: 'task-status', taskId: flights, status: 'cancelled', today: TODAY })
        viewCase('a carried to-do cancelled elsewhere drops out, and from "more open"', null, h, todayPage, hidden('cancelled', water))
      }
      {
        const h = odd(), water = withControl(h)
        setAside(h, flights)
        viewCase('a carried to-do set aside drops out, and from "more open"', null, h, todayPage, hidden('set aside', water))
      }
      {
        // Lines of drafts made before lines kept where they came from (recipe 2) are known by their words, as sameWords reads them.
        const h = odd()
        setDraft(h, dayId(YESTERDAY), 'ready', [draftItem('y1', { anchor: `${dayId(YESTERDAY)}:h0`, block: lineBlock('yb1', 'task', 'pack the bags.') })], { recipe: 2 })
        h.run({ type: 'skip-draft', pageId: dayId(YESTERDAY), itemIds: ['y1'] })
        setDraft(h, todayPage, 'ready', [draftItem('i1', { anchor: headingId, block: lineBlock('b1', 'task', 'Pack the  bags') }), draftItem('i2', { anchor: headingId, block: lineBlock('b2', 'task', 'Call the bank') })], { recipe: 2 })
        expect('draft/views same words: they read the same', sameWords('pack the bags.'), sameWords('Pack the  bags'))
        viewCase('a line decided on another day in other case, spacing and stop is not offered', null, h, todayPage, v => expect('draft/views same words', ids(v), ['i2']))
      }
    }
    put('draft/views.json', cases)
  }

  // draft/skipped.json: skippedDays, as tests/draft-skipped-days.test.ts builds each world.
  {
    const cases: unknown[] = []
    const thu = '2026-10-15', sat = '2026-10-17', sun = '2026-10-18', mon = '2026-10-19', tue = '2026-10-20', fri = '2026-10-23'
    let saves = 0
    const scene = () => {
      const h = harness()
      h.day(thu)
      h.save(dayId(thu), d => underHeading(d, 'TODO', todo('r1', 'Kathy app', 'plan', thu), todo('r2', 'Lenny reply', 'plan', thu)), { at: when(thu) })
      const kathy = h.task('Kathy app').id, lenny = h.task('Lenny reply').id
      const draft = (date: string) => { h.day(date); setDraft(h, dayId(date), 'ready', [draftItem('k', { taskId: kathy }), draftItem('l', { taskId: lenny }), draftItem('n', { block: lineBlock(`nb-${date}`, 'task', 'Kathy app') })], { recipe: 5, allowedTaskIds: [kathy, lenny] }) }
      const cross = (date: string, ...itemIds: string[]) => h.run({ type: 'skip-draft', pageId: dayId(date), itemIds })
      const dismiss = (date: string) => cross(date, ...draftOf(h.ws, dayId(date))!.items.filter(i => i.state === 'open').map(i => i.id))
      return { h, kathy, lenny, draft, cross, dismiss }
    }
    const skippedCase = (name: string, test: string, s: ReturnType<typeof scene>, day: string, wanted: [who: 'kathy' | 'lenny', days: string[]][]) => {
      knownTest(`draft/skipped ${name}`, test)
      const ws = forBrowser(s.h.ws)
      const skipped = [...skippedDays(ws, day)]
      expect(`draft/skipped ${name}`, skipped, wanted.map(([who, days]) => [who === 'kathy' ? s.kathy : s.lenny, days]))
      cases.push({ name, test, workspace: ws, day, skipped })
    }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun); s.dismiss(sun); s.draft(mon)
      skippedCase('✕ and Dismiss', 'skipped days: ✕ and Dismiss both count, by the drafts’ own days, oldest first', s, mon, [['kathy', [sat, sun]], ['lenny', [sun]]]) }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun); s.draft(mon)
      skippedCase('a day left open', 'skipped days: a day he didn’t decide on is not a skip, nor a draft he never opened', s, mon, [['kathy', [sat]]]) }
    {
      const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun)
      const skip = s.cross(sun, 'k')
      s.h.run({ type: 'undo', targetOperationId: skip.receipt.operationId })
      const again = s.cross(sun, 'l')
      s.h.run({ type: 'reopen-draft', pageId: dayId(sun), itemIds: ['l'], skippedBy: again.receipt.operationId, seen: { l: plannedOn(s.h.ws, s.lenny) } })
      s.draft(mon)
      skippedCase('skips undone', 'skipped days: a skip he undid doesn’t count, by Undo or by the notice’s second Undo', s, mon, [['kathy', [sat]]])
    }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun); s.h.run({ type: 'apply-draft', pageId: dayId(sun), itemIds: ['k'], today: sun }); s.draft(mon); s.cross(mon, 'k'); s.draft(tue)
      skippedCase('applied, then skipped again', 'skipped days: applying it starts the list again', s, tue, [['kathy', [mon]]]) }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.h.run({ type: 'plan-task', taskId: s.kathy, date: sun, today: sun }); s.draft(mon)
      skippedCase('planned another way', 'skipped days: planning it on a day another way (a plan row on that day’s page) starts the list again', s, mon, []) }
    for (const how of ['notice', 'row'] as const) {
      const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun)
      if (how === 'notice') {
        const seen = { k: plannedOn(s.h.ws, s.kathy) }
        const skip = s.cross(sun, 'k')
        s.h.run({ type: 'snooze-draft', pageId: dayId(sun), itemIds: ['k'], date: mon, today: sun, skippedBy: skip.receipt.operationId, seen })
      } else s.h.run({ type: 'move-draft', pageId: dayId(sun), itemId: 'k', date: mon, today: sun })
      s.h.day(mon)
      s.draft(tue); s.cross(tue, 'k')
      s.h.day(fri)
      skippedCase(`moved from the ${how}`, 'skipped days: moving it from the notice or from the row starts the list again', s, fri, [['kathy', [tue]]])
    }
    {
      const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun); s.h.run({ type: 'move-draft', pageId: dayId(sun), itemId: 'k', date: mon, today: sun })
      s.h.save(dayId(mon), d => d.filter(n => n.props?.taskId !== s.kathy), { today: sun, at: when(sun, `10:${String(++saves).padStart(2, '0')}`) })
      s.draft(tue); s.cross(tue, 'k')
      s.h.day(fri)
      skippedCase('moved, and its plan row taken off that day', 'skipped days: a move from a draft starts the list again even after its plan row is gone from that day', s, fri, [['kathy', [tue]]])
    }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k'); s.draft(sun); s.draft(mon); s.cross(mon, 'k')
      skippedCase('a past day\'s draft', 'skipped days: a past day’s draft lists only the skips before that day', s, sun, [['kathy', [sat]]]) }
    { const s = scene(); s.draft(sat); s.cross(sat, 'k', 'n'); s.draft(sun)
      skippedCase('a to-do the model wrote', 'skipped days: a to-do the model wrote has no list, even in the words of one skipped before', s, sun, [['kathy', [sat]]]) }
    put('draft/skipped.json', cases)
  }

  // draft/skipped-labels.json: a band's skipped days in words.
  {
    const on = TODAY
    const labelCase = (days: string[], wanted: [text: string, full: string], at = on) => {
      const { text: words, full } = skippedLabel(days, at)
      expect(`draft/skipped-labels ${days.join(',')} on ${at}`, [words, full], wanted)
      return { days, on: at, text: words, full }
    }
    put('draft/skipped-labels.json', [
      labelCase(['2026-11-25'], ['skipped Wed', 'skipped Wed 11/25']),
      labelCase(['2026-11-21', '2026-11-22'], ['skipped Sat, Sun', 'skipped Sat 11/21, Sun 11/22']),
      labelCase(['2026-11-21', '2026-11-22', '2026-11-24'], ['skipped Sat, Sun, Tue', 'skipped Sat 11/21, Sun 11/22, Tue 11/24']),
      labelCase(['2026-11-20', '2026-11-21', '2026-11-22', '2026-11-24'], ['skipped 4 times', 'skipped Fri 11/20, Sat 11/21, Sun 11/22, Tue 11/24']),
      labelCase(['2026-11-19'], ['skipped 11/19', 'skipped Thu 11/19']),
      labelCase(['2026-11-20'], ['skipped Fri', 'skipped Fri 11/20']),
      labelCase(['2026-12-20', '2026-12-31'], ['skipped 12/20, Thu', 'skipped Sun 12/20, Thu 12/31'], '2027-01-02'),
    ])
  }

  // draft/line.json: the line's state (draftLineState) and words (draftLineWords), with `shown` the view's item count.
  {
    const viewOf = (v: { status: 'preparing' | 'ready' | 'failed'; items: number } | null) => v && { status: v.status, items: Array.from({ length: v.items }, (_, i): DraftItemView => ({ id: `i${i}`, kind: 'after', anchorId: null, block: lineBlock(`b${i}`, 'paragraph', '') })) }
    const lineCase = (name: string, view: { status: 'preparing' | 'ready' | 'failed'; items: number } | null, ask: DraftAskSummary, offline: boolean, held: boolean, wanted: [state: string, words: unknown]) => {
      const state = draftLineState(viewOf(view), ask, offline), words = draftLineWords(state, view?.items ?? 0, held)
      expect(`draft/line ${name}`, [state, words], wanted)
      return { name, view, ask, offline, held, state, words }
    }
    const segs = (count: string | null, failed = false, offline = false) => ({ kind: 'segments', count, failed, offline })
    put('draft/line.json', [
      lineCase('nothing: no draft stored and never asked', null, null, false, false, ['none', null]),
      lineCase('nothing: asked, and the answer stored nothing', null, 'done', false, false, ['none', null]),
      lineCase('nothing: a ready draft with no open suggestion', { status: 'ready', items: 0 }, 'done', false, false, ['ready', null]),
      lineCase('preparing: an ask in flight, nothing stored', null, 'in-flight', false, false, ['preparing', { kind: 'preparing' }]),
      lineCase('preparing: an older draft with nothing to show while it is asked for again', { status: 'ready', items: 0 }, 'in-flight', false, false, ['preparing', { kind: 'preparing' }]),
      lineCase('held: suggestions arrived while he was typing', { status: 'ready', items: 3 }, 'done', false, true, ['ready', { kind: 'held' }]),
      lineCase('held while failed: a stored failed draft\'s suggestions arrived while he typed', { status: 'failed', items: 2 }, 'done', false, true, ['failed', { kind: 'held' }]),
      lineCase('held while offline with a stored draft', { status: 'ready', items: 2 }, 'done', true, true, ['ready', { kind: 'held' }]),
      lineCase('held does not hide preparing', null, 'in-flight', false, true, ['preparing', { kind: 'preparing' }]),
      lineCase('open: three suggestions', { status: 'ready', items: 3 }, 'done', false, false, ['ready', segs('3 suggestions')]),
      lineCase('open: one suggestion', { status: 'ready', items: 1 }, null, false, false, ['ready', segs('1 suggestion')]),
      lineCase('open: in flight with suggestions already shown', { status: 'ready', items: 2 }, 'in-flight', false, false, ['ready', segs('2 suggestions')]),
      lineCase('failed: the ask failed, nothing stored', null, 'failed', false, false, ['failed', segs(null, true)]),
      lineCase('failed: the ask was lost, nothing stored', null, 'lost', false, false, ['failed', segs(null, true)]),
      lineCase('failed: a stored draft marked failed, none decided, with suggestions', { status: 'failed', items: 2 }, 'done', false, false, ['failed', segs('2 suggestions', true)]),
      lineCase('failed: a stored draft marked failed with no suggestion shown', { status: 'failed', items: 0 }, null, false, false, ['failed', segs(null, true)]),
      lineCase('the ask failed but a ready draft is stored: the draft\'s state', { status: 'ready', items: 1 }, 'failed', false, false, ['ready', segs('1 suggestion')]),
      lineCase('offline: no draft stored', null, null, true, false, ['offline', segs(null, false, true)]),
      lineCase('offline: an ask in flight and nothing stored', null, 'in-flight', true, false, ['offline', segs(null, false, true)]),
      lineCase('offline with a stored draft: the draft\'s state', { status: 'ready', items: 2 }, null, true, false, ['ready', segs('2 suggestions')]),
      lineCase('a stored draft still preparing reads as ready', { status: 'preparing', items: 1 }, null, false, false, ['ready', segs('1 suggestion')]),
    ])
  }

  // draft/notices.json
  {
    const notices = { applied: [1, 2].map(n => [n, appliedNotice(n)]), skipped: [1, 3].map(n => [n, skippedNotice(n)]), notApplied: draftWords.notApplied, notSkipped: draftWords.notSkipped, cantUndo: draftWords.cantUndo }
    expect('draft/notices', notices, { applied: [[1, 'Applied'], [2, 'Applied 2']], skipped: [[1, 'Skipped'], [3, 'Skipped 3']], notApplied: 'Not applied · changed elsewhere', notSkipped: 'Not skipped · changed elsewhere', cantUndo: "Can't undo · edited since" })
    put('draft/notices.json', notices)
  }

  // draft/move-days.json: the days Another day and Move to offer, and where Pick… starts.
  {
    const cases = Array.from({ length: 7 }, (_, i) => addDays('2026-11-23', i)).flatMap(today => [today, addDays(today, -1)].map(on => {
      const days = moveDays(today, on)
      return { today, on, days, labels: days.map(shortLabel), pickerFirstDay: pickerFirstDay(today, on) }
    }))
    const SAT_MON = ['2026-11-28', '2026-11-30'], MON_ONLY = ['2026-11-30']
    const wantedDays: Record<string, string[]> = { '2026-11-23': SAT_MON, '2026-11-24': SAT_MON, '2026-11-25': SAT_MON, '2026-11-26': SAT_MON, '2026-11-27': MON_ONLY, '2026-11-28': MON_ONLY, '2026-11-29': [] }
    const wantedLabels: Record<string, string[]> = { '2026-11-28': ['Sat 11/28'], '2026-11-30': ['Mon 11/30'] }
    for (const c of cases) {
      const days = wantedDays[c.today]!
      expect(`draft/move-days ${c.today} on ${c.on}`, [c.days, c.pickerFirstDay], [days, addDays(c.today, 1)])
      expect(`draft/move-days ${c.today} labels`, c.labels, days.map(d => wantedLabels[d]![0]))
    }
    expect('draft/move-days: how many', cases.length, 14)
    put('draft/move-days.json', cases)
  }

  // draft/move-words.json: the row's label, the notice, the accessible names, and the refusals of Move to and Another day.
  {
    const words = {
      labels: ([[1, 1], [2, 2], [1, 2], [2, 3]] as const).map(([todos, items]) => [todos, items, moveLabel(todos, items)]),
      moved: ([[1, '2026-11-30', 0], [2, '2026-11-30', 0], [1, '2026-11-28', 1], [0, '2026-11-28', 2]] as const).map(([moved, date, left]) => [moved, date, left, movedNotice(moved, date, left)]),
      dayNames: ([['Move to', '2026-11-28'], ['Move the to-do to', '2026-11-28'], ['Move 2 to-dos to', '2026-11-30']] as const).map(([label, date]) => [label, date, moveDayLabel(label, date)]),
      anotherDay: ['Move to', 'Move the to-do to', 'Move 2 to-dos to'].map(label => [label, moveAnotherDayLabel(label)]),
      moveTo: draftWords.moveTo,
      anotherDayTitle: draftWords.anotherDay,
      notMovedLater: draftWords.notMovedLater,
      notMovedElsewhere: draftWords.notMovedElsewhere,
    }
    expect('draft/move-words', words, {
      labels: [[1, 1, 'Move to'], [2, 2, 'Move to'], [1, 2, 'Move the to-do to'], [2, 3, 'Move 2 to-dos to']],
      moved: [[1, '2026-11-30', 0, 'Moved to Mon, Nov 30'], [2, '2026-11-30', 0, 'Moved 2 to Mon, Nov 30'], [1, '2026-11-28', 1, 'Moved to Sat, Nov 28 · 1 changed elsewhere'], [0, '2026-11-28', 2, 'Moved to Sat, Nov 28 · 2 changed elsewhere']],
      dayNames: [['Move to', '2026-11-28', 'Move to Sat, Nov 28'], ['Move the to-do to', '2026-11-28', 'Move the to-do to Sat, Nov 28'], ['Move 2 to-dos to', '2026-11-30', 'Move 2 to-dos to Mon, Nov 30']],
      anotherDay: [['Move to', 'Move to another day'], ['Move the to-do to', 'Move the to-do to another day'], ['Move 2 to-dos to', 'Move 2 to-dos to another day']],
      moveTo: 'Move to', anotherDayTitle: 'Another day', notMovedLater: 'Not moved · pick a later day', notMovedElsewhere: 'Not moved · changed elsewhere',
    })
    put('draft/move-words.json', words)
  }

  // draft/more-open.json: the fold of the open to-dos the draft lists but does not place, and the notice of adding one.
  {
    const moreOpen = {
      words: [1, 3, 12].map(n => [n, moreOpenWords(n)]),
      add: ['Fix the bike', 'Call “Mom”'].map(t => [t, addOpenLabel(t)]),
      added: draftWords.added,
      addToday: draftWords.addToday,
    }
    expect('draft/more-open', moreOpen, { words: [[1, '1 more open'], [3, '3 more open'], [12, '12 more open']], add: [['Fix the bike', 'Add Fix the bike to today'], ['Call “Mom”', 'Add Call “Mom” to today']], added: 'Added', addToday: 'Add to today' })
    put('draft/more-open.json', moreOpen)
  }

  // draft/actions/<name>.json: the draft's commands as the server takes or refuses them.
  // `{ before, pageId, itemIds, today, action, receipt, refusal, after, ticket }`: `action` is the web's builder's, applied as
  // is; `after` is as the browser gets it, with the Undo marker `{ operationId: "cmd-<name>", revision }` (`after` is
  // `before` when refused); `ticket` is draftTicket's for a skip, read from `after`.
  {
    const flights = taskOf('y1'), bed = taskOf('bed'), headingId = `${todayPage}:h0`, slotId = `${todayPage}:r0`
    /** Yesterday's plan row of "Book the flights" (planned Wed 11/25); "Buy a dog bed" on Errands, not planned. */
    const actionWorld = (items: DraftItem[]) => {
      const h = harness()
      h.day(YESTERDAY)
      saveRows(h, YESTERDAY, plan('y1', 'Book the flights', YESTERDAY))
      errands(h); errandRows(h, ['bed', 'Buy a dog bed'])
      h.day(TODAY)
      setDraft(h, todayPage, 'ready', items, { recipe: DRAFT_RECIPE, allowedTaskIds: [flights, bed] })
      return h
    }
    const carried = (id: string, taskId: string, extra: Partial<DraftItem> = {}) => draftItem(id, { anchor: headingId, taskId, ...extra })
    const line = (id: string, words: string, type = 'bulletListItem') => draftItem(id, { anchor: headingId, block: lineBlock(`b-${id}`, type, words) })
    const mix = () => [carried('i1', flights), carried('i2', bed), line('i3', 'Stretch')]
    const itemOf = (ws: Workspace, id: string) => draftOf(ws, todayPage)!.items.find(i => i.id === id)!
    const todayRows = (ws: Workspace) => pageNodes(ws.pages.find(p => p.id === todayPage)!)
    const actionCase = (name: string, h: World, itemIds: string[], action: Action, skip: boolean, extra?: (r: { after: Workspace; receipt: unknown; refusal: string | null }) => Record<string, unknown>) => {
      const before = forBrowser(h.ws)
      let receipt: unknown = null, refusal: string | null = null, after = before
      try {
        const result = applyCommand(h.ws, { operationId: `cmd-${name}`, expectedRevision: h.ws.revision, action })
        h.ws = result.workspace
        after = forBrowser(result.workspace)
        receipt = result.receipt
        if (action.type === 'undo' ? after.undo !== undefined : after.undo?.operationId !== `cmd-${name}`) throw new Error(`draft/actions ${name}: the Undo marker is not what the command leaves`)
      } catch (e) {
        if (!(e instanceof DomainError)) throw e
        refusal = e.message
      }
      const ticket: DraftTicket | null = skip && !refusal ? draftTicket(after, todayPage, itemIds, `cmd-${name}`) : null
      put(`draft/actions/${name}.json`, { before, pageId: todayPage, itemIds, today: TODAY, action, receipt, refusal, after, ticket, ...extra?.({ after, receipt, refusal }) })
      return { before, after, receipt: receipt as { message: string } | null, refusal, ticket }
    }
    const apply = (name: string, h: World, itemIds: string[]) => actionCase(name, h, itemIds, applyDraftAction(todayPage, itemIds, TODAY), false)
    const skip = (name: string, h: World, itemIds: string[]) => actionCase(name, h, itemIds, skipDraftAction(todayPage, itemIds), true)

    {
      const h = actionWorld([carried('i1', flights)])
      const r = apply('apply-a-carried-to-do-after-its-anchor', h, ['i1'])
      const rows = todayRows(r.after)
      expect('draft/actions apply-a-carried-to-do-after-its-anchor', [r.receipt?.message, rows[0]!.id, rowTaskId(rows[1]!), rowRole(rows[1]!), plannedOn(r.after, flights), itemOf(r.after, 'i1').state], ['Applied', headingId, flights, 'plan', TODAY, 'applied'])
      // undo-an-apply: its `before` is the apply's `after`.
      const u = actionCase('undo-an-apply', h, ['i1'], { type: 'undo', targetOperationId: 'cmd-apply-a-carried-to-do-after-its-anchor' }, false)
      expect('draft/actions undo-an-apply', [itemOf(u.after, 'i1').state, todayRows(u.after).some(n => rowTaskId(n) === flights), plannedOn(u.after, flights)], ['open', false, YESTERDAY])
    }
    {
      const h = actionWorld([carried('i1', flights, { anchor: slotId, place: 'fill' })])
      const r = apply('apply-fills-an-empty-slot', h, ['i1'])
      const row = todayRows(r.after).find(n => rowTaskId(n) === flights)
      if (row?.id !== slotId) throw new Error(`draft/actions apply-fills-an-empty-slot: the row must keep the slot's id ${slotId}, has ${row?.id}`)
      expect('draft/actions apply-fills-an-empty-slot', itemOf(r.after, 'i1').row, slotId)
    }
    {
      const h = actionWorld([line('i1', 'Call the vet', 'task')])
      const r = apply('apply-a-new-to-do', h, ['i1'])
      const task = r.after.tasks.find(t => t.title === 'Call the vet')
      expect('draft/actions apply-a-new-to-do', [r.before.tasks.some(t => t.title === 'Call the vet'), task?.createdOn, task && plannedOn(r.after, task.id)], [false, TODAY, TODAY])
    }
    {
      const h = actionWorld([line('i1', 'Stretch')])
      const r = apply('apply-a-line', h, ['i1'])
      const row = todayRows(r.after).find(n => inlineText(n.content) === 'Stretch')
      if (!row?.id.startsWith('brought:') || itemOf(r.after, 'i1').row !== row.id) throw new Error(`draft/actions apply-a-line: the line must be a brought: row the item names, is ${row?.id}`)
    }
    {
      const h = actionWorld(mix())
      h.run({ type: 'task-status', taskId: bed, status: 'done', today: TODAY })
      const r = apply('apply-all-partly', h, ['i1', 'i2', 'i3'])
      const applied = draftOf(r.after, todayPage)!.items.filter(i => i.state === 'applied').map(i => i.id)
      if (applied.length !== 2) throw new Error(`draft/actions apply-all-partly: exactly two must be applied, got ${applied}`)
      expect('draft/actions apply-all-partly', [r.receipt?.message, applied], ['Applied 2', ['i1', 'i3']])
    }
    {
      const h = actionWorld([carried('i1', flights)])
      h.run(applyDraftAction(todayPage, ['i1'], TODAY))
      expect('draft/actions apply-nothing', apply('apply-nothing', h, ['i1']).refusal, 'Nothing to apply')
    }
    {
      const h = actionWorld([carried('i1', flights)])
      const r = skip('skip-one', h, ['i1'])
      expect('draft/actions skip-one', [r.receipt?.message, r.ticket], ['Skipped', { itemIds: ['i1'], skippedBy: 'cmd-skip-one', seen: { i1: YESTERDAY } }])
    }
    {
      const h = actionWorld(mix())
      const r = skip('dismiss-a-mix', h, ['i1', 'i2', 'i3'])
      expect('draft/actions dismiss-a-mix', [r.receipt?.message, r.ticket], ['Skipped 3', { itemIds: ['i1', 'i2', 'i3'], skippedBy: 'cmd-dismiss-a-mix', seen: { i1: YESTERDAY, i2: null } }])
      // reopen-after-a-skip: its `before` is dismiss-a-mix's `after`.
      const o = actionCase('reopen-after-a-skip', h, r.ticket!.itemIds, reopenDraftAction(todayPage, r.ticket!), false)
      expect('draft/actions reopen-after-a-skip', o.receipt?.message, 'Brought back 3')
      for (const id of ['i1', 'i2', 'i3']) { const i = itemOf(o.after, id); if (i.state !== 'open' || 'by' in i) throw new Error(`draft/actions reopen-after-a-skip: ${id} must be open, without by`) }
    }
    {
      const h = actionWorld([carried('i1', flights)])
      h.run(applyDraftAction(todayPage, ['i1'], TODAY))
      expect('draft/actions skip-nothing', skip('skip-nothing', h, ['i1']).refusal, 'Nothing to skip')
    }
    {
      // Skipped, its Undo taken, then applied: the notice's second Undo finds nothing that skip left.
      const h = actionWorld([carried('i1', flights)])
      h.run(skipDraftAction(todayPage, ['i1']), 'skip-1')
      const ticket = draftTicket(h.ws, todayPage, ['i1'], 'skip-1')
      h.run({ type: 'undo', targetOperationId: 'skip-1' })
      h.run(applyDraftAction(todayPage, ['i1'], TODAY))
      const r = actionCase('reopen-after-a-later-change', h, ['i1'], reopenDraftAction(todayPage, ticket), false)
      expect('draft/actions reopen-after-a-later-change', r.refusal, 'Cannot undo after later changes; current values kept')
    }

    // Move to (snooze-draft) and the row's Another day (move-draft). The skip comes first, under the operation `skip-1`.
    // `date`, `moved`, `left` and `notice` are the web's: what the notice says is computed from the result as the web does.
    const skippedWorld = (items: DraftItem[], itemIds: string[]) => {
      const h = actionWorld(items)
      h.run(skipDraftAction(todayPage, itemIds), 'skip-1')
      return { h, ticket: draftTicket(h.ws, todayPage, itemIds, 'skip-1') }
    }
    const NOT_MOVED = { date: null, moved: null, left: null, notice: null }
    const snooze = (name: string, h: World, ticket: DraftTicket, date: string) => {
      let said: { moved: string[] | null; left: number | null; notice: string } | null = null
      const r = actionCase(name, h, ticket.itemIds, snoozeDraftAction(todayPage, ticket, date, TODAY), false, ({ after, refusal }) => {
        const moved = refusal ? null : ticket.itemIds.filter(id => { const i = itemOf(after, id); return i.until === date && i.by === `cmd-${name}` })
        const left = moved ? Object.keys(ticket.seen).length - moved.length : null
        const notice = moved ? movedNotice(moved.length, date, left!) : /later day/i.test(refusal!) ? draftWords.notMovedLater : draftWords.notMovedElsewhere
        said = { moved, left, notice }
        return { date, moved, left, notice }
      })
      return { ...r, ...said! }
    }
    const SAT = '2026-11-28', MON = '2026-11-30'
    {
      const { h, ticket } = skippedWorld([carried('i1', flights)], ['i1'])
      const r = snooze('snooze-one', h, ticket, SAT)
      const i1 = itemOf(r.after, 'i1')
      expect('draft/actions snooze-one', [r.receipt?.message, i1.state, i1.until, i1.by, plannedOn(r.after, flights), r.moved, r.left, r.notice], ['Moved to 2026-11-28', 'skipped', SAT, 'cmd-snooze-one', SAT, ['i1'], 0, 'Moved to Sat, Nov 28'])
      // undo-a-snooze-then-reopen: its `before` is snooze-one's `after`; then the reopen of the same ticket.
      let then: { action: Action; receipt: unknown; refusal: null; after: Workspace } | null = null
      const u = actionCase('undo-a-snooze-then-reopen', h, ['i1'], { type: 'undo', targetOperationId: 'cmd-snooze-one' }, false, () => {
        const action = reopenDraftAction(todayPage, ticket)
        const result = applyCommand(h.ws, { operationId: 'cmd-undo-a-snooze-then-reopen-then', expectedRevision: h.ws.revision, action })
        h.ws = result.workspace
        then = { action, receipt: result.receipt, refusal: null, after: forBrowser(result.workspace) }
        return { ...NOT_MOVED, then }
      })
      const back = itemOf(u.after, 'i1')
      expect('draft/actions undo-a-snooze-then-reopen', [back.state, back.until ?? null, back.by, plannedOn(u.after, flights)], ['skipped', null, 'skip-1', YESTERDAY])
      expect('draft/actions undo-a-snooze-then-reopen then', [(then!.receipt as { message: string }).message, itemOf(then!.after, 'i1').state], ['Brought back', 'open'])
    }
    {
      const { h, ticket } = skippedWorld(mix(), ['i1', 'i2', 'i3'])
      const r = snooze('snooze-a-mix', h, ticket, MON)
      const i3 = itemOf(r.after, 'i3')
      expect('draft/actions snooze-a-mix', [r.receipt?.message, i3.state, i3.by, i3.until ?? null, r.notice], ['Moved 2 to 2026-11-30', 'skipped', 'skip-1', null, 'Moved 2 to Mon, Nov 30'])
    }
    {
      const { h, ticket } = skippedWorld(mix(), ['i1', 'i2', 'i3'])
      h.run({ type: 'plan-task', taskId: bed, date: SAT, today: TODAY })
      const r = snooze('snooze-some-changed', h, ticket, MON)
      expect('draft/actions snooze-some-changed', [r.receipt?.message, r.moved, r.left, r.notice], ['Moved to 2026-11-30', ['i1'], 1, 'Moved to Mon, Nov 30 · 1 changed elsewhere'])
    }
    {
      const { h, ticket } = skippedWorld([carried('i1', flights)], ['i1'])
      h.run({ type: 'plan-task', taskId: flights, date: SAT, from: YESTERDAY, today: TODAY })
      const r = snooze('snooze-planned-elsewhere-since', h, ticket, MON)
      expect('draft/actions snooze-planned-elsewhere-since', [r.refusal, r.notice], ['Changed elsewhere since; nothing moved', 'Not moved · changed elsewhere'])
    }
    {
      const { h, ticket } = skippedWorld([carried('i1', flights)], ['i1'])
      const r = snooze('snooze-not-later', h, ticket, TODAY)
      expect('draft/actions snooze-not-later', [r.refusal, r.notice], ['Pick a later day', 'Not moved · pick a later day'])
    }
    {
      const { h, ticket } = skippedWorld([carried('i1', flights)], ['i1'])
      h.run({ type: 'task-status', taskId: flights, status: 'done', today: TODAY })
      const r = snooze('snooze-nothing-to-move', h, ticket, MON)
      expect('draft/actions snooze-nothing-to-move', [r.refusal, r.notice], ['Nothing to move', 'Not moved · changed elsewhere'])
    }
    const move = (name: string, h: World, date: string) => actionCase(name, h, ['i1'], moveDraftAction(todayPage, 'i1', date, TODAY), false, ({ refusal }) => ({
      date, moved: null, left: null, notice: refusal ? (/later day/i.test(refusal) ? draftWords.notMovedLater : draftWords.notMovedElsewhere) : movedNotice(1, date, 0),
    }))
    {
      const h = actionWorld([carried('i1', flights)])
      const r = move('move-one', h, SAT)
      const i1 = itemOf(r.after, 'i1') as DraftItem & { via?: string }
      expect('draft/actions move-one', [r.receipt?.message, i1.state, i1.until, i1.via, i1.by, plannedOn(r.after, flights)], ['Moved to 2026-11-28', 'skipped', SAT, 'row', 'cmd-move-one', SAT])
      // undo-a-move: its `before` is move-one's `after`.
      const u = actionCase('undo-a-move', h, ['i1'], { type: 'undo', targetOperationId: 'cmd-move-one' }, false, () => NOT_MOVED)
      const back = itemOf(u.after, 'i1') as DraftItem & { via?: string }
      expect('draft/actions undo-a-move', [back.state, back.until ?? null, back.via ?? null, back.by ?? null, plannedOn(u.after, flights)], ['open', null, null, null, YESTERDAY])
    }
    {
      const h = actionWorld([carried('i1', flights)])
      h.run({ type: 'plan-task', taskId: flights, date: SAT, from: YESTERDAY, today: TODAY })
      expect('draft/actions move-not-offered', move('move-not-offered', h, MON).refusal, 'Changed elsewhere since; nothing moved')
    }
    {
      const h = actionWorld([carried('i1', flights)])
      expect('draft/actions move-not-later', move('move-not-later', h, TODAY).refusal, 'Pick a later day')
    }
  }
}

// ---- moving lines: lines/move.json, lines/sections.json, lines/words.json -----------------------------------------------------
// What a long press holds (`sectionRange`), how the chip and the notice word it, and where a drop lands it (`moveInTree`).
// Placed after `expect` (a const above would be read before it is set).
{
  const ln = (id: string, ...children: EditorNode[]): EditorNode => under(para(id, text(id)), ...children)
  const hd = (id: string, level?: unknown): EditorNode => block(id, 'heading', level === undefined ? {} : { level }, [text(id)])
  const shape = (list: readonly EditorNode[]): string => list.map(n => (n.children?.length ? `${n.id}(${shape(n.children)})` : n.id)).join(' ')
  const idsOf = (list: readonly EditorNode[]) => list.map(n => n.id)

  // lines/move.json
  {
    const cases: unknown[] = []
    const moveCase = (name: string, doc: EditorNode[], moving: string[], target: { id: string; place: 'before' | 'after' }, want: string | null, app?: null) => {
      const after = moveInTree(doc, moving, target)
      expect(`lines/move: ${name}`, after ? shape(after) : null, want)
      cases.push({ name, document: JSON.stringify(doc), moving, target, after: after ? JSON.stringify(after) : null, ...(app === undefined ? {} : { app }) })
    }
    const base = [ln('a'), ln('b', ln('b1'), ln('b2')), ln('c'), ln('d')]
    moveCase('a-line-before-a-line', base, ['d'], { id: 'a', place: 'before' }, 'd a b(b1 b2) c')
    moveCase('a-line-after-a-line', base, ['a'], { id: 'c', place: 'after' }, 'b(b1 b2) c a d')
    moveCase('a-line-with-its-children', base, ['b'], { id: 'd', place: 'after' }, 'a c d b(b1 b2)')
    const sections = [ln('p'), heading('h1', 'h1'), ln('x'), ln('y'), heading('h2', 'h2'), ln('z')]
    moveCase('a-heading-s-section', sections, idsOf(sectionRange(sections, 'h1')), { id: 'p', place: 'before' }, 'h1 x y p h2 z')
    const nested = [ln('a', ln('a1'), ln('a2')), heading('h', 'h'), ln('x')]
    moveCase('a-heading-landing-nested', nested, idsOf(sectionRange(nested, 'h')), { id: 'a2', place: 'before' }, 'a(a1 h x a2)')
    moveCase('before-a-first-child', base, ['d'], { id: 'b1', place: 'before' }, 'a b(d b1 b2) c')
    moveCase('a-nested-line-out', base, ['b2'], { id: 'c', place: 'after' }, 'a b(b1) c b2 d')
    moveCase('target-inside-what-is-held', base, ['b'], { id: 'b1', place: 'before' }, null)
    moveCase('target-is-held', base, ['b'], { id: 'b', place: 'after' }, null)
    moveCase('nothing-of-it-on-the-page', base, ['x'], { id: 'a', place: 'before' }, null)
    moveCase('nothing-moving', base, [], { id: 'a', place: 'before' }, null)
    moveCase('a-move-that-changes-nothing', base, ['a'], { id: 'b', place: 'before' }, 'a b(b1 b2) c d')
    expect('lines/move: a move that changes nothing', cases.at(-1) && (cases.at(-1) as { after: string }).after, JSON.stringify(base))
    const withTask = [heading('h1', 'h1'), block('t', 'task', { taskId: 'task-1', role: 'plan', plannedOn: day }, [text('Water the fern')]), heading('h2', 'h2'), ln('z')]
    moveCase('a-to-do-keeps-its-props', withTask, ['t'], { id: 'z', place: 'before' }, 'h1 h2 t z')
    expect('lines/move: a to-do keeps its props', moveInTree(withTask, ['t'], { id: 'z', place: 'before' })!.find(n => n.id === 't')!.props, { taskId: 'task-1', role: 'plan', plannedOn: day })
    const synced = [ln('a'), block('s', 'syncedBlock', { syncId: 'sync-1', rev: 0, key: '', roles: '' }, undefined, [ln('s1'), ln('s2')])]
    moveCase('out-of-a-synced-block', synced, ['s1'], { id: 'a', place: 'before' }, 's1 a s(s2)')
    moveCase('two-held-in-document-order', base, ['c', 'a'], { id: 'd', place: 'after' }, 'b(b1 b2) d a c')
    // The web puts the held line at each place that has the target's id; the app refuses a page whose ids repeat.
    moveCase('a-repeated-target-id', [ln('a'), ln('t'), ln('c'), ln('t')], ['a'], { id: 't', place: 'before' }, 'a t c a t', null)
    expect('lines/move: the cases', cases.length, 16)
    put('lines/move.json', cases)
  }

  // lines/sections.json
  {
    const cases: unknown[] = []
    const sectionCase = (name: string, doc: EditorNode[], id: string, want: string[]) => {
      const held = idsOf(sectionRange(doc, id))
      expect(`lines/sections: ${name}`, held, want)
      cases.push({ name, document: JSON.stringify(doc), id, held })
    }
    const page = [ln('p'), heading('A', 'A'), ln('a1'), block('B', 'heading', { level: 3 }, [text('B')]), ln('b1'), block('C', 'heading', { level: 3 }, [text('C')]), ln('c1'), heading('E', 'E'), ln('e1'), block('G', 'heading', { level: 1 }, [text('G')]), ln('g1'), heading('Z', 'Z')]
    sectionCase('a-paragraph', page, 'p', ['p'])
    sectionCase('a-heading-to-the-next-of-its-level', page, 'B', ['B', 'b1'])
    sectionCase('a-heading-over-deeper-headings', page, 'A', ['A', 'a1', 'B', 'b1', 'C', 'c1'])
    sectionCase('a-deeper-heading-stops-at-a-higher', page, 'C', ['C', 'c1'])
    sectionCase('a-heading-to-the-end', page, 'G', ['G', 'g1', 'Z'])
    sectionCase('a-heading-with-no-level', [ln('q'), hd('N'), ln('n1'), heading('M', 'M'), ln('m1'), hd('O', 1), ln('o1')], 'N', ['N', 'n1', 'M', 'm1'])
    sectionCase('a-level-that-is-not-a-number', [hd('X', 'x'), ln('x1'), hd('Y', 1), ln('y1')], 'X', ['X', 'x1', 'Y', 'y1'])
    sectionCase('a-heading-at-the-end', page, 'Z', ['Z'])
    const inner = [heading('T', 'T'), ln('n', ln('n1'), heading('nh', 'nh'), ln('n2'))]
    sectionCase('a-nested-line', inner, 'n1', ['n1'])
    sectionCase('a-nested-heading', inner, 'nh', ['nh'])
    sectionCase('inside-a-synced-block', [ln('p'), block('s', 'syncedBlock', { syncId: 'sync-1', rev: 0, key: '', roles: '' }, undefined, [ln('in')])], 'in', ['in'])
    sectionCase('missing', page, 'nope', [])
    expect('lines/sections: the cases', cases.length, 12)
    put('lines/sections.json', cases)
  }

  // lines/words.json
  {
    const cases: unknown[] = []
    const wordsCase = (name: string, doc: EditorNode[], id: string, label: string, notice: string) => {
      const held = sectionRange(doc, id)
      expect(`lines/words: ${name}`, [heldLabel(held), lineMovedNotice(held[0]!)], [label, notice])
      cases.push({ name, document: JSON.stringify(doc), id, label: heldLabel(held), notice: lineMovedNotice(held[0]!) })
    }
    const one = (t: string) => [para('a', text(t))]
    const ten = 'abcdefghij'
    wordsCase('a-line', one('Long walk'), 'a', 'Long walk', "Moved 'Long walk'")
    wordsCase('a-heading-and-one-line', [heading('a', 'Notes'), ln('n1')], 'a', 'Notes · 1 line', "Moved 'Notes'")
    wordsCase('a-heading-and-two-lines', [heading('a', 'Notes'), ln('n1'), ln('n2')], 'a', 'Notes · 2 lines', "Moved 'Notes'")
    wordsCase('forty-exactly', one(ten.repeat(4)), 'a', ten.repeat(4), `Moved '${ten.repeat(4)}'`)
    wordsCase('forty-one', one(`${ten.repeat(4)}k`), 'a', `${ten.repeat(3)}abcdefghi…`, `Moved '${ten.repeat(4)}k'`)
    wordsCase('a-space-at-the-cut', one(`${ten.repeat(3)}abcdefgh ijklmnop`), 'a', `${ten.repeat(3)}abcdefgh…`, `Moved '${ten.repeat(3)}abcdefgh ijklmnop'`)
    wordsCase('an-astral-character-at-the-cut', one(`${ten.repeat(3)}abcdefgh\u{1F600}ijklmnopqr`), 'a', `${ten.repeat(3)}abcdefgh\u{1F600}…`, `Moved '${ten.repeat(3)}abcdefgh\u{1F600}ijklmnopqr'`)
    wordsCase('an-empty-line', [para('a')], 'a', 'Empty line', "Moved 'block'")
    wordsCase('spaces-only', one('   '), 'a', 'Empty line', "Moved '   '")
    wordsCase('an-image', [block('a', 'image', { url: 'https://example.com/a.png', name: 'a.png', caption: 'A caption' })], 'a', 'Image', "Moved 'block'")
    wordsCase('a-synced-block', [block('a', 'syncedBlock', { syncId: 'sync-1', rev: 0, key: '', roles: '' }, undefined, [ln('in')])], 'a', 'Synced block', "Moved 'block'")
    wordsCase('a-chip', [para('a', text('Meet '), chip('ev-a', day))], 'a', 'Meet @Oct 22, 2026', "Moved 'Meet @Oct 22, 2026'")
    expect('lines/words: the cases', cases.length, 12)
    put('lines/words.json', cases)
  }
}

// ---- styles/toggle.json: a text style toggled over a selection, by BlockNote's own toggleStyles --------------------------
// The web's toggle is BlockNote's (tiptap's toggleMark), so the cases are its output, run headless: no DOM is needed.
{
  // Stand-ins for the web's two tokens, with the type, props and content of page-editor.tsx:168 (pageRef) and :178
  // (dateMention); the editor here only stores them, so their render is never called.
  const neverDrawn = () => { throw new Error('styles/toggle: a stand-in token is never drawn') }
  const dateMentionSpec = createInlineContentSpec({ type: 'dateMention', propSchema: { eventId: { default: '' }, date: { default: '' }, time: { default: '' } }, content: 'none' } as const, { render: neverDrawn })
  const pageRefSpec = createInlineContentSpec({ type: 'pageRef', propSchema: { pageId: { default: '' }, refId: { default: '' }, newTitle: { default: '' }, lineId: { default: '' }, taskId: { default: '' } }, content: 'none' } as const, { render: neverDrawn })
  const toggleSchema = BlockNoteSchema.create({ blockSpecs: { ...defaultBlockSpecs }, inlineContentSpecs: { ...defaultInlineContentSpecs, dateMention: dateMentionSpec, pageRef: pageRefSpec } })
  type Style = 'bold' | 'italic' | 'underline' | 'strike' | 'code'
  const b = { bold: true }, i = { italic: true }, c = { code: true }
  const linked = (t: string) => link('https://example.com', t)
  const date = chip('e1', '2026-11-27')
  // As BlockNote writes a page link: every prop of its schema.
  const page = { type: 'pageRef', props: { pageId: 'doc-a', refId: 'ref-1', newTitle: '', lineId: '', taskId: '' } }
  // [name, content, range, style, after is null]
  const rows: [name: string, content: string | unknown[], range: [number, number], style: Style, unchanged: boolean][] = [
    ['bold-part-of-plain-words', 'plain words', [0, 5], 'bold', false],
    ['bold-off-a-bold-run', [styled('bold', b), text(' words')], [0, 4], 'bold', false],
    ['bold-over-half-bold', [styled('ab', b), text('cd')], [0, 4], 'bold', false],
    ['bold-over-bold-plain-italic', [styled('ab', b), text('cd'), styled('ef', i)], [0, 6], 'bold', false],
    ['bold-over-italic-and-plain', [styled('ab', i), text('cd')], [0, 4], 'bold', false],
    ['bold-over-bold-and-italic', [styled('ab', b), styled('cd', i)], [0, 4], 'bold', false],
    ['bold-off-bold-beside-code', [styled('a', b), styled('b', c)], [0, 2], 'bold', false],
    ['bold-skips-code', [styled('a', c), text('b')], [0, 2], 'bold', false],
    ['code-clears-other-styles', [styled('ab', { strike: true, textColor: 'red' }), text('cd')], [0, 4], 'code', false],
    ['code-off', [styled('abcd', c)], [0, 4], 'code', false],
    ['code-over-code-and-bold', [styled('ab', c), styled('cd', b)], [0, 4], 'code', false],
    ['code-drops-a-link', [text('go '), linked('site')], [0, 7], 'code', false],
    ['strike-inside-a-link', [linked('site')], [1, 3], 'strike', false],
    ['italic-over-words-a-chip-and-a-link', [text('see '), date, text(' and '), linked('site')], [0, 14], 'italic', false],
    ['bold-over-a-chip-alone', [text('a '), date, text(' b')], [2, 3], 'bold', true],
    ['bold-off-bold-beside-a-chip', [styled('ab', b), date], [0, 3], 'bold', false],
    ['italic-keeps-a-colour', [styled('ab', { textColor: 'red' })], [0, 2], 'italic', false],
    ['underline-orders-the-styles', [styled('ab', { bold: true, italic: true })], [0, 2], 'underline', false],
    ['bold-on-unjoined-runs', [text('ab'), text('cd')], [2, 4], 'bold', false],
    ['empty-range', [text('plain words')], [2, 2], 'bold', true],
    ['bold-over-an-emoji', [text('a\u{1F600}b')], [1, 3], 'bold', false],
    ['italic-over-a-page-link', [text('see '), page, text(' now')], [0, 9], 'italic', false],
  ]
  // Stored apart on purpose: BlockNote would join them, which is what the case shows.
  const notAsWritten = new Set(['bold-part-of-plain-words', 'bold-on-unjoined-runs'])
  const cases = rows.map(([name, content, range, style]) => {
    const editor = BlockNoteEditor.create({ schema: toggleSchema })
    editor.replaceBlocks(editor.document, [{ type: 'paragraph', content } as PartialBlock<typeof toggleSchema.blockSchema, typeof toggleSchema.inlineContentSchema, typeof toggleSchema.styleSchema>])
    const before = JSON.stringify(editor.document)
    if (!notAsWritten.has(name)) expect(`styles/toggle: ${name}: the content as BlockNote writes it`, editor.document[0]!.content, content)
    // A paragraph's words start at 3: inside the doc, its block group, the block's container and the paragraph.
    editor._tiptapEditor.commands.setTextSelection({ from: 3 + range[0], to: 3 + range[1] })
    editor.toggleStyles({ [style]: true })
    const after = JSON.stringify(editor.document) === before ? null : editor.document[0]!.content
    return { name, content, range, style, after }
  })
  expectRows('styles/toggle', cases.map((c, n) => [c.name, c.after === null, rows[n]![4]]))
  expect('styles/toggle: the cases', cases.length, 22)
  put('styles/toggle.json', cases)
}

// ---- README ------------------------------------------------------------------------------------------------------------
files.set('README.md', `# Core cases

The cases the native app (\`native/\`) is held to, made from the TypeScript domain in \`src/domain\` so the two cannot drift.

- \`documents/\`: \`{ "document": string }\`, a page's stored string, one case per file. \`day-with-everything.json\` is the day page of 2026-10-22.
- \`workspaces/\`: the workspace around a document, as the app holds it (what the server sends: no receipts, no undo copy, pages without their synced lines).
- \`inline-text/cases.json\`: \`{ content, pageDate, text }\`, what \`inlineText\` reads from inline content.
- \`changes/\`: \`{ before, changes, after }\`, a workspace, the changes a command made, and the workspace they give (\`null\` when \`changes.from\` is not \`before.revision\`).
- \`commands/\`: \`{ before, action, rows: { tasks }, after }\`, a workspace, a command, the tasks it is predicted to change, and the workspace after it (\`after\` is \`before\` when the server refuses it).
- \`day-page/cases.json\`: \`{ name, workspace, date, live, trashed }\`, the id of a date's live day page and of its latest page in Trash (\`null\` for none). A page whose \`trashedAt\` is \`""\` is live and in no Trash (the web's \`isTrashed\` is \`Boolean(trashedAt)\`): \`an-empty-trash-stamp-is-live\` and \`an-older-page-in-trash-and-an-empty-stamp\` hold one, written by hand, since the server never writes it.
- \`day-page/states.json\`: \`{ name, workspace, date, today, state }\`, the day screen's branch (\`dayScreenState\`): \`page\` (a live page), \`future\` (none, a day after today), \`trash\` (none, a page of the date in Trash), \`make\` (none). Its today is the area's day, Thu 2026-10-22. The cases named \`an-empty-trash-stamp-…\` hold a day page whose \`trashedAt\` is \`""\`, written by hand (the server never writes one): the web reads it as live, so it is \`page\` on any day.
- \`written-days/cases.json\`: \`{ name, workspace, days }\`, the days \`writtenDays\` counts, sorted.
- \`labels/cases.json\`: \`{ name, workspace, action, label }\`, what the outbox's \`labelFor\` says of a change.
- \`content-key/cases.json\`: \`{ name, document, key }\`, a page's stored string and its \`pageContentKey\` (a synced block is stored without its lines, and the key is of that form).
- \`saves/\`: one file per save. \`{ before, operationId, expectedRevision, action, after, message }\` for a \`save-editor\` the server takes, \`{ before, operationId, expectedRevision, action, refused }\` for one it refuses (the domain's message). \`same-operation-twice.json\` also has \`second: { message, after }\`, the answer to the same command sent again.
- \`today/cases.json\`: \`{ timezone, at, day }\`, the local day of an instant in a time zone.

The to-do row. The script runs in a fixed time zone and never reads the clock; every case states its \`today\`, which is Thu 2026-11-26 unless it says otherwise.

- \`dates/words.json\`: \`{ date, today, daysBetween, weekday, shortLabel, longLabel, near, sinceLabel, nextDayLabel }\`, a date worded the web's ways.
- \`dates/tags.json\`: \`{ name, deadlineOn, attentionOn, today, pageDate, planned, text, passed }\`, \`taskDateTag\` and \`deadlinePassed\` for each shape of a to-do's dates on today's page, a past page and a future page, planned and not.
- \`dates/chip-labels.json\`: \`{ name, date, time, today, pageDate, chipLabel, pickerLabel, relativeDay, mentionText }\`, the words of a date chip (\`chipLabel\`), of the picker's date (\`pickerLabel\`, with the year of \`pageDate\`, or of \`today\` when the page has none), of its relative word (\`relativeDay\`) and of the chip as stored text (\`mentionText\`); \`time\` is \`null\` or \`""\` for none.
- \`lists/slash.json\`: \`{ name, query, onTemplate, items }\`, \`slashItems\` for \`query\` with smart notes off: the items the web's \`/\` menu lists, each \`{ title, aliases }\`, in order. The app lists nine of them (Task, Bullet List, Heading 2, Heading 1, Heading 3, Quote, Numbered List, Body, Separator) and asserts the subset of each case that names them, whatever its \`onTemplate\`; Page, Link to page, Database, Button, Synced block, Smart note, Image, File and CSV are the web's alone.
- \`dates/reading.json\`: \`{ name, anchor, query, reading, mayRead }\`, what a \`@\` query reads as (\`readDate\`: \`{ date, time, used }\`, \`time\` \`null\` for none and \`used\` the UTF-16 units of the query it used, or \`null\`) and whether typing on could still reach a reading (\`mayRead\`), anchored on \`anchor\`, the page's date.
- \`lists/at.json\`: \`{ name, query, today, pageDate, composing, items }\`, \`dateItems\`: the \`@\` list's rows, or \`null\` when it closes. A row is \`{ kind: "date", title, badge, reading }\` or the hint \`{ kind: "hint", title, subtext }\`; the list reads against \`pageDate\`, or \`today\` when the page has none (\`null\`), and its badges are worded from \`today\`.
- \`chips/made.json\`: \`{ name, content, range, reading, eventId, pageDate, after, caret }\`, \`withDateChip\`: the line's stored words \`content\` with \`range\` (\`@query\`, \`[start, end]\` in UTF-16 units, a token one unit) made into the chip \`{ type: "dateMention", props: { eventId, date, time } }\` (\`time\` \`""\` for none) and the words after it, as the web's editor saves them; \`reading\` is \`readDate\` of the query on \`pageDate\`, \`caret\` the line offset after the chip and its added words.
- \`styles/toggle.json\`: \`{ name, content, range, style, after }\`, BlockNote's \`toggleStyles\` over \`range\` (UTF-16 units, a token one unit) in a line holding \`content\`; \`after\` the line's content written after it, \`null\` when nothing changed.
- \`rows/menus.json\`: \`{ name, status, role, planned, pageDate, today, menu }\`, what \`rowMenu\` offers (\`null\` for nothing).
- \`rows/another-day.json\`: \`{ today, options }\`, \`anotherDayOptions\` for a week of days.
- \`rows/marks.json\`: \`{ name, workspace, pageId, blockId, today, planned, marks }\`, what \`rowMarks\` says of one row (its role and plan day are the block's props); \`planned\` is the \`plannedOn\` of every to-do of the workspace.
- \`rows/third-group.json\`: \`{ name, workspace, pageId, blockId, taskId, today, menu, group }\`, the third group of one day row's menu (\`rowThirdGroup\`): \`menu\` is whether \`rowMenu\` offers the row anything, \`group\` is \`null\` for a done or cancelled to-do, else \`{ items: [{ label, intent }] }\`: \`Blocked by…\` (with the count of its linked blockers that are still to-dos) as \`blockers\`, then \`Repeat…\` (its label when it repeats or has words) as \`repeat\`, none for a to-do with no words that does not repeat.
- \`lines/move.json\`: \`{ name, document, moving, target: { id, place }, after, app? }\`, \`moveInTree\` on a page's stored string: \`after\` is the stored string it gives, or \`null\` when nothing would move. \`app\` is present only where the app's answer differs from the web's (\`a-repeated-target-id\`: the web puts the moved line at every place that has the target's id, the app answers \`null\`).
- \`lines/sections.json\`: \`{ name, document, id, held }\`, \`sectionRange\`: the ids a long press on \`id\` holds, in order (\`[]\` for none).
- \`lines/words.json\`: \`{ name, document, id, label, notice }\`, the words of a hold on \`id\` (\`sectionRange\`'s lines): \`label\` is \`heldLabel\` (the drag chip) and \`notice\` is \`movedNotice\` of the first line held.
- \`carried/cases.json\`: \`{ name, workspace, taskId, today, since, label }\`, \`carriedSince\` and its \`Since\` words (\`null\` for none).
- \`repeats/words.json\`: \`{ rule, words, markName, menuLabel }\`, a repeat rule in words, as the mark's name, and as the menu item's label (\`repeatMenuLabel\`).
- \`blockers/cases.json\`: \`{ name, workspace, blocked, words }\`, each blocked to-do's blockers in link order and the words drawn.
- \`notices/cases.json\`: \`{ name, intent, task, day, today, receipt, plannedAfter, text }\`, the notice \`rowNoticeText\` gives a row action.
- \`notices/fixed.json\`: \`{ plannedForToday, notDone, undone, cantUndo, couldntUndo }\`, the row's five fixed notices (\`rowNotices\`).
- \`actions/\`: one file per row command. \`{ before, intent, taskId, day, today, action, receipt, after, plannedAfter, notice }\` for one the server takes (\`action\` is the web's \`rowAction\`, \`after\` holds the Undo marker \`{ operationId: "cmd-<name>", revision }\`; \`undo\` has no intent and \`plan-for-today-from-a-reference-row\` the button's own notice), \`{ before, operationId, today, action, refused, notice }\` for one it refuses.

The morning: the strip above a day's page. Today is Thu 2026-11-26 here too.

- \`events/cases.json\`: \`{ name, workspace, day, events, unreadablePageId? }\`, the day's events as \`dayEvents\` reads them from the pages (\`[{ id, title, date, time, line: { pageId, lineId } }]\`). \`unreadablePageId\` names a page holding a node whose \`props\` is not an object: the web reads that page's chips, the app reads nothing of it.
- \`events/times.json\`: \`{ time, text }\`, \`shortTime\`, the strip's time.
- \`events/lines.json\`: \`{ name, events, line }\`, the strip's events line (\`eventsLine\`: \`{ text, more }\`, \`null\` for no events).
- \`events/headings.json\`: \`{ name, document, headingId }\`, the page's top-level heading titled Events (\`eventsHeading\`; \`null\` for none).
- \`events/rows.json\`: \`{ times: [{ time, text }], cases: [{ name, workspace, pageId, day, anchor, rows }] }\`. \`times\` is \`rowTime\` (\`null\` for all day). In a case, \`rows\` is \`rowsFor(page, dayEvents(workspace, day))\`, each \`{ eventId, time, title, here, untitled, place, taskId, tap }\` (\`title\` is \`Untitled event\` for none, \`here\` is the chip being on this page, \`place\` is \`backLabel\`); \`anchor\` is \`eventsAnchor\` when there are rows, else \`null\`. \`tap\` is the app's rule over \`resolveLine\`: \`{ pageId, blockId, date }\` when the line is now (\`live\` or \`moved\`) on a day page not in Trash, else \`null\`. A case whose \`pageId\` is \`null\` (\`a-later-day-without-a-page\`) is a later day with no page: \`rows\` is every event of \`dayEvents\`, none left out, \`here\` false, \`place\` \`backLabel\` with no page, and \`anchor\` \`eventsAnchor\` of an empty document.
- \`events/targets.json\`: \`{ name, workspace, target: { pageId, lineId, taskId? }, resolved: { state, pageId, blockId, day } }\`, \`resolveLine\` (\`blockId\` \`null\` when absent; \`day\` the resolved page's date when it is a day page, else \`null\`).
- \`facts/cases.json\`: \`{ name, workspace, date, today, facts }\`, what \`dayFacts\` says of a day (\`null\`: no strip): \`{ events, dueSoon, notToday }\`, each row \`{ taskId, words, tag, setAside }\` with \`tag\` \`""\` for none.
- \`notices/strip.json\`: \`{ date, today, text }\`, the notice \`planOnNotice\` gives Bring back and Another day.
- \`facts-actions/\`: one file per strip command. \`{ before, taskId, date, today, action, receipt, after, notice }\`: \`action\` is the web's \`planOnAction\`, \`after\` holds the Undo marker \`{ operationId: "cmd-<name>", revision }\`, \`notice\` is \`planOnNotice\`'s.

The Tasks screen (\`task-lists.ts\`). Today is Thu 2026-11-26 here too.

- \`tasks/lists.json\`: \`{ name, workspace, today, view, held, sections, empty }\`, \`taskListSections\`: one list as the screen draws it, \`held\` the to-dos whose tick is held. A section is \`{ date, title, rows }\` (\`date\` and \`title\` \`null\` for a list that is not Upcoming); a row is \`{ taskId, words, depth, parent, tag, passed, setAside, repeat, blockedBy, repeatLabel, blockedByLabel, blockers }\` (\`parent\` the title of the parent outside the list, \`tag\` \`null\` for none). The last three are the row's third group (\`listRowThirdGroup\`): \`repeatLabel\` is \`repeatMenuLabel\` when the to-do repeats or has words, else \`null\`; \`blockedByLabel\` is \`blockedByLabel\` (\`Blocked by…\`, or with the count of its linked blockers that are still to-dos); \`blockers\` are its blockers in force in link order, each \`{ taskId, words, line }\`, \`line\` \`{ pageId, lineId }\` from \`todoLine\` or \`null\`. \`repeatLabel\` is \`null\` in no listed row: no list holds a to-do with no words (\`the-third-group\` asserts it). \`the-third-group\` holds a to-do with no words that repeats (absent from the rows), one that repeats, one that does not, and a to-do blocked by one on today's page and one on a document. \`empty\` is the view's sentence whether or not the list is empty. \`taskListSections\` composes from the same pieces what the screen composes inline; the one known difference is a tick in its \`saving\` phase, where the screen already draws the row done and hides its repeat mark, which the composer (reading the workspace) does not. No case touches that phase. In \`a-held-done-repeating-to-do-shows-no-mark\` the repeat has already moved to its successor to-do, so the mark is absent because the repeat left this to-do, which is what the web shows; the composer's own done branch is not what that case exercises.
- \`tasks/tree.json\`: \`{ name, workspace, ids, rows: [{ id, depth, outsideParent }], chosen? }\`, \`asTaskTree\` over \`taskAncestry\` for the listed ids; \`chosen\` (\`two-day-pages-of-one-date\`) is the id of the page \`taskAncestry\` read the to-do's place from. That case is a recorded answer, not a rule the web states: the web's comparator for equal dates never answers 0, so the result depends on the engine's sort for pages in this array order (and for three or more such pages it is the last).
- \`tasks/menus.json\`: \`{ paused, plannedToday, today, groups }\`, \`listRowMenu\`'s two groups for each \`today\` of a week (an item's \`intent\` is \`{ kind: "plan", date }\`, \`{ kind: "not-today" }\` or \`{ kind: "pick" }\`).
- \`tasks/words.json\`: \`{ views, empty, loading, upcoming, markDone, actions, parentLine }\`: \`[view, label]\`, \`[view, sentence]\`, the loading words, \`[kinds, deadlineOn, today, text]\` (\`upcomingLabel\`), \`[title, text]\` for \`markDoneLabel\` and \`actionsLabel\`, and \`[title, text]\` for \`parentLine\` (\`null\` for a blank title).
- \`tasks/collation.json\`: \`{ order, pairs }\`, the 95 printable ASCII characters sorted by \`localeCompare(…, 'en-US')\`, and \`[a, b, sign]\` for each ordered pair of some id and date forms, which is how \`getUpcomingByDate\` orders them.
- \`tasks/actions/\`: one file per Tasks command. \`{ before, taskId, today, action, receipt, after, notice }\` as \`facts-actions/\`'s, \`action\` the web's \`planOnAction\` with no \`from\`: a to-do planned today and moved to another day keeps its row on today's page, so the web's Today still lists it.

The repeat editor and the blocker picker (\`todo-repeat-view.ts\`, \`repeat-words.ts\`, \`blockers-view.ts\`). Today is Thu 2026-11-26 unless a case says otherwise. A repeat written by hand is \`{ id: "r1", taskId: "t1", slot, start, every, interval, from, createdAt }\` plus its \`weekdays\` or \`until\`.

- \`repeats/editor.json\`: \`{ name, repeat, edit, today, rule }\`, \`ruleAfter(repeat, edit, today)\`: the rule one edit sends. \`repeat\` is \`null\` for a to-do that does not repeat; \`edit\` is \`{ field, value }\` (\`every\`, \`interval\`, \`weekdays\`, \`from\`, \`ends\`, \`until\`); \`rule\` is ABSENT when nothing is sent and \`null\` for off (two different answers: a reader must not decode it with anything that merges a missing key and \`null\`), else its keys in the order \`every\`, \`interval\`, \`from\`, then \`weekdays\` and \`until\` when present.
- \`repeats/fields.json\`: \`{ repeat, weekStart, fields, weekOrder }\`, \`repeatFields(repeat)\` (\`{ every, interval, showWeekdays, from, ends, until }\`, \`repeat\` \`null\` for none) and \`inWeekOrder([0, 1, 2, 3, 4, 5, 6], weekStart)\`, the weekdays in the order the editor draws them.
- \`repeats/next.json\`: \`{ name, repeat, today, weekStart, line }\`, \`nextLine\`, the editor's last line.
- \`repeats/actions/\`: one file per repeat command. \`{ before, taskId, today, at, action, receipt, refusal, after }\`: \`action\` is \`set-todo-repeat\` as the web sends it, applied as is with the operation id \`cmd-<name>\`; \`receipt\` is \`null\` and \`refusal\` the server's message when it is refused, and \`after\` is then \`before\`; otherwise \`after\` holds the Undo marker \`{ operationId: "cmd-<name>", revision }\`.
- \`blockers/picker.json\`: \`{ name, workspace, taskId, title, label, linked, options, app? }\`, \`blockerPicker(workspace, taskId)\`: the to-do's words as stored, its menu item's label (\`blockedByLabel\`), its linked blockers that are still to-dos in link order, and every option in the workspace's order, \`{ taskId, words, why }\` (\`why\` the reason it would make a loop, from \`loopsFor\`, else \`null\`). \`app\`, in \`two-to-dos-of-one-id\` only, is the options the app lists instead: a list holds a to-do once, the first of its id; the web lists both. That case's second to-do is written by hand (no command makes one).
- \`blockers/search.json\`: \`{ names, query, matches }\`, \`matchOptions\` over options named \`names\`: the names matched, in order (the query and each name trimmed by JavaScript's \`trim()\` and lowercased, a name matching when it holds the query by UTF-16 code units; a query empty after the trim matches every name). The app answers as the web; these cases are chosen so a match by grapheme clusters, or a trim by another set of characters (U+FEFF, U+2028), fails them.
- \`blockers/change.json\`: \`{ linked, picked, add, remove }\`, \`blockerChange(linked, picked)\`: what closing the picker sends.
- \`blockers/actions/\`: one file per link command, as \`repeats/actions/\`'s: \`action\` is \`link-tasks\` as the web sends it, its \`add\` and \`remove\` \`blockerChange\`'s.

The Calendar (\`calendar-days.ts\`). Today is Thu 2026-11-26 here too.

- \`calendar/days.json\`: \`{ name, workspace, from, today, days }\`, \`calendarDays\`: the ten days from \`from\` as the screen draws them, each \`{ date, monthDay, relative, weekday, unopened, card, history, rows }\`. \`relative\` is \`Today\`, \`Tomorrow\`, \`Yesterday\` or \`null\`; \`unopened\` a day after today without a live page (\`!trashedAt\`, so an empty stamp is live); \`card\` \`{ title, preview }\` when the live page's preview is not empty, else \`null\`; \`history\` the sentence of a day before today, else \`null\`; \`rows\` \`getCalendarTasks\` for today and later (none before), each \`{ taskId, words, tag, passed }\` with \`tag\` \`taskDateTag\` on today's page with the planned day (\`null\` for none) and \`passed\` \`deadlinePassed\`. Written by hand in its world: yesterday's, Sunday's and both Dec 3 pages' documents, today's document after its saves (and a reference row of Book the flights), the to-dos with no row (due, done, cancelled, set aside) and the three blank to-dos (a save makes none for a blank row), and the page of 2026-12-02 with an empty trash stamp. \`a-card-is-cut-at-160\` is a world of its own: today's page holds one line of 170 \`a\`, and its card reads 159 and \`…\`. Pinned there: blank, done and cancelled to-dos are never listed; a set-aside to-do due on a day is; a reference row is not a plan row; a to-do whose plan row stays on today's page after it was planned on a later day is listed on both days; a date with a page in Trash and a newer live one shows the live one's card.
- \`calendar/preview.json\`: \`{ name, page, lines, max, preview, app? }\`, \`pagePreview(page, lines, max)\` (\`the-defaults-two-lines-max-120\` calls it with its defaults, which \`lines\` and \`max\` state). \`app\`, where present, is what the app gives instead: the web cuts between the halves of a surrogate pair, and the app drops the lone half.
- \`calendar/words.json\`: \`{ daysShown, loading, history: { withPage, withoutPage }, cards, headers }\`: the days shown, the loading words, a past day's two sentences, \`[date, today, title]\` (\`cardTitle\`) and \`[date, monthDay, fullWeekday]\`.

The day draft. A case that mirrors a web test names it as \`test\` and is built on that test's days (its today is Thu 2026-10-22); the others are on Thu 2026-11-26. Every input is made by the server's commands except these, written by hand because no command makes them: in \`documents.json\`, "an item with no state is not open, so the draft is settled", "ready with no items", "not json" and "the written-days draft: ready, no items, moreOpen empty"; in \`views.json\`, "a draft whose document does not parse", "rows applied before rows were kept" (its items' \`row\` removed), "the draft in Trash" and "a carried to-do with no createdOn has no since".

- \`draft/recipe.json\`: \`{ recipe }\`, the web's \`DRAFT_RECIPE\`: how drafts are made now.
- \`draft/documents.json\`: \`{ name, document, draft, settled, stale }\`, a draft page's stored string as \`draftOf\` reads it (\`null\` when it does not parse, and then no \`settled\` or \`stale\`), with \`draftSettled\` and \`draftStale\`.
- \`draft/planning.json\`: \`{ name, test?, document, tasks, range: { start, end }, planningEnd, moreOpenAfter }\`, \`planningRange\`, \`planningEndIndex\` with \`tasks\` the known task ids, and \`moreOpenAfterIndex\` (\`-1\` for none).
- \`draft/same-words.json\`: \`{ text, words }\`, \`sameWords\`, the words two lines are compared by (lowercased as JavaScript does in English).
- \`draft/views.json\`: \`{ name, test?, workspace, pageId, view }\`, what \`draftView\` shows of the page's draft (\`null\` for none).
- \`draft/skipped.json\`: \`{ name, test, workspace, day, skipped }\`, \`skippedDays\` as \`[taskId, [days]]\` in its order.
- \`draft/skipped-labels.json\`: \`{ days, on, text, full }\`, \`skippedLabel\`, a band's skipped days in words.
- \`draft/line.json\`: \`{ name, view, ask, offline, held, state, words }\`, the line's state (\`draftLineState\`, \`view\` as \`{ status, items: <count> }\` or \`null\`, \`ask\` one of \`in-flight\`, \`lost\`, \`failed\`, \`done\` or \`null\`) and its words (\`draftLineWords\`, with the view's count shown).
- \`draft/notices.json\`: \`{ applied, skipped, notApplied, notSkipped, cantUndo }\`, the notices' words (\`appliedNotice\`, \`skippedNotice\` as \`[n, text]\`, and \`draftWords\`).
- \`draft/more-open.json\`: \`{ words, add, added, addToday }\`, the fold of the open to-dos below the page (\`moreOpenWords\` as \`[n, text]\`), the \`+\` button's accessible name (\`addOpenLabel\` as \`[title, text]\`), and the notice and hover of adding one (\`draftWords\`).
- \`draft/move-days.json\`: \`{ today, on, days, labels, pickerFirstDay }\`, \`moveDays\` (the days Move to and Another day offer after the draft's day \`on\`), their \`shortLabel\`s, and \`pickerFirstDay\`, for each day of a week with \`on\` today and the day before.
- \`draft/move-words.json\`: \`{ labels, moved, dayNames, anotherDay, moveTo, anotherDayTitle, notMovedLater, notMovedElsewhere }\`, the words of Move to and Another day: \`moveLabel\` as \`[todos, items, text]\`, \`movedNotice\` as \`[moved, date, left, text]\`, \`moveDayLabel\` as \`[label, date, text]\`, \`moveAnotherDayLabel\` as \`[label, text]\`, and \`draftWords\`.
- \`draft/actions/\`: one file per draft command. \`{ before, pageId, itemIds, today, action, receipt, refusal, after, ticket }\`: \`action\` is the web's builder's (\`applyDraftAction\`, \`skipDraftAction\`, \`reopenDraftAction\`, \`snoozeDraftAction\`, \`moveDraftAction\`, or an \`undo\`); \`receipt\` is \`null\` and \`refusal\` the server's message when it is refused, and \`after\` is then \`before\`; otherwise \`after\` holds the Undo marker \`{ operationId: "cmd-<name>", revision }\`. \`ticket\` is \`draftTicket\`'s for a skip, read from \`after\`, else \`null\`. The cases of Move to and Another day add \`date\` (the command's, \`null\` for an undo), \`moved\` and \`left\` (a done Move to: the ticket's items moved to \`date\` by this command, and the ticket's to-dos less that count; else \`null\`) and \`notice\` (what the web says: \`movedNotice\`, or a refusal's \`draftWords\`; \`null\` for an undo); \`undo-a-snooze-then-reopen\` adds \`then: { action, receipt, refusal, after }\`, the reopen of the same ticket after the undo.

These files are generated. Never edit them by hand; CI fails when they differ from the domain. To regenerate them:

\`\`\`sh
npm run fixtures
\`\`\`
`)

// ---- write or check ----------------------------------------------------------------------------------------------------
const onDisk = (d: string): string[] => !existsSync(d) ? [] : readdirSync(d).flatMap(n => { const p = join(d, n); return statSync(p).isDirectory() ? onDisk(p) : [p] })
const rel = (p: string) => relative(root, p).split('\\').join('/')
if (process.argv.includes('--check')) {
  const bad: string[] = []
  for (const [path, content] of files) {
    const full = join(dir, path)
    if (!existsSync(full)) bad.push(`${rel(full)} (missing)`)
    else if (readFileSync(full, 'utf8') !== content) bad.push(`${rel(full)} (differs)`)
  }
  for (const full of onDisk(dir)) if (!files.has(relative(dir, full).split('\\').join('/'))) bad.push(`${rel(full)} (stale: the script does not write it)`)
  if (bad.length) { console.error(`fixtures/core is out of date:\n${bad.map(b => `  ${b}`).join('\n')}\nRun: npm run fixtures`); process.exit(1) }
  console.log(`fixtures/core is up to date (${files.size} files)`)
} else {
  for (const [path, content] of files) { const full = join(dir, path); mkdirSync(dirname(full), { recursive: true }); writeFileSync(full, content) }
  console.log(`wrote ${files.size} files to fixtures/core`)
}
