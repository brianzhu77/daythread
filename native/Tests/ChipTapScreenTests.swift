import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

/// Thursday, the day these tests run on, the day before and the day after.
private let today = LocalDate("2026-11-26")!
private let yesterday = LocalDate("2026-11-25")!
private let tomorrow = LocalDate("2026-11-27")!

/// Noon UTC on Thursday, Nov 26 2026.
@MainActor
private func thursday() -> Clock {
  let clock = Clock()
  clock.date = Date(timeIntervalSince1970: 1_795_694_400)
  return clock
}

private func type(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

/// A paragraph that starts with the chip `chipJSON`, then `words`.
private func lineWithChip(_ id: String, _ chipJSON: String, _ words: String) -> String {
  #"{"id":"\#(id)","type":"paragraph","props":{},"content":[\#(chipJSON),{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
}

/// Today's page: `Walk` (or `walk`'s words), a chip on Friday at 3 PM ` Call Sam`, a chip on today at 9:30 AM
/// ` Standup`, and the to-do `Water the plants`. Yesterday's: a chip on today ` Lunch`.
private func todayLines(walk: String = "Walk") -> [String] {
  [
    line("walk", walk), lineWithChip("call", chip("e-call", on: tomorrow, at: "15:00"), " Call Sam"),
    lineWithChip("standup", chip("e-standup", on: today, at: "09:30"), " Standup"),
    row("r1", "water", "Water the plants"),
  ]
}

private func chipWorld() throws -> Workspace {
  try copy(
    pages: [page(today, todayLines()), page(yesterday, [lineWithChip("lunch", chip("e-lunch", on: today), " Lunch")])],
    tasks: [task("water", "Water the plants")])
}

/// A chip's pill opens its day on the day screen (`onDateTapped`, `dateTapped`), as a blocker's line opens one: his
/// composition committed and the keyboard put away first; nothing for the day shown (Ruling 1), while an action is out
/// or under a sheet (Ruling 5). The pill's action is reached through the list (`chipAction(in:at:)`) and run, as the
/// text view runs it on a tap; VoiceOver's action on the line opens the same.
@MainActor
@Suite(.serialized) struct ChipTapScreenTests {
  private func harness() async throws -> Harness {
    try await Harness(copy: try chipWorld(), clock: thursday(), sleep: neverEnding)
  }

  /// Lets the run loop turn, so the strip's height reaches the list, then lays the screen out.
  private func settled(_ day: RowScreen) async throws {
    day.drawn()
    try await turns()
    day.drawn()
  }

  /// The line whose words end with `ending` (a chip's line reads its attachment's character first).
  private func lineEnding(_ ending: String, in day: RowScreen) throws -> LineTextView {
    try #require(day.lines.first { $0.text.hasSuffix(ending) } as? LineTextView, "no line ends with \"\(ending)\"")
  }

  /// The pill's action of the line ending with `ending`, as a tap on its first character runs it.
  private func tapPill(_ ending: String, in day: RowScreen) throws {
    let chipped = try lineEnding(ending, in: day)
    let action = try #require(day.editor.chipAction(in: chipped, at: NSRange(location: 0, length: 1)))
    action.performWithSender(nil, target: nil)
  }

  /// Puts the caret at the end of `Walk`.
  private func caretInWalk(_ day: RowScreen) throws -> UITextView {
    let walkLine = try day.line("Walk")
    #expect(walkLine.becomeFirstResponder())
    walkLine.selectedRange = NSRange(location: (walkLine.text as NSString).length, length: 0)
    return walkLine
  }

  /// The documents of every `save-editor` sent so far.
  private func savedDocuments(_ h: Harness) async -> [String?] {
    await h.server.sent.filter { type(of: $0) == "save-editor" }.map { $0.objectValue?["document"]?.stringValue }
  }

  @Test func a_chip_opens_its_day() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let walkLine = try caretInWalk(day)
    try await soon { walkLine.isFirstResponder }

    try tapPill(" Call Sam", in: day)

    try await soon { day.screen.date == tomorrow }
    day.drawn()
    let heading = DayHeading(for: tomorrow, today: today)
    #expect(heading.relative == .tomorrow)
    #expect(day.screen.headerView.titleButton.accessibilityLabel == heading.accessibilityLabel)
    #expect(!day.editor.lineHasKeyboard, "no keyboard")
    #expect(!walkLine.isFirstResponder)
    day.close()
  }

  @Test func a_chip_of_the_day_shown_opens_nothing() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let walkLine = try caretInWalk(day)
    try await soon { walkLine.isFirstResponder }

    try tapPill(" Standup", in: day)
    try await turns()

    #expect(day.screen.date == today)
    #expect(day.screen.shownDate == nil)
    #expect(walkLine.isFirstResponder, "the caret stays in Walk")
    #expect(walkLine.selectedRange == NSRange(location: 4, length: 0))
    day.close()
  }

  @Test func a_tap_while_he_composes_keeps_his_words() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [page(today, todayLines(walk: "Walk今"))]))])
    let walkLine = try caretInWalk(day)
    walkLine.setMarkedText("今", selectedRange: NSRange(location: 1, length: 0))
    #expect(walkLine.markedTextRange != nil)

    try tapPill(" Call Sam", in: day)

    try await eventually { await savedDocuments(h).contains { words(of: $0).contains("Walk今") } }
    try await soon { day.screen.date == tomorrow }
    #expect(walkLine.markedTextRange == nil)
    day.close()
  }

  @Test func a_chip_opens_nothing_while_an_action_is_out() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    await h.server.hold()
    try day.swipe("Water the plants", "Tomorrow")
    try await eventually { await h.server.waitingCalls > 0 }
    try #require(await h.server.waitingCalls > 0, "no row action waits at the server")
    #expect(h.model.actionIsOut)

    try tapPill(" Call Sam", in: day)
    try await turns()
    #expect(day.screen.date == today)

    // The action answered: its notice comes, and the day is still today.
    let operationId = try #require(await h.server.operationIds.last)
    await h.server.add([applied(try changes(from: 1, to: 2, undo: operationId))])
    await h.server.release()
    try await soon { day.notice != nil }
    #expect(day.notice?.undoing == operationId)
    #expect(day.screen.date == today)
    day.close()
  }

  @Test func a_chip_opens_nothing_under_a_sheet() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    day.screen.headerView.titleButton.sendActions(for: .primaryActionTriggered)
    try await soon {
      guard let presented = day.screen.presentedViewController else { return false }
      return !presented.isBeingPresented && presented.viewIfLoaded?.window != nil
    }
    #expect(day.screen.presentedViewController is DayPickerViewController)

    try tapPill(" Call Sam", in: day)
    try await turns()

    #expect(day.screen.date == today)
    #expect(day.screen.presentedViewController is DayPickerViewController, "the picker stays up")
    day.close()
  }

  @Test func today_s_chip_on_another_day_follows_today() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model, on: yesterday)
    try await settled(day)
    #expect(day.screen.shownDate == yesterday)

    try tapPill(" Lunch", in: day)

    try await soon { day.screen.date == today }
    #expect(day.screen.shownDate == nil, "today, followed from then on")
    day.close()
  }

  /// A3: every chip action VoiceOver lists on today's page, activated, opens another day: none is dead. `Standup`'s
  /// chip is today's, so its line lists none. (The to-do's line holds no chip; its actions are the row's own.)
  @Test func every_listed_chip_action_opens_another_day() async throws {
    var listed: [(ending: String, name: String)] = []
    do {
      let h = try await harness()
      let day = try RowScreen(h.model)
      try await settled(day)
      for ending in ["Walk", " Call Sam", " Standup"] {
        let chipped = try lineEnding(ending, in: day)
        listed += (chipped.accessibilityCustomActions ?? []).map { (ending, $0.name) }
      }
      let standupLine = try lineEnding(" Standup", in: day)
      #expect(standupLine.accessibilityCustomActions?.isEmpty != false, "today's chip lists no action on today's page")
      day.close()
    }
    #expect(listed.map(\.name) == ["Fri, Nov 27"])

    for (ending, name) in listed {
      let h = try await harness()
      let day = try RowScreen(h.model)
      try await settled(day)
      let listedAction = try #require(
        try lineEnding(ending, in: day).accessibilityCustomActions?.first { $0.name == name })
      #expect(listedAction.actionHandler?(listedAction) == true)
      try await soon { day.screen.date != today }
      #expect(day.screen.date != today, "\(name) on \(ending)'s line opened another day")
      day.close()
    }
  }

  @Test func voiceover_s_action_opens_the_chip_s_day() async throws {
    let h = try await harness()
    let day = try RowScreen(h.model)
    try await settled(day)
    let callLine = try lineEnding(" Call Sam", in: day)
    let action = try #require(callLine.accessibilityCustomActions?.first { $0.name == "Fri, Nov 27" })

    #expect(action.actionHandler?(action) == true)

    try await soon { day.screen.date == tomorrow }
    day.close()
  }
}
