import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

/// Whether `view`'s lists, applied, show a row of `taskId`.
@MainActor
private func shows(_ tasks: TasksScreen, _ view: TaskLists.View, _ taskId: String) -> Bool {
  tasks.items(view).contains { $0.taskId == taskId }
}

/// The world moved on: the same to-dos (each with `changing`'s fields) at revision `revision`, so the workspace drawn
/// differs.
private func later(revision: Int, changing changes: [String: JSONObject] = [:]) throws -> Workspace {
  var object = try #require(try TasksFixtures.workspace(changing: changes).json().objectValue)
  object["revision"] = .number(String(revision))
  return try #require(Workspace(.object(object)))
}

/// A reader that waits for the test to release each call (`waits`, in the order called), and records how many ran
/// at once.
actor ReadGate {
  let waits = Waits()
  private(set) var running = 0
  private(set) var most = 0

  func enter() {
    running += 1
    most = max(most, running)
  }

  func leave() { running -= 1 }

  /// Lets every call made so far run.
  func releaseAll() async {
    for index in 0..<(await waits.requested.count) { await waits.release(index) }
  }

  nonisolated var read: TasksViewController.Read {
    { [self] workspace, previous, view, today, held in
      await enter()
      try? await waits.wait(.zero)
      let answer = await TasksViewController.readOffMain(workspace, previous, view, today, held)
      await leave()
      return answer
    }
  }
}

/// Sleeps the test ends one by one (`release(_:)`, in the order asked), deaf to their cancellation: a cancelled one
/// still returns, late, when released.
actor DeafSleeps {
  private(set) var requested = 0
  private(set) var returned = 0
  private var pending: [Int: CheckedContinuation<Void, Never>] = [:]
  private var released: Set<Int> = []

  func wait(_ duration: Duration) async throws {
    let id = requested
    requested += 1
    if !released.contains(id) {
      await withCheckedContinuation { pending[id] = $0 }
    }
    returned += 1
  }

  func release(_ index: Int) {
    released.insert(index)
    pending.removeValue(forKey: index)?.resume()
  }
}

/// The rows the list holds now, whichever view's lists they are.
@MainActor
private func rowsHeld(_ tasks: TasksScreen) -> [TaskLists.ItemID] {
  tasks.drawn()
  return tasks.screen.list.dataSource.snapshot().itemIdentifiers.compactMap {
    if case .row(let id) = $0 { id } else { nil }
  }
}

/// A to-do row under `pageId`'s rows, typed on that page: the document as drawn with it.
private func typed(_ taskId: String, _ title: String, on pageId: String, in workspace: Workspace?) throws
  -> (document: String, base: String)
{
  let base = try #require(workspace?.page(pageId)?.document)
  let words: JSONValue = .array([.object(["type": .string("text"), "text": .string(title), "styles": .object([:])])])
  let added = Block(
    id: "row-\(taskId)", type: "task", props: ["taskId": .string(taskId), "role": .string("plan")], content: words,
    children: [])
  return (Document.write(Document.blocks(base) + [added]), base)
}

/// The Tasks screen (§15.3, §15.5, §15.7): its loading state, its lists worked out off the main actor only when what
/// they read changed and only while shown, the newest reading alone applied, the second's hold of a tick, the
/// `Blocked by` line kept until a drag, the account change, midnight and the pull.
@MainActor
@Suite struct TasksScreenTests {
  @Test func with_no_copy_it_says_loading_tasks_alone() async throws {
    let h = try await TasksScreen.harness(starts: false)
    let tasks = try TasksScreen(h)

    let loading = try #require(tasks.screen.contentUnavailableConfiguration as? UIContentUnavailableConfiguration)
    #expect(loading.text == "Loading tasks…")
    #expect(tasks.screen.navigationItem.title == "")
    #expect(tasks.screen.list.collectionView.isHidden)

    h.model.start()
    try await soon { tasks.screen.navigationItem.title == "Tasks" && !tasks.items(.today).isEmpty }
    #expect(tasks.screen.contentUnavailableConfiguration == nil)
    #expect(!tasks.screen.list.collectionView.isHidden)
    #expect(tasks.items(.today) == (try TasksFixtures.lists(.today)).sections.flatMap(\.rows).map(\.id))
    tasks.close()
  }

