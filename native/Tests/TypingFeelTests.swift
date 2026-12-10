import DaythreadSync
import Foundation
import Synchronization
import UIKit
import XCTest

@testable import Daythread
@testable import DaythreadCore
@testable import DaythreadEditor
@testable import DaythreadUI

/// How typing feels on a long page (`native-phase-1.md` §10.7): the time from a keystroke to the list having laid
/// itself out again, for 50 characters typed into the 150th line of a page of 300, with the engine and a store on
/// disk real and a server that never answers, so no save's answer lands while it is measured. The same on a page of
/// 10 lines says what the page's length costs.
///
/// Each test types five runs and prints each run's time per keystroke and their median. Between keystrokes the
/// engine's state with the last one is drawn, as between his; the time to that is printed too, and not budgeted.
/// The budget holds only on the machine it was measured on: with `DAYTHREAD_FEEL_BUDGET=1` given to the test runner
/// (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1 xcodebuild test …`), a median over one and a half times the one measured
/// fails; otherwise the numbers are only printed, since CI's machines are slower and vary.
@MainActor
final class TypingFeelTests: XCTestCase {
  /// The medians measured on the machine that set the budget (Apple silicon, the iPhone 17 simulator on iOS 26.5,
  /// a Debug build), in milliseconds per keystroke: the median of five runs of this test, 2026-11-26.
  private static let measuredMedian = (longPage: 7.040, shortPage: 2.671)
  private static let keystrokes = 50
  private static let runs = 5
  /// Words and spaces, so the line's text view breaks and wraps them as it would his.
  private static let typing = Array(" and then")
  private static let today = LocalDate("2026-11-25")!

  private var storeURL: URL?
  private var server: TestServer?
  /// Beats for the whole test, so a wait sees a stall that began in the one before it.
  private var heartbeat: Heartbeat?
  /// What each keystroke's calls and wait covered, with the clock, so a held main thread is named by what it was in.
  private var spans: [CallSpan] = []

  /// The handler that prints a held main thread's stack is installed once for the process, at the first set-up, and
  /// never restored: a signal that arrives after a test ended finds the handler (which does nothing unless a heartbeat
  /// is armed), not the default action, which would end the process. The main thread's identity is kept for the
  /// heartbeat to signal; set-up runs on the main thread.
  override func setUp() async throws {
    StackDump.installOnce()
    StackDump.mainThread.store(UInt(bitPattern: pthread_self()), ordering: .relaxed)
    heartbeat = Heartbeat()
  }

  /// The server is never released: once the engine's save of what was typed is waiting on it, the engine touches the
  /// store no more, and the store goes.
  override func tearDown() async throws {
    // Awaited: once it returns, no ping and no signal can follow the test.
    await heartbeat?.stop()
    await server?.callHeld()
    if let storeURL {
      for suffix in ["", "-shm", "-wal"] {
        try? FileManager.default.removeItem(at: URL(fileURLWithPath: storeURL.path + suffix))
      }
    }
  }

  func test_typing_into_the_150th_line_of_300() async throws {
    let median = try await measureTyping(lines: 300, into: 150)
    try checkBudget(median, against: Self.measuredMedian.longPage)
  }

  func test_typing_into_the_5th_line_of_10() async throws {
    let median = try await measureTyping(lines: 10, into: 5)
    try checkBudget(median, against: Self.measuredMedian.shortPage)
  }

  /// The same two pages with the linked fixture's 602 links in the workspace (`workspace(…, linked: true)`): the
  /// index keeps every link it reads at each build (`native-phase-1e3b.md`, the fix wave's C1), held to the same budget.
  func test_typing_into_the_150th_line_of_300_with_links() async throws {
    let median = try await measureTyping(lines: 300, into: 150, linked: true)
    try checkBudget(median, against: Self.measuredMedian.longPage)
  }

  func test_typing_into_the_5th_line_of_10_with_links() async throws {
    let median = try await measureTyping(lines: 10, into: 5, linked: true)
    try checkBudget(median, against: Self.measuredMedian.shortPage)
  }

  /// The linked pages with the typed line a to-do row that draws the repeat mark and `Blocked by 2`
  /// (`typingWorkspace(…, marked: true)`, `native-phase-1e3c.md` Task 8, M5): what the day row's controls cost a
  /// keystroke, judged turn about against main (bars 10.56 and 4.0065 ms, one and a half times the measured medians).
  func test_typing_into_a_marked_150th_line_of_300() async throws {
    let median = try await measureTyping(lines: 300, into: 150, linked: true, marked: true)
    try checkBudget(median, against: Self.measuredMedian.longPage)
  }

  func test_typing_into_a_marked_5th_line_of_10() async throws {
    let median = try await measureTyping(lines: 10, into: 5, linked: true, marked: true)
    try checkBudget(median, against: Self.measuredMedian.shortPage)
  }

  /// The page of 300 with the typed line holding a date chip before its words (`typingWorkspace(…, chipped: true)`,
  /// `native-phase-1f1.md` Task 11): what a keystroke costs in a line whose first line's midline is read through its
  /// laid-out text (the grip's placement). Printed, not budgeted; judged turn about against main. On request only
  /// (`TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1`), as the budget pair: with no bar it proves nothing in an ordinary run, and
  /// a main thread stalled there would fail it.
  func test_typing_into_a_150th_line_of_300_holding_a_chip() async throws {
    try XCTSkipUnless(Self.budgetIsEnforced, "only when asked: TEST_RUNNER_DAYTHREAD_FEEL_BUDGET=1")
    _ = try await measureTyping(lines: 300, into: 150, chipped: true)
  }

  /// What a state costs the day screen's list reading on the marked page of 300 (M5's per-state figure): the page
  /// with words typed into the marked line, read by `ListReading` (every to-do row's facts through `RowFacts.of`)
  /// with the state's index built once, reusing the one before, as the screen's `todoIndex(of:)` keeps it. Twenty
  /// runs and their median, printed; judged turn about against main (the head within main's plus 1 ms).
  func test_the_list_reading_of_a_marked_page_per_state() throws {
    let variant = try XCTUnwrap(Self.variant, "DAYTHREAD_FEEL_DRAFT is placed, held or off")
    let workspace = try Self.typingWorkspace(page: 300, draft: variant != .off, linked: true, marked: true)
    let typed = try Self.withWordsTyped(" and then", into: 150, of: workspace)
    let page = try XCTUnwrap(typed.dayPage(Self.today), "today's page")
    let clock = ContinuousClock()
    let before = TodoIndex(workspace)
    var index: TodoIndex?
    let indexTime = clock.measure { index = TodoIndex(typed, reusing: before) }
    let stateIndex = try XCTUnwrap(index)
    var runs: [Double] = []
    var rowsRead = 0
    for _ in 0..<20 {
      var read: ListReading?
      let time = clock.measure {
        read = ListReading(of: page.document, pageDate: Self.today, in: typed, index: stateIndex, today: Self.today)
      }
      rowsRead = read?.facts.count ?? -1
      runs.append(time / .milliseconds(1))
    }
    XCTAssertEqual(rowsRead, 101, "every to-do row's facts: the 100 of the page and the marked line")
    print(
      "TypingFeel: list reading of a marked page per state, 300 lines, \(rowsRead) to-do rows, index reusing",
      "\(Self.shown([indexTime / .milliseconds(1)])) ms (not timed below); ListReading runs \(Self.shown(runs)),",
      "median \(Self.shown([Self.median(runs)])) ms")
  }

