import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// Thursday, the Tasks world's today.
private let today = LocalDate("2026-11-26")!
private let todayPageId = "day:2026-11-26"
private let notDone = Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil)

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// Whether `view`'s lists, applied, show a row of `taskId`.
@MainActor
private func isListed(_ tasks: TasksScreen, _ view: TaskLists.View, _ taskId: String) -> Bool {
  tasks.items(view).contains { $0.taskId == taskId }
}

/// The Tasks world's pages and to-dos as the server answers them after a command.
private enum Answer {
  /// A plan row of `taskId` dated `date`, its words the to-do's title.
  static func planRow(_ taskId: String, on date: String) throws -> Block {
    let title = try #require(try TasksFixtures.workspace().task(taskId)?.title)
    let words: JSONValue = .array([.object(["type": .string("text"), "text": .string(title), "styles": .object([:])])])
    return Block(
      id: "row-\(taskId)-\(date)", type: "task",
      props: ["taskId": .string(taskId), "role": .string("plan"), "planDate": .string(date)], content: words,
      children: [])
  }

  /// The world's page `id`, with `rows` added at its end.
  static func page(_ id: String, adding rows: [Block] = []) throws -> JSONValue {
    let shown = try #require(try TasksFixtures.workspace().page(id))
    var raw = shown.raw
    raw["document"] = .string(Document.write(Document.blocks(shown.document) + rows))
    return .object(raw)
  }

  /// A new day page dated `date` holding `rows`.
  static func dayPage(_ date: String, _ rows: [Block]) -> JSONValue {
    .object([
      "id": .string("day:\(date)"), "type": .string("daily"), "date": .string(date), "title": .string(""),
      "document": .string(Document.write(rows)),
    ])
  }

  /// The world's to-do `id` at `version`, `fields` laid over it.
  static func task(_ id: String, version: Int, _ fields: JSONObject) throws -> JSONValue {
    var raw = try #require(try TasksFixtures.workspace().task(id)?.raw)
    raw["version"] = .number(String(version))
    for key in fields.keys { raw[key] = fields[key] }
    return .object(raw)
  }

  /// The whole world at `revision`, each to-do's fields in `changing` laid over its own, its pages changed by `pages`,
  /// the server's slot `undo`'s when given.
  static func world(
    revision: Int, changing changes: [String: JSONObject] = [:], undo: JSONValue? = nil,
    pages: (inout [JSONValue]) throws -> Void = { _ in }
  ) throws -> Workspace {
    var object = try #require(try TasksFixtures.workspace(changing: changes).json().objectValue)
    object["revision"] = .number(String(revision))
    if let undo { object["undo"] = undo }
    var all = object["pages"]?.arrayValue ?? []
    try pages(&all)
    object["pages"] = .array(all)
    return try #require(Workspace(.object(object)))
  }

  /// The whole world at `revision`, `pack` repeating weekly from today beside `bins`.
  static func packRepeatingWeekly(revision: Int) throws -> Workspace {
    var object = try #require(try TasksFixtures.workspace().json().objectValue)
    object["revision"] = .number(String(revision))
    let pack: JSONValue = .object([
      "id": .string("repeat-pack"), "taskId": .string("pack"), "every": .string("week"), "interval": .number("1"),
      "from": .string("schedule"), "slot": .string("2026-11-26"), "start": .string("2026-11-26"),
      "createdAt": .string("2026-11-26T12:00:00.000Z"),
    ])
    object["todoRepeats"] = .array((object["todoRepeats"]?.arrayValue ?? []) + [pack])
    return try #require(Workspace(.object(object)))
  }

  /// A line `words` typed at the end of the world's page `pageId`: the document as drawn with it, and the one it was
  /// typed on. `taskId`: the line is a to-do row of that id, a plan row with no day, as a row typed on a day page is.
  static func typed(_ words: String, on pageId: String, taskId: String? = nil, in workspace: Workspace?) throws
    -> (document: String, base: String)
  {
    let base = try #require(workspace?.page(pageId)?.document)
    let content: JSONValue = .array([.object(["type": .string("text"), "text": .string(words), "styles": .object([:])])])
    let added =
      taskId.map {
        Block(
          id: "row-\($0)", type: "task", props: ["taskId": .string($0), "role": .string("plan")], content: content,
          children: [])
      } ?? Block(id: "typed-line", type: "paragraph", props: [:], content: content, children: [])
    return (Document.write(Document.blocks(base) + [added]), base)
  }
}

/// A Tasks row's actions (`native-phase-1.md` §15.6): each sent and waited for, the notice and its `Undo`, each
/// refusal said, one action at a time for the whole app.
@MainActor
@Suite struct TasksActionTests {
  /// Answers the call the server holds with `reply`, made with the operation id it was sent under, and returns it.
  @discardableResult
  private func answerHeld(_ h: Harness, _ reply: (String) throws -> TestServer.Reply) async throws -> String {
    await h.server.callHeld()
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([try reply(operationId)])
    await h.server.release()
    return operationId
  }

  /// `Bring back to today` on `plants` in `Not today`, answered with the slot its operation's; returns the operation
  /// once the notice offers its `Undo` and the row has left.
  private func bringBackPlants(_ h: Harness, _ tasks: TasksScreen) async throws -> String {
    tasks.screen.select(.notToday)
    try await soon { isListed(tasks, .notToday, "plants") }
    await h.server.hold()
    try tasks.choose("Bring back to today", on: "plants")
    let operationId = try await answerHeld(h) {
      applied(
        try changes(
          from: 1, to: 2, pages: [try Answer.page(todayPageId, adding: [try Answer.planRow("plants", on: "2026-11-26")])],
          tasks: [try Answer.task("plants", version: 2, ["paused": .bool(false)])], undo: $0))
    }
    try await soon { tasks.notice?.undoing == operationId }
    try await soon { !isListed(tasks, .notToday, "plants") }
    return operationId
  }

