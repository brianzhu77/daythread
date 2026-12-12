#!/bin/sh
# Runs the app's tests (unit and UI) on the one simulator this machine gives to this work, against nine throwaway
# servers started from this checkout, and two proxies in front of two of them, on eleven ports (3741 to 3751):
#   3741  sign-in off, seeded with today's page and its to-dos: "Water the plants", which tests only read, and one for
#         each test that ticks ("Tick me", "Tick me offline", "Tick me twice"); for the to-do row, rows with each
#         kind of mark and one to-do for each test that acts on a row ("Move me", "Set me aside", …)
#   3742  sign-in on (no Supabase behind it: only "who is this?" is asked, and it answers 401)
#   3743  sign-in off, seeded for the strip above the page (slice 1d.1): events on today, to-dos due and started
#         today on yesterday's page, three to-dos set aside; and for the events rows (slice 1d.3a): today's events
#         held on this page under Notes, on a document page and in a to-do's row, and the day after tomorrow with no
#         Events heading and an event of its own; a server of its own, so the rows the tests of 3741 reach
#         do not move down by the strip's height. No draft is seeded: the app asks for one, the server (no model)
#         answers a failed one, and the draft's line reads "Couldn’t draft · Retry" above the strip
#   3744  sign-in off, seeded for the day draft (slice 1d.2a): three to-dos made eight days ago and planned then, one
#         of them skipped in the drafts of four and three days ago, and today's draft written by hand (no model is
#         ever configured): five open suggestions under TODO, and "Fix the bike" (made then, planned on no day) under
#         `1 more open`
#   3745  the same world as 3744, through a proxy that holds each command (POST /api/v1/commands) 3 seconds before
#         passing it on, so a test sees an action while it is out: its row dimmed, the other suggestions held
#   3746  the same world as 3743, through a proxy that counts the app's asks for a day draft (POST /api/v1/day-draft)
#         and answers the count (GET /proxy/count?path=…), so a test sees that Retry asked again; both proxies answer
#         GET /proxy/idle once nothing they hold is open
#   3747  sign-in off, seeded for the Tasks screen (slice 1e.1): to-dos for each of its four lists' rules (a sub-task, a
#         done parent, a weekly repeat, a blocked to-do, two set aside, rows on two dates in Upcoming), one to-do for
#         each test that acts, and forty more on an `Errands` document so `Open` scrolls
#   3748  sign-in off, seeded for the Calendar (slice 1e.2): pages on yesterday, today and tomorrow with written lines
#         (the cards), to-dos planned today and tomorrow and due tomorrow and three days on (the rows and their tags),
#         a chip three days on (the later day's events row), nothing five days on (`Create page`) and no page before
#         yesterday (both history sentences)
#   3749  sign-in off, seeded for the repeat editor (slice 1e.3a): on today's page `Repeat me` (no repeat) and `Stop
#         repeating` (daily) for the tests that write; three repeating to-dos the tests only read (one due days ago, its
#         tag beside the mark; one weekly on two weekdays; one with an end date); forty more on `Errands`; and for the
#         blocker picker and the `Blocked by` line (slice 1e.3b) six more on today's page, one on tomorrow's and one on
#         `Errands`, with four links between them
#   3750  sign-in off, seeded for moving lines (slice 1f.1): today's page with two to-dos under TODO, two lines under
#         Good Stuffs, notes nested to depth 2 under Notes, and two event rows (chips on today, in Notes) under Events
#   3751  sign-in off, seeded for date chips (slice 1f.3a): today's page with a chip in a to-do's row and in notes
#         (tomorrow with a time, yesterday with none, today's, a year and more on in a heading, one in a line that
#         wraps); the tests that tap a pill only read it
# 3741 holds a hand-written empty draft for today, so its tests meet no draft line.
# Each server keeps its SQLite file in a directory under the system temp directory; all are stopped and their
# directories removed on exit, however the run ends, and so are the stores the UI tests made in the app's container.
# Never uses port 3000 or .daythread-local/.
#
# The simulator is named, not numbered: "iPhone 17" on iOS 26.5, or DAYTHREAD_SIMULATOR_NAME and
# DAYTHREAD_SIMULATOR_OS. Its UDID is looked up only to find the app's container when cleaning up.
#
#   native/scripts/ui-test.sh [extra xcodebuild arguments, e.g. -only-testing:DaythreadUITests]
#   native/scripts/ui-test.sh --part a|b [extra xcodebuild arguments]   # only that part's UI test classes (below)
#   native/scripts/ui-test.sh --list-parts   # prints "a: <classes>" and "b: <classes>" after the check; starts nothing
#   native/scripts/ui-test.sh --serve   # the same nine servers and two proxies, seeded, until Ctrl-C; no tests (for looking by hand)
set -eu

native=$(cd "$(dirname "$0")/.." && pwd)
repo=$(dirname "$native")

# The whole run is the app's unit tests (a run with no --part) or one of two parts of the UI test classes, so that no
# run outlasts its watchdog (fifty minutes for one part). Every XCTestCase subclass under native/UITests must be in
# exactly one list; the check below runs first in every mode, so a new class cannot be left out of the whole run.
# Balanced from the per-class times of one whole run (seconds; a: 1693, b: 1304, before ChipsUITests joined b).
part_a="DraftUITests RepeatBlockerUITests TasksUITests WritingUITests DayUITests TickUITests SignInUITests SlashUITests BarUITests"
part_b="CalendarUITests MorningUITests LinesUITests LinesSeedUITests RowUITests DayRowSheetsUITests ChipsUITests"

# What the check sees: top-level native/UITests/*.swift files, and a class declared on one line as a direct XCTestCase
# subclass. A class in a subfolder, declared across two lines or under a custom base class is in no part (only a run
# with no --part would run it).
# Before `class`: any attributes (`@MainActor`, `@available(iOS 17, *)`) and access or final words, in any order.
class_prefix='^[[:space:]]*((@[A-Za-z0-9_]+(\([^)]*\))?|public|internal|open|final|private|fileprivate)[[:space:]]+)*class[[:space:]]+'
class_pattern="${class_prefix}[A-Za-z0-9_]+[[:space:]]*:[[:space:]]*XCTestCase([[:space:],{]|\$)"
found_classes=$(grep -hE "$class_pattern" "$native"/UITests/*.swift \
  | sed -E "s/${class_prefix}([A-Za-z0-9_]+).*/\\4/" | sort -u)
for class in $found_classes; do
  in_a=0 in_b=0
  for listed in $part_a; do [ "$listed" = "$class" ] && in_a=1; done
  for listed in $part_b; do [ "$listed" = "$class" ] && in_b=1; done
  if [ $((in_a + in_b)) -eq 0 ]; then
    echo "ui-test: $class is in neither part_a nor part_b; add it to one" >&2
    exit 1
  elif [ $((in_a + in_b)) -eq 2 ]; then
    echo "ui-test: $class is in both part_a and part_b; keep it in one" >&2
    exit 1
  fi
done
for listed in $part_a $part_b; do
  case " $(echo $found_classes) " in
    *" $listed "*) ;;
    *) echo "ui-test: $listed is listed in a part but is no XCTestCase class under native/UITests" >&2; exit 1 ;;
  esac
done

only_testing=""
case "${1:-}" in
  --list-parts)
    echo "a: $part_a"
    echo "b: $part_b"
    exit 0
    ;;
  --part)
    case "${2:-}" in
      a) classes=$part_a ;;
      b) classes=$part_b ;;
      *) echo "ui-test: --part takes a or b" >&2; exit 1 ;;
    esac
    for class in $classes; do only_testing="$only_testing -only-testing:DaythreadUITests/$class"; done
    shift 2
    ;;