  /// The replica layouts the first draw of the marked page of 300 makes (`MarksReplica.rects`, one per row with marks
  /// laid out, counted by each cell's `replicaLayouts`), and what they cost together: the same calls replayed with
  /// each cell's marks and width, five times, the median of the totals. Printed, not budgeted: what a person waits
  /// for on opening the page, beside the first draw's own time.
  func test_the_replica_layouts_of_a_marked_page_s_first_draw() async throws {
    let (model, _, _) = try await model(page: 300, linked: true, marked: true)
    // The tear-down waits for the keystroke's save to be held by the server: a failure before the keystroke drops the
    // server instead, so the test fails at once with its message rather than waiting for a save that never comes.
    var typed = false
    defer { if !typed { server = nil } }
    let screen = DayViewController(model: model, holdSleep: neverEnding)
    let window = try feelWindow()
    window.rootViewController = UINavigationController(rootViewController: screen)
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    let firstDraw = ContinuousClock().measure {
      screen.updatePropertiesIfNeeded()
      window.layoutIfNeeded()
    }
    let list = try XCTUnwrap(screen.list)
    try reportTheReplicaLayouts(in: list, "first draw \(Self.shown([firstDraw / .milliseconds(1)])) ms")
    // Then the marked line brought to the middle of the screen, as the typing tests do before they type.
    let editor = try XCTUnwrap(screen.children.compactMap { $0 as? DocumentViewController }.first)
    let item = try XCTUnwrap(editor.orderedItems.firstIndex(of: .line("line-150")), "line 150 is listed")
    let scrolled = ContinuousClock().measure {
      list.scrollToItem(at: IndexPath(item: item, section: 0), at: .centeredVertically, animated: false)
      window.layoutIfNeeded()
    }
    try reportTheReplicaLayouts(in: list, "line 150 scrolled to \(Self.shown([scrolled / .milliseconds(1)])) ms")
    let marked = try XCTUnwrap(
      list.visibleCells.compactMap { $0 as? TodoBlockCell }.first { $0.line.rowID == "line-150" }, "line 150's cell")
    let marks = (marked.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText?.string
    XCTAssertEqual(marks, "Due tomorrow · \u{FFFC}\nBlocked by 2", "the marked line draws the repeat mark and its line")
    XCTAssertGreaterThan(marked.replicaLayouts, 0, "the marked line's cell ran the replica")
    // One keystroke, so a save is held by the server, which the tear-down waits for before it removes the store.
    let line = try XCTUnwrap(
      list.visibleCells.lazy.compactMap { Self.textView(in: $0) }.first { $0.text == Self.words(of: 150) }, "line 150")
    XCTAssertTrue(line.becomeFirstResponder())
    line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
    line.insertText(" ")
    typed = true
    window.layoutIfNeeded()
    window.endEditing(true)
  }

  /// The replica layouts the list's to-do cells have made so far, and those layouts replayed with each cell's marks
  /// and width now, five times, the median of the totals; printed.
  private func reportTheReplicaLayouts(in list: UICollectionView, _ place: String) throws {
    let cells = list.subviews.compactMap { $0 as? TodoBlockCell }
    let layouts = cells.reduce(0) { $0 + $1.replicaLayouts }
    let replayed = try cells.filter { $0.replicaLayouts > 0 }.map { cell in
      let configuration = try XCTUnwrap(cell.contentConfiguration as? UIListContentConfiguration)
      let content = try XCTUnwrap(cell.contentView as? UIListContentView)
      return (
        marks: try XCTUnwrap(configuration.secondaryAttributedText, "a cell that ran the replica draws marks"),
        width: try XCTUnwrap(MarksReplica.availableWidth(in: content)),
        properties: configuration.secondaryTextProperties
      )
    }
    let clock = ContinuousClock()
    let totals = (0..<Self.runs).map { _ in
      clock.measure {
        for cell in replayed {
          _ = MarksReplica.rects(
            of: cell.marks, width: cell.width, lineBreakMode: cell.properties.lineBreakMode,
            numberOfLines: cell.properties.numberOfLines)
        }
      } / .milliseconds(1)
    }
    XCTAssertGreaterThan(layouts, 0, "\(place): the rows with marks in view ran the replica")
    print(
      "TypingFeel: marked page of 300, \(place); \(cells.count) to-do cells, \(replayed.count) of them ran the",
      "replica, \(layouts) replica layouts in all; those cells' layouts replayed, totals \(Self.shown(totals)),",
      "median \(Self.shown([Self.median(totals)])) ms")
  }

  /// The day sheet's reading (M6, `native-phase-1e3c.md` Task 8): the picker of `todo-1` on the linked fixture
  /// (`largeWorkspace(tasks: true, linked: true)`), read as the day screen's reader reads it
  /// (`DayViewController.readSheet`: `TodoIndex(reusing:)`, then `TasksSheetReading.of`), off the main actor. Warm,
  /// the index the day screen lends (one of the same workspace) is reused; cold, none is. Per run and medians; the
  /// warm median against its bar (150 ms), the cold printed. Then the reader itself, lent that index, reads it once,
  /// and after `forget()` holds no index (a closed sheet keeps no year's index).
  func test_the_day_sheets_reading_on_a_large_workspace() async throws {
    let workspace = try Self.largeWorkspace(tasks: true, linked: true)
    let lent = TodoIndex(workspace)
    let runs = await Self.daySheetReadings(of: workspace, lent: lent)
    for run in runs {
      print(
        "TypingFeel: day sheet reading, picker of todo-1, warm \(Self.shown([run.warm])) ms, cold",
        "\(Self.shown([run.cold])) ms, \(run.options) options")
      XCTAssertEqual(run.options, 2_999, "every live to-do but todo-1")
    }
    let warm = Self.median(runs.map(\.warm))
    print(
      "TypingFeel: day sheet reading medians, warm (index lent) \(Self.shown([warm])) ms (bar",
      "\(Self.pickerBars.reading)), cold (no index) \(Self.shown([Self.median(runs.map(\.cold))])) ms")
    if Self.budgetIsEnforced {
      XCTAssertLessThanOrEqual(warm, Self.pickerBars.reading, "ms, the day sheet's reading with the index lent")
    }

    let harness = try await Harness(copy: workspace)
    let reader = OffMainReader<DayViewController.DaySheetAsked, DayViewController.DaySheetReading>(
      model: harness.model, read: DayViewController.readSheet, applied: { _, _, _ in }, needsUpdate: {},
      lend: { (workspace, lent, "one") })
    reader.appeared()
    reader.ask(DayViewController.DaySheetAsked(sheet: .blockerPicker(taskId: "todo-1"), opening: 1))
    try await until("the reader read the picker", deadline: .seconds(60)) { reader.readingsApplied == 1 }
    XCTAssertTrue(reader.holdsAnIndex, "a sheet up keeps the index it read")
    reader.forget()
    XCTAssertFalse(reader.holdsAnIndex, "after forget() the reader holds no index")
  }

  /// The day sheet's readings timed off the main thread; a function of its own for CI's compiler (Xcode 26.6), as
  /// `readingWithThePicker`.
  private static func daySheetReadings(of workspace: Workspace, lent: TodoIndex) async
    -> [(warm: Double, cold: Double, options: Int)]
  {
    let today = Self.today
    let count = Self.runs
    return await Task.detached { await Self.timeTheDaySheetReading(of: workspace, lent: lent, today: today, runs: count) }
      .value
  }

  /// Each run, cold (no index) then warm (`lent` reused), through the day screen's own `readSheet`, in milliseconds.
  nonisolated private static func timeTheDaySheetReading(
    of workspace: Workspace, lent: TodoIndex, today: LocalDate, runs: Int
  ) async -> [(warm: Double, cold: Double, options: Int)] {
    let clock = ContinuousClock()
    let from = OffMainReader<DayViewController.DaySheetAsked, DayViewController.DaySheetReading>.ReadFrom(
      workspace: workspace,
      asked: DayViewController.DaySheetAsked(sheet: .blockerPicker(taskId: "todo-1"), opening: 1), today: today)
    var results: [(warm: Double, cold: Double, options: Int)] = []
    for _ in 0..<runs {
      let coldStart = clock.now
      _ = await DayViewController.readSheet(from, nil)
      let cold = (clock.now - coldStart) / .milliseconds(1)
      let warmStart = clock.now
      let (_, read) = await DayViewController.readSheet(from, lent)
      let warm = (clock.now - warmStart) / .milliseconds(1)
      let options: Int
      if case .blockerPicker(let value?) = read.reading { options = value.options.count } else { options = -1 }
      results.append((warm, cold, options))
    }
    return results
  }

  /// The wait between keystrokes gives the state its time on the main actor, where the model receives it: a main
  /// thread stalled by something else (on CI, the keyboard's predictions answered more than a minute late while the
  /// whole app logged nothing for 36 s) is no state arriving late. Here the main thread is stalled past the wait's
  /// deadline while the state is on its way, as the model's would be.
  ///
  /// It fails a wait that counts the clock only because the main actor runs its jobs in the order they were queued:
  /// the wait's wake-up, queued 1 ms into the stall, runs before the state's delivery, queued at 200 ms, and finds
  /// the deadline gone. With the jobs taken in another order the state would be seen first and the old wait pass too.
  func test_a_main_thread_stalled_past_the_deadline_is_not_a_state_that_came_late() async throws {
    let state = Arrival()
    // Runs once the wait first sleeps, so the wait's own wake-up is queued behind it, before the state's.
    Task { Self.stallTheMainThread(for: .milliseconds(1_500)) }
    state.arrive(after: .milliseconds(200))
    try await until("the state reached the screen", deadline: .seconds(1)) { state.arrived }
  }

  /// The wait forgives a stall, not a late state: with the main thread free, a state that comes after the deadline
  /// fails the wait, and the message says it came late.
  func test_a_state_that_comes_after_the_deadline_fails_the_wait() async throws {
    let state = Arrival()
    state.arrive(after: .seconds(2))
    let failure = try await wait("the state reached the screen", deadline: .seconds(1)) { state.arrived }
    let message = try XCTUnwrap(failure, "a state 2 s late against a deadline of 1 s fails the wait")
    XCTAssertTrue(message.contains("ended by the deadline"), message)
    XCTAssertTrue(message.contains("it arrived late"), message)
    XCTAssertTrue(message.contains("s by the clock)"), "the clock's time beside the main thread's: \(message)")
  }

  /// A main thread that runs in chunks longer than a turn counts towards the deadline slowly; the wait still ends by
  /// the clock, says so, and does not wait a further two minutes for the state.
  func test_a_main_thread_busy_in_long_chunks_ends_the_wait_by_the_hard_stop() async throws {
    let busy = Task {
      while !Task.isCancelled {
        Self.stallTheMainThread(for: .milliseconds(300))
        try? await Task.sleep(nanoseconds: 1_000_000)
      }
    }
    defer { busy.cancel() }
    let clock = ContinuousClock()
    let started = clock.now
    let failure = try await wait("the state reached the screen", deadline: .seconds(30), hardStop: .seconds(2)) {
      false
    }
    let message = try XCTUnwrap(failure, "a state that never comes fails the wait")
    XCTAssertTrue(message.contains("ended by the hard stop of 2.0 s by the clock"), message)
    XCTAssertLessThan(clock.now - started, .seconds(10), "no further wait after the hard stop: \(message)")
  }

  /// A main thread held for long while a thread beside it ran is the app's or the test's own doing: the state that
  /// came after it is not forgiven silently. A whole process that stopped holds both, which a test cannot bring
  /// about from inside the process; that case is covered only by `outcomeOfMainStall`, tested below. On a machine
  /// that does not hold the budget (CI) the wait passes and warns: the stall there is not the app's to answer for.
  func test_a_main_thread_held_alone_warns_where_the_budget_is_not_enforced() async throws {
    var warnings: [String] = []
    let failure = try await waitThroughAStall(budgetEnforced: false) { warnings.append($0) }
    XCTAssertNil(failure, "the budget is not enforced: the wait passes")
    XCTAssertEqual(warnings.count, 1, "\(warnings)")
    let warning = try XCTUnwrap(warnings.first, "and says what it found")
    XCTAssertTrue(warning.hasPrefix("TypingFeel: main thread held"), warning)
    XCTAssertTrue(warning.contains("the main thread alone was held for"), warning)
    XCTAssertTrue(warning.contains("while waiting for the state after keystroke 1 of run 1"), warning)
  }

  func test_a_main_thread_held_alone_fails_a_wait_whose_state_arrived_where_the_budget_is_enforced() async throws {
    var warnings: [String] = []
    let failure = try await waitThroughAStall(budgetEnforced: true) { warnings.append($0) }
    let message = try XCTUnwrap(failure, "the main thread held alone for 1.5 s, past a limit of 1 s")
    XCTAssertTrue(message.contains("the main thread alone was held for"), message)
    XCTAssertTrue(message.contains("while waiting for the state after keystroke 1 of run 1"), message)
    XCTAssertEqual(warnings, [], "a failure is not also a warning")
  }

  /// Holds the main thread for 1.5 s while the state is on its way, and waits for it; skips when the machine itself
  /// stalled.
  private func waitThroughAStall(budgetEnforced: Bool, warn: @escaping (String) -> Void) async throws -> String? {
    let state = Arrival()
    let besideLimit = Duration.milliseconds(500)
    let started = ContinuousClock.now
    Task { Self.stallTheMainThread(for: .milliseconds(1_500)) }
    state.arrive(after: .milliseconds(200))
    let failure = try await wait(
      "the state reached the screen", deadline: .seconds(1), mainHeldLimit: .seconds(1), besideLimit: besideLimit,
      budgetEnforced: budgetEnforced, warn: warn, after: (index: 1, run: 1)
    ) { state.arrived }
    // On a loaded machine the heartbeat itself can miss its beats; the two cases cannot then be told apart here.
    let besideStall = try XCTUnwrap(heartbeat).longestStall(since: started)
    if besideStall > besideLimit {
      throw XCTSkip(
        "the machine was too loaded to tell a held main thread from a stopped process: the thread beside it stalled "
          + "for \(Self.seconds(besideStall)) s, past the \(Self.seconds(besideLimit)) s limit")
    }
    return failure
  }

  func test_the_rule_for_a_main_thread_held_alone_fails_warns_or_says_nothing() {
    let limits = (main: Duration.seconds(10), beside: Duration.seconds(1))
    func outcome(main: Duration, beside: Duration, enforced: Bool) -> MainStallOutcome {
      Self.outcomeOfMainStall(main: main, beside: beside, limits: limits, budgetEnforced: enforced)
    }
    XCTAssertEqual(outcome(main: .seconds(34), beside: .milliseconds(500), enforced: true), .fail)
    XCTAssertEqual(outcome(main: .seconds(34), beside: .milliseconds(500), enforced: false), .warn)
    XCTAssertEqual(outcome(main: .seconds(34), beside: .seconds(34), enforced: true), .nothing, "the process stopped")
    XCTAssertEqual(outcome(main: .seconds(34), beside: .seconds(34), enforced: false), .nothing, "the process stopped")
    XCTAssertEqual(outcome(main: .seconds(5), beside: .zero, enforced: true), .nothing, "a short stall")
    XCTAssertEqual(outcome(main: .seconds(5), beside: .zero, enforced: false), .nothing, "a short stall")
  }

  func test_a_stall_is_named_by_what_the_main_thread_was_doing() {
    let base = ContinuousClock.now
    func at(_ milliseconds: Int) -> ContinuousClock.Instant { base.advanced(by: .milliseconds(milliseconds)) }
    // Keystroke 3 of run 2: insertText 0-40 ms, layout 40-90, the wait 90-1,090, the layout after it 1,090-1,100.
    let spans = [
      CallSpan(place: .insertText, keystroke: 3, run: 2, start: at(0), end: at(40)),
      CallSpan(place: .layout, keystroke: 3, run: 2, start: at(40), end: at(90)),
      CallSpan(place: .wait, keystroke: 3, run: 2, start: at(90), end: at(1_090)),
      CallSpan(place: .layout, keystroke: 3, run: 2, start: at(1_090), end: at(1_100)),
    ]
    func named(_ from: Int, _ to: Int) -> String { Self.placesOfStall(from: at(from), to: at(to), in: spans) }

    XCTAssertEqual(
      named(5, 35), "inside insertText of keystroke 3 of run 2 (the call took 0.040 s, 0.030 s of the stall in it)")
    XCTAssertEqual(
      named(50, 80),
      "inside the list's layout of keystroke 3 of run 2 (the call took 0.050 s, 0.030 s of the stall in it)")
    XCTAssertEqual(
      named(200, 900),
      "while waiting for the state after keystroke 3 of run 2 (the wait took 1.000 s, 0.700 s of the stall in it)")
    XCTAssertEqual(
      named(1_095, 1_099),
      "inside the list's layout of keystroke 3 of run 2 (the call took 0.010 s, 0.004 s of the stall in it)")
    XCTAssertEqual(
      named(20, 60),
      "inside insertText of keystroke 3 of run 2 (the call took 0.040 s, 0.020 s of the stall in it) and "
        + "inside the list's layout of keystroke 3 of run 2 (the call took 0.050 s, 0.020 s of the stall in it)",
      "a stall across two calls names each with its share")
    XCTAssertEqual(named(2_000, 2_500), "outside every call the test recorded (the setup, or between keystrokes)")
  }

  func test_a_wait_with_no_stall_records_nothing() async throws {
    let state = Arrival()
    state.arrive(after: .milliseconds(100))
    var warnings: [String] = []
    let failure = try await wait(
      "the state reached the screen", deadline: .seconds(5), mainHeldLimit: .seconds(1), besideLimit: .milliseconds(500),
      warn: { warnings.append($0) }
    ) { state.arrived }
    XCTAssertNil(failure)
    XCTAssertEqual(warnings, [], "no warning was printed")
  }

  /// A call that takes long is a stall too, though no wait sees it: the call is one stretch of the main thread. It is
  /// held alone when the heartbeat beside it ran through it, and reported as the wait's stall is.
  func test_a_long_call_held_alone_warns_or_fails_and_is_named() throws {
    let base = ContinuousClock.now
    let limits = (main: Duration.seconds(10), beside: Duration.seconds(1))
    let insert = CallSpan(
      place: .insertText, keystroke: 4, run: 1, start: base, end: base.advanced(by: .seconds(34)))
    let layout = CallSpan(
      place: .layout, keystroke: 4, run: 1, start: base, end: base.advanced(by: .seconds(12)))

    let warned = try XCTUnwrap(
      Self.stallOfCall(insert, beside: .milliseconds(20), limits: limits, budgetEnforced: false))
    XCTAssertEqual(warned.outcome, .warn)
    XCTAssertTrue(
      warned.message.hasPrefix("inside insertText of keystroke 4 of run 1, which took 34.0 s"), warned.message)
    let failed = try XCTUnwrap(
      Self.stallOfCall(insert, beside: .milliseconds(20), limits: limits, budgetEnforced: true))
    XCTAssertEqual(failed.outcome, .fail)
    XCTAssertEqual(failed.message, warned.message)
    let inLayout = try XCTUnwrap(
      Self.stallOfCall(layout, beside: .zero, limits: limits, budgetEnforced: true))
    XCTAssertTrue(inLayout.message.hasPrefix("inside the list's layout of keystroke 4 of run 1, which took 12.0 s"))

    let short = CallSpan(place: .insertText, keystroke: 4, run: 1, start: base, end: base.advanced(by: .milliseconds(40)))
    XCTAssertNil(Self.stallOfCall(short, beside: .zero, limits: limits, budgetEnforced: true), "a short call")
    XCTAssertNil(
      Self.stallOfCall(insert, beside: .seconds(30), limits: limits, budgetEnforced: true), "the process stopped")
  }

  /// A main thread that has not answered for longer than the threshold has its stack printed, once, by a signal sent
  /// to it from the heartbeat's thread. The stack's text is not asserted.
  func test_a_main_thread_held_past_the_threshold_has_its_stack_printed_once() async throws {
    try Self.skipUnderADebugger()
    let before = StackDump.count.load(ordering: .relaxed)
    // The test's own heartbeat stands in for the one of set-up: two would each print the stack.
    await heartbeat?.stop()
    heartbeat = Heartbeat(stackAfter: .seconds(1))
    Task { Self.stallTheMainThread(for: .seconds(6)) }
    // Runs once the stall is over: the main actor takes the stall's job first.
    try await Task.sleep(nanoseconds: 10_000_000)
    XCTAssertEqual(StackDump.count.load(ordering: .relaxed) - before, 1, "the stack was printed once, not more")
  }

  /// A signal that arrives when no heartbeat is armed (one that was sent as its test ended) prints nothing, and the
  /// process lives: the handler stays installed for the life of the process.
  func test_a_signal_with_no_heartbeat_armed_prints_nothing_and_the_process_lives() async throws {
    try Self.skipUnderADebugger()
    await heartbeat?.stop()
    let before = StackDump.count.load(ordering: .relaxed)
    pthread_kill(pthread_self(), SIGUSR1)
    XCTAssertEqual(StackDump.count.load(ordering: .relaxed), before, "nothing printed while nothing is armed")
  }

  /// The two tests that send the main thread a signal on every run: under a debugger the signal stops the run.
  private static func skipUnderADebugger() throws {
    if isBeingTraced {
      throw XCTSkip("a debugger is attached: SIGUSR1 to the main thread would stop the run")
    }
  }

  /// Whether a debugger traces this process (`P_TRACED` in the kernel's process info).
  private static var isBeingTraced: Bool {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&name, u_int(name.count), &info, &size, nil, 0) == 0 else { return false }
    return info.kp_proc.p_flag & P_TRACED != 0
  }

  @MainActor private final class Arrival {
    var arrived = false

    /// Arrives on the main actor after `delay`, queued from a thread off it.
    func arrive(after delay: Duration) {
      let nanoseconds = UInt64(delay / .nanoseconds(1))
      Task.detached { [self] in
        try? await Task.sleep(nanoseconds: nanoseconds)
        await MainActor.run { self.arrived = true }
      }
    }
  }

  private static func stallTheMainThread(for duration: Duration) {
    let clock = ContinuousClock()
    let end = clock.now.advanced(by: duration)
    while clock.now < end {}
  }

  /// The strip's cost on a large workspace (`native-phase-1.md` §12.6): 3,000 to-dos on 300 day pages of 10 rows, 200
  /// chips, 100 to-dos set aside and 100 due with no row today. Prints the time to build the index and the time of
  /// the facts of today read from it, per run and their medians; not budgeted.
  func test_the_strips_facts_on_a_large_workspace() throws {
    let todayRows = (1...10).map { Self.todoRow("line-\($0)", "todo-\($0)", on: Self.today, words: Self.words(of: $0)) }
    let workspace = try Self.workspace(
      todayLines: todayRows, todayTasks: (1...10).map { Self.todo("todo-\($0)") }, pastRows: 10, chips: 200,
      chipsToday: 3)
    XCTAssertEqual(workspace.pages.count, 300)
    XCTAssertEqual(workspace.tasks.count, 3_000)

    let clock = ContinuousClock()
    var indexRuns: [Double] = []
    var factsRuns: [Double] = []
    var facts = DayFacts.none
    for _ in 0..<Self.runs {
      var index: TodoIndex?
      let indexTime = clock.measure { index = TodoIndex(workspace) }
      let built = try XCTUnwrap(index)
      let factsTime = clock.measure {
        facts = DayFacts.of(day: Self.today, in: workspace, index: built, today: Self.today)
      }
      indexRuns.append(indexTime / .milliseconds(1))
      factsRuns.append(factsTime / .milliseconds(1))
      print("TypingFeel: facts index \(Self.shown(indexRuns.suffix(1))) ms, facts \(Self.shown(factsRuns.suffix(1))) ms")
    }
    print(
      "TypingFeel: facts index median \(Self.shown([Self.median(indexRuns)])) ms, facts median",
      "\(Self.shown([Self.median(factsRuns)])) ms, of 3,000 to-dos on 300 pages")
    XCTAssertEqual(facts.notToday?.rows.count, 100, "the to-dos set aside")
    XCTAssertEqual(facts.dueSoon.count, 100, "the to-dos due with no row today")
    XCTAssertNotNil(facts.events, "the events of today")
  }

  /// The day draft's cost on a large workspace (`native-phase-1d2a.md`, Task 13): 3,000 to-dos on 300 day pages of 10
  /// rows and a stored draft of 20 decided items on each of the 365 days before today (10 carried to-dos and 10 lines,
  /// 5 of them with `from`, 2 of recipe 3), today's draft holding 20 open suggestions (10 carried to-dos, 5 new
  /// to-dos, 5 lines, one of recipe 3 with no `from`). Prints the time to build the index whole (the first state of a
  /// run), the time of the draft view read from it, and the time of an index that reuses the one before it (every
  /// later state), per run and their medians; not budgeted.
  func test_the_draft_view_on_a_large_workspace() throws {
    let workspace = try Self.largeWorkspace()
    XCTAssertEqual(workspace.tasks.count, 3_000)
    XCTAssertEqual(workspace.pages.filter { $0.type == "daily" }.count, 300)
    XCTAssertEqual(workspace.pages.filter { $0.type == "draft" }.count, Self.yearOfDrafts + 1)
    let page = try XCTUnwrap(workspace.dayPage(Self.today))

    let clock = ContinuousClock()
    var indexRuns: [Double] = []
    var viewRuns: [Double] = []
    var reusingRuns: [Double] = []
    var view: DraftView?
    for _ in 0..<Self.runs {
      var index: TodoIndex?
      let indexTime = clock.measure { index = TodoIndex(workspace) }
      let built = try XCTUnwrap(index)
      let viewTime = clock.measure { view = DraftView.of(page: page, in: workspace, index: built) }
      let reusingTime = clock.measure { _ = TodoIndex(workspace, reusing: built) }
      indexRuns.append(indexTime / .milliseconds(1))
      viewRuns.append(viewTime / .milliseconds(1))
      reusingRuns.append(reusingTime / .milliseconds(1))
      print(
        "TypingFeel: draft index \(Self.shown(indexRuns.suffix(1))) ms, view \(Self.shown(viewRuns.suffix(1))) ms,",
        "index reusing \(Self.shown(reusingRuns.suffix(1))) ms")
    }
    print(
      "TypingFeel: draft index median \(Self.shown([Self.median(indexRuns)])) ms, view median",
      "\(Self.shown([Self.median(viewRuns)])) ms, index reusing median \(Self.shown([Self.median(reusingRuns)])) ms,",
      "of 3,000 to-dos on 300 pages and \(Self.yearOfDrafts) stored drafts")
    XCTAssertEqual(view?.suggestions.count, 20, "the suggestions of today's draft")
  }

