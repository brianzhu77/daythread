# Slice 1f spike: the verdict, with numbers

Branch `claude/native-1f-spike` (from `aa2fc9a4`), head `f7b579db`. Throwaway: never pushed, never merged.
Measured on the iPhone 17 / iOS 26.5 simulator (Debug), real touches through XCUITest on the seeded server 3741. My
test wrote eight paragraphs (`Alpha line 01` to `08`, ids `spike-01` to `08`) and one chip line (`Meet <dateMention> soon`,
id `spike-chip`) at the top of today's page through a `save-editor` at the start of its own run. No seed code was
changed, and only `SpikeDragUITests` ran in those runs. Logs, results and screenshots are in
`/private/tmp/claude-501/s/737298951327/scratchpad/spike-1f/`: `result-*.txt`, `applog-run3.txt` and
`applog-run4.txt` (the app's `SPIKE` log lines), `shots-run3/` (screenshots taken during holds), `*.png`.

XCUITest presses are deterministic: a 20 of 20 shows only that the mechanism repeats. It says nothing about a hand's
drift or a thumb at the edge.

## Verdict per item

| # | What | Figure | How measured | Verdict |
|---|------|--------|--------------|---------|
| 1 | Long press on a line without the caret, keyboard up (caret in line 01, press on line 05) | **20 of 20 lifts**. Lift delay 501 to 504 ms. | Press 1.0 s, slide 12 pt, hold 0.3 s; `dragSessionWillBegin` counted | pass |
| 2 | Long press in the caret's own line | **0 of 20 lifts**. `itemsForBeginning` was asked and refused (`caretLine`) 20 of 20. The text view kept the press 20 of 20, but it showed its edit menu (`Select / Select All / AutoFill`): **0 of 20 selections**, and the caret did not move. | Same press. Controls: a still press with the list's drag on, and both forms with the list's drag OFF (`-SpikeNoListDrag`). All four give the identical result, 0 selections in each (`result-item2*.txt`). | pass by intent, fail by the letter (see below) |
| 3 | Press on the grip (caret's line) | **20 of 20 lifts**. Lift delay **326 to 328 ms**, shorter than on a line. | Same press on the `Move line` control | pass |
| 4 | Long press on a to-do circle (`Tick me`) | **20 of 20 menus** (`Repeat…` shown), **0 of 20 lifts**. `itemsForBeginning` was never asked. | `press(forDuration: 1.2)` | pass |
| 5 | The keyboard at the lift, and the lift drawn | Keyboard down at `dragSessionWillBegin` 20 of 20 in item 1 (`kbAtBegin=down`). `willHide` came inside `itemsForBeginning`. The lifted row is drawn: `shots-run3/144801-1796852881.239.png` shows the row lifted with a shadow, its ghost faded in place, and no keyboard. | Probe, log, simulator screenshots taken during a 3 s hold | pass |
| 6 | Autoscroll with intent `.unspecified`; cost per update | **538.7 pt in the first 1 s** at the bottom edge (offset −110.7 to 428.0). 1067 pt over the hold. Per update, in the app over about 35 rows: median **6.0 µs**, max 202 µs (the first update reads the frames). Hosted, pure landing over 300 rows × 100 heights × 5: median **0.375 µs**, max 4.6 µs. Reading 300 laid-out rows' frames (once per cache): median **306 µs**; the landing after it: median 0.5 µs. | Held 20 pt above the tab bar's top (the list's visible bottom) for 2 s. Display-link samples of `contentOffset`. `SpikeLandingTests` (hosted, `CACurrentMediaTime`). | pass |
| 7 | Haptic at the lift | Not observable on a simulator | — | recorded: unknown |
| 8 | Long press on a line, keyboard down | **20 of 20 lifts**, delay 502 to 532 ms | As item 1 with no caret | pass |
| 9 | The iPad's own text drag | — | Forbidden simulator (rules) | **not run** (hand check) |
| 10 | Sync redraw during a drag | The session survived and the app did not crash. Before the redraw the landing read `after:spike-07`. The test hook then called `replace(document:in:)`, which put `Synced line` at the top while the finger stayed put. The landing then read **`after:spike-06`**, a row that exists, read from the new rows (`rowsRead=2`). The drop landed there. Screen and server agree: `Synced line, 01, 04, 05, 06, 03, 07, 08, …`. | `-SpikeSyncDuringDrag` hook 0.8 s into the session | pass |
| 11 | Chip tap in an editable line | **Path 1** (text-item API alone, `-SpikeNoChipFallback`): `textView(_:primaryActionFor:defaultAction:)` was asked for a `.textAttachment` (range {5,1}) on 20 of 20 taps, 3 times per tap. The returned `UIAction` fired **once per tap, 20 of 20**, with the keyboard down and with it up. Keyboard down: no caret placed and the keyboard stayed down. Keyboard up (caret at 0): the caret stayed at 0,0. **Path 2** (fallback recogniser): fired 20 of 20 in both states, the caret stayed, and `primaryActionFor` was still asked twice but its action did not fire. | Tap at the attachment's rect read from the probe | path 1 picked |

**Item 2, by the letter and by intent.** Section 19.3 and the brief both expect "text selection" in the caret's line.
iOS 26.5 does not give one to a long press in a focused, editable `UITextView` with a collapsed caret. It shows the edit
menu, and it does so identically with the list's drag turned off. So the list's drag takes nothing from the caret's line:
it is asked, it refuses, and the text view behaves exactly as it would alone. I read item 2 as passed, because what it
guards (no lift, the text view's own behaviour intact) holds 20 of 20 against the control. By 19.3's literal rule
("20 of 20 selections") it is 0 of 20, and the rule should be reworded to "20 of 20 no lift, the text view's behaviour
unchanged from the control".

**Overall, by 19.3's rule:** no miss in 1, 3, 4, 5, 6, 8 or 10. Item 2 passes on its intent (above). Item 9 was not run
(a hand check). Item 7 is recorded. **The spike passes, provided item 2 is read as above and item 9 is checked by
hand.** The fallbacks (grip only; `.insertAtDestinationIndexPath`) were not needed, so I did not measure them.

Where this brief and 19.3 differ: 19.3 runs item 9 on the iPad simulator; this brief forbids it, so it was not run.
For item 6, 19.3 says "20 pt from the bottom edge"; I took the edge as the list's visible bottom, the tab bar's top at
y = 791 in an 874-pt window.

## The decisions

- **D69 stands.** The collection view's own drag works over editable line text views. Items 1 and 8 lift every time;
  the system's lift, autoscroll and cancel all came with it; the drop goes through `coordinator.drop(_:toItemAt:)`.
- **D70 stands, with two corrections to how it is reasoned:**
  - The to-do circle keeps its menu before the list is ever asked. The `UIButton` menu's context-menu interaction wins,
    and `itemsForBeginning` was not called once in 20. The "none on a control" check in `itemsForBeginning` is a
    safeguard, not the mechanism.
  - In the caret's line the press is the text view's edit menu, not a selection (item 2).
  - The grip lifts at about 327 ms against about 502 ms on a line, so the grip needs no `UIDragInteraction` of its own
    to feel quick.
- **D71 stands.** Autoscroll runs with intent `.unspecified` (538.7 pt in 1 s). The landing costs microseconds. One
  visual matter, below: the drop line is drawn under the lifted preview.
- **D73 stands.** After the drop: `performDrop: dropped … kb=false focus=none`. The keyboard stays down and no caret is
  placed. `onMoved` and the notice were not built.
- **The chip's tap: path 1.** Use `textView(_:primaryActionFor:defaultAction:)` and return a `UIAction` that opens the
  day. It is asked 20 of 20, fires 20 of 20, and moves neither the caret nor the keyboard in either state. Do the work
  in the returned action, never in the delegate call: the delegate is asked three times per tap. The fallback
  recogniser is not needed on an edited row. 19.6's recogniser for rows only shown (text view not interactive) is
  untouched by this.

## UIKit behaviour the design did not expect

1. **`textDragInteraction.isEnabled == true` on the iPhone.** It was read on a `LineTextView` on iOS 26.5 (probe
   `textDragEnabled=true`, `spikeDescribeInteractions`). Section 19.3 assumed only the iPad has it. It did not
   interfere in items 1, 3 or 8: there was no selection to drag. Whether a press on an existing selection in another
   line starts a text drag instead of the list's lift was not measured (see the end of this report).
2. **A long press in a focused line gives the edit menu, not a selection, with or without the list's drag**
   (`result-item2-control-*.txt`).
3. **The circle's context menu pre-empts the list's drag**: `itemsForBeginning` was never asked (`result-item4.txt`).
4. **Delegate order for a lift:**
   - touch down
   - +500 ms `itemsForBeginning` (+327 ms on the grip)
   - the app's `endEditing`, which runs `keyboardWillHide` and `textViewDidEndEditing` synchronously inside it
   - `dragPreviewParametersForItemAt` (after `endEditing`, so the preview is of the resigned cell and is drawn
     correctly)
   - at the first movement: `dragSessionWillBegin`, `canHandle`, `dropSessionDidEnter`, `dropSessionDidUpdate` …
   - then either (a) on a drop: `performDrop`, then `dragSessionDidEnd`, or (b) on a cancel (landing none):
     `dropSessionDidEnd`, then `dragSessionDidEnd` about 1.2 s later (the system's animation home).

   A press released before moving starts no session.
5. **The system posts `keyboardWillHide` / `keyboardDidHide` at `dragSessionWillBegin` even when no keyboard was up**
   (item 10's log, 259298.771). A listener for keyboard notifications must tolerate it.
6. **`dropSessionDidUpdate` keeps coming while the finger is still and the list autoscrolls:** 158 updates in a 2 s hold.
   The landing therefore follows the moving content with no timer of the app's own.
7. **The system dims the source row in place itself** (screenshots). D72's 0.35 dimming is needed only for the other
   held rows.
8. **The lifted preview is the whole full-width cell, and it covers the drop line.** The 2-pt line is a subview of the
   list, under the drag preview's window, so it shows only beside or through the preview (`shots-run3/145106-…481.png`,
   `145118-…314.png`). The finger sits on the preview's middle, so the line is usually under the preview's lower half.
   19.4's anti-goal accepted the system's preview; the planner should decide whether to offset the preview with
   `dragPreviewParametersForItemAt` / `previewForLifting`, or accept the overlap.
9. **The redraw in `performDrop` works.** A diffable `apply` (animated) inside `performDrop`, then
   `coordinator.drop(item, toItemAt:)` at the moved row's new index: no crash, the row animates home to its new place,
   and the server holds the order. The system's `destinationIndexPath` (5, 29) is ignored.
10. **`LineTextView.layoutSubviews` does not run when the list scrolls.** A rect cached from it goes stale. This
    concerns the harness only: it once made a test tap the keyboard's "E" key. A chip rect must be read at tap time.
11. **`beginInteractiveMovement` was not exercised.** From the API alone (not measured): it needs an app-driven long
    press of its own, gives the system's slide-apart reordering by index path through the data source's reordering
    handlers, and has neither a drop proposal nor a drag session. So it has none of the drop-session autoscroll seen
    here and no depth. It answers none of D71's needs.

## The smallest working code shape (spike branch)

- **Install:** `DocumentViewController.spikeInstall()` in `SpikeLineDrag.swift`, called from `viewDidLoad`. It sets
  `dragDelegate` / `dropDelegate` to one `SpikeLineDrag` object and `dragInteractionEnabled = true`.
- **Lift:** `SpikeLineDrag.collectionView(_:itemsForBeginning:at:)`:
  - It calls `DocumentViewController.spikeLiftDecision(at:point:)`, which hit-tests the cell's own `UIControl`
    subviews. The grip lifts; any other control gives none; the caret's line gives none; otherwise the row lifts.
  - Then `commitComposition()` and `collectionView.endEditing(true)`.
  - It returns one `UIDragItem(itemProvider: NSItemProvider())` with `localObject = id`.
  - `dragSessionIsRestrictedToDraggingApplication` returns true; `canHandle` requires `localDragSession`.
- **Grip:** `SpikeGrip` (a `UIControl`, 28 × 44) on `LineBlockCell`, placed in `LineBlockCell.layoutSubviews`, shown by
  `setGripShown(_:)` from `LineInput.textViewDidBegin/EndEditing`. It does not yet make room in the words (19.4's
  constraint change).
- **Landing:** `SpikeLandingRows` in `SpikeDropLanding.swift`:
  - Built from `DocumentViewController.spikeLandingRows()` (layout attributes of the line items, with their depths).
  - Parents and subtree ends are precomputed; the lookup is a search by halves.
  - It ports `dropAt`'s rule: before or after; below a parent means before its first child; nil over a held row or one
    nested in it.
  - The cache is dropped at session end and on a redraw (`rows = nil`).
- **Indicator:** `SpikeLineDrag.show(_:in:)`, a 2-pt `tintColor` view in the list, inset by
  `layoutMargins.left + depth × 20`.
- **Drop:** `SpikeLineDrag.collectionView(_:performDropWith:)` reads fresh frames and calls
  `DocumentViewController.spikeMove(_:to:)`. That function sets `editedPage` (moved with `SpikeMove.move`, a JSON
  stand-in for `EditablePage.move`), calls `redraw(pageID:pageDate:in:)` and `report()`, and places no caret. The drop
  then calls `coordinator.drop(item.dragItem, toItemAt: dataSource.indexPath(for: .line(id)))`. The proposal is
  `.move` / `.unspecified`, or `.cancel` when the landing is nil.
- **Chip tap:** `LineInput.textView(_:primaryActionFor:defaultAction:)` in `DocumentViewController.swift`: switch on
  `textItem.content`, and for `.textAttachment` return a `UIAction` that does the work. The fallback is `SpikeChipTap`
  in `SpikeLineDrag.swift`, not needed. Its shape: a `UITapGestureRecognizer` on the line that `shouldReceive` only on
  an attachment's `firstRect(for:)`, and that the line's own tap recognisers are required to wait for.

## What could not be determined, and what would determine it

- **Haptic at the lift (7):** an iPhone, by hand.
- **The iPad's text drag (9):** the iPad simulator or an iPad, by hand. The iPhone's `textDragInteraction` is enabled
  too (point 1 above), so also check by hand on the iPhone: a long press on a selected range in a line that is not the
  caret's.
- **A hand's variation:** drift during the 500 ms, a thumb near the edge, a quick press on the grip. Brian's first try
  on a device.
- **Never moved through the UI:** a heading's section (D72; `held(by:)` not built), a drop at depth or before a first
  child (covered only by the pure tests in `SpikeLandingTests`), and guests among the rows (D92). Each needs a seeded
  page with nesting, headings and guests.
- **Dynamic Type, VoiceOver's drag, right-to-left:** not touched.
- **Whether the drop line under the preview is acceptable:** a look by Brian.

## State left behind

- The lock is released: the lock's parent directory is empty.
- Nothing listens on 3741 to 3749 (`lsof` empty), and no `log stream` or screenshot loop is running.
- **The app now installed on the iPhone 17 / iOS 26.5 simulator is a spike build** (bundle id `app.daythread.Daythread`,
  installed 14:53 by the last `ui-test.sh` run; its `Daythread.debug.dylib` holds the string `spike-probe`). Its data
  container was not touched. I reinstalled nothing.
- `node_modules` in the worktree is a symlink to the main worktree's (untracked). This report is untracked.
