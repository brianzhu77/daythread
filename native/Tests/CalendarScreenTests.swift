import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

@testable import DaythreadUI

private func date(_ value: String) -> LocalDate { LocalDate(value)! }

/// The ten dates from `first`, in order.
private func tenDays(from first: String) -> [LocalDate] {
  (0..<10).map { date(first).adding(days: $0)! }
}

/// The Calendar world at `revision`, so a copy of it is a state of its own.
@MainActor
private func calendarWorld(revision: Int) throws -> Workspace {
  var object = try #require(try CalendarFixtures.workspace().json().objectValue)
  object["revision"] = .number(String(revision))
  return try #require(Workspace(.object(object)))
}

/// A tap on `item` as the list reports it: its selection, through the list's delegate.
@MainActor
func select(_ item: CalendarList.Item, in list: CalendarList) throws {
  let itemPath = try #require(list.dataSource.indexPath(for: item), "no index path for \(item)")
  list.collectionView(list.collectionView, didSelectItemAt: itemPath)
}

/// The handler of the action titled `title` in the alert `screen` shows, to run later, as the system runs it on a tap.
/// UIKit gives a test no other way to run it than reading it by key. Only a cancel action may have no handler (it runs
/// nothing); any other without one fails the test, so a test that runs it never passes by running nothing.
@MainActor
func alertAction(_ title: String, on screen: UIViewController) throws -> () -> Void {
  typealias Handler = @convention(block) (UIAlertAction) -> Void
  let alert = try #require(screen.presentedViewController as? UIAlertController, "no alert")
  let action = try #require(alert.actions.first { $0.title == title }, "no \(title)")
  guard let handler = action.value(forKey: "handler") as AnyObject? else {
    try #require(action.style == .cancel, "\(title) has no handler")
    return {}
  }
  return { unsafeBitCast(handler, to: Handler.self)(action) }
}

/// Chooses `title` in the alert `screen` shows: the alert goes, and once it has gone its action's handler runs, as the
/// system does on a tap (the handler is called from the dismissal's completion).
@MainActor
func chooseInAlert(_ title: String, on screen: UIViewController) async throws {
  let chosen = try alertAction(title, on: screen)
  screen.presentedViewController?.dismiss(animated: false)
  try await soon { screen.presentedViewController == nil }
  chosen()
}

/// Readings that each wait for the test: number `n` (counted from zero, in the order asked) runs once `release(n)` has
/// been called, before or after it was asked. It records the first day each was asked for.
actor HeldReadings {
  private(set) var asked: [LocalDate] = []
  private var released: Set<Int> = []
  private var pending: [Int: CheckedContinuation<Void, Never>] = [:]

  private func wait(for first: LocalDate) async {
    let number = asked.count
    asked.append(first)
    guard !released.contains(number) else { return }
    await withCheckedContinuation { pending[number] = $0 }
  }

  func release(_ number: Int) {
    released.insert(number)
    pending.removeValue(forKey: number)?.resume()
  }

  /// Lets every reading asked so far run.
  func releaseAll() {
    for number in 0..<asked.count { release(number) }
  }

  nonisolated var read: CalendarViewController.Reader.Read {
    { [self] from, previous in
      await wait(for: from.asked)
      return await CalendarViewController.readOffMain(from, previous)
    }
  }
}

/// The Calendar screen (§16.3, §16.5, §16.9): its loading state and the title alone before the first reading, the ten
/// days worked out off the main actor only when what they read changed and only while shown, the newest reading alone
/// applied, `Earlier`, `Later` and `Today`, what the tab keeps, midnight, the account change, opening a day and the pull.
@MainActor
@Suite struct CalendarScreenTests {
  @Test func with_no_copy_it_says_loading_calendar_alone() async throws {
    let h = try await CalendarScreen.harness(starts: false)
    let calendar = try CalendarScreen(h)

    let loading = try #require(calendar.screen.contentUnavailableConfiguration as? UIContentUnavailableConfiguration)
    #expect(loading.text == "Loading calendar\u{2026}")
    #expect(calendar.screen.navigationItem.title == "")
    #expect(calendar.screen.list.collectionView.isHidden)

    h.model.start()
    try await soon { calendar.screen.navigationItem.title == "Calendar" && !calendar.dates().isEmpty }
    #expect(calendar.screen.contentUnavailableConfiguration == nil)
    #expect(!calendar.screen.list.collectionView.isHidden)
    #expect(calendar.dates() == tenDays(from: "2026-11-26"))
    #expect(calendar.dates().last == date("2026-12-05"))
    calendar.close()
  }

