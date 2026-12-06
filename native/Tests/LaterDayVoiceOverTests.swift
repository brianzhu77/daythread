import DaythreadCore
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// Thursday, the day this test runs on, and the later day it opens.
private let thursday = LocalDate("2026-11-26")!
private let sunday = LocalDate("2026-11-29")!
/// Noon UTC on Thursday, Nov 26 2026.
private let thursdayNoon = Date(timeIntervalSince1970: 1_795_694_400)

/// `Planned or due this day` is a header for VoiceOver (§16.10), read from the strip in a window. SwiftUI builds a
/// hosted view's accessibility elements only while an assistive technology has turned the app's accessibility on, so
/// the test turns it on for itself and puts back the value it read first (`AppAccessibility`, as
/// `TasksVoiceOverTests`), and walks the strip's host view as VoiceOver walks a container.
///
/// Only when asked, with `TasksVoiceOverTests`' switch: the app's accessibility is a private symbol of the system,
/// possibly device-wide on the shared simulator: `TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 xcodebuild test …
/// -only-testing:DaythreadTests/LaterDayVoiceOverTests`. Otherwise a hand check with VoiceOver on.
@MainActor
@Suite(.serialized) struct LaterDayVoiceOverTests {
  @Test(
    .enabled(
      if: ProcessInfo.processInfo.environment["TASKS_VOICEOVER_ORDER"] == "1",
      "only when asked: TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 with -only-testing:DaythreadTests/LaterDayVoiceOverTests"))
  func planned_or_due_this_day_is_a_header() async throws {
    let accessibility = try AppAccessibility()
    let found = accessibility.isOn
    print("LaterDayVoiceOverTests: the app's accessibility read \(found) before")
    accessibility.set(true)
    defer {
      accessibility.set(found)
      print("LaterDayVoiceOverTests: the app's accessibility read \(accessibility.isOn) after, put back to \(found)")
    }
    let clock = Clock()
    clock.date = thursdayNoon
    let h = try await Harness(
      copy: try copy(pages: [page(thursday, [])], tasks: [task("ferns", "Water the ferns", due: sunday)]), clock: clock,
      sleep: neverEnding)
    let ui = try RowScreen(h.model, on: sunday)
    defer { ui.close() }
    var read: [(label: String, header: Bool)] = []
    try await soon {
      ui.drawn()
      read = Self.elements(in: ui.factsView).map {
        ($0.accessibilityLabel ?? "", $0.accessibilityTraits.contains(.header))
      }
      return read.contains { $0.label.lowercased() == "planned or due this day" }
    }
    print("LaterDayVoiceOverTests: the strip reads \(read)")
    let title = try #require(read.firstIndex { $0.label.lowercased() == "planned or due this day" }, "\(read)")
    #expect(read[title].header, "a header: \(read)")
    #expect(read.dropFirst(title + 1).first?.label == "Water the ferns, Due Sun", "its row next: \(read)")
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
