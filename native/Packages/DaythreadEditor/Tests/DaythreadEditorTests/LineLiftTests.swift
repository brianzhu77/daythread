#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Three bullets, `a`, `b`, `c`.
  private func threeBullets() -> [Block] {
    ["a", "b", "c"].map { block($0, "bulletListItem", text: $0) }
  }

  /// A heading `Good` with two lines under it, then a heading `Notes` with one.
  private func twoSections() -> [Block] {
    [
      block("h", "heading", ["level": .number("2")], text: "Good"), block("x", "paragraph", text: "x"),
      block("y", "paragraph", text: "y"), block("notes", "heading", ["level": .number("2")], text: "Notes"),
      block("z", "paragraph", text: "z"),
    ]
  }

  extension OnScreen {
    /// The lift (Task 6 of 1f.1): what a press on each kind of row holds, what the lift does to the page and the
    /// keyboard, and the drop at a finger's height. A hosted test has no drag session: the touch itself is
    /// `LinesUITests`'; these pin what a touch cannot isolate.
    @MainActor
    @Suite struct LineLiftTests {
      private func editing(_ blocks: [Block], tasks: [JSONValue] = []) throws -> Screen {
        try Screen.editing(blocks, tasks: tasks, width: 390, height: 844)
      }

      /// Where row `name` is listed (`guest:<id>` for a guest).
      private func indexPath(_ name: String, in screen: Screen) throws -> IndexPath {
        _ = screen.list
        let wanted: ListItem = name.hasPrefix("guest:") ? .guest(String(name.dropFirst(6))) : .line(name)
        let index = try #require(screen.controller.orderedItems.firstIndex(of: wanted), "\(name) is not listed")
        return IndexPath(item: index, section: 0)
      }

      /// A finger's place on row `name`, in the list's coordinates: its text view's centre, or its frame's centre for
      /// a row with no text view.
      private func point(on name: String, in screen: Screen) throws -> CGPoint {
        let rowCell = try screen.cell(try indexPath(name, in: screen).item)
        if let words = (rowCell as? LineBlockCell)?.line {
          return words.convert(CGPoint(x: words.bounds.midX, y: words.bounds.midY), to: screen.list)
        }
        return CGPoint(x: rowCell.frame.midX, y: rowCell.frame.midY)
      }

      /// What a press on row `name` holds.
      private func pressHolds(_ name: String, in screen: Screen) throws -> [String]? {
        screen.controller.heldForLift(
          at: try indexPath(name, in: screen), point: try point(on: name, in: screen))
      }

      private func alpha(of name: String, in screen: Screen) throws -> CGFloat {
        try screen.cell(try indexPath(name, in: screen).item).alpha
      }

      // MARK: what a press holds

      @Test func a_press_on_a_line_without_the_caret_holds_it() throws {
        let screen = try editing(threeBullets())
        try screen.focus(0)
        #expect(try pressHolds("b", in: screen) == ["b"])
      }

      /// Correction 3: in the caret's line the press is the text view's.
      @Test func a_press_in_the_caret_s_line_holds_nothing() throws {
        let screen = try editing(threeBullets())
        try screen.focus(1)
        #expect(try pressHolds("b", in: screen) == nil)
        #expect(try pressHolds("c", in: screen) == ["c"], "another line still lifts")
      }

      @Test func a_press_on_a_heading_holds_its_section() throws {
        let screen = try editing(twoSections())
        #expect(try pressHolds("h", in: screen) == ["h", "x", "y"])
      }

      @Test func a_press_on_a_nested_line_holds_it_alone() throws {
        let screen = try editing([
          block("p", "bulletListItem", text: "p", children: [block("p1", "bulletListItem", text: "p1")]),
          block("q", "bulletListItem", text: "q"),
        ])
        #expect(try pressHolds("p1", in: screen) == ["p1"])
        #expect(try pressHolds("p", in: screen) == ["p"], "its parent holds itself, p1 under it")
      }

      /// D92.
      @Test func a_press_on_a_guest_holds_nothing() throws {
        let screen = try editing(threeBullets())
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .after(lineID: "a"), kind: .line, words: "A guest", detail: "", spokenKind: "",
            actions: [])
        ])
        #expect(try pressHolds("guest:g1", in: screen) == nil)
        #expect(try pressHolds("b", in: screen) == ["b"])
      }

      /// Correction 1: a separator and a placeholder are blocks.
      @Test func a_press_on_a_separator_or_a_placeholder_holds_it() throws {
        let screen = try editing([
          block("a", "paragraph", text: "a"), block("div", "divider"), block("img", "image"),
          block("b", "paragraph", text: "b"),
        ])
        #expect(try pressHolds("div", in: screen) == ["div"])
        #expect(try pressHolds("img", in: screen) == ["img"])
      }

      /// D70: the circle keeps its menu; a press on the to-do's words lifts it.
      @Test func a_press_on_a_to_do_s_circle_holds_nothing() throws {
        let screen = try editing(
          [block("t", "task", ["taskId": .string("t1")], text: "Tick me"), block("a", "paragraph", text: "a")],
          tasks: [taskJSON("t1", status: "open")])
        let todoCell = try #require(
          try screen.cell(try indexPath("t", in: screen).item) as? TodoBlockCell, "t is no to-do row")
        let circle = todoCell.circle
        let centre = circle.convert(CGPoint(x: circle.bounds.midX, y: circle.bounds.midY), to: screen.list)
        #expect(screen.controller.heldForLift(at: try indexPath("t", in: screen), point: centre) == nil)
        #expect(try pressHolds("t", in: screen) == ["t"], "its words lift it")
      }

      /// Correction 8: rows `d` and `d#2` name an id the page repeats.
      @Test func a_press_on_a_repeated_id_s_rows_holds_nothing() throws {
        let screen = try editing([
          block("d", "paragraph", text: "d"), block("e", "paragraph", text: "e"), block("d", "paragraph", text: "d2"),
        ])
        #expect(screen.controller.orderedItems == [.line("d"), .line("e"), .line("d#2")])
        #expect(try pressHolds("d", in: screen) == nil)
        #expect(try pressHolds("d#2", in: screen) == nil)
        #expect(try pressHolds("e", in: screen) == ["e"])
      }

      @Test func a_page_only_shown_holds_nothing() throws {
        let screen = try editing(threeBullets())
        screen.controller.show(page: try makePage(threeBullets()), in: try makeWorkspace())
        #expect(try pressHolds("b", in: screen) == nil)
      }

      @Test func a_press_while_an_action_is_out_holds_nothing() throws {
        let screen = try editing(threeBullets())
        screen.controller.actingRow = "a"
        #expect(try pressHolds("b", in: screen) == nil)
        screen.controller.actingRow = nil
        #expect(try pressHolds("b", in: screen) == ["b"])
      }

      /// D76: the flag the Mac starts with false.
      @Test func on_the_mac_nothing_lifts() throws {
        let screen = try editing(threeBullets())
        #expect(screen.controller.dragsLines, "the simulator is no Mac")
        #expect(screen.list.dragInteractionEnabled, "installed on")
        screen.controller.dragsLines = false
        #expect(try pressHolds("b", in: screen) == nil)
        #expect(!screen.list.dragInteractionEnabled)
        screen.controller.dragsLines = true
        #expect(screen.list.dragInteractionEnabled)
        #expect(try pressHolds("b", in: screen) == ["b"])
      }

      /// D76: no line drag on the Mac, whether the app runs there as a Mac Catalyst app or as the iPhone app.
      @Test func lines_drag_only_off_the_mac() {
        #expect(DocumentViewController.dragsLinesByDefault(isMacCatalystApp: false, isiOSAppOnMac: false))
        #expect(!DocumentViewController.dragsLinesByDefault(isMacCatalystApp: true, isiOSAppOnMac: false))
        #expect(!DocumentViewController.dragsLinesByDefault(isMacCatalystApp: false, isiOSAppOnMac: true))
        #expect(!DocumentViewController.dragsLinesByDefault(isMacCatalystApp: true, isiOSAppOnMac: true))
      }

      // MARK: what the list takes as a drop

      /// Only the list's own lift is a drop: the drag session it lifted, whose one item holds what is held now.
      @Test func only_the_lists_own_lift_is_a_drop() {
        let lifted = NSObject()
        let other = NSObject()
        let holding = LineDrag.HeldLines(ids: ["b", "c"], lifted: .line("b"))
        #expect(LineDrag.isOwnLift(lifted, lifted: lifted, objects: [holding], held: ["b", "c"]))
        #expect(!LineDrag.isOwnLift(other, lifted: lifted, objects: [holding], held: ["b", "c"]), "another session")
        #expect(!LineDrag.isOwnLift(nil, lifted: lifted, objects: [holding], held: ["b", "c"]), "from another app")
        #expect(!LineDrag.isOwnLift(lifted, lifted: nil, objects: [holding], held: ["b", "c"]), "nothing lifted")
        #expect(!LineDrag.isOwnLift(lifted, lifted: lifted, objects: [holding], held: []), "nothing held")
        #expect(!LineDrag.isOwnLift(lifted, lifted: lifted, objects: [holding], held: ["b"]), "other lines held")
        #expect(!LineDrag.isOwnLift(lifted, lifted: lifted, objects: ["b"], held: ["b", "c"]), "not the list's item")
        #expect(!LineDrag.isOwnLift(lifted, lifted: lifted, objects: [holding, holding], held: ["b", "c"]), "two items")
      }

      // MARK: the lift

      @Test func the_lift_ends_editing() throws {
        let screen = try editing(threeBullets())
        try screen.focus(0)
        #expect(screen.holdsKeyboard)
        screen.controller.beginHold(["b"], lifting: .line("b"))
        #expect(!screen.holdsKeyboard)
        #expect(screen.controller.focusedLine == nil)
        #expect(screen.controller.heldIDs == ["b"])
      }

      /// Review Focus 2: his marked words are committed into the page at the lift, and reported.
      @Test func a_lift_while_he_composes_keeps_his_words() throws {
        let screen = try editing(threeBullets())
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        let line = try screen.focus(0)
        line.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(screen.controller.isComposing)
        screen.controller.beginHold(["b"], lifting: .line("b"))
        #expect(!screen.controller.isComposing)
        let last = try #require(reports.last, "the commit was reported")
        #expect(InlineContent(try #require(Document.blocks(last).first).content).plain == "ani")
        #expect(!screen.holdsKeyboard)
      }

      /// A lift while he composes, then the drop: the move is made over the page that holds his committed words
      /// (a composition left open would make `moveHeld` refuse it in silence).
      @Test func a_drop_after_a_lift_while_composing_moves_the_line() throws {
        let screen = try editing(threeBullets())
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        let line = try screen.focus(0)
        line.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        let holding = try #require(try pressHolds("c", in: screen))
        screen.controller.beginHold(holding, lifting: .line("c"))
        #expect(!screen.controller.isComposing)
        #expect(screen.controller.focusedLine == nil)
        #expect(!screen.holdsKeyboard)
        screen.list.layoutIfNeeded()
        let rowA = try #require(screen.list.layoutAttributesForItem(at: try indexPath("a", in: screen))).frame
        #expect(screen.controller.dropHeld(atY: rowA.minY + 5) != nil)
        #expect(try screen.words() == ["c", "ani", "b"])
        let saved = try #require(reports.last)
        #expect(Document.blocks(saved).map { InlineContent($0.content).plain } == ["c", "ani", "b"])
      }

      /// Question 13: the lifted row is the system's to dim; the other held rows are dimmed by the list.
      @Test func the_other_held_rows_are_dimmed_and_undimmed() throws {
        let screen = try editing(twoSections())
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        #expect(screen.controller.heldIDs == ["h", "x", "y"])
        for name in ["x", "y"] {
          // A view keeps its alpha as its layer's opacity, a `Float`.
          let dimmedAlpha = try alpha(of: name, in: screen)
          #expect(abs(dimmedAlpha - 0.35) < 0.001, "\(name) dimmed: \(dimmedAlpha)")
        }
        #expect(try alpha(of: "h", in: screen) == 1)
        #expect(try alpha(of: "notes", in: screen) == 1)
        #expect(try alpha(of: "z", in: screen) == 1)
        screen.controller.endHold()
        #expect(screen.controller.heldIDs.isEmpty)
        for name in ["h", "x", "y", "notes", "z"] {
          #expect(try alpha(of: name, in: screen) == 1, "\(name) undimmed")
        }
      }

      /// A cell the list reuses for the lifted row while the drag is out is not left dimmed by the row it showed.
      @Test func a_cell_reused_for_the_lifted_row_is_not_left_dimmed() throws {
        let screen = try editing(twoSections())
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        let dimmedCell = try screen.cell(try indexPath("x", in: screen).item)
        #expect(abs(dimmedCell.alpha - 0.35) < 0.001)
        let list = screen.list
        list.delegate?.collectionView?(list, willDisplay: dimmedCell, forItemAt: try indexPath("h", in: screen))
        #expect(dimmedCell.alpha == 1, "the lifted row's own look is the system's")
      }

      /// Correction 4: the web's drag chip, spoken.
      @Test func the_lift_speaks_the_held_words() throws {
        let screen = try editing(twoSections())
        var spoken: [String] = []
        screen.controller.announce = { spoken.append($0) }
        let holding = try #require(try pressHolds("h", in: screen))
        screen.controller.beginHold(holding, lifting: .line("h"))
        #expect(spoken == ["Good \u{00B7} 2 lines"])
      }

      /// Correction 14: the system posts the keyboard's hiding at the drag's start with no keyboard up; the list does
      /// not move for it.
      @Test func the_lift_moves_no_offset() throws {
        let screen = try editing((1...40).map { block("p\($0)", "paragraph", text: "Line \($0)") })
        let list = screen.list
        list.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
        list.layoutIfNeeded()
        #expect(!screen.holdsKeyboard)
        let before = list.contentOffset
        let lifted = try #require(list.indexPathsForVisibleItems.sorted().dropFirst(3).first)
        guard case .line(let id) = screen.controller.orderedItems[lifted.item] else {
          Issue.record("row \(lifted.item) is no line")
          return
        }
        screen.controller.beginHold([id], lifting: .line(id))
        NotificationCenter.default.post(
          name: UIResponder.keyboardWillHideNotification, object: nil,
          userInfo: [
            UIResponder.keyboardFrameBeginUserInfoKey: NSValue(cgRect: .zero),
            UIResponder.keyboardFrameEndUserInfoKey: NSValue(cgRect: .zero),
          ])
        #expect(screen.wait { screen.controller.heldIDs == [id] })
        _ = screen.wait(0.5) { false }
        list.layoutIfNeeded()
        #expect(list.contentOffset == before)
      }

      // MARK: the drop

      @Test func a_drop_at_a_finger_moves_the_line() throws {
        let screen = try editing(threeBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        let rowA = try #require(screen.list.layoutAttributesForItem(at: try indexPath("a", in: screen))).frame
        #expect(screen.controller.dropHeld(atY: rowA.minY + 5) != nil)
        #expect(try screen.words() == ["c", "a", "b"])
      }

      @Test func a_drop_with_nothing_held_moves_nothing() throws {
        let screen = try editing(threeBullets())
        let rowA = try #require(screen.list.layoutAttributesForItem(at: try indexPath("a", in: screen))).frame
        #expect(screen.controller.dropHeld(atY: rowA.minY + 5) == nil)
        #expect(try screen.words() == ["a", "b", "c"])
      }
    }
  }
#endif
