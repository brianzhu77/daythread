import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

private let notDone = Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil)

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// A receipt whose message is `text`.
private func said(_ text: String) -> JSONValue { .object(["message": .string(text)]) }

/// The Tasks world's one link: `paint` blocked by `buy`.
private let paintByBuy = (blocked: "paint", blocker: "buy")

/// The Tasks world at `revision` with `links`, each to-do's fields in `changing` laid over its own, and the to-do
/// `dropping` taken out of its to-dos (its rows stay).
private func pickerWorld(
  revision: Int = 1, changing: [String: JSONObject] = [:],
  links: [(blocked: String, blocker: String)] = [paintByBuy], dropping: String? = nil
) throws -> Workspace {
  var object = try #require(try TasksFixtures.workspace(changing: changing, links: links).json().objectValue)
  object["revision"] = .number(String(revision))
  if let dropping, let todos = object["tasks"]?.arrayValue {
    object["tasks"] = .array(todos.filter { $0.objectValue?["id"]?.stringValue != dropping })
  }
  return try #require(Workspace(.object(object)))
}

/// How a row's `Blocked by…` is reached: `⋯`'s menu, the context menu, `More`'s sheet, VoiceOver's custom action.
enum BlockedByWayIn: CaseIterable, Sendable {
  case menu, contextMenu, more, customAction
}

/// The blocker picker on the Tasks screen (`native-phase-1.md` §17.6): presented at once from any of a row's four ways
/// in, filled by the readings of its to-do, nothing sent while it is up; on any way out one `link-tasks` with what
/// changed, waited for, said in the Tasks notice with `Undo`; closed from code, nothing sent or said.
@MainActor
@Suite struct TasksBlockerTests {
  private func harness(world: Workspace? = nil) async throws -> Harness {
    try await TasksScreen.harness(world: try world ?? pickerWorld())
  }

  /// The picker presented over the screen once it is on screen, its model and its controller.
  private func picker(on tasks: TasksScreen) async throws
    -> (model: BlockerPickerModel, controller: BlockerPickerViewController)
  {
    try await soon {
      guard let presented = tasks.screen.presentedViewController else { return false }
      return !presented.isBeingPresented && presented.viewIfLoaded?.window != nil
    }
    let navigation = try #require(tasks.screen.presentedViewController as? UINavigationController, "no picker")
    let controller = try #require(navigation.viewControllers.first as? BlockerPickerViewController)
    let model = try #require(tasks.screen.blockerPicker)
    #expect(controller.model === model)
    #expect(navigation === tasks.screen.blockerNavigation)
    return (model, controller)
  }

  /// The picker of `taskId` (a row of `view`), presented and filled by its first reading.
  private func open(
    _ taskId: String, in view: TaskLists.View = .open, on tasks: TasksScreen
  ) async throws -> (model: BlockerPickerModel, controller: BlockerPickerViewController) {
    tasks.screen.select(view)
    try await soon { tasks.screen.list.lists?.view == view && tasks.screen.list.lists?.rows(of: taskId).first != nil }
    tasks.screen.presentBlockerPicker(for: try tasks.item(taskId))
    let shown = try await picker(on: tasks)
    try await soon { shown.model.value != nil }
    return shown
  }

