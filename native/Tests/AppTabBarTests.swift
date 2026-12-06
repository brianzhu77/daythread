import DaythreadCore
import DaythreadSync
import Foundation
import Testing
import UIKit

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

  /// The account changed while the Today tab is shown: in the first turn the Calendar is in its window again it is
  /// hidden and holds nothing of the last account's, until the new account's days are applied. The test only waits, so
  /// it proves that turn; that no frame is drawn before it rests on UIKit's order (`viewIsAppearing` asks the update,
  /// which runs before that pass's layout and commit).
  @Test func an_account_changed_while_another_tab_shows_holds_no_day_of_the_last_on_return() async throws {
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