  /// The large workspace of the draft view's test: 3,000 to-dos on 300 day pages of 10 rows, 200 chips, 100 set aside,
  /// 100 due, today's draft of 20 open suggestions and a stored draft on each of the 365 days before today; with
  /// `tasks`, the Tasks fixture added (`workspace(…, tasks:)`); with `linked`, its links too (`workspace(…, linked:)`).
  private static func largeWorkspace(tasks: Bool = false, linked: Bool = false) throws -> Workspace {
    let todayRows = (1...10).map { todoRow("line-\($0)", "todo-\($0)", on: today, words: words(of: $0)) }
    let fixture = DraftFixture(pastDays: yearOfDrafts) { offered in
      var items = (0..<10).map { carriedItem("c\($0)", offered[$0], anchor: "line-\($0 % 5 + 1)", state: "open") }
      items += (0..<5).map { lineItem("n\($0)", words: "New to-do \($0)", type: "task", anchor: "line-5", state: "open") }
      items += (0..<4).map {
        lineItem("l\($0)", words: "Carried line \($0)", anchor: "line-7", state: "open", from: "line-gone-\($0)", recipe: 5)
      }
      items.append(lineItem("l4", words: "Gym", anchor: "line-7", state: "open", recipe: 3))
      return items
    }
    return try workspace(
      todayLines: todayRows, todayTasks: (1...10).map { todo("todo-\($0)") }, pastRows: 10, chips: 200,
      chipsToday: 3, drafts: fixture, tasks: tasks, linked: linked)
  }

  // MARK: Tasks

  /// The Tasks screen's reading on a year's workspace (`native-phase-1e1.md`, Task 8): the large workspace of
  /// `test_the_draft_view_on_a_large_workspace` with the Tasks fixture (`tasks: true`). Each run, on a thread off the
  /// main one as the screen's reader runs: the index with ancestry built whole, then reusing that one (every state
  /// after the first), then `Open` and `Upcoming` read from it; per run and their medians, and the sums a state costs
  /// (the index reusing plus one list). Not budgeted: the bar (150 ms a sum) is read from the printed medians. Then the
  /// same on the variant whose due dates are spread over the 60 days (`spreadingDueDates`), printed as `spread`: the
  /// brief's fixture puts 2,910 rows on tomorrow, which no real year would.
  func test_the_tasks_reading_on_a_large_workspace() async throws {
    let workspace = try Self.largeWorkspace(tasks: true)
    try Self.expectTheTasksLists(of: workspace)
    let spread = try Self.spreadingDueDates(of: workspace)
    let index = TodoIndex(spread, ancestry: true)
    let open = TaskLists.of(.open, in: spread, index: index, today: Self.today, holding: [])
    let upcoming = TaskLists.of(.upcoming, in: spread, index: index, today: Self.today, holding: [])
    let upcomingRows = upcoming.sections.map(\.rows.count)
    print(
      "TypingFeel: tasks fixture spread, Open \(open.sections.reduce(0) { $0 + $1.rows.count }) rows; Upcoming",
      "\(upcoming.sections.count) dates, \(upcomingRows.reduce(0, +)) rows, by date \(upcomingRows)")
    XCTAssertEqual(open.sections.reduce(0) { $0 + $1.rows.count }, 2_760, "Open is the same")
    XCTAssertEqual(upcoming.sections.count, 60, "Upcoming's dates are the same 60")
    XCTAssertLessThan(upcomingRows.max() ?? 0, 100, "no date holds most of the to-dos")
    XCTAssertEqual(upcomingRows.reduce(0, +), 3_358, "Upcoming's rows, spread")
    await Self.reportTheTasksReading(named: "", of: workspace)
    await Self.reportTheTasksReading(named: " spread", of: spread)
  }

  /// One fixture's reading, timed off the main thread and printed. A function of its own, called once per fixture:
  /// CI's compiler (Xcode 26.6) refuses a detached task that takes a value bound by a loop's tuple pattern ("pattern
  /// that the region-based isolation checker does not understand how to check").
  private static func reportTheTasksReading(named name: String, of fixture: Workspace) async {
    let today = Self.today
    let count = Self.runs
    let runs = await Task.detached { Self.timeTheTasksReading(of: fixture, today: today, runs: count) }.value
    for run in runs {
      print(
        "TypingFeel: tasks reading\(name), index whole \(Self.shown([run.whole])) ms, index reusing",
        "\(Self.shown([run.reusing])) ms, Open \(Self.shown([run.open])) ms, Upcoming \(Self.shown([run.upcoming])) ms")
    }
    let openSums = runs.map { $0.reusing + $0.open }
    let upcomingSums = runs.map { $0.reusing + $0.upcoming }
    print(
      "TypingFeel: tasks reading\(name) medians, index whole \(Self.shown([Self.median(runs.map(\.whole))])) ms,",
      "index reusing \(Self.shown([Self.median(runs.map(\.reusing))])) ms, Open",
      "\(Self.shown([Self.median(runs.map(\.open))])) ms, Upcoming \(Self.shown([Self.median(runs.map(\.upcoming))]))",
      "ms; a state (index reusing plus the list): Open runs \(Self.shown(openSums)), median",
      "\(Self.shown([Self.median(openSums)])) ms; Upcoming runs \(Self.shown(upcomingSums)), median",
      "\(Self.shown([Self.median(upcomingSums)])) ms")
  }

  /// The Tasks list on the main actor with the same workspace (`TasksList` in a phone-wide window): the first `apply`
  /// of `Open` with every row of it and the layout after it, each run on a new list; then a state with one to-do's due
  /// date changed: the reading's key compare, the `apply`, the layout, and their sum. The key compare is of two
  /// workspaces equal in content as `model.workspace` gives them with a tick pending (each call predicts the tick
  /// again, so the to-dos' list is of storage of its own and the pages' is shared); a stricter variant, two workspaces
  /// built apart (no storage shared at all), is printed beside it and not summed. The same for `Upcoming`. Per run and
  /// medians; not budgeted (the bars, 100 ms the first and 16 ms the sum, are read from the printed medians). The
  /// change reconfigures `Open`'s one row of that to-do and no other.
  func test_the_tasks_list_on_a_large_workspace() throws {
    let workspace = try Self.largeWorkspace(tasks: true)
    let twin = try Self.largeWorkspace(tasks: true)
    try Self.expectTheTasksLists(of: workspace)
    let tick: JSONValue = .object([
      "type": .string("task-status"), "taskId": .string("todo-2"), "status": .string("done"),
      "today": .string(Self.today.value),
    ])
    let pending = (workspace.predicting(tick), workspace.predicting(tick))
    XCTAssertNotEqual(pending.0, workspace, "the tick is predicted")
    let index = TodoIndex(workspace, ancestry: true)
    let laterDue = try XCTUnwrap(LocalDate("2026-11-30"))
    let changed = try Self.changingDueDate(of: "todo-1", to: laterDue, in: workspace)
    XCTAssertNotEqual(changed, workspace)
    let changedIndex = TodoIndex(changed, reusing: index, ancestry: true)
    // Then a to-do set aside: it leaves `Open` (the list's rows change), and in `Upcoming` its row changes in place
    // (` · Not today`). In `Upcoming` the due date's change above moves its to-do to another date.
    let left = try Self.settingAside("todo-3", in: changed)
    let leftIndex = TodoIndex(left, reusing: changedIndex, ancestry: true)
    let clock = ContinuousClock()
    for view in [TaskLists.View.open, .upcoming] {
      let before = TaskLists.of(view, in: workspace, index: index, today: Self.today, holding: [])
      let after = TaskLists.of(view, in: changed, index: changedIndex, today: Self.today, holding: [])
      let afterLeaving = TaskLists.of(view, in: left, index: leftIndex, today: Self.today, holding: [])
      let rowCount = before.sections.reduce(0) { $0 + $1.rows.count }
      var firstRuns: [Double] = []
      var compareRuns: [Double] = []
      var apartRuns: [Double] = []
      var applyRuns: [Double] = []
      var layoutRuns: [Double] = []
      var leavingRuns: [Double] = []
      for _ in 0..<Self.runs {
        let window = try testWindow(width: 402)
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let list = TasksList()
        list.selectedView = view
        list.collectionView.frame = root.view.bounds
        root.view.addSubview(list.collectionView)
        window.layoutIfNeeded()
        let first = clock.measure {
          list.apply(before)
          window.layoutIfNeeded()
        }
        XCTAssertGreaterThan(list.collectionView.visibleCells.count, 10, "a screen of rows is drawn")
        var same = false
        let compare = clock.measure { same = pending.0 == pending.1 }
        XCTAssertTrue(same, "the two workspaces with the tick pending are equal in content")
        let apart = clock.measure { same = workspace == twin }
        XCTAssertTrue(same, "the two workspaces built apart are equal in content")
        // Which path each change takes, by the snapshots built: in place none, a change of the listed rows one.
        let builtBefore = list.snapshotsApplied
        let applied = clock.measure { list.apply(after) }
        let laidOut = clock.measure { window.layoutIfNeeded() }
        XCTAssertEqual(
          list.snapshotsApplied - builtBefore, view == .open ? 0 : 1,
          "the due date's change: in place in Open, a move to another date in Upcoming")
        if view == .open {
          XCTAssertEqual(list.reconfigured, after.rows(of: "todo-1"), "the changed to-do's row alone is redrawn")
        }
        let builtBeforeLeaving = list.snapshotsApplied
        let leaving = clock.measure {
          list.apply(afterLeaving)
          window.layoutIfNeeded()
        }
        XCTAssertEqual(afterLeaving.lists("todo-3"), view == .upcoming, "set aside, it leaves Open alone")
        XCTAssertEqual(
          list.snapshotsApplied - builtBeforeLeaving, view == .open ? 1 : 0,
          "set aside: it leaves Open, and its row changes in place in Upcoming")
        leavingRuns.append(leaving / .milliseconds(1))
        firstRuns.append(first / .milliseconds(1))
        compareRuns.append(compare / .milliseconds(1))
        apartRuns.append(apart / .milliseconds(1))
        applyRuns.append(applied / .milliseconds(1))
        layoutRuns.append(laidOut / .milliseconds(1))
      }
      let sums = (0..<Self.runs).map { compareRuns[$0] + applyRuns[$0] + layoutRuns[$0] }
      print(
        "TypingFeel: tasks list \(TaskLists.label(view)), \(rowCount) rows in \(before.sections.count) sections; first",
        "apply and layout runs \(Self.shown(firstRuns)), median \(Self.shown([Self.median(firstRuns)])) ms")
      print(
        "TypingFeel: tasks list \(TaskLists.label(view)), a due date changed: key compare with a tick pending runs",
        "\(Self.shown(compareRuns)), median \(Self.shown([Self.median(compareRuns)])) ms; apply runs",
        "\(Self.shown(applyRuns)), median \(Self.shown([Self.median(applyRuns)])) ms; layout runs",
        "\(Self.shown(layoutRuns)), median \(Self.shown([Self.median(layoutRuns)])) ms; their sum runs",
        "\(Self.shown(sums)), median \(Self.shown([Self.median(sums)])) ms; not summed, key compare built apart runs",
        "\(Self.shown(apartRuns)), median \(Self.shown([Self.median(apartRuns)])) ms")
      print(
        "TypingFeel: tasks list \(TaskLists.label(view)), a to-do set aside: apply and layout runs",
        "\(Self.shown(leavingRuns)), median \(Self.shown([Self.median(leavingRuns)])) ms")
    }
  }

  /// The bars of the picker's cost (§17.8's 1e.3b rows), in milliseconds, held only where the budget is enforced: a
  /// state's reading with the picker open (the index reusing, `Open` and the picker), the list's first `show` and its
  /// layout, a keystroke, and a reading with one title changed.
  private static let pickerBars = (reading: 150.0, firstShow: 100.0, keystroke: 16.0, reconfigure: 16.0)

  /// The Tasks screen's reading with the blocker picker of `todo-1` open, on the linked fixture
  /// (`largeWorkspace(tasks: true, linked: true)`, Task 3 of `native-phase-1e3b.md`). Each run, off the main thread as
  /// the screen's reader runs: the index reusing the one before, `Open`, then the picker's value alone; per run and
  /// medians, and their sum against its bar. The links the loops' walk visits are counted and bounded: the walk from the
  /// to-do once over the 602 links, and one walk back for each of the 20 options it reaches.
  func test_the_tasks_reading_with_the_picker_open_on_a_large_workspace() async throws {
    let workspace = try Self.largeWorkspace(tasks: true, linked: true)
    let runs = await Self.readingWithThePicker(of: workspace)
    for run in runs {
      print(
        "TypingFeel: picker reading, index reusing \(Self.shown([run.reusing])) ms, Open \(Self.shown([run.open])) ms,",
        "picker \(Self.shown([run.picker])) ms, \(run.options) options, walked \(run.walked) links")
    }
    let sums = runs.map { $0.reusing + $0.open + $0.picker }
    let medianSum = Self.median(sums)
    print(
      "TypingFeel: picker reading medians, index reusing \(Self.shown([Self.median(runs.map(\.reusing))])) ms, Open",
      "\(Self.shown([Self.median(runs.map(\.open))])) ms, picker \(Self.shown([Self.median(runs.map(\.picker))])) ms;",
      "a state with the picker open (index reusing, Open and the picker): runs \(Self.shown(sums)), median",
      "\(Self.shown([medianSum])) ms (bar \(Self.pickerBars.reading)); walked \(runs.first?.walked ?? -1) links")
    for run in runs {
      XCTAssertEqual(run.options, 2_999, "every live to-do but todo-1")
      XCTAssertLessThanOrEqual(run.walked, 602 * 21, "the walk from the to-do once and one back for each it reaches")
    }
    if Self.budgetIsEnforced {
      XCTAssertLessThanOrEqual(medianSum, Self.pickerBars.reading, "ms, a state with the picker open")
    }
  }

  /// The picker's list on the main actor (a phone-wide window, the controller in a navigation controller), with the
  /// linked fixture's picker of `todo-1`: each run a new controller, then the first `show` of its 2,999 options and the
  /// layout after it; a keystroke `o` (the filter, `reloadData`, the layout); a reading with one title changed (the row
  /// reconfigured, the layout). The readings are made once, before the runs, as the screen's reader makes them off the
  /// main actor. Per run and medians, each against its bar.
  func test_the_pickers_list_on_a_large_workspace() throws {
    let workspace = try Self.largeWorkspace(tasks: true, linked: true)
    let opened = try XCTUnwrap(
      BlockerPicker.Value.of(taskId: "todo-1", in: workspace, index: TodoIndex(workspace, ancestry: true)))
    let retitled = try Self.retitling("todo-2", to: "A to-do, now renamed", in: workspace)
    let renamed = try XCTUnwrap(
      BlockerPicker.Value.of(taskId: "todo-1", in: retitled, index: TodoIndex(retitled, ancestry: true)))
    XCTAssertTrue(opened.sameOptionIds(as: renamed))
    let clock = ContinuousClock()
    var firstRuns: [Double] = []
    var keystrokeRuns: [Double] = []
    var reconfigureRuns: [Double] = []
    var matched = 0
    for _ in 0..<Self.runs {
      let window = try testWindow(width: 402)
      let model = BlockerPickerModel(taskId: "todo-1", owner: "one")
      let controller = BlockerPickerViewController(model: model, subtitle: opened.title)
      let navigation = UINavigationController(rootViewController: controller)
      window.rootViewController = navigation
      window.makeKeyAndVisible()
      defer { window.isHidden = true }
      window.layoutIfNeeded()
      let searching = try XCTUnwrap(controller.navigationItem.searchController)

      let first = clock.measure {
        controller.show(opened)
        window.layoutIfNeeded()
      }
      XCTAssertGreaterThan(controller.list.visibleCells.count, 10, "a screen of rows is drawn")
      let reloads = model.reloads
      let filters = model.filters
      // Setting the text hands it to `updateSearchResults` (UIKit's own call); the call after it is the same text.
      let keystroke = clock.measure {
        searching.searchBar.text = "o"
        controller.updateSearchResults(for: searching)
        window.layoutIfNeeded()
      }
      XCTAssertEqual(model.reloads, reloads + 1, "one reload a keystroke")
      XCTAssertEqual(model.filters, filters + 1, "one filter a keystroke")
      matched = model.matches.count
      let reconfigures = model.reconfigures
      let reconfigure = clock.measure {
        controller.show(renamed)
        window.layoutIfNeeded()
      }
      XCTAssertEqual(model.reloads, reloads + 1, "a title changed reloads nothing")
      XCTAssertEqual(model.reconfigures, reconfigures + 1, "a title changed reconfigures its row")
      firstRuns.append(first / .milliseconds(1))
      keystrokeRuns.append(keystroke / .milliseconds(1))
      reconfigureRuns.append(reconfigure / .milliseconds(1))
    }
    let medians = (Self.median(firstRuns), Self.median(keystrokeRuns), Self.median(reconfigureRuns))
    print(
      "TypingFeel: picker list, \(opened.options.count) options; first show and layout runs \(Self.shown(firstRuns)),",
      "median \(Self.shown([medians.0])) ms (bar \(Self.pickerBars.firstShow)); keystroke o, \(matched) matches, runs",
      "\(Self.shown(keystrokeRuns)), median \(Self.shown([medians.1])) ms (bar \(Self.pickerBars.keystroke)); a title",
      "changed, reconfigured, runs \(Self.shown(reconfigureRuns)), median \(Self.shown([medians.2])) ms (bar",
      "\(Self.pickerBars.reconfigure))")
    if Self.budgetIsEnforced {
      XCTAssertLessThanOrEqual(medians.0, Self.pickerBars.firstShow, "ms, the first show and its layout")
      XCTAssertLessThanOrEqual(medians.1, Self.pickerBars.keystroke, "ms, a keystroke")
      XCTAssertLessThanOrEqual(medians.2, Self.pickerBars.reconfigure, "ms, a title changed")
    }
  }

