import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// Thursday, the Tasks world's today.
private let todayPageId = "day:2026-11-26"
private let notDone = Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil)

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// `bins`' weekly repeat as the Tasks world holds it, `fields` laid over it.
private func binsRepeat(_ fields: JSONObject = [:]) -> JSONValue {
  var record: JSONObject = [
    "id": .string("repeat-bins"), "taskId": .string("bins"), "every": .string("week"), "interval": .number("1"),
    "from": .string("schedule"), "slot": .string("2026-11-26"), "start": .string("2026-11-26"),
    "createdAt": .string("2026-11-20T09:00:00.000Z"),
  ]
  for key in fields.keys { record[key] = fields[key] }
  return .object(record)
}

/// A repeat record of `pack`, slotted today, `fields` laid over a weekly one.
private func packRepeat(_ fields: JSONObject = [:]) -> JSONValue {
  var record: JSONObject = [
    "id": .string("repeat-pack"), "taskId": .string("pack"), "every": .string("week"), "interval": .number("1"),
    "from": .string("schedule"), "slot": .string("2026-11-26"), "start": .string("2026-11-26"),
    "createdAt": .string("2026-11-26T12:00:00.000Z"),
  ]
  for key in fields.keys { record[key] = fields[key] }
  return .object(record)
}

/// The Tasks world at `revision`, `pack` and `bins` written on today's page (`sourcePageId`), each to-do's fields in
/// `changing` laid over its own; its repeat records `repeats` when given, and its week starting on `weekStart`.
private func repeatWorld(
  revision: Int = 1, changing: [String: JSONObject] = [:], repeats: [JSONValue]? = nil, weekStart: Int? = nil
) throws -> Workspace {
  var fields: [String: JSONObject] = [
    "pack": ["sourcePageId": .string(todayPageId)], "bins": ["sourcePageId": .string(todayPageId)],
  ]
  for (taskId, change) in changing {
    for key in change.keys { fields[taskId, default: [:]][key] = change[key] }
  }
  var object = try #require(try TasksFixtures.workspace(changing: fields).json().objectValue)
  object["revision"] = .number(String(revision))
  if let repeats { object["todoRepeats"] = .array(repeats) }
  if let weekStart { object["weekStart"] = .number(String(weekStart)) }
  return try #require(Workspace(.object(object)))
}

/// A receipt whose message is `text`.
private func said(_ text: String) -> JSONValue { .object(["message": .string(text)]) }

/// The repeat editor (`native-phase-1.md` §17.5): presented filled by the Tasks screen as a popover adapted to a sheet,
/// each change sent and waited for, the form held until a reading shows the answer, the answer said in the Tasks
/// notice with `Undo`, closed when its to-do goes or the account changes.
@MainActor
@Suite struct RepeatEditorTests {
  /// A model over the repeat world (or `world`), at Thursday noon (or `clock`'s time).
  private func harness(
    world: Workspace? = nil, clock: Clock = TasksScreen.thursdayNoon()
  ) async throws -> Harness {
    try await TasksScreen.harness(world: try world ?? repeatWorld(), clock: clock)
  }

  /// The editor of `taskId` presented, once its first reading is applied and its form open.
  private func open(
    _ taskId: String, on tasks: TasksScreen
  ) async throws -> (model: RepeatEditorModel, controller: RepeatEditorController) {
    try await soon { tasks.screen.list.lists?.rows(of: taskId).first != nil }
    tasks.screen.presentRepeatEditor(for: try tasks.item(taskId))
    let shown = try await tasks.editor()
    try await soon { tasks.screen.sheetReading != nil && shown.model.phase == .open }
    return shown
  }

  /// Answers the command the server holds with `reply`, made with the operation id it was sent under, and returns it.
  @discardableResult
  private func answerHeld(_ h: Harness, _ reply: (String) throws -> TestServer.Reply) async throws -> String {
    await h.server.callHeld()
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([try reply(operationId)])
    await h.server.release()
    return operationId
  }

