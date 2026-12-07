import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// What the reader reported once: `applied`'s lists and owner (a tuple is not `Equatable`); its state is `appliedAt`.
private struct Applied: Equatable {
  let lists: Int
  let owner: String?
}

/// A reader whose every call waits for the test to release it (`waits`, in the order called). It counts its calls,
/// records per call what it was asked and whether it was lent an index, and answers the workspace's index and the
/// number of calls so far.
private actor CountedGate {
  let waits = Waits()
  private(set) var calls = 0
  private(set) var lent: [Bool] = []
  private(set) var asked: [LocalDate] = []
  /// Per call, whether the index it was lent holds the to-do `lent-only`, which only a lent index of another
  /// workspace holds.
  private(set) var lentTheMarked: [Bool] = []

  func called(_ day: LocalDate, lent previous: TodoIndex?) -> Int {
    calls += 1
    asked.append(day)
    lent.append(previous != nil)
    lentTheMarked.append(previous?.task("lent-only") != nil)
    return calls
  }

  /// Lets every call made so far run.
  func releaseAll() async {
    for index in 0..<(await waits.requested.count) { await waits.release(index) }
  }

  nonisolated var read: OffMainReader<LocalDate, Int>.Read {
    { [self] from, previous in
      let number = await called(from.asked, lent: previous)
      try? await waits.wait(.zero)
      return (TodoIndex(from.workspace), number)
    }
  }
}

/// The Tasks world at `revision`, so a copy of it is a state of its own.
private func tasksWorld(revision: Int) throws -> Workspace {
  var object = try #require(try TasksFixtures.workspace().json().objectValue)
  object["revision"] = .number(String(revision))
  return try #require(Workspace(.object(object)))
}

/// A reader of the Tasks world signed in as `one` at Thursday noon, asking for a day; what it reports is recorded.
@MainActor
private final class Probe {
  let harness: Harness
  let gate = CountedGate()
  var applied: [Applied] = []
  /// The state each reading reported through `applied` is of, in the order applied.
  var appliedAt: [OffMainReader<LocalDate, Int>.ReadAt] = []
  /// What `moved` reported: the state each reading found unchanged moved the shown lists to.
  var moved: [OffMainReader<LocalDate, Int>.ReadAt] = []
  var updatesNeeded = 0
  /// What the reader is lent while it holds no index of its own; set before `reader` is first read.
  var lend: (@MainActor () -> (workspace: Workspace, index: TodoIndex, owner: String?)?)?

  lazy var reader = OffMainReader<LocalDate, Int>(
    model: harness.model, read: gate.read,
    applied: { [weak self] lists, owner, readAt in
      self?.applied.append(Applied(lists: lists, owner: owner))
      self?.appliedAt.append(readAt)
    },
    needsUpdate: { [weak self] in self?.updatesNeeded += 1 },
    moved: { [weak self] readAt in self?.moved.append(readAt) }, lend: lend)

  init() async throws {
    harness = try await TasksScreen.harness()
  }

  var model: AppModel { harness.model }

  /// The account `two` drawn, its copy at `revision`.
  func signedInAsTwo(revision: Int) async throws {
    await harness.server.add([.workspace(.full(try tasksWorld(revision: revision), owner: "two"))])
    await harness.model.refresh()
    await harness.engine.settled()
    try await soon { self.model.state.owner == "two" && self.model.state.workspace != nil }
  }

  /// Asked, read and applied: the reading `number` (counted from zero) released once asked.
  func readAndApplied(_ asked: LocalDate, number: Int) async throws {
    let before = applied.count
    reader.ask(asked)
    try await eventually { await self.gate.waits.requested.count == number + 1 }
    await gate.waits.release(number)
    try await soon { self.applied.count == before + 1 }
  }
}

/// The account a test's lend says its index was built under.
@MainActor
private final class LentOwner {
  var owner = "one"
}

private let tomorrow = LocalDate("2026-11-27")!
private let saturday = LocalDate("2026-11-28")!