  @Test func it_opens_on_today_with_a_large_title() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())

    #expect(tasks.screen.selectedView == .today)
    #expect(tasks.screen.navigationItem.largeTitleDisplayMode == .always)
    try await soon { !tasks.items(.today).isEmpty }
    #expect(tasks.screen.navigationItem.title == "Tasks")
    tasks.close()
  }

  @Test func a_segment_shows_its_list_from_the_top() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { !tasks.items(.today).isEmpty }
    let collectionView = tasks.screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 200), animated: false)

    tasks.screen.select(.open)

    #expect(tasks.screen.selectedView == .open)
    // The title, collapsed by the scroll, expands as the list goes to its top: read once the bar is laid out.
    try await soon {
      tasks.drawn()
      return abs(collectionView.contentOffset.y + collectionView.adjustedContentInset.top) < 0.5
    }
    try await soon { !tasks.items(.open).isEmpty }
    #expect(tasks.items(.open) == (try TasksFixtures.lists(.open)).sections.flatMap(\.rows).map(\.id))
    tasks.close()
  }

  @Test func a_state_with_the_same_workspace_applies_no_lists() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.readingsApplied == 1 }

    // A state that changes only the offline flag: the server, asked, does not answer. (An unchanged answer publishes
    // no state.) It may be asked about, off the main actor; its lists are not applied.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    try await turns()
    #expect(tasks.screen.readingsApplied == 1)

    // A state with a new revision.
    await h.server.add([.workspace(.full(try later(revision: 2), owner: "one"))])
    await h.model.refresh()
    try await soon { tasks.screen.readingsApplied == 2 }
    tasks.close()
  }

  /// A burst of states whose workspaces are equal but built apart (a stored draft is drawn over each one again): each
  /// may start a reading, none is applied. The main actor compares no workspace: what it compares holds none.
  @Test func a_burst_of_equal_workspaces_applies_the_list_once() async throws {
    let world = try TasksFixtures.workspace()
    let milk = try typed("milk", "Buy milk", on: "errands", in: world)
    let stored = PageDraft(
      pageId: "errands", owner: "one", base: ContentKey.of(milk.base), baseDocument: milk.base,
      document: milk.document, singleDeleteIds: [], sent: nil, changedAt: Date(timeIntervalSince1970: 1_795_694_400))
    let h = try await TasksScreen.harness(drafts: [stored])
    let tasks = try TasksScreen(h)
    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "milk") && tasks.screen.readingsApplied == 1 }
    let started = tasks.screen.readingsStarted

    // The server sends the same copy again each time: each state's workspace is built anew, the draft drawn over it.
    for _ in 0..<5 {
      let published = h.model.state.published
      await h.server.add([.workspace(.full(world, owner: "one"))])
      await h.model.refresh()
      try await soon { h.model.state.published > published }
    }
    try await soon { tasks.screen.readingsStarted > started }
    try await turns()
    #expect(tasks.screen.readingsApplied == 1, "nothing applied again")
    #expect(shows(tasks, .open, "milk"))
    tasks.close()
  }

  @Test func an_older_reading_is_never_applied_over_a_newer_and_two_never_overlap() async throws {
    let gate = ReadGate()
    let tasks = try TasksScreen(try await TasksScreen.harness(), read: gate.read)
    try await eventually { await gate.waits.requested.count == 1 }
    tasks.screen.select(.open)
    tasks.drawn()
    try await turns()
    #expect(await gate.waits.requested.count == 1, "the newer waits for the one out")

    await gate.waits.release(0)
    try await eventually { await gate.waits.requested.count == 2 }
    #expect(tasks.screen.readingsApplied == 0, "the first, overtaken, is not applied")
    await gate.waits.release(1)
    try await soon { tasks.screen.readingsApplied == 1 }
    #expect(tasks.screen.list.lists?.view == .open)
    #expect(await gate.most == 1)
    tasks.close()
  }

  @Test func a_state_arriving_during_a_reading_is_caught_up_after_it() async throws {
    let gate = ReadGate()
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h, read: gate.read)
    try await eventually { await gate.waits.requested.count == 1 }

    let renamed = try later(revision: 2, changing: ["pack": ["title": .string("Pack the bags")]])
    await h.server.add([.workspace(.full(renamed, owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    tasks.drawn()
    await gate.waits.release(0)
    try await eventually { await gate.waits.requested.count == 2 }
    await gate.waits.release(1)

    try await soon { tasks.screen.list.lists?.sections.first?.rows.first?.words == "Pack the bags" }
    #expect(tasks.screen.readingsApplied == 1)
    #expect(await gate.most == 1)
    tasks.close()
  }

  /// A reading made under one account comes back while the state has gone to another and back: it is asked again,
  /// and the list is shown. This cannot fail on the screen's owner-mismatch branch alone (the ask's key, which holds
  /// the published number, asks again by itself); that branch is a safety net, and this pins the outcome.
  @Test func a_reading_back_after_the_account_went_and_came_back_is_asked_again() async throws {
    let gate = ReadGate()
    let relay = StateRelay()
    let h = try await TasksScreen.harness(relay: relay)
    let tasks = try TasksScreen(h, read: gate.read)
    try await eventually { await gate.waits.requested.count == 1 }

    relay.hold()
    await h.server.add([.workspace(.full(try later(revision: 5), owner: "two"))])
    await h.model.refresh()
    await h.server.add([.workspace(.full(try later(revision: 6), owner: "one"))])
    await h.model.refresh()
    await h.engine.settled()
    try await soon { relay.kept.contains { $0.owner == "two" } && relay.kept.last?.owner == "one" }
    relay.release()
    try await soon { h.model.state.owner == "one" && h.model.state.workspace?.revision == 6 }

    try await eventually {
      await gate.releaseAll()
      return tasks.screen.readingsApplied >= 1 && !tasks.screen.list.collectionView.isHidden
    }
    #expect(shows(tasks, .today, "pack"))
    #expect(await gate.most == 1)
    tasks.close()
  }

  @Test func a_tick_draws_every_row_of_its_to_do_in_the_taps_turn_and_holds_them_one_second() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    tasks.screen.select(.upcoming)
    try await soon { shows(tasks, .upcoming, "passport") }
    let passport = tasks.items(.upcoming).filter { $0.taskId == "passport" }
    #expect(passport.map(\.date) == [LocalDate("2026-11-29"), LocalDate("2026-12-01")])
    let appliedBefore = tasks.screen.readingsApplied

    tasks.screen.tick("passport")

    #expect(passport.allSatisfy { tasks.screen.list.look(of: $0)?.drawnDone == true }, "in the tap's turn")
    #expect(Set(tasks.screen.list.reconfigured) == Set(passport))
    #expect(tasks.screen.held == ["passport": .done])
    try await soon { h.model.state.pending == 1 }
    try await soon { tasks.screen.readingsApplied > appliedBefore }
    #expect(tasks.items(.upcoming).filter { $0.taskId == "passport" } == passport, "both still listed")
    #expect(passport.allSatisfy { tasks.screen.list.look(of: $0)?.drawnDone == true })

    try await eventually { await tasks.holds.requested == [.seconds(1)] }
    await tasks.holds.release(0)
    try await soon { !shows(tasks, .upcoming, "passport") }
    #expect(tasks.screen.held.isEmpty)
    tasks.close()
  }

  @Test func a_second_tap_in_the_second_reopens_and_ends_the_hold() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h)
    tasks.screen.select(.upcoming)
    try await soon { shows(tasks, .upcoming, "passport") }
    let passport = tasks.items(.upcoming).filter { $0.taskId == "passport" }
    tasks.screen.tick("passport")
    #expect(tasks.screen.held["passport"] == .done)

    clock.date = clock.date.addingTimeInterval(0.6)
    tasks.screen.tick("passport")

    #expect(tasks.screen.held["passport"] == nil)
    #expect(passport.allSatisfy { tasks.screen.list.look(of: $0)?.drawnDone == false })
    #expect(h.status("passport") == .open)
    let appliedBefore = tasks.screen.readingsApplied
    try await soon { tasks.screen.readingsApplied > appliedBefore }
    await tasks.holds.release(0)
    try await turns()
    #expect(tasks.items(.upcoming).filter { $0.taskId == "passport" } == passport, "still listed")
    tasks.close()
  }

  /// A tap, a tap that reopens, and a third tap: the first hold's sleep answered late does not end the third hold.
  /// The first hold's sleep ignores its cancellation and returns late, after the third tap's hold began: only the
  /// hold's token keeps it from ending the later hold.
  @Test func a_late_sleep_of_an_ended_hold_does_not_end_a_later_one() async throws {
    let sleeps = DeafSleeps()
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h, holdSleep: { try await sleeps.wait($0) })
    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "passport") }
    tasks.screen.tick("passport")
    // Sleeps are numbered as they reach `sleeps`, and each hold's task gets there in no set order: the first hold's
    // sleep is number 0 only once it has arrived before the third's starts.
    try await eventually { await sleeps.requested == 1 }
    clock.date = clock.date.addingTimeInterval(0.6)
    tasks.screen.tick("passport")
    clock.date = clock.date.addingTimeInterval(0.6)
    tasks.screen.tick("passport")
    #expect(tasks.screen.held["passport"] == .done)
    try await eventually { await sleeps.requested == 2 }

    await sleeps.release(0)
    try await eventually { await sleeps.returned == 1 }
    try await turns()
    #expect(tasks.screen.held["passport"] == .done, "the third hold goes on")
    #expect(shows(tasks, .open, "passport"))

    await sleeps.release(1)
    try await soon { !shows(tasks, .open, "passport") }
    tasks.close()
  }

  @Test func the_hold_survives_a_segment_change_and_the_screen_leaving() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    tasks.screen.select(.upcoming)
    try await soon { shows(tasks, .upcoming, "passport") }
    tasks.screen.tick("passport")

    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "passport") }
    tasks.away()
    try await soon { !tasks.screen.inWindow }
    tasks.back()
    try await soon { tasks.screen.inWindow }

    #expect(tasks.screen.held["passport"] == .done)
    #expect(shows(tasks, .open, "passport"))
    #expect(try tasks.look("passport").drawnDone)
    try await eventually { await tasks.holds.requested.count == 1 }
    await tasks.holds.release(0)
    try await soon { !shows(tasks, .open, "passport") }
    tasks.close()
  }

  @Test func a_held_row_offers_no_action() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "passport") }
    let passport = try tasks.item("passport")
    #expect(tasks.screen.list.swipe(of: passport) != nil, "offered before the tick")

    tasks.screen.tick("passport")

    #expect(tasks.screen.list.swipe(of: passport) == nil)
    #expect(tasks.screen.list.contextMenu(of: passport) == nil)
    #expect(try tasks.look("passport").actionsEnabled == false)
    #expect(try tasks.swipeTitles("passport") == [])
    tasks.close()
  }

  @Test func a_blocked_by_line_that_goes_keeps_its_height_until_a_scroll() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "paint") }
    #expect(try tasks.look("paint").blockedControl == .words("Blocked by Buy paint"))
    let appliedBefore = tasks.screen.readingsApplied

    tasks.screen.tick("buy")

    try await soon { tasks.screen.readingsApplied > appliedBefore }
    let paint = try tasks.item("paint")
    #expect(tasks.screen.list.lists?.row(paint)?.blockedBy == nil)
    #expect(tasks.screen.list.state.keptBlocked == [paint: "Blocked by Buy paint"])
    #expect(try tasks.look("paint").blockedControl == .kept("Blocked by Buy paint"))
    #expect(tasks.screen.held["buy"] == .done, "its hold not answered")

    tasks.screen.list.onDragBegan?()
    #expect(tasks.screen.list.state.keptBlocked.isEmpty)
    #expect(try tasks.look("paint").blockedControl == .noLine)
    tasks.close()
  }

  /// D23 at the largest size, where the line wraps: the kept line holds the height of the line that went (two lines
  /// here), so `paint`'s row, and the rows under it, stay put until he drags.
  @Test func a_wrapped_blocked_by_line_that_goes_keeps_its_height() async throws {
    let world = try TasksFixtures.workspace(changing: ["buy": ["title": .string("Buy the paint and the brushes")]])
    let tasks = try TasksScreen(
      try await TasksScreen.harness(world: world), size: .accessibilityExtraExtraExtraLarge)
    tasks.screen.select(.open)
    try await soon { shows(tasks, .open, "paint") }
    let paint = try tasks.item("paint")
    #expect(try tasks.look("paint").blockedControl == .words("Blocked by Buy the paint and the brushes"))
    let list = tasks.screen.list.collectionView
    func paintFrame() throws -> CGRect {
      tasks.drawn()
      let path = try #require(tasks.screen.list.dataSource.indexPath(for: .row(paint)))
      // On screen, so the row is measured, not estimated.
      list.scrollToItem(at: path, at: .top, animated: false)
      tasks.window.layoutIfNeeded()
      return try #require(list.layoutAttributesForItem(at: path)).frame
    }
    let before = try paintFrame()
    let footnote = UIFont.preferredFont(forTextStyle: .footnote, compatibleWith: list.traitCollection).lineHeight
    let appliedBefore = tasks.screen.readingsApplied

    tasks.screen.tick("buy")
    try await soon { tasks.screen.readingsApplied > appliedBefore }
    #expect(tasks.screen.list.state.keptBlocked == [paint: "Blocked by Buy the paint and the brushes"])
    let kept = try paintFrame()
    print("TasksScreenTests: paint's row with its line \(before), kept \(kept), a footnote line \(footnote)")
    #expect(abs(kept.height - before.height) <= 0.5, "the kept line holds the wrapped line's height")
    #expect(abs(kept.minY - before.minY) <= 0.5)

    tasks.screen.list.onDragBegan?()
    let gone = try paintFrame()
    #expect(gone.height < before.height - footnote, "the line and its height gone at the drag")
    tasks.close()
  }

  @Test func an_account_change_goes_back_to_today_and_drops_the_holds() async throws {
    let gate = ReadGate()
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h, read: gate.read)
    tasks.screen.select(.open)
    try await eventually {
      await gate.releaseAll()
      return shows(tasks, .open, "passport")
    }
    let collectionView = tasks.screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 200), animated: false)
    // The server answers calls in the order they come, whatever they are: the tick's command, sent by a pass of its
    // own, is answered (and the pass over) before the account change is scripted, or it could take the load's answer.
    await h.server.add([applied(try changes(from: 1, to: 2))])
    tasks.screen.tick("passport")
    tasks.screen.screenNotice.show(Notice(text: "On today", kind: .done, undoing: nil), offering: nil)
    #expect(tasks.notice != nil)
    try await eventually { await h.server.sent.count == 1 }
    await h.engine.settled()
    await gate.releaseAll()

    await h.server.add([.workspace(.full(try later(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    tasks.drawn()

    #expect(tasks.screen.selectedView == .today)
    #expect(tasks.screen.held.isEmpty)
    #expect(tasks.notice == nil)
    // From the turn the new owner is seen until its lists are applied: the list hidden, holding nothing of the first's.
    #expect(collectionView.isHidden)
    #expect(rowsHeld(tasks).isEmpty)
    try await turns()
    #expect(collectionView.isHidden)
    #expect(rowsHeld(tasks).isEmpty)

    try await eventually {
      await gate.releaseAll()
      return !tasks.items(.today).isEmpty
    }
    #expect(!collectionView.isHidden)
    // At the top: the title, collapsed by the scroll, expands once the list is shown again and laid out.
    try await soon {
      tasks.drawn()
      return abs(collectionView.contentOffset.y + collectionView.adjustedContentInset.top) < 0.5
    }
    tasks.close()
  }

  /// The top read with the large title expanded in portrait is not the top in landscape, where the bar shows no large
  /// title: a segment goes to the real top, and a tap of the tab at that top shows `Today`. (This simulator does not
  /// rotate: the window turned and its height compact stand for it.)
  @Test func a_top_learned_in_portrait_is_not_the_top_in_landscape() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { !tasks.items(.today).isEmpty }
    let collectionView = tasks.screen.list.collectionView
    let portraitTop = collectionView.adjustedContentInset.top

    tasks.window.frame = CGRect(x: 0, y: 0, width: 874, height: 402)
    tasks.navigation.traitOverrides.verticalSizeClass = .compact
    try await soon {
      tasks.drawn()
      return collectionView.adjustedContentInset.top < portraitTop - 20
    }
    tasks.screen.select(.open)
    tasks.drawn()

    #expect(abs(collectionView.contentOffset.y + collectionView.adjustedContentInset.top) < 0.5, "the real top")
    tasks.screen.reselected()
    #expect(tasks.screen.selectedView == .today, "at the top, Today")
    tasks.close()
  }

  /// Nothing of a refresh's inset is remembered: once the refresh has ended, the top a segment goes to is the list's at
  /// rest, not the inset the refresh added while it spun. (In a hosted window
  /// `beginRefreshing()` adds no inset that a test sees, so the refresh's inset is laid in by hand while it spins, with
  /// the list at that raised top.)
  @Test func nothing_of_a_refreshs_inset_is_remembered() async throws {
    let tasks = try TasksScreen(try await TasksScreen.harness())
    try await soon { !tasks.items(.today).isEmpty }
    let collectionView = tasks.screen.list.collectionView
    let restingTop = collectionView.adjustedContentInset.top
    let control = try #require(collectionView.refreshControl)

    control.beginRefreshing()
    collectionView.contentInset.top += 60
    collectionView.contentOffset.y = -collectionView.adjustedContentInset.top
    // The screen is laid out while it spins (a bar's movement does that).
    tasks.screen.view.setNeedsLayout()
    tasks.drawn()
    #expect(collectionView.adjustedContentInset.top > restingTop + 50)
    control.endRefreshing()
    collectionView.contentInset.top -= 60
    tasks.drawn()
    tasks.screen.select(.open)
    tasks.drawn()

    #expect(abs(collectionView.contentOffset.y + restingTop) < 0.5, "the top at rest, not the refresh's")
    tasks.close()
  }

  @Test func midnight_works_the_lists_out_again() async throws {
    let clock = TasksScreen.thursdayNoon()
    let h = try await TasksScreen.harness(clock: clock)
    let tasks = try TasksScreen(h)
    try await soon { shows(tasks, .today, "pack") }

    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    h.model.checkToday()

    try await soon { tasks.screen.list.lists?.today == LocalDate("2026-11-27") }
    #expect(tasks.items(.today).map(\.taskId) == ["flights", "seats"])
    tasks.close()
  }

  @Test func off_screen_it_works_nothing_out_and_catches_up_on_return() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    try await soon { tasks.screen.readingsApplied == 1 }
    let started = tasks.screen.readingsStarted
    tasks.away()
    try await soon { !tasks.screen.inWindow }

    await h.server.add([.workspace(.full(try later(revision: 2), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    let updatesAway = tasks.screen.updatesOffWindow
    tasks.screen.setNeedsUpdateProperties()
    tasks.screen.updatePropertiesIfNeeded()
    try await turns()
    #expect(tasks.screen.readingsStarted == started, "nothing while off screen")
    #expect(tasks.screen.updatesOffWindow > updatesAway, "an update while away returns at once")

    tasks.back()
    try await soon { tasks.screen.readingsStarted == started + 1 }
    try await turns()
    #expect(tasks.screen.readingsStarted == started + 1, "once")
    tasks.close()
  }

  @Test func pull_to_refresh_asks_the_server() async throws {
    let h = try await TasksScreen.harness()
    let tasks = try TasksScreen(h)
    let control = try #require(tasks.screen.list.collectionView.refreshControl)
    let loads = await h.server.loadsAnswered
    await h.server.add([.workspace(.unchanged(revision: 1, owner: "one"))])

    control.sendActions(for: .valueChanged)

    try await eventually { await h.server.loadsAnswered == loads + 1 }
    tasks.close()
  }

  /// The controller's ruling on Task 3's note: the list follows every state, so a to-do typed on a page shows on Tasks
  /// as soon as its draft is stored, before its save is answered; and one typed while another tab was shown shows when
  /// Tasks is shown again.
  @Test func a_to_do_typed_shows_at_once_whether_shown_or_back_from_another_tab() async throws {
    let h = try await TasksScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabs = try #require(root.children.first as? AppTabBarController)
    let screen = tabs.tasksScreen
    tabs.selectedTab = tabs.tabs[1]
    window.layoutIfNeeded()
    try await soon { screen.inWindow && screen.readingsApplied >= 1 }
    screen.select(.open)
    func open() -> [String] {
      window.layoutIfNeeded()
      guard screen.list.lists?.view == .open else { return [] }
      return screen.list.lists?.sections.flatMap(\.rows).map(\.taskId) ?? []
    }
    try await soon { open().contains("bike") }

    // Shown: the state holding the draft reaches the list.
    let milk = try typed("milk", "Buy milk", on: "errands", in: h.model.workspace)
    h.model.wrote(
      pageId: "errands", document: milk.document, singleDeleteIds: [], startedFrom: milk.base, owner: "one")
    try await soon { open().contains("milk") }

    // Another tab shown: the state published then reaches the list when Tasks is shown again.
    tabs.selectedTab = tabs.tabs[2]
    window.layoutIfNeeded()
    try await soon { !screen.inWindow }
    let eggs = try typed("eggs", "Buy eggs", on: "errands", in: h.model.workspace)
    h.model.wrote(
      pageId: "errands", document: eggs.document, singleDeleteIds: [], startedFrom: milk.document, owner: "one")
    try await soon { h.model.workspace?.task("eggs") != nil }
    tabs.selectedTab = tabs.tabs[1]
    window.layoutIfNeeded()
    try await soon { open().contains("eggs") }
    #expect(await h.server.sent == [], "nothing saved: the draft is drawn as it is")
    window.isHidden = true
  }
}