  /// A tap on `taskId`'s row of the picker's list, as UIKit hands it.
  private func tap(
    _ taskId: String, in shown: (model: BlockerPickerModel, controller: BlockerPickerViewController)
  ) throws {
    let value = try #require(shown.model.value)
    let place = try #require(
      shown.model.matches.firstIndex { value.options[$0].taskId.hasSameCodeUnits(as: taskId) }, "no row of \(taskId)")
    let path = IndexPath(item: place, section: 0)
    let list = shown.controller.list
    #expect(shown.controller.collectionView(list, shouldSelectItemAt: path))
    shown.controller.collectionView(list, didSelectItemAt: path)
  }

  private func isPicked(
    _ taskId: String, in shown: (model: BlockerPickerModel, controller: BlockerPickerViewController)
  ) throws -> Bool {
    let option = try #require(
      shown.model.value?.options.first { $0.taskId.hasSameCodeUnits(as: taskId) }, "no option \(taskId)")
    return shown.model.isPicked(option)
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

  /// `bike`'s picker with `pack` ticked, `Done`: once the sheet has gone, the change answered `Blocked by Pack the
  /// bag`; returns the operation once the notice says it.
  private func blockBikeByPack(_ h: Harness, _ tasks: TasksScreen) async throws -> String {
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    await h.server.holdCommands()
    tasks.screen.closeBlockerPicker()
    #expect(await h.server.sent.isEmpty, "not while the sheet is up")
    try await soon { tasks.screen.presentedViewController == nil }
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, links: [paintByBuy, (blocked: "bike", blocker: "pack")]),
        receipt: said("Blocked by Pack the bag"))
    }
    try await soon { tasks.notice?.undoing == operationId }
    return operationId
  }

  // MARK: Presented

  @Test func blocked_by_presents_the_picker_at_once_with_an_empty_list_then_fills_it() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { tasks.screen.list.lists?.view == .open && tasks.screen.list.lists?.rows(of: "paint").first != nil }
    let paintItem = try tasks.item("paint")

    try tasks.choose("Blocked by 1…", on: "paint")

    // In the same turn: presented, its list empty and no words of loading (R3).
    let navigation = try #require(tasks.screen.presentedViewController as? UINavigationController)
    #expect(navigation === tasks.screen.blockerNavigation)
    let controller = try #require(navigation.viewControllers.first as? BlockerPickerViewController)
    #expect(controller.model === tasks.screen.blockerPicker)
    #expect(controller.collectionView(controller.list, numberOfItemsInSection: 0) == 0)
    #expect(controller.model.value == nil)
    #expect(controller.contentUnavailableConfiguration == nil)
    #expect(tasks.screen.sheet == .blockerPicker(taskId: "paint"))
    #expect(controller.navigationItem.title == "Blocked by")
    #expect(controller.navigationItem.subtitle == "Paint the fence")
    #expect(navigation.modalPresentationStyle == .popover)
    let popover = try #require(navigation.popoverPresentationController)
    #expect(popover.sourceView === tasks.screen.list.collectionView)
    #expect(popover.sourceRect == tasks.screen.list.sourceRect(of: paintItem))
    let adapted = popover.adaptiveSheetPresentationController
    #expect(adapted.detents.map(\.identifier) == [.medium, .large])
    #expect(adapted.selectedDetentIdentifier == .medium)
    #expect(adapted.prefersGrabberVisible)

    try await soon { controller.model.value != nil }
    #expect(controller.collectionView(controller.list, numberOfItemsInSection: 0) > 0)
    #expect(try isPicked("buy", in: (controller.model, controller)))
    #expect(tasks.notice == nil)
    #expect(await h.server.sent.isEmpty, "opening it sends nothing")
    tasks.close()
  }

  @Test(arguments: BlockedByWayIn.allCases)
  func each_way_in_presents_the_picker(_ way: BlockedByWayIn) async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.list.lists?.rows(of: "pack").first != nil }
    let packItem = try tasks.item("pack")
    let shownLists = try #require(tasks.screen.list.lists)
    let packMenu = shownLists.menu(of: try #require(shownLists.row(packItem)))

    switch way {
    case .menu:
      try tasks.choose("Blocked by…", on: "pack")
    case .contextMenu:
      let context = try #require(tasks.screen.list.contextMenu(of: packItem))
      let third = try #require(context.children.last as? UIMenu)
      let blockedBy = try #require(
        third.children.compactMap { $0 as? UIAction }.first { $0.title == "Blocked by…" }, "no Blocked by…")
      blockedBy.performWithSender(nil, target: nil)
    case .more:
      tasks.screen.presentMore(packItem)
      try await soon { tasks.screen.presentedViewController is UIAlertController }
      try await chooseInAlert("Blocked by…", on: tasks.screen)
    case .customAction:
      let actions = try tasks.look("pack").customActions(of: packMenu)
      let blockedBy = try #require(actions.first { $0.action == .pickBlockers }, "no custom action")
      #expect(blockedBy.title == "Blocked by…")
      tasks.screen.list.perform(blockedBy, on: packItem)
    }
    let shown = try await picker(on: tasks)

    #expect(shown.model.taskId == "pack")
    #expect(shown.model.owner == "one")
    #expect(tasks.screen.sheet == .blockerPicker(taskId: "pack"))
    #expect(tasks.notice == nil)
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  @Test func at_the_accessibility_sizes_the_picker_starts_large() async throws {
    let tasks = try TasksScreen(try await harness(), size: .accessibilityExtraExtraExtraLarge)
    _ = try await open("pack", in: .today, on: tasks)

    let navigation = try #require(tasks.screen.presentedViewController)
    #expect(
      navigation.popoverPresentationController?.adaptiveSheetPresentationController.selectedDetentIdentifier == .large)
    tasks.close()
  }

  /// Corrections: the presentation helper presents nothing while the screen is off its window, for both sheets.
  @Test func neither_sheet_presents_off_its_window() async throws {
    let tasks = try TasksScreen(try await harness())
    try await soon { tasks.screen.list.lists?.rows(of: "bins").first != nil }
    let packItem = try tasks.item("pack")
    let binsItem = try tasks.item("bins")
    tasks.away()
    try await soon { !tasks.screen.inWindow }

    tasks.screen.presentBlockerPicker(for: packItem)
    tasks.screen.presentRepeatEditor(for: binsItem)
    try await turns()

    #expect(tasks.screen.presentedViewController == nil)
    #expect(tasks.navigation.presentedViewController == nil)
    #expect(tasks.screen.blockerPicker == nil)
    #expect(tasks.screen.repeatEditor == nil)
    #expect(tasks.screen.sheet == nil)
    tasks.back()
    tasks.close()
  }

  /// R6: `Blocked by…` is matched on its action alone, so a choice from a menu read before a link was made elsewhere
  /// (`Blocked by 1…` now) is taken.
  @Test func blocked_by_from_a_menu_whose_count_changed_is_taken() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.list.lists?.rows(of: "pack").first != nil }
    let before = try #require(tasks.screen.list.lists)
    let packRow = try #require(before.row(try tasks.item("pack")))
    let oldChoice = try #require(before.menu(of: packRow).groups.flatMap(\.items).first { $0.action == .pickBlockers })
    #expect(oldChoice.title == "Blocked by…")

    await h.server.add([
      .workspace(
        .full(try pickerWorld(revision: 2, links: [paintByBuy, (blocked: "pack", blocker: "bank")]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon {
      (try? tasks.look("pack"))?.row.blockedByLabel == "Blocked by 1…"
        && tasks.screen.shown?.readAt == tasks.screen.readAtNow
    }
    tasks.screen.list.perform(oldChoice, on: try tasks.item("pack"))
    let shown = try await picker(on: tasks)

    #expect(shown.model.taskId == "pack")
    #expect(tasks.notice == nil, "no `Not done`")
    tasks.close()
  }

  /// A sheet reopened is a new ask: picker A swiped away asks a reading with no sheet; picker B, opened on the same to-do
  /// while that reading is out, asks one of its own, which is not found equal to A's and fills B's list.
  @Test func a_picker_reopened_while_the_closing_reading_is_out_is_filled() async throws {
    let gate = ReadGate()
    let h = try await harness()
    let tasks = try TasksScreen(h, read: gate.read)
    tasks.screen.select(.open)
    try await eventually {
      await gate.releaseAll()
      return tasks.screen.list.lists?.view == .open && tasks.screen.list.lists?.rows(of: "bike").first != nil
    }
    let bikeItem = try tasks.item("bike")
    tasks.screen.presentBlockerPicker(for: bikeItem)
    let first = try await picker(on: tasks)
    try await eventually {
      await gate.releaseAll()
      return first.model.value != nil
    }
    let asked = await gate.waits.requested.count

    // UIKit dismisses A, then tells the screen: a reading with no sheet is asked, and held.
    let navigation = try #require(tasks.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)
    navigation.dismiss(animated: false)
    try await soon { tasks.screen.presentedViewController == nil }
    tasks.screen.presentationControllerDidDismiss(presentation)
    #expect(tasks.screen.sheet == nil)
    tasks.drawn()
    try await eventually { await gate.waits.requested.count == asked + 1 }

    tasks.screen.presentBlockerPicker(for: bikeItem)
    let second = try await picker(on: tasks)
    #expect(second.model !== first.model)
    try await eventually {
      await gate.releaseAll()
      return second.model.value != nil
    }
    #expect(tasks.screen.sheetReading?.sheet == .blockerPicker(taskId: "bike"))
    #expect(await h.server.sent.isEmpty)
    tasks.close()
  }

  // MARK: What a way out sends

  @Test func done_sends_one_link_tasks_with_the_diff() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let operationId = try await blockBikeByPack(h, tasks)

    #expect(await h.server.sent.count == 1)
    let sent = try #require(await h.server.sent.last)
    #expect(
      JSON.write(sent)
        == #"{"type":"link-tasks","taskId":"bike","add":["pack"],"remove":[],"at":"2026-11-26T12:00:00.000Z"}"#)
    #expect(tasks.notice == Notice(text: "Blocked by Pack the bag", kind: .done, undoing: operationId))
    #expect(tasks.screen.blockerPicker == nil)
    #expect(tasks.screen.sheet == nil)
    tasks.close()
  }

  @Test func a_swipe_down_sends_the_same() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    await h.server.holdCommands()
    let navigation = try #require(tasks.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)

    // UIKit dismisses it, then tells the screen.
    navigation.dismiss(animated: false)
    try await soon { tasks.screen.presentedViewController == nil }
    tasks.screen.presentationControllerDidDismiss(presentation)
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, links: [paintByBuy, (blocked: "bike", blocker: "pack")]),
        receipt: said("Blocked by Pack the bag"))
    }
    try await soon { tasks.notice != nil }

    #expect(await h.server.sent.count == 1)
    #expect(
      JSON.write(try #require(await h.server.sent.last))
        == #"{"type":"link-tasks","taskId":"bike","add":["pack"],"remove":[],"at":"2026-11-26T12:00:00.000Z"}"#)
    #expect(tasks.notice == Notice(text: "Blocked by Pack the bag", kind: .done, undoing: operationId))
    #expect(tasks.screen.blockerPicker == nil)
    tasks.close()
  }

  /// Review Focus 2: `Done`, then UIKit's own dismissal reported before `Done`'s completion runs (a swipe begun as he
  /// tapped): one `link-tasks`.
  @Test func done_then_a_late_dismissal_sends_one_link_tasks() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    await h.server.holdCommands()
    let navigation = try #require(tasks.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)

    tasks.screen.closeBlockerPicker()
    tasks.screen.presentationControllerDidDismiss(presentation)
    try await soon { tasks.screen.presentedViewController == nil }
    // A second way out taken would meet the first's action out (the gate) and say `Not done` while it is held.
    try await turns()
    #expect(tasks.notice == nil, "no second way out was taken")
    #expect(await h.server.sent.filter { type(of: $0) == "link-tasks" }.count == 1)
    let operationId = try await answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, undo: $0, links: [paintByBuy, (blocked: "bike", blocker: "pack")]),
        receipt: said("Blocked by Pack the bag"))
    }
    try await soon { tasks.notice?.undoing == operationId }
    try await turns()

    #expect(await h.server.sent.filter { type(of: $0) == "link-tasks" }.count == 1)
    tasks.close()
  }

  /// A list fed by a control sends nothing for what it already shows: closed with nothing changed, or with a tick
  /// taken back, it sends nothing and says nothing.
  @Test func nothing_changed_sends_nothing_and_says_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    _ = try await open("bike", on: tasks)
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    #expect(tasks.screen.sheet == nil)

    let again = try await open("bike", on: tasks)
    try tap("pack", in: again)
    try tap("pack", in: again)
    #expect(!(try isPicked("pack", in: again)))
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  @Test func taking_one_off_says_unblocked() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("paint", on: tasks)
    #expect(try isPicked("buy", in: shown))
    try tap("buy", in: shown)
    #expect(!(try isPicked("buy", in: shown)))
    await h.server.holdCommands()
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    let operationId = try await answerHeld(h) {
      applied(try changes(from: 1, to: 2, undo: $0, links: []), receipt: said("Unblocked"))
    }
    try await soon { tasks.notice != nil }

    #expect(
      JSON.write(try #require(await h.server.sent.last))
        == #"{"type":"link-tasks","taskId":"paint","add":[],"remove":["buy"],"at":"2026-11-26T12:00:00.000Z"}"#)
    #expect(tasks.notice == Notice(text: "Unblocked", kind: .done, undoing: operationId))
    tasks.close()
  }

  /// An `already-applied` answer has no receipt: the server's words for the change sent, the one added's title from
  /// the reading the picker showed.
  @Test func an_already_applied_answer_says_the_composed_words() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)

    // What the engine asks after `already-applied`: the whole copy.
    await h.server.add([
      .outcome(.alreadyApplied(owner: "one")),
      .workspace(
        .full(try pickerWorld(revision: 2, links: [paintByBuy, (blocked: "bike", blocker: "pack")]), owner: "one")),
    ])
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.notice != nil }

    #expect(tasks.notice?.text == "Blocked by Pack the bag")
    #expect(await h.server.sent.filter { type(of: $0) == "link-tasks" }.count == 1)
    tasks.close()
  }

  // MARK: The notice

  @Test func undo_undoes_the_link_change() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let operationId = try await blockBikeByPack(h, tasks)

    await h.server.add([applied(try changes(from: 2, to: 3, links: [paintByBuy]))])
    try tasks.undo()
    try await soon { tasks.notice?.kind == .undone }

    #expect(
      JSON.write(try #require(await h.server.sent.last)) == #"{"type":"undo","targetOperationId":"\#(operationId)"}"#)
    #expect(tasks.notice == Notice(text: "Undone", kind: .undone, undoing: nil))
    tasks.close()
  }

  @Test func a_refusal_says_not_done() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)

    await h.server.add([
      .outcome(.refused(message: "Order tiles already waits on this one", owner: "one")),
      .workspace(.unchanged(revision: 1, owner: "one")),
    ])
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(await h.server.sent.filter { type(of: $0) == "link-tasks" }.count == 1)
    tasks.close()
  }

  /// D51: a to-do set aside with no line still opens the picker; an add the server refuses says `Not done`.
  @Test func on_a_set_aside_to_do_with_no_line_it_opens_and_a_refused_add_says_not_done() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.notToday)
    try await soon {
      tasks.screen.list.lists?.view == .notToday && tasks.screen.list.lists?.rows(of: "plants").first != nil
    }
    try tasks.choose("Blocked by…", on: "plants")
    let shown = try await picker(on: tasks)
    try await soon { shown.model.value != nil }
    #expect(shown.model.taskId == "plants")
    try tap("pack", in: shown)

    await h.server.add([
      .outcome(.refused(message: "That to-do is in Trash", owner: "one")),
      .workspace(.unchanged(revision: 1, owner: "one")),
    ])
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.notice != nil }

    #expect(tasks.notice == notDone)
    #expect(
      JSON.write(try #require(await h.server.sent.last))
        == #"{"type":"link-tasks","taskId":"plants","add":["pack"],"remove":[],"at":"2026-11-26T12:00:00.000Z"}"#)
    tasks.close()
  }

  /// Questions 18: the gate refusing the commit (another action out) sends nothing and says `Not done`, since his
  /// picks are lost otherwise.
  @Test func the_gate_refusing_the_change_says_not_done() async throws {
    final class Holder {}
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    let other = Holder()
    #expect(h.model.beginAction(for: other))

    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil && tasks.notice != nil }

    #expect(tasks.notice == notDone)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    h.model.endAction(for: other)
    tasks.close()
  }

  // MARK: Closed from elsewhere

  @Test func the_picker_closes_when_its_to_do_is_gone() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)

    await h.server.add([.workspace(.full(try pickerWorld(revision: 2, dropping: "bike"), owner: "one"))])
    await h.model.refresh()
    try await soon { tasks.screen.presentedViewController == nil }

    #expect(tasks.screen.blockerPicker == nil)
    #expect(tasks.screen.sheet == nil)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  /// Review Focus 2: an account change dismisses the picker from code; nothing of his picks is sent or said.
  @Test func an_account_change_dismisses_the_picker_and_hands_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    let navigation = try #require(tasks.screen.presentedViewController)
    let presentation = try #require(navigation.presentationController)

    await h.server.add([.workspace(.full(try pickerWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await soon { tasks.screen.presentedViewController == nil }
    #expect(tasks.screen.blockerPicker == nil)
    #expect(tasks.screen.blockerNavigation == nil)
    #expect(tasks.screen.sheet == nil)

    // Every way out reached afterwards finds no picker.
    tasks.screen.closeBlockerPicker()
    tasks.screen.presentationControllerDidDismiss(presentation)
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  /// An account change while `Done`'s dismissal runs: the change made under the first account is not sent once the
  /// sheet has gone, and nothing is said.
  @Test func an_account_change_during_dones_dismissal_sends_nothing_and_says_nothing() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    await h.server.holdCommands()

    tasks.screen.closeBlockerPicker()
    // The tab bar's reset, in the same turn as `Done`, before its dismissal has ended.
    tasks.screen.accountShown("two")
    #expect(tasks.screen.accountResets == 1)
    try await soon { tasks.screen.presentedViewController == nil }
    try await turns()
    #expect(await h.server.sent.isEmpty)
    #expect(tasks.notice == nil)
    tasks.close()
  }

  /// An account change while the change is out (held, then answered): nothing of the first account's is said under the
  /// second.
  @Test func an_account_change_while_the_change_is_out_says_nothing() async throws {
    let relay = StateRelay()
    let h = try await TasksScreen.harness(world: try pickerWorld(), relay: relay)
    let tasks = try TasksScreen(h)
    var noticesSaid: [Notice] = []
    let notice = tasks.screen.screenNotice.notice
    let noted = notice.onChange
    notice.onChange = { shown in
      if let shown { noticesSaid.append(shown) }
      noted?(shown)
    }
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    await h.server.holdCommands()
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    try await answerHeld(h) {
      relay.hold()
      return applied(
        try changes(from: 1, to: 2, undo: $0, links: [paintByBuy, (blocked: "bike", blocker: "pack")]),
        receipt: said("Blocked by Pack the bag"))
    }
    await h.engine.settled()

    // The states that held the answer never reach the model; the next one is another account's.
    relay.discardKept()
    await h.server.add([.workspace(.full(try pickerWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    relay.release()
    try await soon { h.model.state.owner == "two" }
    try await soon { !h.model.actionIsOut }
    try await turns()

    #expect(noticesSaid.isEmpty, "nothing of the first account's change is said under the second")
    #expect(tasks.notice == nil)
    tasks.close()
  }

  /// D36: the row's line comes with the reading that holds the answer, not before; `Undo`'s reading takes it away.
  @Test func the_rows_line_shows_the_new_blocker_with_the_answer_and_goes_with_undo() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("pack", in: shown)
    #expect(try tasks.look("bike").row.blockedBy == nil)
    await h.server.holdCommands()
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    await h.server.callHeld()
    tasks.drawn()
    #expect(try tasks.look("bike").row.blockedBy == nil, "nothing predicted while the change is out")

    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([
      applied(
        try changes(from: 1, to: 2, undo: operationId, links: [paintByBuy, (blocked: "bike", blocker: "pack")]),
        receipt: said("Blocked by Pack the bag"))
    ])
    await h.server.release()
    try await soon { tasks.notice?.undoing == operationId }
    try await soon { (try? tasks.look("bike"))?.row.blockedBy == "Blocked by Pack the bag" }
    #expect(h.model.workspace?.revision == 2, "with the reading that holds the answer")

    await h.server.add([applied(try changes(from: 2, to: 3, links: [paintByBuy]))])
    try tasks.undo()
    try await soon { tasks.notice?.kind == .undone }
    try await soon { (try? tasks.look("bike"))?.row.blockedBy == nil }
    tasks.close()
  }

  /// Only a to-do that is gone closes its picker: one completed elsewhere keeps it open, its list read again.
  @Test func a_to_do_completed_elsewhere_keeps_its_picker_open() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    let readingsBefore = tasks.screen.readingsApplied

    await h.server.add([
      .workspace(
        .full(
          try pickerWorld(revision: 2, changing: ["bike": ["status": .string("done"), "doneOn": .string("2026-11-26")]]),
          owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.workspace?.revision == 2 && tasks.screen.readingsApplied > readingsBefore }
    try await soon { tasks.screen.sheetReading?.readAt == tasks.screen.readAtNow }
    try await turns()

    #expect(tasks.screen.presentedViewController != nil, "still up")
    #expect(tasks.screen.blockerPicker === shown.model)
    #expect(tasks.screen.sheet == .blockerPicker(taskId: "bike"))
    tasks.close()
  }

  /// His ticks are kept by id across a reading: a ticked to-do renamed elsewhere stays ticked, and `Done` adds it.
  @Test func a_reading_keeps_his_picks_by_id() async throws {
    let h = try await harness()
    let tasks = try TasksScreen(h)
    let shown = try await open("bike", on: tasks)
    try tap("bank", in: shown)

    await h.server.add([
      .workspace(.full(try pickerWorld(revision: 2, changing: ["bank": ["title": .string("Ring the bank")]]), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { shown.model.value?.options.first { $0.taskId == "bank" }?.words == "Ring the bank" }
    #expect(try isPicked("bank", in: shown))

    await h.server.holdCommands()
    tasks.screen.closeBlockerPicker()
    try await soon { tasks.screen.presentedViewController == nil }
    await h.server.callHeld()
    #expect(
      JSON.write(try #require(await h.server.sent.last))
        == #"{"type":"link-tasks","taskId":"bike","add":["bank"],"remove":[],"at":"2026-11-26T12:00:00.000Z"}"#)
    await h.server.release()
    tasks.close()
  }
}
