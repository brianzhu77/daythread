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

/// What VoiceOver hears of the strip's group labels (§16.10), read from the strip in a window. SwiftUI builds a hosted
/// view's accessibility elements only while an assistive technology has turned the app's accessibility on, so each
/// test turns it on for itself and puts back the value it read first (`AppAccessibility`, as `TasksVoiceOverTests`),
/// and walks the strip's host view as VoiceOver walks a container (`accessibilityElements(in:)`).
///
/// These pin the outcome, what VoiceOver hears, not where it comes from: the system's `GroupBox` hands its label as a
/// header with or without the view's own `.isHeader` (measured: the modifier removed, the label still read as a header),
/// so no test here can see that modifier.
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
    let read = try await strip(on: sunday, saying: "planned or due this day")
    let title = try #require(read.firstIndex { $0.label.lowercased() == "planned or due this day" }, "\(read)")
    #expect(read[title].header, "a header: \(read)")
    #expect(read.dropFirst(title + 1).first?.label == "Water the ferns, Due Sun", "its row next: \(read)")
  }

  /// What `Due soon`'s label is handed, read as it is (its drawing is not this task's to change).
  @Test(
    .enabled(
      if: ProcessInfo.processInfo.environment["TASKS_VOICEOVER_ORDER"] == "1",
      "only when asked: TEST_RUNNER_TASKS_VOICEOVER_ORDER=1 with -only-testing:DaythreadTests/LaterDayVoiceOverTests"))
  func due_soons_label_as_voiceover_hears_it() async throws {
    let read = try await strip(on: thursday, saying: "due soon")
    let title = try #require(read.firstIndex { $0.label.lowercased() == "due soon" }, "\(read)")
    #expect(read[title].header, "the GroupBox's label is a header: \(read)")
  }

  /// The strip's elements on `day` (Thursday's world: `ferns` due Sunday, `taxes` due Thursday), once one of them reads
  /// `label`, case-blind; the app's accessibility turned on for the read and put back.
  private func strip(on day: LocalDate, saying label: String) async throws -> [(label: String, header: Bool)] {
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
    let tasks = [task("ferns", "Water the ferns", due: sunday), task("taxes", "File the taxes", due: thursday)]
    let h = try await Harness(
      copy: try copy(pages: [page(thursday, [])], tasks: tasks), clock: clock, sleep: neverEnding)
    let ui = try RowScreen(h.model, on: day)
    defer { ui.close() }
    var read: [(label: String, header: Bool)] = []
    try await soon {
      ui.drawn()
      read = accessibilityElements(in: ui.factsView).map {
        ($0.accessibilityLabel ?? "", $0.accessibilityTraits.contains(.header))
      }
      return read.contains { $0.label.lowercased() == label }
    }
    print("LaterDayVoiceOverTests: the strip on \(day.value) reads \(read)")
    return read
  }
}
