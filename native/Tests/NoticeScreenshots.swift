import DaythreadCore
import UIKit
import XCTest

@testable import DaythreadUI

/// A screenshot host, not a test: the notice with its `Move to` over a page, on the simulator's real screen (a
/// material drawn offscreen lies), held there while a shell loop on the Mac takes `xcrun simctl io <udid> screenshot`
/// (it writes `<name>.done` beside the `<name>.ready` this writes, in the folder `NOTICE_SHOTS` names). Runs only when
/// asked: `TEST_RUNNER_NOTICE_SHOTS=<folder> xcodebuild test … -only-testing:DaythreadTests/NoticeScreenshots`.
@MainActor
final class NoticeScreenshots: XCTestCase {
  private var folder = ""

  override func setUp() async throws {
    let folder = ProcessInfo.processInfo.environment["NOTICE_SHOTS"] ?? ""
    try XCTSkipIf(folder.isEmpty, "screenshots only when asked")
    self.folder = folder
  }

  func test_the_notice_with_move_to_over_a_page() throws {
    let looks: [(name: String, style: UIUserInterfaceStyle, category: UIContentSizeCategory)] = [
      ("light-default", .light, .large),
      ("dark-default", .dark, .large),
      ("light-ax5", .light, .accessibilityExtraExtraExtraLarge),
      ("dark-ax5", .dark, .accessibilityExtraExtraExtraLarge),
      ("light-ax3", .light, .accessibilityExtraLarge),
    ]
    let today = try XCTUnwrap(LocalDate("2026-11-26"))
    let notice = Notice(
      text: "Skipped", kind: .skipped, undoing: "op",
      choices: Notice.Choices(title: "Move to", menu: DayMenu.draftMove(label: "Move to", today: today, on: today)))
    for look in looks {
      let scene = try XCTUnwrap(
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "the test host has a scene")
      let window = UIWindow(windowScene: scene)
      window.frame = scene.screen.bounds
      window.overrideUserInterfaceStyle = look.style
      window.traitOverrides.preferredContentSizeCategory = look.category
      window.windowLevel = .alert + 1

      let navigation = UINavigationController(rootViewController: PageStandIn())
      navigation.navigationBar.prefersLargeTitles = true
      let host = UIViewController()
      host.addChild(navigation)
      host.view.addSubview(navigation.view)
      navigation.view.frame = host.view.bounds
      navigation.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      navigation.didMove(toParent: host)
      // Never answered: the notice stays while the screenshot is taken.
      let view = NoticeView(sleep: { _ in try await Task.sleep(nanoseconds: 3_600_000_000_000) })
      view.translatesAutoresizingMaskIntoConstraints = false
      host.view.addSubview(view)
      NSLayoutConstraint.activate([
        view.topAnchor.constraint(equalTo: host.view.topAnchor),
        view.bottomAnchor.constraint(equalTo: host.view.bottomAnchor),
        view.leadingAnchor.constraint(equalTo: host.view.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: host.view.trailingAnchor),
      ])
      window.rootViewController = host
      window.makeKeyAndVisible()
      window.layoutIfNeeded()
      view.show(notice)
      window.layoutIfNeeded()
      try shoot(look.name)
      window.isHidden = true
    }
  }

  private func shoot(_ name: String) throws {
    RunLoop.current.run(until: Date().addingTimeInterval(0.8))
    let ready = URL(fileURLWithPath: "\(folder)/\(name).ready")
    let done = URL(fileURLWithPath: "\(folder)/\(name).done")
    try? FileManager.default.removeItem(at: done)
    try Data().write(to: ready)
    let end = Date().addingTimeInterval(20)
    while !FileManager.default.fileExists(atPath: done.path), Date() < end {
      RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    XCTAssertTrue(FileManager.default.fileExists(atPath: done.path), "no screenshot of \(name)")
    try? FileManager.default.removeItem(at: ready)
  }
}

/// A page under a large title with rows of words, so the notice's material has something to read over.
private final class PageStandIn: UITableViewController {
  override func viewDidLoad() {
    super.viewDidLoad()
    title = "Thu, Nov 26"
    tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
  }

  override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 14 }

  override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
    cell.textLabel?.text = ["Call the bank", "Send the invoice", "Book the flights", "Water the plants"][indexPath.row % 4]
    cell.textLabel?.numberOfLines = 0
    return cell
  }
}
