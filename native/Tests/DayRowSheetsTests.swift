import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let todayPageId = "day:2026-11-26"

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// A receipt whose message is `text`.
private func said(_ text: String) -> JSONValue { .object(["message": .string(text)]) }

/// Noon UTC on Thursday, Nov 26 2026.
@MainActor
private func thursday() -> Clock {
  let clock = Clock()
  clock.date = Date(timeIntervalSince1970: 1_795_694_400)
  return clock
}

/// The day screen's sheet readings, each waiting for the test: number `n` (counted from zero, in the order asked) runs
/// once `release(n)` has been called, before or after it was asked. It records, per reading, whether it was handed a
/// `previous` index.
actor SheetReadGate {
  private(set) var lent: [Bool] = []
  private var released: Set<Int> = []
  private var pending: [Int: CheckedContinuation<Void, Never>] = [:]

  private func wait(lent previous: Bool) async {
    let number = lent.count
    lent.append(previous)
    guard !released.contains(number) else { return }
    await withCheckedContinuation { pending[number] = $0 }
  }

  func release(_ number: Int) {
    released.insert(number)
    pending.removeValue(forKey: number)?.resume()
  }

  var asked: Int { lent.count }

  nonisolated var read: DayViewController.SheetRead {
    { [self] from, previous in
      await wait(lent: previous != nil)
      return await DayViewController.readSheet(from, previous)
    }
  }
}

/// The repeat editor and the blocker picker over the day page (`native-phase-1.md` §18.6, §18.7): opened from a day
/// row's third group once his words are handed over, read off the main actor by the day screen's own reader, each send
/// begun and ended as one day row action, dismissed when the account or the page shown changes.
@MainActor
@Suite struct DayRowSheetsTests {
  private func harness(world: Workspace? = nil, clock: Clock? = nil) async throws -> Harness {
    try await Harness(copy: try world ?? sheetsWorld(), clock: clock ?? thursday(), sleep: neverEnding)
  }

  /// The sheet over the day screen once it is on screen.
  private func presented(_ day: RowScreen) async throws -> UINavigationController {
    try await soon {
      guard let presented = day.screen.presentedViewController else { return false }
      return !presented.isBeingPresented && presented.viewIfLoaded?.window != nil
    }
    return try #require(day.screen.presentedViewController as? UINavigationController, "no sheet presented")
  }

  /// `Water the plants`' editor, from the circle's menu, its form open.
  private func openEditor(_ day: RowScreen) async throws -> RepeatEditorModel {
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    let navigation = try await presented(day)
    #expect(navigation.viewControllers.first is RepeatEditorController)
    let editor = try #require(day.sheets.repeatEditor)
    try await soon { editor.phase == .open }
    return editor
  }

  /// `Paint the hall`'s picker, from the circle's menu, filled by its first reading.
  private func openPicker(_ day: RowScreen) async throws -> (
    model: BlockerPickerModel, controller: BlockerPickerViewController
  ) {
    try day.menu("Paint the hall", "Blocked by 1\u{2026}")
    let navigation = try await presented(day)
    let controller = try #require(navigation.viewControllers.first as? BlockerPickerViewController)
    let picker = try #require(day.sheets.blockerPicker)
    #expect(controller.model === picker)
    try await soon { picker.value != nil }
    return (picker, controller)
  }