  /// The picker's reading timed off the main thread; a function of its own for CI's compiler (Xcode 26.6), as
  /// `reportTheTasksReading`: it refuses the detached task written inside the test ("pattern that the region-based
  /// isolation checker does not understand how to check").
  private static func readingWithThePicker(of workspace: Workspace) async
    -> [(reusing: Double, open: Double, picker: Double, options: Int, walked: Int)]
  {
    let today = Self.today
    let count = Self.runs
    return await Task.detached { Self.timeTheReadingWithThePicker(of: workspace, today: today, runs: count) }.value
  }

  /// Each run of the reading with the picker open, in milliseconds: the index reusing the one before (built whole once,
  /// untimed), `Open` from it, then the picker's value alone, with its options and the links its walks visited. Off
  /// the main actor, as the screen's reader is.
  nonisolated private static func timeTheReadingWithThePicker(of workspace: Workspace, today: LocalDate, runs: Int)
    -> [(reusing: Double, open: Double, picker: Double, options: Int, walked: Int)]
  {
    let clock = ContinuousClock()
    func timed<Value>(_ work: () -> Value) -> (Value, Double) {
      var value: Value?
      let duration = clock.measure { value = work() }
      return (value!, duration / .milliseconds(1))
    }
    var before = TodoIndex(workspace, ancestry: true)
    return (0..<runs).map { _ in
      let (reusing, reusingTime) = timed { TodoIndex(workspace, reusing: before, ancestry: true) }
      before = reusing
      let (_, openTime) = timed { TaskLists.of(.open, in: workspace, index: reusing, today: today, holding: []) }
      var walked = 0
      let (read, pickerTime) = timed {
        BlockerPicker.of(taskId: "todo-1", in: workspace, index: reusing, walked: &walked)
      }
      return (reusingTime, openTime, pickerTime, read?.options.count ?? -1, walked)
    }
  }

  /// `workspace` with the to-do `id` titled `title`.
  private static func retitling(_ id: String, to title: String, in workspace: Workspace) throws -> Workspace {
    var copy = workspace
    let place = try XCTUnwrap(copy.tasks.firstIndex { $0.id == id })
    var raw = copy.tasks[place].raw
    raw["title"] = .string(title)
    copy.tasks[place] = try XCTUnwrap(TodoTask(.object(raw)))
    return copy
  }

  /// Each run of the reading, in milliseconds: the index whole, the index reusing it, then `Open` and `Upcoming` read
  /// from the second. Off the main actor, as the screen's reader is.
  nonisolated private static func timeTheTasksReading(of workspace: Workspace, today: LocalDate, runs: Int)
    -> [(whole: Double, reusing: Double, open: Double, upcoming: Double)]
  {
    let clock = ContinuousClock()
    func timed<Value>(_ work: () -> Value) -> (Value, Double) {
      var value: Value?
      let duration = clock.measure { value = work() }
      return (value!, duration / .milliseconds(1))
    }
    return (0..<runs).map { _ in
      let (whole, wholeTime) = timed { TodoIndex(workspace, ancestry: true) }
      let (reusing, reusingTime) = timed { TodoIndex(workspace, reusing: whole, ancestry: true) }
      let (_, openTime) = timed { TaskLists.of(.open, in: workspace, index: reusing, today: today, holding: []) }
      let (_, upcomingTime) = timed {
        TaskLists.of(.upcoming, in: workspace, index: reusing, today: today, holding: [])
      }
      return (wholeTime, reusingTime, openTime, upcomingTime)
    }
  }

  /// The Tasks fixture reads as it is built (`workspace(…, tasks: true)`), printed: `Open` holds every open to-do
  /// not set aside and not planned later, the nested ones under their parents; `Upcoming` a date for each of the 60
  /// days after today, the first holding every to-do due tomorrow.
  private static func expectTheTasksLists(of workspace: Workspace) throws {
    let index = TodoIndex(workspace, ancestry: true)
    let open = TaskLists.of(.open, in: workspace, index: index, today: today, holding: [])
    let upcoming = TaskLists.of(.upcoming, in: workspace, index: index, today: today, holding: [])
    let openRows = open.sections.flatMap(\.rows)
    let upcomingRows = upcoming.sections.map(\.rows.count)
    let tomorrow = try XCTUnwrap(today.adding(days: 1))
    print(
      "TypingFeel: tasks fixture, \(workspace.tasks.count) to-dos; Open \(openRows.count) rows,",
      "\(openRows.filter { $0.depth == 1 }.count) at depth 1, \(openRows.filter { $0.depth == 2 }.count) at depth 2;",
      "Upcoming \(upcoming.sections.count) dates from \(upcoming.sections.first?.date?.value ?? "none") to",
      "\(upcoming.sections.last?.date?.value ?? "none"), \(upcomingRows.reduce(0, +)) rows, by date \(upcomingRows)")
    XCTAssertEqual(workspace.tasks.count, 3_010)
    // 3,010 to-dos, less the 100 set aside and the 150 planned after today.
    XCTAssertEqual(openRows.count, 2_760, "Open's rows")
    // 45 of the 50 nested pairs (two are set aside, three planned later) and the template's 4 children.
    XCTAssertEqual(openRows.filter { $0.depth == 1 }.count, 49, "Open's rows at depth 1")
    XCTAssertEqual(openRows.filter { $0.depth == 2 }.count, 4, "Open's rows at depth 2: the template's grandchildren")
    XCTAssertEqual(upcoming.sections.count, 60, "Upcoming's dates: the 60 days after today")
    XCTAssertEqual(upcoming.sections.first?.date, tomorrow)
    // Every to-do but the 100 due yesterday is due tomorrow; then 5 starting a day, and 5 planned a day for 29 more.
    XCTAssertEqual(upcomingRows.first, 2_910, "Upcoming's rows tomorrow")
    XCTAssertEqual(upcomingRows.dropFirst().prefix(29), Array(repeating: 10, count: 29)[...], "a start and a plan")
    XCTAssertEqual(upcomingRows.dropFirst(30), Array(repeating: 5, count: 30)[...], "a start alone")
  }

  /// The linked variant of the Tasks fixture (`largeWorkspace(tasks: true, linked: true)`) reads as it is built: its
  /// 602 links, and the picker of `todo-1` over them: every live to-do but itself, chain 0 waiting on it and chain 1
  /// closing a loop through the deleted `Order tiles`, every other option offered. Not budgeted; fast.
  func test_the_linked_fixture_holds_its_chains_and_its_cycle() throws {
    let workspace = try Self.largeWorkspace(tasks: true, linked: true)
    XCTAssertEqual(workspace.rest["links"]?.arrayValue?.count, 602)
    let index = TodoIndex(workspace, ancestry: true)
    let read = try XCTUnwrap(BlockerPicker.Value.of(taskId: "todo-1", in: workspace, index: index))
    let ids = workspace.tasks.map(\.id)
    let waiting = read.options.filter { $0.why == BlockerPicker.waitsOnThisOne }.map(\.taskId)
    let looping = read.options.filter { $0.why == "Would make a loop through Order tiles (deleted)" }.map(\.taskId)
    print(
      "TypingFeel: linked fixture, \(read.options.count) options, \(waiting.count) waiting on todo-1,",
      "\(looping.count) looping through Order tiles")
    // Every to-do but itself and the 10 on the day template (a template is no live page, §17.6).
    XCTAssertEqual(read.options.count, 2_999)
    XCTAssertFalse(read.options.contains { $0.taskId.hasPrefix("template-") }, "the template's to-dos")
    XCTAssertEqual(waiting, Array(ids[1_210..<1_220]), "chain 0")
    XCTAssertEqual(looping, Array(ids[1_220..<1_230]), "chain 1")
    XCTAssertEqual(read.options.filter { $0.why == nil }.count, read.options.count - 20, "the rest offered")
    XCTAssertEqual(read.linked, [])
  }

  /// The variant of the Tasks fixture with its due dates spread as a real year's would be: every to-do due tomorrow
  /// (all but the 100 due yesterday) is due instead on one of the 60 days from tomorrow, by its place in the list.
  private static func spreadingDueDates(of workspace: Workspace) throws -> Workspace {
    let tomorrow = try XCTUnwrap(today.adding(days: 1))
    var copy = workspace
    copy.tasks = try workspace.tasks.enumerated().map { place, task in
      guard task.deadlineOn == tomorrow else { return task }
      var raw = task.raw
      raw["deadlineOn"] = .string(try XCTUnwrap(tomorrow.adding(days: place % 60)).value)
      return try XCTUnwrap(TodoTask(.object(raw)))
    }
    return copy
  }

  /// `workspace` with the to-do `id` set aside.
  private static func settingAside(_ id: String, in workspace: Workspace) throws -> Workspace {
    var copy = workspace
    let place = try XCTUnwrap(copy.tasks.firstIndex { $0.id == id })
    var raw = copy.tasks[place].raw
    raw["paused"] = .bool(true)
    copy.tasks[place] = try XCTUnwrap(TodoTask(.object(raw)))
    return copy
  }

  /// `workspace` with the to-do `id`'s due date changed to `day`.
  private static func changingDueDate(of id: String, to day: LocalDate, in workspace: Workspace) throws -> Workspace {
    var copy = workspace
    let place = try XCTUnwrap(copy.tasks.firstIndex { $0.id == id })
    var raw = copy.tasks[place].raw
    raw["deadlineOn"] = .string(day.value)
    copy.tasks[place] = try XCTUnwrap(TodoTask(.object(raw)))
    return copy
  }

  /// `workspace` with the to-do `id` ticked.
  private static func ticking(_ id: String, in workspace: Workspace) throws -> Workspace {
    var copy = workspace
    let place = try XCTUnwrap(copy.tasks.firstIndex { $0.id == id })
    var raw = copy.tasks[place].raw
    raw["status"] = .string("done")
    copy.tasks[place] = try XCTUnwrap(TodoTask(.object(raw)))
    return copy
  }

  // MARK: Calendar

  /// The Calendar's reading on a year's workspace (`native-phase-1e2.md`, Task 5): the Tasks screen's workspace
  /// (`largeWorkspace(tasks: true)`), its ten days shown from the fixture's today. Each run, on a thread off the main
  /// one as the screen's reader runs: the index with ancestry built whole (not part of a state), then reusing that one
  /// (every state after the first), then `CalendarDays.of` read from it; per run and their medians, and the sum a state
  /// costs (the index reusing plus the days). Not budgeted: the bar (150 ms a sum) is read from the printed medians.
  /// Then the same on the variant whose due dates are spread over 60 days (`spreadingDueDates`), printed as `spread`.
  /// Each fixture's days are asserted first, as measured: tomorrow holds 2,910 rows, the same to-dos as `Upcoming`'s
  /// first date. A to-do that only starts or is planned tomorrow would be no Calendar row unless tomorrow's page plans
  /// it or it is due then, but here every to-do but the 100 due yesterday is due tomorrow, so the two sets meet.
  func test_the_calendar_reading_on_a_large_workspace() async throws {
    let workspace = try Self.largeWorkspace(tasks: true)
    let spread = try Self.spreadingDueDates(of: workspace)
    // Measured on the first run, then pinned. Tomorrow's 2,910 are its page's 5 plan rows and the 2,905 other to-dos
    // due tomorrow: every to-do but the 100 due yesterday is due tomorrow (`todo(…)`'s default), so the Calendar's
    // count meets `Upcoming`'s here although a to-do that only starts tomorrow is no Calendar row; the other days list
    // their pages' 5 plan rows.
    try Self.expectTheCalendarDays(
      of: workspace, named: "", rows: [10, 2_910, 5, 5, 5, 5, 5, 5, 5, 5], cards: 10)
    try Self.expectTheCalendarDays(
      of: spread, named: " spread", rows: [10, 54, 54, 53, 54, 54, 54, 54, 54, 54], cards: 10)
    await Self.reportTheCalendarReading(named: "", of: workspace)
    await Self.reportTheCalendarReading(named: " spread", of: spread)
  }

  /// One fixture's Calendar reading, timed off the main thread and printed; a function of its own for CI's compiler,
  /// as `reportTheTasksReading`.
  private static func reportTheCalendarReading(named name: String, of fixture: Workspace) async {
    let today = Self.today
    let count = Self.runs
    let runs = await Task.detached { Self.timeTheCalendarReading(of: fixture, today: today, runs: count) }.value
    for run in runs {
      print(
        "TypingFeel: calendar reading\(name), index whole \(Self.shown([run.whole])) ms, index reusing",
        "\(Self.shown([run.reusing])) ms, days \(Self.shown([run.days])) ms")
    }
    let sums = runs.map { $0.reusing + $0.days }
    print(
      "TypingFeel: calendar reading\(name) medians, index whole \(Self.shown([Self.median(runs.map(\.whole))])) ms,",
      "index reusing \(Self.shown([Self.median(runs.map(\.reusing))])) ms, days",
      "\(Self.shown([Self.median(runs.map(\.days))])) ms; a state (index reusing plus the days): runs",
      "\(Self.shown(sums)), median \(Self.shown([Self.median(sums)])) ms")
  }

  /// Each run of the Calendar's reading, in milliseconds: the index whole, the index reusing it, then the ten days from
  /// today read from the second. Off the main actor, as the screen's reader is.
  nonisolated private static func timeTheCalendarReading(of workspace: Workspace, today: LocalDate, runs: Int)
    -> [(whole: Double, reusing: Double, days: Double)]
  {
    let clock = ContinuousClock()
    func timed<Value>(_ work: () -> Value) -> (Value, Double) {
      var value: Value?
      let duration = clock.measure { value = work() }
      return (value!, duration / .milliseconds(1))
    }
    return (0..<runs).map { _ in
      let (whole, wholeTime) = timed { TodoIndex(workspace, ancestry: true) }
      let (reusing, reusingTime) = timed { TodoIndex(workspace, reusing: whole, ancestry: true) }
      let (_, daysTime) = timed { CalendarDays.of(from: today, today: today, in: workspace, index: reusing) }
      return (wholeTime, reusingTime, daysTime)
    }
  }

  /// The fixture's ten Calendar days from today, printed and asserted as measured: each day's rows, and how many days
  /// have a card.
  private static func expectTheCalendarDays(of workspace: Workspace, named name: String, rows: [Int], cards: Int) throws
  {
    let shownDays = CalendarDays.of(
      from: today, today: today, in: workspace, index: TodoIndex(workspace, ancestry: true))
    let rowCounts = shownDays.days.map(\.rows.count)
    let carded = shownDays.days.filter { $0.card != nil }.map(\.date.value)
    print(
      "TypingFeel: calendar fixture\(name), \(shownDays.days.count) days from \(today.value); rows by day",
      "\(rowCounts), tomorrow \(rowCounts.dropFirst().first ?? 0); days with a card \(carded.count): \(carded)")
    XCTAssertEqual(shownDays.days.count, CalendarDays.daysShown)
    XCTAssertEqual(rowCounts, rows, "each day's rows")
    XCTAssertEqual(carded.count, cards, "the days with a card")
  }

  /// The Calendar list on the main actor (`CalendarList` in a phone-wide window), on the Calendar reading's two
  /// fixtures, each run a new list: the first `apply` of the ten days and the layout after it; then days in which one
  /// to-do planned on tomorrow's page has another Due date, after the ten days, so it stays listed with another tag
  /// (`apply` and the layout, each timed, and their sum: the same items, so in place); then days in which a to-do due
  /// tomorrow is ticked and leaves (`apply` and the layout: the listed rows change, so a new snapshot). Per run and
  /// medians; not budgeted (the bars, 100 ms the first and 16 ms a row changed in place, are read from the printed
  /// medians). It asserts which path each change takes (`snapshotsApplied`) and that the retagged row alone is redrawn.
  func test_the_calendar_list_on_a_large_workspace() throws {
    let workspace = try Self.largeWorkspace(tasks: true)
    try measureTheCalendarList(named: "", of: workspace)
    try measureTheCalendarList(named: " spread", of: try Self.spreadingDueDates(of: workspace))
  }

