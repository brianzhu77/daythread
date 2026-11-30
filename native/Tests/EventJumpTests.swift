import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
private let yesterday = LocalDate("2026-11-25")!
/// A day with no page.
private let tuesday = LocalDate("2026-11-24")!
private let friday = LocalDate("2026-11-27")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)

private func heading(_ id: String, _ words: String) -> String { EventFixtures.heading(id, words) }
private func event(_ id: String, _ words: String, _ chip: String) -> String { EventFixtures.event(id, words, chip) }

private func filler(_ prefix: String, _ range: ClosedRange<Int>) -> [String] {
  range.map { line("\(prefix)\($0)", "Line \($0)") }
}

/// Today's page: `TODO` with `r1` and eight lines, `Events` with `Standup with Lu` (09:00), `Notes` with `Pick up the
/// kids` (16:00), then 50 lines, `r-book` (`Book the table`, planned today) after the tenth. Every line jumped to is
/// below a third of the screen when the page is at its top, with 40 lines after it.
private let todayLines =
  [heading("h0", "TODO"), row("r1", "k1", "Water the plants")]
  + (1...8).map { line("p\($0)", "Plan \($0)") }
  + [
    heading("h-ev", "Events"), event("ev-here", "Standup with Lu ", chip("e-standup", on: today, at: "09:00")),
    heading("h-notes", "Notes"), event("n1", "Pick up the kids ", chip("e-notes", on: today, at: "16:00")),
  ] + filler("f", 1...10) + [row("r-book", "k2", "Book the table")] + filler("f", 11...50)

/// A reference row of `Book the table` holding a chip dated today at 19:00.
private let bookingRow =
  #"{"id":"y-book","type":"task","props":{"taskId":"k2","role":"reference","planDate":""},"content":[{"type":"text","text":"Book the table ","styles":{}},\#(chip("e-book", on: today, at: "19:00"))],"children":[]}"#

/// Yesterday's page: `TODO` with `y-book`, 20 lines, `Notes` with `Lunch with Kathy` (all day, today's), 40 lines.
private let yesterdayLines =
  [heading("y-todo", "TODO"), bookingRow] + filler("yp", 1...20)
  + [heading("y-h", "Notes"), event("y1", "Lunch with Kathy ", chip("e-lunch", on: today))] + filler("y", 1...40)

private let trip = EventFixtures.document(
  "trip", "Trip notes", [event("t1", "Flight to Lisbon ", chip("e-flight", on: today, at: "17:30"))])

private let pages = [page(today, todayLines), page(yesterday, yesterdayLines), trip]

private let tasks = (1...8).map { task("k\($0)", $0 == 2 ? "Book the table" : "To-do \($0)") }

/// The waits a notice asks for, in order; none of them ever ends.
private actor NoticeWaits {
  private(set) var asked: [Duration] = []
  func ask(_ duration: Duration) { asked.append(duration) }
}

/// §14.7: an events row's tap goes to its line, on this page or another day's, a third of the way down and tinted;
/// the events line goes to the first events row the same way.
@MainActor
@Suite(.serialized) struct EventJumpTests {
  private let clock: Clock = {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }()
  private let waits = NoticeWaits()

  private func harness(_ pages: [JSONValue] = pages, tasks: [JSONValue] = tasks) async throws -> Harness {
    try await Harness(copy: try copy(pages: pages, tasks: tasks), clock: clock, sleep: neverEnding)
  }