  /// A tap on `taskId`'s row of the picker's list, as UIKit hands it.
  private func tap(
    _ taskId: String, in shown: (model: BlockerPickerModel, controller: BlockerPickerViewController)
  ) throws {
    let value = try #require(shown.model.value)
    let place = try #require(
      shown.model.matches.firstIndex { value.options[$0].taskId.hasSameCodeUnits(as: taskId) }, "no row of \(taskId)")
    let path = IndexPath(item: place, section: 0)
    shown.controller.collectionView(shown.controller.list, didSelectItemAt: path)
  }

  /// Answers the command the server holds with `reply`, made with the operation id it was sent under, and returns it.
  @discardableResult
  private func answerHeld(_ h: Harness, _ reply: (String) throws -> TestServer.Reply) async throws -> String {
    try await held(h)
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([try reply(operationId)])
    await h.server.release()
    return operationId
  }

  /// Returns once a call waits at the server, or records an issue (with what was sent) after ten seconds: a call
  /// never made fails the test rather than hanging it.
  private func held(_ h: Harness, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await eventually({ await h.server.waitingCalls > 0 }, sourceLocation: sourceLocation)
    guard await h.server.waitingCalls > 0 else {
      throw NoCallHeld(sent: await sent(h))
    }
  }

  private struct NoCallHeld: Error {
    let sent: [String]
  }

  /// Returns once a write of his words waits in the store, or fails the test after ten seconds.
  private func putWaiting(_ h: Harness, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await eventually({ await h.store.waitingPuts > 0 }, sourceLocation: sourceLocation)
    try #require(await h.store.waitingPuts > 0, "no write of his words waits", sourceLocation: sourceLocation)
  }

  /// `Daily` in the editor, its command held.
  private func dailyHeld(_ h: Harness, _ editor: RepeatEditorModel) async throws {
    await h.server.holdCommands()
    editor.choose(.every(.day))
    try await held(h)
  }

  /// `Daily` in the editor, the command held, then answered `Repeats every day` with the slot its operation's.
  @discardableResult
  private func daily(_ h: Harness, _ editor: RepeatEditorModel, from revision: Int, alreadyHeld: Bool = false)
    async throws -> String
  {
    if !alreadyHeld { try await dailyHeld(h, editor) }
    return try await answerHeld(h) {
      applied(
        try changes(from: revision, to: revision + 1, undo: $0, todoRepeats: [repeatRecord(of: "water", every: "day")]),
        receipt: said("Repeats every day"))
    }
  }

  private func sent(_ h: Harness) async -> [String] { await h.server.sent.compactMap { type(of: $0) } }

  // MARK: Opened once his words are handed over (D63, D64)

  @Test func edit_repeat_from_a_day_row_presents_the_editor_after_the_hand_over() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    // His words reach the engine through the store: held there, no state draws them yet.
    await h.store.holdPut()
    try day.type(" now", atEndOf: "Walk")
    try await putWaiting(h)

    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    #expect(day.screen.sheetComing)
    try await turns()
    #expect(day.screen.presentedViewController == nil, "nothing before a state draws his words")
    #expect(day.screen.sheetComing)

    await h.store.releasePut()
    let navigation = try await presented(day)
    #expect(h.model.state.drafts.contains { $0.id == todayPageId }, "the state drawn holds his words")
    #expect(navigation.viewControllers.first is RepeatEditorController)
    #expect(day.sheets.repeatEditor?.taskId == "water")
    #expect(!day.screen.sheetComing)
    #expect(await h.server.sent.isEmpty, "opening it sends nothing: his words go with the first send")
    day.close()
  }

  @Test func the_repeat_mark_presents_the_editor() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let shown = try #require(try day.cell("Water the plants") as? TodoBlockCell)
    #expect(!shown.repeatControl.isHidden, "the row draws its repeat mark as a control")

    // A tap as near as a hosted test gets to a touch: the events UIKit sends a plain control, never its primary action.
    shown.repeatControl.sendActions(for: .touchDown)
    shown.repeatControl.sendActions(for: .touchUpInside)
    #expect(day.screen.sheetComing, "his words are handed over first")
    let navigation = try await presented(day)
    #expect(navigation.viewControllers.first is RepeatEditorController)
    #expect(day.sheets.repeatEditor?.taskId == "water")
    #expect(day.screen.sheetRow?.rowID == "r1")
    day.close()
  }

  @Test func edit_repeat_for_a_row_typed_on_waits_for_the_state_holding_his_newest_words() async throws {
    let h = try await harness(
      world: try copy(pages: [page(LocalDate("2026-11-26")!, [line("a", "Morning"), row("n1", "editor-task:n1", "")])], tasks: []))
    let day = try RowScreen(h.model)
    // The row offers its third group once a state draws the to-do he typed.
    let typed = try day.type("Feed the cat", atEndOf: "")
    try await soon { (try? day.menuTitles("Feed the cat"))?.contains("Repeat\u{2026}") == true }
    // He types on in it; that write waits in the store, so no state holds his newest words.
    await h.store.holdPut()
    typed.insertText(" now")
    try await putWaiting(h)

    try day.menu("Feed the cat now", "Repeat\u{2026}")
    try await turns()
    #expect(h.model.workspace?.task("editor-task:n1")?.title == "Feed the cat", "no state holds his newest words")
    #expect(day.screen.presentedViewController == nil, "nothing before they are handed over")

    await h.store.releasePut()
    _ = try await presented(day)
    #expect(h.model.workspace?.task("editor-task:n1")?.title == "Feed the cat now", "the state holding them drawn first")
    #expect(day.sheets.repeatEditor?.taskId == "editor-task:n1")
    day.close()
  }

  @Test func a_present_refused_leaves_the_sheets_row_as_it_was() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    _ = try await openPicker(day)
    day.sheets.closeBlockerPicker()
    try await soon { day.screen.presentedViewController == nil }
    #expect(day.screen.sheetRow?.taskId == "paint")

    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    #expect(day.screen.sheetComing)
    // Something else has the screen once his words are handed over: the sheet's present is refused.
    let other = UIViewController()
    day.screen.present(other, animated: false)
    try await soon { !day.screen.sheetComing }
    try await turns()
    #expect(day.screen.presentedViewController === other)
    #expect(day.sheets.sheet == nil)
    #expect(day.sheets.sheetsPresented == 1)
    #expect(day.screen.sheetRow?.taskId == "paint", "a present refused sets no row")
    other.dismiss(animated: false)
    day.close()
  }

  @Test func a_send_after_done_names_the_rows_page_when_the_page_shown_changed() async throws {
    let yesterday = try #require(LocalDate("2026-11-25"))
    var object = try #require(try sheetsWorld().json().objectValue)
    object["pages"] = .array(try #require(object["pages"]?.arrayValue) + [page(yesterday, [line("y", "Then")])])
    let h = try await harness(world: try #require(Workspace(.object(object))))
    let day = try RowScreen(h.model)
    let editor = try await openEditor(day)
    editor.beginEditingEvery()
    editor.everyText = "2"
    await h.server.holdCommands()

    // `Done` sends once the sheet has gone; before then another page is shown.
    day.sheets.closeRepeatEditor()
    day.screen.open(yesterday)
    day.drawn()
    #expect(day.words.contains("Then"), "yesterday's page shown")
    #expect(day.screen.sheetRow?.pageId == todayPageId)

    try await answerHeld(h) {
      applied(
        try changes(
          from: 1, to: 2, undo: $0, todoRepeats: [repeatRecord(of: "water", every: "week")]),
        receipt: said("Repeats every 2 weeks"))
    }
    try await soon { !h.model.actionIsOut }
    try await turns()
    #expect(await sent(h) == ["set-todo-repeat"])
    #expect(day.notice == nil, "the send named the row's page, not the one shown: said on no page")
    day.close()
  }

  @Test func edit_repeat_ends_editing_before_the_wait() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let walk = try day.type(" now", atEndOf: "Walk")
    try await soon { !h.model.state.drafts.isEmpty }
    walk.setMarkedText("\u{4ECA}", selectedRange: NSRange(location: 1, length: 0))
    #expect(day.editor.isComposing && day.editor.lineHasKeyboard)
    await h.store.holdPut()

    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    // In the same turn, before the hand-over.
    #expect(!day.editor.lineHasKeyboard, "the keyboard goes down before the wait")
    #expect(!day.editor.isComposing, "no composition left marked")
    #expect(walk.markedTextRange == nil)
    // The words committed are what is handed over: their write waits in the store.
    try await putWaiting(h)
    #expect(day.screen.presentedViewController == nil)

    await h.store.releasePut()
    _ = try await presented(day)
    #expect(!day.editor.lineHasKeyboard, "the caret is not put back")
    day.close()
  }

  @Test func a_second_request_during_the_hand_over_does_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    await h.store.holdPut()
    try day.type(" now", atEndOf: "Walk")
    try await putWaiting(h)

    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    #expect(day.screen.sheetComing)
    // Every way in reaches the screen as the same request (the circle's menu, ⌘/'s, VoiceOver's, `More`'s).
    try day.menu("Water the plants", "Blocked by\u{2026}")
    try day.menu("Paint the hall", "Blocked by 1\u{2026}")
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    try day.swipe("Paint the hall", "More")
    try await turns()
    #expect(day.screen.presentedViewController == nil, "More's sheet is not opened either")
    #expect(day.screen.sheetComing)

    await h.store.releasePut()
    _ = try await presented(day)
    try await turns()
    #expect(day.sheets.sheetsPresented == 1)
    #expect(day.sheets.repeatEditor?.taskId == "water")
    #expect(day.sheets.blockerPicker == nil)
    day.close()
  }

  @Test func edit_repeat_names_the_page_shown() async throws {
    // `water` was written on Errands: Tasks would name that page; the day row names the page it is on (D65).
    let h = try await harness(world: try sheetsWorld(waterFields: ["sourcePageId": .string("errands")]))
    let day = try RowScreen(h.model)
    let editor = try await openEditor(day)

    let operationId = try await daily(h, editor, from: 1)
    try await soon { day.notice != nil }
    #expect(await sent(h) == ["set-todo-repeat"])
    #expect(day.notice == Notice(text: "Repeats every day", kind: .done, undoing: operationId), "said on the day page")
    day.close()
  }

  @Test func pick_blockers_from_a_day_row_presents_the_picker() async throws {
    let gate = SheetReadGate()
    let h = try await harness()
    let day = try RowScreen(h.model, sheetRead: gate.read)

    try day.swipe("Paint the hall", "More")
    try await soon { day.screen.presentedViewController is UIAlertController }
    try await chooseInAlert("Blocked by 1\u{2026}", on: day.screen)
    let navigation = try await presented(day)
    let controller = try #require(navigation.viewControllers.first as? BlockerPickerViewController)
    #expect(day.sheets.sheet == .blockerPicker(taskId: "paint"))
    #expect(controller.navigationItem.subtitle == "Paint the hall")
    #expect(controller.model.value == nil, "empty until its first reading")
    #expect(controller.collectionView(controller.list, numberOfItemsInSection: 0) == 0)
    let popover = try #require(navigation.popoverPresentationController)
    #expect(popover.sourceView === day.screen.list)
    #expect(popover.sourceRect == day.editor.sourceRect(ofRow: "r2"))

    try await eventually { await gate.asked == 1 }
    await gate.release(0)
    try await soon { controller.model.value != nil }
    #expect(controller.collectionView(controller.list, numberOfItemsInSection: 0) > 0)
    #expect(controller.model.value?.options.contains { $0.taskId == "buy" } == true)
    #expect(await h.server.sent.isEmpty, "opening it sends nothing")
    day.close()
  }

  // MARK: One action per send, none while a sheet is up (§18.6)

  @Test func no_action_is_out_while_a_day_sheet_is_up() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    _ = try await openEditor(day)
    #expect(!h.model.actionIsOut)
    #expect(day.screen.actionOut == nil)
    day.sheets.closeRepeatEditor()
    try await soon { day.screen.presentedViewController == nil }

    _ = try await openPicker(day)
    #expect(!h.model.actionIsOut)
    #expect(day.screen.actionOut == nil)
    day.close()
  }

  @Test func each_send_begins_and_ends_one_action() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let editor = try await openEditor(day)
    let begun = h.model.actionsBegun

    try await dailyHeld(h, editor)
    #expect(h.model.actionIsOut, "held while the change is out")
    #expect(try day.dimmed("Water the plants"))
    try await daily(h, editor, from: 1, alreadyHeld: true)
    try await soon { !h.model.actionIsOut && day.notice != nil }
    #expect(day.screen.actionOut == nil)
    #expect(h.model.actionsBegun == begun + 1)
    day.sheets.closeRepeatEditor()
    try await soon { day.screen.presentedViewController == nil }

    let picker = try await openPicker(day)
    try tap("buy", in: picker)
    await h.server.holdCommands()
    day.sheets.closeBlockerPicker()
    try await held(h)
    #expect(h.model.actionIsOut)
    #expect(try day.dimmed("Paint the hall"))
    try await answerHeld(h) { applied(try changes(from: 2, to: 3, undo: $0, links: []), receipt: said("Unblocked")) }
    try await soon { !h.model.actionIsOut && day.notice?.text == "Unblocked" }
    #expect(h.model.actionsBegun == begun + 2, "one per send")
    #expect(await sent(h) == ["set-todo-repeat", "link-tasks"])
    day.close()
  }

  @Test func the_editor_s_controls_are_enabled_on_the_day_screen() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let editor = try await openEditor(day)
    #expect(editor.controlsEnabled)

    try await daily(h, editor, from: 1)
    try await soon { day.notice != nil && editor.phase == .open }
    #expect(editor.controlsEnabled)
    day.close()
  }

  // MARK: The day screen's reader (D62)

  @Test func a_day_sheets_reading_for_an_earlier_opening_is_applied_to_nothing() async throws {
    let gate = SheetReadGate()
    let h = try await harness()
    let day = try RowScreen(h.model, sheetRead: gate.read)
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    _ = try await presented(day)
    try await eventually { await gate.asked == 1 }

    day.sheets.closeRepeatEditor()
    try await soon { day.screen.presentedViewController == nil }
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    _ = try await presented(day)
    #expect(day.sheets.sheetsPresented == 2)

    await gate.release(0)
    try await eventually { await gate.asked == 2 }
    try await turns()
    #expect(day.sheets.sheetReading == nil, "the first opening's reading is applied to nothing")

    await gate.release(1)
    try await soon { day.sheets.sheetReading != nil }
    #expect(day.sheets.sheetReading?.sheet == .repeatEditor(taskId: "water"))
    day.close()
  }

  @Test func the_screen_applies_a_reading_only_to_the_opening_it_was_asked_for() async throws {
    let gate = SheetReadGate()
    let h = try await harness()
    let day = try RowScreen(h.model, sheetRead: gate.read)
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    _ = try await presented(day)
    day.sheets.closeRepeatEditor()
    try await soon { day.screen.presentedViewController == nil }
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    _ = try await presented(day)
    #expect(day.sheets.sheetsPresented == 2)
    #expect(day.sheets.sheetReading == nil, "the reader's own readings are held")

    // Handed straight to the screen, past the reader and its reset count: the opening check alone decides.
    let workspace = try #require(h.model.workspace)
    let sheet = TasksSheet.repeatEditor(taskId: "water")
    let reading = TasksSheetReading.of(
      sheet, workspace: workspace, index: TodoIndex(workspace), today: h.model.today,
      weekStartsOnMonday: workspace.weekStartsOnMonday)
    let readAt = day.sheetReader.readAtNow
    day.screen.sheetApplied(
      .init(asked: .init(sheet: sheet, opening: 1), reading: reading), of: h.model.state.owner, at: readAt)
    #expect(day.sheets.sheetReading == nil, "the first opening's reading is applied to nothing")

    day.screen.sheetApplied(
      .init(asked: .init(sheet: sheet, opening: 2), reading: reading), of: h.model.state.owner, at: readAt)
    #expect(day.sheets.sheetReading?.sheet == sheet, "the same reading, asked for the opening up now, is applied")
    day.close()
  }

  @Test func another_owner_drawn_dismisses_a_day_sheet_sends_nothing_and_resets_the_reader() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    let picker = try await openPicker(day)
    try tap("water", in: picker)
    #expect(picker.model.change != nil, "a tick waits to be sent")
    #expect(day.sheetReader.holdsAnIndex)

    await h.server.add([.workspace(.full(try sheetsWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await soon {
      day.drawn()
      return day.screen.presentedViewController == nil && day.sheets.sheet == nil
    }
    try await turns()
    #expect(!(await sent(h)).contains("link-tasks"), "nothing of the last account's is sent")
    #expect(day.sheets.blockerPicker == nil)
    #expect(!day.sheetReader.holdsAnIndex)
    #expect(day.sheetReader.appliedOwner == nil, "its asks reset")
    day.close()
  }

  @Test func the_page_shown_changing_dismisses_a_day_sheet() async throws {
    let clock = thursday()
    let h = try await harness(clock: clock)
    let day = try RowScreen(h.model)
    _ = try await openEditor(day)

    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    try await soon {
      day.drawn()
      return day.screen.presentedViewController == nil && day.sheets.sheet == nil
    }
    try await turns()
    #expect(await sent(h).filter { $0 == "set-todo-repeat" || $0 == "link-tasks" }.isEmpty, "nothing sent")
    #expect(day.sheets.repeatEditor == nil)
    day.close()
  }

  @Test func a_closed_day_sheet_leaves_the_reader_holding_no_index() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    _ = try await openPicker(day)
    #expect(day.sheetReader.holdsAnIndex)

    day.sheets.closeBlockerPicker()
    try await soon { day.screen.presentedViewController == nil }
    #expect(!day.sheetReader.holdsAnIndex)
    try await turns()
    #expect(await h.server.sent.isEmpty, "nothing changed, nothing sent")
    day.close()
  }

  @Test func the_first_reading_reuses_the_lent_index() async throws {
    let gate = SheetReadGate()
    let h = try await harness()
    let day = try RowScreen(h.model, sheetRead: gate.read)
    #expect(day.screen.newestIndex != nil)
    try day.menu("Water the plants", "Repeat \u{00B7} Every week\u{2026}")
    _ = try await presented(day)
    let built = day.screen.indexesBuilt

    try await eventually { await gate.asked == 1 }
    #expect(await gate.lent == [true], "the day screen's newest index, lent")
    await gate.release(0)
    try await soon { day.sheets.sheetReading != nil }
    #expect(day.screen.indexesBuilt == built, "the reading built its own index, off the main actor")
    day.close()
  }

  // MARK: The owner of a sheet (1e.3c's Task 3 review, P1)

  @Test func a_sheets_owner_is_compared_by_code_units() async throws {
    // "é" as one scalar, and as "e" with a combining acute: one string to Swift, two accounts to the server.
    let composed = "\u{E9}"
    let decomposed = "e\u{301}"
    let h = try await harness()
    await h.server.add([.workspace(.full(try sheetsWorld(revision: 3), owner: composed))])
    await h.model.refresh()
    try await soon { h.model.state.owner == composed && h.model.workspace != nil }
    let sheets = RowSheets(
      model: h.model,
      site: RowSheets.Site(
        host: { nil }, inWindow: { false }, pageId: { _ in nil }, began: { _ in false }, ended: {},
        answered: { _, _ in }, sayNotDone: {}, sheetChanged: {}))

    #expect(sheets.sheetStartable(owner: composed))
    #expect(!sheets.sheetStartable(owner: decomposed), "another account, by code units")
  }
}