esac
simulator_name=${DAYTHREAD_SIMULATOR_NAME:-iPhone 17}
simulator_os=${DAYTHREAD_SIMULATOR_OS:-26.5}
destination="platform=iOS Simulator,name=$simulator_name,OS=$simulator_os"
today_port=3741
sign_in_port=3742
morning_port=3743
draft_port=3744
slow_draft_port=3745
counted_morning_port=3746
tasks_port=3747
calendar_port=3748
repeats_port=3749
lines_port=3750
chips_port=3751

# The UDID of the named simulator on that iOS, from simctl; empty when there is none.
simulator_udid() {
  xcrun simctl list devices available -j | node --no-warnings --input-type=module -e "
    let text = ''
    for await (const chunk of process.stdin) text += chunk
    const runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-' + process.argv[1].replaceAll('.', '-')
    const device = (JSON.parse(text).devices[runtime] ?? []).find(d => d.name === process.argv[2])
    process.stdout.write(device?.udid ?? '')
  " "$simulator_os" "$simulator_name"
}

for port in $today_port $sign_in_port $morning_port $draft_port $slow_draft_port $counted_morning_port $tasks_port \
  $calendar_port $repeats_port $lines_port $chips_port; do
  if lsof -nP -iTCP:$port -sTCP:LISTEN >/dev/null 2>&1; then
    echo "ui-test: port $port is in use; stop what is listening there first" >&2
    exit 1
  fi
done

work=$(mktemp -d "${TMPDIR:-/tmp}/daythread-ui-test.XXXXXX")
pids=""

clean_up() {
  status=$?
  for pid in $pids; do kill "$pid" 2>/dev/null || true; done
  for pid in $pids; do wait "$pid" 2>/dev/null || true; done
  rm -rf "$work"
  udid=$(simulator_udid 2>/dev/null || true)
  if [ -n "$udid" ]; then
    # simctl finds the container only while the simulator runs, and xcodebuild may have shut it down: read the
    # containers' metadata instead.
    for container in "$HOME/Library/Developer/CoreSimulator/Devices/$udid/data/Containers/Data/Application/"*/; do
      metadata="$container.com.apple.mobile_container_manager.metadata.plist"
      [ -f "$metadata" ] || continue
      if [ "$(plutil -extract MCMMetadataIdentifier raw "$metadata" 2>/dev/null)" = app.daythread.Daythread ]; then
        rm -f "$container/Library/Application Support/Daythread/test-"*
      fi
    done
  fi
  exit $status
}
trap clean_up EXIT
trap 'exit 130' INT TERM