  /// The first item of the row's menu as drawn now.
  private func firstItem(of taskId: String, in tasks: TasksScreen) throws -> RowMenu.Item {
    let shown = try #require(tasks.screen.list.lists)
    let drawnRow = try #require(shown.row(try tasks.item(taskId)))
    return try #require(shown.menu(of: drawnRow).groups.first?.items.first)
  }

  /// Chooses `title` in the action sheet showing: the sheet goes, and once it has gone its action's handler runs, as
  /// the system does on a tap (the handler is called from the dismissal's completion). The handler is read by key:
  /// UIKit gives a test no other way to run it.
  private func chooseInSheet(_ tasks: TasksScreen, _ title: String) async throws {
    typealias Handler = @convention(block) (UIAlertAction) -> Void
    let sheet = try #require(tasks.screen.presentedViewController as? UIAlertController, "no sheet")
    let action = try #require(sheet.actions.first { $0.title == title }, "no \(title)")
    let handler = try #require(action.value(forKey: "handler") as AnyObject?)
    sheet.dismiss(animated: false)
    try await soon { tasks.screen.presentedViewController == nil }
    unsafeBitCast(handler, to: Handler.self)(action)
  }

  // MARK: What each sends and says

  @Test func plan_today_sends_plan_task_with_no_from_and_says_on_today() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    #expect(try tasks.look("read").row.menuKey.plannedToday == false)

