import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

private typealias World = DraftDecisionFixtures

/// The days of a suggestion's menu made on Thursday, then `Pick date…`.
private let menuTitles = ["Sat 11/28", "Mon 11/30", "Pick date…"]

/// The answer to `move-draft` of `i2` to `date` by `operationId`: `i2` skipped until `date`, by the move, from a row;
/// `others` (`i4`'s state) as they were. The slot is the move's.
private func movedAnswer(
  from: Int, _ operationId: String, to date: String, others: [String: String] = [:]
) throws -> TestServer.Reply {
  var states = others
  states["i2"] = "skipped"
  return applied(
    try changes(
      from: from, to: from + 1,
      pages: [World.skippedDraft(states, fields: ["i2": ["until": date, "via": "row", "by": operationId]])],
      undo: operationId),
    receipt: World.said("Moved to \(date)"))
}

private func moveDraft(to date: String) throws -> JSONValue {
  try JSON.parse(
    #"{"type":"move-draft","pageId":"day:2026-11-26","itemId":"i2","date":"\#(date)","today":"2026-11-26"}"#)
}

/// §14.6: `Another day` on a carried suggestion skipped on earlier days: its menu of days, `move-draft` sent after his
/// words, `Moved to …` with the server's Undo, the calendar from the button, and every guard and refusal.
@MainActor
@Suite(.serialized) struct DraftAnotherDayTests {
  /// Today's screen, drawn and settled.
  private func shown(_ h: Harness) async throws -> RowScreen {
    let day = try RowScreen(h.model)
    try await World.settled(day)
    return day
  }

  /// The guest the screen handed for `id`.
  private func handedGuest(_ day: RowScreen, _ id: String) -> GuestRow? {
    day.screen.handedGuests.first { $0.id == id }
  }

  /// The cell the list draws guest `id` in.
  private func guestCell(_ day: RowScreen, _ id: String) throws -> GuestRowCell {
    day.drawn()
    let list = try #require(day.screen.list)
    let item = try #require(day.editor.orderedItems.firstIndex(of: .guest(id)), "no guest \(id)")
    let indexPath = IndexPath(item: item, section: 0)
    list.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
    list.layoutIfNeeded()
    return try #require(list.cellForItem(at: indexPath) as? GuestRowCell, "guest \(id) is not drawn as a guest")
  }

  /// A key he presses at `clock`'s time: the down arrow, which leaves `Walk` for the line under it, so it is typing
  /// that changes no words (nothing to save).
  private func keyInWalk(_ day: RowScreen) throws {
    let walk = try day.line("Walk")
    if !walk.isFirstResponder { #expect(walk.becomeFirstResponder()) }
    walk.selectedRange = NSRange(location: (walk.text as NSString).length, length: 0)
    walk.perform(NSSelectorFromString("caretToRowBelow"))
    day.drawn()
  }

  /// Today shown with no draft; a key at noon; then, a second later, the state with the skipped world's draft: held.
  private func heldScreen(_ clock: Clock) async throws -> (Harness, RowScreen) {
    let h = try await World.skippedHarness(draft: nil, clock: clock)
    let day = try await shown(h)
    try keyInWalk(day)
    clock.date = World.thursdayNoon.addingTimeInterval(1)
    await h.server.add([
      .workspace(.full(try copy(revision: 2, pages: World.skippedWorld(), tasks: World.tasks), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    try await World.settled(day)
    #expect(day.screen.suggestionsHeld)
    return (h, day)
  }

  /// The commands sent after the first `count`.
  private func sentAfter(_ h: Harness, _ count: Int) async -> [JSONValue] {
    Array(await h.server.sent.dropFirst(count))
  }

  /// `i2` moved to Saturday from its menu; returns the move's operation once `Moved to Sat, Nov 28` shows.
  private func movedToSaturday(_ h: Harness, _ day: RowScreen, others: [String: String] = [:]) async throws -> String {
    await h.server.holdCommands()
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    let operationId = try await World.answerHeld(h) { try movedAnswer(from: 1, $0, to: "2026-11-28", others: others) }
    try await soon { day.notice?.text.hasPrefix("Moved") == true }
    return operationId
  }

  // MARK: Which suggestions

  @Test func another_day_only_on_a_skipped_carried_suggestion() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    #expect(day.screen.drawnSuggestions == ["i2", "i4"])
    let menu = try #require(handedGuest(day, "i2")?.menu)
    #expect(menu.title == "Another day")
    #expect(menu.label == "Another day")
    #expect(menu.menuTitle == "Move to")
    #expect(menu.items.map(\.title) == menuTitles)
    #expect(menu.items.map(\.spokenName) == ["Move to Sat, Nov 28", "Move to Mon, Nov 30", "Move to another day"])
    #expect(menu.items.map(\.id) == ["day:2026-11-28@2026-11-26", "day:2026-11-30@2026-11-26", "pick@2026-11-26"])
    #expect(handedGuest(day, "i4") != nil)
    #expect(handedGuest(day, "i4")?.menu == nil, "a bullet")
    day.close()

    let plain = try await World.harness()
    let plainDay = try await shown(plain)
    #expect(plainDay.screen.drawnSuggestions == World.everyItem)
    #expect(plainDay.screen.handedGuests.allSatisfy { $0.menu == nil }, "nothing skipped on an earlier day")
    plainDay.close()
  }

  @Test func the_menu_comes_with_the_first_draw_after_a_hold() async throws {
    let (_, day) = try await heldScreen(World.thursday)
    #expect(day.screen.handedGuests.allSatisfy { $0.menu == nil }, "held: no guest with a menu")

    day.factsModel.showTapped()
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions == ["i2", "i4"])
    #expect(handedGuest(day, "i2")?.menu?.items.map(\.title) == menuTitles)
    day.close()
  }

  // MARK: A day chosen

  @Test func a_day_sends_move_draft_after_his_words_and_the_row_leaves_with_the_answer() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let before = await h.server.sent.count

    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [World.todayPage(walk: "Walk!")]))])
    await h.server.holdCommands()
    try day.type("!", atEndOf: "Walk")
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    try await World.held(h)
    #expect(day.screen.actingSuggestion == "i2", "its row dimmed while it is out")

    let move = try await World.answerHeld(h) { try movedAnswer(from: 2, $0, to: "2026-11-28") }
    try await soon { day.notice != nil }
    let sent = await sentAfter(h, before)
    #expect(sent.map { World.type(of: $0) } == ["save-editor", "move-draft"])
    let saved = words(of: sent.first?.objectValue?["document"]?.stringValue)
    #expect(saved.contains("Walk!"))
    #expect(sent.last == (try moveDraft(to: "2026-11-28")))
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions == ["i4"])
    #expect(day.factsModel.line == .segments(count: "1 suggestion", failed: false, offline: false))
    #expect(day.notice == Notice(text: "Moved to Sat, Nov 28", kind: .done, undoing: move))
    day.close()
  }

  @Test func its_undo_says_undone_and_brings_the_suggestion_back() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let move = try await movedToSaturday(h, day)

    await h.server.add([applied(try changes(from: 2, to: 3, pages: [World.skippedDraft()]))])
    try day.undo()
    try await soon { day.notice?.text == "Undone" }
    #expect(await h.server.sent.last == Command.undo(targetOperationId: move))
    #expect(day.notice == Notice(text: "Undone", kind: .undone, undoing: nil))
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions == ["i2", "i4"])
    day.close()
  }

  /// The account's midnight passed while the move's Undo was out: its answer says nothing on the next day's screen.
  @Test func a_moved_undo_answered_after_midnight_says_nothing() async throws {
    let clock = World.thursday
    let h = try await World.skippedHarness(clock: clock)
    let day = try await shown(h)
    _ = try await movedToSaturday(h, day)

    await h.server.holdCommands()
    try day.undo()
    try await World.held(h)
    clock.date = World.thursdayNoon.addingTimeInterval(86_400)
    h.model.checkToday()
    try await soon { h.model.today == World.tomorrow }
    day.drawn()
    try await soon { day.notice == nil }

    await h.server.add([applied(try changes(from: 2, to: 3, pages: [World.skippedDraft()]))])
    await h.server.release()
    try await soon { h.model.state.workspace?.revision == 3 }
    try await turns()
    #expect(day.notice == nil, "no Undone on Friday's screen")
    day.close()
  }

  /// `Another day` chosen while the `Skipped` notice of another skip offers `Move to`: as the move's send starts, that
  /// notice loses both its controls, its `Undo` and `Move to`.
  @Test func another_day_takes_both_controls_from_another_skips_notice() async throws {
    let h = try await World.skippedHarness(draft: World.skippedDraft(flights: true))
    let day = try await shown(h)
    #expect(day.screen.drawnSuggestions == ["i1", "i2", "i4"])
    await h.server.holdCommands()
    day.screen.suggestionTapped("i1", .skip)
    _ = try await World.answerHeld(h) {
      applied(
        try changes(from: 1, to: 2, pages: [World.skippedDraft(["i1": "skipped"], flights: true)], undo: $0),
        receipt: World.said("Skipped"))
    }
    try await soon { day.notice?.kind == .skipped }
    #expect(day.notice?.choices != nil, "the skip of a to-do offers Move to")
    #expect(day.screen.notice.choicesButton != nil)

    await h.server.holdCommands()
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    try await World.held(h)
    #expect(day.notice?.undoing == nil, "its Undo withdrawn")
    #expect(day.notice?.choices == nil, "its Move to withdrawn")
    try await soon { day.screen.notice.choicesButton == nil }

    _ = try await World.answerHeld(h) { try movedAnswer(from: 2, $0, to: "2026-11-28") }
    try await soon { day.notice?.text.hasPrefix("Moved") == true }
    day.close()
  }

  @Test func undone_within_three_seconds_of_a_key_the_suggestion_comes_back_held() async throws {
    let clock = World.thursday
    let h = try await World.skippedHarness(draft: World.skippedDraft(["i4": "skipped"]), clock: clock)
    let day = try await shown(h)
    #expect(day.screen.drawnSuggestions == ["i2"])
    _ = try await movedToSaturday(h, day, others: ["i4": "skipped"])
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions.isEmpty)

    try keyInWalk(day)
    clock.date = World.thursdayNoon.addingTimeInterval(1)
    await h.server.add([applied(try changes(from: 2, to: 3, pages: [World.skippedDraft(["i4": "skipped"])]))])
    try day.undo()
    try await soon { day.notice?.text == "Undone" }
    try await World.settled(day)
    #expect(day.screen.suggestionsHeld)
    let line = try #require(day.factsModel.line)
    #expect(line.shownSegments == [DraftLine.Segment(words: "Suggestions ready", buttons: [.show])])
    #expect(day.screen.drawnSuggestions.isEmpty)

    day.factsModel.showTapped()
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions == ["i2"])
    day.close()
  }

  // MARK: Refusals

  @Test func a_choice_for_a_suggestion_gone_meanwhile_sends_nothing() async throws {
    let relay = StateRelay()
    let h = try await World.skippedHarness(relay: relay)
    let day = try await shown(h)
    // Another device applied `i2`: the load saying so reaches the model, held back from the screen, which still shows
    // the suggestion when the day is chosen; it is drawn before the state that ends the hand-over of his words.
    relay.hold()
    let elsewhere = World.skippedWorld(draft: World.skippedDraft(["i2": "applied"]))
    await h.server.add([.workspace(.full(try copy(revision: 2, pages: elsewhere, tasks: World.tasks), owner: "one"))])
    await h.model.refresh()
    try await soon { !relay.kept.isEmpty }
    // Were the move sent, the server would take his words first.
    await h.server.add([savedAs(try changes(from: 2, to: 3, pages: [World.todayPage(walk: "Walk!")]))])

    try day.type("!", atEndOf: "Walk")
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    #expect(day.screen.actingSuggestion == "i2", "chosen while the page still shows it")
    try await soon { relay.kept.contains { !$0.drafts.isEmpty } }
    relay.release()
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not moved · changed elsewhere", kind: .failed, undoing: nil))
    #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "move-draft" })
    day.close()
  }

  /// A day chosen while a sheet is up (a row's `More`) cannot be sent: it says so.
  @Test func a_day_chosen_while_something_is_presented_says_not_done() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    try day.swipe("Water the plants", "More")
    try await soon { day.screen.presentedViewController != nil }

    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    try await turns()
    #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "move-draft" })
    day.close()
  }

  /// The state that holds the move's answer has no copy: what it moved cannot be read, so it says not done.
  @Test func a_move_whose_answer_holds_no_copy_says_not_done() async throws {
    let relay = StateRelay()
    let h = try await World.skippedHarness(relay: relay)
    let day = try await shown(h)

    await h.server.holdCommands()
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    try await World.answerHeld(h) { operationId in
      relay.hold()
      return try movedAnswer(from: 1, operationId, to: "2026-11-28")
    }
    await h.engine.settled()
    try await soon { !relay.kept.isEmpty }
    relay.changeKept { $0.workspace = nil }
    relay.release()
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    day.close()
  }

  @Test func each_refusal_says_its_words() async throws {
    let refusals = [
      ("Changed elsewhere since; nothing moved", "Not moved · changed elsewhere"),
      ("Pick a later day", "Not moved · pick a later day"),
    ]
    for (reason, text) in refusals {
      let h = try await World.skippedHarness()
      let day = try await shown(h)
      await h.server.add([
        .outcome(.refused(message: reason, owner: "one")), .workspace(.unchanged(revision: 1, owner: "one")),
      ])
      day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
      try await soon { day.notice != nil }
      #expect(day.notice == Notice(text: text, kind: .failed, undoing: nil), "\(reason)")
      #expect(await h.server.sent.last == (try moveDraft(to: "2026-11-28")))
      try await World.settled(day)
      #expect(day.screen.drawnSuggestions == ["i2", "i4"], "the suggestion stays")
      day.close()
    }
  }

  // MARK: The calendar

  /// `Pick date…` of `i2`'s menu; returns the calendar once it is presented.
  private func pickDate(_ day: RowScreen) async throws -> DayPickerViewController {
    day.editor.onGuestAction?("i2", "pick@2026-11-26")
    try await soon { day.screen.presentedViewController != nil }
    let calendar = try #require(day.screen.presentedViewController as? DayPickerViewController)
    calendar.loadViewIfNeeded()
    return calendar
  }

  private func selection(of calendar: DayPickerViewController) throws -> UICalendarSelectionSingleDate {
    try #require(calendar.calendarView.selectionBehavior as? UICalendarSelectionSingleDate)
  }

  @Test func pick_date_opens_the_calendar_at_the_button_and_a_day_picked_is_sent_after_its_dismissal() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let before = await h.server.sent.count
    let buttonRect = try #require(day.editor.sourceRect(ofGuest: "i2"))

    let calendar = try await pickDate(day)
    let single = try selection(of: calendar)
    #expect(single.selectedDate == nil, "nothing selected")
    #expect(!calendar.dateSelection(single, canSelectDate: DateComponents(year: 2026, month: 11, day: 26)))
    #expect(calendar.dateSelection(single, canSelectDate: DateComponents(year: 2026, month: 11, day: 27)))
    let popover = try #require(calendar.popoverPresentationController)
    #expect(popover.sourceView === day.screen.list)
    #expect(popover.sourceRect == buttonRect, "at the button")
    #expect(await h.server.sent.count == before, "opening it sends nothing")

    await h.server.holdCommands()
    calendar.dateSelection(single, didSelectDate: DateComponents(year: 2026, month: 12, day: 1))
    try await soon { day.screen.presentedViewController == nil }
    let move = try await World.answerHeld(h) { try movedAnswer(from: 1, $0, to: "2026-12-01") }
    try await soon { day.notice != nil }
    #expect(await sentAfter(h, before) == [try moveDraft(to: "2026-12-01")])
    #expect(day.notice == Notice(text: "Moved to Tue, Dec 1", kind: .done, undoing: move))
    day.close()

    let other = try await World.skippedHarness()
    let cancelling = try await shown(other)
    let sentBefore = await other.server.sent.count
    let cancelled = try await pickDate(cancelling)
    let presentation = try #require(cancelled.presentationController)
    cancelled.dismiss(animated: false)
    cancelled.presentationControllerDidDismiss(presentation)
    try await soon { cancelling.screen.presentedViewController == nil }
    try await turns()
    #expect(await other.server.sent.count == sentBefore, "cancelled: nothing sent")
    #expect(cancelling.notice == nil)
    cancelling.close()
  }

  /// §14.6: the suggestion gone while its calendar was open (another device applied it, and that state was drawn):
  /// nothing sent, `Not moved · changed elsewhere`, as when it goes during the hand-over.
  @Test func a_suggestion_gone_while_its_calendar_was_open_is_not_moved() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let before = await h.server.sent.count
    let calendar = try await pickDate(day)

    let elsewhere = World.skippedWorld(draft: World.skippedDraft(["i2": "applied"]))
    await h.server.add([.workspace(.full(try copy(revision: 2, pages: elsewhere, tasks: World.tasks), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    try await World.settled(day)
    #expect(day.screen.drawnSuggestions == ["i4"], "the state without i2 is drawn under the calendar")

    calendar.dateSelection(try selection(of: calendar), didSelectDate: DateComponents(year: 2026, month: 12, day: 1))
    try await soon { day.screen.presentedViewController == nil }
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not moved · changed elsewhere", kind: .failed, undoing: nil))
    #expect(await sentAfter(h, before).allSatisfy { World.type(of: $0) != "move-draft" })
    day.close()
  }

  /// The account changed while the calendar was up (`World.accountChanged`), to a copy without the suggestion: a day
  /// picked does nothing on the other account's screen, not even `Not moved`.
  @Test func after_the_account_changed_a_day_picked_does_nothing() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let calendar = try await pickDate(day)
    try await World.accountChanged(h, to: World.skippedWorld(draft: nil))
    try await World.settled(day)
    // A notice of the account shown now, which the other account's calendar must leave alone.
    let theirs = Notice(text: "Added", kind: .done, undoing: nil)
    day.screen.notice.show(theirs)
    let before = await h.server.sent.count

    calendar.dateSelection(try selection(of: calendar), didSelectDate: DateComponents(year: 2026, month: 12, day: 1))
    try await soon { day.screen.presentedViewController == nil }
    try await turns()
    #expect(day.notice == theirs, "their notice stays")
    #expect(!day.editor.pausesRowActions && day.factsModel.enabled, "nothing held")
    #expect(await h.server.sent.count == before, "nothing sent")
    day.close()
  }

  @Test func pick_date_has_the_moves_guards() async throws {
    // An action out: an apply of `i4` held at the server.
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let before = await h.server.sent.count
    await h.server.holdCommands()
    day.screen.suggestionTapped("i4", .apply)
    try await World.held(h)
    day.editor.onGuestAction?("i2", "pick@2026-11-26")
    try await turns()
    #expect(day.screen.presentedViewController == nil, "an action out")
    #expect(await sentAfter(h, before).map { World.type(of: $0) } == ["apply-draft"])
    await h.server.add([
      applied(try changes(from: 1, to: 2, pages: [World.skippedDraft(["i4": "applied"])]), receipt: World.said("Applied"))
    ])
    await h.server.release()
    try await soon { day.notice?.text == "Applied" }
    day.close()

    // Held. While held no suggestion is handed (the hold keeps none drawn while others wait), so the check that the
    // suggestion is drawn refuses this too: this part does not tell the hold's own check apart from it.
    let (heldHarness, heldDay) = try await heldScreen(World.thursday)
    let heldBefore = await heldHarness.server.sent.count
    heldDay.editor.onGuestAction?("i2", "pick@2026-11-26")
    try await turns()
    #expect(heldDay.screen.presentedViewController == nil, "held")
    #expect(await heldHarness.server.sent.count == heldBefore)
    heldDay.close()

    // The calendar already presented; a suggestion not drawn; a menu made yesterday.
    let other = try await World.skippedHarness()
    let otherDay = try await shown(other)
    let otherBefore = await other.server.sent.count
    let calendar = try await pickDate(otherDay)
    // UIKit itself refuses a second presentation, so this alone does not show the guard; a day chosen from the menu
    // meanwhile does: it would be sent without it.
    otherDay.editor.onGuestAction?("i2", "pick@2026-11-26")
    try await turns()
    #expect(otherDay.screen.presentedViewController === calendar, "the calendar already up")
    otherDay.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-26")
    try await soon { otherDay.notice != nil }
    #expect(otherDay.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    #expect(await other.server.sent.count == otherBefore, "nothing sent while the calendar is up")
    otherDay.screen.notice.dismiss()
    try await soon { otherDay.notice == nil }
    calendar.dismiss(animated: false)
    try await soon { otherDay.screen.presentedViewController == nil }
    otherDay.editor.onGuestAction?("i9", "pick@2026-11-26")
    try await turns()
    #expect(otherDay.screen.presentedViewController == nil, "not drawn")
    #expect(otherDay.notice == nil)
    otherDay.editor.onGuestAction?("i2", "pick@2026-11-25")
    try await soon { otherDay.notice != nil }
    #expect(otherDay.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    #expect(otherDay.screen.presentedViewController == nil)
    #expect(await other.server.sent.count == otherBefore)
    otherDay.close()
  }

  @Test func a_menu_made_yesterday_sends_nothing() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    day.editor.onGuestAction?("i2", "day:2026-11-28@2026-11-25")
    try await soon { day.notice != nil }
    #expect(day.notice == Notice(text: "Not done · your text is kept", kind: .failed, undoing: nil))
    try await turns()
    #expect(await h.server.sent.allSatisfy { World.type(of: $0) != "move-draft" })
    day.close()
  }

  // MARK: VoiceOver

  @Test func voiceover_reads_the_row_as_before_with_the_days_as_actions() async throws {
    let h = try await World.skippedHarness()
    let day = try await shown(h)
    let dentist = try guestCell(day, "i2")
    #expect(dentist.accessibilityLabel == "Suggestion, Call the dentist, skipped Tue 11/24, Wed 11/25")
    #expect(
      dentist.accessibilityCustomActions?.map(\.name) == [
        "Apply", "Skip", "Move to Sat, Nov 28", "Move to Mon, Nov 30", "Move to another day",
      ])
    #expect(handedGuest(day, "i2")?.detail == "skipped Tue, Wed")
    day.close()
  }
}
