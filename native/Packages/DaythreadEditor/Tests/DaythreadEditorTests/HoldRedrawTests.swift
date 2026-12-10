#if canImport(UIKit)
  import DaythreadCore
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// Bullets `a` to `e`.
  private func fiveBullets() -> [Block] {
    ["a", "b", "c", "d", "e"].map { block($0, "bulletListItem", text: "Bullet \($0)") }
  }

  /// A heading `Good` with `x` and `y` under it, then a heading `Notes` with `z`.
  private func twoSections() -> [Block] {
    [
      block("h", "heading", ["level": .number("2")], text: "Good"), block("x", "paragraph", text: "x"),
      block("y", "paragraph", text: "y"), block("notes", "heading", ["level": .number("2")], text: "Notes"),
      block("z", "paragraph", text: "z"),
    ]
  }

  /// A long page whose rows differ in height: every third line runs over several lines at 390 points.
  private func longPage() -> [Block] {
    let long = String(repeating: "A line that wraps over several lines of the page ", count: 6)
    return (0..<300).map { block("l\($0)", "paragraph", text: $0 % 3 == 0 ? "\($0) \(long)" : "Line \($0)") }
  }

  extension OnScreen {
    /// The rows' frames read while a line is held, and the rules for a redraw arriving mid-drag (Task 8 of 1f.1, D93,
    /// Review Focus 4): the landing is always read from the rows as the layout has them now.
    @MainActor
    @Suite struct HoldRedrawTests {
      private func editing(_ blocks: [Block]) throws -> Screen {
        try Screen.editing(blocks, width: 390, height: 844)
      }

      private func frameOf(_ id: String, in screen: Screen) throws -> CGRect {
        let list = screen.list
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)), "\(id) is not listed")
        return try #require(list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame)
      }

      private func upperHalf(of frame: CGRect) -> CGFloat { frame.midY - 5 }

      private func document(_ blocks: [Block]) -> String { Document.write(blocks) }

      /// Whether two heights are within half a pixel: the drop line is put on the screen's pixel grid.
      private func onePixel(_ drawn: CGFloat, _ expected: CGFloat, in screen: Screen) -> Bool {
        abs(drawn - expected) <= 0.5 / max(screen.list.traitCollection.displayScale, 1) + 0.0001
      }

      /// The section 19 cache is not built (the controller's ruling): each landing reads the rows as laid out now.
      @Test func each_landing_reads_the_rows_as_laid_out_now() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        let b = try frameOf("b", in: screen)
        let read = screen.controller.landingRowsRead
        for _ in 0..<5 {
          let landed = screen.controller.landing(atY: upperHalf(of: b))
          #expect(landed?.target == MoveTarget(id: "b", place: .before))
          #expect(landed?.lineY == Double(b.minY))
        }
        #expect(screen.controller.landingRowsRead == read + 5)
      }

      @Test func a_redraw_during_a_hold_lands_on_the_new_rows() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        let a = try frameOf("a", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: a))?.target == MoveTarget(id: "a", place: .before))
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: "Bullet n")] + fiveBullets()),
          in: try makeWorkspace())
        let n = try frameOf("n", in: screen)
        let landed = screen.controller.landing(atY: upperHalf(of: n))
        #expect(landed?.target == MoveTarget(id: "n", place: .before))
        #expect(landed?.lineY == Double(n.minY))
      }

      @Test func after_the_resign_s_draw_the_line_it_took_out_is_no_landing() throws {
        let screen = try editing(
          ["a", "b", "c", "d"].map { block($0, "bulletListItem", text: "Bullet \($0)") } + [
            block("e", "paragraph"), block("f", "paragraph", text: "f"),
          ])
        try screen.focus(try #require(screen.controller.orderedItems.firstIndex(of: .line("e"))))
        screen.controller.setGuestRows([
          GuestRow(
            id: "g1", place: .replacing(lineID: "e"), kind: .line, words: "A guest", detail: "", spokenKind: "",
            actions: [])
        ])
        #expect(screen.controller.orderedItems.contains(.line("e")), "the caret's line is listed")
        let hiding = screen.controller.deferredHidingDraws
        screen.controller.beginHold(["b"], lifting: .line("b"))
        let e = try frameOf("e", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: e))?.target == MoveTarget(id: "e", place: .before))
        #expect(screen.wait { screen.controller.deferredHidingDraws == hiding + 1 })
        #expect(!screen.controller.orderedItems.contains(.line("e")), "the guest is in e's place now")
        let landed = try #require(screen.controller.landing(atY: upperHalf(of: e)))
        #expect(landed.target.id != "e")
        #expect(!screen.controller.landingRows(holding: ["b"]).rows.contains { $0.id == "e" })
      }

      /// D93: a held line removed by a sync while it is held: the drop is refused in silence, and when the drag ends
      /// nothing is left dimmed or drawn.
      @Test func a_drop_after_its_held_line_went_saves_nothing() throws {
        let screen = try editing(fiveBullets())
        var reports = 0
        var moves = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        screen.controller.onMoved = { _, _, _ in moves += 1 }
        screen.controller.beginHold(["b"], lifting: .line("b"))
        _ = screen.controller.holdMoved(toY: upperHalf(of: try frameOf("d", in: screen)))
        screen.controller.replace(
          document: document(fiveBullets().filter { $0.id != "b" }), in: try makeWorkspace())
        let a = try frameOf("a", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: a)) == nil, "nothing held is in the page")
        #expect(screen.controller.dropLine.isHidden, "no line promises a drop that is refused")
        #expect(screen.controller.dropHeld(atY: upperHalf(of: a)) == nil)
        #expect(reports == 0)
        #expect(moves == 0)
        screen.controller.endHold()
        for index in screen.controller.orderedItems.indices {
          #expect(try screen.cell(index).alpha == 1, "row \(index) is not dimmed")
        }
        #expect(screen.controller.dropLine.isHidden)
      }

      /// A sync that changes other lines: the drag goes on, the landing follows the new rows, and the drop moves the
      /// line in the new page.
      @Test func a_sync_that_changes_other_lines_moves_the_landing_with_them() throws {
        let screen = try editing(fiveBullets())
        var reports: [String] = []
        screen.controller.onChange = { document, _ in reports.append(document) }
        screen.controller.beginHold(["e"], lifting: .line("e"))
        let d = try frameOf("d", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: d))?.target == MoveTarget(id: "d", place: .before))
        let changed = [block("a", "bulletListItem", text: "Bullet a, changed")] + fiveBullets().dropFirst().filter {
          $0.id != "c"
        }
        screen.controller.replace(document: document(changed), in: try makeWorkspace())
        let b = try frameOf("b", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: b))?.target == MoveTarget(id: "b", place: .before))
        _ = try #require(screen.controller.dropHeld(atY: upperHalf(of: b)))
        #expect(try screen.words() == ["Bullet a, changed", "Bullet e", "Bullet b", "Bullet d"])
        #expect(reports.count == 1)
      }

      @Test func the_dimming_survives_a_redraw() throws {
        let screen = try editing(twoSections())
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        screen.controller.replace(
          document: document(twoSections() + [block("w", "paragraph", text: "w")]), in: try makeWorkspace())
        for id in ["x", "y"] {
          let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)))
          #expect(abs(try screen.cell(index).alpha - DocumentViewController.heldRowAlpha) < 0.001, "\(id) is dimmed")
        }
        for id in ["notes", "z", "w"] {
          let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)))
          #expect(try screen.cell(index).alpha == 1, "\(id) is not dimmed")
        }
      }

      /// A line a sync nests under what is held moves with it, so it is dimmed as held.
      @Test func a_line_a_sync_nests_under_the_held_one_is_dimmed() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["b"], lifting: .line("b"))
        let nested = fiveBullets().map { bullet in
          bullet.id == "b"
            ? block("b", "bulletListItem", text: "Bullet b", children: [block("b1", "bulletListItem", text: "b1")])
            : bullet
        }
        screen.controller.replace(document: document(nested), in: try makeWorkspace())
        let index = try #require(screen.controller.orderedItems.firstIndex(of: .line("b1")))
        #expect(abs(try screen.cell(index).alpha - DocumentViewController.heldRowAlpha) < 0.001)
      }

      @Test func a_wider_list_lands_on_its_rows_as_laid_out_now() throws {
        let screen = try editing(
          ["a", "b", "c"].map {
            block($0, "bulletListItem", text: String(repeating: "Words that wrap at a narrow width ", count: 4))
          })
        screen.controller.beginHold(["c"], lifting: .line("c"))
        let narrowB = try frameOf("b", in: screen)
        #expect(
          screen.controller.landing(atY: upperHalf(of: narrowB))?.target == MoveTarget(id: "b", place: .before))
        screen.window.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        screen.window.layoutIfNeeded()
        let wideB = try frameOf("b", in: screen)
        #expect(wideB.minY != narrowB.minY, "the rows are shorter at the new width")
        let landed = screen.controller.landing(atY: upperHalf(of: wideB))
        #expect(landed?.target == MoveTarget(id: "b", place: .before))
        #expect(landed?.lineY == Double(wideB.minY))
      }

      /// The list self-sizes: a row it has not measured has an estimated frame. The autoscroll moves the list with no
      /// snapshot and measures the rows it brings on screen; a landing asked over such a row lands on it, and the drop
      /// line is at its edge.
      @Test func a_scroll_that_measures_rows_lands_on_them() throws {
        let screen = try editing(longPage())
        let list = screen.list
        screen.controller.beginHold(["l1"], lifting: .line("l1"))
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("l2", in: screen)))
        let target = "l150"
        let estimated = try frameOf(target, in: screen)
        list.setContentOffset(CGPoint(x: 0, y: estimated.minY - 200), animated: false)
        list.layoutIfNeeded()
        let measured = try frameOf(target, in: screen)
        #expect(measured != estimated, "the scroll measured the rows it brought on screen")
        let landed = screen.controller.holdMoved(toY: upperHalf(of: measured))
        #expect(landed?.target == MoveTarget(id: target, place: .before))
        #expect(landed?.lineY == Double(measured.minY))
        #expect(
          onePixel(screen.controller.dropLine.frame.midY, measured.minY, in: screen), "the drop line is at its edge")
      }

      /// A redraw while the finger is still: the line is placed again from the new rows at once, not left where the
      /// rows were.
      @Test func a_redraw_places_the_drop_line_again() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        let finger = upperHalf(of: try frameOf("c", in: screen))
        let before = try #require(screen.controller.holdMoved(toY: finger))
        #expect(onePixel(screen.controller.dropLine.frame.midY, CGFloat(before.lineY), in: screen))
        let tall = String(repeating: "A line that wraps over several lines ", count: 4)
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: tall)] + fiveBullets()), in: try makeWorkspace())
        let now = try #require(screen.controller.landingRows(holding: ["e"]).landing(atY: Double(finger)))
        #expect(now.lineY != before.lineY, "the rows under the finger moved")
        #expect(!screen.controller.dropLine.isHidden)
        #expect(onePixel(screen.controller.dropLine.frame.midY, CGFloat(now.lineY), in: screen))
      }

      /// A redraw that takes what is held away hides the line.
      @Test func a_redraw_without_the_held_line_hides_the_drop_line() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        _ = try #require(screen.controller.holdMoved(toY: upperHalf(of: try frameOf("c", in: screen))))
        #expect(!screen.controller.dropLine.isHidden)
        screen.controller.replace(
          document: document(fiveBullets().filter { $0.id != "e" }), in: try makeWorkspace())
        #expect(screen.controller.dropLine.isHidden)
      }

      // MARK: the finger's height, once the drop is taken or the finger has left

      /// The drop is taken: the finger's height is no longer the drag's, and the move's own redraw (or a sync's before
      /// the session ends) brings no line back over the drop's animation.
      @Test func after_a_drop_the_line_stays_hidden_through_the_redraw() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        let finger = upperHalf(of: try frameOf("b", in: screen))
        _ = try #require(screen.controller.holdMoved(toY: finger))
        #expect(!screen.controller.dropLine.isHidden)
        _ = try #require(screen.controller.dropHeld(atY: finger))
        #expect(try screen.words() == ["Bullet a", "Bullet e", "Bullet b", "Bullet c", "Bullet d"])
        #expect(screen.controller.dropLine.isHidden, "the move's redraw brings no line back")
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: "Bullet n")] + fiveBullets()), in: try makeWorkspace())
        #expect(screen.controller.dropLine.isHidden, "nor a sync's before the session ends")
      }

      @Test func after_the_finger_left_a_redraw_brings_no_line() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        _ = try #require(screen.controller.holdMoved(toY: upperHalf(of: try frameOf("b", in: screen))))
        screen.controller.holdLeft()
        #expect(screen.controller.dropLine.isHidden)
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: "Bullet n")] + fiveBullets()), in: try makeWorkspace())
        #expect(screen.controller.dropLine.isHidden)
      }

      @Test func a_new_hold_starts_with_no_line_until_its_first_update() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        let finger = upperHalf(of: try frameOf("b", in: screen))
        _ = try #require(screen.controller.holdMoved(toY: finger))
        screen.controller.endHold()
        #expect(screen.controller.holdMoved(toY: finger) == nil, "nothing is held")
        screen.controller.beginHold(["d"], lifting: .line("d"))
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: "Bullet n")] + fiveBullets()), in: try makeWorkspace())
        #expect(screen.controller.dropLine.isHidden, "no height is known before its first update")
        _ = try #require(screen.controller.holdMoved(toY: upperHalf(of: try frameOf("b", in: screen))))
        #expect(!screen.controller.dropLine.isHidden)
      }

      // MARK: a sync that takes part of what is held

      /// A held section loses one of its lines: what is held is not in the page as held, so the drop is refused for
      /// all of it, nothing is drawn, and when the drag ends nothing is dimmed.
      @Test func a_sync_that_removes_one_held_line_refuses_the_drop() throws {
        let screen = try editing(twoSections())
        var reports = 0
        var moves = 0
        screen.controller.onChange = { _, _ in reports += 1 }
        screen.controller.onMoved = { _, _, _ in moves += 1 }
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        let finger = upperHalf(of: try frameOf("z", in: screen))
        _ = try #require(screen.controller.holdMoved(toY: finger))
        screen.controller.replace(
          document: document(twoSections().filter { $0.id != "x" }), in: try makeWorkspace())
        #expect(screen.controller.dropLine.isHidden)
        let z = try frameOf("z", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: z)) == nil)
        #expect(screen.controller.dropHeld(atY: upperHalf(of: z)) == nil)
        #expect(screen.controller.dropLine.isHidden)
        #expect(reports == 0)
        #expect(moves == 0)
        #expect(try screen.words() == ["Good", "y", "Notes", "z"])
        screen.controller.endHold()
        for index in screen.controller.orderedItems.indices {
          #expect(try screen.cell(index).alpha == 1, "row \(index) is not dimmed")
        }
      }

      // MARK: the layout pass before the read

      /// The landing lays the list out itself: after a scroll with no layout pass yet (as the autoscroll's offset can
      /// be ahead of it), a landing asked before anything else lays the list out is the one the measured rows give.
      @Test func the_landing_lays_the_list_out_before_it_reads() throws {
        let screen = try editing(longPage())
        screen.controller.beginHold(["l1"], lifting: .line("l1"))
        let estimated = try frameOf("l150", in: screen)
        let unlaid = try #require(screen.controller.view as? UICollectionView)
        unlaid.setContentOffset(CGPoint(x: 0, y: estimated.minY - 200), animated: false)
        let finger = upperHalf(of: estimated)
        let landed = try #require(screen.controller.landing(atY: finger))
        unlaid.layoutIfNeeded()
        let measured = try #require(screen.controller.landingRows(holding: ["l1"]).landing(atY: Double(finger)))
        #expect(landed == measured)
        #expect(measured.target != MoveTarget(id: "l150", place: .before), "the measured rows moved under the finger")
      }

      // MARK: the dimming through the list's own layout passes

      /// `replace` above draws the same page animated; this redraw is not animated (an action's reconfigure).
      @Test func the_dimming_survives_a_redraw_without_animation() throws {
        let screen = try editing(twoSections())
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        let applied = screen.controller.appliedSnapshots
        screen.controller.actingRow = "z"
        #expect(screen.controller.appliedSnapshots == applied, "a reconfigure is no draw of the page")
        for id in ["x", "y"] {
          let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)))
          #expect(abs(try screen.cell(index).alpha - DocumentViewController.heldRowAlpha) < 0.001, "\(id) is dimmed")
        }
      }

      /// The list applies a row's layout attributes again with no `willDisplay` after (a new width, a layout pass that
      /// measures rows during the autoscroll): a dimmed row on screen stays dimmed.
      @Test func a_dimmed_row_stays_dimmed_when_the_list_lays_it_out_again() throws {
        let screen = try editing(twoSections())
        screen.controller.beginHold(["h", "x", "y"], lifting: .line("h"))
        let list = screen.list
        screen.window.frame = CGRect(x: 0, y: 0, width: 400, height: 844)
        screen.window.layoutIfNeeded()
        list.collectionViewLayout.invalidateLayout()
        list.layoutIfNeeded()
        for id in ["x", "y"] {
          let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)))
          #expect(abs(try screen.cell(index).alpha - DocumentViewController.heldRowAlpha) < 0.001, "\(id) is dimmed")
        }
        for id in ["notes", "z"] {
          let index = try #require(screen.controller.orderedItems.firstIndex(of: .line(id)))
          #expect(try screen.cell(index).alpha == 1, "\(id) is not dimmed")
        }
      }
    }
  }
#endif
