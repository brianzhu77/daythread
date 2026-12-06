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
private let saturday = LocalDate("2026-11-28")!
/// A past day with no page.
private let friday = LocalDate("2026-11-20")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)
private let todayId = "day:2026-11-26"

private func heading(_ id: String, _ words: String) -> String { EventFixtures.heading(id, words) }
private func event(_ id: String, _ words: String, _ chip: String) -> String { EventFixtures.event(id, words, chip) }

private func filler(_ prefix: String) -> [String] { (1...40).map { line("\(prefix)\($0)", "Line \($0)") } }

/// Today's page: `TODO` with `r1`, `Events` with `Standup with Lu` (09:00), `Notes` with `Pick up the kids` (16:00),
/// then 40 lines.
private func todayLines(events: String = "Events", notes: [String] = []) -> [String] {
  [
    heading("h0", "TODO"), row("r1", "k1", "Water the plants"), heading("h-ev", events),
    event("ev-here", "Standup with Lu ", chip("e-standup", on: today, at: "09:00")), heading("h-notes", "Notes"),
    event("n1", "Pick up the kids ", chip("e-notes", on: today, at: "16:00")),
  ] + notes + filler("f")
}

/// Yesterday's page: `Notes`, `Lunch with Kathy` (all day, today's), `more` beside it, then 40 lines.
private func yesterdayLines(more: [String] = []) -> [String] {
  [heading("y-h", "Notes"), event("y1", "Lunch with Kathy ", chip("e-lunch", on: today))] + more + filler("y")
}

private let trip = EventFixtures.document(
  "trip", "Trip notes", [event("t1", "Flight to Lisbon ", chip("e-flight", on: today, at: "17:30"))])

private func pages(today todayPage: [String] = todayLines(), yesterday yesterdayPage: [String] = yesterdayLines())
  -> [JSONValue]
{
  [page(today, todayPage), page(yesterday, yesterdayPage), trip]
}

private let tasks = [
  task("k1", "Water the plants"), task("k2", "Call the dentist"), task("k3", "Buy stamps"),
  DraftFixtures.withCreatedOn(task("t1", "Book the flights"), "2026-11-12"),
  DraftFixtures.withCreatedOn(task("t2", "Call the dentist"), "2026-11-19"),
  DraftFixtures.withCreatedOn(task("t-fix", "Fix the bike"), "2026-11-19"),
  DraftFixtures.withCreatedOn(task("t-water", "Water the ferns"), "2026-11-12"),
]

private let everyItem = ["i1", "i2", "i3", "i4"]

/// Today's page as the list holds it now: his words, as the server would store them.
private func pageHolding(_ document: String) -> JSONValue {
  .object([
    "id": .string(todayId), "type": .string("daily"), "date": .string(today.value), "title": .string(""),
    "document": .string(document),
  ])
}

/// §14.7: the day's events as rows of its page, under its `Events` heading or labelled, on every day page.
@MainActor
@Suite(.serialized) struct EventRowsScreenTests {
  private let clock: Clock = {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }()

