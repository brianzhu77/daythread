import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on.
private let today = LocalDate("2026-11-26")!
private let yesterday = LocalDate("2026-11-25")!
private let tomorrow = LocalDate("2026-11-27")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)
private let todayId = "day:2026-11-26"
private let tomorrowId = "day:2026-11-27"
/// The empty to-do the day's template leaves under `TODO`.
private let slotId = "day:2026-11-26:r0"
private let two = Session(token: "token-two", owner: "two", expiresAt: thursdayNoon.addingTimeInterval(86_400 * 30))

private func heading(_ id: String, _ words: String) -> String {
  #"{"id":"\#(id)","type":"heading","props":{"level":2},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
}

private func bullet(_ id: String, _ words: String) -> String {
  #"{"id":"\#(id)","type":"bulletListItem","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
}

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// Today's page: `TODO`, its empty slot, `Water the plants`, `Notes`, a line reading `Walk`, then filler, so the page
/// scrolls. `above`: lines another device put above the slot; `slot: false`, the slot gone.
private func todayLines(above: [String] = [], slot: Bool = true) -> [String] {
  [heading("h0", "TODO")] + above + (slot ? [row(slotId, "editor-task:\(slotId)", "")] : [])
    + [row("w1", "t5", "Water the plants"), heading("h3", "Notes"), line("a", "Walk")]
    + (1...30).map { line("f\($0)", "Line \($0)") }
}

private let todayPage = page(today, todayLines())

/// Yesterday's page: two lines, so an arrow key can leave the first.
private let yesterdayPage = page(yesterday, [line("y1", "Yesterday's line"), line("y2", "Another line")])