@MainActor
struct OffMainReaderTests {
  @Test func nothing_is_read_before_it_appears() async throws {
    let probe = try await Probe()
    let today = probe.model.today
    probe.reader.ask(today)
    #expect(probe.reader.readingsStarted == 0)

    probe.reader.appeared()
    probe.reader.ask(today)
    #expect(probe.reader.readingsStarted == 1)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    await probe.gate.releaseAll()
    try await soon { probe.applied.count == 1 }
  }

  @Test func an_older_reading_is_never_applied_over_a_newer() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.ask(tomorrow)
    #expect(probe.reader.readingsStarted == 1, "one reading in flight")

    await probe.gate.waits.release(0)
    try await eventually { await probe.gate.waits.requested.count == 2 }
    #expect(probe.reader.readingsStarted == 2)
    #expect(probe.applied.isEmpty, "the first, overtaken, is not applied")

    await probe.gate.waits.release(1)
    try await soon { !probe.applied.isEmpty }
    #expect(probe.applied == [Applied(lists: 2, owner: "one")])
    #expect(probe.reader.readingsApplied == 1)
  }

  @Test func of_several_asks_while_one_is_out_only_the_latest_is_read() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.ask(tomorrow)
    probe.reader.ask(saturday)
    #expect(probe.reader.readingsStarted == 1)

    await probe.gate.waits.release(0)
    try await eventually { await probe.gate.waits.requested.count == 2 }
    await probe.gate.waits.release(1)
    try await soon { probe.applied.count == 1 }
    #expect(await probe.gate.asked == [TasksFixtures.today, saturday], "the one waiting is the latest ask")
    #expect(probe.reader.readingsStarted == 2, "one more, not one per ask")
    #expect(probe.applied == [Applied(lists: 2, owner: "one")])
  }

  /// The rule as it is: the window gates starting a reading, not applying one already out.
  @Test func a_reading_back_after_it_disappeared_is_applied() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.disappeared()

    await probe.gate.waits.release(0)
    try await soon { probe.applied.count == 1 }
    #expect(probe.reader.readingsApplied == 1)
    #expect(probe.reader.appliedOwner == "one")
    #expect(!probe.reader.inWindow)
  }

  @Test func the_same_ask_reads_nothing() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    let started = probe.reader.readingsStarted

    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == started)
  }

  @Test func a_state_with_the_same_workspace_reports_nothing() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    let started = probe.reader.readingsStarted

    // A state that changes only the offline flag: the server, asked, does not answer.
    await probe.harness.model.refresh()
    try await soon { probe.model.state.offline }
    probe.reader.ask(TasksFixtures.today)

    // The key holds the published number, so it is read; off the main actor its workspace is found to be the shown one.
    #expect(probe.reader.readingsStarted == started + 1)
    try await soon { probe.reader.shown?.readAt == probe.reader.readAtNow }
    #expect(await probe.gate.calls == 1, "the reader is not called")
    #expect(probe.applied.count == 1)
    #expect(probe.reader.readingsApplied == 1)
  }

  @Test func off_its_window_it_admits_no_update() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    #expect(probe.reader.admitsUpdate())
    probe.reader.disappeared()
    let away = probe.reader.updatesOffWindow

    #expect(!probe.reader.admitsUpdate())
    #expect(probe.reader.updatesOffWindow == away + 1)
    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == 0)

    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == 1)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    await probe.gate.releaseAll()
    try await soon { probe.applied.count == 1 }
  }

  @Test func a_reading_back_under_another_owner_asks_again() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }

    try await probe.signedInAsTwo(revision: 2)
    await probe.gate.waits.release(0)

    try await soon { probe.updatesNeeded == 1 }
    #expect(probe.applied.isEmpty)
    #expect(probe.reader.readingsApplied == 0)
    #expect(probe.reader.appliedOwner == nil)
  }

  @Test func the_index_is_lent_only_within_an_owner() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    try await probe.readAndApplied(tomorrow, number: 1)
    #expect(await probe.gate.lent == [false, true], "the second reading under one is lent the first's index")

    // Under `two`, before anything of the account change is told: the index built under `one` is not lent.
    try await probe.signedInAsTwo(revision: 2)
    try await probe.readAndApplied(TasksFixtures.today, number: 2)
    #expect(await probe.gate.lent == [false, true, false])
    #expect(probe.applied.last == Applied(lists: 3, owner: "two"))
    try await probe.readAndApplied(tomorrow, number: 3)
    #expect(await probe.gate.lent == [false, true, false, true], "within two, two's own index is lent")

    probe.reader.accountChanged()
    try await probe.readAndApplied(TasksFixtures.today, number: 4)
    #expect(await probe.gate.lent == [false, true, false, true, false], "after an account change, none")
  }

  @Test func account_changed_forgets_shown_and_the_applied_owner() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    #expect(probe.reader.shown != nil)
    #expect(probe.reader.appliedOwner == "one")

    probe.reader.accountChanged()
    #expect(probe.reader.shown == nil)
    #expect(probe.reader.appliedOwner == nil)

    let started = probe.reader.readingsStarted
    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == started + 1, "the same ask is read again")
    try await eventually { await probe.gate.waits.requested.count == 2 }
    await probe.gate.releaseAll()
    try await soon { probe.applied.count == 2 }
  }

  // MARK: A reading out across an account change (the reset may run off the window, where no ask follows it)

  /// A reading of `one` started, then the account changed while it is out; the state shows `one` again when it
  /// returns (the account went one, another, one; the reader sees only the resets).
  private func aReadingOutAcrossAReset(_ probe: Probe) async throws {
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.accountChanged()
    await probe.gate.waits.release(0)
    try await soon { probe.updatesNeeded == 1 || !probe.applied.isEmpty }
  }

  @Test func a_reading_started_before_an_account_change_is_never_applied() async throws {
    let probe = try await Probe()
    try await aReadingOutAcrossAReset(probe)

    #expect(probe.applied.isEmpty)
    #expect(probe.reader.readingsApplied == 0)
    #expect(probe.reader.shown == nil)
    #expect(probe.reader.appliedOwner == nil)
    #expect(probe.updatesNeeded == 1, "an update is asked for")
  }

  @Test func a_reading_started_before_an_account_change_lends_its_index_to_none() async throws {
    let probe = try await Probe()
    try await aReadingOutAcrossAReset(probe)

    probe.reader.ask(tomorrow)
    try await eventually { await probe.gate.waits.requested.count == 2 }
    #expect(await probe.gate.lent == [false, false])
    await probe.gate.releaseAll()
  }

  @Test func after_a_reading_dropped_by_an_account_change_the_next_ask_is_read() async throws {
    let probe = try await Probe()
    try await aReadingOutAcrossAReset(probe)
    let started = probe.reader.readingsStarted

    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == started + 1, "the same ask is read again")
    try await eventually { await probe.gate.waits.requested.count == 2 }
    await probe.gate.waits.release(1)
    try await soon { !probe.applied.isEmpty }
    #expect(probe.applied == [Applied(lists: 2, owner: "one")], "only the reading started after the change")
  }

  /// A newer ask waiting when the account changes is of the screen's choice before the reset too: the reading out,
  /// dropped when it returns, starts nothing for it and asks an update, so the screen asks again for what is drawn.
  @Test func an_ask_waiting_across_an_account_change_is_dropped_and_an_update_asked() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.ask(tomorrow)
    #expect(probe.reader.readingsStarted == 1, "the newer ask waits for the reading out")

    probe.reader.accountChanged()
    await probe.gate.waits.release(0)
    try await soon { probe.updatesNeeded == 1 }
    #expect(probe.applied.isEmpty)
    #expect(probe.moved.isEmpty)
    #expect(probe.reader.readingsApplied == 0)
    #expect(probe.reader.readingsStarted == 1, "the waiting ask, of before the reset, starts nothing")

    probe.reader.ask(tomorrow)
    #expect(probe.reader.readingsStarted == 2, "the next ask is read")
    try await eventually { await probe.gate.waits.requested.count == 2 }
    await probe.gate.releaseAll()
    try await soon { probe.applied.count == 1 }
  }

  // MARK: The state a reading is of (§17.5's hold waits for a reading at or past a published number)

  @Test func applied_hands_the_reading_its_state() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    // Read in the ask's turn: the state the workspace read is of.
    let asked = probe.reader.readAtNow
    try await eventually { await probe.gate.waits.requested.count == 1 }
    await probe.gate.releaseAll()
    try await soon { probe.applied.count == 1 }

    #expect(probe.appliedAt == [asked])
    #expect(probe.moved.isEmpty, "a reading applied moves nothing")
  }

  @Test func a_reading_found_unchanged_reports_the_state_it_moved_to() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    let first = try #require(probe.appliedAt.first)

    // A state that changes only the offline flag: the server, asked, does not answer.
    await probe.harness.model.refresh()
    try await soon { probe.model.state.offline }
    probe.reader.ask(TasksFixtures.today)
    let asked = probe.reader.readAtNow
    // In the ask's turn, before the reading can return: a tick's record replayed, so the state drawn moves on.
    #expect(probe.model.tick(taskId: "bank"))
    #expect(probe.reader.readAtNow != asked)

    try await soon { !probe.moved.isEmpty }
    #expect(probe.moved == [asked], "the state the reading read, not the one drawn when it returned")
    #expect(asked != first, "the state moved on from the one applied")
    #expect(probe.applied.count == 1)
    #expect(probe.appliedAt == [first])
    #expect(probe.reader.readingsApplied == 1)
    #expect(await probe.gate.calls == 1, "the reader is not called")
  }

  /// A reading that would be found unchanged, started before an account change: dropped whole, it reports nothing,
  /// neither through `applied` nor through `moved`.
  @Test func a_reading_dropped_by_an_account_change_moves_nothing() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    await probe.harness.model.refresh()
    try await soon { probe.model.state.offline }

    probe.reader.ask(TasksFixtures.today)
    #expect(probe.reader.readingsStarted == 2)
    // In the ask's turn: the reading is out, and returns only after the reset.
    probe.reader.accountChanged()
    try await soon { probe.updatesNeeded == 1 }

    #expect(probe.moved.isEmpty)
    #expect(probe.applied.count == 1)
    #expect(probe.appliedAt.count == 1)
    #expect(probe.reader.shown == nil)
  }

  // MARK: Forgetting and lending (1e.3c, D62)

  @Test func forget_drops_the_index_and_the_shown_reading() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    #expect(probe.reader.holdsAnIndex)
    #expect(probe.reader.shown != nil)

    probe.reader.forget()
    #expect(!probe.reader.holdsAnIndex)
    #expect(probe.reader.shown == nil)
    #expect(probe.reader.appliedOwner == nil)
    // Its asks reset: the same ask is read again, lent nothing.
    try await probe.readAndApplied(TasksFixtures.today, number: 1)
    #expect(await probe.gate.lent == [false, false])
  }

  @Test func a_reading_out_when_forgotten_keeps_no_index() async throws {
    let probe = try await Probe()
    probe.reader.appeared()
    probe.reader.ask(TasksFixtures.today)
    try await eventually { await probe.gate.waits.requested.count == 1 }
    probe.reader.forget()
    await probe.gate.waits.release(0)
    try await soon { probe.updatesNeeded == 1 }
    #expect(!probe.reader.holdsAnIndex)
    #expect(probe.applied.isEmpty)
  }

  @Test func a_lent_index_is_the_first_reads_previous() async throws {
    let probe = try await Probe()
    let other = try copy(pages: [], tasks: [task("lent-only", "Lent")])
    let lentIndex = TodoIndex(other)
    let lentTo = LentOwner()
    probe.lend = { (other, lentIndex, lentTo.owner) }
    probe.reader.appeared()
    try await probe.readAndApplied(TasksFixtures.today, number: 0)
    #expect(await probe.gate.lentTheMarked == [true], "the lent index is the first reading's previous")
    // Once it holds an index of its own, that one is lent, not the hook's.
    try await probe.readAndApplied(tomorrow, number: 1)
    #expect(await probe.gate.lentTheMarked == [true, false])
    #expect(await probe.gate.lent == [true, true])

    // An index lent under another account is not taken.
    probe.reader.forget()
    lentTo.owner = "two"
    try await probe.readAndApplied(TasksFixtures.today, number: 2)
    #expect(await probe.gate.lent == [true, true, false])
  }
}
