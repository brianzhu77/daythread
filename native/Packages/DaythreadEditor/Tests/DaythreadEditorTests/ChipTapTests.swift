#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  private let today = "2026-11-26"
  private let friday = LocalDate("2026-11-27")!
  private let saturday = LocalDate("2026-11-28")!

  /// A `@date` chip on `date`, at `time` when given.
  private func chipItem(_ date: String, at time: String? = nil) -> JSONValue {
    var props: JSONObject = ["eventId": .string("e-\(date)"), "date": .string(date)]
    if let time { props["time"] = .string(time) }
    return .object(["type": .string("dateMention"), "props": .object(props)])
  }

  /// `a`: a chip on Friday at 3 PM, then ` Call Sam`.
  private let callRow = Block(
    id: "a", type: "paragraph", content: .array([chipItem("2026-11-27", at: "15:00"), run(" Call Sam")]))

  /// `r`: a to-do planned today, `Pay ` and chips on Friday, Saturday and Friday again.
  private let payRow = Block(
    id: "r", type: "task",
    props: ["taskId": .string("k-r"), "role": .string("plan"), "planDate": .string(today)],
    content: .array([run("Pay "), chipItem("2026-11-27"), chipItem("2026-11-28"), chipItem("2026-11-27", at: "09:00")]))

  /// The days the list asked for (`onDateTapped`), in order.
  @MainActor
  private final class AskedDays {
    var days: [LocalDate] = []

    init(_ controller: DocumentViewController) {
      controller.onDateTapped = { [weak self] day in self?.days.append(day) }
    }
  }

  extension OnScreen {
    /// A chip's pill and VoiceOver's action on its line ask for the chip's day (`onDateTapped`): the action a tap on the
    /// pill runs (`chipAction(in:at:)`, what `textView(_:primaryActionFor:defaultAction:)` answers), and one custom
    /// action per day the line's chips name, after the row's own (Ruling 2).
    @MainActor
    @Suite struct ChipTapTests {
      private func chipsPage() throws -> Screen {
        try Screen.editing(
          [callRow, block("b", "paragraph", text: "plain"), payRow], tasks: [taskJSON("k-r", status: "open")],
          today: today)
      }

      @Test func a_chip_s_action_asks_for_its_day_and_moves_no_caret() throws {
        let screen = try chipsPage()
        let asked = AskedDays(screen.controller)
        let plain = try screen.focus(1, at: 1)
        let callLine = try screen.line(0)

        let action = try #require(screen.controller.chipAction(in: callLine, at: NSRange(location: 0, length: 1)))
        action.performWithSender(nil, target: nil)

        #expect(asked.days == [friday])
        #expect(plain.isFirstResponder, "b still holds the keyboard")
        #expect(plain.selectedRange == NSRange(location: 1, length: 0))
        #expect(!callLine.isFirstResponder)
      }

      @Test func making_the_action_asks_for_nothing() throws {
        let screen = try chipsPage()
        let asked = AskedDays(screen.controller)
        let callLine = try screen.line(0)
        for _ in 0..<3 {
          #expect(screen.controller.chipAction(in: callLine, at: NSRange(location: 0, length: 1)) != nil)
        }
        #expect(asked.days.isEmpty)
      }

      @Test func a_page_reference_is_no_chip() throws {
        let reference: JSONValue = .object([
          "type": .string("pageRef"), "props": .object(["pageId": .string("p-elsewhere")]),
        ])
        let screen = try Screen.editing(
          [Block(id: "a", type: "paragraph", content: .array([reference, run(" and words")]))], today: today)
        let referenceLine = try screen.line(0)
        #expect(referenceLine.attributedText.attribute(.attachment, at: 0, effectiveRange: nil) != nil, "a token")

        #expect(screen.controller.chipAction(in: referenceLine, at: NSRange(location: 0, length: 1)) == nil)
        #expect(screen.controller.chipAction(in: referenceLine, at: NSRange(location: 2, length: 1)) == nil)
      }

      @Test func each_chip_day_is_one_voiceover_action_after_the_row_s_own() throws {
        let screen = try chipsPage()
        let asked = AskedDays(screen.controller)
        let todoCell = try #require(try screen.cell(2) as? TodoBlockCell)
        let rowActions = (todoCell.circle.menu?.children ?? []).flatMap { ($0 as? UIMenu)?.children ?? [$0] }
          .map(\.title)
        try #require(!rowActions.isEmpty, "the to-do has actions of its own")

        let actions = todoCell.line.accessibilityCustomActions ?? []
        #expect(actions.map(\.name) == rowActions + ["Fri, Nov 27", "Sat, Nov 28"])

        let saturdayAction = try #require(actions.first { $0.name == "Sat, Nov 28" })
        #expect(saturdayAction.actionHandler?(saturdayAction) == true)
        #expect(asked.days == [saturday])
      }

      @Test func a_keystroke_makes_no_new_chip_actions() throws {
        let screen = try chipsPage()
        let callLine = try screen.focus(0)
        let made = callLine.chipActionsMade
        #expect(callLine.accessibilityCustomActions?.map(\.name) == ["Fri, Nov 27"])

        for _ in 0..<3 { callLine.insertText("x") }
        #expect(try screen.words()[0].hasSuffix("Call Samxxx"))
        #expect(callLine.chipActionsMade == made, "typing beside a chip makes no action")

        callLine.selectedRange = NSRange(location: 1, length: 0)
        callLine.deleteBackward()
        #expect(try screen.words()[0] == " Call Samxxx", "the chip deleted")
        #expect(callLine.chipActionsMade == made + 1, "the actions made again")
        #expect(callLine.chipDays.isEmpty)
        #expect(callLine.accessibilityCustomActions?.isEmpty != false, "none left")
      }

      /// A drag that begins on a pill lifts nothing of the text view's own (fix 1): the line's drag delegate answers no
      /// items for a chip's character; a page reference's token, plain words and his selection (chips and all) keep the
      /// system's suggestion.
      @Test func a_pill_starts_no_drag_of_its_own() throws {
        let reference: JSONValue = .object([
          "type": .string("pageRef"), "props": .object(["pageId": .string("p-elsewhere")]),
        ])
        let screen = try Screen.editing(
          [callRow, Block(id: "b", type: "paragraph", content: .array([reference, run(" and words")]))], today: today)
        let callLine = try screen.line(0)
        let referenceLine = try screen.line(1)
        let offered = [UIDragItem(itemProvider: NSItemProvider(object: "lifted" as NSString))]
        func carried(_ line: LineTextView, _ range: NSRange, selected: Bool = false) -> [ObjectIdentifier] {
          line.dragItems(at: range, suggested: offered, selected: selected).map(ObjectIdentifier.init)
        }
        let suggestion = offered.map(ObjectIdentifier.init)

        #expect(callLine.textDragDelegate === callLine, "the line answers its own drags")
        #expect(carried(callLine, NSRange(location: 0, length: 1)).isEmpty, "the pill lifts nothing")
        #expect(carried(referenceLine, NSRange(location: 0, length: 1)) == suggestion, "a token lifts as before")
        #expect(carried(callLine, NSRange(location: 2, length: 4)) == suggestion, "words lift as before")
        #expect(
          carried(callLine, NSRange(location: 0, length: 6), selected: true) == suggestion,
          "his selection is his to drag, its chip with it")
      }

      @Test func on_a_page_only_shown_voiceover_s_action_still_asks() throws {
        let controller = DocumentViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        let page = try makePage([callRow], id: "day:\(today)", date: today, type: "daily")
        controller.today = LocalDate(today)
        controller.show(page: page, in: try makeWorkspace(pages: [page]))
        let screen = Screen(window: window, controller: controller)
        let asked = AskedDays(controller)
        let shownLine = try screen.line(0)
        #expect(!shownLine.isEditable, "a page only shown")

        let action = try #require(shownLine.accessibilityCustomActions?.first { $0.name == "Fri, Nov 27" })
        #expect(action.actionHandler?(action) == true)
        #expect(asked.days == [friday])
      }
    }
  }
#endif
