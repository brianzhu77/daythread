#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// M4 (`native-phase-1.md` §18, plan 1e.3c Task 9): a day row with every element, on the simulator's screen in a
  /// window of its own, its VoiceOver elements read in the order VoiceOver reads them (the cell's
  /// `accessibilityElements`), each with its label, traits and frame (in the cell), printed and asserted. Run only when
  /// asked, as `TasksVoiceOverTests` is:
  /// `TEST_RUNNER_DAY_ROW_VOICEOVER_ORDER=1 xcodebuild test … -only-testing:DaythreadEditorTests/OnScreen/RowVoiceOverTests`.
  /// What VoiceOver itself says on a device is not measured here; that is his check (Task 10).
  private let today = "2026-11-26"
  private let tomorrow = "2026-11-27"

  extension OnScreen {
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAY_ROW_VOICEOVER_ORDER"] == "1",
        "only when asked: TEST_RUNNER_DAY_ROW_VOICEOVER_ORDER=1 with -only-testing:DaythreadEditorTests/OnScreen/RowVoiceOverTests"
      ))
    struct RowVoiceOverTests {
      /// `Read the lease`, a reference row on today's page: due tomorrow, weekly, blocked by `Buy paint`, whose line is
      /// on tomorrow's page (so the line is a control, D56), `Plan for today` shown.
      private func referenceRow(_ category: UIContentSizeCategory) throws -> Screen {
        let blocker = try makePage(
          [taskRow("e-paint", "k-paint", "Buy paint", role: "plan", planDate: tomorrow)], id: "day:\(tomorrow)",
          date: tomorrow, type: "daily")
        return try Screen.editing(
          [taskRow("ref", "k-ref", "Read the lease", role: "reference", planDate: nil)],
          tasks: [todo("k-ref", deadlineOn: tomorrow), todo("k-paint", title: "Buy paint")], height: 3000,
          category: category, today: today, pages: [blocker],
          rest: [("todoRepeats", .array([weekly("k-ref")])), ("links", .array([link("k-ref", "k-paint")]))])
      }

      /// An element's frame in the cell's space. A view's from its bounds; a part's from the frame VoiceOver reads,
      /// less the screen frame `convertToScreenCoordinates` gives the cell's origin. Measured: while VoiceOver is off
      /// that conversion leaves out the cell's place in its window (the parts' frames came back cell-relative, the
      /// views' converted to the window 65 points lower at the default size), so both are compared in the cell.
      private func cellFrame(_ element: AnyObject, in cell: TodoBlockCell) -> CGRect {
        if let view = element as? UIView { return view.convert(view.bounds, to: cell) }
        let origin = UIAccessibility.convertToScreenCoordinates(CGRect(x: 0, y: 0, width: 1, height: 1), in: cell)
        let frame = (element as? UIAccessibilityElement)?.accessibilityFrame ?? .null
        return frame.offsetBy(dx: -origin.minX, dy: -origin.minY)
      }

      private func describe(_ rect: CGRect) -> String {
        String(format: "(%.2f, %.2f, %.2f by %.2f)", rect.minX, rect.minY, rect.width, rect.height)
      }

      @Test(arguments: [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge])
      func a_reference_rows_elements_in_order_with_their_labels_and_frames(category: UIContentSizeCategory) throws {
        let screen = try referenceRow(category)
        let todoCell = try #require(try screen.cell(0) as? TodoBlockCell)
        let elements = (todoCell.accessibilityElements ?? []).map { $0 as AnyObject }
        try #require(elements.count == 6, "circle, words, marks, repeat, line, plan: \(elements)")
        let marksPart = try #require(elements[2] as? UIAccessibilityElement)
        let expected: [AnyObject] = [
          todoCell.circle, todoCell.line, marksPart, todoCell.repeatElement, todoCell.blockedElement, todoCell.planButton,
        ]
        #expect(zip(elements, expected).allSatisfy { $0 === $1 }, "the order: \(elements)")

        let names = ["circle", "words", "marks", "repeat", "line", "plan"]
        let frames = elements.map { cellFrame($0, in: todoCell) }
        for (index, element) in elements.enumerated() {
          let object = element as? NSObject
          let label = (element as? UIButton).flatMap { $0.configuration?.title ?? $0.currentTitle } ?? object?.accessibilityLabel
          print(
            "M4 \(category.rawValue) \(index + 1) \(names[index]): label \"\(label ?? "")\", traits \(object?.accessibilityTraits.rawValue ?? 0), frame in the cell \(describe(frames[index]))"
          )
          #expect(!frames[index].isEmpty, "\(names[index]) has a frame")
        }

        #expect(todoCell.circle.accessibilityLabel == "Complete Read the lease")
        #expect(todoCell.circle.accessibilityTraits.contains(.button))
        #expect(marksPart.accessibilityLabel == "Due tomorrow", "the marks say neither the repeat nor the line")
        #expect(todoCell.repeatElement.accessibilityLabel == "Repeats every week")
        #expect(todoCell.repeatElement.accessibilityTraits == .button)
        #expect(todoCell.blockedElement.accessibilityLabel == "Blocked by Buy paint")
        #expect(todoCell.blockedElement.accessibilityTraits == .button, "a line that opens is a button")
        // A button's own label is computed by UIKit only while VoiceOver runs (measured: empty here): its title is
        // what VoiceOver reads.
        #expect(todoCell.planButton.configuration?.title ?? todoCell.planButton.currentTitle == "Plan for today")

        // Where each is, in reading order: the circle before the words, the marks under the words, the repeat after
        // the date tag on the marks' first line, the line under them, and `Plan for today` beside the words at the
        // default size and under the marks from the accessibility sizes.
        // Each inside the cell, within 1: nothing is drawn, or read, outside the row it belongs to.
        let row = todoCell.bounds.insetBy(dx: -1, dy: -1)
        for (index, frame) in frames.enumerated() {
          #expect(row.contains(frame), "\(names[index]) \(describe(frame)) inside the cell \(describe(todoCell.bounds))")
        }
        let (circle, words, marks, repeatMark, line, plan) = (frames[0], frames[1], frames[2], frames[3], frames[4], frames[5])
        #expect(circle.maxX <= words.minX + 0.5, "the circle before the words")
        #expect(marks.minY >= words.maxY - 0.5, "the marks under the words")
        // The marks' element is framed on the marks' whole paragraph, the glyph included (measured), so the repeat lies
        // within it, after the tag's start; from the accessibility sizes the glyph wraps under the tag.
        #expect(marks.insetBy(dx: -1, dy: -1).contains(repeatMark), "the repeat within the marks' paragraph")
        #expect(repeatMark.minX > marks.minX || repeatMark.minY > marks.minY + 1, "the repeat after the tag")
        // Within 1: at axXXXLarge the paragraph's last line runs 0.51 past its pitch (the font's negative leading).
        #expect(line.minY >= max(marks.maxY, repeatMark.maxY) - 1, "the line under the marks")
        #expect(repeatMark.intersection(line).isNull || repeatMark.intersection(line).height <= 0.5, "the repeat off the line")
        if category.isAccessibilityCategory {
          #expect(plan.minY >= line.maxY - 0.5, "Plan for today under the line")
        } else {
          #expect(plan.minX >= words.maxX - 0.5, "Plan for today beside the words")
        }
        for (index, frame) in frames.enumerated() where index != 5 {
          let overlap = frame.intersection(plan)
          #expect(overlap.isNull || overlap.width < 0.01 || overlap.height < 0.01, "\(names[index]) clear of the plan button")
        }
      }

      /// At the largest size `Plan for today` stands under the line: a touch just under the line's element lands on
      /// the button, a touch just inside it on the line's control (the real-screen check the reviews asked for, made
      /// in a window on the simulator; 3749's seed has no reference row).
      @Test func a_touch_just_under_the_line_is_plan_for_today() throws {
        let screen = try referenceRow(.accessibilityExtraExtraExtraLarge)
        let todoCell = try #require(try screen.cell(0) as? TodoBlockCell)
        let origin = UIAccessibility.convertToScreenCoordinates(CGRect(x: 0, y: 0, width: 1, height: 1), in: todoCell)
        let line = todoCell.blockedElement.accessibilityFrame.offsetBy(dx: -origin.minX, dy: -origin.minY)
        let plan = todoCell.planButton.frame
        print("M4 the line \(describe(line)), Plan for today \(describe(plan)), in the cell")
        #expect(line.maxY <= plan.minY + 0.01, "the line's element ends at the button's top")
        let x = max(line.minX, plan.minX) + 10
        let under = todoCell.hitTest(CGPoint(x: x, y: plan.minY + 2), with: nil)
        #expect(under?.isDescendant(of: todoCell.planButton) == true, "just under the line: \(String(describing: under))")
        let inside = todoCell.hitTest(CGPoint(x: x, y: line.maxY - 2), with: nil)
        #expect(inside === todoCell.blockedControl, "just inside the line: \(String(describing: inside))")
      }
    }
  }

  private func todo(_ id: String, title: String = "A to-do", deadlineOn: String? = nil) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string(id)
    object["title"] = .string(title)
    object["status"] = .string("open")
    object["paused"] = .bool(false)
    object["deadlineOn"] = deadlineOn.map { .string($0) } ?? .null
    object["attentionOn"] = .null
    return .object(object)
  }

  private func taskRow(_ id: String, _ taskId: String, _ words: String, role: String, planDate: String?) -> Block {
    var props = JSONObject()
    props["taskId"] = .string(taskId)
    props["role"] = .string(role)
    if let planDate { props["planDate"] = .string(planDate) }
    return block(id, "task", props, text: words)
  }

  private func weekly(_ taskId: String) -> JSONValue {
    var object = JSONObject()
    object["id"] = .string("r-\(taskId)")
    object["taskId"] = .string(taskId)
    object["slot"] = .string(today)
    object["start"] = .string(today)
    object["every"] = .string("week")
    object["interval"] = .number("1")
    object["from"] = .string("schedule")
    return .object(object)
  }

  private func link(_ blocked: String, _ blocker: String) -> JSONValue {
    var object = JSONObject()
    object["blockedId"] = .string(blocked)
    object["blockerId"] = .string(blocker)
    return .object(object)
  }
#endif