  private func screen(_ h: Harness) throws -> RowScreen {
    let waits = waits
    return try RowScreen(
      h.model,
      noticeSleep: { duration in
        await waits.ask(duration)
        try await neverEnding(duration)
      })
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  private func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  private func list(_ day: RowScreen) throws -> UICollectionView { try #require(day.screen.list) }

  /// Where a jump puts a row's top: a third of the way down the list's frame under its top inset and above its bottom
  /// safe area.
  private func third(_ day: RowScreen) throws -> CGFloat {
    let list = try list(day)
    let top = list.adjustedContentInset.top
    return top + (list.bounds.height - top - list.safeAreaInsets.bottom) / 3
  }

  /// The item's frame in the list's content, laid out now.
  private func frame(_ day: RowScreen, _ item: ListItem) throws -> CGRect {
    day.drawn()
    let list = try list(day)
    list.layoutIfNeeded()
    let index = try #require(day.editor.orderedItems.firstIndex(of: item), "\(item) is not listed")
    return try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
  }

  /// The item's top under the top of the list's frame.
  private func onScreen(_ day: RowScreen, _ item: ListItem) throws -> CGFloat {
    try frame(day, item).minY - (try list(day)).contentOffset.y
  }

  private func expectJumped(
    _ day: RowScreen, to item: ListItem, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let top = try onScreen(day, item)
    let third = try third(day)
    #expect(abs(top - third) <= 1, "\(item) at \(top), a third down is \(third)", sourceLocation: sourceLocation)
    let tint = try #require(day.editor.tintView, "nothing is tinted", sourceLocation: sourceLocation)
    let row = try frame(day, item)
    #expect(abs(tint.frame.minY - row.minY) <= 1 && abs(tint.frame.height - row.height) <= 1, sourceLocation: sourceLocation)
  }

  private func atItsTop(_ day: RowScreen) throws -> Bool {
    let list = try list(day)
    return abs(list.contentOffset.y + list.adjustedContentInset.top) <= 0.5
  }

  /// The cell the list draws guest `id` in, scrolled on screen.
  private func guestCell(_ day: RowScreen, _ id: String) throws -> GuestRowCell {
    day.drawn()
    let list = try list(day)
    let item = try #require(day.editor.orderedItems.firstIndex(of: .guest(id)), "no guest \(id)")
    let indexPath = IndexPath(item: item, section: 0)
    list.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
    list.layoutIfNeeded()
    return try #require(list.cellForItem(at: indexPath) as? GuestRowCell, "guest \(id) is not drawn as a guest")
  }

  private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

  private let notFound = Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil)

  // MARK: On this page

  @Test func a_row_on_this_page_scrolls_to_its_line_a_third_down_and_tints_it() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    let water = try day.line("Water the plants")
    // An input view of a known height stands for the keyboard, whatever the simulator's keyboard setting is.
    water.inputView = UIView(frame: CGRect(x: 0, y: 0, width: 402, height: 300))
    defer { water.inputView = nil }
    #expect(water.becomeFirstResponder())
    water.selectedRange = NSRange(location: (water.text as NSString).length, length: 0)
    water.setMarkedText("jin", selectedRange: NSRange(location: 3, length: 0))
    try await soon { (try? list(day).contentInset.bottom) ?? 0 > 0 }
    #expect(try list(day).contentInset.bottom > 0, "the keyboard is up before the tap")

    try guestCell(day, DayGuests.eventRowID("e-notes")).rowWasTapped()
    try await settled(day)
    #expect(try list(day).contentInset.bottom == 0, "the keyboard is down")
    #expect(words(of: day.editor.document).contains("Water the plantsjin"), "the composition committed")
    #expect(!day.lines.contains { $0.isFirstResponder }, "the keyboard is put away")
    try expectJumped(day, to: .line("n1"))
    #expect(await h.server.sent.compactMap { type(of: $0) }.allSatisfy { $0 == "save-editor" }, "nothing sent")
    day.close()
  }

  @Test func a_to_do_rows_chip_goes_to_its_row_on_the_day_it_is_planned() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    let booking = try guestCell(day, DayGuests.eventRowID("e-book"))
    #expect(booking.accessibilityLabel == "7:00 PM, Book the table, Wed, Nov 25 · TODO")