  @Test func before_the_first_reading_the_title_shows_alone() async throws {
    let held = HeldReadings()
    let calendar = try CalendarScreen(try await CalendarScreen.harness(), read: held.read)
    try await eventually { await held.asked.count == 1 }
    calendar.drawn()

    #expect(calendar.screen.navigationItem.title == "Calendar")
    #expect(calendar.screen.list.collectionView.isHidden)
    #expect(calendar.screen.contentUnavailableConfiguration == nil)
    #expect(calendar.dates().isEmpty)

    await held.release(0)
    try await soon { !calendar.screen.list.collectionView.isHidden }
    #expect(calendar.dates() == tenDays(from: "2026-11-26"))
    calendar.close()
  }

  @Test func it_opens_on_today_with_a_large_title() async throws {
    let calendar = try CalendarScreen(try await CalendarScreen.harness())
    try await soon { !calendar.dates().isEmpty }

    #expect(calendar.screen.navigationItem.largeTitleDisplayMode == .always)
    #expect(calendar.navigation.navigationBar.prefersLargeTitles)
    #expect(calendar.screen.from == nil)
    #expect(calendar.screen.list.controls.showsToday == false)
    #expect(calendar.screen.list.controls.canGoEarlier)
    #expect(calendar.screen.list.controls.canGoLater)
    calendar.close()
  }

