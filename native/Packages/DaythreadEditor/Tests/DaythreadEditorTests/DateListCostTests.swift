#if canImport(UIKit)
  import DaythreadCore
  import Foundation
  import Testing
  import UIKit

  @testable import DaythreadEditor

  /// The app's today in these tests, and the 300-line page's day: a Thursday, never the device's.
  private let thursday = "2026-11-26"

  extension OnScreen {
    /// What the `@` list costs (M10, M4, and the first `@` of a page, Task 8 of 1f.3b). On request only
    /// (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as `SlashCostTests`: a time holds only on the machine it was measured
    /// on. The figures are always printed. That nothing is read, built or laid out with the lists closed is a count, not
    /// a time: `DateListOpenTests.a_keystroke_with_the_lists_closed_reads_no_date`.
    @MainActor
    @Suite(
      .enabled(
        if: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1",
        "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1"))
    struct DateListCostTests {
      /// One shared case of `dates/reading.json`: the query, and whether the web may still read it as a date (the list
      /// closes when it may not).
      private struct ReadingCase {
        let name: String
        let query: String
        let mayRead: Bool
        /// The date the query reads as against `anchor`; nil when it reads none.
        let date: String?
        let anchor: String
      }

      /// The first 50 cases of `fixtures/core/dates/reading.json`, in order.
      private func firstFiftyCases() throws -> [ReadingCase] {
        let text = try String(
          contentsOf: EditorFixtures.core.appending(path: "dates/reading.json"), encoding: .utf8)
        let entries = try #require(try JSON.parse(text).arrayValue)
        return try entries.prefix(50).map { entry in
          let fields = try #require(entry.objectValue)
          return ReadingCase(
            name: try #require(fields["name"]?.stringValue), query: try #require(fields["query"]?.stringValue),
            mayRead: try #require(fields["mayRead"]?.boolValue),
            date: fields["reading"]?.objectValue?["date"]?.stringValue,
            anchor: try #require(fields["anchor"]?.stringValue))
        }
      }

      /// The 300-line page: `l0` … `l299`, each `Line <n>`, the day page of `thursday`, today `thursday`.
      private func longPage() throws -> Screen {
        try Screen.editing((0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") }, today: thursday)
      }

      /// The caret at the end of line 150 (`l150`), its row scrolled to the middle first.
      private func caretInLine150(of screen: Screen) throws -> LineTextView {
        screen.list.scrollToItem(at: IndexPath(item: 150, section: 0), at: .centeredVertically, animated: false)
        let focused = try screen.focus(150)
        #expect(focused.rowID == "l150")
        #expect(focused.text == "Line 150")
        return focused
      }

      /// The words of `line` from `offset` to its end, as a range to replace.
      private func wordsAfter(_ offset: Int, in line: LineTextView) throws -> UITextRange {
        let from = try #require(line.position(from: line.beginningOfDocument, offset: offset))
        return try #require(line.textRange(from: from, to: line.endOfDocument))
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

      /// M10: the check every keystroke pays with the lists closed, `dateListOpening(in:after:)`, on the 300-line page
      /// with the caret in line 150: the median of 100 calls with a read of `x` (turned away by the inserted words), of
      /// 100 with a read of `@` (every gate passed, the trigger found) and of 100 with a read of `明天` that ends a
      /// composition (every gate passed, the reopening's match found); bar 0.1 ms each.
      @Test func the_at_check_costs_under_a_tenth_of_a_millisecond() throws {
        defer { CaretList.forgetMeasuredHeights() }
        let screen = try longPage()
        let controller = screen.controller
        let measured = try caretInLine150(of: screen)
        // His ` @` typed, then the list closed: the line holds the `@` just typed with the caret after it.
        measured.insertText(" ")
        measured.insertText("@")
        #expect(controller.dateList != nil)
        controller.closeDateList()
        #expect(controller.dateList == nil)
        #expect(measured.text == "Line 150 @", "the line measured holds line 150's words")
        #expect(measured.selectedRange == NSRange(location: 10, length: 0))
        let typedX = DocumentViewController.TypedRead(row: "l150", start: 9, inserted: "x", endsComposition: false)
        let typedAt = DocumentViewController.TypedRead(row: "l150", start: 9, inserted: "@", endsComposition: false)
        let clock = ContinuousClock()
        func runs(_ typed: DocumentViewController.TypedRead) -> (times: [Double], opened: [Int?]) {
          var times: [Double] = []
          var opened: [Int?] = []
          for _ in 0..<100 {
            var at: Int?
            times.append(clock.measure { at = controller.dateListOpening(in: measured, after: typed) } / .milliseconds(1))
            opened.append(at)
          }
          return (times, opened)
        }
        let xRuns = runs(typedX)
        let atRuns = runs(typedAt)

        // `明天` after the `@`, the list closed: the words a pinyin keyboard commits whole (Ruling 11's reopening).
        measured.insertText("明天")
        #expect(controller.dateList == nil)
        #expect(measured.text == "Line 150 @明天", "the line measured holds line 150's words")
        #expect(measured.selectedRange == NSRange(location: 12, length: 0))
        let typedMingtian = DocumentViewController.TypedRead(
          row: "l150", start: 10, inserted: "明天", endsComposition: true)
        let mingtianRuns = runs(typedMingtian)
        print(
          "M10: dateListOpening on 300 lines, the caret in line 150, 100 calls each: x runs"
            + " \(milliseconds(xRuns.times)), median \(shown(median(xRuns.times))) ms (bar 0.1 ms); @ runs"
            + " \(milliseconds(atRuns.times)), median \(shown(median(atRuns.times))) ms (bar 0.1 ms); 明天 ending a"
            + " composition runs \(milliseconds(mingtianRuns.times)), median \(shown(median(mingtianRuns.times))) ms"
            + " (bar 0.1 ms)")
        #expect(xRuns.opened.allSatisfy { $0 == nil }, "x opens nothing")
        #expect(atRuns.opened.allSatisfy { $0 == 9 }, "the @ opens at its offset")
        #expect(mingtianRuns.opened.allSatisfy { $0 == 9 }, "明天 committed reopens at the @ before it")
        #expect(median(xRuns.times) < 0.1, "ms, the check of a keystroke that is not a @")
        #expect(median(atRuns.times) < 0.1, "ms, the check of a typed @")
        #expect(median(mingtianRuns.times) < 0.1, "ms, the check of a composition ending in @明天")
      }

      /// What one pass over the 50 cases did.
      private struct Pass {
        var times: [Double] = []
        /// Per case: the list open after it (the control: whether any list was open).
        var openAfter: [Bool] = []
        var measures = 0
        var listsBuilt = 0
        /// Keystrokes that showed a row not shown before since the heights were forgotten: each measures once.
        var showedANewRow = 0
        /// Of those, the ones with no measuring list kept (the first after a close): each builds one.
        var builtAfterAClose = 0
        var dateReads = 0
        /// Per keystroke: whether a measure ran, and whether it showed a row not shown before.
        var measuredAt: [Bool] = []
        var newRowAt: [Bool] = []
        /// Per keystroke the list stayed open on: whether its rows were the ones the case's query reads as.
        var rowsFollowedTheQuery: [String] = []
      }

      /// M4 (Correction 8): on the 300-line page, `@` open in line 150; 50 keystrokes, each the query of a shared case
      /// of `dates/reading.json` (the first 50, in order) put in place of the query before it as one change, each to
      /// the page's list laid out; the median, bar one 120 Hz frame. A case the web may not read closes the list
      /// (counted); the `@` is then typed again, untimed, so the next case starts at an open list. Beside it, printed:
      /// the same 50 again with every row measured (no measure, asserted), and the same 50 changes in a line with no
      /// `@` (no list, no read, no measure).
      // The plan's Ruling 7 ("no keystroke builds a measuring list") fell in Task 4 (P18, P19): a date row is measured
      // as itself, once, in one measuring list kept while a list is shown and dropped when it hides. So the first pass
      // measures exactly the keystrokes that show a row not yet measured, and builds a list only for the first of them
      // after each close; the second measures nothing.
      @Test func a_keystroke_with_the_date_list_open_is_within_a_frame() throws {
        let cases = try firstFiftyCases()
        #expect(cases.count == 50)
        CaretList.forgetMeasuredHeights()
        defer { CaretList.forgetMeasuredHeights() }
        let screen = try longPage()
        let controller = screen.controller
        let typedIn = try caretInLine150(of: screen)
        let pageList = screen.list
        let clock = ContinuousClock()
        let today = try #require(LocalDate(thursday))
        // `Line 150 ` and then the `@` at 9, the query from 10; the control's words from 9.
        let atOffset = 9

        typedIn.insertText(" ")
        typedIn.insertText("@")
        pageList.layoutIfNeeded()
        let panel = try #require(controller.caretList)
        #expect(panel.rows.map(\.title) == ["Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29"])
        var seen = Set(panel.rows)
        // Each pass starts from the last case's query, so its first change (the empty query of `nothing`) is one.
        let lastCase = try #require(cases.last)
        typedIn.replace(try wordsAfter(atOffset + 1, in: typedIn), withText: lastCase.query)
        pageList.layoutIfNeeded()
        #expect(controller.dateList?.query == lastCase.query)
        seen.formUnion(panel.rows)

        /// The rows shown are the ones the case's query reads as: the four days for the empty query, the date read
        /// (titled as the web titles it) when the case was read against this page's day, the hint when nothing reads.
        func rowsFollow(_ readingCase: ReadingCase, _ rows: [CaretList.Row]) -> Bool {
          if readingCase.query.isEmpty {
            return rows.map(\.title) == ["Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29"]
          }
          guard readingCase.anchor == thursday else { return rows.count == 1 }
          guard let read = readingCase.date.flatMap(LocalDate.init) else {
            return rows.map(\.title) == [DateList.hintTitle]
          }
          return rows.map(\.title) == [DateLabels.pickerLabel(read, yearOf: today)]
        }

        func passWithTheList() throws -> Pass {
          var pass = Pass()
          var keptList = true
          for readingCase in cases {
            let range = try wordsAfter(atOffset + 1, in: typedIn)
            let measures = CaretList.measuresRun
            let built = CaretList.measuringListsBuilt
            let dateReads = controller.dateReadRuns
            pass.times.append(
              clock.measure {
                typedIn.replace(range, withText: readingCase.query)
                pageList.layoutIfNeeded()
              } / .milliseconds(1))
            pass.measures += CaretList.measuresRun - measures
            pass.measuredAt.append(CaretList.measuresRun > measures)
            pass.listsBuilt += CaretList.measuringListsBuilt - built
            pass.dateReads += controller.dateReadRuns - dateReads
            #expect(typedIn.text == "Line 150 @" + readingCase.query, "\(readingCase.name)")
            let open = controller.dateList != nil && !panel.isHidden
            pass.openAfter.append(open)
            let showsANewRow = open && panel.rows.contains(where: { !seen.contains($0) })
            pass.newRowAt.append(showsANewRow)
            if open {
              if !rowsFollow(readingCase, panel.rows) { pass.rowsFollowedTheQuery.append(readingCase.name) }
              if showsANewRow {
                pass.showedANewRow += 1
                if !keptList { pass.builtAfterAClose += 1 }
                keptList = true
              }
              seen.formUnion(panel.rows)
            } else {
              // The close dropped the kept measuring list (`hideCaretList`). The `@` typed again, untimed.
              keptList = false
              typedIn.replace(try wordsAfter(atOffset, in: typedIn), withText: "")
              typedIn.insertText("@")
              pageList.layoutIfNeeded()
              #expect(controller.dateList != nil && !panel.isHidden, "opened again after \(readingCase.name)")
            }
          }
          return pass
        }

        let first = try passWithTheList()
        let second = try passWithTheList()

        // The control: the `@` deleted, the same changes after `Line 150 `, emptied where the list closed above.
        typedIn.replace(try wordsAfter(atOffset, in: typedIn), withText: "")
        pageList.layoutIfNeeded()
        #expect(controller.dateList == nil)
        typedIn.replace(try wordsAfter(atOffset, in: typedIn), withText: lastCase.query)
        pageList.layoutIfNeeded()
        var control = Pass()
        for readingCase in cases {
          let range = try wordsAfter(atOffset, in: typedIn)
          let measures = CaretList.measuresRun
          let built = CaretList.measuringListsBuilt
          let dateReads = controller.dateReadRuns
          control.times.append(
            clock.measure {
              typedIn.replace(range, withText: readingCase.query)
              pageList.layoutIfNeeded()
            } / .milliseconds(1))
          control.measures += CaretList.measuresRun - measures
          control.listsBuilt += CaretList.measuringListsBuilt - built
          control.dateReads += controller.dateReadRuns - dateReads
          #expect(typedIn.text == "Line 150 " + readingCase.query, "\(readingCase.name)")
          control.openAfter.append(controller.dateList != nil || controller.slash != nil)
          if !readingCase.mayRead { typedIn.replace(try wordsAfter(atOffset, in: typedIn), withText: "") }
        }

        let closes = cases.filter { !$0.mayRead }.map(\.name)
        let pairs = zip(first.times, control.times).map { $0 - $1 }
        print(
          "M4: 50 keystrokes (the first 50 queries of dates/reading.json, each put in place of the last) on 300 lines"
            + " in line 150, to the list laid out: the list open, rows not yet measured: runs"
            + " \(milliseconds(first.times)), median \(shown(median(first.times))) ms (bar 8.33 ms), min"
            + " \(shown(first.times.min() ?? 0)) max \(shown(first.times.max() ?? 0)); measures \(first.measures) for"
            + " \(first.showedANewRow) keystrokes that showed a row not yet measured, measuring lists built"
            + " \(first.listsBuilt), date reads \(first.dateReads); closed by \(closes.count) cases \(closes)."
            + " Again, every row measured: runs \(milliseconds(second.times)), median \(shown(median(second.times)))"
            + " ms, measures \(second.measures), lists built \(second.listsBuilt). No @ (the control): runs"
            + " \(milliseconds(control.times)), median \(shown(median(control.times))) ms, measures"
            + " \(control.measures), lists built \(control.listsBuilt), date reads \(control.dateReads). First minus"
            + " the control, by keystroke: median \(shown(median(pairs))) ms; medians' difference"
            + " \(shown(median(first.times) - median(control.times))) ms")
        #expect(first.openAfter == cases.map(\.mayRead), "open through the first pass, but where a case closed it")
        #expect(second.openAfter == cases.map(\.mayRead), "open through the second pass, but where a case closed it")
        #expect(control.openAfter.allSatisfy { !$0 }, "no list through the control")
        #expect(first.showedANewRow > 0, "the first pass showed rows not yet measured")
        #expect(
          first.measuredAt == first.newRowAt,
          "a measure ran on a keystroke exactly when it showed a row not yet measured")
        #expect(first.measures == first.showedANewRow, "one measure for each keystroke that showed a new row")
        #expect(first.rowsFollowedTheQuery.isEmpty, "rows not the query's: \(first.rowsFollowedTheQuery)")
        #expect(second.rowsFollowedTheQuery.isEmpty, "rows not the query's: \(second.rowsFollowedTheQuery)")
        #expect(first.dateReads == 50 && second.dateReads == 50, "one date read a keystroke")
        #expect(
          first.listsBuilt == first.builtAfterAClose,
          "a measuring list built only for the first new row after a close: the one kept while the list shows")
        #expect(second.measures == 0, "every row measured: the second pass measures nothing")
        #expect(second.measuredAt.allSatisfy { !$0 })
        #expect(second.listsBuilt == 0)
        #expect(control.measures == 0 && control.listsBuilt == 0 && control.dateReads == 0)
        #expect(median(first.times) < 8.33, "ms, a keystroke with the date list open, one frame at 120 Hz")
      }

      /// A keystroke that changes the open `@` list's rows beside one that changes the open `/` list's rows, taken turn
      /// about on the 300-line page in line 150 (26 pairs, the first dropped, the order inside a pair alternating), each
      /// from the change to the page's list laid out as M4 times it; printed, no bar. Load moves both sides of a pair
      /// alike. Not a matched control: the date keystroke changes one row for another, the `/` one nine rows for five
      /// (or back), and each list is opened just before its keystroke. Every row is measured before the first pair:
      /// no measure runs.
      @Test func a_date_keystroke_beside_a_slash_keystroke_is_printed() throws {
        defer { CaretList.forgetMeasuredHeights() }
        let screen = try longPage()
        let controller = screen.controller
        let typedIn = try caretInLine150(of: screen)
        let pageList = screen.list
        let clock = ContinuousClock()
        // `Line 150 ` and then the `@` or the `/` at 9, its query from 10.
        let triggerOffset = 9
        typedIn.insertText(" ")

        /// The trigger typed after `Line 150 `, then `query` put in untimed: the list open on it.
        func open(_ trigger: String, at query: String) throws -> CaretList {
          typedIn.replace(try wordsAfter(triggerOffset, in: typedIn), withText: "")
          typedIn.insertText(trigger)
          if !query.isEmpty { typedIn.replace(try wordsAfter(triggerOffset + 1, in: typedIn), withText: query) }
          pageList.layoutIfNeeded()
          #expect(typedIn.text == "Line 150 " + trigger + query)
          return try #require(controller.caretList)
        }
        /// The query replaced by `query` as one change, timed to the page's list laid out; whether the rows changed.
        func keystroke(to query: String, in panel: CaretList) throws -> (time: Double, changed: Bool) {
          let range = try wordsAfter(triggerOffset + 1, in: typedIn)
          let before = panel.rows
          let time =
            clock.measure {
              typedIn.replace(range, withText: query)
              pageList.layoutIfNeeded()
            } / .milliseconds(1)
          return (time, panel.rows != before)
        }

        // Every row of both lists measured first: the dates `1/1` and `1/2`, the `/` list's nine rows and `/h`'s five.
        for (trigger, from, to) in [("@", "1/1", "1/2"), ("/", "", "h")] {
          let panel = try open(trigger, at: from)
          _ = try keystroke(to: to, in: panel)
          _ = try keystroke(to: from, in: panel)
        }
        let measures = CaretList.measuresRun
        var dates: [Double] = []
        var slashes: [Double] = []
        var everyKeystrokeChangedItsOpenList = true
        for pair in 0..<26 {
          // Which goes first alternates every pair, and each side's direction every two pairs, so neither side always
          // runs first nor always grows or always shrinks its rows.
          let dateFirst = pair.isMultiple(of: 2)
          let forward = (pair / 2).isMultiple(of: 2)
          var date: (time: Double, changed: Bool) = (0, false)
          var slash: (time: Double, changed: Bool) = (0, false)
          var dateOpen = false
          var slashOpen = false
          for side in dateFirst ? ["@", "/"] : ["/", "@"] {
            if side == "@" {
              let datePanel = try open("@", at: forward ? "1/1" : "1/2")
              date = try keystroke(to: forward ? "1/2" : "1/1", in: datePanel)
              dateOpen = controller.dateList != nil && !datePanel.isHidden
              #expect(datePanel.rows.map(\.title) == [forward ? "Sat, Jan 2, 2027" : "Fri, Jan 1, 2027"])
            } else {
              let slashPanel = try open("/", at: forward ? "" : "h")
              slash = try keystroke(to: forward ? "h" : "", in: slashPanel)
              slashOpen = controller.slash != nil && !slashPanel.isHidden
              #expect(slashPanel.rows.count == (forward ? 5 : 9))
            }
          }
          everyKeystrokeChangedItsOpenList =
            everyKeystrokeChangedItsOpenList && date.changed && dateOpen && slash.changed && slashOpen
          guard pair > 0 else { continue }
          dates.append(date.time)
          slashes.append(slash.time)
        }
        #expect(everyKeystrokeChangedItsOpenList, "each list was open and its rows changed on every timed keystroke")
        #expect(CaretList.measuresRun == measures, "every row was measured before: no measure ran")
        let pairs = zip(dates, slashes).map { $0 - $1 }
        print(
          "Date beside slash: 25 pairs turn about on 300 lines in line 150, to the list laid out: a date keystroke"
            + " (1/1 <-> 1/2) runs \(milliseconds(dates)), median \(shown(median(dates))) ms; a slash keystroke"
            + " (/ <-> /h) runs \(milliseconds(slashes)), median \(shown(median(slashes))) ms; date minus slash,"
            + " median of pairs \(shown(median(pairs))) ms (no bar); measures \(CaretList.measuresRun - measures)")
      }

      /// The first `@` of a page (P19, printed, no bar): on fresh screens of the 300-line page, the `@` that opens four
      /// days not yet measured (one measuring list built) against one that opens four days measured (none), in pairs
      /// whose order alternates; the first pair dropped. At the phone's width, and at 1024 (the badges shown).
      @Test(arguments: [CGFloat(390), 1024])
      func the_first_at_with_its_days_not_yet_measured_is_printed(width: CGFloat) throws {
        defer { CaretList.forgetMeasuredHeights() }
        let clock = ContinuousClock()
        let titles = ["Thu, Nov 26", "Fri, Nov 27", "Sat, Nov 28", "Sun, Nov 29"]
        func firstAt(measured: Bool) throws -> (time: Double, built: Int, measures: Int) {
          let screen = try Screen.editing(
            (0..<300).map { block("l\($0)", "paragraph", text: "Line \($0)") }, width: width, today: thursday)
          defer {
            screen.window.endEditing(true)
            screen.window.isHidden = true
          }
          let controller = screen.controller
          let typedIn = try caretInLine150(of: screen)
          let pageList = screen.list
          typedIn.insertText(" ")
          pageList.layoutIfNeeded()
          #expect(controller.caretList == nil, "no host before the first @")
          if !measured { CaretList.forgetMeasuredHeights() }
          let built = CaretList.measuringListsBuilt
          let measures = CaretList.measuresRun
          let time =
            clock.measure {
              typedIn.insertText("@")
              pageList.layoutIfNeeded()
            } / .milliseconds(1)
          let panel = try #require(controller.caretList)
          #expect(!panel.isHidden && controller.dateList != nil)
          #expect(panel.rows.map(\.title) == titles)
          #expect(panel.rows.allSatisfy { (width >= CaretListPlacement.wideFrom) == ($0.secondary != nil) })
          return (time, CaretList.measuringListsBuilt - built, CaretList.measuresRun - measures)
        }

        var notYet: [Double] = []
        var already: [Double] = []
        var counts: [String] = []
        for pair in 0..<22 {
          // The first pair opens its days not yet measured first, so the measured `@` of every pair finds its days in
          // the store.
          let measuredFirst = !pair.isMultiple(of: 2)
          let one = try firstAt(measured: measuredFirst)
          let other = try firstAt(measured: !measuredFirst)
          let (fresh, kept) = measuredFirst ? (other, one) : (one, other)
          #expect(fresh.built == 1 && fresh.measures == 1, "not yet measured: one list built, one measure")
          #expect(kept.built == 0 && kept.measures == 0, "measured: nothing built, nothing measured")
          counts.append("\(fresh.built)/\(fresh.measures)-\(kept.built)/\(kept.measures)")
          guard pair > 0 else { continue }
          notYet.append(fresh.time)
          already.append(kept.time)
        }
        let pairs = zip(notYet, already).map { $0 - $1 }
        print(
          "First @ (\(Int(width)) wide), 21 pairs on fresh screens of 300 lines, to the list laid out: four days not"
            + " yet measured runs \(milliseconds(notYet)), median \(shown(median(notYet))) ms; four days measured runs"
            + " \(milliseconds(already)), median \(shown(median(already))) ms; difference, median of pairs"
            + " \(shown(median(pairs))) ms (no bar); lists built/measures, new-measured, per pair \(counts)")
      }
    }
  }
#endif