/// Friday's page, and its draft: one bullet after its line.
private let tomorrowPage = page(tomorrow, [line("fr1", "Friday")])
private let tomorrowDraft = draft(
  of: tomorrowId,
  items: [#"{"id":"j1","anchor":"fr1","place":"after","block":\#(bullet("b-j1", "Buy stamps")),"source":"model","state":"open"}"#])

/// Today's draft items, open unless `states` names them: `i1` carries `Book the flights` into the empty slot, `i2`
/// carries `Call the dentist` after it, `i3` is a new to-do `Renew the passport`, `i4` a bullet `Pack the charger`.
private func draftItems(_ states: [String: String] = [:]) -> [String] {
  func state(_ id: String) -> String { states[id] ?? "open" }
  return [
    #"{"id":"i1","anchor":"\#(slotId)","place":"fill","taskId":"t1","source":"model","state":"\#(state("i1"))"}"#,
    #"{"id":"i2","anchor":"\#(slotId)","place":"after","taskId":"t2","source":"model","state":"\#(state("i2"))"}"#,
    #"{"id":"i3","anchor":"\#(slotId)","place":"after","block":\#(row("b-i3", "", "Renew the passport")),"source":"model","state":"\#(state("i3"))"}"#,
    #"{"id":"i4","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i4", "Pack the charger")),"source":"model","state":"\#(state("i4"))"}"#,
  ]
}

/// Another device's draft: two other suggestions after the slot.
private let otherItems = [
  #"{"id":"i7","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i7", "Buy milk")),"source":"model","state":"open"}"#,
  #"{"id":"i8","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i8", "Post the letter")),"source":"model","state":"open"}"#,
]

/// The draft of `dayPageId` as the server stores it, `Fix the bike` listed as open but not placed.
private func draft(of dayPageId: String = todayId, items: [String]) -> JSONValue {
  .object([
    "id": .string("draft:\(dayPageId)"), "type": .string("draft"), "parentId": .string(dayPageId),
    "title": .string(""),
    "document": .string(
      #"{"status":"ready","recipe":\#(DayDraft.currentRecipe),"moreOpen":["t-fix"],"items":[\#(items.joined(separator: ","))]}"#
    ),
  ])
}

private func draftPage(_ states: [String: String] = [:]) -> JSONValue { draft(items: draftItems(states)) }

private let tasks = [
  task("t1", "Book the flights"), task("t2", "Call the dentist"), task("t5", "Water the plants"),
  task("t-fix", "Fix the bike"),
]

private let everyItem = ["i1", "i2", "i3", "i4"]

/// The `set-draft` an ask's answer hands back, as JSON text.
private let setDraftText =
  #"{"type":"set-draft","pageId":"day:2026-11-26","status":"ready","moreOpen":[],"allowedTaskIds":["t2"],"recipe":5,"items":[]}"#

/// §13.6: suggestions that become ready while he types wait for `Show`, or for 3 seconds without a key.
@MainActor
@Suite(.serialized) struct DraftHoldTests {
  /// The model's clock, at noon on Thursday; the tests move it.
  private let clock: Clock = {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }()
  /// The hold's waits, which the tests let run out.
  private let waits = Waits()

  /// `pages`: today first, with no draft. The first ask is answered with no draft, unless `asks` scripts it.
  private func harness(
    pages: [JSONValue] = [todayPage, yesterdayPage],
    asks: [Result<DayDraftReply, TransportError>] = [
      .success(DayDraftReply(setDraft: nil, owner: "one", modelOn: true, remakeFailed: false))
    ]
  ) async throws -> Harness {
    let h = try await Harness(
      copy: try copy(pages: pages, tasks: tasks), clock: clock, sleep: neverEnding, asksForDayDrafts: true,
      draftSleep: neverEnding)
    await h.server.addDrafts(asks)
    // The pass the ask's answer asks for finds the copy unchanged, so the line does not say `Offline`.
    await h.server.add([.workspace(.unchanged(revision: 1, owner: "one"))])
    return h
  }

  private func screen(_ h: Harness, on day: LocalDate? = nil) throws -> RowScreen {
    let waits = waits
    return try RowScreen(h.model, on: day, holdSleep: { try await waits.wait($0) })
  }

  /// Today's page shown, with no draft and the ask answered.
  private func todayShown(_ h: Harness) async throws -> RowScreen {
    let day = try screen(h)
    try await soon { h.model.draftAsk(of: todayId) == .done }
    try await settled(day)
    #expect(guests(day).isEmpty)
    #expect(day.factsModel.line == nil)
    return day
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

  /// The draft's state brought by a load, `seconds` after the start, with `also` beside it.
  private func draftArrives(
    _ h: Harness, _ day: RowScreen, at seconds: TimeInterval, also: [JSONValue] = []
  ) async throws {
    clock.date = thursdayNoon.addingTimeInterval(seconds)
    try await load(h, day, revision: 2, pages: [todayPage, yesterdayPage, draftPage()] + also)
  }

  /// A key he presses, `seconds` after the start: the down arrow, which leaves `line` for the line under it, so it is
  /// typing that changes no words (nothing to save). Returns the line the caret is in now.
  @discardableResult
  private func key(_ day: RowScreen, in line: UITextView, at seconds: TimeInterval) throws -> UITextView {
    clock.date = thursdayNoon.addingTimeInterval(seconds)
    if !line.isFirstResponder { #expect(line.becomeFirstResponder()) }
    line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
    line.perform(NSSelectorFromString("caretToRowBelow"))
    day.drawn()
    return try #require(day.lines.first { $0.isFirstResponder }, "the caret is in a line")
  }

  /// `Line 8` on screen, under where the suggestions are drawn.
  private func lineEight(_ day: RowScreen) async throws -> UITextView {
    #expect(day.editor.scroll(toRow: "f8", animated: false))
    try await settled(day)
    return try day.line("Line 8")
  }

  /// The suggestions the list draws, in order: its guests but `N more open`'s fold and rows.
  private func guests(_ day: RowScreen) -> [String] {
    allGuests(day).filter { !$0.hasPrefix("more-open") }
  }

  /// Every guest the list draws, in order: the suggestions and `N more open`.
  private func allGuests(_ day: RowScreen) -> [String] {
    day.editor.orderedItems.compactMap { item in
      if case .guest(let id) = item { id } else { nil }
    }
  }

  private func requested(_ count: Int) async throws -> [Duration] {
    try await eventually { await waits.requested.count >= count }
    return await waits.requested
  }

  private func expectHeld(_ day: RowScreen, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(day.screen.suggestionsHeld, sourceLocation: sourceLocation)
    #expect(day.factsModel.line == .held, sourceLocation: sourceLocation)
    #expect(
      allGuests(day).isEmpty, "no suggestion, no `N more open`: \(allGuests(day))", sourceLocation: sourceLocation)
    #expect(day.screen.drawnSuggestions.isEmpty, sourceLocation: sourceLocation)
  }

  private func expectShown(
    _ day: RowScreen, _ shown: [String] = everyItem, sourceLocation: SourceLocation = #_sourceLocation
  ) {
    #expect(!day.screen.suggestionsHeld, sourceLocation: sourceLocation)
    #expect(guests(day) == shown, sourceLocation: sourceLocation)
    #expect(
      day.factsModel.line == .segments(count: DraftLine.count(shown.count), failed: false, offline: false),
      sourceLocation: sourceLocation)
  }

  /// Held: a key 1 second before the draft's state, which brings `also` beside it.
  private func held(_ h: Harness, also: [JSONValue] = []) async throws -> RowScreen {
    let day = try await todayShown(h)
    try key(day, in: try day.line("Walk"), at: 0)
    try await draftArrives(h, day, at: 1, also: also)
    expectHeld(day)
    return day
  }

  // MARK: Held

  @Test func suggestions_arriving_while_he_types_are_held() async throws {
    let h = try await harness()
    let day = try await held(h)
    #expect(day.editor.hiddenLines.isEmpty, "the slot is not hidden")
    #expect(day.words.contains(""), "the empty slot is a row of the list")
    #expect(day.screen.draftView?.suggestions.map(\.id) == everyItem, "ready, and held")
    let line = try #require(day.factsModel.line)
    #expect(line.spoken == "Suggestions ready")
    #expect(line.shownSegments == [DraftLine.Segment(words: "Suggestions ready", buttons: [.show])])
    #expect(!day.factsView.isHidden)
    day.close()
  }

  @Test func show_releases_them() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let typed = try key(day, in: try await lineEight(day), at: 0)
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    let before = typed.convert(typed.bounds, to: nil)

    day.factsModel.showTapped()
    try await settled(day)
    expectShown(day)
    #expect(day.screen.drawnSuggestions == everyItem)
    #expect(typed.isFirstResponder, "the keyboard stays up")
    let after = typed.convert(typed.bounds, to: nil)
    #expect(abs(after.minY - before.minY) <= 1, "the line was at \(before.minY), now \(after.minY)")
    day.close()
  }

  @Test func three_seconds_without_a_key_shows_them() async throws {
    let h = try await harness()
    let day = try await held(h)
    #expect(try await requested(1) == [.seconds(2)])

    clock.date = thursdayNoon.addingTimeInterval(3)
    await waits.release(0)
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    expectShown(day)
    day.close()
  }

  @Test func a_key_during_the_hold_waits_longer() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let typed = try key(day, in: try day.line("Walk"), at: 0)
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(try await requested(1) == [.seconds(2)])

    try key(day, in: typed, at: 2.5)
    clock.date = thursdayNoon.addingTimeInterval(3)
    await waits.release(0)
    #expect(try await requested(2) == [.seconds(2), .seconds(2.5)])
    try await settled(day)
    expectHeld(day)

    clock.date = thursdayNoon.addingTimeInterval(5.5)
    await waits.release(1)
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    expectShown(day)
    day.close()
  }

  @Test func three_seconds_exactly_shows_them() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    try key(day, in: try day.line("Walk"), at: 0)
    try await draftArrives(h, day, at: 3)
    expectShown(day)
    day.close()

    clock.date = thursdayNoon
    let late = try await harness()
    let lateDay = try await todayShown(late)
    try key(lateDay, in: try lateDay.line("Walk"), at: 0)
    try await draftArrives(late, lateDay, at: 2.9)
    expectHeld(lateDay)
    lateDay.close()
  }

  @Test func a_page_opened_with_its_draft_shows_it_at_once() async throws {
    let h = try await harness(pages: [todayPage, yesterdayPage, draftPage()])
    let day = try screen(h, on: yesterday)
    try await settled(day)
    try key(day, in: try day.line("Yesterday's line"), at: 0)

    clock.date = thursdayNoon.addingTimeInterval(1)
    day.screen.open(nil)
    try await settled(day)
    expectShown(day)
    day.close()
  }

  // MARK: What changes a hold

  @Test func suggestions_shown_are_not_held_again() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    try await draftArrives(h, day, at: 0)
    expectShown(day)

    try key(day, in: try day.line("Walk"), at: 1)
    clock.date = thursdayNoon.addingTimeInterval(1.5)
    try await load(h, day, revision: 3, pages: [todayPage, yesterdayPage, draft(items: otherItems)])
    expectShown(day, ["i7", "i8"])
    day.close()
  }

  @Test func a_draft_replaced_while_held_stays_held_and_shows_as_it_is() async throws {
    let h = try await harness()
    let day = try await held(h)

    try await load(h, day, revision: 3, pages: [todayPage, yesterdayPage, draft(items: otherItems)])
    expectHeld(day)

    day.factsModel.showTapped()
    try await settled(day)
    expectShown(day, ["i7", "i8"])
    day.close()
  }

  @Test func a_hold_ends_when_nothing_is_left_to_show() async throws {
    let h = try await harness()
    let day = try await held(h)
    _ = try await requested(1)

    let decided = Dictionary(uniqueKeysWithValues: everyItem.map { ($0, "skipped") })
    try await load(h, day, revision: 3, pages: [todayPage, yesterdayPage, draftPage(decided)])
    #expect(!day.screen.suggestionsHeld)
    #expect(day.factsModel.line == nil, "ready, nothing open: no line")
    #expect(guests(day).isEmpty)
    try await eventually { await waits.cancelled.contains(0) }
    day.close()
  }

  @Test func preparing_then_ready_while_typing_is_held() async throws {
    let h = try await harness(asks: [
      .success(DayDraftReply(setDraft: setDraftText, owner: "one", modelOn: true, remakeFailed: false))
    ])
    await h.server.holdDrafts()
    await h.server.add([applied(try changes(from: 1, to: 2, pages: [draftPage()]))])
    let day = try screen(h)
    await h.server.draftHeld()
    try await settled(day)
    #expect(day.factsModel.line == .preparing)

    try key(day, in: try day.line("Walk"), at: 0)
    clock.date = thursdayNoon.addingTimeInterval(1)
    await h.server.releaseDrafts()
    try await soon { h.model.state.workspace?.revision == 2 }
    try await settled(day)
    expectHeld(day)
    day.close()
  }

  @Test func a_composition_counts_as_typing() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let walk = try day.line("Walk")
    #expect(walk.becomeFirstResponder())
    walk.selectedRange = NSRange(location: (walk.text as NSString).length, length: 0)
    walk.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(walk.markedTextRange != nil, "the composition goes on")
    day.close()
  }

  // MARK: Nothing decided while held

  @Test func while_held_no_decision_goes() async throws {
    let h = try await harness()
    let day = try await held(h)

    day.factsModel.applyAllTapped()
    day.factsModel.dismissTapped()
    day.screen.suggestionTapped("i2", .apply)
    // The screen's own check, as a stale tap drawn before the hold would reach it.
    day.factsModel.onApplyAll?()
    day.factsModel.onDismiss?()
    try await turns()
    let sent = await h.server.sent.compactMap { type(of: $0) }
    #expect(!sent.contains("apply-draft") && !sent.contains("skip-draft"), "nothing sent: \(sent)")
    #expect(day.factsModel.enabled)
    expectHeld(day)
    day.close()
  }

  @Test func show_is_disabled_while_an_action_is_out() async throws {
    let h = try await harness()
    let day = try await held(h)
    _ = try await requested(1)

    await h.server.hold()
    try day.swipe("Water the plants", "Tomorrow")
    try await eventually { await h.server.waitingCalls > 0 }
    #expect(!day.factsModel.enabled, "the line's Show is disabled")
    day.factsModel.showTapped()
    try await settled(day)
    expectHeld(day)

    clock.date = thursdayNoon.addingTimeInterval(3)
    await waits.release(0)
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    #expect(guests(day) == everyItem, "shown")
    #expect(day.editor.pausesRowActions, "every suggestion's buttons held while the action is out")
    #expect(!day.factsModel.enabled)
    await h.server.release()
    try await soon { day.notice != nil }
    day.close()
  }

  // MARK: Where a hold ends

  @Test func back_from_the_background_releases_a_hold_whose_time_ran_out() async throws {
    let h = try await harness()
    let day = try await held(h)
    _ = try await requested(1)

    clock.date = thursdayNoon.addingTimeInterval(6)
    day.screen.becameActive()
    try await settled(day)
    expectShown(day)
    day.close()
  }

  @Test func midnight_forgets_the_hold() async throws {
    let h = try await harness(pages: [todayPage, yesterdayPage, tomorrowPage, tomorrowDraft])
    let day = try await held(h, also: [tomorrowPage, tomorrowDraft])
    _ = try await requested(1)

    clock.date = thursdayNoon.addingTimeInterval(12 * 3600 + 1)
    h.model.checkToday()
    #expect(h.model.today == tomorrow)
    try await settled(day)
    #expect(day.words.contains("Friday"))
    #expect(!day.screen.suggestionsHeld)
    #expect(guests(day) == ["j1"], "the new today's suggestions at once")
    try await eventually { await waits.cancelled.contains(0) }
    day.close()
  }

  @Test func leaving_today_forgets_the_hold() async throws {
    let h = try await harness()
    let day = try await held(h)
    _ = try await requested(1)

    day.screen.open(yesterday)
    try await settled(day)
    #expect(day.words.contains("Yesterday's line"))
    try await eventually { await waits.cancelled.contains(0) }

    day.screen.open(nil)
    try await settled(day)
    expectShown(day)
    day.close()
  }

  @Test func an_account_change_forgets_the_hold() async throws {
    let h = try await harness()
    let day = try await held(h)
    _ = try await requested(1)

    await h.server.add([.done])
    #expect(await h.model.signOut(discardingUnsent: true) == .signedOut)
    try await soon { h.model.state.workspace == nil }
    try await settled(day)
    #expect(!day.screen.suggestionsHeld)
    try await eventually { await waits.cancelled.contains(0) }

    // Their today has the same page and a draft stored.
    let theirs = try copy(revision: 5, pages: [todayPage, draftPage()], tasks: tasks)
    await h.server.add([.session(two), .workspace(.full(theirs, owner: "two"))])
    #expect(await h.model.signIn(email: "two@example.com", password: "secret") == nil)
    try await soon { h.model.state.owner == "two" && h.model.state.workspace != nil }
    try await settled(day)
    expectShown(day)
    day.close()
  }

  // MARK: The keystroke

  /// Where the 20 keys of `a_keystroke_only_notes_the_time` are typed from.
  enum Before: String, CaseIterable, Sendable {
    case noDraft, shown, held
  }

  @Test(arguments: Before.allCases)
  func a_keystroke_only_notes_the_time(_ before: Before) async throws {
    let h = try await harness()
    let day: RowScreen
    switch before {
    case .noDraft:
      day = try await todayShown(h)
    case .shown:
      day = try await todayShown(h)
      try await draftArrives(h, day, at: 0)
      expectShown(day)
    case .held:
      day = try await held(h)
      _ = try await requested(1)
    }
    let reads = day.screen.draftReads
    let snapshots = day.editor.appliedSnapshots
    let published = h.model.state.published
    let wasHeld = day.screen.suggestionsHeld
    let line = day.factsModel.line
    let waitsBefore = await waits.requested.count

    let walk = try day.line("Walk")
    #expect(walk.becomeFirstResponder())
    walk.selectedRange = NSRange(location: (walk.text as NSString).length, length: 0)
    for _ in 0..<20 { walk.insertText("x") }
    #expect(h.model.state.published == published, "no state has arrived")
    #expect(day.screen.draftReads == reads)
    #expect(day.editor.appliedSnapshots == snapshots)
    #expect(day.screen.suggestionsHeld == wasHeld, "no hold is decided on a key")
    #expect(day.factsModel.line == line)
    #expect(await waits.requested.count == waitsBefore, "no wait asked for by a key")
    day.close()
  }

  // MARK: Fix round 1

  /// Suggestions once shown stay shown on that visit while the draft has open suggestions, also through a state that
  /// cannot place one: his Backspace took away the slot they all hang off, and the next states place them again.
  @Test func suggestions_shown_stay_shown_when_their_anchor_goes() async throws {
    // Every suggestion hangs off an empty line above `Pack lunch`, which `i6` fills.
    let emptyLine = #"{"id":"e1","type":"paragraph","props":{},"content":[],"children":[]}"#
    let lunch = line("p1", "Pack lunch")
    let onTheLine = [
      #"{"id":"i6","anchor":"e1","place":"fill","block":\#(line("b-i6", "Buy bread")),"source":"model","state":"open"}"#,
      #"{"id":"i7","anchor":"e1","place":"after","block":\#(bullet("b-i7", "Buy milk")),"source":"model","state":"open"}"#,
    ]
    let withLine = page(today, todayLines(above: [emptyLine, lunch]))
    let h = try await harness(pages: [withLine, yesterdayPage])
    let day = try await todayShown(h)
    clock.date = thursdayNoon
    try await load(h, day, revision: 2, pages: [withLine, yesterdayPage, draft(items: onTheLine)])
    expectShown(day, ["i6", "i7"])
    #expect(day.editor.hiddenLines.contains("e1"))

    await h.server.holdSaves()
    clock.date = thursdayNoon.addingTimeInterval(1)
    let published = h.model.state.published
    let packLunch = try day.line("Pack lunch")
    #expect(packLunch.becomeFirstResponder())
    packLunch.selectedRange = NSRange(location: 0, length: 0)
    packLunch.deleteBackward()
    day.drawn()
    #expect(!Document.blocks(try #require(day.editor.document)).contains { $0.id == "e1" }, "the line left the page")
    // A state while his save is out.
    try await soon { h.model.state.published != published }
    try await settled(day)
    #expect(!day.screen.suggestionsHeld, "shown on this visit: not held again")

    // The save's answer, within 3 seconds of his key.
    clock.date = thursdayNoon.addingTimeInterval(2)
    await h.server.add([savedAs(try changes(from: 2, to: 3, pages: [page(today, todayLines(above: [lunch]))]))])
    await h.server.release()
    h.model.saveNow()
    try await soon { h.model.state.workspace?.revision == 3 }
    try await settled(day)
    #expect(!day.screen.suggestionsHeld)
    #expect(!guests(day).isEmpty, "drawn: \(guests(day))")
    #expect(day.factsModel.line == .segments(count: DraftLine.count(guests(day).count), failed: false, offline: false))
    day.close()
  }

  /// Held, then another device edits today's page while he composes: his draft is behind and the list keeps what it
  /// was handed until the merge. A release then (the wait's or `Show`'s) waits for the merge: the line and the hold
  /// never disagree, and the merge draws the suggestions.
  @Test(arguments: [false, true])
  func a_release_while_his_draft_is_behind_comes_with_the_merge(byShow: Bool) async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let walk = try day.type("!", atEndOf: "Walk")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(try await requested(1) == [.seconds(2)])

    walk.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    await h.server.add([
      .workspace(
        .full(
          try copy(
            revision: 3, pages: [page(today, todayLines(above: [line("n1", "Pack lunch")])), yesterdayPage, draftPage()],
            tasks: tasks), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.drafts.first?.state == .behind }
    try await settled(day)
    expectHeld(day)

    clock.date = thursdayNoon.addingTimeInterval(4)
    if byShow {
      day.factsModel.showTapped()
    } else {
      await waits.release(0)
    }
    try await turns()
    day.drawn()
    #expect(day.screen.suggestionsHeld == (day.factsModel.line == .held), "the line says what the hold is")
    #expect(walk.markedTextRange != nil, "the composition goes on")

    walk.unmarkText()
    try await soon { day.words.contains("Pack lunch") }
    try await settled(day)
    #expect(!day.screen.suggestionsHeld)
    #expect(guests(day) == everyItem, "\(guests(day))")
    #expect(day.factsModel.line == .segments(count: "4 suggestions", failed: false, offline: false))
    day.close()
    await h.server.release()
  }

  /// Held, his draft behind, and the merge drawn with its hand-over to the engine waiting in the store: a release then
  /// (the wait's or `Show`'s) waits for the state after the hand-over. The line never says `Suggestions ready · Show`
  /// with nothing held, and that state draws the suggestions.
  @Test(arguments: [false, true])
  func a_release_while_the_merge_is_handed_over_comes_with_its_state(byShow: Bool) async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let walk = try day.type("!", atEndOf: "Walk")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(try await requested(1) == [.seconds(2)])

    // Another device edits the page while he composes: the merge waits for the composition to end.
    walk.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    await h.server.add([
      .workspace(
        .full(
          try copy(
            revision: 3, pages: [page(today, todayLines(above: [line("n1", "Pack lunch")])), yesterdayPage, draftPage()],
            tasks: tasks), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.drafts.first?.state == .behind }
    try await settled(day)
    expectHeld(day)

    // The composition ends: the merge is drawn, and what goes to the engine waits in the store.
    await h.store.holdPut()
    walk.unmarkText()
    try await soon { day.words.contains("Pack lunch") }
    await h.store.putHeld()
    try await settled(day)
    expectHeld(day)

    clock.date = thursdayNoon.addingTimeInterval(5)
    if byShow {
      day.factsModel.showTapped()
    } else {
      await waits.release(0)
    }
    try await turns()
    day.drawn()
    #expect(
      !(day.factsModel.line == .held && !day.screen.suggestionsHeld), "`Show` is never drawn with nothing held")
    expectHeld(day)

    await h.store.releasePut()
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    expectShown(day)
    day.close()
    await h.server.release()
  }

  /// The line keeps its words while the list keeps the guests it was handed, but `Retry` follows the network. A guard
  /// of what a person sees: it does not tell where `canRetry` is set (it passes with the assignment in the frozen
  /// branch too).
  @Test func retry_follows_the_network_while_the_line_is_frozen() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let walk = try day.type("!", atEndOf: "Walk")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(day.factsModel.canRetry)

    walk.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    await h.server.add([
      .workspace(
        .full(
          try copy(
            revision: 3, pages: [page(today, todayLines(above: [line("n1", "Pack lunch")])), yesterdayPage, draftPage()],
            tasks: tasks), owner: "one"))
    ])
    await h.model.refresh()
    try await soon { h.model.state.drafts.first?.state == .behind }
    try await settled(day)
    #expect(day.factsModel.canRetry)

    // No reply is scripted: the next pass fails for lack of network.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    try await settled(day)
    #expect(h.model.state.drafts.first?.state == .behind, "still behind: the list keeps its guests")
    #expect(!day.words.contains("Pack lunch"), "not merged while he composes")
    #expect(day.factsModel.line == .held, "frozen: the words are the ones it said")
    #expect(!day.factsModel.canRetry, "Retry follows the network")
    day.close()
    await h.server.release()
  }

  @Test func a_clock_gone_back_holds_at_most_three_seconds() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    try key(day, in: try day.line("Walk"), at: 10)
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(try await requested(1) == [.seconds(3)], "the key counts as typed now")

    clock.date = thursdayNoon.addingTimeInterval(4)
    await waits.release(0)
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    expectShown(day)
    day.close()
  }

  @Test func a_typed_character_holds_them() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    try day.type("!", atEndOf: "Walk")
    try await soon { !h.model.state.drafts.isEmpty }
    await h.server.holdSaves()
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(day.words.contains("Walk!"))
    day.close()
    await h.server.release()
  }

  /// A release in the middle of a composition with no merge waiting: the suggestions are drawn above it, and the
  /// composition, its line's place and the keyboard stay. `Show` sends nothing, so it commits nothing.
  @Test(arguments: [false, true])
  func a_release_during_a_composition_keeps_it(byShow: Bool) async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let typed = try await lineEight(day)
    #expect(typed.becomeFirstResponder())
    typed.selectedRange = NSRange(location: (typed.text as NSString).length, length: 0)
    typed.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    _ = try await requested(1)
    let before = typed.convert(typed.bounds, to: nil)

    clock.date = thursdayNoon.addingTimeInterval(3)
    if byShow {
      day.factsModel.showTapped()
    } else {
      await waits.release(0)
      try await soon { !day.screen.suggestionsHeld }
    }
    try await settled(day)
    expectShown(day)
    #expect(typed.markedTextRange != nil, "the composition goes on")
    #expect(typed.text == "Line 8今")
    #expect(typed.isFirstResponder, "the keyboard stays up")
    let after = typed.convert(typed.bounds, to: nil)
    #expect(abs(after.minY - before.minY) <= 1, "the line was at \(before.minY), now \(after.minY)")
    day.close()
  }

  /// The caret in the very slot `i1` fills when the draft arrives: held, the slot stays a row; released, it stays a row
  /// with the fill after it while he is in it; once the caret leaves it, the fill takes its place.
  @Test func a_release_with_the_caret_in_the_slot_a_fill_names_keeps_the_slot() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    // The key: the up arrow from `Water the plants`, into the slot above it.
    let water = try day.line("Water the plants")
    #expect(water.becomeFirstResponder())
    water.selectedRange = NSRange(location: 0, length: 0)
    water.perform(NSSelectorFromString("caretToRowAbove"))
    day.drawn()
    let slot = try #require(day.lines.first { $0.isFirstResponder }, "the caret is in a line")
    #expect(slot.text == "", "the caret is in the slot")

    try await draftArrives(h, day, at: 1)
    expectHeld(day)
    #expect(items(day).contains(slotId), "the slot is listed: \(items(day))")
    #expect(day.editor.hiddenLines.isEmpty)
    _ = try await requested(1)

    clock.date = thursdayNoon.addingTimeInterval(3)
    await waits.release(0)
    try await soon { !day.screen.suggestionsHeld }
    try await settled(day)
    expectShown(day)
    let listed = items(day)
    let slotAt = try #require(listed.firstIndex(of: slotId), "the slot is still listed: \(listed)")
    #expect(listed.dropFirst(slotAt + 1).first == "+i1", "the fill after the slot: \(listed)")
    #expect(day.editor.hiddenLines.isEmpty)
    #expect(slot.isFirstResponder, "the keyboard stays up, in the slot")

    let hidingDraws = day.editor.deferredHidingDraws
    let below = try key(day, in: slot, at: 4)
    try await soon { day.editor.deferredHidingDraws > hidingDraws }
    try await settled(day)
    #expect(day.editor.hiddenLines == [slotId])
    #expect(!items(day).contains(slotId), "the fill in the slot's place: \(items(day))")
    expectShown(day)
    #expect(below.text == "Water the plants", "the caret went down to the next line")
    #expect(below.isFirstResponder, "the line he moved to keeps the keyboard")
    day.close()
  }

  /// The list's items in order: its lines by id, its guests by id after a `+`.
  private func items(_ day: RowScreen) -> [String] {
    day.editor.orderedItems.map { item in
      switch item {
      case .line(let id): id
      case .guest(let id): "+" + id
      }
    }
  }

  // MARK: `N more open`

  /// A draft that lists to-dos open and places nothing: nothing to hold.
  @Test func a_draft_with_only_more_open_draws_its_fold_and_holds_nothing() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    try key(day, in: try day.line("Walk"), at: 0)
    clock.date = thursdayNoon.addingTimeInterval(1)
    try await load(h, day, revision: 2, pages: [todayPage, yesterdayPage, draft(items: [])])

    #expect(allGuests(day) == ["more-open"], "the fold, folded: \(allGuests(day))")
    #expect(!day.screen.suggestionsHeld)
    #expect(day.factsModel.line == nil, "the line shows nothing for it")
    try await turns()
    #expect(await waits.requested.isEmpty, "no hold waits")
    day.close()
  }

  /// Suggestions coming within 3 seconds of a key after the fold was drawn: they are held, the fold stays drawn.
  @Test func suggestions_arriving_after_the_fold_are_held_and_the_fold_stays() async throws {
    let h = try await harness()
    let day = try await todayShown(h)
    let caret = try key(day, in: try day.line("Walk"), at: 0)
    clock.date = thursdayNoon.addingTimeInterval(1)
    try await load(h, day, revision: 2, pages: [todayPage, yesterdayPage, draft(items: [])])
    #expect(allGuests(day) == ["more-open"])

    try key(day, in: caret, at: 2)
    clock.date = thursdayNoon.addingTimeInterval(3)
    try await load(h, day, revision: 3, pages: [todayPage, yesterdayPage, draftPage()])
    #expect(day.screen.suggestionsHeld)
    #expect(day.factsModel.line == .held)
    #expect(allGuests(day) == ["more-open"], "the suggestions wait; the fold already drawn stays: \(allGuests(day))")
    #expect(day.screen.drawnSuggestions.isEmpty)

    day.factsModel.showTapped()
    try await settled(day)
    expectShown(day)
    #expect(allGuests(day) == everyItem + ["more-open"])
    day.close()
  }
}