  private func measureTheCalendarList(named name: String, of workspace: Workspace) throws {
    let today = Self.today
    let tomorrow = try XCTUnwrap(today.adding(days: 1))
    let index = TodoIndex(workspace, ancestry: true)
    let before = CalendarDays.of(from: today, today: today, in: workspace, index: index)
    let tomorrowPage = try XCTUnwrap(index.dayPageId(on: tomorrow))
    let plannedTomorrow = index.planRows(onPage: tomorrowPage)
    let retaggedId = try XCTUnwrap(plannedTomorrow.first)
    // After the ten days shown, so no other day lists it: tomorrow's page still plans it, with another tag.
    let laterDue = try XCTUnwrap(LocalDate("2026-12-20"))
    let retagged = try Self.changingDueDate(of: retaggedId, to: laterDue, in: workspace)
    let retaggedIndex = TodoIndex(retagged, reusing: index, ancestry: true)
    let afterRetag = CalendarDays.of(from: today, today: today, in: retagged, index: retaggedIndex)
    let tickedId = try XCTUnwrap(
      index.due(on: tomorrow).last { $0.hasPrefix("past-") && !plannedTomorrow.contains($0) })
    let ticked = try Self.ticking(tickedId, in: retagged)
    let tickedIndex = TodoIndex(ticked, reusing: retaggedIndex, ancestry: true)
    let afterTick = CalendarDays.of(from: today, today: today, in: ticked, index: tickedIndex)
    func tomorrowRows(_ days: CalendarDays) -> [CalendarTasks.Row] { days.days[1].rows }
    XCTAssertEqual(tomorrowRows(afterRetag).map(\.taskId), tomorrowRows(before).map(\.taskId), "the same rows")
    XCTAssertNotEqual(
      tomorrowRows(afterRetag).first { $0.taskId == retaggedId }?.tag,
      tomorrowRows(before).first { $0.taskId == retaggedId }?.tag, "the retagged row's tag changed")
    XCTAssertEqual(
      tomorrowRows(afterTick).map(\.taskId), tomorrowRows(afterRetag).map(\.taskId).filter { $0 != tickedId },
      "the ticked to-do leaves tomorrow")
    let itemCount = before.days.reduce(1) {
      $0 + 1 + ($1.card == nil ? 0 : 1) + ($1.history == nil ? 0 : 1) + $1.rows.count
    }

    let clock = ContinuousClock()
    var firstRuns: [Double] = []
    var applyRuns: [Double] = []
    var layoutRuns: [Double] = []
    var tickRuns: [Double] = []
    for _ in 0..<Self.runs {
      let window = try testWindow(width: 402)
      let root = UIViewController()
      window.rootViewController = root
      window.makeKeyAndVisible()
      defer { window.isHidden = true }
      let list = CalendarList()
      list.collectionView.frame = root.view.bounds
      root.view.addSubview(list.collectionView)
      window.layoutIfNeeded()
      let first = clock.measure {
        list.apply(before)
        window.layoutIfNeeded()
      }
      XCTAssertEqual(list.snapshotsApplied, 1, "the first apply builds a snapshot")
      XCTAssertEqual(list.dataSource.snapshot().numberOfItems, itemCount, "every item of the ten days")
      XCTAssertGreaterThan(list.collectionView.visibleCells.count, 10, "a screen of items is drawn")
      let applied = clock.measure { list.apply(afterRetag) }
      let laidOut = clock.measure { window.layoutIfNeeded() }
      XCTAssertEqual(list.snapshotsApplied, 1, "another tag: in place, no snapshot")
      XCTAssertEqual(
        list.reconfigured, [.row(CalendarList.RowID(date: tomorrow, taskId: retaggedId))],
        "the retagged row alone is redrawn")
      let leaving = clock.measure {
        list.apply(afterTick)
        window.layoutIfNeeded()
      }
      XCTAssertEqual(list.snapshotsApplied, 2, "a to-do ticked leaves: one new snapshot")
      firstRuns.append(first / .milliseconds(1))
      applyRuns.append(applied / .milliseconds(1))
      layoutRuns.append(laidOut / .milliseconds(1))
      tickRuns.append(leaving / .milliseconds(1))
    }
    let sums = (0..<Self.runs).map { applyRuns[$0] + layoutRuns[$0] }
    print(
      "TypingFeel: calendar list\(name), \(itemCount) items, tomorrow \(tomorrowRows(before).count) rows; first apply",
      "and layout runs \(Self.shown(firstRuns)), median \(Self.shown([Self.median(firstRuns)])) ms")
    print(
      "TypingFeel: calendar list\(name), a row's tag changed: apply runs \(Self.shown(applyRuns)), median",
      "\(Self.shown([Self.median(applyRuns)])) ms; layout runs \(Self.shown(layoutRuns)), median",
      "\(Self.shown([Self.median(layoutRuns)])) ms; their sum runs \(Self.shown(sums)), median",
      "\(Self.shown([Self.median(sums)])) ms")
    print(
      "TypingFeel: calendar list\(name), a to-do ticked leaves: apply and layout runs \(Self.shown(tickRuns)), median",
      "\(Self.shown([Self.median(tickRuns)])) ms")
  }

  /// What the draft adds to a state on the typing tests' two pages, with a year of stored drafts: the index built
  /// whole and reusing the one before it (as every state after the first does, with the typed page changed or not), the
  /// draft view, and the guests placed on the page (which parses the page's words once). Each beside the same
  /// workspace with no draft in it. Not budgeted.
  func test_what_the_draft_adds_to_a_state() throws {
    for count in [300, 10] {
      let with = try Self.typingWorkspace(page: count, draft: true)
      let without = try Self.typingWorkspace(page: count, draft: false)
      let words = Self.words(of: count / 2)
      func typedAhead(_ workspace: Workspace) throws -> Workspace {
        let page = try XCTUnwrap(workspace.dayPage(Self.today))
        return workspace.drawing(
          draft: page.document.replacingOccurrences(of: words, with: words + " and"), of: page.id)
      }
      let withAhead = try typedAhead(with)
      let withoutAhead = try typedAhead(without)
      XCTAssertNotEqual(withAhead, with, "the page's words changed")
      let previousWith = TodoIndex(with)
      let previousWithout = TodoIndex(without)
      let todayWith = try XCTUnwrap(withAhead.dayPage(Self.today))
      let aheadIndex = TodoIndex(withAhead, reusing: previousWith)

      var guests: [GuestRow] = []
      let measured: [(String, String)] = [
        ("index whole", Self.median { _ = TodoIndex(with) } + " (none " + Self.median { _ = TodoIndex(without) } + ")"),
        (
          "index reusing, page unchanged",
          Self.median { _ = TodoIndex(with, reusing: previousWith) } + " (none "
            + Self.median { _ = TodoIndex(without, reusing: previousWithout) } + ")"
        ),
        (
          "index reusing, page typed ahead",
          Self.median { _ = TodoIndex(withAhead, reusing: previousWith) } + " (none "
            + Self.median { _ = TodoIndex(withoutAhead, reusing: previousWithout) } + ")"
        ),
        (
          "draft view", Self.median { _ = DraftView.of(page: todayWith, in: withAhead, index: aheadIndex) }
        ),
        (
          "guests placed (the page's words parsed once)",
          Self.median {
            let blocks = Document.blocks(todayWith.document)
            guests = DraftView.of(page: todayWith, in: withAhead, index: aheadIndex)?.suggestions.compactMap { $0.guest(on: blocks) } ?? []
          }
        ),
      ]
      XCTAssertEqual(guests.count, Self.typingSuggestions, "the guests placed")
      for (what, milliseconds) in measured { print("TypingFeel: draft cost, \(count) lines, \(what): \(milliseconds) ms") }
    }
  }

  /// The fixture holds the strip the typing tests are to type under: 100 set aside, 100 due, and events today.
  private static func expectTheStrip(of workspace: Workspace) {
    let facts = DayFacts.of(day: today, in: workspace, index: TodoIndex(workspace), today: today)
    XCTAssertEqual(facts.notToday?.rows.count, 100, "the to-dos set aside")
    XCTAssertEqual(facts.dueSoon.count, 100, "the to-dos due with no row today")
    XCTAssertNotNil(facts.events, "the events of today")
  }

  /// Whether the machine is the one the budget was measured on (`DAYTHREAD_FEEL_BUDGET=1`): the budget and a main
  /// thread held alone fail only there.
  private static var budgetIsEnforced: Bool { ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_BUDGET"] == "1" }

  private func checkBudget(_ median: Double, against measured: Double) throws {
    guard Self.budgetIsEnforced else { return }
    let budget = try XCTUnwrap(measured > 0 ? measured * 1.5 : nil, "no median measured yet to hold the budget to")
    XCTAssertLessThanOrEqual(median, budget, "ms per keystroke, against one and a half times the \(measured) measured")
  }

  /// Applies the rule for a main thread held alone (`outcomeOfMainStall`) to each call's own length against the
  /// heartbeat's longest stall while it ran: it fails where the budget is enforced, otherwise prints a warning line.
  /// A failure ends the test, as a failed wait does.
  private func checkForHeldMainThread(in calls: [CallSpan]) throws {
    guard let heartbeat else { return }
    for call in calls {
      let beside = heartbeat.longestStall(since: call.start, until: call.end)
      guard
        let stall = Self.stallOfCall(
          call, beside: beside, limits: (main: .seconds(10), beside: .seconds(1)), budgetEnforced: Self.budgetIsEnforced)
      else { continue }
      switch stall.outcome {
      case .fail:
        XCTFail(stall.message)
        throw WaitFailed(message: stall.message)
      case .warn, .nothing:
        print("TypingFeel: main thread held: \(stall.message)")
      }
    }
  }

  /// Types `keystrokes` characters at the end of line `target` (1-based) of a page of `count` lines, `runs` times, and
  /// returns the median of the runs' milliseconds per keystroke to the list laid out. With `linked`, the workspace
  /// holds the linked fixture's links; with `marked`, line `target` is a to-do row with a repeat and two blockers; with
  /// `chipped`, line `target` holds a date chip before its words.
  private func measureTyping(
    lines count: Int, into target: Int, linked: Bool = false, marked: Bool = false, chipped: Bool = false
  ) async throws -> Double {
    let variant = try XCTUnwrap(Self.variant, "DAYTHREAD_FEEL_DRAFT is placed, held or off")
    let (model, engine, late) = try await model(page: count, linked: linked, marked: marked, chipped: chipped)
    if linked {
      XCTAssertEqual(
        model.workspace?.rest["links"]?.arrayValue?.count, marked ? 604 : 602, "the linked fixture's links are shown")
    }
    let published = Published(following: engine.states, page: Self.today)
    defer { published.stop() }
    // A hold of suggestions never runs out here: the `held` variant types with it pending.
    let screen = DayViewController(model: model, holdSleep: neverEnding)
    let window = try feelWindow()
    window.rootViewController = UINavigationController(rootViewController: screen)
    window.makeKeyAndVisible()
    defer { window.isHidden = true }
    // The first state of the run: nothing on the screen has read this workspace, so its index is built whole (a year
    // of drafts parsed with it).
    let firstDraw = ContinuousClock().measure {
      screen.updatePropertiesIfNeeded()
      window.layoutIfNeeded()
    }
    let editor = try XCTUnwrap(screen.children.compactMap { $0 as? DocumentViewController }.first)
    let slot = Self.slotId(of: count)
    let suggestions = screen.draftView?.suggestions.count
    XCTAssertEqual(suggestions, variant == .placed ? Self.typingSuggestions : nil, "the draft on the page")
    if variant == .placed {
      XCTAssertEqual(editor.hiddenLines, [slot], "the fill is drawn in the place of the empty slot")
      XCTAssertFalse(screen.suggestionsHeld, "a page he came to with its draft stored shows it at once")
      XCTAssertTrue(Self.guestIDs(of: editor).contains("more-open"), "`N more open` is drawn, folded")
    } else {
      XCTAssertTrue(editor.hiddenLines.isEmpty, "no line is taken out of the list")
      XCTAssertFalse(screen.suggestionsHeld)
      XCTAssertTrue(Self.draftsGuests(of: editor).isEmpty, "no suggestion and no fold: \(Self.guestIDs(of: editor))")
    }
    try expectTheEventsRows(of: editor, above: target, "before the typing")
    print(
      "TypingFeel: \(count) lines, first state drawn \(Self.shown([firstDraw / .milliseconds(1)])) ms,",
      "suggestions on the page: \(suggestions ?? 0), stored drafts: \(variant == .off ? 0 : Self.yearOfDrafts),",
      "draft variant: \(variant.rawValue)")

    let list = try XCTUnwrap(screen.list)
    XCTAssertEqual(editor.today, Self.today, "the rows' facts are read, as on the day screen")
    // The guests above the line (the events rows, a suggestion) are items of the list too, so the line is looked up.
    let item = try XCTUnwrap(editor.orderedItems.firstIndex(of: .line("line-\(target)")), "line \(target) is listed")
    list.scrollToItem(at: IndexPath(item: item, section: 0), at: .centeredVertically, animated: false)
    window.layoutIfNeeded()
    let words = Self.words(of: target)
    // A line holding a chip is found by its row: its text holds the chip's attachment before the words.
    let line = try XCTUnwrap(
      chipped
        ? list.visibleCells.lazy.compactMap { $0 as? LineBlockCell }.first { $0.line.rowID == "line-\(target)" }?.line
        : list.visibleCells.lazy.compactMap { Self.textView(in: $0) }.first { $0.text == words }, "line \(target)")
    if chipped {
      XCTAssertTrue(line.text.hasPrefix("\u{FFFC}"), "line \(target) begins with the chip's attachment")
      XCTAssertTrue(line.text.hasSuffix(" " + words), "line \(target) ends in its words after the chip")
    }
    if marked {
      // The row the keystrokes are timed in draws the repeat mark and its line, at 10 lines as at 300.
      let cell = try XCTUnwrap(
        list.visibleCells.compactMap { $0 as? TodoBlockCell }.first { $0.line.rowID == "line-\(target)" },
        "line \(target)'s cell")
      let marks = (cell.contentConfiguration as? UIListContentConfiguration)?.secondaryAttributedText?.string
      XCTAssertEqual(marks, "Due tomorrow · \u{FFFC}\nBlocked by 2", "the marked line draws the repeat mark and its line")
      XCTAssertFalse(cell.repeatControl.isHidden, "the repeat mark's control is placed")
      XCTAssertFalse(cell.blockedControl.isHidden, "the line's control is placed")
    }
    XCTAssertTrue(line.becomeFirstResponder())
    window.layoutIfNeeded()
    try expectTheMoves(of: screen, editor: editor, in: list, "before the typing")

    var runs: [Double] = []
    var drawnRuns: [Double] = []
    var typed: String = line.text
    var stored = try XCTUnwrap(model.workspace?.dayPage(Self.today)?.document.utf8.count)
    let clock = ContinuousClock()
    if variant == .held {
      // The first keystroke, outside the measurement, and then the draft by a state: the suggestions are ready while
      // he types, so they are held, and the keystrokes measured are typed with the hold pending.
      line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
      line.insertText(" ")
      window.layoutIfNeeded()
      typed += " "
      stored += 1
      let expected = stored
      try await until("the first keystroke's state reached the screen") {
        model.workspace?.dayPage(Self.today)?.document.utf8.count == expected
      }
      late.bring()
      let draftId = "draft:day:\(Self.today.value)"
      try await until("the draft's state reached the screen") { model.workspace?.page(draftId) != nil }
      screen.updatePropertiesIfNeeded()
      window.layoutIfNeeded()
      XCTAssertTrue(screen.suggestionsHeld, "the suggestions are held while he types")
      XCTAssertEqual(screen.draftView?.suggestions.count, Self.typingSuggestions, "ready, and held")
      XCTAssertTrue(editor.hiddenLines.isEmpty, "the slot is not hidden while they are held")
      XCTAssertTrue(
        Self.draftsGuests(of: editor).isEmpty, "no suggestion and no fold drawn: \(Self.guestIDs(of: editor))")
      try expectTheEventsRows(of: editor, above: target, "while the suggestions are held")
      print("TypingFeel: \(count) lines, the draft's state drawn after the first keystroke, suggestions held")
    }
    for runIndex in 0..<Self.runs {
      line.selectedRange = NSRange(location: (line.text as NSString).length, length: 0)
      var laidOut = Duration.zero
      var drawn = Duration.zero
      for index in 0..<Self.keystrokes {
        let character = String(Self.typing[index % Self.typing.count])
        let start = clock.now
        line.insertText(character)
        // The one clock read added inside the timed span: it splits the call from the layout for the stall's naming.
        let inserted = clock.now
        window.layoutIfNeeded()
        let laidOutAt = clock.now
        laidOut += laidOutAt - start
        // The spans are written once the keystroke's state has arrived, not between the call and the wait: appending
        // there read 0.5 to 1 ms a keystroke higher on both pages. A wait's stall begins inside the wait, so the
        // keystroke's own calls are not needed while it runs; the wait writes its own span.
        let keystroke = (index: index + 1, run: runIndex + 1)
        typed += character
        // As between his keystrokes, the engine's state with this one is drawn before the next. Each character typed
        // is one byte of the document; its length is read, not its text searched, so the wait costs the main actor
        // nothing that would be counted against the app.
        stored += 1
        let expected = stored
        try await until(
          "the engine's state reached the screen", after: keystroke,
          held: {
            let length = model.workspace?.dayPage(Self.today)?.document.utf8.count
            let state = model.state
            return "the page's document \(length.map(String.init) ?? "absent") bytes long, \(expected) expected; "
              + "state number \(state.published), \(state.drafts.count) drafts \(state.drafts.map { "\($0.state)" }); "
              + "keystroke \(index + 1) of run \(runIndex + 1); the engine had published \(published.last)"
          }
        ) { model.workspace?.dayPage(Self.today)?.document.utf8.count == expected }
        let waitedAt = clock.now
        window.layoutIfNeeded()
        let drawnAt = clock.now
        drawn += drawnAt - start
        // Each call is a stretch of the main thread too: one held for long fails or warns as a wait's stall does. This
        // runs after the timed span ended.
        let calls = [
          CallSpan(place: .insertText, keystroke: keystroke.index, run: keystroke.run, start: start, end: inserted),
          CallSpan(place: .layout, keystroke: keystroke.index, run: keystroke.run, start: inserted, end: laidOutAt),
          CallSpan(place: .layout, keystroke: keystroke.index, run: keystroke.run, start: waitedAt, end: drawnAt),
        ]
        spans += calls
        try checkForHeldMainThread(in: calls)
      }
      runs.append(laidOut / .milliseconds(1) / Double(Self.keystrokes))
      drawnRuns.append(drawn / .milliseconds(1) / Double(Self.keystrokes))
    }
    XCTAssertEqual(line.text, typed, "every character typed is in the line")
    // What the typing ran with is still on the screen: nothing of the draft came or went meanwhile.
    XCTAssertEqual(screen.suggestionsHeld, variant == .held, "the hold is still pending, or never was")
    XCTAssertEqual(editor.hiddenLines, variant == .placed ? [slot] : [], "the slot is still filled, or never was")
    try expectTheEventsRows(of: editor, above: target, "after the typing")
    try expectTheMoves(of: screen, editor: editor, in: list, "after the typing")

    let median = Self.median(runs)
    print(
      "TypingFeel: \(count) lines\(linked ? " with links" : "")\(marked ? " marked" : "")\(chipped ? " with a chip" : ""), line \(target), draft \(variant.rawValue), events \(Self.eventsVariant?.rawValue ?? "?"), moves \(Self.movesVariant?.rawValue ?? "?"), \(suggestions ?? 0) suggestions on the page, \(screen.handedGuests.filter { $0.menu != nil }.count) of them with a menu, ms per keystroke to the",
      "list laid out: runs \(Self.shown(runs)),",
      "median \(Self.shown([median])); to the engine's state drawn (not budgeted): runs \(Self.shown(drawnRuns)),",
      "median \(Self.shown([Self.median(drawnRuns)]))")
    window.endEditing(true)
    return median
  }

  /// The suggestions that end in `Another day` are the ones the draft says were skipped on an earlier day, drawn with
  /// their button (none while the draft is held or absent), and `four` has all four of them so.
  private func expectTheMoves(
    of screen: DayViewController, editor: DocumentViewController, in list: UICollectionView, _ place: String
  ) throws {
    let moves = try XCTUnwrap(Self.movesVariant, "DAYTHREAD_FEEL_MOVES is none or four")
    let shown = screen.handedGuests
    let skipped = screen.draftView?.suggestions.filter { $0.taskId?.isEmpty == false && !$0.skipped.isEmpty }.map(\.id)
    let expected = screen.suggestionsHeld ? [] : (skipped ?? [])
    XCTAssertEqual(
      shown.filter { $0.menu != nil }.map(\.id).sorted(), expected.sorted(),
      "\(place): the guests that carry a menu are the suggestions skipped on an earlier day")
    // Those of them in view (the 10-line page's strip and events rows push the farthest ones off the screen) show it.
    let items = editor.orderedItems
    let inView = Set(list.indexPathsForVisibleItems.compactMap { items.indices.contains($0.item) ? items[$0.item] : nil })
    let expectedInView = expected.filter { inView.contains(.guest($0)) }
    let buttons = list.visibleCells.compactMap { $0 as? GuestRowCell }.filter { !$0.menuButton.isHidden }
    XCTAssertEqual(buttons.count, expectedInView.count, "\(place): each of them in view shows its button")
    if moves == .four, Self.variant == .placed {
      XCTAssertEqual(expected.count, Self.typingSuggestions, "\(place): all four suggestions carry `Another day`")
      XCTAssertGreaterThan(expectedInView.count, 0, "\(place): a button is in view")
    }
  }

  /// The events rows are all on the screen, labelled, above line `target` (the one typed into).
  private func expectTheEventsRows(of editor: DocumentViewController, above target: Int, _ place: String) throws {
    let rows = try XCTUnwrap(Self.eventsVariant, "DAYTHREAD_FEEL_EVENTS is few or twenty").rows
    let guests = Self.eventsGuests(of: editor)
    XCTAssertEqual(
      guests.filter { $0.hasPrefix("event:") }.count, rows, "\(place): today's events, rows of its page: \(guests)")
    XCTAssertEqual(guests.first, DayGuests.eventsLabelID, "\(place): labelled")
    let items = editor.orderedItems
    let typed = try XCTUnwrap(items.firstIndex(of: .line("line-\(target)")), "\(place): line \(target) is listed")
    let last = try XCTUnwrap(items.lastIndex { item in
      if case .guest(let id) = item { id.hasPrefix("event:") } else { false }
    }, "\(place): an events row is listed")
    let label = try XCTUnwrap(items.firstIndex(of: .guest(DayGuests.eventsLabelID)), "\(place): the label is listed")
    XCTAssertLessThan(label, last, "\(place): the label comes before its rows")
    XCTAssertLessThan(last, typed, "\(place): the events rows are above the typed line")
  }

  /// The events rows the list draws (their label and rows), in order.
  private static func eventsGuests(of editor: DocumentViewController) -> [String] {
    guestIDs(of: editor).filter { $0 == DayGuests.eventsLabelID || $0.hasPrefix("event:") }
  }

  /// The draft's guests the list draws (the suggestions and `N more open`): every guest but the events rows.
  private static func draftsGuests(of editor: DocumentViewController) -> [String] {
    guestIDs(of: editor).filter { $0 != DayGuests.eventsLabelID && !$0.hasPrefix("event:") }
  }

  /// The ids of the guests the list draws, in order.
  private static func guestIDs(of editor: DocumentViewController) -> [String] {
    editor.orderedItems.compactMap { item in
      if case .guest(let id) = item { id } else { nil }
    }
  }

  private static func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }

