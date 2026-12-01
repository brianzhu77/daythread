import Foundation
import Testing

@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

private let slotId = DraftFixtures.slotId
/// The app's today the guests are placed for: the suggestions' menus are made for it.
private let today = DraftFixtures.today
private let everyItem = ["i1", "i2", "i3", "i4"]
/// `Water the plants` with a line nested under it, after the slot: `i5` is anchored after its whole block.
private let plantsWithChild =
  #"{"id":"w1","type":"bulletListItem","props":{},"content":[{"type":"text","text":"Water the plants","styles":{}}],"children":[\#(line("w1c", "Mist the fern"))]}"#
private let afterPlants =
  #"{"id":"i5","anchor":"w1","place":"after","block":\#(DraftFixtures.bullet("b-i5", "Buy stamps")),"source":"model","state":"open"}"#
private let tasks = [
  DraftFixtures.withCreatedOn(task("t1", "Book the flights"), "2026-11-12"),
  DraftFixtures.withCreatedOn(task("t2", "Call the dentist"), "2026-11-19"),
  DraftFixtures.withCreatedOn(task("t-fix", "Fix the bike"), "2026-11-19"),
  DraftFixtures.withCreatedOn(task("t-water", "Water the ferns"), "2026-11-12"),
]

/// Today's page (`lines`) and its draft, as `DraftView.of` reads them; and the page's words.
private func drafted(
  _ lines: [String] = DraftFixtures.todayLines(), draft: JSONValue = DraftFixtures.draft()
) throws -> (view: DraftView, document: String) {
  let workspace = try copy(pages: [page(DraftFixtures.today, lines), draft], tasks: tasks)
  let page = try #require(workspace.dayPage(DraftFixtures.today))
  let view = try #require(DraftView.of(page: page, in: workspace, index: TodoIndex(workspace)))
  return (view, page.document)
}

/// Today's draft page, and yesterday's page holding `Lunch with Kathy`, all day today, as a workspace; its events'
/// source for today's page; the draft's view and today's words.
private func withEvents(revision: Int = 1) throws -> (
  view: DraftView, document: String, events: DayGuests.EventSource
) {
  let yesterday = page(
    DraftFixtures.yesterday,
    [EventFixtures.event("y1", "Lunch with Kathy ", chip("e-lunch", on: DraftFixtures.today))])
  let workspace = try copy(
    revision: revision, pages: [page(DraftFixtures.today, DraftFixtures.todayLines()), yesterday, DraftFixtures.draft()],
    tasks: tasks)
  let index = TodoIndex(workspace)
  let todayPage = try #require(workspace.dayPage(DraftFixtures.today))
  let view = try #require(DraftView.of(page: todayPage, in: workspace, index: index))
  let events = DayGuests.EventSource(workspace: workspace, index: index, pageId: todayPage.id, day: DraftFixtures.today)
  return (view, todayPage.document, events)
}

private func ids(_ handed: DayGuests.Handed) -> [String] { handed.guests.map(\.id) }

private func fold(_ handed: DayGuests.Handed) -> GuestRow? {
  handed.guests.first { $0.id == DayGuests.moreOpenID }
}

/// §13.5: the page's guest rows (today's suggestions, then `N more open`), composed from what the screen reads.
@Suite struct DayGuestsTests {
  /// The draft placed on its page and handed whole.
  private func everything(_ guests: inout DayGuests) throws -> (handed: DayGuests.Handed, view: DraftView) {
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    return (guests.compose(placed, view: view, preparing: false, answer: .everything).handed, view)
  }

  @Test func a_suggestion_follows_its_anchors_last_row_and_a_fill_takes_its_slots_place() throws {
    let lines = DraftFixtures.todayLines(inserted: [plantsWithChild])
    let (view, document) = try drafted(lines, draft: DraftFixtures.draft(items: DraftFixtures.draftItems() + [afterPlants]))
    var guests = DayGuests()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    let places = Dictionary(uniqueKeysWithValues: placed.suggestions.map { ($0.id, $0.place) })
    #expect(places["i1"] == .replacing(lineID: slotId))
    #expect(places["i2"] == .after(lineID: slotId))
    #expect(places["i5"] == .after(lineID: "w1c"), "after the last row of its anchor's whole block")

    // His typing took `Water the plants` away: `i5` is not placed until the next state.
    let typed = "[\(DraftFixtures.todayLines().joined(separator: ","))]"
    var later = DayGuests()
    let placedLater = later.place(on: typed, view: view, events: nil, today: today)
    #expect(placedLater.suggestions.map(\.id) == everyItem)
  }

