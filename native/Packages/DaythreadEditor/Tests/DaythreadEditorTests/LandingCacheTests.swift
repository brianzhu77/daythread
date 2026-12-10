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
    @Suite struct LandingCacheTests {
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

      @Test func the_frames_are_read_once_while_nothing_is_redrawn() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        let b = try frameOf("b", in: screen)
        for _ in 0..<5 { _ = screen.controller.landing(atY: upperHalf(of: b)) }
        #expect(screen.controller.landingRowsRead == 1)
        #expect(screen.controller.landing(atY: upperHalf(of: b))?.target == MoveTarget(id: "b", place: .before))
      }

      @Test func a_redraw_during_a_hold_reads_the_rows_again() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("a", in: screen)))
        #expect(screen.controller.landingRowsRead == 1)
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: "Bullet n")] + fiveBullets()),
          in: try makeWorkspace())
        let n = try frameOf("n", in: screen)
        #expect(screen.controller.landing(atY: upperHalf(of: n))?.target == MoveTarget(id: "n", place: .before))
        #expect(screen.controller.landingRowsRead == 2)
      }

      @Test func the_resign_s_draw_after_the_lift_reads_the_rows_again() throws {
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
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("a", in: screen)))
        #expect(screen.controller.landingRowsRead == 1)
        #expect(screen.wait { screen.controller.deferredHidingDraws == hiding + 1 })
        #expect(!screen.controller.orderedItems.contains(.line("e")), "the guest is in e's place now")
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("a", in: screen)))
        #expect(screen.controller.landingRowsRead == 2)
        let read = try #require(screen.controller.landingCache?.rows)
        #expect(!read.rows.contains { $0.id == "e" })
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

      @Test func a_wider_list_reads_the_rows_again() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["c"], lifting: .line("c"))
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("a", in: screen)))
        #expect(screen.controller.landingRowsRead == 1)
        screen.window.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
        screen.window.layoutIfNeeded()
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("a", in: screen)))
        #expect(screen.controller.landingRowsRead == 2)
      }

      /// The list self-sizes: a row it has not measured has an estimated frame. The autoscroll moves the list with no
      /// snapshot and measures the rows it brings on screen; a landing asked over such a row lands on it, and the drop
      /// line is at its edge.
      @Test func a_scroll_that_measures_rows_reads_them_again() throws {
        let screen = try editing(longPage())
        let list = screen.list
        screen.controller.beginHold(["l1"], lifting: .line("l1"))
        _ = screen.controller.landing(atY: upperHalf(of: try frameOf("l2", in: screen)))
        let read = screen.controller.landingRowsRead
        let target = "l150"
        let estimated = try frameOf(target, in: screen)
        list.setContentOffset(CGPoint(x: 0, y: estimated.minY - 200), animated: false)
        list.layoutIfNeeded()
        let measured = try frameOf(target, in: screen)
        #expect(measured != estimated, "the scroll measured the rows it brought on screen")
        let landed = screen.controller.holdMoved(toY: upperHalf(of: measured))
        #expect(landed?.target == MoveTarget(id: target, place: .before))
        #expect(landed?.lineY == Double(measured.minY))
        #expect(screen.controller.dropLine.frame.midY == measured.minY, "the drop line is at its edge")
        #expect(screen.controller.landingRowsRead == read + 1)
      }

      /// A redraw while the finger is still: the line is placed again from the new rows at once, not left where the
      /// rows were.
      @Test func a_redraw_places_the_drop_line_again() throws {
        let screen = try editing(fiveBullets())
        screen.controller.beginHold(["e"], lifting: .line("e"))
        let finger = upperHalf(of: try frameOf("c", in: screen))
        let before = try #require(screen.controller.holdMoved(toY: finger))
        #expect(screen.controller.dropLine.frame.midY == CGFloat(before.lineY))
        let tall = String(repeating: "A line that wraps over several lines ", count: 4)
        screen.controller.replace(
          document: document([block("n", "bulletListItem", text: tall)] + fiveBullets()), in: try makeWorkspace())
        let now = try #require(screen.controller.landingRows(holding: ["e"]).landing(atY: Double(finger)))
        #expect(now.lineY != before.lineY, "the rows under the finger moved")
        #expect(!screen.controller.dropLine.isHidden)
        #expect(screen.controller.dropLine.frame.midY == CGFloat(now.lineY))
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
    }
  }
#endif