  /// Five runs of `work`; the median in milliseconds, shown.
  private static func median(_ work: () -> Void) -> String {
    let clock = ContinuousClock()
    return shown([median((0..<runs).map { _ in clock.measure(work) / .milliseconds(1) })])
  }

  private static func shown(_ values: [Double]) -> String {
    values.map { String(format: "%.3f", $0) }.joined(separator: " ")
  }

  /// Waits, a millisecond at a time, for `condition`, the main actor's other work running meanwhile; fails after
  /// thirty seconds of the main thread's time. The wait is long because it is not what is measured: on CI's machines
  /// one keystroke's state has taken more than two seconds to be drawn on the 300-line page, which failed the run
  /// without any defect.
  ///
  /// The main thread's time, not the clock's: the model receives a state on the main actor, and a main thread held
  /// by something else (on CI the app once logged nothing for 36 s while the keyboard's predictions answered over a
  /// minute late) gives no state a chance to arrive. Each turn of the loop counts at most `turn` towards the deadline,
  /// so such a stall costs the wait one turn; the drawn time still counts all of it. Two limits keep that forgiveness
  /// honest (see `wait`): a hard stop by the clock, and a failure when the main thread alone was held for long.
  ///
  /// A failure says what the model held when it gave up (`held`) and the longest stalls of the main thread and of a
  /// thread beside it, then, unless the hard stop ended the wait, waits a further two minutes and reads again, so the
  /// log tells a state that came late from one that did not come. A failed wait records the failure and throws, which
  /// ends the test: the keystrokes after it are not measured.
  private func until(
    _ what: String, deadline patience: Duration = .seconds(30), after keystroke: (index: Int, run: Int)? = nil,
    held: () -> String = { "" }, _ condition: () -> Bool
  ) async throws {
    guard let message = try await wait(what, deadline: patience, after: keystroke, held: held, condition) else {
      return
    }
    XCTFail(message)
    // The test ends here: another wait after a failed one would cost the same again for every keystroke left.
    throw WaitFailed(message: message)
  }

  /// The wait `until` makes, with what it found: nil when `condition` held in time, else the failure's words.
  ///
  /// `hardStop`, by the clock: a main thread that runs in chunks longer than a turn counts towards the deadline
  /// slowly, and without it one wait for a state that never comes could outlast CI's job. `mainHeldLimit` and
  /// `besideLimit`: a wait whose condition held still fails when the main thread alone was held that long while the
  /// heartbeat beside it ran (`outcomeOfMainStall`): that fails the wait where the budget is enforced and is otherwise
  /// printed to `warn` as a line beginning `TypingFeel: main thread held`; only a stop of the whole process is
  /// forgiven silently. Either names what the main thread was doing during the stall, from `spans` and, for a wait
  /// after a keystroke (`keystroke`), this wait's own span: a stall the wait sees is inside the wait, where the body
  /// is suspended and other work on the main thread held it. The calls of each keystroke (`insertText`, the list's
  /// layout, the layout after the wait) are checked on their own, after the timed span (`checkForHeldMainThread`),
  /// since no wait sees a stall inside them. A main thread that does not answer for 5 s has its stack printed once
  /// (`StackDump`, under the line `TypingFeel: main thread stack while held`), which says what held it.
  private func wait(
    _ what: String, deadline patience: Duration = .seconds(30), hardStop: Duration = .seconds(300),
    mainHeldLimit: Duration = .seconds(10), besideLimit: Duration = .seconds(1),
    budgetEnforced: Bool = TypingFeelTests.budgetIsEnforced, warn: (String) -> Void = { print($0) },
    after keystroke: (index: Int, run: Int)? = nil, held: () -> String = { "" }, _ condition: () -> Bool
  ) async throws -> String? {
    let clock = ContinuousClock()
    let started = clock.now
    let stopAt = started.advanced(by: hardStop)
    let turn = Duration.milliseconds(100)
    var waited = Duration.zero
    var longestStall = Duration.zero
    var longestStallAt = (start: started, end: started)
    var lastTurn = started
    while !condition(), waited < patience, clock.now < stopAt {
      try await Task.sleep(nanoseconds: 1_000_000)
      let now = clock.now
      if now - lastTurn > longestStall {
        longestStall = now - lastTurn
        longestStallAt = (lastTurn, now)
      }
      waited += min(now - lastTurn, turn)
      lastTurn = now
    }
    if let keystroke {
      spans.append(CallSpan(place: .wait, keystroke: keystroke.index, run: keystroke.run, start: started, end: clock.now))
    }
    let besideStall = heartbeat?.longestStall(since: started)
    let stalls =
      "the main thread stalled for up to \(Self.seconds(longestStall)) s and a thread beside it for up to "
      + "\(besideStall.map(Self.seconds) ?? "an unknown") s"
    if condition() {
      guard let besideStall else { return nil }
      let outcome = Self.outcomeOfMainStall(
        main: longestStall, beside: besideStall, limits: (main: mainHeldLimit, beside: besideLimit),
        budgetEnforced: budgetEnforced)
      guard outcome != .nothing else { return nil }
      let message =
        "\(what): there, but the main thread alone was held for \(Self.seconds(longestStall)) s while a thread "
        + "beside it stalled for no more than \(Self.seconds(besideStall)) s: the app's or the test's own doing, not a "
        + "stopped process; the main thread was: "
        + Self.placesOfStall(from: longestStallAt.start, to: longestStallAt.end, in: spans)
      if outcome == .fail { return message }
      warn("TypingFeel: main thread held: \(message)")
      return nil
    }
    let gaveUp = clock.now
    let endedBy =
      waited < patience ? "the hard stop of \(Self.seconds(hardStop)) s by the clock" : "the deadline"
    let heldThen = "\(held()); \(stalls)"
    let outcome: String
    if waited < patience {
      outcome = "not waited for further after the hard stop"
    } else {
      let furtherDeadline = gaveUp.advanced(by: .seconds(120))
      while !condition(), clock.now < furtherDeadline {
        try await Task.sleep(nanoseconds: 10_000_000)
      }
      outcome =
        condition()
        ? "it arrived late, \(Self.seconds(clock.now - gaveUp)) s after the first wait ended"
        : "it had still not arrived after a further \(Self.seconds(clock.now - gaveUp)) s; the model then held \(held())"
    }
    return "\(what): not there after \(Self.seconds(waited)) s of the main thread's time "
      + "(\(Self.seconds(gaveUp - started)) s by the clock), ended by \(endedBy); the model held \(heldThen); \(outcome)"
  }

  /// What a wait that found its state does about the main thread's longest stall: a main thread held for
  /// `limits.main` or more while a thread beside it never stalled more than `limits.beside` is held alone (when both
  /// stalled, the whole process stopped, and nothing is said). Held alone, it fails where the budget is enforced and
  /// only warns elsewhere.
  private enum MainStallOutcome { case fail, warn, nothing }

  private static func outcomeOfMainStall(
    main: Duration, beside: Duration, limits: (main: Duration, beside: Duration), budgetEnforced: Bool
  ) -> MainStallOutcome {
    guard main >= limits.main, beside <= limits.beside else { return .nothing }
    return budgetEnforced ? .fail : .warn
  }

  /// What a signal to the main thread does while a heartbeat is armed: counts itself, writes a line and the thread's
  /// stack to standard error; unarmed it does nothing. It captures nothing, allocates nothing on the heap (64 frames
  /// sit on the stack), takes no Swift lock and reads only these atomics. It is not strictly async-signal-safe:
  /// `backtrace_symbols_fd` can take the loader's lock, which is tolerated for a debugging aid that fires only in a
  /// run already stalled for seconds.
  private enum StackDump {
    static let count = Atomic<Int>(0)
    /// Whether a test's heartbeat is running: set by its start, cleared when its `stop` has returned.
    static let armed = Atomic<Bool>(false)
    /// The main thread's `pthread_t`, as an integer, kept at set-up.
    static let mainThread = Atomic<UInt>(0)

    /// Run once for the process: the lazy initializer of a static is thread-safe and runs once.
    private static let installed: Void = {
      var action = sigaction()
      action.__sigaction_u.__sa_handler = handler
      sigemptyset(&action.sa_mask)
      action.sa_flags = SA_RESTART
      sigaction(SIGUSR1, &action, nil)
    }()

    static func installOnce() { installed }

    static let handler: @convention(c) (Int32) -> Void = { _ in
      guard StackDump.armed.load(ordering: .relaxed) else { return }
      StackDump.count.add(1, ordering: .relaxed)
      let line: StaticString = "TypingFeel: main thread stack while held\n"
      write(2, line.utf8Start, line.utf8CodeUnitCount)
      withUnsafeTemporaryAllocation(of: UnsafeMutableRawPointer?.self, capacity: 64) { frames in
        let count = backtrace(frames.baseAddress, 64)
        backtrace_symbols_fd(frames.baseAddress, count, 2)
      }
    }
  }

  /// A stretch of the test body's own time: what it was in, for which keystroke of which run, and when by the clock.
  private struct CallSpan {
    enum Place { case insertText, layout, wait }
    let place: Place
    let keystroke: Int
    let run: Int
    let start: ContinuousClock.Instant
    let end: ContinuousClock.Instant
  }

  /// What a call that took long says: it is one stretch of the main thread, so its own length is the stall, held alone
  /// when the heartbeat `beside` it ran through it (`outcomeOfMainStall`). Nil when nothing is to be said. The waits
  /// are not checked here: they find their own stall by turns (`wait`).
  private static func stallOfCall(
    _ call: CallSpan, beside: Duration, limits: (main: Duration, beside: Duration), budgetEnforced: Bool
  ) -> (outcome: MainStallOutcome, message: String)? {
    let length = call.end - call.start
    let outcome = outcomeOfMainStall(main: length, beside: beside, limits: limits, budgetEnforced: budgetEnforced)
    guard outcome != .nothing else { return nil }
    let place =
      call.place == .insertText ? "inside insertText" : call.place == .layout ? "inside the list's layout" : "in the wait"
    return (
      outcome,
      "\(place) of keystroke \(call.keystroke) of run \(call.run), which took \(seconds(length)) s while a thread "
        + "beside it stalled for no more than \(seconds(beside)) s: the app's or the test's own doing, not a stopped "
        + "process"
    )
  }

