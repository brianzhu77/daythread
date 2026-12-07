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
  /// the button trait and its frame (VoiceOver's focus ring), once `count` are there; the app's accessibility on
  /// meanwhile, put back after.
  private func handed(
    _ taskId: String, count: Int, size: UIContentSizeCategory = .large, in world: Workspace? = nil
  ) async throws -> [(read: String, button: Bool, frame: CGRect)] {
    try await elements(of: taskId, count: count, size: size, in: world).map { ($0.read, $0.button, $0.frame) }
  }

  /// `handed`'s elements, each with its traits, in `world`'s `Today` (the Tasks world's by default).
  private func elements(
    of taskId: String, count: Int, size: UIContentSizeCategory = .large, in world: Workspace? = nil,
    view: TaskLists.View = .today
  ) async throws -> [(read: String, button: Bool, frame: CGRect, traits: UIAccessibilityTraits)] {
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
    let lists = try TasksFixtures.lists(view, in: world)
    list.apply(lists)
    window.layoutIfNeeded()
    let path = try #require(list.dataSource.indexPath(for: .row(try TasksFixtures.item(taskId, in: lists))))
    // At the largest size an `Open` row may stand below the window: brought into it, so its cell is drawn.
    list.collectionView.scrollToItem(at: path, at: .top, animated: false)
    window.layoutIfNeeded()
    var read: [(read: String, button: Bool, frame: CGRect, traits: UIAccessibilityTraits)] = []
    try await soon {
      guard let cell = list.collectionView.cellForItem(at: path) else { return false }
      read = accessibilityElements(in: cell).map { element in
        let actions = (element.accessibilityCustomActions ?? []).map(\.name).joined(separator: ";")
        return (
          "\(element.accessibilityLabel ?? "")=\(element.accessibilityValue ?? ""){\(actions)}",
          element.accessibilityTraits.contains(.button),
          element.accessibilityFrame,
          element.accessibilityTraits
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
        "Pack the bag={Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;Pick date…;Blocked by…;Repeat…}",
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
          + "Blocked by…;Repeat · Every week…}",
        "Repeats every week={}",
        "Actions for Take out the bins={}",
      ])
    #expect(binsElements.count == 4 && binsElements[2].button, "the mark has the button trait")
  }

  /// The words' element's frame, the area VoiceOver rings and finds by touch, holds the words drawn: SwiftUI frames
  /// it by its text (the padding around it is not in it, inside the element or out, measured in 1e.3a's fix wave), so
  /// a change that shrinks it below the text fails. The mark's own frame is at least 44 points tall at both sizes
  /// (parked item 23), beside `⋯` and under the words.
  @Test(arguments: [false, true])
  func the_words_element_holds_its_words_and_the_marks_target_is_44_tall(atTheLargestSize largest: Bool) async throws {
    let size: UIContentSizeCategory = largest ? .accessibilityExtraExtraExtraLarge : .large
    let body = UIFont.preferredFont(
      forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: size))
    // The words drawn at the body style in the element's width.
    func drawnHeight(_ words: String, width: CGFloat) -> CGFloat {
      (words as NSString).boundingRect(
        with: CGSize(width: width, height: .greatestFiniteMagnitude), options: .usesLineFragmentOrigin,
        attributes: [.font: body], context: nil
      ).height
    }

    let packElements = try await handed("pack", count: 3, size: size)
    // The element read is the words': its label starts with the row's title.
    #expect(packElements[1].read.hasPrefix("Pack the bag="), "\(size.rawValue): \(packElements[1].read)")
    let packWords = packElements[1].frame
    let packDrawn = drawnHeight("Pack the bag", width: packWords.width)
    print("TasksVoiceOverTests: \(size.rawValue) pack's words element \(packWords), the words drawn \(packDrawn) tall")
    // Half a point for the frame's rounding to the screen's pixels.
    #expect(
      packWords.height >= packDrawn - 0.5,
      "\(size.rawValue): pack's words element \(packWords.height) tall, the words drawn \(packDrawn)")

    let binsElements = try await handed("bins", count: 4, size: size)
    #expect(binsElements[1].read.hasPrefix("Take out the bins="), "\(size.rawValue): \(binsElements[1].read)")
    let binsWords = binsElements[1].frame
    let binsDrawn = drawnHeight("Take out the bins", width: binsWords.width)
    // The element read as the mark is the repeat mark: a button named for the repeat.
    #expect(
      binsElements[2].read == "Repeats every week={}" && binsElements[2].button,
      "\(size.rawValue): \(binsElements[2].read), a button \(binsElements[2].button)")
    let mark = binsElements[2].frame
    print(
      "TasksVoiceOverTests: \(size.rawValue) bins' words element \(binsWords), the words drawn \(binsDrawn) tall;"
        + " the mark \(mark)")
    #expect(
      binsWords.height >= binsDrawn - 0.5,
      "\(size.rawValue): bins' words element \(binsWords.height) tall, the words drawn \(binsDrawn)")
    #expect(mark.height >= 44, "\(size.rawValue): the mark's element \(mark.height) tall")
  }

  /// `body` run on `taskId`'s row in `view`'s list of the Tasks world with links, its elements walked once `count` are
  /// there, with the app's accessibility on meanwhile (put back after) and `state` set on the list first.
  private func withRow(
    _ taskId: String, count: Int, view: TaskLists.View = .today, size: UIContentSizeCategory = .large,
    state: TasksList.State = TasksList.State(),
    _ body: (TasksList, UICollectionViewCell, [NSObject]) throws -> Void
  ) async throws {
    let accessibility = try AppAccessibility()
    let found = accessibility.isOn
    accessibility.set(true)
    defer { accessibility.set(found) }
    let window = try testWindow(width: 402)
    defer { window.isHidden = true }
    window.traitOverrides.preferredContentSizeCategory = size
    let root = UIViewController()
    window.rootViewController = root
    window.makeKeyAndVisible()
    let list = TasksList()
    list.collectionView.frame = root.view.bounds
    root.view.addSubview(list.collectionView)
    let lists = try TasksFixtures.lists(view, in: try TasksFixtures.linkedWorkspace())
    list.apply(lists)
    list.state = state
    window.layoutIfNeeded()
    let path = try #require(list.dataSource.indexPath(for: .row(try TasksFixtures.item(taskId, in: lists))))
    list.collectionView.scrollToItem(at: path, at: .top, animated: false)
    window.layoutIfNeeded()
    var shownCell: UICollectionViewCell?
    var walked: [NSObject] = []
    try await soon {
      guard let cell = list.collectionView.cellForItem(at: path) else { return false }
      shownCell = cell
      walked = accessibilityElements(in: cell)
      return walked.count == count
    }
    try body(list, try #require(shownCell), walked)
  }

  /// The line's button activated as VoiceOver activates it: `onOpenLine` once, with the blocker's day and line.
  @Test func a_tap_on_the_line_opens_its_blockers_line() async throws {
    try await withRow("bank", count: 4) { list, _, walked in
      var opened: [(LocalDate, String)] = []
      list.onOpenLine = { opened.append(($0, $1)) }
      let line = walked[2]
      #expect(line.accessibilityLabel == "Blocked by Book the flights", "the element activated is the line")
      #expect(line.accessibilityActivate())
      #expect(opened.count == 1)
      #expect(opened.first?.0 == LocalDate("2026-11-27"))
      #expect(opened.first?.1 == "row-flights")
    }
  }

  /// Opening a line is not an action (§17.4): with an action out the line stays enabled while `⋯` is not.
  @Test func the_line_is_not_disabled_while_an_action_is_out() async throws {
    try await withRow("bank", count: 4, state: TasksList.State(actionsEnabled: false)) { _, _, walked in
      #expect(walked[2].accessibilityLabel == "Blocked by Book the flights")
      #expect(!walked[2].accessibilityTraits.contains(.notEnabled), "the line is enabled")
      #expect(walked[3].accessibilityLabel == "Actions for Call the bank")
      #expect(walked[3].accessibilityTraits.contains(.notEnabled), "`⋯` is held: the check would tell")
    }
  }

  /// Nor on a held row: with its tick held the line stays enabled while `⋯` is not.
  @Test func the_line_is_not_disabled_on_a_held_row() async throws {
    let bank = try TasksFixtures.listed("bank", in: try TasksFixtures.lists(.today, in: try TasksFixtures.linkedWorkspace()))
    try await withRow("bank", count: 4, state: TasksList.State(held: [bank.taskId: .done])) { _, _, walked in
      #expect(walked[2].accessibilityLabel == "Blocked by Book the flights")
      #expect(!walked[2].accessibilityTraits.contains(.notEnabled), "the line is enabled")
      #expect(walked[3].accessibilityLabel == "Actions for Call the bank")
      #expect(walked[3].accessibilityTraits.contains(.notEnabled), "`⋯` is held: the check would tell")
    }
  }

  /// The line's target (Questions 7): at least 44 points tall from the smallest size to the largest, for the button
  /// and for the menu.
  @Test(arguments: [
    UIContentSizeCategory.extraSmall, .large, .extraExtraExtraLarge, .accessibilityMedium,
    .accessibilityExtraExtraExtraLarge,
  ])
  func the_lines_target_is_44_tall(at size: UIContentSizeCategory) async throws {
    for (taskId, view, words) in [("bank", TaskLists.View.today, "Blocked by Book the flights"), ("bike", .open, "Blocked by 2")] {
      try await withRow(taskId, count: 4, view: view, size: size) { _, cell, walked in
        print(
          "TasksVoiceOverTests: \(size.rawValue) \(taskId)'s walk",
          walked.map { "\($0.accessibilityLabel ?? "") \($0.accessibilityFrame)" })
        #expect(walked[2].accessibilityLabel == words, "\(size.rawValue): the line third, after the words")
        let line = try #require(walked.first { $0.accessibilityLabel == words }, "\(size.rawValue): the line")
        let frame = line.accessibilityFrame
        let cellFrame = cell.convert(cell.bounds, to: nil)
        print("TasksVoiceOverTests: \(size.rawValue) \(taskId)'s line \(frame), its row \(cellFrame)")
        #expect(frame.height >= 44, "\(size.rawValue): \(taskId)'s line \(frame.height) tall")
      }
    }
  }

  /// The `Blocked by` line is its own element after the words (which no longer say it) and before `⋯`: a button for one
  /// blocker that opens, a pop-up button for several, static text for one that cannot open (§17.10, Questions 9). At
  /// the largest size too, where it stands under the words and above the tag's line.
  @Test(arguments: [false, true])
  func voiceover_is_handed_the_blocked_line_as_its_own_element(atTheLargestSize largest: Bool) async throws {
    let size: UIContentSizeCategory = largest ? .accessibilityExtraExtraExtraLarge : .large
    let world = try TasksFixtures.linkedWorkspace()
    let bankElements = try await elements(of: "bank", count: 4, size: size, in: world)
    print("TasksVoiceOverTests: \(size.rawValue) bank read \(bankElements)")
    #expect(
      bankElements.map(\.read) == [
        "Mark Call the bank done=not done{}",
        "Call the bank, Due today={Not today;Tomorrow · Fri 11/27;This weekend · Sat 11/28;Next week · Mon 11/30;"
          + "Pick date…;Blocked by 1…;Repeat…}",
        "Blocked by Book the flights={}",
        "Actions for Call the bank={}",
      ])
    #expect(bankElements.count == 4 && bankElements[2].button, "\(size.rawValue): the line has the button trait")

    let bikeElements = try await elements(of: "bike", count: 4, size: size, in: world, view: .open)
    print("TasksVoiceOverTests: \(size.rawValue) bike read \(bikeElements)")
    #expect(bikeElements.count == 4 && bikeElements[2].read == "Blocked by 2={}", "\(size.rawValue): \(bikeElements)")
    #expect(bikeElements.count == 4 && bikeElements[2].button, "\(size.rawValue): the menu's line is a button")

    let paintElements = try await elements(of: "paint", count: 4, size: size, in: world, view: .open)
    print("TasksVoiceOverTests: \(size.rawValue) paint read \(paintElements)")
    #expect(
      paintElements.count == 4 && paintElements[2].read == "Blocked by Buy paint={}", "\(size.rawValue): \(paintElements)")
    #expect(
      paintElements.count == 4 && paintElements[2].traits.contains(.staticText)
        && !paintElements[2].traits.contains(.button),
      "\(size.rawValue): the line that cannot open is words")

    // A row with both: the line before the repeat mark, though below the accessibility sizes the mark stands above it,
    // beside `⋯` (Questions 9).
    let both = try TasksFixtures.workspace(links: [(blocked: "bins", blocker: "flights")])
    let binsElements = try await elements(of: "bins", count: 5, size: size, in: both)
    print("TasksVoiceOverTests: \(size.rawValue) blocked bins read \(binsElements)")
    #expect(
      binsElements.map(\.read).map { $0.components(separatedBy: "=").first ?? $0 } == [
        "Mark Take out the bins done", "Take out the bins", "Blocked by Book the flights", "Repeats every week",
        "Actions for Take out the bins",
      ], "\(size.rawValue)")
  }
}