    booking.rowWasTapped()
    try await settled(day)
    #expect(day.screen.date == today)
    try expectJumped(day, to: .line("r-book"))
    day.close()
  }

  @Test func a_line_gone_on_this_page_says_couldnt_find_that_line() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    let before = try list(day).contentOffset

    day.screen.openEvent("e-gone")
    #expect(day.notice == notFound)
    try await eventually { await waits.asked.last == .seconds(4) }
    #expect(try list(day).contentOffset == before, "nothing scrolls")
    #expect(day.editor.tintView == nil)
    day.close()
  }

  @Test func a_row_whose_line_is_on_no_day_page_has_no_tap() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    #expect(!(try guestCell(day, DayGuests.eventRowID("e-flight"))).accessibilityTraits.contains(.button))

    day.screen.openEvent("e-flight")
    #expect(day.notice == notFound)
    day.close()
  }

  // MARK: On another day

  @Test func a_row_on_another_day_opens_that_day_and_jumps_after_its_draw() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    day.screen.notice.show(Notice(text: "Added", kind: .done, undoing: nil))
    #expect(day.notice?.text == "Added")

    try guestCell(day, DayGuests.eventRowID("e-lunch")).rowWasTapped()
    try await soon { day.screen.date == yesterday && day.screen.pendingJump == nil }
    day.drawn()
    #expect(day.notice == nil, "today's notice stays with today")
    try expectJumped(day, to: .line("y1"))

    day.screen.open(nil)
    try await settled(day)
    #expect(day.screen.date == today)
    #expect(try atItsTop(day), "the Today tab returns to today at its top")
    day.close()
  }

  @Test func the_strips_later_layout_does_not_move_the_jumped_line() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    let layouts = day.screen.headerLayouts

    try guestCell(day, DayGuests.eventRowID("e-lunch")).rowWasTapped()
    try await soon { day.screen.date == yesterday && day.screen.pendingJump == nil }
    // Yesterday's strip is not today's: its height reaches the list in a later layout of the header.
    try await soon { day.screen.headerLayouts > layouts }
    try expectJumped(day, to: .line("y1"))
    day.close()
  }

  @Test func a_line_gone_on_another_day_says_so_after_its_draw() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)

    day.screen.pendingJump = (yesterday, "no-such-line")
    day.screen.open(yesterday)
    try await soon { day.notice?.text == "Couldn't find that line" }
    #expect(day.notice == notFound)
    #expect(day.screen.date == yesterday)
    #expect(try atItsTop(day))
    #expect(day.editor.tintView == nil)
    day.close()
  }

  @Test func that_day_with_no_live_page_shows_its_empty_state_and_nothing_more() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)

    day.screen.pendingJump = (tuesday, "y1")
    day.screen.open(tuesday)
    try await soon { day.screen.date == tuesday && day.screen.pendingJump == nil }
    try await settled(day)
    #expect(day.screen.emptyState != nil, "its empty state")
    #expect(day.notice == nil)
    #expect(day.editor.tintView == nil)
    day.close()
  }

  @Test func leaving_the_day_first_forgets_the_jump() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)

    day.screen.openEvent("e-lunch")
    day.screen.open(friday)
    #expect(day.screen.pendingJump == nil)
    day.screen.open(yesterday)
    try await soon { day.screen.date == yesterday }
    try await settled(day)
    #expect(day.screen.pendingJump == nil)
    #expect(try atItsTop(day))
    #expect(day.editor.tintView == nil)
    day.close()
  }

  // MARK: While the screen waits

  @Test func a_tap_while_an_action_is_out_does_nothing() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    // A row action, sent and waited for: its answer is held at the server.
    await h.server.hold()
    try day.swipe("Water the plants", "Tomorrow")
    try await eventually { await h.server.waitingCalls > 0 }
    let before = try list(day).contentOffset

    day.screen.openEvent("e-notes")
    #expect(try list(day).contentOffset == before)
    #expect(day.editor.tintView == nil)
    #expect(day.screen.pendingJump == nil)
    #expect(day.notice == nil)

    await h.server.add([applied(try changes(from: 1, to: 2))])
    await h.server.release()
    try await soon { day.notice != nil }
    try await settled(day)
    #expect(day.editor.tintView == nil, "still nothing")
    #expect(day.screen.pendingJump == nil)
    day.close()
  }

  @Test func a_tap_while_a_merge_is_handed_over_is_answered_on_the_page_drawn_after_it() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    let plan = try day.type("!", atEndOf: "Plan 1")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()

    // Another device added a line while he composes: the merge waits for the composition to end.
    plan.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    let theirs = page(today, todayLines + [line("more", "More notes")])
    await h.server.add([
      .workspace(
        .full(try copy(revision: 2, pages: [theirs, page(yesterday, yesterdayLines), trip], tasks: tasks), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.drafts.first?.state == .behind }
    try await settled(day)
    // The composition ends: the merge is drawn, and its hand-over to the engine waits in the store.
    await h.store.holdPut()
    plan.unmarkText()
    try await soon { words(of: day.editor.document).contains("More notes") }
    await h.store.putHeld()
    try await settled(day)
    let before = try list(day).contentOffset

    day.screen.openEvent("e-notes")
    #expect(try list(day).contentOffset == before)
    #expect(day.editor.tintView == nil)
    #expect(day.screen.pendingJump?.day == today)

    await h.store.releasePut()
    try await soon { day.screen.pendingJump == nil }
    try await settled(day)
    try expectJumped(day, to: .line("n1"))
    day.close()
    await h.server.release()
  }

  /// He types in `Plan 1`, then composes while another device adds a line: the merge waits for the composition, and
  /// once it ends its hand-over to the engine waits in the store (`releasePut` lets it go). `pages` are the copy's.
  private func mergeHandedOver(_ h: Harness, _ day: RowScreen, pages: [JSONValue]) async throws {
    let plan = try day.type("!", atEndOf: "Plan 1")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()
    plan.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    await h.server.add([.workspace(.full(try copy(revision: 2, pages: pages, tasks: tasks), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.drafts.first?.state == .behind }
    try await settled(day)
    await h.store.holdPut()
    plan.unmarkText()
    try await soon { words(of: day.editor.document).contains("More notes") }
    await h.store.putHeld()
    try await settled(day)
  }

  private func theirs(_ also: [JSONValue] = []) -> [JSONValue] {
    [page(today, todayLines + [line("more", "More notes")]), page(yesterday, yesterdayLines), trip] + also
  }

  // MARK: A deferred jump lives until the first draw after the hand-over

  @Test func a_deferred_jump_is_dropped_when_another_day_is_drawn_first() async throws {
    let fridayPage = page(friday, [line("fr1", "Friday")] + filler("fr", 1...40))
    let h = try await harness(pages + [fridayPage])
    let day = try screen(h)
    try await settled(day)
    try await mergeHandedOver(h, day, pages: theirs([fridayPage]))
    day.screen.openEvent("e-notes")
    #expect(day.screen.pendingJump?.day == today)

    // Midnight while the hand-over waits: the screen follows today to Friday, not through `open`.
    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()
    try await soon { day.screen.date == friday }
    await h.store.releasePut()
    // Dropped at the first draw after the hand-over.
    try await soon { day.screen.pendingJump == nil }
    try await settled(day)
    #expect(day.editor.tintView == nil)
    #expect(try atItsTop(day))

    day.screen.open(today)
    try await soon { day.screen.date == today }
    try await settled(day)
    #expect(day.editor.tintView == nil, "coming back to Thursday does not jump")
    #expect(try atItsTop(day))
    #expect(day.notice == nil)
    day.close()
    await h.server.release()
  }

  @Test func a_deferred_jump_is_dropped_when_no_copy_is_shown() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    // Deferred: the next draw is the one with no copy shown.
    day.screen.pendingJump = (today, "n1")
    await h.server.add([.done])
    #expect(await h.model.signOut(discardingUnsent: true) == .signedOut)
    try await soon { h.model.workspace == nil }
    day.drawn()
    #expect(day.screen.pendingJump == nil, "dropped with the copy")

    await h.server.add([.session(one), .workspace(.full(try copy(revision: 1, pages: pages, tasks: tasks), owner: "one"))])
    #expect(await h.model.signIn(email: "one@example.com", password: "secret") == nil)
    try await soon { h.model.state.phase == .ready && h.model.workspace != nil }
    try await settled(day)
    #expect(day.editor.tintView == nil, "a copy again: nothing jumps")
    #expect(try atItsTop(day))
    #expect(day.notice == nil)
    day.close()
  }

  /// A jump waiting for its draw was made under one account; the engine moves to another account's copy (with a page
  /// of the same day) before the draw: the jump is dropped there, nothing scrolls and nothing is tinted.
  @Test func a_pending_jump_made_under_one_account_is_not_taken_under_another() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    day.screen.pendingJump = (today, "n1")

    await h.server.add([.workspace(.full(try copy(revision: 7, pages: pages, tasks: tasks), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await settled(day)
    #expect(day.screen.pendingJump == nil)
    #expect(day.editor.tintView == nil, "another account's page jumped")
    #expect(try atItsTop(day))
    #expect(day.notice == nil)
    day.close()
  }

  @Test func a_deferred_jump_is_dropped_when_the_screen_goes_away() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    day.screen.pendingJump = (today, "n1")
    day.screen.beginAppearanceTransition(false, animated: false)
    day.screen.endAppearanceTransition()
    #expect(day.screen.pendingJump == nil, "dropped as the screen goes")

    day.screen.beginAppearanceTransition(true, animated: false)
    day.screen.endAppearanceTransition()
    day.screen.setNeedsUpdateProperties()
    try await settled(day)
    #expect(day.editor.tintView == nil, "back on screen: nothing jumps")
    #expect(try atItsTop(day))
    day.close()
  }

  @Test func a_deferred_jump_is_dropped_when_he_takes_the_keyboard_meanwhile() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    try await mergeHandedOver(h, day, pages: theirs())
    day.screen.openEvent("e-notes")
    #expect(day.screen.pendingJump?.day == today)
    let before = try list(day).contentOffset

    // He goes on writing before the hand-over ends.
    let plan = try day.line("Plan 2")
    #expect(plan.becomeFirstResponder())
    await h.store.releasePut()
    try await soon { day.screen.pendingJump == nil }
    try await settled(day)
    #expect(day.editor.tintView == nil, "he started doing something else: no jump")
    #expect(abs(try list(day).contentOffset.y - before.y) <= 1, "the list stays where he is")
    #expect(plan.isFirstResponder)
    day.close()
    await h.server.release()
  }

  // MARK: The events line

  @Test func the_events_line_goes_to_the_first_events_row_a_third_down_and_tints_it() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    day.factsModel.eventsTapped()
    try await settled(day)
    try expectJumped(day, to: .guest(DayGuests.eventRowID("e-lunch")))
    day.close()

    // With no `Events` heading: the label, after the carried rows.
    let labelled =
      [heading("h0", "TODO")] + (1...8).map { row("r\($0)", "k\($0)", "To-do \($0)") } + [heading("h-notes", "Notes")]
      + filler("f", 1...40)
    let other = try await harness([page(today, labelled), page(yesterday, yesterdayLines), trip])
    let screen = try screen(other)
    try await settled(screen)
    screen.factsModel.eventsTapped()
    try await settled(screen)
    try expectJumped(screen, to: .guest(DayGuests.eventsLabelID))
    screen.close()
  }

  @Test func the_events_line_is_a_button_whenever_todays_page_is_drawn() async throws {
    let h = try await harness()
    let day = try screen(h)
    try await settled(day)
    #expect(day.factsModel.eventsGo, "with rows")
    day.screen.open(LocalDate("2026-11-20")!)
    try await settled(day)
    #expect(!day.factsModel.eventsGo, "above `No page for …`")
    day.close()

    // All today's events in its own section: no rows, the heading.
    let own = [heading("h-ev", "Events"), event("e1", "Standup with Lu ", chip("e-standup", on: today, at: "09:00"))]
    let headed = try await harness([page(today, own)])
    let headedDay = try screen(headed)
    try await settled(headedDay)
    #expect(headedDay.facts.eventsHeadingId == "h-ev")
    #expect(headedDay.factsModel.eventsGo, "with the heading")
    headedDay.close()

    let inTrash = try await harness([EventFixtures.trashed(page(today, own)), page(yesterday, yesterdayLines)])
    let trashedDay = try screen(inTrash)
    try await settled(trashedDay)
    #expect(!trashedDay.factsModel.eventsGo, "above today's page in Trash")
    trashedDay.close()
  }
}