  /// What the main thread was doing during a stall from `from` to `to`: each span the stall overlaps, with the span's
  /// own length and the share of the stall inside it. The wait is the body suspended, so the main thread was held by
  /// other work on it; its stack, printed while it was held (`StackDump`), says by what.
  private static func placesOfStall(
    from: ContinuousClock.Instant, to: ContinuousClock.Instant, in spans: [CallSpan]
  ) -> String {
    let places: [String] = spans.compactMap { span in
      let share = min(to, span.end) - max(from, span.start)
      guard share > .zero else { return nil }
      let of = "keystroke \(span.keystroke) of run \(span.run)"
      let timings = "\(preciseSeconds(span.end - span.start)) s, \(preciseSeconds(share)) s of the stall in it"
      switch span.place {
      case .insertText: return "inside insertText of \(of) (the call took \(timings))"
      case .layout: return "inside the list's layout of \(of) (the call took \(timings))"
      case .wait: return "while waiting for the state after \(of) (the wait took \(timings))"
      }
    }
    return places.isEmpty
      ? "outside every call the test recorded (the setup, or between keystrokes)" : places.joined(separator: " and ")
  }

  /// Beats every 10 ms on a thread off the main one for the whole test and keeps its long gaps between beats: next to
  /// the main thread's own stalls, it tells a whole app (or simulator) that stopped from a main thread held by
  /// something.
  ///
  /// It also asks the main queue every 250 ms (one empty block, run when the main thread next takes work off its
  /// queue: not inside a timed call, unless a call runs a nested run loop) and, when an ask has gone unanswered for `stackAfter`, signals the main thread
  /// once so its stack is printed (`StackDump`): the stack of a main thread held for long says what held it.
  private final class Heartbeat: Sendable {
    private struct Beats {
      var last: ContinuousClock.Instant
      var gaps: [(end: ContinuousClock.Instant, length: Duration)] = []
      /// When the main queue was last asked and has not answered; nil while it has.
      var askedAt: ContinuousClock.Instant?
      var lastAsk: ContinuousClock.Instant
      var printedStack = false
    }

    private let beats = Mutex(Beats(last: ContinuousClock.now, lastAsk: ContinuousClock.now))
    private let beating = Mutex<Task<Void, Never>?>(nil)

    init(stackAfter: Duration = .seconds(5)) {
      StackDump.armed.store(true, ordering: .relaxed)
      // The task ends at `stop`, which lets go of the beat.
      let task = Task.detached { [self] in
        while !Task.isCancelled {
          // Cancelled the moment it starts on CI's Xcode, `Task.sleep(for:)` aborts the process.
          try? await Task.sleep(nanoseconds: 10_000_000)
          let now = ContinuousClock.now
          let (ask, signal) = self.beats.withLock { beats -> (Bool, Bool) in
            // Only gaps well past a beat are kept, so the list stays short over a test of minutes.
            if now - beats.last > .milliseconds(50) { beats.gaps.append((now, now - beats.last)) }
            beats.last = now
            if let askedAt = beats.askedAt {
              guard !beats.printedStack, now - askedAt >= stackAfter else { return (false, false) }
              beats.printedStack = true
              return (false, true)
            }
            guard now - beats.lastAsk >= .milliseconds(250) else { return (false, false) }
            beats.askedAt = now
            beats.lastAsk = now
            return (true, false)
          }
          if ask {
            DispatchQueue.main.async { self.beats.withLock { $0.askedAt = nil } }
          }
          if signal, let main = pthread_t(bitPattern: StackDump.mainThread.load(ordering: .relaxed)) {
            pthread_kill(main, SIGUSR1)
          }
        }
      }
      beating.withLock { $0 = task }
    }

    /// The longest the thread went without a beat from `start` to `end` (to now when nil): a gap that began before
    /// `start` counts from it, and a gap still going counts too.
    func longestStall(since start: ContinuousClock.Instant, until end: ContinuousClock.Instant? = nil) -> Duration {
      let now = ContinuousClock.now
      let limit = end ?? now
      return beats.withLock { beats in
        (beats.gaps + [(end: now, length: now - beats.last)])
          .map { min($0.end, limit) - max($0.end - $0.length, start) }.max().map { max($0, .zero) } ?? .zero
      }
    }

    /// Cancels the beat and waits for its task to finish, so no ask and no signal follows the return; then disarms the
    /// stack dump. Calling it again does nothing.
    func stop() async {
      let task = beating.withLock { $0 }
      task?.cancel()
      await task?.value
      StackDump.armed.store(false, ordering: .relaxed)
    }
  }

  /// The engine's last state, read as it is published, off the main thread: a failed wait says whether the engine had
  /// published the keystroke when the model had not drawn it.
  private final class Published: Sendable {
    private let latest = Mutex("no state")
    private let following = Mutex<Task<Void, Never>?>(nil)

    init(following states: AsyncStream<SyncState>, page day: LocalDate) {
      let task = Task.detached { [self] in
        for await state in states {
          let length = state.workspace?.dayPage(day)?.document.utf8.count
          self.latest.withLock {
            $0 = "state number \(state.published), the page's document \(length.map(String.init) ?? "absent") bytes long"
          }
        }
      }
      following.withLock { $0 = task }
    }

    var last: String { latest.withLock { $0 } }

    func stop() {
      following.withLock { $0?.cancel() }
    }
  }

