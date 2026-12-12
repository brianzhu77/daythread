#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  extension OnScreen {
    /// What the phone's formatting bar costs (M10, the counts, Task 10 of 1f.4). On request only
    /// (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as `DateListCostTests`: a time holds only on the machine it was measured
    /// on. The figures are always printed. That a keystroke reads no row facts is a count, not a time:
    /// `FormattingBarTests.a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once`, asserted again here on the
    /// 300-line page.
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct BarCostTests {
      /// The 300-line page: `l0` … `l299`, each `Line <n>`; line 150's words `words150` when given.
      private func longPage(words150: String? = nil) throws -> Screen {
        let screen = try Screen.editing(
          (0..<300).map { block("l\($0)", "paragraph", text: $0 == 150 ? words150 ?? "Line 150" : "Line \($0)") })
        screen.controller.barPlacement = .accessory
        return screen
      }

      /// The screen's window put away at the end of a test: a window left up keeps its line and its keyboard, and the
      /// next test's keystrokes and Returns ran beside it (a Return with the bar read 6 ms over one without after the
      /// suite's earlier tests, 1.4 ms alone).
      private func putAway(_ screen: Screen) {
        screen.window.endEditing(true)
        screen.window.isHidden = true
      }

      /// The caret at the end of line 150 (`l150`), its row scrolled to the middle first, the bar shown for it.
      private func caretInLine150(of screen: Screen, words: String = "Line 150") throws -> LineTextView {
        screen.list.scrollToItem(at: IndexPath(item: 150, section: 0), at: .centeredVertically, animated: false)
        let focused = try screen.focus(150)
        #expect(focused.rowID == "l150")
        #expect(focused.text == words, "the line measured holds line 150's words")
        #expect(screen.controller.barState != nil, "the bar is shown for line 150")
        return focused
      }

      /// The run loop's turns until the focused line's typing group has closed, untimed: between his keystrokes the
      /// system closes the group, and the bar hears it (Ruling 10).
      private func settle(_ screen: Screen, _ typedIn: LineTextView) {
        _ = screen.wait(1) { (typedIn.undoManager?.groupingLevel ?? 0) == 0 }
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

      /// M10, the row facts: on the 300-line page with the caret in line 150, the median of 100 refreshes that each
      /// read the row facts (`press` asked on a copy twice, the style, `+`'s rule); bar 1 ms. The facts are read when
      /// the row differs from the one read last, so before each timed refresh another row's facts are read, untimed,
      /// by naming the line `l151` for one refresh and `l150` again. Beside it, printed: the four reads alone on the
      /// same page, as the refresh makes them.
      @Test func the_bar_s_row_facts_cost_under_a_millisecond() throws {
        let screen = try longPage()
        defer { putAway(screen) }
        let controller = screen.controller
        let measured = try caretInLine150(of: screen)
        let clock = ContinuousClock()
        var runs: [Double] = []
        var readsInTimed = 0
        let readsBefore = controller.barRowReads
        for _ in 0..<100 {
          measured.rowID = "l151"
          controller.refreshBar(for: measured)
          measured.rowID = "l150"
          let reads = controller.barRowReads
          runs.append(clock.measure { controller.refreshBar(for: measured) } / .milliseconds(1))
          readsInTimed += controller.barRowReads - reads
        }
        #expect(measured.text == "Line 150", "the line measured holds line 150's words")
        #expect(readsInTimed == 100, "each timed refresh read the row facts once")
        #expect(controller.barRowReads - readsBefore == 200, "and each untimed one once")
        #expect(controller.barState?.style == .body && controller.barState?.canIndent == true)

        // The same four reads alone, on the page as the controller holds it.
        let page = EditablePage(document: try #require(controller.document), pageDate: nil)
        let caret = EditablePage.Caret(block: "l150", offset: 8)
        var alone: [Double] = []
        var facts: (LineStyle?, Bool, Bool, Bool) = (nil, false, false, false)
        for _ in 0..<100 {
          alone.append(
            clock.measure {
              let found = page.lineStyle(of: "l150")
              facts = (
                found, page.canPress(.shiftTab, at: caret), page.canPress(.tab, at: caret),
                DocumentViewController.canInsert(style: found, selection: NSRange(location: 8, length: 0))
              )
            } / .milliseconds(1))
        }
        #expect(facts.0 == .body && !facts.1 && facts.2 && facts.3)
        print(
          "M10 row facts: 300 lines, the caret in line 150, 100 refreshes each reading the row facts: runs"
            + " \(milliseconds(runs)), median \(shown(median(runs))) ms (bar 1 ms); row reads in the timed"
            + " \(readsInTimed); the four reads alone: runs \(milliseconds(alone)), median \(shown(median(alone))) ms")
        #expect(median(runs) < 1, "ms, a refresh that reads the row facts")
      }

      /// M10, the keystroke's refresh: the median of 100 refreshes with the row's facts known (what a keystroke adds);
      /// bar 0.1 ms. Then the median of 100 refreshes that each change what the bar shows (`+` turned off and on by a
      /// selection of one character made and taken away, untimed, out of the line's delegate's hearing), each setting
      /// one item; the same bar. Beside them, in the same run, 100 pairs turn about (order alternating, the first of
      /// 101 dropped): one keystroke into line 150 with the bar (`.accessory`) and one with none (`.none`), each to the
      /// page laid out, the placement changed untimed before each; the median of the differences printed against the
      /// same 0.1 ms, not asserted (Ruling P24). A keystroke refreshes once with the bar, never without, and reads no row facts. The typing group's
      /// close (which refreshes through the undo notices when the undo state differs) falls outside each span.
      @Test func the_bar_s_refresh_costs_under_a_tenth_of_a_millisecond() throws {
        let screen = try longPage()
        defer { putAway(screen) }
        let controller = screen.controller
        let pageList = screen.list
        let typedIn = try caretInLine150(of: screen)
        let clock = ContinuousClock()
        // Undo on first, so the refreshes below find the state they show.
        typedIn.insertText(" ")
        settle(screen, typedIn)
        #expect(controller.barState?.canUndo == true)

        let refreshesBefore = controller.barRefreshes
        let readsBefore = controller.barRowReads
        var refreshes: [Double] = []
        for _ in 0..<100 {
          refreshes.append(clock.measure { controller.refreshBar(for: typedIn) } / .milliseconds(1))
        }
        #expect(controller.barRefreshes - refreshesBefore == 100)
        #expect(controller.barRowReads == readsBefore, "a refresh in the same row read the row facts")

        // A refresh that changes the state: the selection changed with the line's delegate away, so nothing refreshes
        // before the timed one, which turns `+` (Ruling 2) and so sets one item.
        let end = (typedIn.text as NSString).length
        let hearing = typedIn.delegate
        var changing: [Double] = []
        var flips = 0
        for step in 0..<100 {
          let selecting = step.isMultiple(of: 2)
          typedIn.delegate = nil
          typedIn.selectedRange = NSRange(location: selecting ? end - 1 : end, length: selecting ? 1 : 0)
          typedIn.delegate = hearing
          let wasOn = controller.formattingBar.insertItem.isEnabled
          changing.append(clock.measure { controller.refreshBar(for: typedIn) } / .milliseconds(1))
          if controller.formattingBar.insertItem.isEnabled != wasOn,
            controller.barState?.canInsert == !selecting
          {
            flips += 1
          }
        }
        #expect(flips == 100, "each timed refresh turned Insert block")
        #expect(controller.barRowReads == readsBefore, "a refresh in the same row read the row facts")
        #expect(typedIn.selectedRange == NSRange(location: end, length: 0))

        var withBar: [Double] = []
        var withoutBar: [Double] = []
        var refreshesWithBar = 0
        var refreshesWithout = 0
        var readsInKeystrokes = 0
        for pair in 0..<101 {
          // Which goes first alternates every pair, so neither side always follows the same switch of placement, nor
          // always types into the shorter line.
          let order: [BarPlacement] = pair.isMultiple(of: 2) ? [.accessory, .none] : [.none, .accessory]
          for placement in order {
            controller.barPlacement = placement
            settle(screen, typedIn)
            #expect(typedIn.isFirstResponder && controller.focusedLine === typedIn)
            let refreshed = controller.barRefreshes
            let reads = controller.barRowReads
            let time =
              clock.measure {
                typedIn.insertText("x")
                pageList.layoutIfNeeded()
              } / .milliseconds(1)
            readsInKeystrokes += controller.barRowReads - reads
            if placement == .accessory {
              refreshesWithBar += controller.barRefreshes - refreshed
              if pair > 0 { withBar.append(time) }
            } else {
              refreshesWithout += controller.barRefreshes - refreshed
              if pair > 0 { withoutBar.append(time) }
            }
          }
        }
        controller.barPlacement = .accessory
        #expect(typedIn.text == "Line 150 " + String(repeating: "x", count: 202))
        #expect(refreshesWithBar == 101, "one refresh a keystroke with the bar")
        #expect(refreshesWithout == 0, "no refresh without the bar")
        #expect(readsInKeystrokes == 0, "a keystroke read the row facts")
        let pairs = zip(withBar, withoutBar).map { $0 - $1 }
        print(
          "M10 refresh: 300 lines, the caret in line 150, 100 refreshes with the row known: runs"
            + " \(milliseconds(refreshes)), median \(shown(median(refreshes))) ms (bar 0.1 ms). 100 refreshes that"
            + " each set one item (Insert block): runs \(milliseconds(changing)), median \(shown(median(changing))) ms"
            + " (bar 0.1 ms). 100 pairs turn about, order alternating, the first of 101 dropped,"
            + " a keystroke to the page laid out: with the bar runs \(milliseconds(withBar)), median"
            + " \(shown(median(withBar))) ms; without runs \(milliseconds(withoutBar)), median"
            + " \(shown(median(withoutBar))) ms; with minus without, median of pairs \(shown(median(pairs))) ms (bar"
            + " 0.1 ms, printed, not asserted: Ruling P24); refreshes with the bar \(refreshesWithBar), without"
            + " \(refreshesWithout), row reads \(readsInKeystrokes)")
        #expect(median(refreshes) < 0.1, "ms, the keystroke's refresh")
        #expect(median(changing) < 0.1, "ms, a refresh that sets an item")
        // Ruling P24: the pairs' median is printed beside the 0.1 ms bar, not asserted. Over five runs it read from
        // -0.14 to +0.14 ms, wider than the bar, so it would fail one run in five on noise alone.
      }

      /// The toggle, printed with no bar: the median of 50 toggles of bold over line 150's first word, each to the page
      /// laid out (on, off, on …).
      @Test func the_toggle_is_printed() throws {
        let screen = try longPage()
        defer { putAway(screen) }
        let controller = screen.controller
        let pageList = screen.list
        let typedIn = try caretInLine150(of: screen)
        let clock = ContinuousClock()
        let word = NSRange(location: 0, length: 4)
        var runs: [Double] = []
        var toggled = 0
        for _ in 0..<50 {
          let target = try #require(controller.focusedLine)
          target.selectedRange = word
          var changed = false
          runs.append(
            clock.measure {
              changed = controller.toggle(.bold, in: target)
              pageList.layoutIfNeeded()
            } / .milliseconds(1))
          if changed { toggled += 1 }
          #expect(controller.focusedLine?.selectedRange == word, "the selection kept")
        }
        #expect(toggled == 50, "each toggle changed the line")
        #expect(controller.focusedLine?.text == "Line 150")
        #expect(typedIn.rowID == "l150")
        print(
          "Toggle: 300 lines, bold over line 150's first word, 50 toggles to the page laid out: runs"
            + " \(milliseconds(runs)), median \(shown(median(runs))) ms (no bar)")
      }

      /// Task 7's counts on the 300-line page (`a_keystroke_reads_no_row_facts_and_a_new_row_reads_them_once`), and
      /// the reviews' first: the row facts read across one Return at the end of line 150 and across one Tab; with the
      /// median of a Return with the bar against one without, turn about, 50 pairs, the order inside a
      /// pair alternating (printed, no bar).
      @Test func the_counts_and_a_return_with_the_bar() throws {
        let screen = try longPage()
        defer { putAway(screen) }
        let controller = screen.controller
        let pageList = screen.list
        let typedIn = try caretInLine150(of: screen)
        let undoing = try #require(typedIn.undoManager)
        typedIn.insertText("x")
        #expect(screen.wait { undoing.canUndo && undoing.groupingLevel == 0 && controller.barState?.canUndo == true })
        let reads = controller.barRowReads
        let refreshes = controller.barRefreshes

        for _ in 0..<3 { typedIn.insertText("y") }
        #expect(screen.wait { undoing.groupingLevel == 0 })
        #expect(controller.barRowReads == reads, "a keystroke read the row facts")
        #expect(controller.barRefreshes == refreshes + 3)
        typedIn.selectedRange = NSRange(location: 1, length: 0)
        #expect(controller.barRowReads == reads, "a caret move inside the row read the row facts")
        try screen.focus(151)
        #expect(controller.barRowReads == reads + 1)
        let back = try screen.focus(150)
        #expect(controller.barRowReads == reads + 2)
        // Line 150's words as they were, the caret at the end.
        back.selectedRange = NSRange(location: 8, length: 4)
        back.deleteBackward()
        settle(screen, back)
        #expect(back.text == "Line 150")
        #expect(back.selectedRange == NSRange(location: 8, length: 0))

        // One Return at the end of line 150.
        let beforeReturn = controller.barRowReads
        back.insertText("\n")
        _ = screen.list
        let returnReads = controller.barRowReads - beforeReturn
        let afterReturn = try #require(controller.focusedLine)
        #expect(afterReturn.rowID != "l150" && afterReturn.text == "")
        // Backspace joins it back: line 150 as it was.
        afterReturn.deleteBackward()
        _ = screen.list
        let joined = try #require(controller.focusedLine)
        #expect(joined.rowID == "l150" && joined.text == "Line 150")

        // One Tab: line 150 nested under line 149, the caret in the same row.
        let beforeTab = controller.barRowReads
        try screen.press(joined, "\t")
        _ = screen.list
        let tabReads = controller.barRowReads - beforeTab
        #expect(try screen.blocks().first { $0.id == "l149" }?.children.map(\.id) == ["l150"])
        let nested = try #require(controller.focusedLine)
        #expect(nested.rowID == "l150")
        try screen.press(nested, "\t", .shift)
        _ = screen.list
        #expect(try screen.blocks().count == 300)

        // A Return with the bar against one without, turn about; each joined back untimed.
        let clock = ContinuousClock()
        var withBar: [Double] = []
        var withoutBar: [Double] = []
        var readsWithBar: [Int] = []
        var readsWithout: [Int] = []
        for pair in 0..<51 {
          // Which goes first alternates every pair.
          let order: [BarPlacement] = pair.isMultiple(of: 2) ? [.accessory, .none] : [.none, .accessory]
          for placement in order {
            controller.barPlacement = placement
            let at = try #require(controller.focusedLine)
            settle(screen, at)
            #expect(at.rowID == "l150" && at.text == "Line 150" && at.selectedRange == NSRange(location: 8, length: 0))
            let counted = controller.barRowReads
            let time =
              clock.measure {
                at.insertText("\n")
                pageList.layoutIfNeeded()
              } / .milliseconds(1)
            let readsNow = controller.barRowReads - counted
            let split = try #require(controller.focusedLine)
            #expect(split.rowID != "l150" && split.text == "")
            split.deleteBackward()
            pageList.layoutIfNeeded()
            guard pair > 0 else { continue }
            if placement == .accessory {
              withBar.append(time)
              readsWithBar.append(readsNow)
            } else {
              withoutBar.append(time)
              readsWithout.append(readsNow)
            }
          }
        }
        controller.barPlacement = .accessory
        #expect(try screen.blocks().count == 300)
        let pairs = zip(withBar, withoutBar).map { $0 - $1 }
        print(
          "Counts on 300 lines: three keystrokes read \(0) row facts and refreshed 3 times; another row 1 read, back"
            + " 1. One Return at the end of line 150 read the row facts \(returnReads) times; one Tab \(tabReads)."
            + " Return, 50 pairs turn about (the first dropped), to the page laid out: with the bar runs"
            + " \(milliseconds(withBar)), median \(shown(median(withBar))) ms, row reads \(Set(readsWithBar));"
            + " without runs \(milliseconds(withoutBar)), median \(shown(median(withoutBar))) ms, row reads"
            + " \(Set(readsWithout)); with minus without, median of pairs \(shown(median(pairs))) ms (no bar)")
        #expect(returnReads == 1, "a Return reads the row facts once, with the caret on the new row (Ruling P25)")
        #expect(tabReads == 1, "a Tab reads them once, in redraw's refresh")
        #expect(readsWithBar.allSatisfy { $0 == returnReads })
        #expect(readsWithout.allSatisfy { $0 == 0 })
      }

      /// The reviews' second: a keystroke with a list from `+` open compares the line's words before the list with its
      /// anchor. 100 pairs turn about in line 150 (the first dropped, the order inside a pair alternating): `h` typed
      /// into a list from `+` against `h` typed into a typed `/`'s list, each list opened untimed just before and
      /// closed after, each keystroke to the page laid out; printed, no bar. A short line and one of about 2,000
      /// characters.
      @Test(arguments: [false, true])
      func a_keystroke_in_a_list_from_plus_beside_a_typed_one_is_printed(long: Bool) throws {
        defer { CaretList.forgetMeasuredHeights() }
        let filler = String(repeating: "word ", count: 400)
        let words = long ? "Line 150 " + filler.dropLast() : "Line 150"
        let screen = try longPage(words150: words)
        defer { putAway(screen) }
        let controller = screen.controller
        let pageList = screen.list
        let typedIn = try caretInLine150(of: screen, words: words)
        let end = (words as NSString).length
        let clock = ContinuousClock()

        /// One keystroke `h` into the list opened by `+` (true) or by a typed `/` (false); the line put back after.
        func keystroke(fromPlus: Bool) throws -> Double {
          if fromPlus {
            #expect(controller.openSlashFromButton(in: typedIn))
          } else {
            typedIn.insertText("/")
          }
          pageList.layoutIfNeeded()
          let panel = try #require(controller.caretList)
          #expect(controller.slash?.opener == (fromPlus ? .button : .typed) && !panel.isHidden)
          #expect(panel.rows.count == 9)
          let time =
            clock.measure {
              typedIn.insertText("h")
              pageList.layoutIfNeeded()
            } / .milliseconds(1)
          #expect(controller.slash?.query == "h" && panel.rows.count == 5, "the list open on h")
          controller.closeSlash()
          typedIn.deleteBackward()
          if !fromPlus { typedIn.deleteBackward() }
          pageList.layoutIfNeeded()
          #expect(typedIn.text == words && typedIn.selectedRange == NSRange(location: end, length: 0))
          #expect(controller.slash == nil)
          return time
        }

        // Every row measured first.
        _ = try keystroke(fromPlus: true)
        _ = try keystroke(fromPlus: false)
        let measures = CaretList.measuresRun
        var fromPlus: [Double] = []
        var typed: [Double] = []
        for pair in 0..<101 {
          let plusFirst = pair.isMultiple(of: 2)
          var plusTime = 0.0
          var typedTime = 0.0
          for side in plusFirst ? [true, false] : [false, true] {
            if side { plusTime = try keystroke(fromPlus: true) } else { typedTime = try keystroke(fromPlus: false) }
          }
          guard pair > 0 else { continue }
          fromPlus.append(plusTime)
          typed.append(typedTime)
        }
        #expect(CaretList.measuresRun == measures, "every row was measured before: no measure ran")
        let pairs = zip(fromPlus, typed).map { $0 - $1 }
        print(
          "Plus beside slash (\(end) characters in line 150): 100 pairs turn about on 300 lines, h typed into the open"
            + " list to the page laid out: from + runs \(milliseconds(fromPlus)), median \(shown(median(fromPlus)))"
            + " ms; typed / runs \(milliseconds(typed)), median \(shown(median(typed))) ms; plus minus slash, median"
            + " of pairs \(shown(median(pairs))) ms, medians' difference"
            + " \(shown(median(fromPlus) - median(typed))) ms (no bar)")
      }

      /// The reviews' third: opening Aa's menu asks `canSet` for each style but the line's own (counted through a bar
      /// whose `canSet` counts and asks the controller as the real one does). The median of 50 builds of
      /// `lineStyleMenu(for:)` with the caret in line 150; printed, no bar.
      @Test func aa_s_menu_is_printed() throws {
        let screen = try longPage()
        defer { putAway(screen) }
        let controller = screen.controller
        let typedIn = try caretInLine150(of: screen)
        let state = try #require(controller.barState)
        final class Asked { var count = 0 }
        let asked = Asked()
        let counting = FormattingBar(
          actions: FormattingBar.Actions(
            lineStyle: { _ in },
            canSet: { [weak controller] style in
              asked.count += 1
              return controller?.canSetLineStyle(style, in: typedIn) ?? false
            },
            insert: {}, outdent: {}, indent: {}, undo: {}, redo: {}, hideKeyboard: {}))
        let clock = ContinuousClock()
        var runs: [Double] = []
        var counts: Set<Int> = []
        var askedPerBuild: Set<Int> = []
        for _ in 0..<50 {
          var built: UIMenu?
          let before = asked.count
          runs.append(clock.measure { built = counting.lineStyleMenu(for: state) } / .milliseconds(1))
          counts.insert(built?.children.count ?? -1)
          askedPerBuild.insert(asked.count - before)
        }
        #expect(counts == [8], "the eight line styles")
        #expect(askedPerBuild == [7], "canSet asked for each style but the line's own (Body, checked)")
        print(
          "Aa's menu: 300 lines, the caret in line 150, 50 builds of lineStyleMenu(for:): runs \(milliseconds(runs)),"
            + " median \(shown(median(runs))) ms (no bar); canSet asked \(askedPerBuild) times a build")
      }
    }
  }
#endif
