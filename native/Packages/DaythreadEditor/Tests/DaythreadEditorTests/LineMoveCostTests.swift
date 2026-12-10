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

      /// What ten lifts measured: each lift's and each `endHold`'s milliseconds, what was held, how many shown rows
      /// the lift dimmed and how many rows were shown.
      private struct Lifts {
        var lifts: [Double] = []
        var ends: [Double] = []
        var held: [String] = []
        var dimmed = 0
        var shown = 0

        var median: Double { lifts.sorted()[lifts.count / 2] }
        var endsMedian: Double { ends.sorted()[ends.count / 2] }
      }

      /// Ten lifts of `liftedID` with the caret in `caretID`: each the press's decision (`heldForLift`) then
      /// `beginHold` (the composition committed, editing ended, the rows that move with it dimmed), to the list laid
      /// out; `endHold()` timed apart; the caret put back between (untimed). The upper of the two rows is scrolled to
      /// the top, so both are shown in a window tall enough.
      ///
      /// Not timed: the system's drag session starting and its preview, and the keyboard's own relayout as it goes
      /// down (it runs on later turns of the run loop).
      private func timeLifts(on screen: Screen, caretIn caretID: String, lifting liftedID: String) throws -> Lifts {
        let list = screen.list
        let controller = screen.controller
        func indexPath(of id: String) throws -> IndexPath {
          IndexPath(item: try #require(controller.orderedItems.firstIndex(of: .line(id)), "\(id) is listed"), section: 0)
        }
        let caretRow = try indexPath(of: caretID)
        let liftedRow = try indexPath(of: liftedID)
        let clock = ContinuousClock()
        var measured = Lifts()
        for _ in 0..<10 {
          // An early throw releases what the lift holds and the keyboard, so the next test starts clean.
          var ended = false
          defer {
            if !ended { controller.endHold() }
            screen.window.endEditing(true)
          }
          list.scrollToItem(at: min(caretRow, liftedRow), at: .top, animated: false)
          list.layoutIfNeeded()
          let caretLine = try #require((list.cellForItem(at: caretRow) as? LineBlockCell)?.line, "\(caretID)'s line")
          #expect(caretLine.becomeFirstResponder())
          caretLine.selectedRange = NSRange(location: (caretLine.text as NSString).length, length: 0)
          list.layoutIfNeeded()
          #expect(controller.focusedLine?.rowID == caretID, "the caret is in \(caretID) as \(liftedID) is pressed")
          let pressed = try #require(list.cellForItem(at: liftedRow) as? LineBlockCell, "\(liftedID)'s cell")
          let point = pressed.line.convert(
            CGPoint(x: pressed.line.bounds.midX, y: pressed.line.bounds.midY), to: list)
          var taken: [String]?
          measured.lifts.append(
            clock.measure {
              taken = controller.heldForLift(at: liftedRow, point: point)
              if let taken { controller.beginHold(taken, lifting: .line(liftedID)) }
              list.layoutIfNeeded()
            } / .milliseconds(1))
          measured.held = try #require(taken, "the press on \(liftedID) holds it")
          #expect(controller.heldIDs == measured.held)
          #expect(controller.focusedLine == nil, "editing ended by the lift")
          measured.shown = list.indexPathsForVisibleItems.count
          measured.dimmed = list.indexPathsForVisibleItems.filter {
            (list.cellForItem(at: $0) as? BlockCell)?.heldAlpha != nil
          }.count
          measured.ends.append(clock.measure { controller.endHold() } / .milliseconds(1))
          ended = true
          #expect(controller.heldIDs.isEmpty)
        }
        return measured
      }

      /// Question 11: the lift on a 300-line page of paragraphs with the caret in `l150` and `l200` lifted, ten times;
      /// the median under 16 ms.
      ///
      /// A proxy, not a lift a person can make: the window is 3,000 points tall so `l150` and `l200` are shown at once
      /// (in a phone-high window the list keeps the caret's line in view, `followKeyboard`, so `l200` has no cell to
      /// press while the caret is in `l150`). It errs both ways: the 59 rows shown lengthen the loop over the shown
      /// cells and the layout (dearer than a phone's 19 or so), while `l200` is a lone paragraph, so nothing is dimmed
      /// (the cheapest held set). The section's lift below holds the dimming.
      @Test func a_lift_on_300_lines_costs_under_16_ms() throws {
        let screen = try Screen.editing(
          (0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") }, height: 3_000)
        let measured = try timeLifts(on: screen, caretIn: "l150", lifting: "l200")
        #expect(measured.held == ["l200"])
        #expect(measured.dimmed == 0, "a lone paragraph moves nothing with it")
        print(
          "Lift: on 300 lines, the caret in l150, l200 lifted, \(measured.shown) rows shown, \(measured.dimmed) dimmed,"
            + " to the list laid out: runs \(milliseconds(measured.lifts)),"
            + " median \(String(format: "%.4f", measured.median)) ms (bar 16 ms); endHold runs"
            + " \(milliseconds(measured.ends)), median \(String(format: "%.4f", measured.endsMedian)) ms")
        #expect(measured.median < 16, "ms, one lift on 300 lines")
      }

      /// The lift of a heading's section on the 300-line page of sections (`h10`, the heading and the nine rows that
      /// move with it, all shown and dimmed but the heading), the caret in row 150 (`h15`), ten times; the same window
      /// and the same bar as the lift of a line.
      @Test func a_section_s_lift_on_300_lines_costs_under_16_ms() throws {
        let screen = try Screen.editing(sections(), height: 3_000)
        let measured = try timeLifts(on: screen, caretIn: "h15", lifting: "h10")
        #expect(measured.held == ["h10", "s10-a", "s10-b", "s10-c", "s10-x", "s10-y", "s10-z"])
        #expect(measured.dimmed == 9, "the section's nine rows below its heading are dimmed")
        print(
          "Lift: on 300 lines, the caret in h15, h10's section lifted, \(measured.shown) rows shown,"
            + " \(measured.dimmed) dimmed, to the list laid out: runs \(milliseconds(measured.lifts)),"
            + " median \(String(format: "%.4f", measured.median)) ms (bar 16 ms); endHold runs"
            + " \(milliseconds(measured.ends)), median \(String(format: "%.4f", measured.endsMedian)) ms")
        #expect(measured.median < 16, "ms, one section's lift on 300 lines")
      }
    }
  }
#endif