  private struct WaitFailed: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
  }

  private static func preciseSeconds(_ duration: Duration) -> String {
    String(format: "%.3f", duration / .milliseconds(1) / 1_000)
  }

  private static func seconds(_ duration: Duration) -> String {
    String(format: "%.1f", duration / .milliseconds(1) / 1_000)
  }

  // MARK: The page

  private static func words(of line: Int) -> String { "Line \(line) of the day, with a few words in it" }

  private static let dayBefore = LocalDate("2026-11-24")!

  /// A line holding a to-do's row, planned on `day`.
  private static func todoRow(_ id: String, _ taskId: String, on day: LocalDate, words: String) -> String {
    let content = words.isEmpty ? "[]" : #"[{"type":"text","text":"\#(words)","styles":{}}]"#
    return #"{"id":"\#(id)","type":"task","props":{"taskId":"\#(taskId)","role":"plan","planDate":"\#(day.value)"},"content":\#(content),"children":[]}"#
  }

  /// A to-do due tomorrow, so on no strip of today; `paused` sets it aside, `deadline` moves its due date.
  private static func todo(_ id: String, paused: Bool = false, deadline: LocalDate? = nil) -> JSONValue {
    .object([
      "id": .string(id), "title": .string("A to-do"), "status": .string("open"), "paused": .bool(paused),
      "version": .number("1"), "deadlineOn": .string((deadline ?? LocalDate("2026-11-26")!).value),
      "attentionOn": .null,
    ])
  }

  private static func dayPage(_ day: LocalDate, _ lines: [String]) -> JSONValue {
    .object([
      "id": .string("day:\(day.value)"), "type": .string("daily"), "date": .string(day.value),
      "title": .string(""), "document": .string("[\(lines.joined(separator: ","))]"),
    ])
  }

  private static func documentPage(_ id: String, title: String, lines: [String]) -> JSONValue {
    .object([
      "id": .string(id), "type": .string("document"), "date": .null, "title": .string(title),
      "document": .string("[\(lines.joined(separator: ","))]"),
    ])
  }

  /// `page` with `line` added to the end of its document.
  private static func appended(_ line: String, to page: JSONValue) throws -> JSONValue {
    var object = try XCTUnwrap(page.objectValue)
    let document = try XCTUnwrap(object["document"]?.stringValue)
    object["document"] = .string(document.dropLast() + (document == "[]" ? "" : ",") + line + "]")
    return .object(object)
  }

  /// A line holding one date chip: an event on `date`.
  private static func chipLine(_ number: Int, on date: LocalDate) -> String {
    #"{"id":"chip-\#(number)","type":"paragraph","props":{},"content":[{"type":"dateMention","props":{"eventId":"event-\#(number)","date":"\#(date.value)"}}],"children":[]}"#
  }

  /// A workspace of 3,000 to-dos on today's page (`todayLines`, with the to-dos whose rows they hold) and on the
  /// `pastRows` rows a day of the days before it, with the strip's facts on today: of the past to-dos the first 100 are
  /// set aside and the next 100 are due the day before today, so none has a row today; and `chips` lines each holding
  /// a date chip, spread over the past pages, the first `chipsToday` dated today.
  ///
  /// With `tasks` (Task 8 of `native-phase-1e1.md`; without it the workspace is exactly as it was), the Tasks fixture
  /// on top, counting the past to-dos from 0 in the order they are made: to-dos 500 to 799 start on the 60 days after
  /// today, five a day; to-dos 1,000 to 1,149 are planned on the 30 days after today, five a day, on day pages of their
  /// own (so they are out of `Open` and in `Upcoming`); on every sixth past page, 50 in all, the second row is nested
  /// under the first; and a day template holds 10 rows of 10 to-dos of its own, nested two deep.
  ///
  /// With `linked` (`native-phase-1e3b.md`, Task 3), links over the plain open past to-dos, counting the workspace's
  /// to-dos from 0: 60 chains of ten, chain `c` the to-dos `1_210 + 10c ..< 1_220 + 10c`, each member blocked by the next
  /// (9 links a chain); chain 0's last blocked by `todo-1`, chain 1's last by `tiles-gone`, and every later chain's first
  /// by the to-do `1_810 + c`; then `tiles-gone` blocked by `todo-1` and by chain 1's first, a cycle through a deleted
  /// to-do (`deletedTasks` holds `tiles-gone`, `Order tiles`). 602 links, in that order.
  private static func workspace(
    todayLines: [String], todayTasks: [JSONValue], pastRows: Int, chips: Int, chipsToday: Int,
    drafts: DraftFixture? = nil, todayTasksLast: Bool = false, chipsOnDocuments: Int = 0, tasks withTasks: Bool = false,
    linked: Bool = false
  ) throws -> Workspace {
    var tasks = todayTasks
    var past: [(day: LocalDate, lines: [String])] = []
    var pastCount = 0
    var plannedLater: [String] = []
    var day = today
    while tasks.count < 3_000 {
      day = try XCTUnwrap(day.adding(days: -1))
      var rows = try (0..<min(pastRows, 3_000 - tasks.count)).map { index in
        let id = "past-\(day.value)-\(index)"
        var task: JSONValue
        switch pastCount {
        case 0..<100: task = todo(id, paused: true)
        case 100..<200: task = todo(id, deadline: dayBefore)
        default: task = todo(id)
        }
        if withTasks {
          if (500..<800).contains(pastCount) {
            let start = try XCTUnwrap(today.adding(days: 1 + (pastCount - 500) % 60))
            task = try setting("attentionOn", to: .string(start.value), in: task)
          }
          if (1_000..<1_150).contains(pastCount) { plannedLater.append(id) }
        }
        pastCount += 1
        tasks.append(task)
        return todoRow(id, id, on: day, words: "Something to do")
      }
      if withTasks, past.count % 6 == 0, rows.count >= 2 {
        rows = [nesting([rows[1]], under: rows[0])] + rows.dropFirst(2)
      }
      past.append((day, rows))
    }
    if todayTasksLast {
      // A real workspace gives the page's own to-dos no place at the front of its list.
      tasks = Array(tasks.dropFirst(todayTasks.count)) + todayTasks
    }
    for chip in 0..<chips {
      let page = chip * past.count / chips
      past[page].lines.append(chipLine(chip, on: chip < chipsToday ? today : past[page].day))
    }
    var pages = [dayPage(today, todayLines)] + past.map { dayPage($0.day, $0.lines) }
    // Events whose chips are on pages of no day, two to a page, all dated today.
    for number in 0..<chipsOnDocuments {
      if number % 2 == 0 {
        pages.append(documentPage("notes-\(number / 2)", title: "Trip notes \(number / 2)", lines: []))
      }
      pages[pages.count - 1] = try appended(chipLine(chips + number, on: today), to: pages[pages.count - 1])
    }
    if let drafts {
      // The to-dos a draft may offer: open, not set aside, and not due, so the ones past the first 200 of the past.
      let pastTasks = todayTasksLast ? tasks.dropLast(todayTasks.count) : tasks.dropFirst(todayTasks.count)
      let offered = pastTasks.dropFirst(200).compactMap { $0.objectValue?["id"]?.stringValue }
      pages += draftPages(drafts, offered: Array(offered))
    }
    if withTasks {
      for later in 0..<30 {
        let laterDay = try XCTUnwrap(today.adding(days: 1 + later))
        let ids = plannedLater[(later * 5)..<(later * 5 + 5)]
        pages.append(dayPage(laterDay, ids.map { todoRow("later-\($0)", $0, on: laterDay, words: "Something to do") }))
      }
      // Two to-dos at the top, each with two children, each child with one child of its own.
      func templateRow(_ number: Int, _ children: [String] = []) -> String {
        let row =
          #"{"id":"template-row-\#(number)","type":"task","props":{"taskId":"template-\#(number)","role":"plan"},"content":[{"type":"text","text":"Template to-do \#(number)","styles":{}}],"children":[]}"#
        return children.isEmpty ? row : nesting(children, under: row)
      }
      let outline = [0, 5].map { top in
        templateRow(top, [templateRow(top + 1, [templateRow(top + 2)]), templateRow(top + 3, [templateRow(top + 4)])])
      }
      pages.append(
        .object([
          "id": .string("template:day"), "type": .string("template"), "date": .null, "title": .string("Day"),
          "document": .string("[\(outline.joined(separator: ","))]"),
        ]))
      tasks += (0..<10).map { todo("template-\($0)") }
    }
    var world: JSONObject = [
      "revision": .number("1"), "timezone": .string("UTC"), "pages": .array(pages), "tasks": .array(tasks),
    ]
    if linked {
      let ids = try tasks.map { try XCTUnwrap($0.objectValue?["id"]?.stringValue) }
      world["links"] = .array(chainedLinks(of: ids).map(link))
      world["deletedTasks"] = .array([.object(["id": .string("tiles-gone"), "title": .string("Order tiles")])])
    }
    return try XCTUnwrap(Workspace(.object(world)))
  }

  /// The links of `workspace(…, linked: true)`, `(blocked, blocker)`, over the workspace's to-do ids in order.
  private static func chainedLinks(of ids: [String]) -> [(blocked: String, blocker: String)] {
    var pairs: [(blocked: String, blocker: String)] = []
    for chain in 0..<60 {
      let members = Array(ids[(1_210 + 10 * chain)..<(1_220 + 10 * chain)])
      for member in 0..<9 { pairs.append((members[member], members[member + 1])) }
      switch chain {
      case 0: pairs.append((members[9], "todo-1"))
      case 1: pairs.append((members[9], "tiles-gone"))
      default: pairs.append((members[0], ids[1_810 + chain]))
      }
    }
    pairs.append(("tiles-gone", "todo-1"))
    pairs.append(("tiles-gone", ids[1_220]))
    return pairs
  }

  private static func link(_ pair: (blocked: String, blocker: String)) -> JSONValue {
    .object([
      "blockedId": .string(pair.blocked), "blockerId": .string(pair.blocker),
      "createdAt": .string("2026-11-20T09:00:00.000Z"),
    ])
  }

  /// `parent`, a row with no children, holding `children`.
  private static func nesting(_ children: [String], under parent: String) -> String {
    let empty = #""children":[]}"#
    precondition(parent.hasSuffix(empty), "a row with no children")
    return parent.dropLast(3) + "[" + children.joined(separator: ",") + "]}"
  }

  /// `task` with `field` set to `value`.
  private static func setting(_ field: String, to value: JSONValue, in task: JSONValue) throws -> JSONValue {
    var object = try XCTUnwrap(task.objectValue)
    object[field] = value
    return .object(object)
  }

  // MARK: The day draft

  /// What the workspace holds of the day draft: today's page's draft, with the items `todayItems` gives (as JSON
  /// text) from the ids of to-dos it may offer, and a stored draft of 20 decided items on each of `pastDays` days
  /// before today.
  private struct DraftFixture {
    let pastDays: Int
    let todayItems: ([String]) -> [String]
    /// The ids of the to-dos today's draft lists as `N more open`, from the ids of to-dos it may offer.
    let todayMoreOpen: ([String]) -> [String]
    /// The ids of carried to-dos skipped, besides the items of every stored draft, in the drafts of the two days
    /// before today (so each reads as skipped on two earlier days, and carries `Another day`).
    let skippedOnTwoEarlierDays: ([String]) -> [String]

    init(
      pastDays: Int, todayItems: @escaping ([String]) -> [String],
      todayMoreOpen: @escaping ([String]) -> [String] = { _ in [] },
      skippedOnTwoEarlierDays: @escaping ([String]) -> [String] = { _ in [] }
    ) {
      self.pastDays = pastDays
      self.todayItems = todayItems
      self.todayMoreOpen = todayMoreOpen
      self.skippedOnTwoEarlierDays = skippedOnTwoEarlierDays
    }
  }

  private static func draftPage(of day: LocalDate, items: [String], moreOpen: [String] = []) -> JSONValue {
    .object([
      "id": .string("draft:day:\(day.value)"), "type": .string("draft"), "parentId": .string("day:\(day.value)"),
      "title": .string(""),
      "document": .string(
        #"{"status":"ready","recipe":\#(DayDraft.currentRecipe),"moreOpen":[\#(moreOpen.map { #""\#($0)""# }.joined(separator: ","))],"items":[\#(items.joined(separator: ","))]}"#),
    ])
  }

  /// Today's draft, and one stored draft for each of the days before it: 10 carried to-dos and 10 lines, applied and
  /// skipped alternately, 5 of the lines with `from`, 2 of them of recipe 3; the two latest also skip
  /// `skippedOnTwoEarlierDays`.
  private static func draftPages(_ fixture: DraftFixture, offered: [String]) -> [JSONValue] {
    var pages = [draftPage(of: today, items: fixture.todayItems(offered), moreOpen: fixture.todayMoreOpen(offered))]
    var day = today
    for number in 0..<fixture.pastDays {
      guard let before = day.adding(days: -1) else { break }
      day = before
      var items = (0..<10).map { k in
        carriedItem(
          "t\(k)", offered[(number * 10 + k) % offered.count], anchor: "", state: k % 2 == 0 ? "skipped" : "applied")
      }
      for k in 0..<10 {
        items.append(
          lineItem(
            "l\(k)", words: k == 0 ? "Gym" : "Line \(k) of \(day.value)", anchor: "",
            state: k % 2 == 0 ? "skipped" : "applied", from: k % 2 == 0 ? "line-\(day.value)-\(k)" : nil,
            recipe: k % 6 == 0 ? 3 : nil))
      }
      if number < 2 {
        for (k, taskId) in fixture.skippedOnTwoEarlierDays(offered).enumerated() {
          items.append(carriedItem("x\(k)", taskId, anchor: "", state: "skipped"))
        }
      }
      pages.append(draftPage(of: day, items: items))
    }
    return pages
  }

  private static func carriedItem(
    _ id: String, _ taskId: String, anchor: String, state: String, place: String = "after"
  ) -> String {
    #"{"id":"\#(id)","anchor":"\#(anchor)","place":"\#(place)","taskId":"\#(taskId)","state":"\#(state)"}"#
  }

  private static func lineItem(
    _ id: String, words: String, type: String = "bulletListItem", anchor: String, state: String, from: String? = nil,
    recipe: Int? = nil
  ) -> String {
    let block =
      #"{"id":"b-\#(id)","type":"\#(type)","props":{},"content":[{"type":"text","text":"\#(words)","styles":{}}],"children":[]}"#
    return #"{"id":"\#(id)","anchor":"\#(anchor)","place":"after","state":"\#(state)","block":\#(block)"#
      + (from.map { #","from":"\#($0)""# } ?? "") + (recipe.map { #","recipe":\#($0)"# } ?? "") + "}"
  }

  /// The fixture's draft reads as it is meant to: `suggestions` open ones, each placed on the page as a guest row.
  private static func expectTheDraft(of workspace: Workspace, suggestions: Int, slot: String) {
    guard let page = workspace.dayPage(today),
      let view = DraftView.of(page: page, in: workspace, index: TodoIndex(workspace))
    else { return XCTFail("today's draft") }
    XCTAssertEqual(view.suggestions.count, suggestions, "the suggestions of today's draft")
    XCTAssertEqual(view.suggestions.filter { $0.kind == .fill }.map(\.anchorId), [slot], "one fill, in the slot")
    XCTAssertEqual(view.moreOpen.count, Self.typingMoreOpen, "the to-dos of `N more open`")
    let blocks = Document.blocks(page.document)
    XCTAssertEqual(view.suggestions.compactMap { $0.guest(on: blocks) }.count, suggestions, "each placed on the page")
  }

  /// How the typing tests type with the draft: with suggestions on the page and a year of drafts stored unless
  /// `DAYTHREAD_FEEL_DRAFT=off` is given to the test runner, which gives the same run with no draft in the workspace,
  /// to read the draft's cost from the difference.
  /// `DAYTHREAD_FEEL_DRAFT` takes `placed` (the default), `held` or `off` (`DraftVariant`).
  private static var variant: DraftVariant? {
    DraftVariant(rawValue: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_DRAFT"] ?? "placed")
  }

  /// What the typing runs are made with on the page (`native-phase-1d2b.md`, Task 10). Every variant has the same
  /// page, including the empty to-do slot above the typed line, and a year of stored drafts but `off`.
  /// - `placed`: today's draft is on the page from the first state: four suggestions (one of them a fill in place of
  ///   the slot, which is not in the list) above the typed line and `3 more open`, folded.
  /// - `held`: today's draft is brought by a state after the first keystroke, so the typing runs with the suggestions
  ///   held (`Suggestions ready · Show`) and the hold never runs out.
  /// - `off`: no draft in the workspace.
  private enum DraftVariant: String {
    case placed, held, off
  }

  /// How many events the typed page's day has: `TEST_RUNNER_DAYTHREAD_FEEL_EVENTS` takes `few` (the default: two chips
  /// dated today, so the label and two rows) or `twenty` (twenty: ten chips on past day pages and ten on document
  /// pages), every one drawn as a row of the page above the typed line, labelled.
  private static var eventsVariant: EventsVariant? {
    EventsVariant(rawValue: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_EVENTS"] ?? "few")
  }

  private enum EventsVariant: String {
    case few, twenty

    var rows: Int { self == .few ? 2 : 20 }
  }

  /// Whether the typed page's suggestions carry `Another day`: `TEST_RUNNER_DAYTHREAD_FEEL_MOVES` takes `none` (the
  /// default: the fixture as it was) or `four` (the four placed suggestions are carried to-dos, each skipped in the
  /// drafts of the two days before today, so each ends in the menu button).
  private static var movesVariant: MovesVariant? {
    MovesVariant(rawValue: ProcessInfo.processInfo.environment["DAYTHREAD_FEEL_MOVES"] ?? "none")
  }

  private enum MovesVariant: String {
    case without = "none", four
  }

  /// The to-dos `four` makes its suggestions and has skipped on the two days before today: `offered[400..<404]`. The
  /// stored drafts of the days that have a day page (one for each 100 to-dos of the past, 29 or 30 days) name
  /// `offered[0..<10 * days]`, below 310, so no other draft of the fixture names these four.
  private static func skippedTwice(_ offered: [String]) -> [String] { Array(offered[400..<(400 + typingSuggestions)]) }

  /// The suggestions the typed page's draft holds, placed above the line typed into.
  private static let typingSuggestions = 4
  /// The to-dos the typed page's draft lists as `N more open`.
  private static let typingMoreOpen = 3
  /// The empty to-do slot on the typed page, two lines above the line typed into.
  private static func slotId(of count: Int) -> String { "line-\(count / 2 - 2)" }
  /// Days before today that hold a stored draft: a year of use.
  private static let yearOfDrafts = 365

  /// The typing tests' workspace: today's page of `count` lines and 3,000 to-dos in all. Every third line of the page
  /// (the first, the fourth, …) is a to-do due tomorrow, so its row draws a marks line; the lines typed into (the
  /// 150th, the 5th) are not. The rest are planned on the days before, 100 a day, so the rows' facts read an index of
  /// a workspace that size. The strip above the page is on screen too: 100 of those to-dos are set aside, 100 are due
  /// and have no row today, and the past pages hold 200 chips, 2 of them dated today. With `draft`, today's page has
  /// a ready draft of `typingSuggestions` suggestions placed above the line typed into, and each of the
  /// `yearOfDrafts` days before it a stored draft of 20 decided items.
  ///
  /// With `marked` (`native-phase-1e3c.md`, Task 8), the line typed into is a to-do row instead, `todo-<target>`, with
  /// a weekly repeat and links from it to `todo-1` and `todo-4` (both open, on the same page): its marks draw the
  /// repeat mark and `Blocked by 2`, the day row's two controls. With `linked`, 604 links in all.
  ///
  /// With `chipped` (`native-phase-1f1.md`, Task 11), the line typed into holds a date chip dated the day before, then
  /// a space and its words, so typing at its end grows the text after the chip; no events row of today is added.
  private static func typingWorkspace(
    page count: Int, draft: Bool, linked: Bool = false, marked: Bool = false, chipped: Bool = false
  ) throws -> Workspace {
    var tasks: [JSONValue] = []
    let slot = Self.slotId(of: count)
    let target = count / 2
    let lines = (1...count).map { index in
      if "line-\(index)" == slot {
        // The empty to-do the day's template leaves, as the editor makes it: no to-do of the workspace's behind it.
        return Self.todoRow(slot, "editor-task:\(slot)", on: Self.today, words: "")
      }
      if chipped && index == target {
        return #"{"id":"line-\#(index)","type":"paragraph","props":{},"content":[{"type":"dateMention","props":{"eventId":"event-typed","date":"\#(Self.dayBefore.value)"}},{"type":"text","text":" \#(Self.words(of: index))","styles":{}}],"children":[]}"#
      }
      guard index % 3 == 1 || (marked && index == target) else {
        return #"{"id":"line-\#(index)","type":"paragraph","props":{},"content":[{"type":"text","text":"\#(Self.words(of: index))","styles":{}}],"children":[]}"#
      }
      tasks.append(Self.todo("todo-\(index)"))
      return Self.todoRow("line-\(index)", "todo-\(index)", on: Self.today, words: Self.words(of: index))
    }
    let moves = try XCTUnwrap(Self.movesVariant, "DAYTHREAD_FEEL_MOVES is none or four")
    let fixture: DraftFixture? =
      draft
      ? DraftFixture(
        pastDays: yearOfDrafts,
        todayItems: { offered in
          let above = "line-\(target - 1)"
          let farther = "line-\(target - 4)"
          if moves == .four {
            // Four carried to-dos, each skipped on the two days before today: each suggestion ends in `Another day`.
            let skipped = Self.skippedTwice(offered)
            return [
              carriedItem("s1", skipped[0], anchor: slot, state: "open", place: "fill"),
              carriedItem("s2", skipped[1], anchor: above, state: "open"),
              carriedItem("s3", skipped[2], anchor: farther, state: "open"),
              carriedItem("s4", skipped[3], anchor: farther, state: "open"),
            ]
          }
          return [
            carriedItem("s1", offered[0], anchor: slot, state: "open", place: "fill"),
            carriedItem("s2", offered[1], anchor: above, state: "open"),
            lineItem("s3", words: "Call the dentist", anchor: farther, state: "open", from: "line-yesterday"),
            lineItem("s4", words: "Water the plants", anchor: farther, state: "open"),
          ]
        },
        todayMoreOpen: { offered in Array(offered[2..<(2 + typingMoreOpen)]) },
        skippedOnTwoEarlierDays: { offered in moves == .four ? Self.skippedTwice(offered) : [] })
      : nil
    // `twenty`: ten events on past day pages and ten on document pages, on top of the 190 chips of other days.
    let events = try XCTUnwrap(Self.eventsVariant, "DAYTHREAD_FEEL_EVENTS is few or twenty")
    var copy = try Self.workspace(
      todayLines: lines, todayTasks: tasks, pastRows: 100, chips: 200, chipsToday: events == .twenty ? 10 : 2,
      drafts: fixture, todayTasksLast: true, chipsOnDocuments: events == .twenty ? 10 : 0, linked: linked)
    if marked { copy = try Self.marking("todo-\(target)", blockedBy: ["todo-1", "todo-4"], in: copy) }
    Self.expectTheStrip(of: copy)
    if draft { Self.expectTheDraft(of: copy, suggestions: Self.typingSuggestions, slot: slot) }
    return copy
  }

  /// `workspace` with a weekly repeat of `taskId` and links from it to each of `blockers`, after the links it holds.
  private static func marking(_ taskId: String, blockedBy blockers: [String], in workspace: Workspace) throws
    -> Workspace
  {
    var world = try XCTUnwrap(workspace.json().objectValue)
    let repeatRecord: JSONValue = .object([
      "id": .string("repeat-\(taskId)"), "taskId": .string(taskId), "every": .string("week"),
      "interval": .number("1"), "from": .string("schedule"), "slot": .string(today.value),
      "start": .string(today.value), "createdAt": .string("2026-11-20T09:00:00.000Z"),
    ])
    world["todoRepeats"] = .array((world["todoRepeats"]?.arrayValue ?? []) + [repeatRecord])
    world["links"] = .array((world["links"]?.arrayValue ?? []) + blockers.map { link((blocked: taskId, blocker: $0)) })
    return try XCTUnwrap(Workspace(.object(world)))
  }

  /// `workspace` with `words` typed at the end of line `target` of today's page (its text found by `words(of:)`).
  private static func withWordsTyped(_ words: String, into target: Int, of workspace: Workspace) throws -> Workspace {
    var copy = workspace
    let place = try XCTUnwrap(copy.pages.firstIndex { $0.id == "day:\(today.value)" }, "today's page")
    var raw = copy.pages[place].raw
    let document = try XCTUnwrap(raw["document"]?.stringValue)
    let line = #""text":"\#(Self.words(of: target))""#
    XCTAssertEqual(document.components(separatedBy: line).count, 2, "line \(target)'s words are on the page once")
    raw["document"] = .string(
      document.replacingOccurrences(of: line, with: #""text":"\#(Self.words(of: target))\#(words)""#))
    copy.pages[place] = try XCTUnwrap(Page(.object(raw)))
    return copy
  }

  /// A model signed in as `one`, on a store on disk holding `typingWorkspace`, its engine past its first pass; from
  /// then on the server holds every call, saves included, and answers none.
  ///
  /// With the `held` variant the copy has no draft for today: the draft page comes back in the `LateDraft`, to be
  /// brought by `bring()` once the first keystroke is in.
  private func model(
    page count: Int, linked: Bool = false, marked: Bool = false, chipped: Bool = false
  ) async throws -> (AppModel, SyncEngine, LateDraft) {
    let variant = try XCTUnwrap(Self.variant, "DAYTHREAD_FEEL_DRAFT is placed, held or off")
    var copy = try Self.typingWorkspace(
      page: count, draft: variant != .off, linked: linked, marked: marked, chipped: chipped)
    let late = LateDraft()
    if variant == .held {
      let id = "draft:day:\(Self.today.value)"
      late.draftPage = try XCTUnwrap(copy.page(id), "today's draft")
      copy.pages.removeAll { $0.id == id }
    }

    let url = FileManager.default.temporaryDirectory.appendingPathComponent("typing-feel-\(UUID().uuidString).store")
    storeURL = url
    let store = try SwiftDataWorkspaceStore.open(at: url)
    try await store.replace(with: copy, owner: "one")
    let server = TestServer([
      .account(Account(owner: "one", email: "one@example.com", signIn: true)),
      .workspace(.unchanged(revision: copy.revision, owner: "one")),
    ])
    let tokens = MemoryTokenStore()
    try tokens.write(one)
    let engine = SyncEngine(transport: server, tokens: tokens, store: store, sleep: SyncEngine.sleep, now: { noon })
    let model = AppModel(
      engine: engine, keepsChanges: true, now: { noon }, states: late.follow(engine.states), asksForDayDrafts: false)
    model.start()
    try await until(
      "the model signed in and showed the copy",
      held: { "phase \(model.state.phase), \(model.workspace == nil ? "no copy" : "a copy")" }
    ) { model.state.phase == .ready && model.workspace != nil }
    await engine.settled()
    await server.hold()
    // Kept for the tear-down only once it holds: a throw before this leaves the tear-down nothing to wait for, so the
    // test fails at once with its message (the tear-down waits for a held save, which only a holding server gets).
    self.server = server
    return (model, engine, late)
  }

  /// Hands the engine's states to the model, and from `bring()` on each of them with today's draft page added: the
  /// draft arrives by a state, as it does while he types, and every state after it still holds it (the engine's own
  /// copy never does, since its server answers nothing).
  @MainActor
  private final class LateDraft {
    var draftPage: Page?
    private var brought = false
    private var latest: SyncState?
    private var continuation: AsyncStream<SyncState>.Continuation?
    private var forwarding: Task<Void, Never>?

    func follow(_ source: AsyncStream<SyncState>) -> AsyncStream<SyncState> {
      let (stream, continuation) = AsyncStream.makeStream(of: SyncState.self)
      self.continuation = continuation
      forwarding = Task { [weak self] in
        for await state in source { self?.pass(state) }
      }
      return stream
    }

    /// The draft arrives with a state of its own: the last one, with the draft's page in its workspace.
    func bring() {
      brought = true
      if let latest { continuation?.yield(withDraft(latest)) }
    }

    private func pass(_ state: SyncState) {
      latest = state
      continuation?.yield(withDraft(state))
    }

    private func withDraft(_ state: SyncState) -> SyncState {
      guard brought, let draftPage, state.workspace != nil else { return state }
      var drawn = state
      drawn.workspace?.pages.append(draftPage)
      return drawn
    }

    isolated deinit {
      forwarding?.cancel()
      continuation?.finish()
    }
  }

  private func feelWindow() throws -> UIWindow {
    let scene = try XCTUnwrap(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first, "the test host has a scene")
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
    return window
  }

  private static func textView(in view: UIView) -> UITextView? {
    if let view = view as? UITextView { return view }
    return view.subviews.lazy.compactMap { textView(in: $0) }.first
  }
}