    await h.server.hold()
    try tasks.choose("Plan today", on: "read")
    let operationId = try await answerHeld(h) {
      applied(
        try changes(
          from: 1, to: 2, pages: [try Answer.page(todayPageId, adding: [try Answer.planRow("read", on: "2026-11-26")])],
          undo: $0))
    }
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == Notice(text: "On today", kind: .done, undoing: operationId))
    let sent = try #require(await h.server.sent.last)
    #expect(JSON.write(sent) == #"{"type":"plan-task","taskId":"read","date":"2026-11-26","today":"2026-11-26"}"#)
    try await soon { (try? tasks.look("read"))?.row.menuKey.plannedToday == true }
    #expect(try tasks.look("read").row.menuKey.setAside == false)
    tasks.close()
  }

  @Test func bring_back_to_today_leaves_not_today_with_the_answer() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.notToday)
    try await soon { isListed(tasks, .notToday, "plants") }

    await h.server.hold()
    try tasks.choose("Bring back to today", on: "plants")
    await h.server.callHeld()
    tasks.drawn()
    #expect(isListed(tasks, .notToday, "plants"), "listed while the command is out")
    #expect(try tasks.look("plants").acting)
    let operationId = try await answerHeld(h) {
      applied(
        try changes(
          from: 1, to: 2,
          pages: [try Answer.page(todayPageId, adding: [try Answer.planRow("plants", on: "2026-11-26")])],
          tasks: [try Answer.task("plants", version: 2, ["paused": .bool(false)])], undo: $0))
    }
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == Notice(text: "On today", kind: .done, undoing: operationId))
    #expect(await h.server.sent.last == Command.planTask(taskId: "plants", date: today, from: nil, today: today))
    try await soon { !isListed(tasks, .notToday, "plants") }
    tasks.close()
  }

  @Test func not_today_sends_the_day_rows_form() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }

    await h.server.add([applied(try changes(from: 1, to: 2))])
    try tasks.choose("Not today", on: "pack")
    try await soon { tasks.notice != nil }
    let sent = try #require(await h.server.sent.last)
    #expect(JSON.write(sent) == #"{"type":"not-today","taskId":"pack","date":"2026-11-26","onlyThisDay":true}"#)
    #expect(tasks.notice?.text == "Not today — won’t carry over")
    try await soon { !h.model.actionIsOut }

    await h.server.add([applied(try changes(from: 2, to: 3))])
    try tasks.choose("Not today", on: "bank")
    try await soon { tasks.notice?.text == "Not today — won’t carry over · due Thu still tracked" }
    try await soon { !h.model.actionIsOut }

    // Another device planned it for Friday meanwhile: only today's row leaves.
    await h.server.add([
      applied(
        try changes(
          from: 3, to: 4, pages: [try Answer.page("day:2026-11-27", adding: [try Answer.planRow("bank", on: "2026-11-27")])]),
        receipt: .object(["message": .string("Removed from the day")]))
    ])
    try tasks.choose("Not today", on: "bank")
    try await soon { tasks.notice?.text == "Removed from Thu · still planned for Fri" }
    #expect(await h.server.sent.filter { type(of: $0) == "not-today" }.count == 3)
    tasks.close()
  }

  @Test func a_day_of_another_day_says_the_short_form() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    await h.server.add([
      applied(try changes(from: 1, to: 2, pages: [Answer.dayPage("2026-11-30", [try Answer.planRow("read", on: "2026-11-30")])]))
    ])
    try tasks.choose("Next week · Mon 11/30", on: "read")
    try await soon { tasks.notice != nil }

    #expect(
      await h.server.sent.last
        == Command.planTask(taskId: "read", date: LocalDate("2026-11-30")!, from: nil, today: today))
    #expect(tasks.notice?.text == "Moved to Mon 11/30")
    try await soon { !isListed(tasks, .open, "read") }
    tasks.close()
  }

  /// D25: no `from` is sent, so the server keeps today's row as history, and `Today` lists the plan rows of today's
  /// page whatever the planned day.
  @Test func another_day_from_today_keeps_the_row_in_today() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }
    #expect(try tasks.look("pack").row.menuKey.plannedToday)

    await h.server.add([
      applied(try changes(from: 1, to: 2, pages: [Answer.dayPage("2026-11-30", [try Answer.planRow("pack", on: "2026-11-30")])]))
    ])
    try tasks.choose("Next week · Mon 11/30", on: "pack")
    try await soon { tasks.notice != nil }

    let sent = try #require(await h.server.sent.last)
    #expect(JSON.write(sent) == #"{"type":"plan-task","taskId":"pack","date":"2026-11-30","today":"2026-11-26"}"#)
    #expect(tasks.notice?.text == "Moved to Mon 11/30")
    try await soon { (try? tasks.look("pack"))?.row.menuKey.plannedToday == false }
    #expect(isListed(tasks, .today, "pack"), "still in Today")
    #expect(try tasks.look("pack").row.menuKey.setAside == false)
    #expect(try firstItem(of: "pack", in: tasks).title == "Plan today")
    tasks.screen.select(.upcoming)
    try await soon { tasks.items(.upcoming).contains { $0.taskId == "pack" && $0.date == LocalDate("2026-11-30") } }
    tasks.close()
  }

  /// Each state of today's page sends and says so; the page named is today's live page, and with none (being asked
  /// for, in Trash) the to-do's own page, `read`'s being yesterday's.
  @Test func plan_today_is_sent_in_each_of_todays_page_states() async throws {
    let named = ["live": todayPageId, "being asked for": "day:2026-11-25", "in Trash": "day:2026-11-25"]
    for state in ["live", "being asked for", "in Trash"] {
      let pageState = try Answer.world(revision: 1, changing: ["read": ["sourcePageId": .string("day:2026-11-25")]]) {
        pages in
        switch state {
        case "being asked for":
          pages.removeAll { $0.objectValue?["id"]?.stringValue == todayPageId }
        case "in Trash":
          let at = try #require(pages.firstIndex { $0.objectValue?["id"]?.stringValue == todayPageId })
          var trashed = try #require(pages[at].objectValue)
          trashed["trashedAt"] = .string("2026-11-26T08:00:00.000Z")
          pages[at] = .object(trashed)
        default:
          break
        }
      }
      let h = try await TasksScreen.harness(world: pageState)
      let tasks = try TasksScreen(h)
      tasks.screen.select(.open)
      try await soon { isListed(tasks, .open, "read") }
      #expect(tasks.screen.pageNamed(onDay: today, taskId: "read") == named[state], "\(state)")
      #expect(tasks.screen.pageNamed(onDay: today, taskId: "bike") == (state == "live" ? todayPageId : nil), "\(state)")
      // While today's page is asked for, the engine's own `ensure-day` may go first in the pass.
      await h.server.add([
        applied(try changes(from: 1, to: 2, pages: [Answer.dayPage("2026-11-26", [])])),
        applied(try changes(from: 2, to: 3)),
      ])

      try tasks.choose("Plan today", on: "read")
      try await soon { tasks.notice != nil }

      #expect(tasks.notice?.text == "On today", "\(state)")
      #expect(
        await h.server.sent.last == Command.planTask(taskId: "read", date: today, from: nil, today: today), "\(state)")
      tasks.close()
    }
  }

  // MARK: Pick date

  @Test func pick_date_opens_the_calendar_and_a_day_picked_is_sent_after_its_dismissal() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    try tasks.choose("Pick date…", on: "read")
    try await soon { tasks.screen.presentedViewController is DayPickerViewController }
    let picker = try #require(tasks.screen.presentedViewController as? DayPickerViewController)
    picker.loadViewIfNeeded()
    let selection = try #require(picker.calendarView.selectionBehavior as? UICalendarSelectionSingleDate)
    #expect(selection.selectedDate == nil, "nothing selected")
    #expect(!picker.dateSelection(selection, canSelectDate: DateComponents(year: 2026, month: 11, day: 25)))
    #expect(picker.dateSelection(selection, canSelectDate: DateComponents(year: 2026, month: 11, day: 26)))

    await h.server.add([applied(try changes(from: 1, to: 2))])
    picker.dateSelection(selection, didSelectDate: DateComponents(year: 2026, month: 11, day: 28))
    #expect(!h.model.actionIsOut, "nothing starts before the calendar has gone")
    try await soon { tasks.notice != nil }

    #expect(
      await h.server.sent.last
        == Command.planTask(taskId: "read", date: LocalDate("2026-11-28")!, from: nil, today: today))
    #expect(tasks.notice?.text == "Moved to Sat 11/28")
    #expect(tasks.screen.presentedViewController == nil)
    tasks.close()
  }

  @Test func cancelling_the_calendar_sends_nothing() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    try tasks.choose("Pick date…", on: "read")
    try await soon { tasks.screen.presentedViewController is DayPickerViewController }
    let picker = try #require(tasks.screen.presentedViewController as? DayPickerViewController)
    let presentation = try #require(picker.presentationController)
    tasks.screen.dismiss(animated: false)
    picker.presentationControllerDidDismiss(presentation)
    try await soon { tasks.screen.presentedViewController == nil }
    try await turns()

    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    #expect(!h.model.actionIsOut)
    tasks.close()
  }

  @Test func a_day_before_today_by_then_says_not_done() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    try tasks.choose("Pick date…", on: "read")
    try await soon { tasks.screen.presentedViewController is DayPickerViewController }
    let picker = try #require(tasks.screen.presentedViewController as? DayPickerViewController)
    picker.loadViewIfNeeded()
    let selection = try #require(picker.calendarView.selectionBehavior as? UICalendarSelectionSingleDate)

    // The calendar left open across the account's midnight.
    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    #expect(h.model.today == LocalDate("2026-11-27"))
    picker.dateSelection(selection, didSelectDate: DateComponents(year: 2026, month: 11, day: 26))
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  @Test func a_day_picked_after_the_account_changed_sends_nothing() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    try tasks.choose("Pick date…", on: "read")
    try await soon { tasks.screen.presentedViewController is DayPickerViewController }
    let picker = try #require(tasks.screen.presentedViewController as? DayPickerViewController)
    picker.loadViewIfNeeded()
    let selection = try #require(picker.calendarView.selectionBehavior as? UICalendarSelectionSingleDate)

    await h.server.add([.workspace(.full(try Answer.world(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    picker.dateSelection(selection, didSelectDate: DateComponents(year: 2026, month: 11, day: 28))
    try await soon { tasks.screen.presentedViewController == nil }
    try await turns()

    #expect(await h.server.sent.isEmpty, "made for the first account, it is not sent under the second")
    #expect(tasks.notice == nil)
    tasks.close()
  }

  // MARK: Undo

  @Test func undo_brings_the_row_back() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    let operationId = try await bringBackPlants(h, tasks)

    await h.server.add([
      applied(
        try changes(
          from: 2, to: 3, pages: [try Answer.page(todayPageId)],
          tasks: [try Answer.task("plants", version: 3, ["paused": .bool(true)])]))
    ])
    try tasks.undo()
    try await soon { tasks.notice?.kind == .undone }

    #expect(tasks.notice == Notice(text: "Undone", kind: .undone, undoing: nil))
    #expect(await h.server.sent.last == Command.undo(targetOperationId: operationId))
    try await soon { isListed(tasks, .notToday, "plants") }
    #expect(!h.model.actionIsOut)
    tasks.close()
  }

  @Test func a_refused_undo_says_cant_undo() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    _ = try await bringBackPlants(h, tasks)

    await h.server.add([
      .outcome(.refused(message: "Cannot undo after later changes; current values kept", owner: "one")),
      .workspace(.unchanged(revision: 2, owner: "one")),
    ])
    try tasks.undo()
    try await soon { tasks.notice?.text != "On today" }
    #expect(tasks.notice == Notice(text: "Can't undo · changed since", kind: .failed, undoing: nil))
    tasks.close()
  }

  @Test func a_failed_undo_says_couldnt_undo() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    _ = try await bringBackPlants(h, tasks)

    // No reply: the server cannot be reached.
    try tasks.undo()
    try await soon { tasks.notice?.text != "On today" }
    #expect(tasks.notice == Notice(text: "Couldn't undo · your text is kept", kind: .failed, undoing: nil))
    tasks.close()
  }

  @Test func the_undo_is_withdrawn_when_the_slot_moves() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    _ = try await bringBackPlants(h, tasks)

    // Another device's change took the slot.
    await h.server.add([
      .workspace(
        .full(
          try Answer.world(revision: 3, changing: ["plants": ["paused": .bool(false)]], undo: marker("op-elsewhere", 3)),
          owner: "one"))
    ])
    await h.model.refresh()
    try await soon { tasks.notice?.undoing == nil }
    #expect(tasks.notice?.text == "On today", "the words stay until their time")
    #expect(tasks.screen.noticeOf == nil)
    tasks.close()
  }

  @Test func the_tasks_notice_holds_the_slot_while_it_offers_undo() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    let operationId = try await bringBackPlants(h, tasks)
    #expect(tasks.notice?.undoing == operationId)
    #expect(h.model.holdsUndoSlot)

    // A tick of his takes the slot: the Undo is withdrawn, and the slot let go.
    tasks.screen.tick("ferns")
    try await soon { tasks.notice?.undoing == nil }
    try await soon { !h.model.holdsUndoSlot }
    tasks.close()
  }

  // MARK: Whether the list chosen in still lists the to-do (`still`)

  /// The fix wave's S1: `still` reuses the shown lists' index when the state's published number and replayed records
  /// are those the lists were read at; nothing of a workspace is compared on the main actor (what it compares,
  /// `ReadAt`, holds none). States whose workspaces equal the shown one are read off the main actor as unchanged,
  /// which moves what the shown lists were read at on with them.
  @Test func an_action_reuses_the_shown_index_when_nothing_arrived_since_its_reading() async throws {
    let world = try TasksFixtures.workspace()
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let appliedBefore = tasks.screen.readingsApplied
    // Two states whose workspaces equal the one shown: offline (the server does not answer), then back with the same
    // copy loaded again (built apart).
    await h.model.refresh()
    try await soon { h.model.state.offline }
    await h.server.add([.workspace(.full(world, owner: "one"))])
    await h.model.refresh()
    try await soon { !h.model.state.offline }
    try await soon {
      tasks.drawn()
      return tasks.screen.shown?.readAt == tasks.screen.readAtNow
    }
    #expect(tasks.screen.readingsApplied == appliedBefore, "each was read as unchanged")

    await h.server.add([applied(try changes(from: 1, to: 2))])
    try tasks.choose("Plan today", on: "read")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice?.text == "On today")
    #expect(tasks.screen.stillIndexesReused == 1)
    #expect(tasks.screen.stillIndexesBuilt == 0)
    tasks.close()
  }

  /// S1: a state arrived since the shown lists were read (its reading still out) makes `still` build an index of the
  /// workspace drawn now rather than reuse the shown lists' stale one: a to-do ticked elsewhere is not acted on.
  @Test func an_action_after_a_state_not_yet_read_builds_its_own_index() async throws {
    let gate = ReadGate()
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h, read: gate.read)
    tasks.screen.select(.open)
    try await eventually {
      await gate.releaseAll()
      return isListed(tasks, .open, "read")
    }
    let readAt = try #require(tasks.screen.shown?.readAt)
    let readsAsked = await gate.waits.requested.count

    await h.server.add([
      .workspace(
        .full(
          try Answer.world(revision: 2, changing: ["read": ["status": .string("done"), "version": .number("2")]]),
          owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    tasks.drawn()
    try await eventually { await gate.waits.requested.count > readsAsked }
    #expect(tasks.screen.shown?.readAt == readAt, "the lists shown are still the earlier reading's")
    #expect(isListed(tasks, .open, "read"), "drawn as listed")

    try tasks.choose("Plan today", on: "read")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(tasks.screen.stillIndexesBuilt == 1)
    #expect(tasks.screen.stillIndexesReused == 0)
    #expect(!(await h.server.sent.contains { type(of: $0) == "plan-task" }))
    await gate.releaseAll()
    tasks.close()
  }

  // MARK: Refused before anything is sent

  @Test func a_choice_after_the_to_do_left_the_list_sends_nothing() async throws {
    let relay = StateRelay()
    let h = try await TasksScreen.harness(relay: relay)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    // Another device ticked it: the state saying so is held back from the screen, which still lists it.
    relay.hold()
    await h.server.add([
      .workspace(
        .full(try Answer.world(revision: 2, changing: ["read": ["status": .string("done"), "version": .number("2")]]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { !relay.kept.isEmpty }
    // His words are on their way, so the choice waits for the state that draws them, and the tick's comes with it.
    let letter = try Answer.typed("Post the letter", on: "errands", in: h.model.workspace)
    h.model.wrote(pageId: "errands", document: letter.document, singleDeleteIds: [], startedFrom: letter.base, owner: "one")
    try tasks.choose("Plan today", on: "read")
    try await soon { relay.kept.contains { !$0.drafts.isEmpty } }
    relay.release()
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(!(await h.server.sent.contains { type(of: $0) == "plan-task" }), "nothing sent")
    try await soon { !isListed(tasks, .open, "read") }
    #expect(!h.model.actionIsOut)
    tasks.close()
  }

  @Test func offline_says_not_done() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    // The server, asked, does not answer.
    await h.model.refresh()
    try await soon { h.model.state.offline }

    try tasks.choose("Plan today", on: "read")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(try tasks.look("read").row.menuKey.plannedToday == false, "nothing changed")
    #expect(isListed(tasks, .open, "read"))
    #expect(!h.model.actionIsOut)
    tasks.close()
  }

  @Test func a_menu_made_yesterday_sends_nothing() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let planToday = try firstItem(of: "read", in: tasks)

    tasks.screen.choose(planToday, on: try tasks.item("read"), madeFor: LocalDate("2026-11-25")!)
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(!h.model.actionIsOut)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  /// The page an action names (the controller's ruling after Task 10's review): the day it writes on, today's live page
  /// for `Not today`; when that page has words that could not be saved, nothing is sent and the day page's words for
  /// it are said. A move to a day with no page, for a to-do with no page of its own, names none and goes.
  @Test func the_page_an_action_names_holds_it_while_its_words_cannot_be_saved() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }
    #expect(tasks.screen.pageNamed(onDay: today, taskId: "pack") == todayPageId, "today's live page")
    let walk = try Answer.typed("Walk", on: todayPageId, in: h.model.workspace)
    h.model.wrote(pageId: todayPageId, document: walk.document, singleDeleteIds: [], startedFrom: walk.base, owner: "one")
    try await soon { !h.model.state.drafts.isEmpty }
    // Stuck: the server will not take the document, so the page's save cannot be made.
    await h.server.add([.saved(.refused(message: "The document is not acceptable"))])

    try tasks.choose("Not today", on: "pack")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone, "the day page's words for it")
    #expect(await h.server.sent.compactMap { type(of: $0) } == ["save-editor"], "its save was tried, not the command")
    try await soon { !h.model.actionIsOut }

    // `read` to Monday: no page of Monday, and none of its own; nothing to wait for.
    #expect(tasks.screen.pageNamed(onDay: LocalDate("2026-11-30")!, taskId: "read") == nil)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    await h.server.add([applied(try changes(from: 1, to: 2))])
    try tasks.choose("Next week · Mon 11/30", on: "read")
    try await soon { tasks.notice?.text == "Moved to Mon 11/30" }
    #expect(await h.server.sent.last.flatMap { type(of: $0) } == "plan-task")
    tasks.close()
  }

  /// Tasks lists the drawn workspace, so a to-do typed on today's page and not saved yet is there at once (planned
  /// today by its row there, so its first item is `Not today`); its action names today's page, whose words are saved
  /// first, then the command goes.
  @Test func a_to_do_typed_on_todays_page_is_saved_then_acted_on() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }
    let milk = try Answer.typed("Buy milk", on: todayPageId, taskId: "milk", in: h.model.workspace)
    h.model.wrote(pageId: todayPageId, document: milk.document, singleDeleteIds: [], startedFrom: milk.base, owner: "one")
    try await soon { isListed(tasks, .today, "milk") }
    #expect(await h.server.sent.isEmpty, "listed before any save")
    var savedPage = try #require(try TasksFixtures.workspace().page(todayPageId)?.raw)
    savedPage["document"] = .string(milk.document)
    let savedMilk: JSONValue = .object([
      "id": .string("milk"), "title": .string("Buy milk"), "status": .string("open"), "paused": .bool(false),
      "version": .number("1"), "deadlineOn": .null, "attentionOn": .null,
    ])
    await h.server.add([
      savedAs(try changes(from: 1, to: 2, pages: [.object(savedPage)], tasks: [savedMilk])),
      applied(try changes(from: 2, to: 3)),
    ])

    try tasks.choose("Not today", on: "milk")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice?.text == "Not today — won’t carry over")
    #expect(await h.server.sent.compactMap { type(of: $0) } == ["save-editor", "not-today"], "the save first")
    tasks.close()
  }

  /// A move to a day with no page names the to-do's own page instead: a to-do typed on today's page whose save is
  /// refused is not moved, and the words for it are said.
  @Test func a_move_to_a_day_with_no_page_names_the_to_dos_own_page() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }
    let milk = try Answer.typed("Buy milk", on: todayPageId, taskId: "milk", in: h.model.workspace)
    h.model.wrote(pageId: todayPageId, document: milk.document, singleDeleteIds: [], startedFrom: milk.base, owner: "one")
    try await soon { isListed(tasks, .today, "milk") }
    #expect(tasks.screen.pageNamed(onDay: LocalDate("2026-11-30")!, taskId: "milk") == todayPageId, "its own page")
    #expect(tasks.screen.pageNamed(onDay: LocalDate("2026-11-27")!, taskId: "milk") == "day:2026-11-27", "the day's")
    await h.server.add([.saved(.refused(message: "The document is not acceptable"))])

    try tasks.choose("Next week · Mon 11/30", on: "milk")
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(await h.server.sent.compactMap { type(of: $0) } == ["save-editor"])
    #expect(!h.model.actionIsOut)
    tasks.close()
  }

  // MARK: One at a time

  @Test func one_action_at_a_time_across_tasks_and_the_day_screen() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    let day = try RowScreen(h.model)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    // A Tasks action out: the day screen's swipe sends nothing.
    await h.server.holdCommands()
    try tasks.choose("Plan today", on: "read")
    await h.server.callHeld()
    try day.swipe("Pack the bag", "Tomorrow")
    #expect(!day.editor.pausesRowActions, "no action of the day screen's began")
    #expect(await h.server.sent.count == 1)
    await h.server.add([applied(try changes(from: 1, to: 2))])
    await h.server.release()
    try await soon { tasks.notice != nil && !h.model.actionIsOut }
    let said = tasks.notice

    // A day-screen action out: Tasks offers no swipe, and a choice sends nothing.
    await h.server.holdCommands()
    try day.swipe("Call the bank", "Not today")
    await h.server.callHeld()
    tasks.drawn()
    let bike = try tasks.item("bike")
    #expect(tasks.screen.list.swipe(of: bike) == nil)
    tasks.screen.choose(try firstItem(of: "bike", in: tasks), on: bike, madeFor: today)
    #expect(await h.server.sent.count == 2)
    #expect(tasks.notice == said, "the gate refuses in silence, as on the day page")
    await h.server.add([applied(try changes(from: 2, to: 3))])
    await h.server.release()
    try await soon { day.notice != nil && !h.model.actionIsOut }
    try await turns()
    #expect(await h.server.sent.filter { type(of: $0) == "plan-task" }.count == 1, "bike was never planned")
    day.close()
    tasks.close()
  }

  @Test func the_acting_to_dos_rows_are_dimmed_and_every_rows_actions_held() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    await h.server.holdCommands()
    try tasks.choose("Plan today", on: "read")
    await h.server.callHeld()
    tasks.drawn()

    #expect(try tasks.look("read").acting)
    #expect(try !tasks.look("bike").acting)
    let open = tasks.items(.open)
    #expect(open.allSatisfy { tasks.screen.list.look(of: $0)?.actionsEnabled == false }, "every row's actions held")
    #expect(open.allSatisfy { tasks.screen.list.swipe(of: $0) == nil })
    // The circles still tick.
    tasks.screen.tick("bank")
    #expect(h.status("bank") == .done)
    #expect(tasks.screen.held["bank"] == .done)
    try await soon { h.model.state.pending == 1 }

    // The plan's call is the one held when the reply is scripted, so it takes it: the engine sends one call at a
    // time, and the tick's command goes only after the plan's answer (unscripted, offline).
    await h.server.callHeld()
    #expect(await h.server.waitingCalls == 1)
    #expect(await h.server.sent.count == 1, "the tick's command is not sent while the plan's is out")
    await h.server.add([applied(try changes(from: 1, to: 2))])
    await h.server.release()
    try await soon { !h.model.actionIsOut }
    tasks.drawn()
    #expect(try !tasks.look("read").acting)
    #expect(try tasks.look("bike").actionsEnabled)
    tasks.close()
  }

  @Test func an_account_change_while_an_action_is_out_says_nothing() async throws {
    let relay = StateRelay()
    let h = try await TasksScreen.harness(relay: relay)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    // Every notice the screen shows is recorded: the account change takes a notice already said away, so reading the
    // notice at the end alone would not see one said and dismissed.
    var said: [Notice] = []
    let notice = tasks.screen.screenNotice.notice
    let noted = notice.onChange
    notice.onChange = { shown in
      if let shown { said.append(shown) }
      noted?(shown)
    }
    await h.server.hold()
    try tasks.choose("Plan today", on: "read")
    try await answerHeld(h) { _ in
      relay.hold()
      return applied(try changes(from: 1, to: 2))
    }
    await h.engine.settled()

    // The states that held the answer never reach the model; the next one is another account's.
    relay.discardKept()
    await h.server.add([.workspace(.full(try Answer.world(revision: 7), owner: "two"))])
    await h.model.refresh()
    relay.release()
    try await soon { h.model.state.owner == "two" }
    try await soon { !h.model.actionIsOut }
    try await turns()

    #expect(said.isEmpty, "nothing of the first account's action is said under the second")
    #expect(tasks.notice == nil)
    tasks.close()
  }

  /// As the day page says nothing of an answer unless its own page is shown, Tasks says nothing of one that arrives
  /// after he left it, and so holds no Undo slot a draft on Today would wait for.
  @Test func an_answer_after_he_left_tasks_is_not_said_and_holds_no_slot() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    await h.server.hold()
    try tasks.choose("Plan today", on: "read")
    await h.server.callHeld()

    tasks.away()
    try await soon { !tasks.screen.inWindow }
    try await answerHeld(h) {
      applied(
        try changes(
          from: 1, to: 2, pages: [try Answer.page(todayPageId, adding: [try Answer.planRow("read", on: "2026-11-26")])],
          undo: $0))
    }
    try await soon { !h.model.actionIsOut }
    try await turns()

    #expect(tasks.notice == nil)
    #expect(!h.model.holdsUndoSlot)
    tasks.close()
  }

  // MARK: Through the list's one entry point

  @Test func a_choice_from_a_menu_left_open_after_its_row_left_says_not_done() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let readItem = try tasks.item("read")
    let planToday = try firstItem(of: "read", in: tasks)

    // Ticked on another device while its menu was open.
    await h.server.add([
      .workspace(
        .full(
          try Answer.world(revision: 2, changing: ["read": ["status": .string("done"), "version": .number("2")]]),
          owner: "one"))
    ])
    await h.model.refresh()
    try await soon { !isListed(tasks, .open, "read") }
    tasks.screen.list.perform(planToday, on: readItem)
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  @Test func a_choice_on_a_row_held_by_its_tick_says_not_done() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let readItem = try tasks.item("read")
    let planToday = try firstItem(of: "read", in: tasks)

    tasks.screen.tick("read")
    tasks.screen.list.perform(planToday, on: readItem)
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(!h.model.actionIsOut)
    try await turns()
    #expect(!(await h.server.sent.contains { type(of: $0) == "plan-task" }))
    tasks.close()
  }

  @Test func a_choice_from_a_menu_made_before_midnight_says_not_done() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let shown = try #require(tasks.screen.list.lists)
    let readRow = try #require(shown.row(try tasks.item("read")))
    let thursdaysTomorrow = try #require(shown.menus[readRow.menuKey]?.groups.last?.items.first)
    #expect(thursdaysTomorrow.title == "Tomorrow · Fri 11/27")

    // The menu stays open across the account's midnight; the lists are worked out again for Friday.
    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    try await soon { tasks.screen.list.lists?.today == LocalDate("2026-11-27") && isListed(tasks, .open, "read") }
    tasks.screen.list.perform(thursdaysTomorrow, on: try tasks.item("read"))
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone, "Friday's menu holds `Tomorrow · Sat 11/28`, not Thursday's item")
    try await turns()
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  @Test func a_choice_while_another_action_is_out_says_nothing() async throws {
    final class Holder {}
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let readItem = try tasks.item("read")
    let planToday = try firstItem(of: "read", in: tasks)
    let other = Holder()
    #expect(h.model.beginAction(for: other))
    try await soon {
      tasks.drawn()
      return !tasks.screen.list.state.actionsEnabled
    }

    tasks.screen.list.perform(planToday, on: readItem)
    try await turns()

    #expect(tasks.notice == nil, "the gate refuses in silence, as on the day page")
    #expect(await h.server.sent.isEmpty)
    h.model.endAction(for: other)
    tasks.close()
  }

  // MARK: Other ways in

  @Test func more_holds_another_day_pick_date_and_repeat_then_cancel() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    #expect(try tasks.swipeTitles("read") == ["Plan today", "More"])

    tasks.screen.presentMore(try tasks.item("read"))
    try await soon { tasks.screen.presentedViewController != nil }

    let sheet = try #require(tasks.screen.presentedViewController as? UIAlertController)
    #expect(sheet.preferredStyle == .actionSheet)
    #expect(
      sheet.actions.map(\.title) == [
        "Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Blocked by…",
        "Repeat…", "Cancel",
      ])
    #expect(sheet.actions.map(\.style) == [.default, .default, .default, .default, .default, .default, .cancel])
    #expect(await h.server.sent.isEmpty, "opening it sends nothing")
    tasks.close()
  }

  @Test func a_day_chosen_in_more_is_sent_and_one_chosen_once_its_row_is_held_says_not_done() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }

    tasks.screen.presentMore(try tasks.item("read"))
    try await soon { tasks.screen.presentedViewController is UIAlertController }
    await h.server.add([applied(try changes(from: 1, to: 2))])
    try await chooseInSheet(tasks, "Tomorrow · Fri 11/27")
    try await soon { tasks.notice != nil }
    #expect(
      await h.server.sent.last
        == Command.planTask(taskId: "read", date: LocalDate("2026-11-27")!, from: nil, today: today))
    #expect(tasks.notice?.text == "Moved to Fri 11/27")
    try await soon { !h.model.actionIsOut && tasks.screen.presentedViewController == nil }

    // The sheet keeps the items it was made with; the row is ticked while it is open.
    tasks.screen.presentMore(try tasks.item("bike"))
    try await soon { tasks.screen.presentedViewController is UIAlertController }
    tasks.screen.tick("bike")
    try await chooseInSheet(tasks, "Next week · Mon 11/30")
    try await soon { tasks.notice == notDone }
    try await turns()
    #expect(await h.server.sent.filter { type(of: $0) == "plan-task" }.count == 1)
    tasks.close()
  }

  @Test func voiceovers_custom_actions_run_the_same_items() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let shown = try #require(tasks.screen.list.lists)
    let readRow = try #require(shown.row(try tasks.item("read")))
    let readMenu = try #require(shown.menus[readRow.menuKey])
    let actions = try tasks.look("read").customActions(of: readMenu)
    #expect(actions.map(\.title).prefix(2) == ["Plan today", "Tomorrow · Fri 11/27"])

    await h.server.add([applied(try changes(from: 1, to: 2))])
    tasks.screen.list.perform(actions[1], on: try tasks.item("read"))
    try await soon { tasks.notice != nil }

    #expect(
      await h.server.sent.last
        == Command.planTask(taskId: "read", date: LocalDate("2026-11-27")!, from: nil, today: today))
    #expect(tasks.notice?.text == "Moved to Fri 11/27")
    tasks.close()
  }

  // MARK: Repeat… (1e.3a: the menu's third group, `More`, and the mark)

  @Test func repeat_chosen_presents_the_editor() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }

    try tasks.choose("Repeat…", on: "pack")
    let shown = try await tasks.editor()

    #expect(shown.model.taskId == "pack")
    #expect(tasks.screen.sheet == .repeatEditor(taskId: "pack"))
    #expect(tasks.notice == nil)
    #expect(await h.server.sent.isEmpty, "opening it sends nothing")
    tasks.close()
  }

  @Test func more_holds_another_day_pick_date_and_repeat() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }

    tasks.screen.presentMore(try tasks.item("pack"))
    try await soon { tasks.screen.presentedViewController is UIAlertController }
    let sheet = try #require(tasks.screen.presentedViewController as? UIAlertController)
    #expect(
      sheet.actions.map(\.title) == [
        "Tomorrow · Fri 11/27", "This weekend · Sat 11/28", "Next week · Mon 11/30", "Pick date…", "Blocked by…",
        "Repeat…", "Cancel",
      ])

    try await chooseInAlert("Repeat…", on: tasks.screen)
    let shown = try await tasks.editor()
    #expect(shown.model.taskId == "pack")
    #expect(tasks.notice == nil)
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  /// The third group's item is matched on its action alone (§17.4, R6): its words are live, and a rule changed while
  /// the menu was open must not turn the choice into a refusal.
  @Test func repeat_from_a_menu_whose_title_changed_is_taken() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "pack") }
    let before = try #require(tasks.screen.list.lists)
    let packRow = try #require(before.row(try tasks.item("pack")))
    let oldChoice = try #require(before.menu(of: packRow).groups.last?.items.last)
    #expect(oldChoice.title == "Repeat…")
    #expect(oldChoice.action == .editRepeat)

    // Made to repeat on another device while its menu was open.
    await h.server.add([.workspace(.full(try Answer.packRepeatingWeekly(revision: 2), owner: "one"))])
    await h.model.refresh()
    try await soon {
      (try? tasks.look("pack"))?.row.repeatLabel == "Repeat · Every week…"
        && tasks.screen.shown?.readAt == tasks.screen.readAtNow
    }
    tasks.screen.list.perform(oldChoice, on: try tasks.item("pack"))
    let shown = try await tasks.editor()

    #expect(shown.model.taskId == "pack")
    #expect(shown.model.value.fields.every == .week)
    #expect(tasks.notice == nil, "no `Not done`")
    tasks.close()
  }

  /// Every other item still needs its whole self, title included: a menu made before midnight holds Thursday's days.
  /// `This weekend · Sat 11/28` is the case the title decides: Friday's menu holds the same action as `Tomorrow · Sat
  /// 11/28`.
  @Test func a_menu_item_of_another_title_still_needs_its_title() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { isListed(tasks, .open, "read") }
    let thursday = try #require(tasks.screen.list.lists)
    let thursdays = thursday.menu(of: try #require(thursday.row(try tasks.item("read")))).groups.flatMap(\.items)
    let thursdaysTomorrow = try #require(thursdays.first { $0.title == "Tomorrow · Fri 11/27" })
    let thursdaysWeekend = try #require(thursdays.first { $0.title == "This weekend · Sat 11/28" })

    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    try await soon { tasks.screen.list.lists?.today == LocalDate("2026-11-27") && isListed(tasks, .open, "read") }
    let friday = try #require(tasks.screen.list.lists)
    let fridays = friday.menu(of: try #require(friday.row(try tasks.item("read")))).groups.flatMap(\.items)
    #expect(fridays.contains { $0.action == thursdaysWeekend.action && $0.title != thursdaysWeekend.title })

    for kept in [thursdaysWeekend, thursdaysTomorrow] {
      tasks.screen.list.perform(kept, on: try tasks.item("read"))
      try await soon { tasks.notice != nil }
      #expect(tasks.notice == notDone, "\(kept.title)")
      tasks.screen.screenNotice.dismiss()
      try await soon { tasks.notice == nil }
    }
    try await turns()
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  /// The mark's tap chooses the menu's `Repeat…` through the list's one entry point: the editor; while an action is
  /// out, nothing, in silence (the gate).
  @Test func the_mark_chooses_repeat_through_the_one_entry_point() async throws {
    final class Holder {}
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { isListed(tasks, .today, "bins") }
    let shownLists = try #require(tasks.screen.list.lists)
    let binsItem = try tasks.item("bins")
    let binsRow = try #require(shownLists.row(binsItem))
    let markChoice = try #require(try tasks.look("bins").repeatItem(of: shownLists.menu(of: binsRow)))

    let other = Holder()
    #expect(h.model.beginAction(for: other))
    try await soon {
      tasks.drawn()
      return !tasks.screen.list.state.actionsEnabled
    }
    #expect(!(try tasks.look("bins").markEnabled))
    tasks.screen.list.perform(markChoice, on: binsItem)
    try await turns()
    #expect(tasks.screen.presentedViewController == nil)
    #expect(tasks.notice == nil, "the gate refuses in silence")
    h.model.endAction(for: other)
    try await soon {
      tasks.drawn()
      return tasks.screen.list.state.actionsEnabled
    }

    tasks.screen.list.perform(markChoice, on: binsItem)
    let shown = try await tasks.editor()
    #expect(shown.model.taskId == "bins")
    #expect(shown.model.value.fields.every == .week)
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }
}