  @Test func earlier_later_and_today_move_by_ten_days_from_the_top() async throws {
    let calendar = try CalendarScreen(try await CalendarScreen.harness())
    try await soon { !calendar.dates().isEmpty }
    let collectionView = calendar.screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 300), animated: false)

    calendar.screen.later()

    #expect(calendar.screen.from == date("2026-12-06"))
    try await soon {
      calendar.drawn()
      return collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top + 0.5
    }
    try await soon { calendar.dates() == tenDays(from: "2026-12-06") }
    #expect(calendar.dates().last == date("2026-12-15"))
    #expect(calendar.screen.list.controls.showsToday)

    calendar.screen.earlier()
    calendar.screen.earlier()
    #expect(calendar.screen.from == date("2026-11-16"))
    try await soon { calendar.dates() == tenDays(from: "2026-11-16") }
    #expect(calendar.dates().last == date("2026-11-25"))
    #expect(calendar.screen.list.controls.showsToday)

    calendar.screen.backToToday()
    #expect(calendar.screen.from == nil)
    try await soon { calendar.dates().first == date("2026-11-26") }
    #expect(!calendar.screen.list.controls.showsToday)
    calendar.close()
  }

  /// The controls are of the days shown, not of the first day asked: they change in the apply that brings the days.
  @Test func the_controls_change_with_the_days_applied_not_at_the_tap() async throws {
    let held = HeldReadings()
    let calendar = try CalendarScreen(try await CalendarScreen.harness(), read: held.read)
    try await eventually {
      await held.releaseAll()
      return calendar.dates() == tenDays(from: "2026-11-26")
    }
    #expect(!calendar.screen.list.controls.showsToday)
    let collectionView = calendar.screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 300), animated: false)

    // `Later`: its reading held, today's ten still shown, so no `Today` yet; the list at its top at the tap.
    calendar.screen.later()
    calendar.drawn()
    #expect(collectionView.contentOffset.y <= -collectionView.adjustedContentInset.top + 0.5, "the top at the tap")
    try await eventually { await held.asked.count == 2 }
    #expect(calendar.dates() == tenDays(from: "2026-11-26"))
    #expect(!calendar.screen.list.controls.showsToday, "today's ten are still shown")

    await held.release(1)
    try await soon { calendar.screen.list.days?.from == date("2026-12-06") }
    #expect(calendar.screen.list.controls.showsToday, "in the apply that brought the days")

    // `Today`: the other ten still shown until its reading is applied, so `Today` stays meanwhile.
    calendar.screen.backToToday()
    calendar.drawn()
    try await eventually { await held.asked.count == 3 }
    #expect(calendar.screen.list.days?.from == date("2026-12-06"))
    #expect(calendar.screen.list.controls.showsToday, "the ten from Dec 6 are still shown")

    await held.release(2)
    try await soon { calendar.screen.list.days?.from == date("2026-11-26") }
    #expect(!calendar.screen.list.controls.showsToday)
    calendar.close()
  }

  @Test func a_state_with_the_same_workspace_applies_nothing() async throws {
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h)
    try await soon { calendar.screen.reader.readingsApplied == 1 }

    // A state that changes only the offline flag: the server, asked, does not answer. Its published number may start
    // a reading, which finds the workspace unchanged off the main actor and applies nothing.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    calendar.drawn()
    try await turns()
    #expect(calendar.screen.reader.readingsApplied == 1)
    calendar.close()
  }

  @Test func an_older_reading_is_never_applied_over_a_newer() async throws {
    let held = HeldReadings()
    let calendar = try CalendarScreen(try await CalendarScreen.harness(), read: held.read)
    try await eventually { await held.asked.count == 1 }

    calendar.screen.later()
    calendar.drawn()
    // Released in reverse: the newer first (it is not asked until the one out returns), then the older.
    await held.release(1)
    await held.release(0)

    try await soon { calendar.screen.reader.readingsApplied == 1 }
    #expect(await held.asked == [date("2026-11-26"), date("2026-12-06")])
    #expect(calendar.screen.list.days?.from == date("2026-12-06"))
    #expect(calendar.dates() == tenDays(from: "2026-12-06"))
    try await turns()
    #expect(calendar.screen.reader.readingsApplied == 1, "the older, overtaken, is never applied")
    calendar.close()
  }

  @Test func off_screen_it_works_nothing_out_and_catches_up_on_return() async throws {
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h)
    try await soon { calendar.screen.reader.readingsApplied == 1 }
    let started = calendar.screen.reader.readingsStarted
    calendar.away()
    try await soon { !calendar.screen.reader.inWindow }

    await h.server.add([.workspace(.full(try calendarWorld(revision: 2), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.state.workspace?.revision == 2 }
    calendar.screen.setNeedsUpdateProperties()
    calendar.screen.updatePropertiesIfNeeded()
    try await turns()
    #expect(calendar.screen.reader.readingsStarted == started, "nothing while off screen")

    calendar.back()
    try await soon { calendar.screen.reader.readingsStarted == started + 1 }
    try await turns()
    #expect(calendar.screen.reader.readingsStarted == started + 1, "once")
    calendar.close()
  }

  @Test func the_tab_left_and_back_keeps_the_first_day_and_the_scroll() async throws {
    let h = try await CalendarScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabs = try #require(root.children.first as? AppTabBarController)
    let screen = tabs.calendarScreen
    tabs.selectedTab = tabs.tabs[2]
    window.layoutIfNeeded()
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1 && !screen.list.collectionView.isHidden
    }
    screen.later()
    try await soon {
      window.layoutIfNeeded()
      return screen.list.days?.from == date("2026-12-06")
    }
    let collectionView = screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 200), animated: false)
    window.layoutIfNeeded()
    let left = collectionView.contentOffset.y

    tabs.selectedTab = tabs.tabs[0]
    window.layoutIfNeeded()
    try await soon { !screen.reader.inWindow }
    tabs.selectedTab = tabs.tabs[2]
    window.layoutIfNeeded()
    try await soon { screen.reader.inWindow }
    screen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()

    #expect(screen.from == date("2026-12-06"))
    #expect(abs(collectionView.contentOffset.y - left) <= 0.5, "left at \(left), back at \(collectionView.contentOffset.y)")
    window.isHidden = true
  }

  @Test func midnight_moves_the_days_that_follow_today_and_not_a_first_day_set() async throws {
    let clock = TasksScreen.thursdayNoon()
    let calendar = try CalendarScreen(try await CalendarScreen.harness(clock: clock))
    try await soon { calendar.dates().first == date("2026-11-26") }

    clock.date = Date(timeIntervalSince1970: 1_795_737_601)  // 2026-11-27T00:00:01Z
    calendar.harness.model.checkToday()

    try await soon { calendar.dates().first == date("2026-11-27") }
    #expect(calendar.screen.list.day(of: date("2026-11-27"))?.relative == .today)
    calendar.close()

    // A first day set: it stays, and its days are read again for the new today.
    let laterClock = TasksScreen.thursdayNoon()
    let moved = try CalendarScreen(try await CalendarScreen.harness(clock: laterClock))
    try await soon { moved.screen.reader.readingsApplied == 1 }
    moved.screen.later()
    try await soon { moved.dates().first == date("2026-12-06") }
    let appliedBefore = moved.screen.reader.readingsApplied

    laterClock.date = Date(timeIntervalSince1970: 1_795_737_601)
    moved.harness.model.checkToday()

    try await soon { moved.screen.reader.readingsApplied == appliedBefore + 1 }
    #expect(moved.dates().first == date("2026-12-06"))
    #expect(moved.screen.list.days?.today == date("2026-11-27"))
    moved.close()
  }

  @Test func an_account_change_holds_no_day_of_the_last_account() async throws {
    let held = HeldReadings()
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h, read: held.read)
    try await eventually {
      await held.releaseAll()
      return !calendar.dates().isEmpty
    }
    calendar.screen.later()
    try await eventually {
      await held.releaseAll()
      return calendar.dates().first == date("2026-12-06")
    }
    let collectionView = calendar.screen.list.collectionView
    collectionView.setContentOffset(CGPoint(x: 0, y: 200), animated: false)

    // The first load was sent and answered when the harness started; nothing else is out. Every reading from here is
    // held until the test releases it.
    await h.server.add([.workspace(.full(try calendarWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    calendar.drawn()

    // From the turn the new owner is seen until its days are applied: the list hidden, holding nothing of the first's.
    #expect(collectionView.isHidden)
    #expect(calendar.screen.list.dataSource.snapshot().itemIdentifiers == [.controls])
    #expect(calendar.screen.from == nil)
    #expect(calendar.screen.reader.appliedOwner == nil)
    #expect(calendar.dates().isEmpty)
    try await turns()
    #expect(collectionView.isHidden)
    #expect(calendar.screen.list.dataSource.snapshot().itemIdentifiers == [.controls])

    try await eventually {
      await held.releaseAll()
      return calendar.screen.reader.appliedOwner == "two" && !collectionView.isHidden
    }
    #expect(calendar.dates() == tenDays(from: "2026-11-26"))
    calendar.close()
  }

  /// A reading of the last account out across the change, back after it: nothing of it is applied, and the list stays
  /// hidden until the new account's days are. When the old reading returns the new account's ask is already waiting,
  /// so the reader starts the new reading and never reaches its owner check: this proves that a reading overtaken by
  /// the new account's ask is not applied, not the owner check itself, which
  /// `OffMainReaderTests.a_reading_back_under_another_owner_asks_again` pins.
  @Test func a_reading_of_the_last_account_back_after_the_change_is_not_applied() async throws {
    let held = HeldReadings()
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h, read: held.read)
    try await eventually {
      await held.releaseAll()
      return calendar.dates() == tenDays(from: "2026-11-26")
    }
    calendar.screen.later()
    calendar.drawn()
    try await eventually { await held.asked == [date("2026-11-26"), date("2026-12-06")] }

    await h.server.add([.workspace(.full(try calendarWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    calendar.drawn()
    #expect(calendar.screen.list.collectionView.isHidden)

    // The one account's reading of Dec 6 comes back: the new account's ask, waiting for it, starts instead.
    await held.release(1)
    try await eventually { await held.asked.count == 3 }
    #expect(await held.asked.last == date("2026-11-26"))
    try await turns()
    #expect(calendar.screen.reader.readingsApplied == 1, "only the first reading, of one, before the change")
    #expect(calendar.screen.reader.appliedOwner == nil)
    #expect(calendar.screen.list.collectionView.isHidden)
    #expect(calendar.screen.list.dataSource.snapshot().itemIdentifiers == [.controls])

    await held.release(2)
    try await soon { calendar.screen.reader.appliedOwner == "two" && !calendar.screen.list.collectionView.isHidden }
    #expect(calendar.dates() == tenDays(from: "2026-11-26"))
    calendar.close()
  }

  @Test func a_header_and_a_card_open_their_day() async throws {
    let calendar = try CalendarScreen(try await CalendarScreen.harness())
    try await soon { !calendar.dates().isEmpty }
    var opened: [LocalDate] = []
    calendar.screen.onOpenDay = { opened.append($0) }
    let list = calendar.screen.list

    try select(.header(date("2026-11-27")), in: list)
    #expect(opened == [date("2026-11-27")])
    try select(.card(date("2026-11-26")), in: list)
    #expect(opened == [date("2026-11-27"), date("2026-11-26")])
    // A later day without a page asks first (the prompt's tests below); nothing opens.
    #expect(list.day(of: date("2026-11-28"))?.unopened == true)
    try select(.header(date("2026-11-28")), in: list)
    #expect(opened == [date("2026-11-27"), date("2026-11-26")])
    calendar.close()
  }

  // MARK: The prompt of a later day without a page

  @Test func an_unopened_header_presents_the_prompt() async throws {
    let calendar = try CalendarScreen(try await CalendarScreen.harness())
    try await soon { !calendar.dates().isEmpty }
    let saturday = date("2026-11-28")

    try select(.header(saturday), in: calendar.screen.list)

    try await soon { calendar.screen.presentedViewController is UIAlertController }
    let alert = try #require(calendar.screen.presentedViewController as? UIAlertController)
    #expect(alert.preferredStyle == .alert)
    #expect(alert.title == "\(DayTitle.text(for: saturday)) hasn't happened yet")
    #expect(alert.message == nil)
    #expect(alert.actions.map(\.title) == ["Cancel", "Create page"])
    #expect(alert.actions.map(\.style) == [.cancel, .default])
    #expect(alert.preferredAction?.title == "Create page")
    calendar.close()
  }

  @Test func cancel_sends_nothing() async throws {
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h)
    try await soon { !calendar.dates().isEmpty }
    var created: [LocalDate] = []
    calendar.screen.onCreatePage = { created.append($0) }
    let sentBefore = await h.server.sent
    try select(.header(date("2026-11-28")), in: calendar.screen.list)
    try await soon { calendar.screen.presentedViewController is UIAlertController }

    try await chooseInAlert("Cancel", on: calendar.screen)

    try await soon { calendar.screen.presentedViewController == nil }
    try await turns()
    #expect(await h.server.sent == sentBefore)
    #expect(created.isEmpty)
    calendar.close()
  }

  @Test func another_account_by_the_tap_sends_nothing_and_says_nothing() async throws {
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h)
    try await soon { !calendar.dates().isEmpty }
    var created: [LocalDate] = []
    calendar.screen.onCreatePage = { created.append($0) }
    try select(.header(date("2026-11-28")), in: calendar.screen.list)
    try await soon { calendar.screen.presentedViewController is UIAlertController }
    let createPage = try alertAction("Create page", on: calendar.screen)

    // Every earlier call sent and answered before the load is scripted.
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)
    await h.server.add([.workspace(.full(try calendarWorld(revision: 7), owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    try await soon {
      calendar.drawn()
      return calendar.screen.presentedViewController == nil
    }

    // A tap that reached `Create page` as the account changed: its handler runs after the alert has gone.
    createPage()
    try await turns()
    #expect(created.isEmpty)
    #expect(await h.server.sent.isEmpty)
    #expect(calendar.screen.presentedViewController == nil, "nothing said")
    calendar.close()
  }

  @Test func pull_to_refresh_asks_the_server() async throws {
    let h = try await CalendarScreen.harness()
    let calendar = try CalendarScreen(h)
    let control = try #require(calendar.screen.list.collectionView.refreshControl)
    let loads = await h.server.loadsAnswered
    await h.server.add([.workspace(.unchanged(revision: 1, owner: "one"))])

    control.sendActions(for: .valueChanged)

    try await eventually { await h.server.loadsAnswered == loads + 1 }
    calendar.close()
  }
}
