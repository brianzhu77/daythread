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

  /// The plain text `provider` gives, as a drop inside a text view reads it; nil when it gives none.
  @MainActor
  private func plainText(of provider: NSItemProvider) async -> String? {
    guard provider.canLoadObject(ofClass: NSString.self) else { return nil }
    return await withCheckedContinuation { continuation in
      _ = provider.loadObject(ofClass: NSString.self) { object, _ in
        continuation.resume(returning: (object as? NSString).map { $0 as String })
      }
    }
  }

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
        let selectionCarried = carried(callLine, NSRange(location: 0, length: 6), selected: true)
        #expect(
          selectionCarried.count == 1 && selectionCarried != suggestion,
          "his selection with its chip carries one item of its own: its stored words")
      }

      /// His selection holding a token is dragged as copy carries it (A1): one item, the range's stored words as plain
      /// text, so a drop puts the chip back as its words (`@…`), never as an attachment character a drop would clean
      /// away.
      @Test func a_dragged_selection_holding_a_chip_carries_its_stored_words() async throws {
        let screen = try Screen.editing([callRow], today: today)
        let callLine = try screen.line(0)
        let range = NSRange(location: 0, length: 6)
        let offered = [UIDragItem(itemProvider: NSItemProvider(object: "lifted" as NSString))]

        let items = callLine.dragItems(at: range, suggested: offered, selected: true)

        try #require(items.count == 1, "one item")
        #expect(items[0] !== offered[0], "not the system's suggestion")
        #expect(callLine.pasteboardWords(in: range) == "@Nov 27 3pm Call")
        #expect(await plainText(of: items[0].itemProvider) == "@Nov 27 3pm Call")
      }

      @Test func a_dragged_selection_holding_a_page_reference_carries_its_stored_words() async throws {
        let reference: JSONValue = .object([
          "type": .string("pageRef"), "props": .object(["pageId": .string("p-elsewhere")]),
        ])
        let screen = try Screen.editing(
          [Block(id: "b", type: "paragraph", content: .array([reference, run(" and words")]))], today: today)
        let referenceLine = try screen.line(0)
        let range = NSRange(location: 0, length: 4)
        let offered = [UIDragItem(itemProvider: NSItemProvider(object: "lifted" as NSString))]

        let items = referenceLine.dragItems(at: range, suggested: offered, selected: true)

        try #require(items.count == 1, "one item")
        #expect(items[0] !== offered[0], "not the system's suggestion")
        #expect(await plainText(of: items[0].itemProvider) == "Untitled and")
      }

      @Test func a_dragged_selection_of_words_carries_what_the_system_suggests() throws {
        let screen = try Screen.editing([callRow], today: today)
        let callLine = try screen.line(0)
        let offered = [UIDragItem(itemProvider: NSItemProvider(object: "lifted" as NSString))]

        let items = callLine.dragItems(at: NSRange(location: 2, length: 4), suggested: offered, selected: true)

        #expect(items.map(ObjectIdentifier.init) == offered.map(ObjectIdentifier.init))
      }

      @Test func a_drag_begun_on_a_chip_outside_a_selection_still_carries_nothing() throws {
        let screen = try Screen.editing([callRow], today: today)
        let callLine = try screen.line(0)
        let offered = [UIDragItem(itemProvider: NSItemProvider(object: "lifted" as NSString))]

        #expect(callLine.dragItems(at: NSRange(location: 0, length: 6), suggested: offered, selected: false).isEmpty)
      }

      /// A chip of the day the page shows gives VoiceOver no action (A3): its tap does nothing there (Ruling 1). The
      /// other days stay, in order, after the row's own.
      @Test func a_chip_of_the_page_s_day_gives_no_voiceover_action() throws {
        let todoRow = Block(
          id: "r", type: "task",
          props: ["taskId": .string("k-r"), "role": .string("plan"), "planDate": .string(today)],
          content: .array([
            run("Pay "), chipItem("2026-11-27"), chipItem(today, at: "09:30"), chipItem("2026-11-28"),
          ]))
        let screen = try Screen.editing(
          [todoRow, Block(id: "s", type: "paragraph", content: .array([run("Standup "), chipItem(today, at: "09:30")]))],
          tasks: [taskJSON("k-r", status: "open")], today: today)
        let todoCell = try #require(try screen.cell(0) as? TodoBlockCell)
        let rowActions = (todoCell.circle.menu?.children ?? []).flatMap { ($0 as? UIMenu)?.children ?? [$0] }
          .map(\.title)
        try #require(!rowActions.isEmpty, "the to-do has actions of its own")

        #expect(todoCell.line.accessibilityCustomActions?.map(\.name) == rowActions + ["Fri, Nov 27", "Sat, Nov 28"])
        #expect(try screen.line(1).accessibilityCustomActions?.isEmpty != false, "Standup's line lists none")
      }

      @Test func on_a_page_with_no_date_today_s_chip_keeps_its_action() throws {
        let controller = DocumentViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        let page = try makePage([Block(id: "s", type: "paragraph", content: .array([chipItem(today), run(" Lunch")]))])
        controller.today = LocalDate(today)
        controller.edit(page: page, in: try makeWorkspace(pages: [page]))
        let screen = Screen(window: window, controller: controller)

        #expect(try screen.line(0).accessibilityCustomActions?.map(\.name) == ["Thu, Nov 26"])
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
