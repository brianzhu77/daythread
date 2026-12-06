import DaythreadCore
import UIKit
import XCTest

@testable import DaythreadUI

/// Renders, not a test: the Calendar list's real cells drawn to PNG files for a person to look at, as
/// `TasksListRenders` draws the Tasks list. From Thursday (today, tomorrow, the unopened days; `bank` sixty words long,
/// so its tag goes under its words at the largest size) at the default size and at the largest, light and dark, with
/// each cell clipped to its bounds and not; and from Monday 11-16 (the past days, one with no page, `Today` drawn), light
/// at the default size. Runs only when asked: `TEST_RUNNER_CALENDAR_LIST_RENDERS=<folder> xcodebuild test …
/// -only-testing:DaythreadTests/CalendarListRenders`. No material, floating view or keyboard is in the picture.
@MainActor
final class CalendarListRenders: XCTestCase {
  private var folder = ""

  override func setUp() async throws {
    let folder = ProcessInfo.processInfo.environment["CALENDAR_LIST_RENDERS"] ?? ""
    try XCTSkipIf(folder.isEmpty, "renders only when asked")
    self.folder = folder
  }

  func test_render_the_calendar() throws {
    let thursday = LocalDate("2026-11-26")!
    let fromThursday = try CalendarFixtures.days(
      from: thursday, today: thursday, titles: ["bank": CalendarFixtures.sixtyWords])
    let looks: [(name: String, style: UIUserInterfaceStyle, size: UIContentSizeCategory)] = [
      ("light-default", .light, .large), ("dark-default", .dark, .large),
      ("light-ax5", .light, .accessibilityExtraExtraExtraLarge),
      ("dark-ax5", .dark, .accessibilityExtraExtraExtraLarge),
    ]
    for shot in looks {
      for clip in [true, false] {
        try render(fromThursday, showsToday: false, shot.style, shot.size, "from-11-26-\(shot.name)-clip-\(clip ? "on" : "off")", clip: clip)
      }
    }
    let fromMonday = try CalendarFixtures.days(from: LocalDate("2026-11-16")!, today: thursday)
    try render(fromMonday, showsToday: true, .light, .large, "from-11-16-light-default-clip-off", clip: false)
  }

  private func render(
    _ days: CalendarDays, showsToday: Bool, _ style: UIUserInterfaceStyle, _ size: UIContentSizeCategory,
    _ name: String, clip: Bool
  ) throws {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = scene.screen.bounds
    window.overrideUserInterfaceStyle = style
    window.traitOverrides.preferredContentSizeCategory = size
    let root = UIViewController()
    root.view.backgroundColor = .systemBackground
    window.rootViewController = root
    window.makeKeyAndVisible()
    let list = CalendarList()
    list.controls.showsToday = showsToday
    list.collectionView.frame = root.view.bounds
    root.view.addSubview(list.collectionView)
    list.apply(days)
    window.layoutIfNeeded()
    let drawing = ListDrawing.image(of: list.collectionView, scale: 2, clippingCells: clip)
    let data = try XCTUnwrap(drawing.pngData())
    try data.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    window.isHidden = true
  }
}
