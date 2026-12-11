#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// What the `/` list costs (M10, M2, M3 and a scroll with the list open, Task 9 of 1f.2). On request only
    /// (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the app's typing budget: a time holds only on the machine it was
    /// measured on. The figures are always printed. That nothing is built, laid out or filtered with the list closed is
    /// a count, not a time: `a_keystroke_with_the_list_closed_builds_lays_out_and_filters_nothing` (`SlashOpenTests`).
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct SlashCostTests {
      /// The 300-line page: `l0` … `l299`, each `Line <n>`.
      private func longPage() -> [Block] {
        (0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") }
      }

      /// The caret at the end of line 150 (`l150`), its row scrolled to the middle first.
      private func caretInLine150(of screen: Screen) throws -> LineTextView {
        screen.list.scrollToItem(at: IndexPath(item: 150, section: 0), at: .centeredVertically, animated: false)
        let focused = try screen.focus(150)
        #expect(focused.rowID == "l150")
        #expect(focused.text == "Line 150")
        return focused
      }

      private func milliseconds(_ runs: [Double]) -> String {
        runs.map { String(format: "%.4f", $0) }.joined(separator: " ")
      }

      private func median(_ runs: [Double]) -> Double {
        runs.sorted()[runs.count / 2]
      }

      private func shown(_ value: Double) -> String {
        String(format: "%.4f", value)
      }

      /// M10: the check every keystroke pays with the list closed, `slashOpening(in:after:)`, on the 300-line page with
      /// the caret in line 150: the median of 100 calls with a read of `x` (turned away by the first gate) and of 100
      /// with a read of `/` (every gate passed, the trigger found); bar 0.1 ms each.
      @Test func the_slash_check_costs_under_a_tenth_of_a_millisecond() throws {
        let screen = try Screen.editing(longPage())
        let controller = screen.controller
        let measured = try caretInLine150(of: screen)
        // His `/` typed, then the list closed: the line holds the `/` just typed with the caret after it.
        measured.insertText("/")
        #expect(controller.slash != nil)
        controller.closeSlash()
        #expect(controller.slash == nil)
        #expect(measured.text == "Line 150/", "the line measured holds line 150's words")
        #expect(measured.selectedRange == NSRange(location: 9, length: 0))
        let typedX = DocumentViewController.TypedRead(row: "l150", start: 8, inserted: "x", endsComposition: false)
        let typedSlash = DocumentViewController.TypedRead(row: "l150", start: 8, inserted: "/", endsComposition: false)
        let clock = ContinuousClock()
        var xRuns: [Double] = []
        var slashRuns: [Double] = []
        var xOpened: [Int?] = []
        var slashOpened: [Int?] = []
        for _ in 0..<100 {
          var opened: Int?
          xRuns.append(
            clock.measure { opened = controller.slashOpening(in: measured, after: typedX) } / .milliseconds(1))
          xOpened.append(opened)
        }
        for _ in 0..<100 {
          var opened: Int?
          slashRuns.append(
            clock.measure { opened = controller.slashOpening(in: measured, after: typedSlash) } / .milliseconds(1))
          slashOpened.append(opened)
        }
        print(
          "M10: slashOpening on 300 lines, the caret in line 150, 100 calls each: x runs \(milliseconds(xRuns)),"
            + " median \(shown(median(xRuns))) ms (bar 0.1 ms); / runs \(milliseconds(slashRuns)),"
            + " median \(shown(median(slashRuns))) ms (bar 0.1 ms)")
        #expect(xOpened.allSatisfy { $0 == nil }, "x opens nothing")
        #expect(slashOpened.allSatisfy { $0 == 8 }, "the / opens at its offset")
        #expect(median(xRuns) < 0.1, "ms, the check of a keystroke that is not a /")
        #expect(median(slashRuns) < 0.1, "ms, the check of a typed /")
      }

      /// M2: the list's first show on 20 fresh screens of the 300-line page, warm (one unmeasured first): each from
      /// `insertText("/")` to the page's list laid out, with the host shown and its nine rows listed; the median, bar
      /// 16 ms. The rows' heights are one store for the process (R19), warm after the first open in it: the dropped
      /// open measures them (or an earlier test did), so each of the 20 timed opens makes its host, applies the rows
      /// and lays them out, and builds no measuring list (asserted). The list closed and opened again on the same
      /// screen (the host made) is printed beside it.
      @Test func the_list_s_first_show_is_under_a_frame() throws {
        let clock = ContinuousClock()
        var firstOpens: [Double] = []
        var reopens: [Double] = []
        var cellsMade: [Int] = []
        var measuringBuilt: [Int] = []
        for _ in 0..<21 {
          let screen = try Screen.editing(longPage())
          defer {
            screen.window.endEditing(true)
            screen.window.isHidden = true
          }
          let controller = screen.controller
          let typedIn = try caretInLine150(of: screen)
          let pageList = screen.list
          #expect(controller.caretList == nil, "no host before the first /")
          let builtBefore = CaretList.measuringListsBuilt
          firstOpens.append(
            clock.measure {
              typedIn.insertText("/")
              pageList.layoutIfNeeded()
            } / .milliseconds(1))
          measuringBuilt.append(CaretList.measuringListsBuilt - builtBefore)
          let panel = try #require(controller.caretList)
          #expect(!panel.isHidden)
          #expect(panel.rows.map(\.title) == SlashList.all.map(\.title))
          #expect(panel.list.numberOfItems(inSection: 0) == 9)
          // The panel holds as many rows as its height lets it (about seven of 52 points on the phone); each row in
          // its bounds has its cell.
          let inBounds = (0..<9).filter {
            panel.list.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))?.frame.intersects(panel.list.bounds)
              == true
          }
          #expect(panel.list.visibleCells.count == inBounds.count)
          #expect(!inBounds.isEmpty)
          cellsMade.append(panel.list.visibleCells.count)

          typedIn.deleteBackward()
          pageList.layoutIfNeeded()
          #expect(controller.slash == nil)
          reopens.append(
            clock.measure {
              typedIn.insertText("/")
              pageList.layoutIfNeeded()
            } / .milliseconds(1))
          #expect(!panel.isHidden)
          #expect(controller.caretList === panel)
        }
        let unmeasured = firstOpens.removeFirst()
        reopens.removeFirst()
        cellsMade.removeFirst()
        let measuredByTheDropped = measuringBuilt.removeFirst()
        print(
          "M2: the list's first show on 20 fresh screens of 300 lines, to the list laid out: the unmeasured first"
            + " \(shown(unmeasured)) ms; runs \(milliseconds(firstOpens)), median \(shown(median(firstOpens))) ms"
            + " (bar 16 ms), min \(shown(firstOpens.min() ?? 0)) max \(shown(firstOpens.max() ?? 0));"
            + " cells made \(cellsMade); opened again on the same screen: runs \(milliseconds(reopens)),"
            + " median \(shown(median(reopens))) ms; measuring lists built by the dropped open"
            + " \(measuredByTheDropped), by the 20 \(measuringBuilt.reduce(0, +))")
        #expect(measuringBuilt.reduce(0, +) == 0, "the 20 timed opens measure nothing: the heights are kept")
        #expect(median(firstOpens) < 16, "ms, the list's first show")
      }

      /// M3 (Correction 6): on the 300-line page, 50 keystrokes alternating `h` and a backspace after a `/` (the list
      /// open throughout, its rows changing each time), each to the page's list laid out; then the same 50 in the line
      /// with no `/`. The median of each and their difference, printed; bar: the list-open median under one frame at
      /// 120 Hz.
      // Correction 6's 2 ms difference was measured at 3.57 to 4.26 over eight runs and ruled accepted (R20, the
      // plan's Task 9). What he feels is the whole keystroke with the list open, so the bar is one 120 Hz frame.
      @Test func a_keystroke_with_the_list_open_is_within_a_frame() throws {
        let screen = try Screen.editing(longPage())
        let controller = screen.controller
        let typedIn = try caretInLine150(of: screen)
        let pageList = screen.list
        let clock = ContinuousClock()
        func keystroke(_ step: Int) {
          if step.isMultiple(of: 2) { typedIn.insertText("h") } else { typedIn.deleteBackward() }
          pageList.layoutIfNeeded()
        }

        typedIn.insertText("/")
        pageList.layoutIfNeeded()
        let panel = try #require(controller.caretList)
        let applies = panel.applies
        let filterRuns = controller.slashFilterRuns
        var open: [Double] = []
        var openThroughout = true
        var shownRows: Set<Int> = []
        for step in 0..<50 {
          open.append(clock.measure { keystroke(step) } / .milliseconds(1))
          openThroughout = openThroughout && controller.slash != nil && !panel.isHidden
          shownRows.insert(panel.rows.count)
        }
        #expect(openThroughout, "the list was open through the 50")
        #expect(shownRows == [5, 9], "/h lists five rows, / nine")
        #expect(panel.applies - applies == 50, "the rows changed at each keystroke")
        #expect(controller.slashFilterRuns - filterRuns == 50)
        #expect(typedIn.text == "Line 150/")

        typedIn.deleteBackward()
        pageList.layoutIfNeeded()
        #expect(typedIn.text == "Line 150")
        var closed: [Double] = []
        var closedThroughout = true
        for step in 0..<50 {
          closed.append(clock.measure { keystroke(step) } / .milliseconds(1))
          closedThroughout = closedThroughout && controller.slash == nil
        }
        #expect(closedThroughout, "the list was closed through the 50")
        #expect(typedIn.text == "Line 150")
        let difference = median(open) - median(closed)
        print(
          "M3: 50 keystrokes (h, backspace) on 300 lines in line 150, to the list laid out: the list open runs"
            + " \(milliseconds(open)), median \(shown(median(open))) ms; closed runs \(milliseconds(closed)),"
            + " median \(shown(median(closed))) ms; difference \(shown(difference)) ms (Correction 6's 2 ms,"
            + " accepted missed, R20); the open median's bar 8.33 ms")
        #expect(median(open) < 8.33, "ms, a keystroke with the list open, one frame at 120 Hz")
      }

      /// A scroll with the list open (Correction 14): the 300-line page, the list open in line 150, 60 steps of 4
      /// points by `setContentOffset` without animation, each to the list laid out; the median beside the same 60 with
      /// the list closed, bar 1 ms between them; one placement a step with it open, none closed.
      @Test func a_scroll_with_the_list_open_is_within_a_millisecond() throws {
        let screen = try Screen.editing(longPage())
        let controller = screen.controller
        let typedIn = try caretInLine150(of: screen)
        let pageList = screen.list
        let clock = ContinuousClock()
        typedIn.insertText("/")
        pageList.layoutIfNeeded()
        let panel = try #require(controller.caretList)
        let start = pageList.contentOffset
        func scroll() -> [Double] {
          (1...60).map { step in
            clock.measure {
              pageList.setContentOffset(CGPoint(x: start.x, y: start.y + CGFloat(step) * 4), animated: false)
              pageList.layoutIfNeeded()
            } / .milliseconds(1)
          }
        }

        let placements = controller.caretListPlacements
        let open = scroll()
        let openPlacements = controller.caretListPlacements - placements
        #expect(controller.slash != nil && !panel.isHidden, "no scroll closes the list")
        #expect(openPlacements == 60, "one placement a step")

        typedIn.deleteBackward()
        #expect(controller.slash == nil)
        pageList.setContentOffset(start, animated: false)
        pageList.layoutIfNeeded()
        let closedFrom = controller.caretListPlacements
        let closed = scroll()
        #expect(controller.caretListPlacements == closedFrom, "nothing placed with the list closed")
        #expect(pageList.contentOffset.y == start.y + 240)
        let difference = median(open) - median(closed)
        print(
          "Scroll: 60 steps of 4 pt on 300 lines, to the list laid out: the list open runs \(milliseconds(open)),"
            + " median \(shown(median(open))) ms, \(openPlacements) placements; closed runs \(milliseconds(closed)),"
            + " median \(shown(median(closed))) ms; difference \(shown(difference)) ms (bar 1 ms)")
        #expect(difference < 1, "ms, a scroll step with the list open beside one with it closed")
      }
    }
  }
#endif