  /// `Daily` on `bins`, answered `Repeats every day` with the slot its operation's; returns the operation once the
  /// form shows it.
  private func daily(_ h: Harness, _ tasks: TasksScreen, form: RepeatEditorModel, from revision: Int) async throws
    -> String
  {
    await h.server.holdCommands()
    form.choose(.every(.day))
    let operationId = try await answerHeld(h) {
      applied(
        try changes(
          from: revision, to: revision + 1, undo: $0, todoRepeats: [binsRepeat(["every": .string("day")])]),
        receipt: said("Repeats every day"))
    }
    try await soon { tasks.notice?.undoing == operationId && form.phase == .open }
    return operationId
  }

  // MARK: Presented

  @Test func presented_filled_from_the_shown_reading() async throws {
    let tasks = try TasksScreen(try await harness())
    try await soon { tasks.screen.list.lists?.rows(of: "bins").first != nil }
    let binsItem = try tasks.item("bins")

    tasks.screen.presentRepeatEditor(for: binsItem)
    let shown = try await tasks.editor()

    let navigation = try #require(tasks.screen.presentedViewController as? UINavigationController)
    #expect(navigation.viewControllers.first === shown.controller)
    #expect(navigation.modalPresentationStyle == .popover)
    // The form's size; UIKit adds the navigation bar's height to the navigation controller's.
    #expect(shown.controller.preferredContentSize == CGSize(width: 320, height: 480))
    #expect(navigation.preferredContentSize.width == 320)
    let popover = try #require(navigation.popoverPresentationController)
    #expect(popover.sourceView === tasks.screen.list.collectionView)
    #expect(popover.sourceRect == tasks.screen.list.sourceRect(of: binsItem))
    let adapted = popover.adaptiveSheetPresentationController
    #expect(adapted.detents.map(\.identifier) == [.medium, .large])
    #expect(adapted.selectedDetentIdentifier == .medium)
    #expect(adapted.prefersGrabberVisible)
    let barItem = shown.controller.navigationItem
    #expect(barItem.title == "Repeat")
    #expect(barItem.subtitle == "Take out the bins")
    #expect(barItem.rightBarButtonItem?.title == "Done")
    #expect(barItem.rightBarButtonItem?.style == .plain)
    #expect(shown.model.phase == .open)
    #expect(shown.model.value.fields.every == .week)
    #expect(tasks.screen.sheet == .repeatEditor(taskId: "bins"))
    tasks.close()
  }

  /// A sheet presented over the screen does not take it off its window, so readings go on and the hold can end
  /// (Task 6's finding): a full-screen presentation would call `viewDidDisappear`.
  @Test func the_tasks_screen_stays_in_its_window_under_the_editor() async throws {
    let tasks = try TasksScreen(try await harness())
    let shown = try await open("bins", on: tasks)
    try await soon { shown.controller.viewIfLoaded?.window != nil }
    try await turns()

    #expect(tasks.screen.inWindow)
    #expect(tasks.screen.presentedViewController != nil)
    tasks.close()
  }

  @Test func at_the_accessibility_sizes_it_starts_large() async throws {
    let tasks = try TasksScreen(try await harness(), size: .accessibilityExtraExtraExtraLarge)
    _ = try await open("bins", on: tasks)

    let navigation = try #require(tasks.screen.presentedViewController)
    #expect(navigation.popoverPresentationController?.adaptiveSheetPresentationController.selectedDetentIdentifier == .large)
    tasks.close()
  }

  @Test func presented_held_when_the_shown_reading_is_older() async throws {
    let gate = ReadGate()
    let h = try await harness()
    let tasks = try TasksScreen(h, read: gate.read)
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.readingsApplied == 1
    }
    let binsItem = try tasks.item("bins")