# An explicit import source, so a .daythread-local/ next to the checkout is never read: an empty workspace.
(cd "$repo" && node --no-warnings --input-type=module -e "
  const { createEmptyWorkspace } = await import('./src/domain/workspace.ts')
  process.stdout.write(JSON.stringify(createEmptyWorkspace()))
") >"$work/empty.json"

# start <name> <port> <environment...>: the dev server from this checkout, its own process (no npx in between). Every
# variable the server's model reads (`modelConfig`, `modelBaseUrl` in src/server/model/openrouter.ts) is removed, so no
# server here can call a model whatever the caller's shell exports: an ask for a day draft is answered without one.
start() {
  name=$1 port=$2
  shift 2
  mkdir -p "$work/$name"
  (
    cd "$repo"
    exec env -u DAYTHREAD_AUTH -u OPENROUTER_API_KEY -u OPENROUTER_MODEL -u OPENROUTER_BASE_URL DAYTHREAD_STORAGE=sqlite DAYTHREAD_SQLITE_PATH="$work/$name/workspace.sqlite" \
      DAYTHREAD_LOCAL_DATA_PATH="$work/empty.json" "$@" \
      node node_modules/vite/bin/vite.js --host 127.0.0.1 --port "$port" --strictPort
  ) >"$work/$name.log" 2>&1 &
  pids="$pids $!"
}

# wait_for <port> <status>: until the account route answers with that status.
wait_for() {
  tries=0
  until [ "$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$1/api/v1/account")" = "$2" ]; do
    tries=$((tries + 1))
    if [ $tries -gt 120 ]; then
      echo "ui-test: the server on $1 did not answer $2; its log:" >&2
      cat "$work"/*.log >&2
      exit 1
    fi
    sleep 0.5
  done
}

start today $today_port DAYTHREAD_AUTH=off
start sign-in $sign_in_port SUPABASE_URL=http://127.0.0.1:9 SUPABASE_PUBLISHABLE_KEY=unused
start morning $morning_port DAYTHREAD_AUTH=off
start draft $draft_port DAYTHREAD_AUTH=off
start tasks $tasks_port DAYTHREAD_AUTH=off
start calendar $calendar_port DAYTHREAD_AUTH=off
start repeats $repeats_port DAYTHREAD_AUTH=off
start lines $lines_port DAYTHREAD_AUTH=off
start chips $chips_port DAYTHREAD_AUTH=off
# proxy <name> <listen port> <target port> <held path> <milliseconds>: a proxy in front of one of these servers, on
# 127.0.0.1 only (native/scripts/ui-proxy.mjs: what it holds, counts and answers about itself is told there).
proxy() {
  name=$1
  (
    cd "$repo"
    exec node --no-warnings native/scripts/ui-proxy.mjs "$2" "$3" "$4" "$5"
  ) >"$work/$name.log" 2>&1 &
  pids="$pids $!"
}

# In front of the draft's server, each command 3 seconds late; in front of the morning's, nothing held, its asks for a
# day draft counted.
proxy slow-draft $slow_draft_port $draft_port /api/v1/commands 3000
proxy counted-morning $counted_morning_port $morning_port /api/v1/day-draft 0
wait_for $today_port 200
wait_for $sign_in_port 401
wait_for $morning_port 200
wait_for $draft_port 200
wait_for $slow_draft_port 200
wait_for $counted_morning_port 200
wait_for $tasks_port 200
wait_for $calendar_port 200
wait_for $repeats_port 200
wait_for $lines_port 200
wait_for $chips_port 200

# Today's page in the workspace's own zone, and its to-dos; prints the day, a tab, and the title the app shows for it.
seeded=$(node --no-warnings --input-type=module - "http://127.0.0.1:$today_port" <<'EOF'
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const send = async (operationId, action) => {
  const { workspace, owner } = await read()
  const basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner, basis }
  const reply = await fetch(`${base}/api/v1/commands`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (outcome.status !== 'applied') throw new Error(`${action.type}: ${JSON.stringify(outcome)}`)
  return outcome.receipt
}
// The id of the to-do with these words, read from the workspace as any client reads it.
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const at = new Date().toISOString()
const todayPage = `day:${today}`
await send('ui-test-day', { type: 'ensure-day', date: today })
for (const [index, title] of ['Water the plants', 'Tick me', 'Tick me offline', 'Tick me twice'].entries()) {
  await send(`ui-test-task-${index}`, { type: 'add-task', pageId: todayPage, title })
}

// Slice 1c: rows with marks, each planned today on today's page, and one to-do for each test that acts on a row.
// Nothing here plans a to-do for today with `plan-task`: that is a choice, and it would restart Since.
const planned = (title, dates = {}) => ({ type: 'add-task', pageId: todayPage, title, plannedOn: today, ...dates })
// First, so its row is on the screen with the page at its top: the notice is seen there over an unscrolled page.
await send('ui-test-notice', planned('Show the notice'))
await send('ui-test-due', planned('Pay the rent', { deadlineOn: addDays(today, 1) }))
await send('ui-test-was-due', planned('File the return', { deadlineOn: addDays(today, -3) }))
await send('ui-test-start-due', planned('Book the venue', {
  attentionOn: addDays(today, 4), deadlineOn: addDays(today, 10),
}))
await send('ui-test-repeat-task', planned('Water the fern'))
await send('ui-test-repeat', {
  type: 'set-todo-repeat', taskId: await taskId('Water the fern'), today, at,
  repeat: { every: 'week', interval: 1, from: 'schedule' },
})
await send('ui-test-blocker', planned('Buy paint'))
await send('ui-test-blocked', planned('Paint the fence'))
await send('ui-test-link', {
  type: 'link-tasks', taskId: await taskId('Paint the fence'), add: [await taskId('Buy paint')], remove: [], at,
})
await send('ui-test-cancelled-task', planned('Return the parcel'))
await send('ui-test-cancelled', { type: 'task-status', taskId: await taskId('Return the parcel'), status: 'cancelled', today })

// Carried seven days: made eight days ago on that day's page, then put on today's page by today's draft, as the
// server's own carrying does, so its plan row today is the draft's.
const eightDaysAgo = addDays(today, -8)
await send('ui-test-carried-day', { type: 'ensure-day', date: eightDaysAgo })
await send('ui-test-carried-task', {
  type: 'add-task', pageId: `day:${eightDaysAgo}`, title: 'Renew the passport', plannedOn: eightDaysAgo,
})
const carried = await taskId('Renew the passport')
const firstBlock = await (async () => {
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === todayPage)
  return JSON.parse(page.document)[0].id
})()
await send('ui-test-carry-draft', {
  type: 'set-draft', pageId: todayPage, status: 'ready', moreOpen: [], allowedTaskIds: [carried],
  items: [{ id: 'carry-0', anchor: firstBlock, place: 'after', taskId: carried, source: 'model', state: 'open' }],
})
await send('ui-test-carry', { type: 'apply-draft', pageId: todayPage, itemIds: ['carry-0'], today })

for (const [index, title] of ['Move me', 'Set me aside', 'Cancel me', 'Undo me', 'Pick a day for me'].entries()) {
  await send(`ui-test-act-${index}`, planned(title))
}

// Slice 1d.2a: today's draft, made by hand, ready and empty, so the app asks for none and draws no draft line: the
// rows these tests reach do not move down by the line's height. It replaces the carrying draft above (settled, of an
// older recipe) and keeps its applied item.
await send('ui-test-empty-draft', {
  type: 'set-draft', pageId: todayPage, status: 'ready', items: [], moreOpen: [], allowedTaskIds: [], recipe: 5,
})
const title = new Intl.DateTimeFormat('en-US', {
  timeZone: 'UTC', weekday: 'long', month: 'short', day: 'numeric',
}).format(new Date(`${today}T00:00:00Z`))
process.stdout.write(`${today}\t${title}`)
EOF
)
today=$(printf '%s' "$seeded" | cut -f1)
title=$(printf '%s' "$seeded" | cut -f2)
echo "ui-test: seeded today ($title) on $today_port"

# The morning (slice 1d.1) on its own server, through the server's own commands and saves. Run from the repository
# root so it can import the web's `pageContentKey`, which a save of a page names.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$morning_port" <<'MORNING'
const { pageContentKey } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
// A command (`commands`) or a page's save (`saves`), on the workspace as the server has it now.
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
// Saves the page once, its blocks as `change` gives them back.
const save = async (operationId, pageId, change) => {
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === pageId)
  if (!page) throw new Error(`no page ${pageId}`)
  const document = JSON.stringify(change(JSON.parse(page.document)))
  await post('saves', operationId, { type: 'save-editor', pageId, expectedContent: pageContentKey(page), document })
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const todayPage = `day:${today}`, yesterdayPage = `day:${addDays(today, -1)}`
await send('morning-today', { type: 'ensure-day', date: today })
await send('morning-yesterday', { type: 'ensure-day', date: addDays(today, -1) })

// The events line: `Lunch with Kathy · 10:30 AM Standup with Lu`, `+4 more` (all-day first, then by the time; the
// four after them are 1d.3a's, below).
const text = words => ({ type: 'text', text: words, styles: {} })
const chip = (eventId, time) => ({ type: 'dateMention', props: { eventId, date: today, ...(time ? { time } : {}) } })
const line = (id, content, type = 'bulletListItem') => ({ id, type, props: {}, content, children: [] })
// Under the template's own `Events` heading, which the events line scrolls to; lines of notes at the end, so the page
// is long enough for that heading to reach the top of the screen.
await save('morning-events', todayPage, blocks => {
  const heading = blocks.findIndex(block => block.type === 'heading' && block.content?.[0]?.text === 'Events')
  if (heading < 0) throw new Error("today's template has no Events heading")
  const events = [
    line('morning-standup', [text('Standup with Lu '), chip('morning-standup', '10:30')]),
    line('morning-dentist', [text('Dentist '), chip('morning-dentist', '15:00')]),
  ]
  const notes = Array.from({ length: 16 }, (_, index) => line(`morning-note-${index}`, [text(`A note, ${index + 1}`)]))
  return [...blocks.slice(0, heading + 1), ...events, ...blocks.slice(heading + 1), ...notes]
})
await save('morning-lunch', yesterdayPage, blocks => [
  ...blocks, line('morning-lunch', [text('Lunch with Kathy '), chip('morning-lunch')], 'paragraph'),
])

// Slice 1d.3a: the events rows under today's `Events` heading are the events whose chip is not in that section, each
// timed after 10:30 so the events line keeps its first two and reads `+4 more`: a chip on this page under `Notes`
// (`in Notes`), one on a document page (no tap: the app has no document page to open), and one in a to-do's row under
// `TODO` (its tap goes to the to-do's row on the day it is planned). All at the end of `Notes` but the to-do's.
await save('morning-kids', todayPage, blocks => [
  ...blocks, line('morning-kids', [text('Pick up the kids '), chip('morning-kids', '16:00')]),
])
await send('morning-trip', { type: 'create-document', title: 'Trip notes', body: 'Trip notes', pageId: 'morning-trip' })
await save('morning-flight', 'morning-trip', () => [
  line('morning-flight', [text('Flight to Lisbon '), chip('morning-flight', '17:30')], 'paragraph'),
])
await send('morning-table', { type: 'add-task', pageId: todayPage, title: 'Book the table', plannedOn: today })
{
  const table = await taskId('Book the table')
  await save('morning-table-chip', todayPage, blocks => blocks.map(block =>
    block.type === 'task' && block.props?.taskId === table
      ? { ...block, content: [text('Book the table '), chip('morning-table', '19:00')] } : block))
}
// The day after tomorrow, its `Events` heading taken out, and an all-day chip dated that day on today's `Notes`: its
// page draws the rows under the quiet `Events` label. `Next day` is off on today: the tests reach it by the calendar.
const later = addDays(today, 2), laterPage = `day:${later}`
await send('morning-later-day', { type: 'ensure-day', date: later })
await save('morning-later-heading', laterPage, blocks => {
  const heading = blocks.findIndex(block => block.type === 'heading' && block.content?.[0]?.text === 'Events')
  if (heading < 0) throw new Error("the later day's template has no Events heading")
  return [...blocks.slice(0, heading), ...blocks.slice(heading + 1)]
})
await save('morning-later', todayPage, blocks => [
  ...blocks,
  line('morning-later', [text('Call the plumber '), { type: 'dateMention', props: { eventId: 'morning-later', date: later } }]),
])

// Due soon on today: their rows are on yesterday's page, so none has a row on today's.
await send('morning-due', { type: 'add-task', pageId: yesterdayPage, title: 'Pay the gas bill', deadlineOn: today })
await send('morning-start', { type: 'add-task', pageId: yesterdayPage, title: 'Start the essay', attentionOn: today })
await send('morning-long', {
  type: 'add-task', pageId: yesterdayPage, title: 'Call the insurance company about the claim from last spring',
  deadlineOn: today,
})
// Due soon on yesterday: due the day before it, its row on today's page (so it is not in today's Due soon).
await send('morning-past', {
  type: 'add-task', pageId: todayPage, title: 'Return the library books', deadlineOn: addDays(today, -2),
})

// Not today · 3, each planned today and then set aside, so its row leaves today's page: one for each test that acts.
for (const [index, title] of ['Fix the bike', 'Bring me back later', 'Plan me for later'].entries()) {
  await send(`morning-plan-${index}`, { type: 'add-task', pageId: todayPage, title, plannedOn: today })
  await send(`morning-aside-${index}`, { type: 'not-today', taskId: await taskId(title), date: today })
}
MORNING
)
echo "ui-test: seeded the morning on $morning_port"

# The day draft (slice 1d.2a) on its own server, through the server's own commands and a save, from the repository root
# (it imports `pageContentKey`). Today's draft is a hand-written `set-draft`: no model is ever configured here.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$draft_port" <<'DRAFT'
const { pageContentKey } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const todayPage = `day:${today}`
for (const days of [-8, -4, -3, 0]) await send(`draft-day${days}`, { type: 'ensure-day', date: addDays(today, days) })

// Made eight days ago and planned then: each suggestion's age is that day's short label, `Since` that day once applied,
// and the plan row there is before the skips, so both skips count (`skippedDays` starts again after a plan row).
const made = addDays(today, -8)
for (const [index, title] of ['Call the dentist', 'Book the flights', 'Water the ferns'].entries()) {
  await send(`draft-task-${index}`, { type: 'add-task', pageId: `day:${made}`, title, plannedOn: made })
}
const dentist = await taskId('Call the dentist'), flights = await taskId('Book the flights')
const ferns = await taskId('Water the ferns')
// Made eight days ago and planned on no day: listed by today's draft under `1 more open`, placed nowhere.
await send('draft-more-open', { type: 'add-task', pageId: `day:${made}`, title: 'Fix the bike' })
const bike = await taskId('Fix the bike')

// Skipped in the drafts of four and three days ago: `skipped <weekday>, <weekday>`.
for (const days of [-4, -3]) {
  const pageId = `day:${addDays(today, days)}`
  await send(`draft-skipped-set${days}`, {
    type: 'set-draft', pageId, status: 'ready', moreOpen: [], allowedTaskIds: [ferns], recipe: 5,
    items: [{ id: 's1', anchor: '', place: 'after', taskId: ferns, source: 'model', state: 'open' }],
  })
  await send(`draft-skipped${days}`, { type: 'skip-draft', pageId, itemIds: ['s1'] })
}

// A line of his own under Notes, at the end of the page, for the test that types there: the template's empty bullet
// under that heading, given words.
{
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === todayPage)
  const blocks = JSON.parse(page.document)
  const notes = blocks.findIndex(block => block.type === 'heading' && block.content?.[0]?.text === 'Notes')
  if (notes < 0 || blocks[notes + 1]?.type !== 'bulletListItem') throw new Error("today's template has no Notes line")
  blocks[notes + 1] = { ...blocks[notes + 1], content: [{ type: 'text', text: 'Read a chapter', styles: {} }] }
  await post('saves', 'draft-notes', {
    type: 'save-editor', pageId: todayPage, expectedContent: pageContentKey(page), document: JSON.stringify(blocks),
  })
}

// Today's draft: i1 fills the template's empty to-do (drawn in its place), i2 after that slot, i3 with no anchor
// (after the planning heading's run of to-dos: the slot), i4 a new to-do and i5 a bullet after the slot; and
// `Fix the bike` under `1 more open`.
const slot = `${todayPage}:r0`
const words = text => [{ type: 'text', text, styles: {} }]
await send('draft-today', {
  type: 'set-draft', pageId: todayPage, status: 'ready', moreOpen: [bike],
  allowedTaskIds: [dentist, flights, ferns, bike],
  recipe: 5,
  items: [
    { id: 'i1', anchor: slot, place: 'fill', taskId: flights, source: 'model', state: 'open' },
    { id: 'i2', anchor: slot, place: 'after', taskId: dentist, source: 'model', state: 'open' },
    { id: 'i3', anchor: '', place: 'after', taskId: ferns, source: 'model', state: 'open' },
    {
      id: 'i4', anchor: slot, place: 'after', source: 'model', state: 'open',
      block: { id: 'draft-new-todo', type: 'task', props: {}, content: words('Renew the passport'), children: [] },
    },
    {
      id: 'i5', anchor: slot, place: 'after', source: 'model', state: 'open',
      block: { id: 'draft-bullet', type: 'bulletListItem', props: {}, content: words('Pack the charger'), children: [] },
    },
  ],
})
DRAFT
)
echo "ui-test: seeded the day draft on $draft_port"

# The Tasks screen (slice 1e.1) on its own server, through the server's own commands and saves, from the repository
# root (it imports `pageContentKey`): a to-do or two for each list's rule, one to-do for each test that acts, and forty
# more on `Errands` so `Open` scrolls.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$tasks_port" "$work/tasks-today" <<'TASKS'
const { pageContentKey } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
const save = async (operationId, pageId, change) => {
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === pageId)
  if (!page) throw new Error(`no page ${pageId}`)
  const document = JSON.stringify(change(JSON.parse(page.document)))
  await post('saves', operationId, { type: 'save-editor', pageId, expectedContent: pageContentKey(page), document })
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const at = new Date().toISOString()
const yesterday = addDays(today, -1), tomorrow = addDays(today, 1), dayAfter = addDays(today, 2)
const page = day => `day:${day}`
for (const day of [yesterday, today, tomorrow, dayAfter]) await send(`tasks-day-${day}`, { type: 'ensure-day', date: day })
await send('tasks-errands', { type: 'create-document', title: 'Errands', body: 'Errands', pageId: 'tasks-errands' })
const add = (key, pageId, title, dates = {}) => send(`tasks-add-${key}`, { type: 'add-task', pageId, title, ...dates })
// One save of the page: the child's row taken out of the page's top level and put under the parent's row.
const nest = async (key, pageId, parentTitle, childTitle) => {
  const parent = await taskId(parentTitle), child = await taskId(childTitle)
  await save(`tasks-nest-${key}`, pageId, blocks => {
    const isRow = id => block => block.type === 'task' && block.props?.taskId === id
    const moved = blocks.find(isRow(child))
    if (!moved || !blocks.some(isRow(parent))) throw new Error(`no rows of "${parentTitle}" and "${childTitle}"`)
    return blocks.filter(block => block !== moved)
      .map(block => isRow(parent)(block) ? { ...block, children: [...(block.children ?? []), moved] } : block)
  })
}

// Today: a parent and its sub-task, one due today, a weekly repeat, and one for each test that acts on a row planned
// today (`Not today`, and D25's move from today).
await add('pack', page(today), 'Pack the bag', { plannedOn: today })
await add('sunscreen', page(today), 'Buy sunscreen', { plannedOn: today })
await nest('sunscreen', page(today), 'Pack the bag', 'Buy sunscreen')
await add('bank', page(today), 'Call the bank', { plannedOn: today, deadlineOn: today })
await add('bins', page(today), 'Take out the bins', { plannedOn: today })
await send('tasks-bins-repeat', {
  type: 'set-todo-repeat', taskId: await taskId('Take out the bins'), today, at,
  repeat: { every: 'week', interval: 1, from: 'schedule' },
})
await add('set-me-aside', page(today), 'Set me aside', { plannedOn: today })
await add('move-me-from-today', page(today), 'Move me from today', { plannedOn: today })

// Open: on a document with no dates (`Unscheduled`), and one for each test that plans one from there.
for (const [key, title] of [
  ['bike', 'Fix the bike'], ['plan-me-today', 'Plan me today'], ['move-me', 'Move me'],
  ['pick-a-day', 'Pick a day for me'],
]) await add(key, 'tasks-errands', title)
await add('chapter', page(yesterday), 'Read a chapter', { plannedOn: yesterday })
// Done yesterday, its sub-task open: `Sort the boxes` with `↳ Clean the garage`.
await add('garage', page(yesterday), 'Clean the garage', { plannedOn: yesterday })
await add('boxes', page(yesterday), 'Sort the boxes', { plannedOn: yesterday })
await nest('boxes', page(yesterday), 'Clean the garage', 'Sort the boxes')
await send('tasks-garage-done', { type: 'task-status', taskId: await taskId('Clean the garage'), status: 'done', today })

// Not today: each planned today, then set aside, so its row leaves today's page.
await add('ferns', page(today), 'Water the ferns', { plannedOn: today, deadlineOn: addDays(today, 7) })
await add('bring-me-back', page(today), 'Bring me back', { plannedOn: today })
for (const title of ['Water the ferns', 'Bring me back']) {
  await send(`tasks-aside-${title}`, { type: 'not-today', taskId: await taskId(title), date: today })
}

// Upcoming: tomorrow's page with a sub-task; a to-do starting in three days and due in five (two rows); one planned,
// starting and due on the day after tomorrow (one row, `Do · Due · Start`).
await add('flights', page(tomorrow), 'Book the flights', { plannedOn: tomorrow })
await add('seats', page(tomorrow), 'Choose seats', { plannedOn: tomorrow })
await nest('seats', page(tomorrow), 'Book the flights', 'Choose seats')
await add('passport', 'tasks-errands', 'Renew the passport', {
  attentionOn: addDays(today, 3), deadlineOn: addDays(today, 5),
})
await add('rent', page(dayAfter), 'Pay the rent', { plannedOn: dayAfter, attentionOn: dayAfter, deadlineOn: dayAfter })

// `Blocked by Buy paint`, and the link read back as the app reads it.
await add('paint', 'tasks-errands', 'Buy paint')
await add('fence', 'tasks-errands', 'Paint the fence')
const fence = await taskId('Paint the fence'), paint = await taskId('Buy paint')
await send('tasks-link', { type: 'link-tasks', taskId: fence, add: [paint], remove: [], at })
{
  const { workspace } = await read()
  if (!(workspace.links ?? []).some(link => link.blockedId === fence && link.blockerId === paint)) {
    throw new Error(`the fence is not blocked by the paint: ${JSON.stringify(workspace.links)}`)
  }
}

// Forty more, so `Open` is taller than the screen.
for (let index = 1; index <= 40; index++) {
  await add(`errand-${index}`, 'tasks-errands', `Errand ${String(index).padStart(2, '0')}`)
}
const { writeFileSync } = await import('node:fs')
writeFileSync(process.argv[3], today)
TASKS
)
# The tests read one today, 3741's (`TEST_RUNNER_DAYTHREAD_TODAY`), for this seed's dates too: a run across the
# workspace's midnight would seed two days apart. (Written to a file: this shell cannot hold the seed in `$(…)`.)
tasks_today=$(cat "$work/tasks-today")
if [ "$tasks_today" != "$today" ]; then
  echo "ui-test: the tasks were seeded on $tasks_today, the other servers on $today; run again" >&2
  exit 1
fi
echo "ui-test: seeded the tasks on $tasks_port"

# The Calendar (slice 1e.2) on its own server, through the server's own commands and saves, from the repository root
# (it imports `pageContentKey`): pages on yesterday, today and tomorrow, to-dos planned or due on today and later days,
# and a chip three days on, so the ten days show a card, rows and their tags, both history sentences, a quiet later day
# with a row and an event, and a later day with nothing (five days on) for `Create page`.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$calendar_port" "$work/calendar-today" <<'CALENDAR'
const { pageContentKey } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
const save = async (operationId, pageId, change) => {
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === pageId)
  if (!page) throw new Error(`no page ${pageId}`)
  const document = JSON.stringify(change(JSON.parse(page.document)))
  await post('saves', operationId, { type: 'save-editor', pageId, expectedContent: pageContentKey(page), document })
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const yesterday = addDays(today, -1), tomorrow = addDays(today, 1), threeOn = addDays(today, 3)
const page = day => `day:${day}`
for (const day of [yesterday, today, tomorrow]) await send(`calendar-day-${day}`, { type: 'ensure-day', date: day })
await send('calendar-errands', { type: 'create-document', title: 'Errands', body: 'Errands', pageId: 'calendar-errands' })
const add = (key, pageId, title, dates = {}) => send(`calendar-add-${key}`, { type: 'add-task', pageId, title, ...dates })
await add('pack', page(today), 'Pack the bag', { plannedOn: today })
await add('flights', page(tomorrow), 'Book the flights', { plannedOn: tomorrow })
await add('passport', page(tomorrow), 'Renew the passport', { plannedOn: tomorrow, deadlineOn: yesterday })
await add('rent', 'calendar-errands', 'Pay the rent', { deadlineOn: tomorrow })
await add('ferns', 'calendar-errands', 'Water the ferns', { deadlineOn: threeOn })

// Every paragraph's content is a list of items: a bare string reads as no words.
const text = words => ({ type: 'text', text: words, styles: {} })
const heading = (id, words) => ({ id, type: 'heading', props: { level: 2 }, content: [text(words)], children: [] })
const paragraph = (id, content) => ({ id, type: 'paragraph', props: {}, content, children: [] })
// Today's page: its card reads the first two written lines; the chip three days on is under `Notes`, so its events
// row's place reads `· Notes` (the nearest top-level heading above its line); then `Plan` and the plan row as it was.
const pack = await taskId('Pack the bag')
await save('calendar-today-page', page(today), blocks => {
  const isPackRow = block => block.type === 'task' && block.props?.taskId === pack
  const find = list => list.reduce((found, block) => found ?? (isPackRow(block) ? block : find(block.children ?? [])), undefined)
  const row = find(blocks)
  if (!row) throw new Error("today's page holds no row of Pack the bag")
  return [
    heading('calendar-notes', 'Notes'),
    paragraph('calendar-plan-written', [text('Wrote the plan')]),
    paragraph('calendar-called', [text('Called Lu')]),
    paragraph('calendar-dentist', [
      text('Dentist '), { type: 'dateMention', props: { eventId: 'calendar-dentist', date: threeOn, time: '10:00' } },
    ]),
    heading('calendar-plan', 'Plan'),
    row,
  ]
})
await save('calendar-yesterday-page', page(yesterday), () => [paragraph('calendar-news', [text('Read the news')])])

const { writeFileSync } = await import('node:fs')
writeFileSync(process.argv[3], today)
CALENDAR
)
calendar_today=$(cat "$work/calendar-today")
if [ "$calendar_today" != "$today" ]; then
  echo "ui-test: the calendar was seeded on $calendar_today, the other servers on $today; run again" >&2
  exit 1
fi
echo "ui-test: seeded the calendar on $calendar_port"

# The repeat editor (slice 1e.3a) on its own server, through the server's own commands, from the repository root (it
# imports `pageContentKey`, as the Calendar's seed, whose helpers these are): `Repeat me` and `Stop repeating` for the
# tests that write, each put back when its test ends; three repeating to-dos the tests only read, for the screen's looks;
# forty more on `Errands`, so `Open` scrolls; 1e.3b's blockers' to-dos and links (`native-phase-1.md` §17.11).
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$repeats_port" "$work/repeats-today" <<'REPEATS'
const { pageContentKey } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const taskId = async title => {
  const { workspace } = await read()
  const task = workspace.tasks.find(task => task.title === title)
  if (!task) throw new Error(`no to-do "${title}"`)
  return task.id
}
// No page is saved (each blocker's line is the row `add-task` writes): kept so the helpers are the Calendar seed's.
const save = async (operationId, pageId, change) => {
  const { workspace } = await read()
  const page = workspace.pages.find(page => page.id === pageId)
  if (!page) throw new Error(`no page ${pageId}`)
  const document = JSON.stringify(change(JSON.parse(page.document)))
  await post('saves', operationId, { type: 'save-editor', pageId, expectedContent: pageContentKey(page), document })
}
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const at = new Date().toISOString()
const page = `day:${today}`
await send('repeats-today', { type: 'ensure-day', date: today })
const add = (key, title, dates = {}) =>
  send(`repeats-add-${key}`, { type: 'add-task', pageId: page, title, plannedOn: today, ...dates })
const repeat = async (key, title, rule) =>
  send(`repeats-repeat-${key}`, { type: 'set-todo-repeat', taskId: await taskId(title), repeat: rule, today, at })

// The two the tests change, each put back as it is here: `Repeat me` with no repeat, `Stop repeating` daily.
await add('repeat-me', 'Repeat me')
await add('stop-repeating', 'Stop repeating')
await repeat('stop-repeating', 'Stop repeating', { every: 'day', interval: 1, from: 'schedule' })
// Read only, for the looks: a repeat with a tag (due three days ago, `Was due <weekday>`: the mark after it, under the
// words at the largest size); weekly on today's and the next day's weekdays; daily with an end two weeks on.
await add('call-mum', 'Call mum', { deadlineOn: addDays(today, -3) })
await repeat('call-mum', 'Call mum', { every: 'month', interval: 1, from: 'schedule' })
await add('water-the-fern', 'Water the fern')
const weekday = day => new Date(`${day}T12:00:00Z`).getUTCDay()
await repeat('water-the-fern', 'Water the fern', {
  every: 'week', interval: 1, from: 'schedule',
  weekdays: [weekday(today), weekday(addDays(today, 1))].sort((a, b) => a - b),
})
await add('take-vitamins', 'Take vitamins')
await repeat('take-vitamins', 'Take vitamins', { every: 'day', interval: 1, from: 'schedule', until: addDays(today, 14) })

// The blocker picker and the `Blocked by` line (slice 1e.3b, `native-phase-1.md` §17.11), after the repeats so their
// rows stay first on today's page: `Hang the shelf` blocked by two (the menu of two), `Order tiles` on today's page and
// `Measure the wall` on tomorrow's; `Mount the mirror` blocked by `Buy paint`, whose line is on `Errands` (words, no
// control); `Sand the door` blocked by `Fix the door` (one line that opens; in `Fix the door`'s picker the loop's
// `Waits on this one`); `Plan the trip` with nothing linked, for the test that picks.
for (const [key, title] of [
  ['hang-the-shelf', 'Hang the shelf'], ['order-tiles', 'Order tiles'], ['mount-the-mirror', 'Mount the mirror'],
  ['fix-the-door', 'Fix the door'], ['sand-the-door', 'Sand the door'], ['plan-the-trip', 'Plan the trip'],
]) await add(key, title)
const tomorrow = addDays(today, 1)
await send('repeats-tomorrow', { type: 'ensure-day', date: tomorrow })
await send('repeats-add-measure-the-wall', {
  type: 'add-task', pageId: `day:${tomorrow}`, title: 'Measure the wall', plannedOn: tomorrow,
})

await send('repeats-errands', { type: 'create-document', title: 'Errands', body: 'Errands', pageId: 'repeats-errands' })
for (let index = 1; index <= 40; index++) {
  const title = `Errand ${String(index).padStart(2, '0')}`
  await send(`repeats-errand-${index}`, { type: 'add-task', pageId: 'repeats-errands', title })
}
await send('repeats-add-buy-paint', { type: 'add-task', pageId: 'repeats-errands', title: 'Buy paint' })

// The four links, one command each, so their order is the one written here.
const links = [
  ['Hang the shelf', 'Order tiles'], ['Hang the shelf', 'Measure the wall'], ['Mount the mirror', 'Buy paint'],
  ['Sand the door', 'Fix the door'],
]
for (const [index, [blocked, blocker]] of links.entries()) {
  await send(`repeats-link-${index + 1}`, {
    type: 'link-tasks', taskId: await taskId(blocked), add: [await taskId(blocker)], remove: [], at,
  })
}

// Read back as any client reads it: one record for each repeating to-do, `Stop repeating`'s the seed's, none for
// `Repeat me`.
{
  const { workspace } = await read()
  const records = async title => {
    const id = await taskId(title)
    return (workspace.todoRepeats ?? []).filter(record => record.taskId === id)
  }
  const stop = await records('Stop repeating')
  if (stop.length !== 1 || stop[0].every !== 'day' || stop[0].interval !== 1 || stop[0].from !== 'schedule'
    || stop[0].weekdays || stop[0].until) {
    throw new Error(`Stop repeating's repeat is not the seed's: ${JSON.stringify(workspace.todoRepeats)}`)
  }
  if ((await records('Repeat me')).length !== 0) throw new Error('Repeat me repeats')
  for (const title of ['Call mum', 'Water the fern', 'Take vitamins']) {
    if ((await records(title)).length !== 1) throw new Error(`${title} has no repeat`)
  }
  if ((await records('Water the fern'))[0].weekdays?.length !== 2) throw new Error('Water the fern has not two weekdays')

  // Each blocker test's to-do on its page, and the four links, in order, by the to-dos' words.
  const pages = [
    ...['Hang the shelf', 'Order tiles', 'Mount the mirror', 'Fix the door', 'Sand the door', 'Plan the trip']
      .map(title => [title, page]),
    ['Measure the wall', `day:${tomorrow}`], ['Buy paint', 'repeats-errands'],
  ]
  for (const [title, pageId] of pages) {
    const found = workspace.tasks.filter(task => task.title === title)
    if (found.length !== 1 || found[0].sourcePageId !== pageId) {
      throw new Error(`${title} is not one to-do on ${pageId}: ${JSON.stringify(found)}`)
    }
  }
  const titleOf = id => workspace.tasks.find(task => task.id === id)?.title
  const held = (workspace.links ?? []).map(link => `${titleOf(link.blockedId)} < ${titleOf(link.blockerId)}`)
  const wanted = links.map(([blocked, blocker]) => `${blocked} < ${blocker}`)
  if (JSON.stringify(held) !== JSON.stringify(wanted)) {
    throw new Error(`the links are not the seed's: ${JSON.stringify(held)}`)
  }
}
const { writeFileSync } = await import('node:fs')
writeFileSync(process.argv[3], today)
REPEATS
)
repeats_today=$(cat "$work/repeats-today")
if [ "$repeats_today" != "$today" ]; then
  echo "ui-test: the repeats were seeded on $repeats_today, the other servers on $today; run again" >&2
  exit 1
fi
echo "ui-test: seeded the repeats on $repeats_port"

# Moving lines (slice 1f.1) on its own server, through the server's own commands and one save, from the repository root
# (it imports `pageContentKey`, `inlineText` and `textDate`): the UI tests move lines on today's page and put it back, so
# no other seed's rows are read positionally by them. Two to-dos under TODO, two lines under Good Stuffs, notes nested to
# depth 2 under Notes, and two chips on today under Notes (guests: their rows are under Events). No repeat, no tag and no
# weekday word in any row, so the page lays out the same on every day. An empty draft is written by hand, as 3741's.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$lines_port" "$work/lines-today" <<'LINES'
const { pageContentKey, inlineText, textDate } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const todayPage = `day:${today}`
await send('lines-today', { type: 'ensure-day', date: today })
for (const [index, title] of ['Pack the bags', 'Hold my circle'].entries()) {
  await send(`lines-add-${index}`, { type: 'add-task', pageId: todayPage, title, plannedOn: today })
}
// Written by hand, ready and empty, so the app asks for none and draws no draft line above the page.
await send('lines-empty-draft', {
  type: 'set-draft', pageId: todayPage, status: 'ready', items: [], moreOpen: [], allowedTaskIds: [], recipe: 5,
})

const text = words => ({ type: 'text', text: words, styles: {} })
const chip = (eventId, time) => ({ type: 'dateMention', props: { eventId, date: today, time } })
const line = (id, content, children = []) => ({ id, type: 'bulletListItem', props: {}, content, children })
const saved = async () => (await read()).workspace.pages.find(page => page.id === todayPage)

// One save: the template's headings and its empty `Events` bullet, the two to-dos' rows as `add-task` wrote them, and
// the lines of the lines' world, in the order the read-back below holds.
{
  const page = await saved()
  const blocks = JSON.parse(page.document)
  const template = title => {
    const found = blocks.find(block => block.type === 'heading' && block.content?.[0]?.text === title)
    if (!found) throw new Error(`today's template has no ${title} heading`)
    return found
  }
  const row = title => {
    const found = blocks.find(block => block.type === 'task' && inlineText(block.content) === title)
    if (!found) throw new Error(`today's page has no row of ${title}`)
    return found
  }
  const events = blocks.indexOf(template('Events'))
  const emptyEvents = blocks[events + 1]
  if (emptyEvents?.type !== 'bulletListItem' || inlineText(emptyEvents.content) !== '') {
    throw new Error("today's template has no empty line under Events")
  }
  const document = [
    template('TODO'), row('Pack the bags'), row('Hold my circle'),
    template('Events'), emptyEvents,
    template('Good Stuffs'),
    line('lines-slept', [text('Slept well')]),
    line('lines-walk', [text('Long walk')]),
    template('Notes'),
    line('lines-garden', [text('Garden')], [
      line('lines-tomatoes', [text('Tomatoes')], [line('lines-cherry', [text('Cherry tomatoes')])]),
      line('lines-basil', [text('Basil')]),
    ]),
    line('lines-kitchen', [text('Kitchen')], [line('lines-tap', [text('Fix the tap')])]),
    line('lines-standup', [text('Standup '), chip('lines-standup', '09:30')]),
    line('lines-dentist', [text('Dentist '), chip('lines-dentist', '15:00')]),
  ]
  await post('saves', 'lines-page', {
    type: 'save-editor', pageId: todayPage, expectedContent: pageContentKey(page), document: JSON.stringify(document),
  })
}

// Read back as any client reads it: the page's outline (words and depth, a chip as its text), exactly this. A chip's
// text names the day (`@Dec 9 9:30am`), so the expected words are made from today's own month and day.
{
  const page = await saved()
  const [, month, day] = today.split('-').map(Number)
  const monthName = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][month - 1]
  const outline = (blocks, depth = 0) => blocks.flatMap(block => [
    `${'  '.repeat(depth)}${inlineText(block.content, textDate(page))}`, ...outline(block.children ?? [], depth + 1),
  ])
  const wanted = [
    'TODO', 'Pack the bags', 'Hold my circle', 'Events', '', 'Good Stuffs', 'Slept well', 'Long walk', 'Notes',
    'Garden', '  Tomatoes', '    Cherry tomatoes', '  Basil', 'Kitchen', '  Fix the tap',
    `Standup @${monthName} ${day} 9:30am`, `Dentist @${monthName} ${day} 3pm`,
  ]
  const held = outline(JSON.parse(page.document))
  if (JSON.stringify(held) !== JSON.stringify(wanted)) {
    throw new Error(`the lines page is not the seed's:\n${held.join('\n')}`)
  }
  // The two chips (their words above come from the same fields): each its own event, today, at its time.
  const chips = JSON.parse(page.document).flatMap(block => (block.content ?? []).filter(item => item.type === 'dateMention'))
    .map(item => ({ eventId: item.props?.eventId, date: item.props?.date, time: item.props?.time }))
  const wantedChips = [
    { eventId: 'lines-standup', date: today, time: '09:30' }, { eventId: 'lines-dentist', date: today, time: '15:00' },
  ]
  if (JSON.stringify(chips) !== JSON.stringify(wantedChips)) {
    throw new Error(`the lines page's chips are not the seed's: ${JSON.stringify(chips)}`)
  }
  const types = JSON.parse(page.document).map(block => block.type).join(' ')
  if (types !== 'heading task task heading bulletListItem heading bulletListItem bulletListItem heading bulletListItem '
    + 'bulletListItem bulletListItem bulletListItem') {
    throw new Error(`the lines page's top-level types are not the seed's: ${types}`)
  }
}
const { writeFileSync } = await import('node:fs')
writeFileSync(process.argv[3], today)
LINES
)
lines_today=$(cat "$work/lines-today")
if [ "$lines_today" != "$today" ]; then
  echo "ui-test: the lines were seeded on $lines_today, the other servers on $today; run again" >&2
  exit 1
fi
echo "ui-test: seeded the lines on $lines_port"

# Date chips (slice 1f.3a) on its own server, through the server's own commands and one save, from the repository root
# (it imports `pageContentKey`, `inlineText` and `textDate`): the tests tap a pill and read where it opens, and write
# nothing. Each chip is its own event; three start their line (`Call the plumber`, `Call Sam`, `Review the notes`), so
# their pill is 24 points in from the line's left edge at the default size; `Standup`, the `Trip` heading and the long
# line have words before theirs. Days after today are counted from the server's own today. An empty draft is written by
# hand, as 3741's.
(cd "$repo" && node --no-warnings --input-type=module - "http://127.0.0.1:$chips_port" "$work/chips-today" <<'CHIPS'
const { pageContentKey, inlineText, textDate } = await import('./src/domain/editor-document.ts')
const base = process.argv[2]
const read = async () => {
  const reply = await fetch(`${base}/api/v1/workspace`)
  if (!reply.ok) throw new Error(`workspace: ${reply.status}`)
  return reply.json()
}
const post = async (route, operationId, action) => {
  const { workspace, owner } = await read()
  const body = { operationId, expectedRevision: workspace.revision, action, expectedOwner: owner }
  if (route === 'commands') body.basis = { baseRevision: workspace.revision, ownRevisions: [], readsBeyond: false }
  const reply = await fetch(`${base}/api/v1/${route}`, {
    method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body),
  })
  const outcome = await reply.json()
  if (!reply.ok || (outcome.status !== undefined && outcome.status !== 'applied')) {
    throw new Error(`${action.type}: ${reply.status} ${JSON.stringify(outcome)}`)
  }
}
const send = (operationId, action) => post('commands', operationId, action)
const { workspace } = await read()
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: workspace.timezone, year: 'numeric', month: '2-digit', day: '2-digit',
}).format(new Date())
const addDays = (day, days) => {
  const date = new Date(`${day}T00:00:00Z`)
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}
const todayPage = `day:${today}`
await send('chips-today', { type: 'ensure-day', date: today })
await send('chips-add-plumber', { type: 'add-task', pageId: todayPage, title: 'Call the plumber', plannedOn: today })
// Written by hand, ready and empty, so the app asks for none and draws no draft line above the page.
await send('chips-empty-draft', {
  type: 'set-draft', pageId: todayPage, status: 'ready', items: [], moreOpen: [], allowedTaskIds: [], recipe: 5,
})

const text = words => ({ type: 'text', text: words, styles: {} })
const chip = (eventId, days, time) => ({
  type: 'dateMention', props: { eventId, date: addDays(today, days), ...(time ? { time } : {}) },
})
const line = (id, type, content, props = {}) => ({ id, type, props, content, children: [] })
const saved = async () => (await read()).workspace.pages.find(page => page.id === todayPage)

// One save: the template's headings and its empty `Events` bullet, the to-do's row as `add-task` wrote it (given its
// chip), and the lines of the chips' world, in the order the read-back below holds.
{
  const page = await saved()
  const blocks = JSON.parse(page.document)
  const template = title => {
    const found = blocks.find(block => block.type === 'heading' && block.content?.[0]?.text === title)
    if (!found) throw new Error(`today's template has no ${title} heading`)
    return found
  }
  const row = blocks.find(block => block.type === 'task' && inlineText(block.content) === 'Call the plumber')
  if (!row) throw new Error("today's page has no row of Call the plumber")
  const emptyEvents = blocks[blocks.indexOf(template('Events')) + 1]
  if (emptyEvents?.type !== 'bulletListItem' || inlineText(emptyEvents.content) !== '') {
    throw new Error("today's template has no empty line under Events")
  }
  const bullet = (id, content) => line(id, 'bulletListItem', content)
  const document = [
    template('TODO'),
    { ...row, id: 'chips-plumber', content: [chip('chips-plumber', 1, '15:00'), text(' Call the plumber')] },
    template('Events'), emptyEvents,
    template('Good Stuffs'),
    template('Notes'),
    bullet('chips-call', [chip('chips-call', 1, '15:00'), text(' Call Sam')]),
    bullet('chips-review', [chip('chips-review', -1), text(' Review the notes')]),
    bullet('chips-standup', [text('Standup '), chip('chips-standup', 0, '09:30')]),
    line('chips-trip', 'heading', [text('Trip '), chip('chips-trip', 400)], { level: 2 }),
    bullet('chips-long', [
      text('Pack the tent, the stove and the lantern before '), chip('chips-long', 1, '09:30'), text(' and leave early'),
    ]),
  ]
  await post('saves', 'chips-page', {
    type: 'save-editor', pageId: todayPage, expectedContent: pageContentKey(page), document: JSON.stringify(document),
  })
}

// Read back as any client reads it: the page's outline (each top-level block's type, its words as the page's date reads
// them, and its chips as `{ eventId, date, time }`), exactly this. A chip's words name its day, so the expected words
// are made from the days' own month and day (and the year, when it is not the page's).
{
  const page = await saved()
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
  const words = (days, time) => {
    const [year, month, day] = addDays(today, days).split('-').map(Number)
    return `@${months[month - 1]} ${day}${year === Number(today.slice(0, 4)) ? '' : `, ${year}`}${time ? ` ${time}` : ''}`
  }
  const chipsOf = block => (block.content ?? []).filter(item => item.type === 'dateMention')
    .map(item => ({ eventId: item.props?.eventId, date: item.props?.date, time: item.props?.time ?? null }))
  const outline = JSON.parse(page.document).map(block =>
    `${block.type}: ${inlineText(block.content, textDate(page))} ${JSON.stringify(chipsOf(block))}`)
  const made = (eventId, days, time) => ({ eventId, date: addDays(today, days), time: time ?? null })
  const expected = (type, wordsOf, ...chips) => `${type}: ${wordsOf} ${JSON.stringify(chips)}`
  const wanted = [
    expected('heading', 'TODO'),
    expected('task', `${words(1, '3pm')} Call the plumber`, made('chips-plumber', 1, '15:00')),
    expected('heading', 'Events'), expected('bulletListItem', ''),
    expected('heading', 'Good Stuffs'), expected('heading', 'Notes'),
    expected('bulletListItem', `${words(1, '3pm')} Call Sam`, made('chips-call', 1, '15:00')),
    expected('bulletListItem', `${words(-1)} Review the notes`, made('chips-review', -1)),
    expected('bulletListItem', `Standup ${words(0, '9:30am')}`, made('chips-standup', 0, '09:30')),
    expected('heading', `Trip ${words(400)}`, made('chips-trip', 400)),
    expected('bulletListItem',
      `Pack the tent, the stove and the lantern before ${words(1, '9:30am')} and leave early`,
      made('chips-long', 1, '09:30')),
  ]
  if (JSON.stringify(outline) !== JSON.stringify(wanted)) {
    throw new Error(`the chips page is not the seed's:\n${outline.join('\n')}\nwanted:\n${wanted.join('\n')}`)
  }
}
const { writeFileSync } = await import('node:fs')
writeFileSync(process.argv[3], today)
CHIPS
)
chips_today=$(cat "$work/chips-today")
if [ "$chips_today" != "$today" ]; then
  echo "ui-test: the chips were seeded on $chips_today, the other servers on $today; run again" >&2
  exit 1
fi
echo "ui-test: seeded the chips on $chips_port"

if [ "${1:-}" = --serve ]; then
  echo "ui-test: serving on $today_port (sign-in off), $sign_in_port (sign-in on), $morning_port (the morning)," \
    "$draft_port (the day draft), $slow_draft_port (the day draft, commands 3 seconds late)," \
    "$counted_morning_port (the morning, its asks counted), $tasks_port (the Tasks screen), $calendar_port" \
    "(the Calendar), $repeats_port (the repeat editor), $lines_port (moving lines) and $chips_port (date chips);" \
    "Ctrl-C stops them"
  wait
  exit 0
fi

TEST_RUNNER_DAYTHREAD_SERVER_URL="http://127.0.0.1:$today_port" \
TEST_RUNNER_DAYTHREAD_TODAY="$today" \
TEST_RUNNER_DAYTHREAD_SIGN_IN_SERVER_URL="http://127.0.0.1:$sign_in_port" \
TEST_RUNNER_DAYTHREAD_MORNING_SERVER_URL="http://127.0.0.1:$morning_port" \
TEST_RUNNER_DAYTHREAD_DRAFT_SERVER_URL="http://127.0.0.1:$draft_port" \
TEST_RUNNER_DAYTHREAD_SLOW_DRAFT_SERVER_URL="http://127.0.0.1:$slow_draft_port" \
TEST_RUNNER_DAYTHREAD_COUNTED_MORNING_SERVER_URL="http://127.0.0.1:$counted_morning_port" \
TEST_RUNNER_DAYTHREAD_TASKS_SERVER_URL="http://127.0.0.1:$tasks_port" \
TEST_RUNNER_DAYTHREAD_CALENDAR_SERVER_URL="http://127.0.0.1:$calendar_port" \
TEST_RUNNER_DAYTHREAD_REPEATS_SERVER_URL="http://127.0.0.1:$repeats_port" \
TEST_RUNNER_DAYTHREAD_LINES_SERVER_URL="http://127.0.0.1:$lines_port" \
TEST_RUNNER_DAYTHREAD_CHIPS_SERVER_URL="http://127.0.0.1:$chips_port" \
  xcodebuild test -project "$native/Daythread.xcodeproj" -scheme Daythread \
  -destination "$destination" -derivedDataPath "$native/DerivedData" $only_testing "$@"
