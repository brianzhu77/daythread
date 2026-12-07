import DaythreadCore
import DaythreadSync
import Foundation
import Observation
import Synchronization
import Testing
import UIKit

@testable import DaythreadEditor
@testable import DaythreadUI

private let today = LocalDate("2026-11-25")!
private let yesterday = LocalDate("2026-11-24")!

private func copy() throws -> Workspace {
  let page = #"{"id":"day:2026-11-25","type":"daily","date":"2026-11-25","title":"","document":"[]"}"#
  return try #require(Workspace(try JSON.parse(#"{"revision":1,"timezone":"UTC","pages":[\#(page)],"tasks":[]}"#)))
}

/// The signed-in app is the system tab bar: the day screen in the Today tab, the Calendar opening a day there, the
/// places not built yet saying so, and the Today tab going back to today.
@MainActor
@Suite struct AppTabBarTests {
  /// The root's tab bar controller once it shows the day.
  private func tabs(_ h: Harness) throws -> AppTabBarController {
    let root = RootViewController(model: h.model)
    root.loadViewIfNeeded()
    root.updatePropertiesIfNeeded()
    return try #require(root.children.first as? AppTabBarController)
  }

  @Test func the_root_is_a_tab_bar_with_four_places_and_search_and_no_more_tab() async throws {
    let h = try await Harness(copy: try copy())
    let tabs = try tabs(h)
    let all = tabs.tabs

    // A phone's bar shows five items, the search tab included; a sixth makes the system add its More tab.
    #expect(all.count == 5)
    #expect(all.prefix(4).map(\.title) == ["Today", "Tasks", "Calendar", "Pages"])
    #expect(all.prefix(4).map(\.image) == AppTabs.places(today: today).map { UIImage(systemName: $0.symbol) })
    #expect(!all.contains { $0.title == "Tags" })
    #expect(all.last is UISearchTab)
    #expect(tabs.selectedTab === all.first)
  }

  @Test func the_today_tab_holds_the_day_screen_with_no_toolbar() async throws {
    let h = try await Harness(copy: try copy())
    let tabs = try tabs(h)
    let navigation = try #require(tabs.tabs.first?.viewController as? UINavigationController)

    #expect(navigation.viewControllers.first === tabs.dayScreen)
    #expect(navigation.isToolbarHidden)
  }

  @Test func a_place_not_built_yet_says_so() async throws {
    let h = try await Harness(copy: try copy())
    let tabs = try tabs(h)

    // Pages: Today, Tasks and Calendar are built.
    for (tab, place) in zip(tabs.tabs.dropFirst(3), AppTabs.places(today: today).dropFirst(3)) {
      let screen = try #require(tab.viewController, "\(place.title) has a screen")
      screen.loadViewIfNeeded()
      let configuration = try #require(screen.contentUnavailableConfiguration as? UIContentUnavailableConfiguration)
      #expect(configuration.text == place.title)
      #expect(configuration.secondaryText == "Not in the app yet")
      #expect(configuration.image == UIImage(systemName: place.symbol))
      #expect(configuration.button.title == nil)
    }
    let search = try #require(tabs.tabs.last?.viewController)
    search.loadViewIfNeeded()
    let configuration = try #require(search.contentUnavailableConfiguration as? UIContentUnavailableConfiguration)
    #expect(configuration.secondaryText == "Not in the app yet")
  }

  @Test func the_tasks_tab_holds_the_tasks_screen() async throws {
    let h = try await Harness(copy: try copy())
    let tabBar = try tabs(h)
    let navigation = try #require(tabBar.tabs[1].viewController as? UINavigationController)

    #expect(navigation.viewControllers.first === tabBar.tasksScreen)
    #expect(navigation.navigationBar.prefersLargeTitles)
  }

  @Test func the_tasks_tab_tapped_again_goes_to_the_top_then_today() async throws {
    let h = try await TasksScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    let tasksTab = tabBar.tabs[1]
    tabBar.selectedTab = tasksTab
    window.layoutIfNeeded()
    let screen = tabBar.tasksScreen
    screen.select(.open)
    try await soon {
      window.layoutIfNeeded()
      return screen.list.lists?.view == .open
    }
    let list = screen.list.collectionView
    list.setContentOffset(CGPoint(x: 0, y: 300), animated: false)

    #expect(tabBar.delegate?.tabBarController?(tabBar, shouldSelectTab: tasksTab) == true)
    // At the top or past it: the screen goes to the top the bar will have once its large title is out again. Whether
    // the bar has grown back by now is UIKit's, and in a hosted window on CI it had not after ten seconds (the offset
    // rested past the inset, and the second tap below still went to `Today`); the real screen's bar is read by
    // `TasksUITests.test_the_tab_tapped_again_goes_to_the_top_then_today`. The wait is the very predicate the second
    // tap reads, so an animated scroll still crossing the inset does not end it.
    try await soon { screen.isAtLargeTitleTop(list) }
    #expect(screen.selectedView == .open, "first the top")

    #expect(tabBar.delegate?.tabBarController?(tabBar, shouldSelectTab: tasksTab) == true)
    try await soon { screen.selectedView == .today }
    window.isHidden = true
  }