    // A state from elsewhere drawn, its reading held: the reading shown is of the state before.
    await h.server.add([
      .workspace(.full(try repeatWorld(revision: 2, changing: ["bank": ["title": .string("Ring the bank")]]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.workspace?.revision == 2 }
    try await eventually { await gate.waits.requested.count == 2 }
    #expect(tasks.screen.shown?.readAt != tasks.screen.readAtNow)

    tasks.screen.presentRepeatEditor(for: binsItem)
    let shown = try await tasks.editor()
    #expect(shown.model.phase == .awaitingShow(published: tasks.screen.readAtNow.published))
    #expect(!shown.model.controlsEnabled)
    #expect(!shown.model.everyEnabled)

    try await eventually {
      await gate.releaseAll()
      return shown.model.phase == .open
    }
    #expect(shown.model.controlsEnabled)
    tasks.close()
  }

  /// A sheet reopened is a new ask: editor A swiped away asks a reading with no sheet; editor B, opened on the same to-do
  /// while that reading is out, asks one of its own, not found equal to A's, and is handed its reading.
  @Test func an_editor_reopened_while_the_closing_reading_is_out_is_handed_its_reading() async throws {
    let gate = ReadGate()
    let h = try await harness()
    let tasks = try TasksScreen(h, read: gate.read)
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.readingsApplied == 1
    }
    let binsItem = try tasks.item("bins")
    tasks.screen.presentRepeatEditor(for: binsItem)
    let first = try await tasks.editor()
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.sheetReading?.sheet == .repeatEditor(taskId: "bins")
    }
    let asked = await gate.waits.requested.count

    let navigation = try #require(tasks.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)
    navigation.dismiss(animated: false)
    try await soon { tasks.screen.presentedViewController == nil }
    tasks.screen.presentationControllerDidDismiss(presentation)
    #expect(tasks.screen.sheet == nil)
    tasks.drawn()
    try await eventually { await gate.waits.requested.count == asked + 1 }

    tasks.screen.presentRepeatEditor(for: binsItem)
    let second = try await tasks.editor()
    #expect(second.model !== first.model)
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.sheetReading?.sheet == .repeatEditor(taskId: "bins")
    }
    #expect(second.model.phase == .open)
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  @Test func a_to_do_not_open_in_the_shown_reading_presents_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.list.lists?.rows(of: "pack").first != nil }
    let appliedBefore = tasks.screen.readingsApplied

    // Ticked: held, drawn done, its reading applied.
    tasks.screen.tick("pack")
    try await soon { tasks.screen.readingsApplied > appliedBefore && tasks.screen.shown?.readAt == tasks.screen.readAtNow }
    let packItem = try tasks.item("pack")

    tasks.screen.presentRepeatEditor(for: packItem)
    try await soon { tasks.notice != nil }

