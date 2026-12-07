import DaythreadCore
import Darwin
import Testing
import UIKit

@testable import DaythreadUI

/// What a Tasks row hands VoiceOver (§15.4, D12, §17.10), read from the real row in a list in a window: the circle, the
/// words with the menu's items as custom actions in the menu's order, the repeat mark as a button when the row repeats,
/// and `⋯`. SwiftUI builds a hosted view's accessibility elements only while an assistive technology has turned the
/// app's accessibility on (without it the walk finds none, Task 7), so each test turns it on for itself, as UI
/// automation and VoiceOver do, then puts back the value it read first; and it walks the cell as VoiceOver walks a
/// container. The order pinned is what UIKit hands an assistive technology (`accessibilityCustomActions`), which SwiftUI
/// gives in the reverse of the declaration (Task 6): `TaskRowView` declares them reversed.
///
/// Only when asked: the switch is a private symbol of the system, possibly device-wide on the shared simulator, and a
/// later Xcode may change it with no change of ours, so it is not part of the default suite (nor of CI):
/// `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 xcodebuild test … -only-testing:DaythreadTests/TasksVoiceOverTests`. The order is
/// otherwise a hand check (VoiceOver on a row, its actions in the menu's order).
@MainActor
@Suite(
  .serialized,
  .enabled(
    if: ProcessInfo.processInfo.environment["TASKS_VOICEOVER_ORDER"] == "1",
    "only when asked: TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 with -only-testing:DaythreadTests/TasksVoiceOverTests"))
struct TasksVoiceOverTests {
  /// The elements VoiceOver is handed for `taskId`'s row in `Today`, each `label=value{actions}` with whether it has
  /// the button trait, once `count` are there; the app's accessibility on meanwhile, put back after.
  private func handed(
    _ taskId: String, count: Int, size: UIContentSizeCategory = .large
  ) async throws -> [(read: String, button: Bool)] {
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
    window.traitOverrides.preferredContentSizeCategory = size
    let root = UIViewController()
    window.rootViewController = root
    window.makeKeyAndVisible()
    let list = TasksList()
    list.collectionView.frame = root.view.bounds
    root.view.addSubview(list.collectionView)
    let lists = try TasksFixtures.lists(.today)
    list.apply(lists)
    window.layoutIfNeeded()
    let path = try #require(list.dataSource.indexPath(for: .row(try TasksFixtures.item(taskId, in: lists))))
    var read: [(read: String, button: Bool)] = []
    try await soon {
      guard let cell = list.collectionView.cellForItem(at: path) else { return false }
      read = accessibilityElements(in: cell).map { element in
        let actions = (element.accessibilityCustomActions ?? []).map(\.name).joined(separator: ";")
        return (
          "\(element.accessibilityLabel ?? "")=\(element.accessibilityValue ?? ""){\(actions)}",
          element.accessibilityTraits.contains(.button)
        )
      }
      return read.count == count
    }
    return read
  }

  @Test func voiceover_is_handed_three_elements_and_the_menus_items_in_order() async throws {
    let packElements = try await handed("pack", count: 3)
    #expect(
      packElements.map(\.read) == [
        "Mark Pack the bag done=not done{}",
        "Pack the bag={Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…;Repeat…}",
        "Actions for Pack the bag={}",
      ])
  }

  /// The mark is its own element, a button named for the repeat, between the words (which no longer say it) and `⋯`.
  /// At the largest text size too, where the mark is drawn under the words: still its own element, after them.
  @Test(arguments: [false, true])
  func voiceover_is_handed_the_repeat_mark_as_a_button(atTheLargestSize largest: Bool) async throws {
    let size: UIContentSizeCategory = largest ? .accessibilityExtraExtraExtraLarge : .large
    let binsElements = try await handed("bins", count: 4, size: size)
    print("TasksVoiceOverTests: \(size.rawValue) read \(binsElements)")
    #expect(
      binsElements.map(\.read) == [
        "Mark Take out the bins done=not done{}",
        "Take out the bins={Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…;"
          + "Repeat · Every week…}",
        "Repeats every week={}",
        "Actions for Take out the bins={}",
      ])
    #expect(binsElements.count == 4 && binsElements[2].button, "the mark has the button trait")
  }
}