  @Test func n_more_open_goes_after_the_planning_part_and_at_the_start_with_neither() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    #expect(placed.moreOpenAt == .after(lineID: slotId))

    let plain = [line("a", "Walk")] + (1...30).map { line("f\($0)", "Line \($0)") }
    let (plainView, plainDocument) = try drafted(plain, draft: DraftFixtures.draft(items: []))
    var plainGuests = DayGuests()
    let placedPlain = plainGuests.place(on: plainDocument, view: plainView, events: nil, today: today)
    #expect(placedPlain.moreOpenAt == .after(lineID: nil))
  }

  @Test func the_same_words_are_placed_once() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let first = guests.place(on: document, view: view, events: nil, today: today)
    let second = guests.place(on: document, view: view, events: nil, today: today)
    #expect(second == first)
    #expect(guests.placings == 1)
    guests.viewChanged()
    _ = guests.place(on: document, view: view, events: nil, today: today)
    #expect(guests.placings == 2)

    // The events' source is of the key: the same source places nothing again, another workspace places again.
    let drawn = try withEvents()
    _ = guests.place(on: drawn.document, view: drawn.view, events: drawn.events, today: today)
    _ = guests.place(on: drawn.document, view: drawn.view, events: drawn.events, today: today)
    #expect(guests.placings == 3)
    let later = try withEvents(revision: 2)
    _ = guests.place(on: later.document, view: later.view, events: later.events, today: today)
    #expect(guests.placings == 4, "the same words and view, another workspace")
  }

  /// Today's page alone, with no event on any page: its events' source, and today's words.
  private func sourceWithNoEvent(draft: Bool = false) throws -> (document: String, events: DayGuests.EventSource) {
    let pages = [page(DraftFixtures.today, DraftFixtures.todayLines())] + (draft ? [DraftFixtures.draft()] : [])
    let workspace = try copy(pages: pages, tasks: tasks)
    let todayPage = try #require(workspace.dayPage(DraftFixtures.today))
    let events = DayGuests.EventSource(
      workspace: workspace, index: TodoIndex(workspace), pageId: todayPage.id, day: DraftFixtures.today)
    return (todayPage.document, events)
  }

  @Test func a_day_with_no_event_and_no_draft_parses_nothing() throws {
    var guests = DayGuests()
    let (document, events) = try sourceWithNoEvent()
    let placed = guests.place(on: document, view: nil, events: events, today: today)
    #expect(placed == .nothing)
    #expect(guests.placings == 0, "the page is not parsed for rows there are none of")
    #expect(guests.eventRowsReads == 0)
  }

  @Test func a_day_with_an_event_on_another_page_and_no_draft_places_its_row() throws {
    var guests = DayGuests()
    let (_, document, events) = try withEvents()
    let placed = guests.place(on: document, view: nil, events: events, today: today)
    #expect(guests.placings == 1)
    #expect(guests.eventRowsReads == 1)
    #expect(placed.events.map(\.id).contains(DayGuests.eventRowID("e-lunch")), "\(placed.events.map(\.id))")
    #expect(placed.suggestions.isEmpty)
  }

  @Test func a_draft_on_a_day_with_no_event_places_the_suggestions_and_reads_no_rows() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let (_, events) = try sourceWithNoEvent(draft: true)
    let placed = guests.place(on: document, view: view, events: events, today: today)
    #expect(placed.suggestions.map(\.id) == everyItem)
    #expect(placed.events.isEmpty)
    #expect(guests.placings == 1)
    #expect(guests.eventRowsReads == 0, "no event on the day: the rows are not read")
  }

  @Test func everything_hands_the_suggestions_then_the_fold() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    let composed = guests.compose(placed, view: view, preparing: false, answer: .everything)
    #expect(view.suggestions.map(\.id) == everyItem)
    #expect(ids(composed.handed) == everyItem + [DayGuests.moreOpenID])
    #expect(composed.handed.suggestionIDs == everyItem)
    // Not named `fold`: CI's compiler reads the helper's name inside `#require` as this very constant.
    let foldRow = try #require(fold(composed.handed))
    #expect(foldRow.words == "2 more open")
    #expect(foldRow.tap?.disclosure == .folded)
    #expect(composed.withheld == .none)
  }

  @Test func held_hands_nothing_and_withholds_the_suggestions() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    let composed = guests.compose(placed, view: view, preparing: false, answer: .held(keepingMoreOpen: false))
    #expect(composed.handed == .none)
    #expect(composed.withheld.suggestionIDs == everyItem)
  }

  @Test func held_keeping_the_fold_hands_the_fold_alone() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    let composed = guests.compose(placed, view: view, preparing: false, answer: .held(keepingMoreOpen: true))
    #expect(ids(composed.handed) == [DayGuests.moreOpenID])
    #expect(composed.handed.suggestionIDs.isEmpty)
    #expect(composed.withheld.suggestionIDs == everyItem)
  }

  @Test func the_fold_is_not_drawn_while_preparing() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let placed = guests.place(on: document, view: view, events: nil, today: today)
    let composed = guests.compose(placed, view: view, preparing: true, answer: .everything)
    #expect(ids(composed.handed) == everyItem)
  }

  @Test func the_fold_is_forgotten_when_its_list_empties() throws {
    var guests = DayGuests()
    let handed = try everything(&guests).handed
    _ = guests.toggleFold(in: handed)
    #expect(guests.moreOpenIsOpen)
    let (emptied, document) = try drafted(draft: DraftFixtures.draft(moreOpen: []))
    guests.viewChanged()
    let placed = guests.place(on: document, view: emptied, events: nil, today: today)
    _ = guests.compose(placed, view: emptied, preparing: false, answer: .everything)
    #expect(!guests.moreOpenIsOpen)
  }

  @Test func open_the_fold_hands_a_row_per_to_do() throws {
    var guests = DayGuests()
    let handed = try everything(&guests).handed
    let opened = guests.toggleFold(in: handed)
    let open = try #require(opened)
    #expect(ids(open) == everyItem + [DayGuests.moreOpenID, "more-open:t-fix", "more-open:t-water"])
    #expect(open.suggestionIDs == everyItem)
    #expect(fold(open)?.tap?.disclosure == .open)
    let fix = try #require(open.guests.first { $0.id == DayGuests.moreOpenRowID("t-fix") })
    #expect(fix.kind == .todo)
    #expect(fix.words == "Fix the bike")
    #expect(fix.detail == "Thu 11/19")
    #expect(
      fix.actions == [
        GuestRow.Action(id: "add", symbol: "plus", label: "Add Fix the bike to today", spokenName: "Add to today")
      ])

    let foldedAgain = guests.toggleFold(in: open)
    let folded = try #require(foldedAgain)
    #expect(ids(folded) == everyItem + [DayGuests.moreOpenID])
    #expect(fold(folded)?.tap?.disclosure == .folded)
  }

  @Test func a_reported_action_reads_as_what_it_means() throws {
    var guests = DayGuests()
    let handed = try everything(&guests).handed
    #expect(guests.meaning(of: "i2", "apply", in: handed) == .apply(itemId: "i2"))
    #expect(guests.meaning(of: "i2", "skip", in: handed) == .skip(itemId: "i2"))
    #expect(guests.meaning(of: "more-open", "toggle", in: handed) == .toggleFold)
    #expect(guests.meaning(of: "more-open:t-fix", "add", in: handed) == .add(taskId: "t-fix"))
    #expect(guests.meaning(of: "i9", "apply", in: handed) == .nothing, "not handed")
    #expect(guests.meaning(of: "more-open", "add", in: handed) == .nothing)
  }

  @Test func the_visit_ending_folds_it() throws {
    var guests = DayGuests()
    let handed = try everything(&guests).handed
    _ = guests.toggleFold(in: handed)
    #expect(guests.moreOpenIsOpen)
    guests.visitEnded()
    #expect(!guests.moreOpenIsOpen)
  }

  @Test func events_follow_the_drafts_rows_in_every_answer_and_are_never_withheld() throws {
    var guests = DayGuests()
    let (view, document, events) = try withEvents()
    let placed = guests.place(on: document, view: view, events: events, today: today)
    let theEvents = [DayGuests.eventsLabelID, DayGuests.eventRowID("e-lunch")]
    #expect(placed.events.map(\.id) == theEvents)

    let whole = guests.compose(placed, view: view, preparing: false, answer: .everything)
    #expect(ids(whole.handed) == everyItem + [DayGuests.moreOpenID] + theEvents)
    #expect(whole.handed.suggestionIDs == everyItem)
    #expect(whole.withheld == .none)

    let keepingTheFold = guests.compose(placed, view: view, preparing: false, answer: .held(keepingMoreOpen: true))
    #expect(ids(keepingTheFold.handed) == [DayGuests.moreOpenID] + theEvents)
    #expect(keepingTheFold.handed.suggestionIDs.isEmpty)
    #expect(ids(keepingTheFold.withheld) == everyItem, "the events are never withheld")

    let held = guests.compose(placed, view: view, preparing: false, answer: .held(keepingMoreOpen: false))
    #expect(ids(held.handed) == theEvents)
    #expect(held.handed.suggestionIDs.isEmpty)
    #expect(ids(held.withheld) == everyItem)

    // The fold opened: its rows go before the events, as the fold does.
    let opened = guests.toggleFold(in: whole.handed)
    let open = try #require(opened)
    #expect(
      ids(open) == everyItem + [DayGuests.moreOpenID, "more-open:t-fix", "more-open:t-water"] + theEvents)
    #expect(open.suggestionIDs == everyItem)
  }

  @Test func an_events_rows_report_reads_as_open_event() throws {
    var guests = DayGuests()
    let (view, document, events) = try withEvents()
    let placed = guests.place(on: document, view: view, events: events, today: today)
    let handed = guests.compose(placed, view: view, preparing: false, answer: .everything).handed
    #expect(guests.meaning(of: "event:e-lunch", "open", in: handed) == .openEvent(eventId: "e-lunch"))
    #expect(guests.meaning(of: "event:e-lunch", "toggle", in: handed) == .nothing)
    #expect(guests.meaning(of: DayGuests.eventsLabelID, "open", in: handed) == .nothing)
  }

  /// The skipped world's today (`DraftDecisionFixtures.skippedWorld`) handed whole: `i2` skipped on two earlier days,
  /// with its menu; `i4` a bullet, with none.
  private func skippedHanded(_ guests: inout DayGuests) throws -> DayGuests.Handed {
    let workspace = try copy(pages: DraftDecisionFixtures.skippedWorld(), tasks: DraftDecisionFixtures.tasks)
    let page = try #require(workspace.dayPage(today))
    let view = try #require(DraftView.of(page: page, in: workspace, index: TodoIndex(workspace)))
    let placed = guests.place(on: page.document, view: view, events: nil, today: today)
    return guests.compose(placed, view: view, preparing: false, answer: .everything).handed
  }

  @Test func a_menus_item_reads_as_a_move_or_a_pick() throws {
    var guests = DayGuests()
    let handed = try skippedHanded(&guests)
    #expect(handed.guests.first { $0.id == "i2" }?.menu != nil)
    #expect(handed.guests.first { $0.id == "i4" }?.menu == nil)
    #expect(
      guests.meaning(of: "i2", "day:2026-11-28@2026-11-26", in: handed)
        == .moveTo(itemId: "i2", date: LocalDate("2026-11-28")!, madeFor: today))
    #expect(guests.meaning(of: "i2", "pick@2026-11-26", in: handed) == .pickDay(itemId: "i2", madeFor: today))
    #expect(guests.meaning(of: "more-open", "day:2026-11-28@2026-11-26", in: handed) == .nothing)
    #expect(guests.meaning(of: "i2", "later", in: handed) == .nothing, "an unknown id is never a skip")
    #expect(guests.meaning(of: "i4", "day:2026-11-28@2026-11-26", in: handed) == .nothing, "i4 has no menu")
    #expect(guests.meaning(of: "i4", "pick@2026-11-26", in: handed) == .nothing, "i4 has no menu")
    #expect(guests.meaning(of: "i4", "apply", in: handed) == .apply(itemId: "i4"))
  }

  @Test func a_new_today_places_again() throws {
    var guests = DayGuests()
    let (view, document) = try drafted()
    let friday = LocalDate("2026-11-27")!
    _ = guests.place(on: document, view: view, events: nil, today: today)
    #expect(guests.placings == 1)
    _ = guests.place(on: document, view: view, events: nil, today: friday)
    #expect(guests.placings == 2, "the same words, view and events, another today")
    _ = guests.place(on: document, view: view, events: nil, today: friday)
    #expect(guests.placings == 2, "the same today")
  }
}
