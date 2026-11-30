import DaythreadCore
import DaythreadEditor
import UIKit
import XCTest

/// The list's animated scroll to a row, here because the editor package's tests have no window scene, and without one
/// a scroll view's animation never runs; the app's test host has one.
@MainActor
final class ScrollToRowTests: XCTestCase {
  /// Held to the half point the unanimated scroll is held to. The animated form reads the row once, on the heights
  /// known then; on this page of one-line rows it lands exactly (measured: off by 0), so a miss here is a change in how
  /// the scroll is made, not the estimates' error the doc comment allows on a page of mixed heights.
  func test_an_animated_scroll_to_a_row_puts_it_at_the_top_once_the_animation_ends() throws {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "the test host has a scene")
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    let controller = DocumentViewController()
    window.rootViewController = controller
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    let header = UIView()
    let height = header.heightAnchor.constraint(equalToConstant: 100)
    height.priority = .required - 1
    height.isActive = true
    controller.headerView = header
    controller.edit(page: try Self.page(lines: 60), in: try Self.workspace())
    let list = try XCTUnwrap(controller.view as? UICollectionView)
    list.layoutIfNeeded()

    XCTAssertTrue(controller.scroll(toRow: "l40", animated: true))
    // The animation has ended once the list has moved and then stayed where it is for a fifth of a second.
    let end = Date().addingTimeInterval(3)
    var last = list.contentOffset.y
    var still = 0
    while still < 4, Date() < end {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      let offset = list.contentOffset.y
      still = abs(offset - last) < 0.01 && offset > 0 ? still + 1 : 0
      last = offset
    }
    XCTAssertGreaterThanOrEqual(still, 4, "the scroll's animation ended")
    list.layoutIfNeeded()

    let row = try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: 39, section: 0))).frame
    let off = row.minY - (list.contentOffset.y + list.adjustedContentInset.top)
    XCTAssertLessThanOrEqual(abs(off), 0.5)
  }

  /// A page of `l1`…`l60` under a header 100 points tall, in a window of the test host's scene.
  private func page() throws -> (controller: DocumentViewController, list: UICollectionView, header: NSLayoutConstraint) {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "the test host has a scene")
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
    let controller = DocumentViewController()
    window.rootViewController = controller
    window.makeKeyAndVisible()
    addTeardownBlock { @MainActor in window.isHidden = true }
    let header = UIView()
    let height = header.heightAnchor.constraint(equalToConstant: 100)
    height.priority = .required - 1
    height.isActive = true
    controller.headerView = header
    controller.edit(page: try Self.page(lines: 60), in: try Self.workspace())
    let list = try XCTUnwrap(controller.view as? UICollectionView)
    list.layoutIfNeeded()
    return (controller, list, height)
  }

  /// Turns the run loop until the list has stayed where it is for a fifth of a second (an animation under way has
  /// ended, and its end been told).
  private func settle(_ list: UICollectionView, file: StaticString = #filePath, line: UInt = #line) {
    let end = Date().addingTimeInterval(3)
    var last = list.contentOffset.y
    var still = 0
    while still < 4, Date() < end {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      let offset = list.contentOffset.y
      still = abs(offset - last) < 0.01 ? still + 1 : 0
      last = offset
    }
    XCTAssertGreaterThanOrEqual(still, 4, "the scroll's animation ended", file: file, line: line)
    list.layoutIfNeeded()
  }

  private func onScreen(_ item: Int, in list: UICollectionView) throws -> CGFloat {
    try XCTUnwrap(list.layoutAttributesForItem(at: IndexPath(item: item, section: 0))).frame.minY - list.contentOffset.y
  }

  /// A row jumped to a third of the way down, then the host scrolls the list to its top itself, animated (the Today tab
  /// tapped again): once that scroll ends the jump is no longer kept, and a later change of the header leaves the page
  /// at its top.
  func test_a_hosts_animated_scroll_ends_a_kept_jump() throws {
    let (controller, list, header) = try page()
    XCTAssertTrue(controller.scroll(toRow: "l40", animated: false, position: .thirdDown))
    let top = -list.adjustedContentInset.top
    XCTAssertGreaterThan(list.contentOffset.y, top + 100)

    list.setContentOffset(CGPoint(x: 0, y: top), animated: true)
    settle(list)
    XCTAssertEqual(list.contentOffset.y, top, accuracy: 0.5)

    header.constant = 300
    controller.headerDidChange()
    list.layoutIfNeeded()
    XCTAssertEqual(list.contentOffset.y, top, accuracy: 0.5, "the page was put back down at the row jumped to")
  }

  /// The jump's own animated scroll ends with the jump still kept: the page at its top and the header on screen, a
  /// change of the header keeps the row where the jump put it.
  func test_the_jumps_own_animated_scroll_keeps_it() throws {
    let (controller, list, header) = try page()
    XCTAssertTrue(controller.scroll(toRow: "l40", animated: false))
    XCTAssertTrue(controller.scroll(toRow: "l3", animated: true, position: .thirdDown))
    settle(list)
    XCTAssertEqual(list.contentOffset.y, -list.adjustedContentInset.top, accuracy: 0.5, "at its top")
    let put = try onScreen(2, in: list)

    header.constant = 300
    controller.headerDidChange()
    list.layoutIfNeeded()
    XCTAssertEqual(try onScreen(2, in: list), put, accuracy: 0.5, "the row moved with the header")
  }

  private static func page(lines: Int) throws -> Page {
    let blocks = (1...lines).map { n in
      Block(
        id: "l\(n)", type: "paragraph", props: JSONObject(),
        content: .array([.object(["type": .string("text"), "text": .string("Line \(n)"), "styles": .object([:])])]),
        children: [])
    }
    let json: JSONValue = .object([
      "id": .string("p"), "type": .string("document"), "date": .null, "title": .string("A page"),
      "document": .string(Document.write(blocks)),
    ])
    return try XCTUnwrap(Page(json))
  }

  private static func workspace() throws -> Workspace {
    let json: JSONValue = .object([
      "revision": .number("1"), "timezone": .string("UTC"), "pages": .array([]), "tasks": .array([]),
    ])
    return try XCTUnwrap(Workspace(json))
  }
}
