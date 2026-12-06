import DaythreadCore
import Foundation
import Testing
import UIKit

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

/// The Calendar screen in its navigation controller (large titles), in a phone-wide window (or `width` points wide),
/// over a harness of the Calendar world. `read`: how the screen works its days out (nil: the screen's own reader).
@MainActor
struct CalendarScreen {
  let harness: Harness
  let window: UIWindow
  let navigation: UINavigationController
  let screen: CalendarViewController

  init(
    _ harness: Harness, width: CGFloat = 402, size: UIContentSizeCategory? = nil,
    read: CalendarViewController.Reader.Read? = nil
  ) throws {
    self.harness = harness
    screen = CalendarViewController(model: harness.model, read: read ?? CalendarViewController.readOffMain)
    window = try testWindow(width: width)
    navigation = UINavigationController(rootViewController: screen)
    navigation.navigationBar.prefersLargeTitles = true
    if let size { navigation.traitOverrides.preferredContentSizeCategory = size }
    window.rootViewController = navigation
    window.makeKeyAndVisible()
    drawn()
  }

  /// A model signed in as `one` over the Calendar world (or `world`), at `clock`'s time (Thursday noon). The engine's
  /// waits never run out, so it sends only what a test's step makes it send. `starts`: false leaves the model not
  /// started, with no copy shown.
  static func harness(
    world: Workspace? = nil, clock: Clock = TasksScreen.thursdayNoon(), relay: StateRelay? = nil, starts: Bool = true
  ) async throws -> Harness {
    try await Harness(
      copy: try world ?? CalendarFixtures.workspace(), clock: clock, sleep: neverEnding, relay: relay, starts: starts)
  }

  func drawn() {
    screen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
  }

  /// The dates of the days the list holds, in order; [] while hidden or before the first reading.
  func dates() -> [LocalDate] {
    drawn()
    guard !screen.list.collectionView.isHidden, let shown = screen.list.days else { return [] }
    return shown.days.map(\.date)
  }

  /// The screen off screen, as when another tab is shown: another controller over it in its navigation.
  func away() {
    navigation.pushViewController(UIViewController(), animated: false)
    window.layoutIfNeeded()
  }

  /// The screen shown again.
  func back() {
    navigation.popToRootViewController(animated: false)
    drawn()
  }

  func close() {
    screen.presentedViewController?.dismiss(animated: false)
    window.isHidden = true
  }
}