  @Test func the_calendar_tab_holds_the_calendar_screen() async throws {
    let h = try await Harness(copy: try copy())
    let tabBar = try tabs(h)
    let navigation = try #require(tabBar.tabs[2].viewController as? UINavigationController)

    #expect(navigation.viewControllers.first === tabBar.calendarScreen)
    #expect(navigation.navigationBar.prefersLargeTitles)
  }

  @Test func the_calendar_tab_tapped_again_goes_to_the_top_then_today() async throws {
    let h = try await CalendarScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    let calendarTab = tabBar.tabs[2]
    tabBar.selectedTab = calendarTab
    window.layoutIfNeeded()
    let screen = tabBar.calendarScreen
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1
    }
    screen.later()
    try await soon {
      window.layoutIfNeeded()
      return screen.list.days?.from == LocalDate("2026-12-06")
    }
    let list = screen.list.collectionView
    list.setContentOffset(CGPoint(x: 0, y: 300), animated: false)

    #expect(tabBar.delegate?.tabBarController?(tabBar, shouldSelectTab: calendarTab) == true)
    // At the top or past it, read by the very predicate the second tap reads (the rule
    // `the_tasks_tab_tapped_again_goes_to_the_top_then_today` states).
    try await soon { screen.isAtLargeTitleTop(list) }
    #expect(screen.from == LocalDate("2026-12-06"), "first the top")