  private func harness(_ pages: [JSONValue] = pages(), asksForDayDrafts: Bool = false) async throws -> Harness {
    try await Harness(
      copy: try copy(pages: pages, tasks: tasks), clock: clock, sleep: neverEnding, asksForDayDrafts: asksForDayDrafts,
      draftSleep: neverEnding)
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  private func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  /// Loads `pages` as the server's copy at `revision` and waits for the screen to draw it.
  private func load(_ h: Harness, _ day: RowScreen, revision: Int, pages: [JSONValue]) async throws {
    await h.server.add([.workspace(.full(try copy(revision: revision, pages: pages, tasks: tasks), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == revision }
    try await settled(day)
  }

  /// His words on today's page stored and answered by the server as revision 2: the next state.
  private func saveAnswered(_ h: Harness, _ day: RowScreen) async throws {
    let document = try #require(day.editor.document)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [pageHolding(document)]))])
    h.model.saveNow()
    try await soon { h.model.state.workspace?.revision == 2 && h.model.state.drafts.isEmpty }
    try await settled(day)
  }

  /// The list's items, a line as its id and a guest as `+<id>`.
  private func items(_ day: RowScreen) -> [String] {
    day.editor.orderedItems.map { item in
      switch item {
      case .line(let id): id
      case .guest(let id): "+" + id
      }
    }
  }

  /// The guests the list draws, in order.
  private func guests(_ day: RowScreen) -> [String] {
    day.editor.orderedItems.compactMap { item in
      if case .guest(let id) = item { id } else { nil }
    }
  }

  private func eventGuests(_ day: RowScreen) -> [String] {
    guests(day).filter { $0.hasPrefix("event:") || $0 == DayGuests.eventsLabelID }
  }

  /// The items right after `id`, as many as `count`.
  private func after(_ id: String, _ count: Int, in day: RowScreen) throws -> [String] {
    let all = items(day)
    let at = try #require(all.firstIndex(of: id), "\(id) is not listed")
    return Array(all[(at + 1)...].prefix(count))
  }

  /// `Line 5` of today's page on screen, under the rows and the `Notes` heading.
  private func lineFive(_ day: RowScreen) async throws -> UITextView {
    #expect(day.editor.scroll(toRow: "f5", animated: false))
    try await settled(day)
    return try day.line("Line 5")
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

  // MARK: Where they are drawn

  @Test func the_rows_follow_the_events_heading() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(try after("h-ev", 4, in: day) == ["+event:e-lunch", "+event:e-notes", "+event:e-flight", "ev-here"])
    #expect(!guests(day).contains(DayGuests.eventsLabelID), "under its heading the rows are not labelled")

    let rows = try ["e-lunch", "e-notes", "e-flight"].map { try guestCell(day, DayGuests.eventRowID($0)) }
    #expect(rows.map(\.wordsLabel.text) == ["Lunch with Kathy", "Pick up the kids", "Flight to Lisbon"])
    #expect(rows.map(\.timeLabel.text) == ["All day", "4:00 PM", "5:30 PM"])
    #expect(
      rows.map(\.accessibilityLabel) == [
        "All day, Lunch with Kathy, Wed, Nov 25 · Notes", "4:00 PM, Pick up the kids, in Notes",
        "5:30 PM, Flight to Lisbon, Trip notes",
      ])
    #expect(rows.map { $0.accessibilityTraits.contains(.button) } == [true, true, false], "a tap on day pages only")
    day.close()
  }

  @Test func with_no_events_heading_the_rows_are_labelled_after_the_carried_rows() async throws {
    let lines =
      [
        heading("h0", "TODO"), row("r1", "k1", "Water the plants"), row("r2", "k2", "Call the dentist"),
        row("brought:x1", "k3", "Buy stamps"), heading("h-notes", "Notes"),
      ] + filler("f")
    let h = try await harness(pages(today: lines))
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(
      try after("brought:x1", 4, in: day) == ["+events-label", "+event:e-lunch", "+event:e-flight", "h-notes"])
    day.close()
  }

  @Test func with_no_events_heading_and_no_carried_or_brought_rows_they_lead_the_page() async throws {
    let h = try await harness(pages(today: filler("f")))
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(Array(items(day).prefix(4)) == ["+events-label", "+event:e-lunch", "+event:e-flight", "f1"])
    day.close()
  }

  @Test func on_a_past_and_a_later_days_page() async throws {
    let h = try await harness(
      pages(
        today: todayLines(notes: [event("n2", "Call the plumber ", chip("e-yesterday", on: yesterday, at: "10:00"))]),
        yesterday: yesterdayLines(more: [event("y2", "Pick up the parcel ", chip("e-saturday", on: saturday))]))
        + [page(saturday, [line("s1", "Plans")])])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(!guests(day).contains("event:e-yesterday"), "another day's event is not today's row")
    #expect(!guests(day).contains("event:e-saturday"))

    day.screen.open(yesterday)
    try await settled(day)
    #expect(eventGuests(day) == ["events-label", "event:e-yesterday"])
    let plumber = try guestCell(day, "event:e-yesterday")
    #expect(plumber.accessibilityLabel == "10:00 AM, Call the plumber, Thu, Nov 26 · Notes")
    #expect(plumber.accessibilityTraits.contains(.button))

    day.screen.open(saturday)
    try await settled(day)
    #expect(eventGuests(day) == ["events-label", "event:e-saturday"])
    let parcel = try guestCell(day, "event:e-saturday")
    #expect(parcel.accessibilityLabel == "All day, Pick up the parcel, Wed, Nov 25 · Notes")
    day.close()
  }

  @Test func none_on_a_day_without_a_page_on_a_page_in_trash_or_on_todays_page_being_made() async throws {
    // An earlier day's: a later day whose page is in Trash has not happened, and draws its events rows (§16.8,
    // `LaterDayTests`).
    let monday = LocalDate("2026-11-23")!
    let chips = [
      event("y2", "Dinner ", chip("e-friday", on: friday)), event("y3", "Party ", chip("e-monday", on: monday)),
    ]
    // Today has no page: the engine is making it, and the list shows a stand-in.
    let h = try await harness(
      [page(yesterday, yesterdayLines(more: chips)), EventFixtures.trashed(page(monday, [line("m1", "Plans")])), trip])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(eventGuests(day).isEmpty, "none on today's page being made: \(guests(day))")

    day.screen.open(friday)
    try await settled(day)
    #expect(eventGuests(day).isEmpty, "none on a day without a page")

    day.screen.open(monday)
    try await settled(day)
    #expect(
      day.screen.content == h.model.workspace?.page("day:2026-11-23").map(DayContent.inTrash),
      "Monday shows its page in Trash")
    #expect(eventGuests(day).isEmpty, "none on a page in Trash")
    day.close()
  }

  // MARK: Beside the draft

  @Test func the_rows_are_drawn_while_suggestions_are_held() async throws {
    let draftPages = [page(today, DraftFixtures.todayLines()), page(yesterday, yesterdayLines())]
    let h = try await harness(draftPages, asksForDayDrafts: true)
    await h.server.addDrafts([.success(DayDraftReply(setDraft: nil, owner: "one", modelOn: true, remakeFailed: false))])
    await h.server.add([.workspace(.unchanged(revision: 1, owner: "one"))])
    let day = try RowScreen(h.model)
    try await soon { h.model.draftAsk(of: todayId) == .done }
    try await settled(day)
    #expect(eventGuests(day) == ["events-label", "event:e-lunch"])

    // A key, then the draft a second later: held.
    let walk = try day.line("Walk")
    #expect(walk.becomeFirstResponder())
    walk.selectedRange = NSRange(location: (walk.text as NSString).length, length: 0)
    walk.perform(NSSelectorFromString("caretToRowBelow"))
    clock.date = thursdayNoon.addingTimeInterval(1)
    try await load(h, day, revision: 2, pages: draftPages + [DraftFixtures.draft()])
    #expect(day.screen.suggestionsHeld)
    #expect(day.screen.drawnSuggestions.isEmpty)
    #expect(guests(day) == ["events-label", "event:e-lunch"], "the events, and no suggestion: \(guests(day))")
    day.close()
  }

  @Test func suggestions_then_the_fold_then_the_events_on_one_line() async throws {
    // `r1` ends the planning part: the suggestions follow it, `N more open` after them, and the rows' label anchors
    // there too (after the carried rows).
    let lines = [heading("h0", "TODO"), row("r1", "k1", "Water the plants"), heading("h3", "Notes")] + filler("f")
    let afterR1 = [
      #"{"id":"i1","anchor":"r1","place":"after","taskId":"t1","source":"model","state":"open"}"#,
      #"{"id":"i2","anchor":"r1","place":"after","taskId":"t2","source":"model","state":"open"}"#,
      #"{"id":"i3","anchor":"r1","place":"after","block":\#(row("b-i3", "", "Renew the passport")),"source":"model","state":"open"}"#,
      #"{"id":"i4","anchor":"r1","place":"after","block":\#(DraftFixtures.bullet("b-i4", "Pack the charger")),"source":"model","state":"open"}"#,
    ]
    let h = try await harness(
      [page(today, lines), page(yesterday, yesterdayLines()), trip, DraftFixtures.draft(items: afterR1)])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(
      Array(items(day).prefix(11)) == [
        "h0", "r1", "+i1", "+i2", "+i3", "+i4", "+more-open", "+events-label", "+event:e-lunch", "+event:e-flight",
        "h3",
      ], "\(items(day).prefix(11))")
    #expect(day.screen.drawnSuggestions == everyItem)
    day.close()
  }

  @Test func the_line_does_not_count_the_rows() async throws {
    let h = try await harness(
      [page(today, DraftFixtures.todayLines()), page(yesterday, yesterdayLines()), trip, DraftFixtures.draft()])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(eventGuests(day).count == 3)
    #expect(day.screen.drawnSuggestions == everyItem)
    #expect(day.factsModel.line == .segments(count: DraftLine.count(4), failed: false, offline: false))
    day.close()
  }

  // MARK: As he types, and as states come

  @Test func a_line_nested_in_the_events_section_is_its_own_and_the_rows_follow_the_heading() async throws {
    // `fixtures/core/events/rows.json`, "a chip in this page's own section is left out": `own3`, nested under `own2`
    // in the `Events` section, is the section's own; the rows (`e4` from yesterday, `e3` under `Notes`) follow `h1`.
    let trip =
      #"{"id":"own2","type":"bulletListItem","props":{},"content":[{"type":"text","text":"Trip","styles":{}}],"children":[\#(event("own3", "Flight ", chip("e2", on: today, at: "07:45")))]}"#
    let lines = [
      heading("h1", "Events"), event("own1", "Walk ", chip("e1", on: today, at: "08:00")), trip,
      heading("n1", "Notes"), event("t1", "Dentist ", chip("e3", on: today, at: "15:00")),
    ]
    let standup = [event("y1", "Standup with Lu ", chip("e4", on: today, at: "10:30"))]
    let h = try await harness([page(today, lines), page(yesterday, standup)])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(items(day) == ["h1", "+event:e4", "+event:e3", "own1", "own2", "own3", "n1", "t1"], "\(items(day))")
    day.close()
  }

  @Test func a_hidden_fill_slot_after_the_rows_anchor_draws_the_rows_before_it() async throws {
    // The rows' anchor is never the template's empty slot: its to-do (`editor-task:…`) is none of the workspace's, so
    // the rows go after `TODO`, and the suggestion filling the slot is drawn in its place after them, with the others
    // and `N more open` there.
    let h = try await harness(
      [page(today, DraftFixtures.todayLines()), page(yesterday, yesterdayLines()), DraftFixtures.draft()])
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(day.editor.hiddenLines == [DraftFixtures.slotId], "the fill is drawn in the slot's place")
    #expect(
      Array(items(day).prefix(9)) == [
        "h0", "+events-label", "+event:e-lunch", "+i1", "+i2", "+i3", "+i4", "+more-open", "h3",
      ], "\(items(day).prefix(9))")
    day.close()
  }

  @Test func the_rows_follow_the_anchor_only_when_a_state_is_drawn() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let before = items(day)
    let reads = day.screen.eventRowsReads

    try day.type("x", atEndOf: "Events")
    day.drawn()
    #expect(items(day) == before, "the rows stay where they were")
    #expect(day.screen.eventRowsReads == reads)

    try await saveAnswered(h, day)
    // `Eventsx` is no `Events` heading: the rows are labelled, after the carried rows, and `Standup with Lu` is one.
    #expect(
      try after("r1", 6, in: day) == [
        "+events-label", "+event:e-lunch", "+event:e-standup", "+event:e-notes", "+event:e-flight", "h-ev",
      ])
    day.close()
  }

  @Test func removing_the_heading_draws_the_rows_nowhere_until_the_next_state() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(eventGuests(day).count == 3)

    // Backspace at the start of the heading makes it a paragraph, and again joins it into the row above.
    for _ in 0..<2 {
      let heading = try day.line("Events")
      #expect(heading.becomeFirstResponder())
      heading.selectedRange = NSRange(location: 0, length: 0)
      heading.deleteBackward()
      day.drawn()
    }
    #expect(!items(day).contains("h-ev"), "the heading is gone from the page")
    #expect(eventGuests(day).isEmpty, "the rows are drawn nowhere: \(guests(day))")

    try await saveAnswered(h, day)
    #expect(try after("r1", 1, in: day) == ["+events-label"])
    #expect(eventGuests(day).count == 5, "labelled, with `Standup with Lu` among them: \(eventGuests(day))")
    day.close()
  }

  @Test func a_new_chip_with_the_same_words_places_again() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    #expect(!guests(day).contains("event:e-new"))

    let more = [event("y2", "Call Mum ", chip("e-new", on: today, at: "08:00"))]
    try await load(h, day, revision: 2, pages: pages(yesterday: yesterdayLines(more: more)))
    #expect(try after("h-ev", 5, in: day) == [
      "+event:e-lunch", "+event:e-new", "+event:e-notes", "+event:e-flight", "ev-here",
    ])
    day.close()

    // On yesterday's page no draft view is read, so the placing's key alone says the workspace is new.
    let other = try await harness()
    let yesterdays = try RowScreen(other.model, on: yesterday)
    try await settled(yesterdays)
    #expect(eventGuests(yesterdays).isEmpty, "yesterday has no event")
    let dated = [event("n2", "Call the plumber ", chip("e-yesterday", on: yesterday, at: "10:00"))]
    try await load(other, yesterdays, revision: 2, pages: pages(today: todayLines(notes: dated)))
    #expect(try after("y-h", 3, in: yesterdays) == ["+events-label", "+event:e-yesterday", "y1"])
    yesterdays.close()
  }

  @Test func rows_arriving_above_the_typed_line_keep_it_where_it_is() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let typed = try await lineFive(day)
    #expect(typed.becomeFirstResponder())
    typed.selectedRange = NSRange(location: (typed.text as NSString).length, length: 0)
    typed.insertText("!")
    day.drawn()
    let before = typed.convert(typed.bounds, to: nil)

    let one = [event("y2", "Call Mum ", chip("e-new", on: today, at: "08:00"))]
    try await load(h, day, revision: 2, pages: pages(yesterday: yesterdayLines(more: one)))
    #expect(guests(day).contains("event:e-new"), "a new row above the line he types in")
    #expect(typed.isFirstResponder, "the keyboard stays up")
    let moved = typed.convert(typed.bounds, to: nil)
    #expect(abs(moved.minY - before.minY) <= 1, "the line was at \(before.minY), now \(moved.minY)")

    // Composing: the marked text stays as it is.
    typed.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0))
    let two = one + [event("y3", "Water the ferns ", chip("e-newer", on: today, at: "08:30"))]
    try await load(h, day, revision: 3, pages: pages(yesterday: yesterdayLines(more: two)))
    #expect(typed.markedTextRange != nil, "the composition is intact")
    #expect(typed.isFirstResponder)
    let composing = typed.convert(typed.bounds, to: nil)
    #expect(abs(composing.minY - before.minY) <= 1, "the line was at \(before.minY), now \(composing.minY)")
    typed.unmarkText()
    try await soon { guests(day).contains("event:e-newer") }
    day.close()
  }

  @Test func one_state_parses_the_page_once() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let placings = day.screen.placings
    let reads = day.screen.eventRowsReads

    let more = [event("y2", "Call Mum ", chip("e-new", on: today, at: "08:00"))]
    try await load(h, day, revision: 2, pages: pages(yesterday: yesterdayLines(more: more)))
    #expect(day.screen.placings == placings + 1)
    #expect(day.screen.eventRowsReads == reads + 1)
    day.close()
  }

  @Test func a_keystroke_composes_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let line = try await lineFive(day)
    let published = h.model.state.published
    let reads = day.screen.eventRowsReads
    let draftReads = day.screen.draftReads
    let snapshots = day.editor.appliedSnapshots
    #expect(line.becomeFirstResponder())
    line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
    for _ in 0..<20 { line.insertText("x") }
    // Drawn before counting: a placing put off to the next draw would show here.
    day.drawn()
    #expect(h.model.state.published == published, "no state has arrived")
    #expect(day.screen.eventRowsReads == reads)
    #expect(day.screen.draftReads == draftReads)
    #expect(day.editor.appliedSnapshots == snapshots)
    day.close()
  }

  // MARK: VoiceOver

  @Test func voiceover_reads_each_row() async throws {
    let h = try await harness(pages(today: filler("f")))
    let day = try RowScreen(h.model)
    try await settled(day)
    let lunch = try guestCell(day, "event:e-lunch")
    #expect(lunch.accessibilityLabel == "All day, Lunch with Kathy, Wed, Nov 25 · Notes")
    #expect(lunch.accessibilityTraits.contains(.button))
    let flight = try guestCell(day, "event:e-flight")
    #expect(flight.accessibilityLabel == "5:30 PM, Flight to Lisbon, Trip notes")
    #expect(!flight.accessibilityTraits.contains(.button))
    let label = try guestCell(day, DayGuests.eventsLabelID)
    #expect(label.accessibilityLabel == "Events")
    #expect(label.accessibilityTraits.contains(.header))
    day.close()
  }
}