    #expect(tasks.screen.presentedViewController == nil)
    #expect(tasks.screen.repeatEditor == nil)
    #expect(tasks.notice == notDone)
    tasks.close()
  }

  @Test func the_forms_rows_follow_the_rule() async throws {
    let tasks = try TasksScreen(try await harness())
    let packEditor = try await open("pack", on: tasks)
    #expect(packEditor.model.rows == [.repeat])
    tasks.screen.closeRepeatEditor()
    try await soon { tasks.screen.presentedViewController == nil }

    let binsEditor = try await open("bins", on: tasks)
    #expect(binsEditor.model.rows == [.repeat, .every, .weekdays, .from, .ends, .next])
    tasks.close()

    let fromDone = try repeatWorld(
      repeats: [binsRepeat(["from": .string("done"), "until": .string("2026-12-31")])])
    let other = try TasksScreen(try await harness(world: fromDone))
    let doneEditor = try await open("bins", on: other)
    #expect(doneEditor.model.rows == [.repeat, .every, .from, .ends, .endsOn, .next])
    other.close()
  }

  // MARK: What a change sends

  @Test func a_change_sends_after_his_words_naming_the_to_dos_own_page() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("pack", on: tasks)
    let walk = try #require(h.model.workspace?.page(todayPageId)?.document)
    let typedLine = Block(
      id: "typed-line", type: "paragraph", props: [:],
      content: .array([.object(["type": .string("text"), "text": .string("Walk"), "styles": .object([:])])]),
      children: [])
    let document = Document.write(Document.blocks(walk) + [typedLine])
    h.model.wrote(pageId: todayPageId, document: document, singleDeleteIds: [], startedFrom: walk, owner: "one")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()

    shown.model.choose(.every(.week))
    #expect(shown.model.phase == .sending)
    await h.server.callHeld()
    #expect(await h.server.sent.compactMap { type(of: $0) } == ["save-editor"], "his words first")

    var savedPage = try #require(try repeatWorld().page(todayPageId)?.raw)
    savedPage["document"] = .string(document)
    await h.server.add([
      savedAs(try changes(from: 1, to: 2, pages: [.object(savedPage)])),
      applied(
        try changes(from: 2, to: 3, todoRepeats: [binsRepeat(), packRepeat()]), receipt: said("Repeats every week")),
    ])
    await h.server.release()
    try await soon { tasks.notice != nil }

    #expect(await h.server.sent.compactMap { type(of: $0) } == ["save-editor", "set-todo-repeat"])
    let sent = try #require(await h.server.sent.last)
    #expect(
      JSON.write(sent)
        == #"{"type":"set-todo-repeat","taskId":"pack","repeat":{"every":"week","interval":1,"from":"schedule"},"today":"2026-11-26","at":"2026-11-26T12:00:00.000Z"}"#
    )
    tasks.close()
  }

  /// A menu picker hands back the value it shows when that value is chosen again (seen on the simulator, Task 9: `Weekly`
  /// chosen again on a weekly repeat on Thu and Fri sent the rule without its weekdays). The web's `<select>` sends only
  /// on a change, so nothing is sent.
  @Test func a_pickers_value_chosen_again_sends_nothing() async throws {
    let days: JSONValue = .array([.number("4"), .number("5")])
    let h = try await harness(world: try repeatWorld(repeats: [binsRepeat(["weekdays": days])]))
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)
    #expect(shown.model.value.fields.daysOn == [4, 5])

    shown.model.choose(.every(.week))
    shown.model.choose(.from(.schedule))
    shown.model.choose(.ends(.never))
    try await turns()
    #expect(await h.server.sent.compactMap { type(of: $0) }.filter { $0 == "set-todo-repeat" }.isEmpty)
    #expect(shown.model.phase == .open)
    tasks.close()
  }

  /// R1, §17.11: no control is enabled between a send and the reading that shows its answer, so every change is built
  /// from the rule stored.
  @Test func two_edits_in_quick_succession_the_second_waits_for_the_first_shown() async throws {
    let gate = ReadGate()
    let h = try await harness()
    let tasks = try TasksScreen(h, read: gate.read)
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.readingsApplied == 1
    }
    tasks.screen.presentRepeatEditor(for: try tasks.item("bins"))
    let shown = try await tasks.editor()
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.sheetReading != nil && shown.model.phase == .open
    }
    // From here every reading is held until released.
    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "2"
    shown.model.commitEvery()
    _ = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, todoRepeats: [binsRepeat(["interval": .number("2")])]),
        receipt: said("Repeats every 2 weeks"))
    }
    #expect(
      JSON.write(try #require(await h.server.sent.last?.objectValue?["repeat"]))
        == #"{"every":"week","interval":2,"from":"schedule"}"#)
    try await soon {
      if case .awaitingShow = shown.model.phase { return true }
      return false
    }
    guard case .awaitingShow(let number) = shown.model.phase else { return }
    #expect(number <= h.model.state.published)
    #expect(!shown.model.controlsEnabled)
    let sentCount = await h.server.sent.count

    shown.model.choose(.weekdays([4, 5]))
    try await turns()
    #expect(await h.server.sent.count == sentCount, "held: nothing sent")
    #expect(shown.model.phase == .awaitingShow(published: number))

    try await eventually {
      await gate.releaseAll()
      return shown.model.phase == .open
    }
    #expect(shown.model.value.fields.interval == 2)

    await h.server.holdCommands()
    shown.model.choose(.weekdays(shown.model.value.weekdays(toggling: 5)))
    _ = try await answerHeld(h) {
      applied(
        try changes(
          from: 2, to: 3, undo: $0,
          todoRepeats: [binsRepeat(["interval": .number("2"), "weekdays": .array([.number("4"), .number("5")])])]),
        receipt: said("Repeats every 2 weeks on Thu, Fri"))
    }
    #expect(
      JSON.write(try #require(await h.server.sent.last?.objectValue?["repeat"]))
        == #"{"every":"week","interval":2,"from":"schedule","weekdays":[4,5]}"#)
    try await eventually {
      await gate.releaseAll()
      return tasks.notice?.text == "Repeats every 2 weeks on Thu, Fri"
    }
    tasks.close()
  }

  /// Review Focus 2, on the model alone: the order of the state's reading and `change`'s return cannot be held from a
  /// test.
  @Test func a_reading_of_the_answers_state_handed_before_the_answer_releases_it_at_once() throws {
    let world = try repeatWorld()
    let index = TodoIndex(world, ancestry: true)
    let today = TasksFixtures.today
    let shownValue = try #require(
      RepeatEditor.Value.of(taskId: "bins", index: index, today: today, weekStartsOnMonday: false))
    let sent = try #require(RepeatEditor.ruleAfter(shownValue.repeat, .every(.day), today: today))
    let done = Changed(acted: .done(text: "x", operationId: "op"), published: 7)

    let first = RepeatEditorModel(
      taskId: "bins", owner: "one", value: shownValue, shownAt: 5, awaiting: nil, actionIsOut: { false })
    first.sent(sent)
    #expect(first.phase == .sending)
    first.show(shownValue, at: 7)
    #expect(first.phase == .sending, "the answer is not in yet")
    first.answered(done)
    #expect(first.phase == .open)
    #expect(first.pending == nil)

    let second = RepeatEditorModel(
      taskId: "bins", owner: "one", value: shownValue, shownAt: 5, awaiting: nil, actionIsOut: { false })
    second.sent(sent)
    second.show(shownValue, at: 6)
    second.answered(done)
    #expect(second.phase == .awaitingShow(published: 7))
    #expect(second.pending == sent, "the changed control still shows its new value")
    second.shown(at: 7)
    #expect(second.phase == .open)
    #expect(second.pending == nil)
  }

  /// Review Focus 1: an `already-applied` answer loads the copy whole, and a copy equal to the one drawn brings no
  /// reading to apply; the reading found unchanged releases the form.
  @Test func an_answer_whose_reading_finds_nothing_new_releases_the_form() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)
    // Offline (the server, asked, does not answer): a state of its own, the workspace unchanged, so the answer's state
    // below, back online, is numbered past every reading so far and is read as unchanged too.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    try await soon { tasks.screen.sheetReading?.readAt == tasks.screen.readAtNow }
    let appliedBefore = tasks.screen.readingsApplied
    let publishedBefore = h.model.state.published

    // What the engine asks after `already-applied`: the whole copy (`SyncEngine+Outbox.swift`, `have` nil).
    await h.server.add([
      .outcome(.alreadyApplied(owner: "one")), .workspace(.full(try repeatWorld(), owner: "one")),
    ])
    shown.model.choose(.every(.day))
    try await soon { tasks.notice != nil }
    try await soon { shown.model.phase == .open }

    #expect(h.model.state.published > publishedBefore, "the answer's state is a new one")
    #expect(tasks.notice?.text == "Repeats every day", "the fallback: an already-applied answer has no receipt")
    #expect(tasks.screen.readingsApplied == appliedBefore, "nothing new was read")
    #expect(shown.model.pending == nil)
    tasks.close()
  }

  @Test func a_refusal_releases_the_form_at_once_unchanged_and_says_not_done() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.add([
      .outcome(.refused(message: "Reopen it first", owner: "one")), .workspace(.unchanged(revision: 1, owner: "one")),
    ])
    shown.model.choose(.every(.day))
    try await soon { tasks.notice != nil }

    #expect(shown.model.phase == .open)
    #expect(shown.model.pending == nil)
    #expect(shown.model.shownFields == shown.model.value.fields)
    #expect(shown.model.shownFields.every == .week)
    #expect(tasks.notice == notDone)
    tasks.close()
  }

  // MARK: Every

  @Test func while_every_is_edited_every_other_control_is_held() async throws {
    let tasks = try TasksScreen(try await harness())
    let shown = try await open("bins", on: tasks)

    shown.model.beginEditingEvery()

    #expect(shown.model.phase == .editingEvery)
    #expect(!shown.model.controlsEnabled)
    #expect(shown.model.everyEnabled)
    #expect(shown.controller.navigationItem.rightBarButtonItem?.isEnabled == true)
    tasks.close()
  }

  @Test func a_control_tapped_while_every_is_edited_only_ends_the_editing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "3"
    shown.model.choose(.from(.done))
    await h.server.callHeld()
    try await turns()

    let sent = await h.server.sent
    #expect(sent.count == 1)
    #expect(
      JSON.write(try #require(sent.last?.objectValue?["repeat"])) == #"{"every":"week","interval":3,"from":"schedule"}"#)
    await h.server.release()
    tasks.close()
  }

  @Test func the_toolbars_done_commits_once() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "12"
    shown.model.commitEvery()
    shown.model.commitEvery()
    await h.server.callHeld()
    try await turns()

    let sent = await h.server.sent
    #expect(sent.count == 1)
    #expect(
      JSON.write(try #require(sent.last?.objectValue?["repeat"]))
        == #"{"every":"week","interval":12,"from":"schedule"}"#)
    await h.server.release()
    tasks.close()

    let other = try await harness()
    let again = try TasksScreen(other)
    let fresh = try await open("bins", on: again)
    fresh.model.beginEditingEvery()
    fresh.model.everyText = "1"
    fresh.model.commitEvery()
    #expect(fresh.model.phase == .open)
    try await turns()
    #expect(await other.server.sent.isEmpty, "the stored interval again sends nothing")
    again.close()
  }

  /// Review Focus 3.
  @Test func an_empty_or_out_of_range_every_shows_the_stored_value_and_sends_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    for text in ["", "0", "1000", "2.5", "-1", "1,000", "abc"] {
      shown.model.beginEditingEvery()
      shown.model.everyText = text
      shown.model.commitEvery()
      #expect(shown.model.everyText == "1", "\(text)")
      #expect(shown.model.phase == .open, "\(text)")
    }
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  @Test func closing_with_every_focused_commits_once_after_the_sheet_is_gone() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "4"
    tasks.screen.closeRepeatEditor()
    #expect(await h.server.sent.isEmpty, "not while the sheet is up")
    try await soon { tasks.screen.presentedViewController == nil }
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, todoRepeats: [binsRepeat(["interval": .number("4")])]),
        receipt: said("Repeats every 4 weeks"))
    }
    try await soon { tasks.notice != nil }

    #expect(await h.server.sent.count == 1)
    #expect(
      JSON.write(try #require(await h.server.sent.last?.objectValue?["repeat"]))
        == #"{"every":"week","interval":4,"from":"schedule"}"#)
    #expect(tasks.notice == Notice(text: "Repeats every 4 weeks", kind: .done, undoing: operationId))
    #expect(tasks.screen.repeatEditor == nil)
    #expect(tasks.screen.sheet == nil)
    tasks.close()

    // A swipe down: UIKit dismisses it, then tells the screen.
    let other = try await harness()
    let again = try TasksScreen(other)
    let swiped = try await open("bins", on: again)
    await other.server.holdCommands()
    swiped.model.beginEditingEvery()
    swiped.model.everyText = "4"
    let navigation = try #require(again.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)
    navigation.dismiss(animated: false)
    try await soon { again.screen.presentedViewController == nil }
    again.screen.presentationControllerDidDismiss(presentation)
    let swipedOperation = try await answerHeld(other) {
      applied(
        try changes(from: 1, to: 2, undo: $0, todoRepeats: [binsRepeat(["interval": .number("4")])]),
        receipt: said("Repeats every 4 weeks"))
    }
    try await soon { again.notice != nil }

    #expect(await other.server.sent.count == 1)
    #expect(again.notice == Notice(text: "Repeats every 4 weeks", kind: .done, undoing: swipedOperation))
    #expect(again.screen.repeatEditor == nil)
    again.close()
  }

  /// The sheet gone without a word to the screen (nothing presents it any more), then `Done`'s close: the edit is
  /// sent at once, not left to a dismissal's completion that never runs.
  @Test func closing_after_the_sheet_has_gone_still_sends_every() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "4"
    let navigation = try #require(tasks.screen.presentedViewController)
    navigation.dismiss(animated: false)
    try await soon { tasks.screen.presentedViewController == nil }
    tasks.screen.closeRepeatEditor()

    try await eventually { await h.server.sent.count == 1 }
    guard await h.server.sent.count == 1 else { return }
    #expect(
      JSON.write(try #require(await h.server.sent.last?.objectValue?["repeat"]))
        == #"{"every":"week","interval":4,"from":"schedule"}"#)
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, todoRepeats: [binsRepeat(["interval": .number("4")])]),
        receipt: said("Repeats every 4 weeks"))
    }
    try await soon { tasks.notice?.undoing == operationId }
    #expect(tasks.screen.repeatEditor == nil)
    tasks.close()
  }

  /// The answer applied on the server, the load that would bring it failed: the answer's number is the state before
  /// it, so the form opens at once showing the old rule; the later copy holding the change is read, and the next change
  /// is built from it.
  @Test func an_answer_whose_load_failed_opens_the_form_on_the_old_rule() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.holdCommands()
    shown.model.choose(.every(.day))
    // Changes the copy cannot apply (from a revision it does not hold): the engine loads the copy whole, unanswered.
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 5, to: 6, undo: $0, todoRepeats: [binsRepeat(["every": .string("day")])]),
        receipt: said("Repeats every day"))
    }
    try await soon { tasks.notice != nil }
    try await soon { shown.model.phase == .open }

    #expect(shown.model.pending == nil)
    #expect(shown.model.value.fields.every == .week, "the old rule: no state holds the answer")
    #expect(tasks.notice?.text == "Repeats every day")
    // No `Undo`: it is offered while the copy's slot is this operation's, and the copy did not get the answer.
    #expect(tasks.notice?.undoing == nil, "\(operationId)")

    await h.server.add([
      .workspace(
        .full(
          try repeatWorld(revision: 6, repeats: [binsRepeat(["every": .string("day")])]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { shown.model.value.fields.every == .day }
    #expect(shown.model.phase == .open)

    await h.server.holdCommands()
    shown.model.beginEditingEvery()
    shown.model.everyText = "3"
    shown.model.commitEvery()
    await h.server.callHeld()
    #expect(
      JSON.write(try #require(await h.server.sent.last?.objectValue?["repeat"]))
        == #"{"every":"day","interval":3,"from":"schedule"}"#)
    await h.server.release()
    tasks.close()
  }

  // MARK: The notice

  @Test func a_change_is_said_with_undo_and_undo_undoes_it() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    let operationId = try await daily(h, tasks, form: shown.model, from: 1)
    #expect(tasks.notice == Notice(text: "Repeats every day", kind: .done, undoing: operationId))

    tasks.screen.closeRepeatEditor()
    try await soon { tasks.screen.presentedViewController == nil }
    await h.server.add([applied(try changes(from: 2, to: 3, todoRepeats: [binsRepeat()]))])
    try tasks.undo()
    try await soon { tasks.notice?.kind == .undone }

    #expect(JSON.write(try #require(await h.server.sent.last)) == #"{"type":"undo","targetOperationId":"\#(operationId)"}"#)
    #expect(tasks.notice == Notice(text: "Undone", kind: .undone, undoing: nil))
    tasks.close()
  }

  @Test func a_second_change_withdraws_the_first_ones_undo() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)
    let first = try await daily(h, tasks, form: shown.model, from: 1)

    await h.server.holdCommands()
    shown.model.choose(.every(.month))
    await h.server.callHeld()
    #expect(tasks.notice?.undoing == nil, "the command about to go takes the server's slot")
    let second = try await answerHeld(h) {
      applied(
        try changes(from: 2, to: 3, undo: $0, todoRepeats: [binsRepeat(["every": .string("month")])]),
        receipt: said("Repeats every month"))
    }
    try await soon { tasks.notice?.text == "Repeats every month" }

    #expect(second != first)
    #expect(tasks.notice == Notice(text: "Repeats every month", kind: .done, undoing: second))
    tasks.close()
  }

  // MARK: Closed from elsewhere

  @Test func a_reading_saying_the_to_do_is_no_longer_open_closes_it_sending_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    _ = try await open("pack", on: tasks)

    // Ticked on another device.
    await h.server.add([
      .workspace(
        .full(
          try repeatWorld(revision: 2, changing: ["pack": ["status": .string("done"), "doneOn": .string("2026-11-26")]]),
          owner: "one"))
    ])
    await h.model.refresh()
    try await soon { tasks.screen.presentedViewController == nil }

    #expect(tasks.screen.repeatEditor == nil)
    #expect(tasks.screen.sheet == nil)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  @Test func an_account_change_closes_it_and_every_control_does_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.add([.workspace(.full(try repeatWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await soon { tasks.screen.presentedViewController == nil }
    #expect(tasks.screen.repeatEditor == nil)
    #expect(tasks.screen.sheet == nil)

    shown.model.choose(.every(.day))
    tasks.screen.sendRepeat(.every(.day), editor: shown.model)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  @Test func its_rule_changed_elsewhere_is_read_again() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)

    await h.server.add([
      .workspace(.full(try repeatWorld(revision: 2, repeats: [binsRepeat(["interval": .number("3")])]), owner: "one"))
    ])
    await h.model.refresh()
    var phases: Set<String> = []
    try await soon {
      phases.insert("\(shown.model.phase)")
      return shown.model.value.fields.interval == 3
    }

    #expect(shown.model.everyText == "3")
    #expect(shown.model.phase == .open)
    #expect(phases == ["open"], "never held: nothing of his was out")
    tasks.close()
  }

  @Test func while_another_action_is_out_the_controls_are_held() async throws {
    final class Holder {}
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)
    let other = Holder()

    #expect(h.model.beginAction(for: other))
    #expect(!shown.model.controlsEnabled)
    #expect(!shown.model.everyEnabled)

    h.model.endAction(for: other)
    #expect(shown.model.controlsEnabled)
    #expect(shown.model.everyEnabled)
    tasks.close()
  }

  // MARK: Days

  /// Review Focus 4.
  @Test func ends_on_a_date_after_midnight_counts_from_the_new_today() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await harness(clock: clock)
    let tasks = try TasksScreen(h)
    let shown = try await open("bins", on: tasks)
    #expect(shown.model.value.untilFrom == LocalDate("2026-11-26"))

    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    try await soon { shown.model.value.untilFrom == LocalDate("2026-11-27") }

    await h.server.holdCommands()
    shown.model.choose(.ends(.onADate))
    await h.server.callHeld()
    let sent = try #require(await h.server.sent.last)
    #expect(
      JSON.write(sent)
        == #"{"type":"set-todo-repeat","taskId":"bins","repeat":{"every":"week","interval":1,"from":"schedule","until":"2026-12-25"},"today":"2026-11-27","at":"2026-11-27T00:00:01.000Z"}"#
    )
    await h.server.release()
    tasks.close()
  }

  /// Review Focus 5.
  @Test func a_week_starting_on_monday_orders_the_toggles_from_monday() async throws {
    let tasks = try TasksScreen(try await harness(world: try repeatWorld(weekStart: 1)))
    let shown = try await open("bins", on: tasks)

    #expect(shown.model.shownWeekdays.map(\.name).first == "Monday")
    #expect(shown.model.shownWeekdays.map(\.name).last == "Sunday")
    #expect(shown.model.shownWeekdays.filter(\.isOn).map(\.name) == ["Thursday"])
    #expect(shown.model.shownWeekdays.first { $0.isOn }?.isEnabled == false, "the last one on")
    tasks.close()
  }
}
