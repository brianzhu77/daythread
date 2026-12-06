import DaythreadCore
import Foundation
import Testing

@testable import DaythreadUI

/// The Calendar's world of its own on Thursday 2026-11-26, written as the server's JSON: yesterday's page holds one
/// line; today's a heading, two lines and the rows of `pack` and `bank` (due today); tomorrow's the rows of `flights`
/// and `passport` (due yesterday); Monday's page is in Trash; `rent` is due tomorrow and `ferns` on Sunday, with no row.
@MainActor
enum CalendarFixtures {
  /// The to-dos, in the workspace's order.
  private static let tasks: [(id: String, title: String, due: LocalDate?)] = [
    ("pack", "Pack the bag", nil),
    ("bank", "Call the bank", LocalDate("2026-11-26")!),
    ("flights", "Book the flights", nil),
    ("passport", "Renew the passport", LocalDate("2026-11-25")!),
    ("rent", "Pay the rent", LocalDate("2026-11-27")!),
    ("ferns", "Water the ferns", LocalDate("2026-11-29")!),
  ]

  /// The world below; `titles` replaces a to-do's title by its id (`["pack": "Pack the bags"]`; `["bank": sixtyWords]`),
  /// `due` its Due date (`["pack": 12-01]` lists `pack`, planned today, on Tuesday too).
  static func workspace(titles: [String: String] = [:], due: [String: LocalDate] = [:]) throws -> Workspace {
    let tomorrow = LocalDate("2026-11-27")!
    let pages: [JSONValue] = [
      page(LocalDate("2026-11-25")!, [line("y1", "Wrote the notes")]),
      page(
        LocalDate("2026-11-26")!,
        [
          EventFixtures.heading("h1", "Notes"), line("l1", "Wrote the plan"), line("l2", "Called Lu"),
          row("r1", "pack", "Pack the bag"), row("r2", "bank", "Call the bank"),
        ]),
      page(
        tomorrow,
        [row("r3", "flights", "Book the flights", on: tomorrow), row("r4", "passport", "Renew the passport", on: tomorrow)]),
      EventFixtures.trashed(page(LocalDate("2026-11-30")!, [])),
    ]
    return try copy(
      pages: pages, tasks: tasks.map { task($0.id, titles[$0.id] ?? $0.title, due: due[$0.id] ?? $0.due) })
  }

  /// Sixty words, `"word1 word2 … word60"`, for the rows that must grow and wrap.
  static let sixtyWords = (1...60).map { "word\($0)" }.joined(separator: " ")

  /// `CalendarDays.of(from:today:in: workspace(titles:), index: TodoIndex(…, ancestry: true))`.
  static func days(
    from: LocalDate, today: LocalDate, titles: [String: String] = [:], due: [String: LocalDate] = [:]
  ) throws -> CalendarDays {
    let world = try workspace(titles: titles, due: due)
    return CalendarDays.of(from: from, today: today, in: world, index: TodoIndex(world, ancestry: true))
  }
}
