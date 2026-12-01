import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

/// The world the draft's decisions are tested in (`DraftDecisionTests`, `DraftMoveToTests`): Thursday, Nov 26 2026;
/// today's page with its empty slot, `Water the plants` and `Walk`; a draft of four suggestions (`i1` and `i2` carried
/// to-dos, `i3` a new to-do, `i4` a bullet). Not `DraftFixtures`' world, which has no slot. `skippedWorld` is the same
/// page with `Call the dentist` skipped on two earlier days (`DraftAnotherDayTests`).
enum DraftDecisionFixtures {
  /// Thursday, the day these tests run on.
  static let today = LocalDate("2026-11-26")!
  static let yesterday = LocalDate("2026-11-25")!
  static let tomorrow = LocalDate("2026-11-27")!
  /// Noon UTC on Thursday, Nov 26 2026.
  static let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)
  static let todayId = "day:2026-11-26"
  /// The empty to-do the day's template leaves under `TODO`.
  static let slotId = "day:2026-11-26:r0"

  static func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

  static func heading(_ id: String, _ words: String) -> String {
    #"{"id":"\#(id)","type":"heading","props":{"level":2},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
  }

  static func bullet(_ id: String, _ words: String) -> String {
    #"{"id":"\#(id)","type":"bulletListItem","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
  }

  /// A receipt whose message is `message`.
  static func said(_ message: String) -> JSONValue { .object(["message": .string(message)]) }

  static let emptySlot = row(slotId, "editor-task:\(slotId)", "")
  /// The slot after `i1` was applied: `Book the flights`, planned today.
  static let filledSlot = row(slotId, "t1", "Book the flights")
  /// The rows `i2`, `i3` and `i4` become once applied, after the slot.
  static let dentistRow = row("d-i2", "t2", "Call the dentist")
  static let passportRow = row("b-i3", "t-new", "Renew the passport")
  static let chargerRow = bullet("b-i4", "Pack the charger")
  /// A line another device put under the slot.
  static let lunch = line("n1", "Pack lunch")
  static let two = Session(token: "token-two", owner: "two", expiresAt: thursdayNoon.addingTimeInterval(86_400 * 30))

  /// Today's page: `TODO`, its slot, what an apply put after it, a plan row of `Water the plants`, `Notes`, a line
  /// reading `walk`, then filler, so the page scrolls.
  static func todayLines(
    slot: String = DraftDecisionFixtures.emptySlot, inserted: [String] = [], walk: String = "Walk"
  ) -> [String] {
    [heading("h0", "TODO"), slot] + inserted
      + [row("w1", "t5", "Water the plants"), heading("h3", "Notes"), line("a", walk)]
      + (1...30).map { line("f\($0)", "Line \($0)") }
  }

  static func todayPage(
    slot: String = DraftDecisionFixtures.emptySlot, inserted: [String] = [], walk: String = "Walk"
  ) -> JSONValue {
    page(today, todayLines(slot: slot, inserted: inserted, walk: walk))
  }

  /// `Call the dentist` was planned yesterday.
  static let yesterdayPage = page(yesterday, [row("y2", "t2", "Call the dentist", on: yesterday)])

  /// Today's draft, ready, with its four items in `states` (open unless named): `i1` carries `Book the flights` into the
  /// empty slot, `i2` carries `Call the dentist` after it, `i3` is a new to-do `Renew the passport`, `i4` a bullet
  /// `Pack the charger`. `fields` adds string fields to an item (`until`, `by`, `via`), written after its state.
  static func draftPage(
    _ states: [String: String] = [:], fields: [String: [String: String]] = [:],
    recipe: Int = DayDraft.currentRecipe
  ) -> JSONValue {
    func state(_ id: String) -> String { states[id] ?? "open" }
    func extra(_ id: String) -> String {
      (fields[id] ?? [:]).sorted { $0.key < $1.key }.map { #","\#($0.key)":"\#($0.value)""# }.joined()
    }
    let items = [
      #"{"id":"i1","anchor":"\#(slotId)","place":"fill","taskId":"t1","source":"model","state":"\#(state("i1"))"\#(extra("i1"))}"#,
      #"{"id":"i2","anchor":"\#(slotId)","place":"after","taskId":"t2","source":"model","state":"\#(state("i2"))"\#(extra("i2"))}"#,
      #"{"id":"i3","anchor":"\#(slotId)","place":"after","block":\#(row("b-i3", "", "Renew the passport")),"source":"model","state":"\#(state("i3"))"\#(extra("i3"))}"#,
      #"{"id":"i4","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i4", "Pack the charger")),"source":"model","state":"\#(state("i4"))"\#(extra("i4"))}"#,
    ]
    return draftPage(items: items, recipe: recipe)
  }

  /// Today's draft, ready, holding `items` (JSON text).
  static func draftPage(items: [String], recipe: Int = DayDraft.currentRecipe) -> JSONValue {
    .object([
      "id": .string("draft:\(todayId)"), "type": .string("draft"), "parentId": .string(todayId), "title": .string(""),
      "document": .string(
        #"{"status":"ready","recipe":\#(recipe),"moreOpen":[],"items":[\#(items.joined(separator: ","))]}"#),
    ])
  }

  /// Made on Nov 12 and planned on no day.
  static let flights: JSONValue = {
    var object = task("t1", "Book the flights").objectValue!
    object["createdOn"] = .string("2026-11-12")
    return .object(object)
  }()
  static let dentist = task("t2", "Call the dentist")
  static let water = task("t5", "Water the plants")
  /// Set aside with `Not today`: a row of the strip's `Not today`.
  static let bike = task("t6", "Fix the bike", paused: true)
  static let tasks = [flights, dentist, water, bike]

  static let everyItem = ["i1", "i2", "i3", "i4"]

  static func applyDraft(_ itemIds: [String]) throws -> JSONValue {
    let ids = itemIds.map { "\"\($0)\"" }.joined(separator: ",")
    return try JSON.parse(#"{"type":"apply-draft","pageId":"day:2026-11-26","itemIds":[\#(ids)],"today":"2026-11-26"}"#)
  }

  static func skipDraft(_ itemIds: [String]) throws -> JSONValue {
    let ids = itemIds.map { "\"\($0)\"" }.joined(separator: ",")
    return try JSON.parse(#"{"type":"skip-draft","pageId":"day:2026-11-26","itemIds":[\#(ids)]}"#)
  }

  /// The `set-draft` a Retry's answer hands back, as JSON text.
  static let setDraftText =
    #"{"type":"set-draft","pageId":"day:2026-11-26","status":"ready","moreOpen":[],"allowedTaskIds":["t2"],"recipe":5,"items":[]}"#

  @MainActor static var thursday: Clock {
    let clock = Clock()
    clock.date = thursdayNoon
    return clock
  }

  @MainActor static func harness(
    draft: JSONValue = DraftDecisionFixtures.draftPage(), tasks: [JSONValue] = DraftDecisionFixtures.tasks,
    clock: Clock? = nil, relay: StateRelay? = nil, asksForDayDrafts: Bool = false
  ) async throws -> Harness {
    try await Harness(
      copy: try copy(pages: [todayPage(), yesterdayPage, draft], tasks: tasks), clock: clock ?? thursday,
      sleep: neverEnding, relay: relay, asksForDayDrafts: asksForDayDrafts, draftSleep: neverEnding)
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  @MainActor static func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  // MARK: The skipped world (§14.6)

  /// `Call the dentist` was planned on Monday, Nov 23, and skipped from the drafts of Tuesday and Wednesday.
  static let monday = LocalDate("2026-11-23")!
  static let tuesday = LocalDate("2026-11-24")!

  /// The draft of the day page of `date`, ready, holding `items` (JSON text).
  static func dayDraft(of date: LocalDate, items: [String]) -> JSONValue {
    .object([
      "id": .string("draft:day:\(date.value)"), "type": .string("draft"), "parentId": .string("day:\(date.value)"),
      "title": .string(""),
      "document": .string(
        #"{"status":"ready","recipe":\#(DayDraft.currentRecipe),"moreOpen":[],"items":[\#(items.joined(separator: ","))]}"#),
    ])
  }

  /// The day page of `date`, one line, and its draft, whose item `s1` carried `Call the dentist` and was skipped.
  static func skippedOn(_ date: LocalDate) -> [JSONValue] {
    let lineId = "l-\(date.value)"
    return [
      page(date, [line(lineId, "A line")]),
      dayDraft(
        of: date,
        items: [#"{"id":"s1","anchor":"\#(lineId)","place":"after","taskId":"t2","source":"model","state":"skipped"}"#]),
    ]
  }

  /// Today's draft in the skipped world, its two items open unless `states` names them: `i2` carries `Call the dentist`
  /// after the slot, `i4` is a bullet `Pack the charger`. `fields` adds string fields to an item (`until`, `by`, `via`).
  /// `flights`: before them, `i1` carries `Book the flights` (skipped on no day) into the empty slot.
  static func skippedDraft(
    _ states: [String: String] = [:], fields: [String: [String: String]] = [:], flights: Bool = false
  ) -> JSONValue {
    func state(_ id: String) -> String { states[id] ?? "open" }
    func extra(_ id: String) -> String {
      (fields[id] ?? [:]).sorted { $0.key < $1.key }.map { #","\#($0.key)":"\#($0.value)""# }.joined()
    }
    let first =
      flights
      ? [#"{"id":"i1","anchor":"\#(slotId)","place":"fill","taskId":"t1","source":"model","state":"\#(state("i1"))"}"#]
      : []
    return draftPage(items: first + [
      #"{"id":"i2","anchor":"\#(slotId)","place":"after","taskId":"t2","source":"model","state":"\#(state("i2"))"\#(extra("i2"))}"#,
      #"{"id":"i4","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i4", "Pack the charger")),"source":"model","state":"\#(state("i4"))"\#(extra("i4"))}"#,
    ])
  }

  /// Thursday's page and `draft` (none: no draft yet); Monday's page planning `Call the dentist`; Tuesday's and
  /// Wednesday's pages, each with a draft that skipped it. `i2` reads `skipped Tue, Wed`.
  static func skippedWorld(draft: JSONValue? = skippedDraft()) -> [JSONValue] {
    [todayPage(), page(monday, [row("m2", "t2", "Call the dentist", on: monday)])] + skippedOn(tuesday)
      + skippedOn(yesterday) + (draft.map { [$0] } ?? [])
  }

  @MainActor static func skippedHarness(
    draft: JSONValue? = skippedDraft(), clock: Clock? = nil, relay: StateRelay? = nil
  ) async throws -> Harness {
    try await Harness(
      copy: try copy(pages: skippedWorld(draft: draft), tasks: tasks), clock: clock ?? thursday, sleep: neverEnding,
      relay: relay, draftSleep: neverEnding)
  }

  /// The engine moves to account `two`'s copy of `pages`: a load answered under another owner, as
  /// `DraftDecisionTests.an_account_change_while_a_decision_waits_sends_nothing` drives it. Returns once the model
  /// holds that owner's state.
  @MainActor static func accountChanged(_ h: Harness, to pages: [JSONValue]) async throws {
    await h.server.add([.workspace(.full(try copy(revision: 7, pages: pages, tasks: tasks), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
  }

  /// Returns once a call waits at the server, or records an issue after ten seconds: a command never sent fails the
  /// test rather than hanging it.
  @MainActor static func held(_ h: Harness, sourceLocation: SourceLocation = #_sourceLocation) async throws {
    try await eventually({ await h.server.waitingCalls > 0 }, sourceLocation: sourceLocation)
  }

  /// Answers the call the server holds with `reply`, made with the operation id it was sent under, and returns it.
  @discardableResult
  @MainActor static func answerHeld(_ h: Harness, _ reply: (String) throws -> TestServer.Reply) async throws -> String {
    try await held(h)
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([try reply(operationId)])
    await h.server.release()
    return operationId
  }
}