    #expect(tabBar.delegate?.tabBarController?(tabBar, shouldSelectTab: calendarTab) == true)
    try await soon { screen.from == nil }
    window.isHidden = true
  }

  /// The account changed while the Today tab is shown: the Calendar is reset by the tab bar's update, off its window,
  /// before it is selected again; and in the first turn it is in its window again it is hidden and holds nothing of the
  /// last account's, until the new account's days are applied. The test only waits, turn by turn, forcing nothing.
  @Test func an_account_changed_while_another_tab_shows_empties_the_calendar_before_it_is_selected_again()
    async throws
  {
    let h = try await CalendarScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    let calendarTab = tabBar.tabs[2]
    tabBar.selectedTab = calendarTab
    window.layoutIfNeeded()
    let screen = tabBar.calendarScreen
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1 && !screen.list.collectionView.isHidden
    }
    screen.later()
    try await soon {
      window.layoutIfNeeded()
      return screen.list.days?.from == LocalDate("2026-12-06")
    }
    tabBar.selectedTab = tabBar.tabs[0]
    window.layoutIfNeeded()
    try await soon {
      window.layoutIfNeeded()
      return !screen.reader.inWindow
    }

    var object = try #require(try CalendarFixtures.workspace().json().objectValue)
    object["revision"] = .number("7")
    let twosCopy = try #require(Workspace(.object(object)))
    await h.server.add([.workspace(.full(twosCopy, owner: "two"))])
    await h.model.refresh()
    try await soon { h.model.state.owner == "two" }
    // Off its window, before the tab is selected again: the first turn the reset is seen is the one asserted.
    var offWindowThen = false
    var hiddenBefore = false
    var itemsBefore: [CalendarList.Item] = []
    var fromBefore: LocalDate?
    var ownerBefore: String?
    try await soon {
      guard screen.accountResets == 1 else { return false }
      offWindowThen = !screen.reader.inWindow
      hiddenBefore = screen.list.collectionView.isHidden
      itemsBefore = screen.list.dataSource.snapshot().itemIdentifiers
      fromBefore = screen.from
      ownerBefore = screen.reader.appliedOwner
      return true
    }
    #expect(offWindowThen)
    #expect(hiddenBefore)
    #expect(itemsBefore == [.controls])
    #expect(fromBefore == nil)
    #expect(ownerBefore == nil)

    tabBar.selectedTab = calendarTab
    // Waited for turn by turn, nothing forced: the first turn it is in its window is the one asserted.
    var inItsWindow = false
    var hiddenThen = false
    var itemsThen: [CalendarList.Item] = []
    var fromThen: LocalDate?
    var ownerThen: String?
    try await soon {
      guard screen.reader.inWindow else { return false }
      inItsWindow = true
      hiddenThen = screen.list.collectionView.isHidden
      itemsThen = screen.list.dataSource.snapshot().itemIdentifiers
      fromThen = screen.from
      ownerThen = screen.reader.appliedOwner
      return true
    }
    #expect(inItsWindow)
    #expect(hiddenThen)
    #expect(itemsThen == [.controls])
    #expect(fromThen == nil)
    #expect(ownerThen == nil)

    try await soon { screen.reader.appliedOwner == "two" && !screen.list.collectionView.isHidden }
    #expect(screen.list.days?.from == LocalDate("2026-11-26"))
    #expect(screen.from == nil)
    window.isHidden = true
  }

  // MARK: The account reset, from the tab bar (§17.3)

  /// The account changed to `two`, whose copy is `world` at revision 7: its load scripted once every earlier call was
  /// sent and answered.
  private func changeAccount(_ h: Harness, to world: Workspace) async throws {
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)
    var object = try #require(world.json().objectValue)
    object["revision"] = .number("7")
    let twosCopy = try #require(Workspace(.object(object)))
    await h.server.add([.workspace(.full(twosCopy, owner: "two"))])
    await h.model.refresh()
  }

  /// The Tasks tab selected, its lists applied.
  private func selectTasks(_ tabBar: AppTabBarController, in window: UIWindow) async throws {
    tabBar.selectedTab = tabBar.tabs[1]
    window.layoutIfNeeded()
    let screen = tabBar.tasksScreen
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1 && !screen.list.collectionView.isHidden
    }
  }

  @Test func the_models_drawn_owner_changes_only_with_the_account() async throws {
    let h = try await Harness(copy: try copy())
    #expect(h.model.drawnOwner == "one")
    let fired = Fired()
    withObservationTracking {
      _ = h.model.drawnOwner
    } onChange: {
      fired.value.withLock { $0 = true }
    }

    // A state that changes only the offline flag: the server, asked, does not answer.
    await h.model.refresh()
    try await soon { h.model.state.offline }
    let firedOffline = fired.value.withLock { $0 }
    #expect(!firedOffline)
    #expect(h.model.drawnOwner == "one")

    withObservationTracking {
      _ = h.model.drawnOwner
    } onChange: {
      fired.value.withLock { $0 = true }
    }
    try await changeAccount(h, to: try copy())
    try await soon { h.model.state.owner == "two" }
    let firedOnTheChange = fired.value.withLock { $0 }
    #expect(firedOnTheChange)
    #expect(h.model.drawnOwner == "two")
  }

  @Test func an_account_change_resets_tasks_at_once_while_the_calendar_shows() async throws {
    let h = try await TasksScreen.harness()
    let (tabBar, window) = try appShown(h)
    try await selectTasks(tabBar, in: window)
    let screen = tabBar.tasksScreen
    screen.select(.open)
    try await soon {
      window.layoutIfNeeded()
      return screen.list.lists?.view == .open
    }
    screen.screenNotice.say(.notDone)
    tabBar.selectedTab = tabBar.tabs[2]
    try await soon { !screen.reader.inWindow }
    #expect(screen.screenNotice.notice.shown != nil, "the notice still shows as the account changes")

    try await changeAccount(h, to: try TasksFixtures.workspace())

    // Waited for turn by turn, nothing forced: the first turn the reset is seen is the one asserted.
    var offWindowThen = false
    var noticeThen: Notice?
    var shownWasNil = false
    var ownerThen: String?
    var viewThen: TaskLists.View?
    var emptyThen = false
    var hiddenThen = false
    try await soon {
      guard screen.accountResets == 1 else { return false }
      offWindowThen = !screen.reader.inWindow
      noticeThen = screen.screenNotice.notice.shown
      shownWasNil = screen.reader.shown == nil
      ownerThen = screen.appliedOwner
      viewThen = screen.selectedView
      emptyThen = screen.list.lists?.sections.isEmpty == true
      hiddenThen = screen.list.collectionView.isHidden
      return true
    }
    #expect(offWindowThen)
    #expect(noticeThen == nil)
    #expect(shownWasNil)
    #expect(ownerThen == nil)
    #expect(viewThen == .today)
    #expect(emptyThen)
    #expect(hiddenThen)
    window.isHidden = true
  }

  @Test func an_account_change_resets_the_calendar_at_once_while_tasks_shows() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try await calendarShown(h)
    let screen = tabBar.calendarScreen
    screen.later()
    try await soon {
      window.layoutIfNeeded()
      return screen.list.days?.from == LocalDate("2026-12-06")
    }
    tabBar.selectedTab = tabBar.tabs[1]
    try await soon { !screen.reader.inWindow }

    try await changeAccount(h, to: try CalendarFixtures.workspace())

    // Waited for turn by turn, nothing forced: the first turn the reset is seen is the one asserted.
    var offWindowThen = false
    var fromThen: LocalDate?
    var itemsThen: [CalendarList.Item] = []
    var ownerThen: String?
    var hiddenThen = false
    try await soon {
      guard screen.accountResets == 1 else { return false }
      offWindowThen = !screen.reader.inWindow
      fromThen = screen.from
      itemsThen = screen.list.dataSource.snapshot().itemIdentifiers
      ownerThen = screen.reader.appliedOwner
      hiddenThen = screen.list.collectionView.isHidden
      return true
    }
    #expect(offWindowThen)
    #expect(fromThen == nil)
    #expect(itemsThen == [.controls])
    #expect(ownerThen == nil)
    #expect(hiddenThen)
    window.isHidden = true
  }

  @Test func a_screen_never_shown_is_reset_without_loading_its_view() async throws {
    let h = try await TasksScreen.harness()
    let (tabBar, window) = try appShown(h)
    let tasksScreen = tabBar.tasksScreen
    let calendarScreen = tabBar.calendarScreen
    try await soon { tasksScreen.drawnOwner == "one" && calendarScreen.drawnOwner == "one" }
    #expect(!tasksScreen.isViewLoaded)
    #expect(!calendarScreen.isViewLoaded)

    try await changeAccount(h, to: try TasksFixtures.workspace())

    try await soon { tasksScreen.accountResets == 1 && calendarScreen.accountResets == 1 }
    #expect(!tasksScreen.isViewLoaded)
    #expect(!calendarScreen.isViewLoaded)
    #expect(tabBar.selectedTab === tabBar.tabs.first)
    window.isHidden = true
  }

  @Test func the_first_copy_resets_nothing() async throws {
    let h = try await TasksScreen.harness(starts: false)
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    #expect(!(root.children.first is AppTabBarController), "no copy yet: no tab bar")

    h.model.start()
    var shownTabBar: AppTabBarController?
    try await soon {
      guard let tabBar = root.children.first as? AppTabBarController else { return false }
      shownTabBar = tabBar
      return tabBar.tasksScreen.drawnOwner == "one" && tabBar.calendarScreen.drawnOwner == "one"
    }
    let tabBar = try #require(shownTabBar)
    try await turns()
    #expect(tabBar.tasksScreen.accountResets == 0)
    #expect(tabBar.calendarScreen.accountResets == 0)
    window.isHidden = true
  }

  @Test func one_change_resets_once() async throws {
    let h = try await TasksScreen.harness()
    let (tabBar, window) = try appShown(h)
    try await selectTasks(tabBar, in: window)
    let tasksScreen = tabBar.tasksScreen
    let calendarScreen = tabBar.calendarScreen

    // The Tasks screen is in its window: its own update and the tab bar's both see the change.
    try await changeAccount(h, to: try TasksFixtures.workspace())

    try await soon { tasksScreen.accountResets == 1 && calendarScreen.accountResets == 1 }
    try await turns()
    #expect(tasksScreen.accountResets == 1)
    #expect(calendarScreen.accountResets == 1)
    #expect(tasksScreen.reader.inWindow)
    window.isHidden = true
  }

  @Test func a_header_opens_its_day_on_the_today_tab() async throws {
    let h = try await CalendarScreen.harness()
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    let todayTab = try #require(tabBar.tabs.first)
    let calendarTab = tabBar.tabs[2]
    let dayScreen = tabBar.dayScreen
    tabBar.selectedTab = calendarTab
    window.layoutIfNeeded()
    let screen = tabBar.calendarScreen
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1 && !screen.list.collectionView.isHidden
    }
    let friday = LocalDate("2026-11-27")!

    try select(.header(friday), in: screen.list)

    #expect(tabBar.selectedTab === todayTab)
    try await soon {
      window.layoutIfNeeded()
      guard dayScreen.date == friday, case .page(let shownPage) = dayScreen.content else { return false }
      return shownPage.date == friday
    }
    #expect(tabBar.delegate?.tabBarController?(tabBar, shouldSelectTab: todayTab) == true)
    #expect(dayScreen.shownDate == nil)

    // Today's header: the day screen follows today.
    tabBar.selectedTab = calendarTab
    window.layoutIfNeeded()
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.inWindow && !screen.list.collectionView.isHidden
    }
    dayScreen.open(friday)
    try select(.header(LocalDate("2026-11-26")!), in: screen.list)
    #expect(tabBar.selectedTab === todayTab)
    #expect(dayScreen.shownDate == nil)
    window.isHidden = true
  }

  // MARK: Create page, from the Calendar's prompt

  /// The signed-in app over the Calendar world in a phone-wide window, the Today tab shown and its day drawn.
  private func appShown(_ h: Harness) throws -> (tabBar: AppTabBarController, window: UIWindow) {
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    let tabBar = try #require(root.children.first as? AppTabBarController)
    tabBar.dayScreen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    return (tabBar, window)
  }

  /// The Calendar tab selected, its days applied.
  private func selectCalendar(_ tabBar: AppTabBarController, in window: UIWindow) async throws {
    tabBar.selectedTab = tabBar.tabs[2]
    window.layoutIfNeeded()
    let screen = tabBar.calendarScreen
    try await soon {
      window.layoutIfNeeded()
      return screen.reader.readingsApplied >= 1 && !screen.list.collectionView.isHidden
    }
  }

  /// The signed-in app over the Calendar world, the Calendar tab selected and its days applied.
  private func calendarShown(_ h: Harness) async throws -> (tabBar: AppTabBarController, window: UIWindow) {
    let (tabBar, window) = try appShown(h)
    try await selectCalendar(tabBar, in: window)
    return (tabBar, window)
  }

  /// Types `text` at the end of the line that reads `words` on the day screen, by the keyboard's own path.
  private func write(_ text: String, after words: String, in screen: DayViewController) throws {
    let list = try #require(screen.list)
    let found = try #require(list.visibleCells.lazy.compactMap { Self.textView(in: $0) }.first { $0.text == words })
    #expect(found.becomeFirstResponder())
    found.selectedRange = NSRange(location: (found.text as NSString).length, length: 0)
    found.insertText(text)
  }

  private static func textView(in view: UIView) -> UITextView? {
    if let view = view as? UITextView { return view }
    return view.subviews.lazy.compactMap { textView(in: $0) }.first
  }

  private static func kind(of action: JSONValue) -> String? { action.objectValue?["type"]?.stringValue }

  /// The Calendar's prompt for `day`, shown.
  private func showPrompt(for day: LocalDate, in tabBar: AppTabBarController) async throws {
    let screen = tabBar.calendarScreen
    try select(.header(day), in: screen.list)
    try await soon { screen.presentedViewController is UIAlertController }
  }

  /// The later day's prompt on the day screen, as drawn now; nil while hidden.
  private func dayPrompt(_ dayScreen: DayViewController) -> UIContentUnavailableConfiguration? {
    let shown = dayScreen.laterDayPromptView
    return shown.isHidden ? nil : shown.configuration as? UIContentUnavailableConfiguration
  }

  @Test func create_page_shows_the_day_and_sends_ensure_day_once() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try await calendarShown(h)
    let todayTab = try #require(tabBar.tabs.first)
    let dayScreen = tabBar.dayScreen
    let saturday = LocalDate("2026-11-28")!
    // Every earlier call sent and answered before the one answer is scripted (leaving Today with nothing written
    // sends nothing).
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)
    await h.server.add([applied(try changes(from: 1, to: 2, pages: [page(saturday, [])]))])
    await h.server.holdCommands()
    try await showPrompt(for: saturday, in: tabBar)

    try await chooseInAlert("Create page", on: tabBar.calendarScreen)

    #expect(tabBar.selectedTab === todayTab)
    try await soon {
      window.layoutIfNeeded()
      return dayScreen.date == saturday && dayPrompt(dayScreen)?.button.showsActivityIndicator == true
    }
    await h.server.callHeld()
    let sentThen = await h.server.sent
    #expect(sentThen == [Command.ensureDay(saturday)])
    #expect(sentThen.map { JSON.write($0) } == [#"{"type":"ensure-day","date":"2026-11-28"}"#])

    await h.server.release()
    try await soon {
      window.layoutIfNeeded()
      guard case .page(let made) = dayScreen.content else { return false }
      return made.id == "day:2026-11-28"
    }
    #expect(dayPrompt(dayScreen) == nil)
    #expect(await h.server.sent == [Command.ensureDay(saturday)], "once")
    window.isHidden = true
  }

  @Test func a_failed_create_page_says_so_on_the_day_screen() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try await calendarShown(h)
    let dayScreen = tabBar.dayScreen
    let saturday = LocalDate("2026-11-28")!
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)
    try await showPrompt(for: saturday, in: tabBar)

    // No answer scripted: the call fails for lack of network.
    try await chooseInAlert("Create page", on: tabBar.calendarScreen)

    try await soon {
      window.layoutIfNeeded()
      return dayScreen.emptyState?.secondaryText == "Couldn't create a page · try again"
    }
    #expect(dayScreen.date == saturday)
    let failedPrompt = try #require(dayPrompt(dayScreen))
    #expect(failedPrompt.secondaryText == "Couldn't create a page · try again")
    #expect(failedPrompt.buttonProperties.isEnabled)
    #expect(!failedPrompt.button.showsActivityIndicator)
    #expect(await h.server.sent == [Command.ensureDay(saturday)])
    window.isHidden = true
  }

  @Test func a_page_made_meanwhile_sends_nothing() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try await calendarShown(h)
    let todayTab = try #require(tabBar.tabs.first)
    let dayScreen = tabBar.dayScreen
    let saturday = LocalDate("2026-11-28")!
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)
    try await showPrompt(for: saturday, in: tabBar)

    // Saturday's page made elsewhere while the prompt shows.
    var object = try #require(try CalendarFixtures.workspace().json().objectValue)
    object["revision"] = .number("2")
    object["pages"] = .array((object["pages"]?.arrayValue ?? []) + [page(saturday, [])])
    await h.server.add([.workspace(.full(try #require(Workspace(.object(object))), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.workspace?.dayPage(saturday) != nil }
    #expect(tabBar.calendarScreen.presentedViewController is UIAlertController, "the prompt still shows")

    try await chooseInAlert("Create page", on: tabBar.calendarScreen)

    #expect(tabBar.selectedTab === todayTab)
    try await soon {
      window.layoutIfNeeded()
      guard dayScreen.date == saturday, case .page(let shownPage) = dayScreen.content else { return false }
      return shownPage.date == saturday
    }
    try await turns()
    #expect(!(await h.server.sent.contains { $0.objectValue?["type"]?.stringValue == "ensure-day" }))
    window.isHidden = true
  }

  /// Today holds his words first: leaving it sends their save, which is answered before `ensure-day` is scripted.
  @Test func create_page_after_a_save_on_leaving_today_sends_the_save_and_ensure_day_once() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try appShown(h)
    let dayScreen = tabBar.dayScreen
    let saturday = LocalDate("2026-11-28")!
    try write(" again", after: "Wrote the plan", in: dayScreen)
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty, "the engine's wait has not run out: nothing is sent while he is on Today")

    await h.server.holdSaves()
    try await selectCalendar(tabBar, in: window)
    await h.server.callHeld()
    let sentSave = try #require(await h.server.sent.last)
    #expect(Self.kind(of: sentSave) == "save-editor")
    let pageId = try #require(sentSave.objectValue?["pageId"]?.stringValue)
    let document = try #require(sentSave.objectValue?["document"]?.stringValue)
    let saved: JSONValue = .object([
      "id": .string(pageId), "type": .string("daily"), "date": .string("2026-11-26"), "title": .string(""),
      "document": .string(document),
    ])
    await h.server.add([savedAs(try changes(from: 1, to: 2, pages: [saved]))])
    await h.server.release()
    try await soon { h.model.workspace?.revision == 2 }
    await h.engine.settled()
    #expect(await h.server.sent.map(Self.kind) == ["save-editor"])

    await h.server.add([applied(try changes(from: 2, to: 3, pages: [page(saturday, [])]))])
    try await showPrompt(for: saturday, in: tabBar)
    try await chooseInAlert("Create page", on: tabBar.calendarScreen)

    try await soon {
      window.layoutIfNeeded()
      guard dayScreen.date == saturday, case .page(let made) = dayScreen.content else { return false }
      return made.id == "day:2026-11-28"
    }
    let sentThen = await h.server.sent
    #expect(sentThen.map(Self.kind) == ["save-editor", "ensure-day"])
    #expect(sentThen.last == Command.ensureDay(saturday))
    window.isHidden = true
  }

  /// §16.6: with another empty-state action of the day screen out, the Calendar's `Create page` only opens the day.
  @Test func create_page_while_another_empty_state_action_is_out_only_opens_the_day() async throws {
    let h = try await CalendarScreen.harness()
    let (tabBar, window) = try appShown(h)
    let todayTab = try #require(tabBar.tabs.first)
    let dayScreen = tabBar.dayScreen
    let tuesday = LocalDate("2026-11-24")!
    let saturday = LocalDate("2026-11-28")!
    dayScreen.open(tuesday)
    dayScreen.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let noPage = try #require(dayScreen.emptyState)
    #expect(noPage.button.title == "Add page")
    await h.engine.settled()
    #expect(await h.server.sent.isEmpty)

    // Tuesday's `Add page`, its answer held.
    await h.server.holdCommands()
    noPage.buttonProperties.primaryAction?.performWithSender(nil, target: nil)
    await h.server.callHeld()
    #expect(await h.server.sent == [Command.ensureDay(tuesday)])

    try await selectCalendar(tabBar, in: window)
    try await showPrompt(for: saturday, in: tabBar)
    try await chooseInAlert("Create page", on: tabBar.calendarScreen)

    #expect(tabBar.selectedTab === todayTab)
    try await soon {
      window.layoutIfNeeded()
      return dayScreen.date == saturday && dayPrompt(dayScreen)?.buttonProperties.isEnabled == false
    }
    try await turns()
    #expect(await h.server.sent == [Command.ensureDay(tuesday)], "no ensure-day for Saturday")

    await h.server.add([applied(try changes(from: 1, to: 2, pages: [page(tuesday, [])]))])
    await h.server.release()
    try await soon {
      window.layoutIfNeeded()
      return dayPrompt(dayScreen)?.buttonProperties.isEnabled == true
    }
    #expect(dayScreen.date == saturday)
    try await turns()
    #expect(await h.server.sent == [Command.ensureDay(tuesday)])
    window.isHidden = true
  }

  // MARK: A blocker's line, from the Tasks tab (§17.7)

  /// The signed-in app over the Tasks world with links, the Today tab shown and drawn (on `day`, when given), then the
  /// Tasks tab selected and its lists applied, the day screen off its window.
  private func tasksShownOverToday(
    _ h: Harness, on day: LocalDate? = nil
  ) async throws -> (tabBar: AppTabBarController, window: UIWindow) {
    let (tabBar, window) = try appShown(h)
    let dayScreen = tabBar.dayScreen
    if let day {
      dayScreen.open(day)
      try await soon {
        window.layoutIfNeeded()
        guard dayScreen.date == day, case .page(let shownPage) = dayScreen.content else { return false }
        return shownPage.date == day
      }
    }
    try await selectTasks(tabBar, in: window)
    try await soon { dayScreen.viewIfLoaded?.window == nil }
    return (tabBar, window)
  }

  private func editor(of dayScreen: DayViewController) throws -> DocumentViewController {
    try #require(dayScreen.children.compactMap { $0 as? DocumentViewController }.first)
  }

  /// The tint stands over the line's row (`EventJumpTests`' check).
  private func tintIsOver(_ blockId: String, in dayScreen: DayViewController) -> Bool {
    guard let editor = dayScreen.children.compactMap({ $0 as? DocumentViewController }).first,
      let tint = editor.tintView, let list = dayScreen.list,
      let index = editor.orderedItems.firstIndex(of: .line(blockId)),
      let row = list.layoutAttributesForItem(at: IndexPath(item: index, section: 0))?.frame
    else { return false }
    return abs(tint.frame.minY - row.minY) <= 1 && abs(tint.frame.height - row.height) <= 1
  }

  private let tomorrow = LocalDate("2026-11-27")!

  /// The Tasks world at revision 2, `changing` laid over it.
  private func publish(_ h: Harness, _ object: JSONObject) async throws {
    await h.engine.settled()
    var changed = object
    changed["revision"] = .number("2")
    await h.server.add([.workspace(.full(try #require(Workspace(.object(changed))), owner: "one"))])
    await h.model.refresh()
    try await soon { h.model.workspace?.revision == 2 }
  }

  /// The jump waits while the day screen is away and is taken at its first draw after the Today tab appears: in the
  /// turn `pendingJump` is seen taken, the screen is in its window and the line is tinted.
  private func expectTakenAtTheFirstDrawInItsWindow(
    _ dayScreen: DayViewController, _ blockId: String, sourceLocation: SourceLocation = #_sourceLocation
  ) async throws {
    var inWindowThen = false
    var tintedThen = false
    try await soon {
      guard dayScreen.pendingJump == nil else { return false }
      inWindowThen = dayScreen.viewIfLoaded?.window != nil
      tintedThen = tintIsOver(blockId, in: dayScreen)
      return true
    }
    #expect(inWindowThen, "the jump was taken while the day screen was away", sourceLocation: sourceLocation)
    #expect(tintedThen, "the line is not tinted at that draw", sourceLocation: sourceLocation)
  }

  /// The list's tap reaches the tab bar through the screen: the Today tab, the jump pending, then taken at its draw.
  @Test func the_lists_line_reaches_the_tab_bar_through_the_screen() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h)
    let dayScreen = tabBar.dayScreen
    let relay = try #require(tabBar.tasksScreen.list.onOpenLine, "the screen hands its list a way to a line")

    relay(tomorrow, "row-flights")

    #expect(tabBar.selectedTab === tabBar.tabs.first)
    #expect(dayScreen.pendingJump?.day == tomorrow)
    #expect(dayScreen.pendingJump?.blockId == "row-flights")
    try await expectTakenAtTheFirstDrawInItsWindow(dayScreen, "row-flights")
    #expect(dayScreen.date == tomorrow)
    window.isHidden = true
  }

  @Test func a_blockers_line_opens_on_today_already_on_that_day() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h, on: tomorrow)
    let dayScreen = tabBar.dayScreen
    let opener = try #require(tabBar.tasksScreen.onOpenLine, "the tab bar hands Tasks its way to a line")

    opener(tomorrow, "row-flights")

    #expect(tabBar.selectedTab === tabBar.tabs.first)
    #expect(dayScreen.pendingJump?.blockId == "row-flights", "not taken at once")
    #expect(try editor(of: dayScreen).tintView == nil)
    try await expectTakenAtTheFirstDrawInItsWindow(dayScreen, "row-flights")
    #expect(dayScreen.date == tomorrow)
    window.isHidden = true
  }

  @Test func a_blockers_line_opens_on_today_left_on_another_day() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h)
    let dayScreen = tabBar.dayScreen
    #expect(dayScreen.date == TasksFixtures.today)
    let opener = try #require(tabBar.tasksScreen.onOpenLine)

    opener(tomorrow, "row-flights")

    #expect(tabBar.selectedTab === tabBar.tabs.first)
    #expect(dayScreen.date == tomorrow, "the day screen shows the line's day")
    #expect(dayScreen.pendingJump?.blockId == "row-flights")
    try await expectTakenAtTheFirstDrawInItsWindow(dayScreen, "row-flights")
    guard case .page(let shownPage)? = dayScreen.content else {
      Issue.record("no page drawn")
      return
    }
    #expect(shownPage.date == tomorrow)
    window.isHidden = true
  }

  /// A state published while Tasks shows leaves the day screen's jump waiting: nothing draws the day screen off its
  /// window (measured, Corrections), and it is taken once the Today tab is selected.
  @Test func a_jump_set_while_the_day_screen_is_away_waits_for_its_first_draw() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h)
    let dayScreen = tabBar.dayScreen
    let tasksScreen = tabBar.tasksScreen
    let readings = tasksScreen.reader.readingsApplied

    dayScreen.openLine("row-flights", on: tomorrow)
    let renamed = try TasksFixtures.linkedWorkspace(changing: ["seats": ["title": .string("Choose window seats")]])
    try await publish(h, try #require(renamed.json().objectValue))
    try await soon { tasksScreen.reader.readingsApplied > readings }
    try await turns()

    #expect(dayScreen.pendingJump?.blockId == "row-flights", "still waiting while away")
    #expect(try editor(of: dayScreen).tintView == nil)
    #expect(tabBar.selectedTab === tabBar.tabs[1], "no tab change")

    tabBar.selectedTab = tabBar.tabs.first
    try await expectTakenAtTheFirstDrawInItsWindow(dayScreen, "row-flights")
    window.isHidden = true
  }

  @Test func a_blockers_line_gone_by_the_draw_says_couldnt_find_that_line() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h)
    let dayScreen = tabBar.dayScreen
    // Tomorrow's page loses the flights' row (and its sub-task's) while Tasks shows.
    var object = try #require(try TasksFixtures.linkedWorkspace().json().objectValue)
    let pages = try #require(object["pages"]?.arrayValue).map { page -> JSONValue in
      guard var fields = page.objectValue, fields["id"]?.stringValue == "day:2026-11-27" else { return page }
      fields["document"] = .string(Document.write([]))
      return .object(fields)
    }
    object["pages"] = .array(pages)
    try await publish(h, object)
    let opener = try #require(tabBar.tasksScreen.onOpenLine)

    opener(tomorrow, "row-flights")

    try await soon { dayScreen.notice.shown?.text == "Couldn't find that line" }
    #expect(dayScreen.notice.shown == Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil))
    #expect(dayScreen.date == tomorrow)
    #expect(try editor(of: dayScreen).tintView == nil)
    window.isHidden = true
  }

  /// §17.7: the line's day page went to Trash since the reading the row was drawn with: no live page by the draw, so
  /// `Couldn't find that line`, and the jump is taken once.
  @Test func a_blockers_line_whose_page_went_to_trash_says_couldnt_find_that_line() async throws {
    let h = try await TasksScreen.harness(world: try TasksFixtures.linkedWorkspace())
    let (tabBar, window) = try await tasksShownOverToday(h)
    let dayScreen = tabBar.dayScreen
    var object = try #require(try TasksFixtures.linkedWorkspace().json().objectValue)
    let pages = try #require(object["pages"]?.arrayValue).map { page -> JSONValue in
      guard var fields = page.objectValue, fields["id"]?.stringValue == "day:2026-11-27" else { return page }
      fields["trashedAt"] = .string("2026-11-26T10:00:00.000Z")
      fields["trashId"] = .string("trash-day:2026-11-27")
      return .object(fields)
    }
    object["pages"] = .array(pages)
    try await publish(h, object)
    let opener = try #require(tabBar.tasksScreen.onOpenLine)

    opener(tomorrow, "row-flights")

    try await soon { dayScreen.notice.shown?.text == "Couldn't find that line" }
    #expect(dayScreen.notice.shown == Notice(text: "Couldn't find that line", kind: .notFound, undoing: nil))
    #expect(dayScreen.pendingJump == nil, "taken")
    #expect(dayScreen.date == tomorrow)
    if case .page? = dayScreen.content { Issue.record("a live page of tomorrow drawn") }
    // Taken once: a later draw says nothing again.
    dayScreen.notice.dismiss()
    dayScreen.setNeedsUpdateProperties()
    dayScreen.updatePropertiesIfNeeded()
    try await turns()
    #expect(dayScreen.notice.shown == nil)
    window.isHidden = true
  }

  @Test func the_today_tab_goes_back_to_today_from_another_day() async throws {
    let h = try await Harness(copy: try copy())
    let tabs = try tabs(h)
    let day = tabs.dayScreen
    day.loadViewIfNeeded()
    let todayTab = try #require(tabs.tabs.first)

    day.open(yesterday)
    #expect(day.date == yesterday)
    #expect(tabs.delegate?.tabBarController?(tabs, shouldSelectTab: todayTab) == true)
    day.updatePropertiesIfNeeded()
    #expect(day.date == today)

    // From another tab too: the web's Today tab is `/`.
    day.open(yesterday)
    tabs.selectedTab = tabs.tabs[1]
    #expect(tabs.delegate?.tabBarController?(tabs, shouldSelectTab: todayTab) == true)
    #expect(day.date == today)
  }

  @Test func the_today_tab_tapped_again_on_today_scrolls_to_the_top() async throws {
    let h = try await Harness(copy: try copy())
    let root = RootViewController(model: h.model)
    let window = try testWindow(width: 402)
    window.rootViewController = root
    window.makeKeyAndVisible()
    root.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let tabs = try #require(root.children.first as? AppTabBarController)
    let day = tabs.dayScreen
    day.updatePropertiesIfNeeded()
    window.layoutIfNeeded()
    let list = try #require(day.list)
    let top = -list.adjustedContentInset.top
    list.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
    #expect(tabs.selectedTab === tabs.tabs.first)

    #expect(tabs.delegate?.tabBarController?(tabs, shouldSelectTab: try #require(tabs.tabs.first)) == true)

    try await until { abs(list.contentOffset.y - top) < 0.5 }
    #expect(day.date == today, "still today")
    window.isHidden = true
  }

  @Test func the_today_tab_shows_the_day_of_the_month_and_moves_at_midnight() async throws {
    let clock = Clock()
    let h = try await Harness(copy: try copy(), clock: clock)
    let tabs = try tabs(h)
    tabs.updatePropertiesIfNeeded()
    #expect(tabs.tabs.first?.image == UIImage(systemName: "25.calendar"))

    clock.date = Date(timeIntervalSince1970: 1_795_651_201)  // 2026-11-26T00:00:01Z
    h.model.checkToday()
    tabs.updatePropertiesIfNeeded()
    #expect(tabs.tabs.first?.image == UIImage(systemName: "26.calendar"))
  }

  @Test func every_tab_symbol_is_one_the_system_has() {
    for day in ["2026-11-01", "2026-11-25", "2026-12-31"] {
      for place in AppTabs.places(today: LocalDate(day)!) {
        #expect(UIImage(systemName: place.symbol) != nil, "\(place.symbol)")
      }
    }
  }
}

/// Whether an observation's change handler ran.
private final class Fired: Sendable {
  let value = Mutex(false)
}
