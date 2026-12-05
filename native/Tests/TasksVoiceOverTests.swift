import DaythreadCore
import Darwin
import Testing
import UIKit

@testable import DaythreadUI

/// What a Tasks row hands VoiceOver (§15.4, D12), read from the real row in a list in a window: three elements, and
/// the words' custom actions in the menu's order. SwiftUI builds a hosted view's accessibility elements only while an
/// assistive technology has turned the app's accessibility on (without it the walk finds none, Task 7), so the test
/// turns it on for itself, as UI automation and VoiceOver do, and off again; and it walks the cell as VoiceOver walks a
/// container. The order pinned is what UIKit hands an assistive technology (`accessibilityCustomActions`), which
/// SwiftUI gives in the reverse of the declaration (Task 6): `TaskRowView` declares them reversed.
@MainActor
@Suite(.serialized) struct TasksVoiceOverTests {
  @Test func voiceover_is_handed_three_elements_and_the_menus_items_in_order() async throws {
    let accessibility = try AppAccessibility()
    accessibility.set(true)
    defer { accessibility.set(false) }
    let window = try testWindow(width: 402)
    defer { window.isHidden = true }
    let root = UIViewController()
    window.rootViewController = root
    window.makeKeyAndVisible()
    let list = TasksList()
    list.collectionView.frame = root.view.bounds
    root.view.addSubview(list.collectionView)
    let lists = try TasksFixtures.lists(.today)
    list.apply(lists)
    window.layoutIfNeeded()
    let first = try #require(lists.sections.first?.rows.first)
    let path = try #require(list.dataSource.indexPath(for: .row(first.id)))
    var read: [String] = []
    try await soon {
      guard let cell = list.collectionView.cellForItem(at: path) else { return false }
      read = Self.elements(in: cell).map { element in
        let actions = (element.accessibilityCustomActions ?? []).map(\.name).joined(separator: ";")
        return "\(element.accessibilityLabel ?? "")=\(element.accessibilityValue ?? ""){\(actions)}"
      }
      return read.count == 3
    }
    #expect(
      read == [
        "Mark Pack the bag done=not done{}",
        "Pack the bag={Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…}",
        "Actions for Pack the bag={}",
      ])
  }

  /// An element ends the walk; a container's listed elements, its counted ones, or a view's subviews, in order.
  private static func elements(in object: NSObject) -> [NSObject] {
    if let view = object as? UIView, view.isHidden { return [] }
    if object.accessibilityElementsHidden { return [] }
    if object.isAccessibilityElement { return [object] }
    var children: [NSObject] = []
    if let listed = object.accessibilityElements as? [NSObject] {
      children = listed
    } else {
      let count = object.accessibilityElementCount()
      if count != NSNotFound, count > 0 {
        children = (0..<count).compactMap { object.accessibilityElement(at: $0) as? NSObject }
      } else if let view = object as? UIView {
        children = view.subviews
      }
    }
    return children.flatMap { elements(in: $0) }
  }
}

/// The app's accessibility turned on or off as an assistive technology turns it on (the system's
/// `_AXSApplicationAccessibilitySetEnabled`, read from `libAccessibility` at run time): test code only.
@MainActor
private struct AppAccessibility {
  private typealias Enable = @convention(c) (Bool) -> Void
  private let enable: Enable

  init() throws {
    let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), "libAccessibility")
    let symbol = try #require(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"), "its switch")
    enable = unsafeBitCast(symbol, to: Enable.self)
  }

  func set(_ on: Bool) { enable(on) }
}
