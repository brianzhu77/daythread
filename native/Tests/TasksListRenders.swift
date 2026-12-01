import DaythreadCore
import UIKit
import XCTest

@testable import DaythreadUI

/// Renders, not a test: the Tasks list's real cells drawn to PNG files for a person to look at, `Today` and `Upcoming`
/// at the default size and at the largest, light and dark, with each cell clipped to its bounds and not. Runs only
/// when asked: `TEST_RUNNER_TASKS_LIST_RENDERS=<folder> xcodebuild test … -only-testing:DaythreadTests/TasksListRenders`.
/// No material, floating view or keyboard is in the picture, so an offscreen render shows what the screen would.
@MainActor
final class TasksListRenders: XCTestCase {
  private var folder = ""

  override func setUp() async throws {
    let folder = ProcessInfo.processInfo.environment["TASKS_LIST_RENDERS"] ?? ""
    try XCTSkipIf(folder.isEmpty, "renders only when asked")
    self.folder = folder
  }

  /// `bank`'s words sixty words long (its tag `Due today` under them at the largest size), `ferns` due Tuesday (a
  /// passed tag, red), and `plants` set aside (` · Not today` after its Upcoming label).
  private func rendersWorld() throws -> Workspace {
    let long = (1...59).map { "word\($0)" }.joined(separator: " ") + " lastword"
    return try TasksFixtures.workspace(
      changing: [
        "bank": ["title": .string(long)], "ferns": ["deadlineOn": .string("2026-11-24")],
      ], grandchild: true)
  }

  func test_render_today_and_upcoming() throws {
    let looks: [(name: String, style: UIUserInterfaceStyle, size: UIContentSizeCategory, height: CGFloat)] = [
      ("light-default", .light, .large, 1_400), ("dark-default", .dark, .large, 1_400),
      ("light-ax5", .light, .accessibilityExtraExtraExtraLarge, 5_200),
      ("dark-ax5", .dark, .accessibilityExtraExtraExtraLarge, 5_200),
    ]
    let world = try rendersWorld()
    for shot in looks {
      for view in [TaskLists.View.today, .upcoming] {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: shot.height)
        window.overrideUserInterfaceStyle = shot.style
        window.traitOverrides.preferredContentSizeCategory = shot.size
        let root = UIViewController()
        root.view.backgroundColor = .systemBackground
        window.rootViewController = root
        window.makeKeyAndVisible()
        let list = TasksList()
        list.selectedView = view
        list.collectionView.frame = root.view.bounds
        root.view.addSubview(list.collectionView)
        list.apply(try TasksFixtures.lists(view, in: world))
        window.layoutIfNeeded()
        for clip in [true, false] {
          for cell in list.collectionView.visibleCells {
            cell.clipsToBounds = clip
            cell.contentView.clipsToBounds = clip
          }
          window.layoutIfNeeded()
          // Only as tall as the list's content: the rest is the page.
          let height = min(shot.height, list.collectionView.contentSize.height + 20)
          let bounds = CGRect(x: 0, y: 0, width: 402, height: height)
          let image = UIGraphicsImageRenderer(bounds: bounds).image { _ in
            _ = root.view.drawHierarchy(in: root.view.bounds, afterScreenUpdates: true)
          }
          let name = "\(view == .today ? "today" : "upcoming")-\(shot.name)-clip-\(clip ? "on" : "off").png"
          try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: "\(folder)/\(name)"))
        }
        window.isHidden = true
      }
    }
  }
}
