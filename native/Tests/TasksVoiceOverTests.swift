import DaythreadCore
import Darwin
import Testing
import UIKit

@testable import DaythreadUI

/// What a Tasks row hands VoiceOver (§15.4, D12), read from the real row in a list in a window: three elements, and
/// the words' custom actions in the menu's order. SwiftUI builds a hosted view's accessibility elements only while an
/// assistive technology has turned the app's accessibility on (without it the walk finds none, Task 7), so the test
/// turns it on for itself, as UI automation and VoiceOver do, then puts back the value it read first; and it walks the
/// cell as VoiceOver walks a container. The order pinned is what UIKit hands an assistive technology
/// (`accessibilityCustomActions`), which SwiftUI gives in the reverse of the declaration (Task 6): `TaskRowView` declares
/// them reversed.
///
/// Only when asked: the switch is a private symbol of the system, possibly device-wide on the shared simulator, and a
/// later Xcode may change it with no change of ours, so it is not part of the default suite (nor of CI):
/// `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 xcodebuild test … -only-testing:DaythreadTests/TasksVoiceOverTests`. The order is
/// otherwise a hand check (VoiceOver on a row, its actions in the menu's order).
@MainActor
@Suite(.serialized) struct TasksVoiceOverTests {
  @Test(
    .enabled(
      if: ProcessInfo.processInfo.environment["TASKS_VOICEOVER_ORDER"] != nil,
      "only when asked: TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 with -only-testing:DaythreadTests/TasksVoiceOverTests"))
  func voiceover_is_handed_three_elements_and_the_menus_items_in_order() async throws {
    let accessibility = try AppAccessibility()
    let found = accessibility.isOn
    print("TasksVoiceOverTests: the app's accessibility read \(found) before")
    accessibility.set(true)
    defer {
      accessibility.set(found)
      print("TasksVoiceOverTests: the app's accessibility read \(accessibility.isOn) after, put back to \(found)")
    }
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

/// The app's accessibility read, and turned on or off as an assistive technology turns it on (the system's
/// `_AXSApplicationAccessibilityEnabled` and `_AXSApplicationAccessibilitySetEnabled`, read from `libAccessibility` at
/// run time): test code only.
@MainActor
private struct AppAccessibility {
  private typealias Read = @convention(c) () -> Bool
  private typealias Enable = @convention(c) (Bool) -> Void
  private let read: Read
  private let enable: Enable

  init() throws {
    let library = try #require(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW), "libAccessibility")
    let reader = try #require(dlsym(library, "_AXSApplicationAccessibilityEnabled"), "its reading")
    let switcher = try #require(dlsym(library, "_AXSApplicationAccessibilitySetEnabled"), "its switch")
    read = unsafeBitCast(reader, to: Read.self)
    enable = unsafeBitCast(switcher, to: Enable.self)
  }

  var isOn: Bool { read() }

  func set(_ on: Bool) { enable(on) }
}
