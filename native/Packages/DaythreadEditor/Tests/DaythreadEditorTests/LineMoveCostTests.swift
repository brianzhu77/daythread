#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// What a held line costs (M7, Task 3 of 1f.1; the live read, Task 8; the drop M8 and the lift, Task 11). On
    /// request only (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the
    /// app's typing budget: a time holds only on the machine it was measured on. The figures are always printed.
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct LineMoveCostTests {
      private func milliseconds(_ runs: [Double]) -> String {
        runs.map { String(format: "%.4f", $0) }.joined(separator: " ")
      }

      /// M7: the landing over 300 rows (depths 0, 1, 2, 1 in turn), at 100 heights spread evenly over them; the median
      /// of one call under 1 ms.
      @Test func the_landing_over_300_rows_costs_under_a_millisecond() {
        let depths = [0, 1, 2, 1]
        var built: [LandingRow] = []
        for index in 0..<300 {
          let top = Double(index) * 44
          built.append(
            LandingRow(id: "r\(index)", depth: depths[index % 4], minY: top, maxY: top + 44, isHeld: index == 7))
        }
        let synthetic = LandingRows(built)
        let clock = ContinuousClock()
        var landed = 0
        var runs: [Double] = []
        for step in 0..<100 {
          // 100 heights spread evenly over the 300 rows (every third row), each in its row's lower half, where the
          // landing also reads the next row.
          let y = Double(step) * 132 + 30
          let took = clock.measure {
            if synthetic.landing(atY: y) != nil { landed += 1 }
          }
          runs.append(took / .milliseconds(1))
        }
        let median = runs.sorted()[runs.count / 2]
        print(
          "M7: the landing over 300 rows, 100 heights: runs \(milliseconds(runs)), median"
            + " \(String(format: "%.4f", median)) ms (bar 1 ms); \(landed) landed")
        #expect(landed == 100, "no height is over the held row r7")
        #expect(median < 1, "ms, one landing over 300 rows")
      }

      /// The rows' frames read from a laid-out page of 300 lines into a `LandingRows`, ten times; the median under
      /// 5 ms (Question 11).
      @Test func reading_300_rows_frames_is_printed() throws {
        let screen = try Screen.editing((0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") })
        _ = screen.list
        let clock = ContinuousClock()
        var counted: [Int] = []
        var runs: [Double] = []
        for _ in 0..<10 {
          let took = clock.measure {
            counted.append(screen.controller.landingRows(holding: []).count)
          }
          runs.append(took / .milliseconds(1))
        }
        let median = runs.sorted()[runs.count / 2]
        print(
          "M7: reading 300 rows' frames: runs \(milliseconds(runs)), median \(String(format: "%.4f", median)) ms"
            + " (bar 5 ms)")
        #expect(counted == Array(repeating: 300, count: 10))
        #expect(screen.controller.landingRowsRead == 10)
        #expect(median < 5, "ms, one read of 300 rows' frames")
      }

      /// One update's landing while a line of a 300-line page is held (Task 8; the rows read live, no cache): with the
      /// list still, and after each 5-pt scroll (the autoscroll's case). 100 updates each; the medians printed, each
      /// under the read's 5 ms bar.
      @Test func a_held_landing_read_live_is_printed() throws {
        let screen = try Screen.editing((0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") })
        let list = screen.list
        let controller = screen.controller
        controller.beginHold(["l299"], lifting: .line("l299"))
        let clock = ContinuousClock()
        let top = list.contentOffset.y
        let heights = (0..<100).map { top + 100 + CGFloat($0) * 6 }
        func median(_ runs: [Double]) -> Double { runs.sorted()[runs.count / 2] }

        var still: [Double] = []
        for y in heights {
          still.append(clock.measure { _ = controller.landing(atY: y) } / .milliseconds(1))
        }

        var scrolled: [Double] = []
        for (step, y) in heights.enumerated() {
          list.setContentOffset(CGPoint(x: 0, y: top + CGFloat(step + 1) * 5), animated: false)
          list.layoutIfNeeded()
          let finger = y + CGFloat(step + 1) * 5
          scrolled.append(clock.measure { _ = controller.landing(atY: finger) } / .milliseconds(1))
        }

        print(
          "Task 8: a held landing over 300 rows read live, 100 updates: list still median"
            + " \(String(format: "%.4f", median(still))) ms (first \(String(format: "%.4f", still[0])) ms);"
            + " after each scroll median \(String(format: "%.4f", median(scrolled))) ms")
        #expect(median(still) < 5, "ms, a landing read live")
        #expect(median(scrolled) < 5, "ms, a landing read live after a scroll")
      }

      /// A 300-line page of 30 sections, each a heading and nine rows, nesting to depth 2: three paragraphs, a bullet
      /// with a child and a grandchild, a bullet with a child, and a paragraph.
      private func sections() -> [Block] {
        (0..<30).flatMap { section -> [Block] in
          let name = "s\(section)"
          return [
            block("h\(section)", "heading", ["level": .number("2")], text: "Heading \(section)"),
            block("\(name)-a", "paragraph", text: "Line a of section \(section)"),
            block("\(name)-b", "paragraph", text: "Line b of section \(section)"),
            block("\(name)-c", "paragraph", text: "Line c of section \(section)"),
            block(
              "\(name)-x", "bulletListItem", text: "Bullet x",
              children: [
                block(
                  "\(name)-x1", "bulletListItem", text: "Bullet x1",
                  children: [block("\(name)-x2", "bulletListItem", text: "Bullet x2")])
              ]),
            block(
              "\(name)-y", "bulletListItem", text: "Bullet y",
              children: [block("\(name)-y1", "bulletListItem", text: "Bullet y1")]),
            block("\(name)-z", "paragraph", text: "Line z of section \(section)"),
          ]
        }
      }

      /// M8: the drop of a heading's section (`h10` and its nine rows) at the page's end and back before `h11`, ten
      /// times: each `moveHeld` (the move, the redraw, the report) to the list laid out; the median of the 20 moves
      /// under 50 ms. The run loop turns between moves (untimed), so one move's animation is not laid under the next.
      @Test func a_drop_on_300_lines_costs_under_50_ms() throws {
        let screen = try Screen.editing(sections())
        let list = screen.list
        let controller = screen.controller
        let stored = try #require(controller.document)
        #expect(controller.orderedItems.count == 300, "every row of the 30 sections is listed")
        let page = EditablePage(document: stored, pageDate: nil)
        let section = try #require(page.held(by: "h10"))
        #expect(section == ["h10", "s10-a", "s10-b", "s10-c", "s10-x", "s10-y", "s10-z"])
        let clock = ContinuousClock()
        var away: [Double] = []
        var back: [Double] = []
        for _ in 0..<10 {
          var landed: IndexPath?
          away.append(
            clock.measure {
              landed = controller.moveHeld(section, to: MoveTarget(id: "s29-z", place: .after))
              list.layoutIfNeeded()
            } / .milliseconds(1))
          #expect(landed != nil, "the section moved to the page's end")
          #expect(controller.orderedItems.last == .line("s10-z"), "the section is at the page's end")
          _ = screen.wait(0.3) { false }
          back.append(
            clock.measure {
              landed = controller.moveHeld(section, to: MoveTarget(id: "h11", place: .before))
              list.layoutIfNeeded()
            } / .milliseconds(1))
          #expect(landed != nil, "the section moved back")
          #expect(try #require(controller.document).hasSameCodeUnits(as: stored), "the page is as it was")
          _ = screen.wait(0.3) { false }
        }
        let runs = away + back
        let median = runs.sorted()[runs.count / 2]
        print(
          "M8: a drop of a section of 10 rows on 300 lines, to the list laid out: to the end \(milliseconds(away));"
            + " back \(milliseconds(back)); median of the 20 \(String(format: "%.4f", median)) ms (bar 50 ms)")
        #expect(median < 50, "ms, one drop on 300 lines")
      }

      /// Question 11: the lift on a 300-line page with the caret in `l150`: the press's decision (`heldForLift`) on
      /// `l200`, then `beginHold` (the composition committed, editing ended, the held rows dimmed), to the list laid
      /// out; ten times, the caret put back in `l150` between (untimed); the median under 16 ms. `endHold()` is timed
      /// apart and printed.
      ///
      /// The window is 3,000 points tall so `l150` and `l200` are shown at once: in a phone-high window the list keeps
      /// the caret's line in view (`followKeyboard`), so `l200` has no cell to press while the caret is in `l150`. The
      /// lift dims the shown rows, so the taller window makes it dearer, not cheaper.
      @Test func a_lift_on_300_lines_costs_under_16_ms() throws {
        let screen = try Screen.editing(
          (0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") }, height: 3_000)
        let list = screen.list
        let controller = screen.controller
        func indexPath(of id: String) throws -> IndexPath {
          IndexPath(item: try #require(controller.orderedItems.firstIndex(of: .line(id)), "\(id) is listed"), section: 0)
        }
        let caretRow = try indexPath(of: "l150")
        let liftedRow = try indexPath(of: "l200")
        let clock = ContinuousClock()
        var lifts: [Double] = []
        var ends: [Double] = []
        for _ in 0..<10 {
          list.scrollToItem(at: caretRow, at: .top, animated: false)
          list.layoutIfNeeded()
          let caretLine = try #require((list.cellForItem(at: caretRow) as? LineBlockCell)?.line, "l150's line")
          #expect(caretLine.becomeFirstResponder())
          caretLine.selectedRange = NSRange(location: (caretLine.text as NSString).length, length: 0)
          list.layoutIfNeeded()
          #expect(controller.focusedLine?.rowID == "l150", "the caret is in l150 as l200 is pressed")
          let pressed = try #require(list.cellForItem(at: liftedRow) as? LineBlockCell, "l200's cell")
          let point = pressed.line.convert(
            CGPoint(x: pressed.line.bounds.midX, y: pressed.line.bounds.midY), to: list)
          var held: [String]?
          lifts.append(
            clock.measure {
              held = controller.heldForLift(at: liftedRow, point: point)
              if let held { controller.beginHold(held, lifting: .line("l200")) }
              list.layoutIfNeeded()
            } / .milliseconds(1))
          #expect(held == ["l200"])
          #expect(controller.heldIDs == ["l200"])
          #expect(controller.focusedLine == nil, "editing ended by the lift")
          ends.append(clock.measure { controller.endHold() } / .milliseconds(1))
          #expect(controller.heldIDs.isEmpty)
        }
        let median = lifts.sorted()[lifts.count / 2]
        print(
          "Lift: on 300 lines, the caret in l150, l200 lifted, \(list.indexPathsForVisibleItems.count) rows shown,"
            + " to the list laid out: runs \(milliseconds(lifts)),"
            + " median \(String(format: "%.4f", median)) ms (bar 16 ms); endHold runs \(milliseconds(ends)), median"
            + " \(String(format: "%.4f", ends.sorted()[ends.count / 2])) ms")
        #expect(median < 16, "ms, one lift on 300 lines")
      }
    }
  }
#endif
