import DaythreadCore
import Foundation

/// Today's page and its draft as `DraftMoreOpenTests` first wrote them, shared with the suites that read the same
/// draft (`DayGuestsTests`).
enum DraftFixtures {
  /// Thursday, the day these tests run on.
  static let today = LocalDate("2026-11-26")!
  static let yesterday = LocalDate("2026-11-25")!
  static let todayId = "day:2026-11-26"
  /// The empty to-do the day's template leaves under `TODO`: the planning part's last row, so `N more open` follows it.
  static let slotId = "day:2026-11-26:r0"

  static func heading(_ id: String, _ words: String) -> String {
    #"{"id":"\#(id)","type":"heading","props":{"level":2},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
  }

  static func bullet(_ id: String, _ words: String) -> String {
    #"{"id":"\#(id)","type":"bulletListItem","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
  }

  static let emptySlot = row(slotId, "editor-task:\(slotId)", "")
  /// `Fix the bike` planned today, as `plus` puts it on the page.
  static let fixRow = row("fx", "t-fix", "Fix the bike")
  /// The row `i2` becomes once applied, after the slot.
  static let dentistRow = row("d-i2", "t2", "Call the dentist")

  /// The template's page: `TODO`, its empty slot, `Notes`, a line reading `Walk` (or `walk`), then filler, so the page
  /// scrolls. `inserted`: rows after the slot.
  static func todayLines(inserted: [String] = [], walk: String = "Walk") -> [String] {
    [heading("h0", "TODO"), emptySlot] + inserted + [heading("h3", "Notes"), line("a", walk)]
      + (1...30).map { line("f\($0)", "Line \($0)") }
  }

  static func todayPage(inserted: [String] = [], walk: String = "Walk") -> JSONValue {
    page(today, todayLines(inserted: inserted, walk: walk))
  }

  /// Today's draft items, open unless `states` names them: `i1` carries `Book the flights` into the empty slot, `i2`
  /// carries `Call the dentist` after it, `i3` is a new to-do `Renew the passport`, `i4` a bullet `Pack the charger`.
  static func draftItems(_ states: [String: String] = [:]) -> [String] {
    func state(_ id: String) -> String { states[id] ?? "open" }
    return [
      #"{"id":"i1","anchor":"\#(slotId)","place":"fill","taskId":"t1","source":"model","state":"\#(state("i1"))"}"#,
      #"{"id":"i2","anchor":"\#(slotId)","place":"after","taskId":"t2","source":"model","state":"\#(state("i2"))"}"#,
      #"{"id":"i3","anchor":"\#(slotId)","place":"after","block":\#(row("b-i3", "", "Renew the passport")),"source":"model","state":"\#(state("i3"))"}"#,
      #"{"id":"i4","anchor":"\#(slotId)","place":"after","block":\#(bullet("b-i4", "Pack the charger")),"source":"model","state":"\#(state("i4"))"}"#,
    ]
  }

  /// Today's draft as the server stores it: `items`, and `Fix the bike` and `Water the ferns` listed as open but not
  /// placed.
  static func draft(status: String = "ready", items: [String] = draftItems(), moreOpen: [String] = ["t-fix", "t-water"])
    -> JSONValue
  {
    let open = moreOpen.map { #""\#($0)""# }.joined(separator: ",")
    return .object([
      "id": .string("draft:\(todayId)"), "type": .string("draft"), "parentId": .string(todayId),
      "title": .string(""),
      "document": .string(
        #"{"status":"\#(status)","recipe":\#(DayDraft.currentRecipe),"moreOpen":[\#(open)],"items":[\#(items.joined(separator: ","))]}"#
      ),
    ])
  }

  static func withCreatedOn(_ task: JSONValue, _ day: String) -> JSONValue {
    var object = task.objectValue!
    object["createdOn"] = .string(day)
    return .object(object)
  }
}
